#!/system/bin/sh
# ==============================================================================
# clean.sh — Standard Android Root Cleanup Script
#
# Cleans app caches, system cache partition leftovers, temporary files,
# thumbnail caches, OTA packages, logs, and empty non-system SD card folders.
# Does NOT clear Dalvik/ART cache and does NOT reboot the device.
#
# Usage:
#   sh clean.sh [options]
#   su -c "sh clean.sh"
#
# Options:
#   -n, --dry-run    Preview actions without deleting anything
#       --root DIR   Use DIR as the filesystem root prefix (default: /)
#   -h, --help       Show this help message
# ==============================================================================

set -u

DRY_RUN=0
ROOT_DIR="${CLEANER_ROOT:-}"

# Strip any trailing slash from ROOT_DIR so paths never start with //
ROOT_DIR="${ROOT_DIR%/}"

usage() {
    cat <<'EOF'
Usage: sh clean.sh [options]

Standard root cleanup for Android (no Dalvik wipe, no reboot).

Options:
  -n, --dry-run    Preview what would be cleaned without deleting files
      --root DIR   Prefix all target paths with DIR (useful for testing)
  -h, --help       Show this help message
EOF
}

# Parse command-line arguments
while [ "$#" -gt 0 ]; do
    case "$1" in
        -n|--dry-run)
            DRY_RUN=1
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
        [ -n "$ROOT_DIR" ] && reexec_cmd="$reexec_cmd --root $(quote_sh "$ROOT_DIR")"
        su -c "$reexec_cmd"
        exit $?
    else
        printf 'Error: Root privileges required. Run with: su -c "sh clean.sh"\n' >&2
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

# 1. Ask Android's PackageManager to trim app caches to free space
if command -v pm >/dev/null 2>&1; then
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[DRY-RUN] Would run: pm trim-caches 999G\n'
    else
        pm trim-caches 999G >/dev/null 2>&1 || true
    fi
fi

# 2. App caches & compiled code caches (all user-0 paths)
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

# 6. System logs & OTA packages
clean_dir_contents 0 \
    "$ROOT_DIR"/data/log \
    "$ROOT_DIR"/data/ota_package

# 7. Remove empty subdirectories on /sdcard while protecting top-level standard
# folders (-mindepth 2), /sdcard/Android/*, and .thumbnails directories.
# Resolve symlinked /sdcard first because Android /sdcard is usually a symlink.
if [ -d "$ROOT_DIR/sdcard" ]; then
    sdcard_real=$(cd "$ROOT_DIR/sdcard" 2>/dev/null && pwd -P)
    if [ -n "$sdcard_real" ] && [ -d "$sdcard_real" ]; then
        if [ "$DRY_RUN" -eq 1 ]; then
            find "$sdcard_real" -mindepth 2 \
                ! -path "$sdcard_real/Android" \
                ! -path "$sdcard_real/Android/*" \
                ! -path "$sdcard_real/DCIM/.thumbnails" \
                ! -path "$sdcard_real/.thumbnails" \
                -type d -empty -exec printf '[DRY-RUN] Would remove empty dir: %s\n' {} \; 2>/dev/null || true
        else
            find "$sdcard_real" -mindepth 2 \
                ! -path "$sdcard_real/Android" \
                ! -path "$sdcard_real/Android/*" \
                ! -path "$sdcard_real/DCIM/.thumbnails" \
                ! -path "$sdcard_real/.thumbnails" \
                -type d -empty -delete 2>/dev/null || true
        fi
    fi
fi

if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Dry-run complete (no files were deleted).\n'
else
    printf 'Cleanup complete.\n'
fi
