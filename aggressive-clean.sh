#!/system/bin/sh
# ==============================================================================
# aggressive-clean.sh — Aggressive Android Root Cleanup Script
#
# Performs all standard cache/temp/log/OTA cleanup AND wipes /data/dalvik-cache,
# then syncs filesystems and reboots the device so Android rebuilds ART caches.
#
# WARNING: Do NOT interrupt the first boot after running this script.
#
# Usage:
#   sh aggressive-clean.sh [options]
#   su -c "sh aggressive-clean.sh"
#
# Options:
#   -n, --dry-run     Preview actions without deleting or rebooting
#       --no-reboot   Skip automatic reboot after cleanup
#   -y, --yes         Skip the 5-second pre-reboot countdown
#       --root DIR    Use DIR as the filesystem root prefix (default: /)
#   -h, --help        Show this help message
# ==============================================================================

set -u

DRY_RUN=0
NO_REBOOT=0
AUTO_YES=0
ROOT_DIR="${CLEANER_ROOT:-}"

# Strip any trailing slash from ROOT_DIR so paths never start with //
ROOT_DIR="${ROOT_DIR%/}"

usage() {
    cat <<'EOF'
Usage: sh aggressive-clean.sh [options]

Aggressive root cleanup for Android (clears Dalvik/ART cache and reboots).

Options:
  -n, --dry-run     Preview what would be cleaned without deleting or rebooting
      --no-reboot   Clean files and sync, but do not reboot automatically
  -y, --yes         Reboot immediately without the 5-second countdown
      --root DIR    Prefix all target paths with DIR (useful for testing)
  -h, --help        Show this help message
EOF
}

# Parse command-line arguments
while [ "$#" -gt 0 ]; do
    case "$1" in
        -n|--dry-run)
            DRY_RUN=1
            ;;
        --no-reboot)
            NO_REBOOT=1
            ;;
        -y|--yes)
            AUTO_YES=1
            ;;
        --root)
            shift
            if [ "$#" -eq 0 ] || [ -z "$1" ]; then
                printf 'Error: --root requires a directory argument.\n' >&2
                exit 1
            fi
            ROOT_DIR="${1%/}"
            ;;
        --root=*)
            ROOT_DIR="${1#--root=}"
            ROOT_DIR="${ROOT_DIR%/}"
            if [ -z "$ROOT_DIR" ]; then
                printf 'Error: --root requires a non-empty directory.\n' >&2
                exit 1
            fi
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'Error: Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

# Safely single-quote a string for re-execution via su -c
quote_sh() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# Elevate to root only if not already UID 0.
# Allow non-root preview when both --dry-run and a custom --root sandbox are used.
if [ "$(id -u)" -ne 0 ]; then
    if [ "$DRY_RUN" -eq 1 ] && [ -n "$ROOT_DIR" ]; then
        :
    elif command -v su >/dev/null 2>&1 && [ -f "$0" ]; then
        reexec_cmd="sh $(quote_sh "$0")"
        [ "$DRY_RUN" -eq 1 ] && reexec_cmd="$reexec_cmd --dry-run"
        [ "$NO_REBOOT" -eq 1 ] && reexec_cmd="$reexec_cmd --no-reboot"
        [ "$AUTO_YES" -eq 1 ] && reexec_cmd="$reexec_cmd --yes"
        [ -n "$ROOT_DIR" ] && reexec_cmd="$reexec_cmd --root $(quote_sh "$ROOT_DIR")"
        su -c "$reexec_cmd"
        exit $?
    else
        printf 'Error: Root privileges required. Run with: su -c "sh aggressive-clean.sh"\n' >&2
        exit 1
    fi
fi

# Clean everything inside each existing directory while preserving the directory
# itself (keeps ownership, permissions, and SELinux contexts intact).
# Args: $1 = preserve .nomedia (1 or 0), $2.. = directories
clean_dir_contents() {
    preserve_nomedia="$1"
    shift

    for dir in "$@"; do
        [ -d "$dir" ] || continue
        if [ "$DRY_RUN" -eq 1 ]; then
            if [ "$preserve_nomedia" -eq 1 ]; then
                find "$dir" -mindepth 1 -maxdepth 1 ! -name '.nomedia' -exec printf '[DRY-RUN] Would remove: %s\n' {} \; 2>/dev/null || true
            else
                find "$dir" -mindepth 1 -maxdepth 1 -exec printf '[DRY-RUN] Would remove: %s\n' {} \; 2>/dev/null || true
            fi
        else
            if [ "$preserve_nomedia" -eq 1 ]; then
                find "$dir" -mindepth 1 -maxdepth 1 ! -name '.nomedia' -exec rm -rf {} + 2>/dev/null || true
            else
                find "$dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
            fi
        fi
    done
}

# 1. Ask Android's PackageManager to trim app caches
if command -v pm >/dev/null 2>&1; then
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[DRY-RUN] Would run: pm trim-caches 999G\n'
    else
        pm trim-caches 999G >/dev/null 2>&1 || true
    fi
fi

# 2. App caches & compiled code caches
clean_dir_contents 0 \
    "$ROOT_DIR"/data/data/*/cache \
    "$ROOT_DIR"/data/data/*/code_cache \
    "$ROOT_DIR"/data/user/0/*/cache \
    "$ROOT_DIR"/data/user_de/0/*/cache

# 3. Local shell / ADB temporary files
clean_dir_contents 0 "$ROOT_DIR"/data/local/tmp

# 4. System cache partition: clean /cache/recovery contents first so the recovery
# directory itself is preserved, then clean /cache except recovery & lost+found.
clean_dir_contents 0 "$ROOT_DIR"/cache/recovery
if [ -d "$ROOT_DIR/cache" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        find "$ROOT_DIR/cache" -mindepth 1 -maxdepth 1 ! -name 'recovery' ! -name 'lost+found' -exec printf '[DRY-RUN] Would remove: %s\n' {} \; 2>/dev/null || true
    else
        find "$ROOT_DIR/cache" -mindepth 1 -maxdepth 1 ! -name 'recovery' ! -name 'lost+found' -exec rm -rf {} + 2>/dev/null || true
    fi
fi

# 5. Thumbnail caches (preserve .nomedia markers)
clean_dir_contents 1 \
    "$ROOT_DIR"/sdcard/DCIM/.thumbnails \
    "$ROOT_DIR"/sdcard/.thumbnails

# 6. Logs, crash dumps, and OTA packages
clean_dir_contents 0 \
    "$ROOT_DIR"/data/log \
    "$ROOT_DIR"/data/anr \
    "$ROOT_DIR"/data/tombstones \
    "$ROOT_DIR"/data/ota_package

# 7. Dalvik / ART cache (forces full app optimization rebuild on next boot)
clean_dir_contents 0 "$ROOT_DIR"/data/dalvik-cache

if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Dry-run complete (no files were deleted, reboot skipped).\n'
    exit 0
fi

# Flush pending filesystem writes before rebooting
sync

if [ "$NO_REBOOT" -eq 1 ]; then
    printf 'Aggressive cleanup complete (reboot skipped via --no-reboot).\n'
    printf 'Reboot recommended so Android rebuilds Dalvik/ART caches cleanly.\n'
    exit 0
fi

printf 'Aggressive cleanup complete. Rebooting to rebuild Dalvik/ART cache...\n'
if [ "$AUTO_YES" -eq 0 ]; then
    printf 'Press Ctrl+C within 5 seconds to cancel reboot...\n'
    sleep 5
fi

reboot
