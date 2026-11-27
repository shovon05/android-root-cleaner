#!/system/bin/sh
# ==============================================================================
# cleanup.sh — Full Android Root Cache & Junk Cleaner
#
# Verbose, section-by-section root cleaner with before/after storage reporting,
# dry-run preview mode, safe glob handling, and guarded orphaned-app cleanup.
#
# Compatible with: Android /system/bin/sh (mksh), Termux (root), ADB shell
#
# Usage:
#   su -c "sh cleanup.sh"
#   su -c "sh cleanup.sh --dry-run"
#
# Options:
#   -n, --dry-run      Preview all actions and sizes without deleting anything
#       --no-dalvik    Skip Dalvik/ART cache cleanup (avoids needing reboot)
#       --no-orphans   Skip orphaned /data/data app folder cleanup
#       --root DIR     Use DIR as filesystem root prefix (default: /)
#   -h, --help         Show this help message
# ==============================================================================

set -u

DRY_RUN=0
SKIP_DALVIK=0
SKIP_ORPHANS=0
ROOT_DIR="${CLEANER_ROOT:-}"
ROOT_DIR="${ROOT_DIR%/}"
TOTAL_CLEANED_KB=0

usage() {
    cat <<'EOF'
Usage: su -c "sh cleanup.sh [options]"

Full Android root cache, temp, log, OTA, and orphaned app data cleaner.

Options:
  -n, --dry-run      Preview what would be cleaned without deleting files
      --no-dalvik    Skip Dalvik/ART cache cleanup
      --no-orphans   Skip orphaned app data cleanup
      --root DIR     Prefix all target paths with DIR (useful for testing)
  -h, --help         Show this help message
EOF
}

# Parse command-line arguments
while [ "$#" -gt 0 ]; do
    case "$1" in
        -n|--dry-run)
            DRY_RUN=1
            ;;
        --no-dalvik)
            SKIP_DALVIK=1
            ;;
        --no-orphans)
            SKIP_ORPHANS=1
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

# ── Colors (only when writing to a terminal unless FORCE_COLOR=1) ────────────
if [ -z "${NO_COLOR:-}" ] && { [ -t 1 ] || [ "${FORCE_COLOR:-0}" = "1" ]; }; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    CYAN='\033[0;36m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    CYAN=''
    BOLD=''
    RESET=''
fi

# ── Logging helpers (printf %b handles escapes portably across mksh/bash/dash) ─
log()     { printf '%b\n' "${CYAN}[INFO]${RESET}  $1"; }
success() { printf '%b\n' "${GREEN}[DONE]${RESET}  $1"; }
dry()     { printf '%b\n' "${CYAN}[DRY] ${RESET}  $1"; }
warn()    { printf '%b\n' "${YELLOW}[SKIP]${RESET}  $1"; }
error()   { printf '%b\n' "${RED}[ERR] ${RESET}  $1" >&2; }
divider() { printf '%b\n' "${BOLD}──────────────────────────────────────────${RESET}"; }

# ── Size formatting helper ───────────────────────────────────────────────────
# Converts integer kilobytes into a human-readable string (KB / MB / GB).
format_kb() {
    awk -v kb="${1:-0}" 'BEGIN {
        if (kb >= 1048576) printf "%.2f GB", kb / 1048576
        else if (kb >= 1024) printf "%.1f MB", kb / 1024
        else printf "%d KB", kb + 0
    }'
}

# ── Free-space snapshot helper ───────────────────────────────────────────────
# Uses df -P -k (with fallback to df -k) and handles wrapped device-name lines
# common on Android dynamic partitions.
get_free_mb() {
    target="$1"
    [ -e "$target" ] || target="/"
    df_out=$(df -P -k "$target" 2>/dev/null || df -k "$target" 2>/dev/null)
    if [ -z "$df_out" ]; then
        printf 'unknown'
        return
    fi
    printf '%s\n' "$df_out" | awk '
        NR == 1 { next }
        NF == 1 { wrapped = 1; next }
        NF >= 4 {
            avail = wrapped ? $3 : $4
            wrapped = 0
        }
        END {
            if (avail ~ /^[0-9]+$/) printf "%.1f MB", avail / 1024
            else printf "unknown"
        }
    '
}

# ── Clean contents inside matching directories ───────────────────────────────
# Preserves each parent directory itself (ownership, permissions, SELinux label).
# Usage: clean_dir_contents <preserve_nomedia:0|1> <label> [dir ...]
clean_dir_contents() {
    preserve_nomedia="$1"
    label="$2"
    shift 2

    section_kb=0
    found_any=0

    for dir in "$@"; do
        [ -d "$dir" ] || continue

        if [ "$preserve_nomedia" -eq 1 ]; then
            has_entry=$(find "$dir" -mindepth 1 -maxdepth 1 ! -name '.nomedia' 2>/dev/null | head -n 1)
        else
            has_entry=$(find "$dir" -mindepth 1 -maxdepth 1 2>/dev/null | head -n 1)
        fi
        [ -n "$has_entry" ] || continue

        found_any=1
        if [ "$preserve_nomedia" -eq 1 ]; then
            dir_kb=$(find "$dir" -mindepth 1 -maxdepth 1 ! -name '.nomedia' -exec du -sk {} + 2>/dev/null | awk '{s+=$1} END {print s+0}')
        else
            dir_kb=$(find "$dir" -mindepth 1 -maxdepth 1 -exec du -sk {} + 2>/dev/null | awk '{s+=$1} END {print s+0}')
        fi
        section_kb=$((section_kb + ${dir_kb:-0}))

        if [ "$DRY_RUN" -eq 0 ]; then
            if [ "$preserve_nomedia" -eq 1 ]; then
                find "$dir" -mindepth 1 -maxdepth 1 ! -name '.nomedia' -exec rm -rf {} + 2>/dev/null || true
            else
                find "$dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
            fi
        fi
    done

    if [ "$found_any" -eq 1 ]; then
        TOTAL_CLEANED_KB=$((TOTAL_CLEANED_KB + section_kb))
        size_str=$(format_kb "$section_kb")
        if [ "$DRY_RUN" -eq 1 ]; then
            dry "Would clear $label (~$size_str)"
        else
            success "Cleared $label (~$size_str)"
        fi
    else
        warn "$label — nothing to clean"
    fi
}

# ── Clean specific matched files or directories ──────────────────────────────
# Callers must pass unquoted globs so the shell expands paths cleanly while
# preserving filenames containing spaces. Unmatched globs are safely skipped.
# Usage: clean_paths <label> [path ...]
clean_paths() {
    label="$1"
    shift

    section_kb=0
    found_any=0

    for item in "$@"; do
        if [ -e "$item" ] || [ -L "$item" ]; then
            found_any=1
            item_kb=$(du -sk "$item" 2>/dev/null | awk '{s+=$1} END {print s+0}')
            section_kb=$((section_kb + ${item_kb:-0}))
            if [ "$DRY_RUN" -eq 0 ]; then
                rm -rf "$item" 2>/dev/null || true
            fi
        fi
    done

    if [ "$found_any" -eq 1 ]; then
        TOTAL_CLEANED_KB=$((TOTAL_CLEANED_KB + section_kb))
        size_str=$(format_kb "$section_kb")
        if [ "$DRY_RUN" -eq 1 ]; then
            dry "Would clear $label (~$size_str)"
        else
            success "Cleared $label (~$size_str)"
        fi
    else
        warn "$label — nothing to clean"
    fi
}

# ══════════════════════════════════════════════════════════════════════════════
#  MAIN SCRIPT
# ══════════════════════════════════════════════════════════════════════════════

divider
if [ "$DRY_RUN" -eq 1 ]; then
    printf '%b\n' "${BOLD}   Android Root Cleanup Script (DRY RUN)${RESET}"
else
    printf '%b\n' "${BOLD}   Android Root Cleanup Script${RESET}"
fi
printf '   %s\n' "$(date)"
divider

# ── Root check ───────────────────────────────────────────────────────────────
# Allow non-root execution only during dry-run against an explicit --root dir.
if [ "$(id -u)" -ne 0 ]; then
    if [ "$DRY_RUN" -eq 1 ] && [ -n "$ROOT_DIR" ]; then
        log "Running dry-run against custom root: $ROOT_DIR"
    else
        error "Not running as root! Re-run with: su -c 'sh cleanup.sh'"
        exit 1
    fi
fi

# ── Snapshot: free space before ──────────────────────────────────────────────
DATA_CHECK_PATH="${ROOT_DIR}/data"
[ -e "$DATA_CHECK_PATH" ] || DATA_CHECK_PATH="${ROOT_DIR:-/}"
BEFORE=$(get_free_mb "$DATA_CHECK_PATH")
printf '%b\n' "\n${BOLD}Free space before:${RESET} $BEFORE\n"
divider

# ══════════════════════════════════════════════════════════════════════════════
#  1. APP CACHE (all installed apps)
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[1] App Cache${RESET}"
clean_dir_contents 0 "App caches (/data/data)"       "$ROOT_DIR"/data/data/*/cache
clean_dir_contents 0 "App code caches"               "$ROOT_DIR"/data/data/*/code_cache
clean_dir_contents 0 "User-0 app caches"             "$ROOT_DIR"/data/user/0/*/cache
clean_dir_contents 0 "Direct-boot app caches"        "$ROOT_DIR"/data/user_de/0/*/cache

# ══════════════════════════════════════════════════════════════════════════════
#  2. DALVIK / ART CACHE
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[2] Dalvik / ART Cache${RESET}"
if [ "$SKIP_DALVIK" -eq 1 ]; then
    warn "Dalvik-ART cache — skipped (--no-dalvik)"
else
    clean_dir_contents 0 "Dalvik-ART cache" "$ROOT_DIR"/data/dalvik-cache
fi

# ══════════════════════════════════════════════════════════════════════════════
#  3. SYSTEM CACHE PARTITION
# ══════════════════════════════════════════════════════════════════════════════
# Keep recovery, ota, *.zip (handled in Section 4), and ext4 lost+found intact.
printf '%b\n' "\n${BOLD}[3] System Cache Partition${RESET}"
cache_dir="$ROOT_DIR/cache"
if [ -d "$cache_dir" ]; then
    has_cache=$(find "$cache_dir" -mindepth 1 -maxdepth 1 \
        ! -name 'recovery' ! -name 'ota' ! -name '*.zip' ! -name 'lost+found' \
        2>/dev/null | head -n 1)
    if [ -n "$has_cache" ]; then
        cache_kb=$(find "$cache_dir" -mindepth 1 -maxdepth 1 \
            ! -name 'recovery' ! -name 'ota' ! -name '*.zip' ! -name 'lost+found' \
            -exec du -sk {} + 2>/dev/null | awk '{s+=$1} END {print s+0}')
        TOTAL_CLEANED_KB=$((TOTAL_CLEANED_KB + ${cache_kb:-0}))
        cache_size=$(format_kb "${cache_kb:-0}")
        if [ "$DRY_RUN" -eq 1 ]; then
            dry "Would clear System cache partition (~$cache_size)"
        else
            find "$cache_dir" -mindepth 1 -maxdepth 1 \
                ! -name 'recovery' ! -name 'ota' ! -name '*.zip' ! -name 'lost+found' \
                -exec rm -rf {} + 2>/dev/null || true
            success "Cleared System cache partition (~$cache_size)"
        fi
    else
        warn "System cache partition — nothing to clean"
    fi
else
    warn "System cache partition — nothing to clean"
fi

# ══════════════════════════════════════════════════════════════════════════════
#  4. OTA & SYSTEM UPDATE FILES
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[4] OTA & System Update Files${RESET}"
clean_dir_contents 0 "OTA packages (/data/ota_package)" "$ROOT_DIR"/data/ota_package
clean_dir_contents 0 "OTA cache (/cache/ota)"           "$ROOT_DIR"/cache/ota
clean_paths          "Cached ZIP updates"               "$ROOT_DIR"/cache/*.zip
clean_paths          "Recovery logs"                    "$ROOT_DIR"/cache/recovery/last_log*
clean_paths          "Recovery kernel messages"         "$ROOT_DIR"/cache/recovery/last_kmsg*
clean_dir_contents 0 "System package parser cache"      "$ROOT_DIR"/data/system/package_cache

# ══════════════════════════════════════════════════════════════════════════════
#  5. EXTERNAL STORAGE CACHE (SD Card / Internal)
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[5] External / SD Card Cache${RESET}"
clean_dir_contents 0 "App caches on SD/internal"  "$ROOT_DIR"/sdcard/Android/data/*/cache
clean_dir_contents 0 "OBB expansion caches"       "$ROOT_DIR"/sdcard/Android/obb/*/cache
clean_dir_contents 1 "Media thumbnails"           "$ROOT_DIR"/sdcard/.thumbnails
clean_dir_contents 1 "DCIM thumbnails"            "$ROOT_DIR"/sdcard/DCIM/.thumbnails

# ══════════════════════════════════════════════════════════════════════════════
#  6. TEMP & LOG FILES
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[6] Temp & Log Files${RESET}"
clean_dir_contents 0 "Local temp files"           "$ROOT_DIR"/data/local/tmp
clean_dir_contents 0 "System logs (/data/log)"    "$ROOT_DIR"/data/log
clean_dir_contents 0 "ANR traces"                 "$ROOT_DIR"/data/anr
clean_dir_contents 0 "Crash tombstones"           "$ROOT_DIR"/data/tombstones
clean_dir_contents 0 "Bug reports"                "$ROOT_DIR"/data/bugreports

# ══════════════════════════════════════════════════════════════════════════════
#  7. ORPHANED APP DATA (uninstalled apps leaving data behind)
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[7] Orphaned App Data${RESET}"
if [ "$SKIP_ORPHANS" -eq 1 ]; then
    warn "Orphaned app data — skipped (--no-orphans)"
elif ! command -v pm >/dev/null 2>&1; then
    warn "Package Manager (pm) not found — skipping orphan check for safety"
else
    # Query installed + kept-data (-u) packages; fall back to plain list if -u unsupported.
    pm_raw=""
    if pm_raw=$(pm list packages -u 2>/dev/null) && printf '%s\n' "$pm_raw" | grep -q '^package:'; then
        :
    elif pm_raw=$(pm list packages 2>/dev/null) && printf '%s\n' "$pm_raw" | grep -q '^package:'; then
        :
    else
        pm_raw=""
    fi

    # Extract only valid 'package:<name>' lines and strip CR characters.
    INSTALLED_PKGS=$(printf '%s\n' "$pm_raw" | tr -d '\r' | sed -n 's/^package://p')
    pkg_count=$(printf '%s\n' "$INSTALLED_PKGS" | grep -c '.')

    # Guard against empty/failed pm output so we NEVER wipe valid /data/data folders.
    if [ "$pkg_count" -eq 0 ]; then
        warn "Package Manager returned no packages — skipping orphan check for safety"
    else
        orphan_count=0
        orphan_kb=0
        for dir in "$ROOT_DIR"/data/data/*; do
            # Only inspect real directories (skip symlinks and unmatched globs)
            [ -d "$dir" ] && [ ! -L "$dir" ] || continue
            pkg=$(basename "$dir")

            # Valid Android package names contain at least one dot (skips system/misc dirs)
            case "$pkg" in
                *.*) ;;
                *)   continue ;;
            esac

            # Fixed-string exact line match (-Fqx) so dots in package names are literal
            if ! printf '%s\n' "$INSTALLED_PKGS" | grep -Fqx "$pkg"; then
                dir_kb=$(du -sk "$dir" 2>/dev/null | awk '{s+=$1} END {print s+0}')
                size_str=$(format_kb "${dir_kb:-0}")
                orphan_kb=$((orphan_kb + ${dir_kb:-0}))
                if [ "$DRY_RUN" -eq 1 ]; then
                    printf '%b\n' "  ${CYAN}Would remove orphan:${RESET} $pkg (~$size_str)"
                else
                    rm -rf "$dir" 2>/dev/null || true
                    printf '%b\n' "  ${RED}Removed orphan:${RESET} $pkg (~$size_str)"
                fi
                orphan_count=$((orphan_count + 1))
            fi
        done

        if [ "$orphan_count" -eq 0 ]; then
            warn "No orphaned app data found"
        else
            TOTAL_CLEANED_KB=$((TOTAL_CLEANED_KB + orphan_kb))
            total_orphan_str=$(format_kb "$orphan_kb")
            if [ "$DRY_RUN" -eq 1 ]; then
                dry "Would remove $orphan_count orphaned app data folder(s) (~$total_orphan_str)"
            else
                success "Removed $orphan_count orphaned app data folder(s) (~$total_orphan_str)"
            fi
        fi
    fi
fi

# ══════════════════════════════════════════════════════════════════════════════
#  8. DOWNLOAD TEMP FILES
# ══════════════════════════════════════════════════════════════════════════════
printf '%b\n' "\n${BOLD}[8] Download Temp Files${RESET}"
clean_paths "Temp download files (.tmp)"       "$ROOT_DIR"/sdcard/Download/*.tmp
clean_paths "Incomplete Chrome downloads"      "$ROOT_DIR"/sdcard/Download/*.crdownload
clean_paths "Incomplete part files"            "$ROOT_DIR"/sdcard/Download/*.part

# ══════════════════════════════════════════════════════════════════════════════
#  DONE — Summary
# ══════════════════════════════════════════════════════════════════════════════
AFTER=$(get_free_mb "$DATA_CHECK_PATH")
TOTAL_CLEANED_STR=$(format_kb "$TOTAL_CLEANED_KB")
divider
if [ "$DRY_RUN" -eq 1 ]; then
    printf '%b\n' "\n${BOLD}Dry-Run Complete (no files deleted)${RESET}"
    printf '  Estimated reclaimable : %s\n' "$TOTAL_CLEANED_STR"
else
    printf '%b\n' "\n${BOLD}Cleanup Complete!${RESET}"
    printf '  Estimated reclaimed : %s\n' "$TOTAL_CLEANED_STR"
fi
printf '  Free space before   : %s\n' "$BEFORE"
printf '  Free space after    : %s\n' "$AFTER"
divider
if [ "$SKIP_DALVIK" -eq 0 ] && [ "$DRY_RUN" -eq 0 ]; then
    printf '%b\n' "\n${YELLOW}Tip: Dalvik/ART cache was cleared — reboot your device for full effect.${RESET}"
    printf '%b\n\n' "    ${CYAN}reboot${RESET}"
fi
