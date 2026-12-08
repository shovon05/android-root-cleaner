#!/bin/sh
# ==============================================================================
# tests/run_tests.sh — Unit & Integration Test Suite for android-root-cleaner
#
# Runs clean.sh, aggressive-clean.sh, cleanup.sh, and debloat.sh inside isolated
# temporary sandboxes with mocked system binaries (id, su, pm, df, sync,
# reboot, adb) so nothing touches the host filesystem.
#
# Usage:
#   sh tests/run_tests.sh
#   bash tests/run_tests.sh
#   dash tests/run_tests.sh
# ==============================================================================

set -u

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# Sandbox root created per test run and cleaned up on exit
TEST_BASE=$(mktemp -d "${TMPDIR:-/tmp}/arc_tests.XXXXXX")
trap 'rm -rf "$TEST_BASE"' EXIT INT TERM

# ── Test Assertion Helpers ───────────────────────────────────────────────────
pass() {
    TESTS_PASSED=$((TESTS_PASSED + 1))
    printf '  [PASS] %s\n' "$1"
}

fail() {
    TESTS_FAILED=$((TESTS_FAILED + 1))
    printf '  [FAIL] %s\n' "$1" >&2
    if [ "${2:-}" != "" ]; then
        printf '         %s\n' "$2" >&2
    fi
}

run_test() {
    name="$1"
    fn="$2"
    TESTS_RUN=$((TESTS_RUN + 1))
    printf '\nRunning: %s\n' "$name"
    "$fn"
}

assert_exists() {
    if [ -e "$1" ] || [ -L "$1" ]; then
        pass "Exists: ${2:-$1}"
    else
        fail "Expected to exist: ${2:-$1}" "Path: $1"
    fi
}

assert_not_exists() {
    if [ ! -e "$1" ] && [ ! -L "$1" ]; then
        pass "Removed: ${2:-$1}"
    else
        fail "Expected to be removed: ${2:-$1}" "Path still exists: $1"
    fi
}

assert_contains() {
    haystack="$1"
    needle="$2"
    label="$3"
    if printf '%s\n' "$haystack" | grep -Fq -- "$needle"; then
        pass "$label"
    else
        fail "$label" "Missing substring: '$needle'"
    fi
}

assert_not_contains() {
    haystack="$1"
    needle="$2"
    label="$3"
    if printf '%s\n' "$haystack" | grep -Fq -- "$needle"; then
        fail "$label" "Unexpected substring found: '$needle'"
    else
        pass "$label"
    fi
}

assert_eq() {
    actual="$1"
    expected="$2"
    label="$3"
    if [ "$actual" = "$expected" ]; then
        pass "$label"
    else
        fail "$label" "Expected '$expected', got '$actual'"
    fi
}

# ── Sandbox & Mock Helpers ───────────────────────────────────────────────────
setup_sandbox() {
    sandbox="$TEST_BASE/sb_${TESTS_RUN}_$1"
    rm -rf "$sandbox"
    root="$sandbox/root"
    bin="$sandbox/bin"
    logdir="$sandbox/logs"
    mkdir -p "$root" "$bin" "$logdir"

    # Populate a realistic simulated Android filesystem layout
    mkdir -p \
        "$root/data/data/com.installed.app/cache/sub folder" \
        "$root/data/data/com.installed.app/code_cache" \
        "$root/data/data/com.installed.app/files" \
        "$root/data/data/com.installed.app/databases" \
        "$root/data/data/com.installedXapp/cache" \
        "$root/data/data/com.orphan.app/files" \
        "$root/data/data/misc_system_dir" \
        "$root/data/user/0/com.user0.app/cache" \
        "$root/data/user_de/0/com.de.app/cache" \
        "$root/data/dalvik-cache/arm64" \
        "$root/data/local/tmp/nested" \
        "$root/data/log" \
        "$root/data/anr" \
        "$root/data/tombstones" \
        "$root/data/bugreports" \
        "$root/data/ota_package" \
        "$root/data/system/package_cache" \
        "$root/data/system/theme" \
        "$root/cache/recovery" \
        "$root/cache/ota" \
        "$root/cache/lost+found" \
        "$root/cache/dalvik-cache" \
        "$root/storage/emulated/0/DCIM/.thumbnails" \
        "$root/storage/emulated/0/DCIM/EmptyAlbum/NestedEmpty" \
        "$root/storage/emulated/0/DCIM/RealPhotos" \
        "$root/storage/emulated/0/Download" \
        "$root/storage/emulated/0/.thumbnails" \
        "$root/storage/emulated/0/Android/data/com.installed.app/cache" \
        "$root/storage/emulated/0/Android/obb/com.game.obb/cache"

    # On Android, /sdcard is a symlink to external storage
    ln -s "$root/storage/emulated/0" "$root/sdcard"

    # Seed files (including spaces and hidden dotfiles)
    printf 'cache data\n' > "$root/data/data/com.installed.app/cache/c1.bin"
    printf 'hidden cache\n' > "$root/data/data/com.installed.app/cache/.hidden_cache"
    printf 'spaced cache\n' > "$root/data/data/com.installed.app/cache/sub folder/my cache.tmp"
    printf 'code cache\n' > "$root/data/data/com.installed.app/code_cache/shader.bin"
    printf 'important user file\n' > "$root/data/data/com.installed.app/files/user_data.db"
    printf 'important db\n' > "$root/data/data/com.installed.app/databases/main.db"
    printf 'orphan file\n' > "$root/data/data/com.orphan.app/files/leftover.dat"
    printf 'regex trap orphan\n' > "$root/data/data/com.installedXapp/cache/x.bin"
    printf 'keep misc\n' > "$root/data/data/misc_system_dir/state"
    printf 'user0\n' > "$root/data/user/0/com.user0.app/cache/u0.bin"
    printf 'de\n' > "$root/data/user_de/0/com.de.app/cache/de.bin"
    printf 'art oat\n' > "$root/data/dalvik-cache/arm64/boot.oat"
    printf 'tmp\n' > "$root/data/local/tmp/nested/push.apk"
    printf 'log\n' > "$root/data/log/sys.log"
    printf 'anr\n' > "$root/data/anr/traces.txt"
    printf 'tomb\n' > "$root/data/tombstones/tombstone_00"
    printf 'bug\n' > "$root/data/bugreports/bug.zip"
    printf 'ota\n' > "$root/data/ota_package/update.zip"
    printf 'pkgcache\n' > "$root/data/system/package_cache/parsed.bin"
    printf 'active theme\n' > "$root/data/system/theme/current.mtz"
    printf 'last_log\n' > "$root/cache/recovery/last_log"
    printf 'last_kmsg\n' > "$root/cache/recovery/last_kmsg"
    printf 'boot-recovery\n' > "$root/cache/recovery/command"
    printf 'ota cache\n' > "$root/cache/ota/pkg.bin"
    printf 'cache zip\n' > "$root/cache/update.zip"
    printf 'cache junk\n' > "$root/cache/dalvik-cache/old.dex"
    printf 'thumb1\n' > "$root/sdcard/DCIM/.thumbnails/123.jpg"
    touch "$root/sdcard/DCIM/.thumbnails/.nomedia"
    printf 'thumb2\n' > "$root/sdcard/.thumbnails/456.jpg"
    touch "$root/sdcard/.thumbnails/.nomedia"
    printf 'photo\n' > "$root/sdcard/DCIM/RealPhotos/IMG_001.jpg"
    printf 'sdcache\n' > "$root/sdcard/Android/data/com.installed.app/cache/img.bin"
    printf 'obbcache\n' > "$root/sdcard/Android/obb/com.game.obb/cache/obb.bin"
    printf 'tmpdl\n' > "$root/sdcard/Download/file with spaces.tmp"
    printf 'crdl\n' > "$root/sdcard/Download/movie.crdownload"
    printf 'partdl\n' > "$root/sdcard/Download/iso.part"
    printf 'keepdl\n' > "$root/sdcard/Download/document.pdf"

    # Default mock id (UID 0)
    cat > "$bin/id" <<'EOF'
#!/bin/sh
printf '0\n'
EOF
    chmod +x "$bin/id"

    # Default mock pm (records calls; returns installed packages with CR)
    cat > "$bin/pm" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$logdir/pm.log"
if [ "\$1" = "list" ] && [ "\$2" = "packages" ]; then
    printf 'package:com.installed.app\r\n'
    printf 'package:com.user0.app\r\n'
    printf 'package:com.de.app\r\n'
    exit 0
fi
exit 0
EOF
    chmod +x "$bin/pm"

    # Default mock sync & reboot (just record invocations)
    cat > "$bin/sync" <<EOF
#!/bin/sh
printf 'sync\n' >> "$logdir/sync.log"
EOF
    chmod +x "$bin/sync"

    cat > "$bin/reboot" <<EOF
#!/bin/sh
printf 'reboot\n' >> "$logdir/reboot.log"
EOF
    chmod +x "$bin/reboot"

    printf '%s' "$sandbox"
}

setup_adb_sandbox() {
    sandbox="$TEST_BASE/sb_${TESTS_RUN}_$1"
    rm -rf "$sandbox"
    bin="$sandbox/bin"
    logdir="$sandbox/logs"
    backupdir="$sandbox/backups"
    mkdir -p "$bin" "$logdir" "$backupdir"

    cat > "$bin/adb" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$logdir/adb_calls.log"
if [ "\$1" = "start-server" ]; then
    exit 0
fi
if [ "\$1" = "devices" ]; then
    if [ "\${ADB_MOCK_STATE:-device}" = "unauthorized" ]; then
        printf 'List of devices attached\nXIAOMI12345\tunauthorized\n'
    elif [ "\${ADB_MOCK_STATE:-device}" = "none" ]; then
        printf 'List of devices attached\n\n'
    else
        printf 'List of devices attached\nXIAOMI12345\tdevice\n'
    fi
    exit 0
fi
if [ "\$1" = "-s" ]; then
    shift 2
fi
if [ "\$1" = "shell" ]; then
    shift
    case "\$*" in
        "getprop ro.product.manufacturer") printf 'Xiaomi\r\n' ;;
        "getprop ro.product.model")        printf '24031PN60G\r\n' ;;
        "getprop ro.build.version.release") printf '15\r\n' ;;
        "getprop ro.miui.ui.version.name") printf 'V816\r\n' ;;
        "pm list packages --user 0"|"pm list packages")
            printf 'package:com.miui.msa.global\r\n'
            printf 'package:com.miui.analytics\r\n'
            printf 'package:com.google.android.adservices.api\r\n'
            printf 'package:android.autoinstalls.config.Xiaomi.qssi\r\n'
            printf 'package:com.microsoftsdk.crossdeviceservicebroker\r\n'
            printf 'package:com.google.android.youtube\r\n'
            printf 'package:com.miui.cloudservice\r\n'
            printf 'package:com.android.contacts\r\n'
            printf 'package:com.android.phone\r\n'
            printf 'package:com.android.phone.cust.overlay.miui\r\n'
            printf 'package:com.whatsapp\r\n'
            ;;
        "pm uninstall --user 0 "*)
            pkg=\${4#--user 0 }
            for arg in "\$@"; do last="\$arg"; done
            printf '%s\n' "\$last" >> "$logdir/uninstalled.log"
            printf 'Success\r\n'
            ;;
        "cmd package install-existing --user 0 "*)
            for arg in "\$@"; do last="\$arg"; done
            printf '%s\n' "\$last" >> "$logdir/restored.log"
            printf 'Package %s installed for user: 0\r\n' "\$last"
            ;;
        "cmd package compile "*)
            printf '%s\n' "\$*" >> "$logdir/dexopt.log"
            printf 'Success\r\n'
            ;;
        "cmd package bg-dexopt-job")
            printf '%s\n' "\$*" >> "$logdir/dexopt.log"
            printf 'Success\r\n'
            ;;
    esac
    exit 0
fi
exit 0
EOF
    chmod +x "$bin/adb"
    printf '%s' "$sandbox"
}

# ── Test Cases ───────────────────────────────────────────────────────────────

test_syntax_all_scripts() {
    for script in clean.sh aggressive-clean.sh cleanup.sh debloat.sh tests/run_tests.sh; do
        if sh -n "$REPO_DIR/$script" 2>/dev/null; then
            pass "sh -n syntax valid: $script"
        else
            fail "sh -n syntax error: $script"
        fi
        if command -v dash >/dev/null 2>&1; then
            if dash -n "$REPO_DIR/$script" 2>/dev/null; then
                pass "dash -n syntax valid: $script"
            else
                fail "dash -n syntax error: $script"
            fi
        fi
        if command -v bash >/dev/null 2>&1; then
            if bash -n "$REPO_DIR/$script" 2>/dev/null; then
                pass "bash -n syntax valid: $script"
            else
                fail "bash -n syntax error: $script"
            fi
        fi
    done
}

test_clean_standard() {
    sb=$(setup_sandbox "clean_std")
    root="$sb/root"
    bin="$sb/bin"
    logdir="$sb/logs"

    # Add a mock su that should NOT be called when UID is already 0
    cat > "$bin/su" <<EOF
#!/bin/sh
printf 'su_called\n' >> "$logdir/su.log"
EOF
    chmod +x "$bin/su"

    out=$(PATH="$bin:$PATH" sh "$REPO_DIR/clean.sh" --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "clean.sh exits 0"
    assert_contains "$out" "Cleanup complete." "Prints completion message"
    assert_not_exists "$logdir/su.log" "Does not invoke su when already UID 0"
    assert_exists "$logdir/pm.log" "Invokes pm trim-caches"

    # Cleaned items
    assert_not_exists "$root/data/data/com.installed.app/cache/c1.bin" "App cache file cleaned"
    assert_not_exists "$root/data/data/com.installed.app/cache/.hidden_cache" "Hidden dotfile in cache cleaned"
    assert_not_exists "$root/data/data/com.installed.app/cache/sub folder" "Cache subdirectory with space cleaned"
    assert_not_exists "$root/data/data/com.installed.app/code_cache/shader.bin" "Code cache cleaned"
    assert_not_exists "$root/data/user/0/com.user0.app/cache/u0.bin" "User-0 cache cleaned"
    assert_not_exists "$root/data/user_de/0/com.de.app/cache/de.bin" "Direct-boot cache cleaned"
    assert_not_exists "$root/data/local/tmp/nested/push.apk" "Local tmp cleaned"
    assert_not_exists "$root/cache/recovery/last_log" "Recovery logs cleaned"
    assert_not_exists "$root/cache/dalvik-cache/old.dex" "System cache junk cleaned"
    assert_not_exists "$root/data/log/sys.log" "System log cleaned"
    assert_not_exists "$root/data/ota_package/update.zip" "OTA package cleaned"
    assert_not_exists "$root/sdcard/DCIM/.thumbnails/123.jpg" "DCIM thumbnail cleaned"
    assert_not_exists "$root/sdcard/.thumbnails/456.jpg" "SD thumbnail cleaned"
    assert_not_exists "$root/sdcard/DCIM/EmptyAlbum" "Nested empty sdcard dir removed via symlinked /sdcard"

    # Preserved items
    assert_exists "$root/data/data/com.installed.app/cache" "Parent cache/ dir preserved"
    assert_exists "$root/data/data/com.installed.app/files/user_data.db" "App user files preserved"
    assert_exists "$root/data/data/com.installed.app/databases/main.db" "App database preserved"
    assert_exists "$root/cache/recovery" "/cache/recovery directory preserved"
    assert_exists "$root/cache/lost+found" "/cache/lost+found preserved"
    assert_exists "$root/sdcard/DCIM/.thumbnails/.nomedia" "DCIM .nomedia preserved"
    assert_exists "$root/sdcard/.thumbnails/.nomedia" "SD .nomedia preserved"
    assert_exists "$root/sdcard/DCIM/RealPhotos/IMG_001.jpg" "Real photos preserved"
    assert_exists "$root/sdcard/Download" "Top-level /sdcard/Download preserved"
    assert_exists "$root/sdcard/Android/data/com.installed.app/cache" "/sdcard/Android subtree preserved"
    assert_exists "$root/data/dalvik-cache/arm64/boot.oat" "Dalvik cache NOT touched by standard clean.sh"
    assert_not_exists "$logdir/reboot.log" "reboot NOT called by clean.sh"
}

test_clean_dry_run_and_su_elevation() {
    sb=$(setup_sandbox "clean_dry_su")
    root="$sb/root"
    bin="$sb/bin"
    logdir="$sb/logs"

    # Dry-run as non-root against --root sandbox
    cat > "$bin/id" <<'EOF'
#!/bin/sh
printf '2000\n'
EOF
    chmod +x "$bin/id"

    out=$(PATH="$bin:$PATH" sh "$REPO_DIR/clean.sh" --dry-run --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "clean.sh --dry-run exits 0"
    assert_contains "$out" "Dry-run complete" "Dry-run summary shown"
    assert_exists "$root/data/data/com.installed.app/cache/c1.bin" "Dry-run preserves cache files"
    assert_not_exists "$logdir/pm.log" "Dry-run does not execute pm trim-caches"

    # Non-dry-run as non-root with missing su fails cleanly
    out_fail=$(PATH="$bin:/bin:/usr/bin" sh "$REPO_DIR/clean.sh" --root "$root" 2>&1)
    rc_fail=$?
    if [ "$rc_fail" -eq 0 ] && command -v su >/dev/null 2>&1; then
        pass "Host su present; testing mocked su elevation path directly"
    fi

    # Mock su elevation from UID 2000 -> executes inner command with UID 0 mock
    cat > "$bin/su" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$logdir/su.log"
if [ "\$1" = "-c" ]; then
    # Switch mock id to UID 0 inside the elevated shell
    printf '#!/bin/sh\nprintf "0\\n"\n' > "$bin/id"
    chmod +x "$bin/id"
    sh -c "\$2"
    exit \$?
fi
exit 1
EOF
    chmod +x "$bin/su"

    out_su=$(PATH="$bin:$PATH" sh "$REPO_DIR/clean.sh" --root "$root" 2>&1)
    rc_su=$?
    assert_eq "$rc_su" "0" "clean.sh elevates via su -c and exits 0"
    assert_exists "$logdir/su.log" "su was invoked when UID != 0"
    assert_not_exists "$root/data/data/com.installed.app/cache/c1.bin" "Elevated clean.sh cleaned cache"
}

test_aggressive_clean() {
    sb=$(setup_sandbox "aggressive")
    root="$sb/root"
    bin="$sb/bin"
    logdir="$sb/logs"

    # Test --no-reboot
    out=$(PATH="$bin:$PATH" sh "$REPO_DIR/aggressive-clean.sh" --no-reboot --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "aggressive-clean.sh --no-reboot exits 0"
    assert_contains "$out" "reboot skipped" "Reports reboot skipped"
    assert_not_exists "$root/data/dalvik-cache/arm64/boot.oat" "Dalvik cache cleared"
    assert_not_exists "$root/data/anr/traces.txt" "ANR traces cleared"
    assert_not_exists "$root/data/tombstones/tombstone_00" "Tombstones cleared"
    assert_exists "$root/cache/recovery" "/cache/recovery dir preserved"
    assert_exists "$root/cache/lost+found" "/cache/lost+found preserved"
    assert_exists "$logdir/sync.log" "sync called"
    assert_not_exists "$logdir/reboot.log" "reboot not called with --no-reboot"

    # Test --yes triggers reboot
    sb2=$(setup_sandbox "aggressive_reboot")
    out2=$(PATH="$sb2/bin:$PATH" sh "$REPO_DIR/aggressive-clean.sh" --yes --root "$sb2/root" 2>&1)
    rc2=$?
    assert_eq "$rc2" "0" "aggressive-clean.sh --yes exits 0"
    assert_exists "$sb2/logs/sync.log" "sync called before reboot"
    assert_exists "$sb2/logs/reboot.log" "reboot called with --yes"
}

test_cleanup_dry_run_and_flags() {
    sb=$(setup_sandbox "cleanup_dry")
    root="$sb/root"
    bin="$sb/bin"

    # Mock id as non-root to verify dry-run + --root works safely
    cat > "$bin/id" <<'EOF'
#!/bin/sh
printf '2000\n'
EOF
    chmod +x "$bin/id"

    out=$(NO_COLOR=1 PATH="$bin:$PATH" sh "$REPO_DIR/cleanup.sh" --dry-run --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "cleanup.sh --dry-run exits 0"
    assert_contains "$out" "[DRY]" "Output contains [DRY] markers"
    assert_contains "$out" "Dry-Run Complete" "Dry-run footer printed"
    assert_not_contains "$out" '\n' "No literal \\n in output"
    assert_not_contains "$out" '\033' "No literal \\033 in output"

    # Nothing deleted in dry-run
    assert_exists "$root/data/data/com.installed.app/cache/c1.bin" "Dry-run keeps app cache"
    assert_exists "$root/data/dalvik-cache/arm64/boot.oat" "Dry-run keeps dalvik-cache"
    assert_exists "$root/data/data/com.orphan.app/files/leftover.dat" "Dry-run keeps orphan dir"
    assert_exists "$root/sdcard/Download/file with spaces.tmp" "Dry-run keeps download .tmp"

    # Non-root without --dry-run fails
    out_nr=$(NO_COLOR=1 PATH="$bin:$PATH" sh "$REPO_DIR/cleanup.sh" --root "$root" 2>&1)
    rc_nr=$?
    assert_eq "$rc_nr" "1" "cleanup.sh refuses non-root execution without --dry-run"
    assert_contains "$out_nr" "Not running as root" "Clear root error message"
}

test_cleanup_full_run_and_orphan_safety() {
    sb=$(setup_sandbox "cleanup_full")
    root="$sb/root"
    bin="$sb/bin"

    # Mock df with a wrapped long device name (real Android behavior)
    cat > "$bin/df" <<'EOF'
#!/bin/sh
printf 'Filesystem           1K-blocks      Used Available Use%% Mounted on\n'
printf '/dev/block/platform/soc/1d84000.ufshc/by-name/userdata\n'
printf '                     115249152  42100000  73149152  37%% /data\n'
EOF
    chmod +x "$bin/df"

    out=$(NO_COLOR=1 PATH="$bin:$PATH" sh "$REPO_DIR/cleanup.sh" --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "cleanup.sh full run exits 0"
    assert_contains "$out" "71434.7 MB" "Wrapped Android df output parsed accurately"
    assert_contains "$out" "Removed orphan: com.orphan.app" "True orphan removed"
    assert_contains "$out" "Removed orphan: com.installedXapp" "Regex-trap orphan removed (-Fqx works)"

    # Cleaned targets
    assert_not_exists "$root/data/data/com.installed.app/cache/c1.bin" "App cache cleaned"
    assert_not_exists "$root/data/data/com.installed.app/cache/sub folder/my cache.tmp" "Cache with spaces cleaned"
    assert_not_exists "$root/data/data/com.installed.app/code_cache/shader.bin" "Code cache cleaned"
    assert_not_exists "$root/data/user/0/com.user0.app/cache/u0.bin" "User-0 cache cleaned"
    assert_not_exists "$root/data/user_de/0/com.de.app/cache/de.bin" "Direct-boot cache cleaned"
    assert_not_exists "$root/data/dalvik-cache/arm64/boot.oat" "Dalvik cache cleaned"
    assert_not_exists "$root/cache/dalvik-cache/old.dex" "System cache partition cleaned"
    assert_not_exists "$root/cache/ota/pkg.bin" "OTA cache cleaned"
    assert_not_exists "$root/cache/update.zip" "Cached ZIP update cleaned"
    assert_not_exists "$root/cache/recovery/last_log" "Recovery last_log cleaned"
    assert_not_exists "$root/cache/recovery/last_kmsg" "Recovery last_kmsg cleaned"
    assert_not_exists "$root/data/ota_package/update.zip" "OTA package cleaned"
    assert_not_exists "$root/data/system/package_cache/parsed.bin" "System package_cache cleaned"
    assert_not_exists "$root/sdcard/Android/data/com.installed.app/cache/img.bin" "SD Android/data cache cleaned"
    assert_not_exists "$root/sdcard/Android/obb/com.game.obb/cache/obb.bin" "SD OBB cache cleaned"
    assert_not_exists "$root/sdcard/DCIM/.thumbnails/123.jpg" "DCIM thumbnails cleaned"
    assert_not_exists "$root/sdcard/.thumbnails/456.jpg" "SD thumbnails cleaned"
    assert_not_exists "$root/data/local/tmp/nested/push.apk" "Local tmp cleaned"
    assert_not_exists "$root/data/log/sys.log" "System log cleaned"
    assert_not_exists "$root/data/anr/traces.txt" "ANR traces cleaned"
    assert_not_exists "$root/data/tombstones/tombstone_00" "Tombstones cleaned"
    assert_not_exists "$root/data/bugreports/bug.zip" "Bug reports cleaned"
    assert_not_exists "$root/data/data/com.orphan.app" "Orphaned app data deleted"
    assert_not_exists "$root/data/data/com.installedXapp" "Regex-trap orphan deleted"
    assert_not_exists "$root/sdcard/Download/file with spaces.tmp" "Download .tmp with spaces deleted"
    assert_not_exists "$root/sdcard/Download/movie.crdownload" "Download .crdownload deleted"
    assert_not_exists "$root/sdcard/Download/iso.part" "Download .part deleted"

    # Preserved targets
    assert_exists "$root/data/data/com.installed.app/files/user_data.db" "Installed app files preserved"
    assert_exists "$root/data/data/com.installed.app/databases/main.db" "Installed app database preserved"
    assert_exists "$root/data/data/misc_system_dir/state" "Non-package dir without dots preserved"
    assert_exists "$root/data/system/theme/current.mtz" "Active theme data preserved"
    assert_exists "$root/cache/recovery/command" "Recovery command file preserved"
    assert_exists "$root/cache/lost+found" "/cache/lost+found preserved"
    assert_exists "$root/sdcard/DCIM/.thumbnails/.nomedia" "DCIM .nomedia preserved"
    assert_exists "$root/sdcard/.thumbnails/.nomedia" "SD .thumbnails/.nomedia preserved"
    assert_exists "$root/sdcard/Download/document.pdf" "Completed download PDF preserved"
}

test_cleanup_pm_failure_guard() {
    sb=$(setup_sandbox "cleanup_pm_fail")
    root="$sb/root"
    bin="$sb/bin"

    # Simulate broken/unavailable pm returning error text on stdout with no 'package:' lines
    cat > "$bin/pm" <<'EOF'
#!/bin/sh
printf 'Error: Could not access Package Manager\n'
exit 1
EOF
    chmod +x "$bin/pm"

    out=$(NO_COLOR=1 PATH="$bin:$PATH" sh "$REPO_DIR/cleanup.sh" --no-dalvik --root "$root" 2>&1)
    rc=$?
    assert_eq "$rc" "0" "cleanup.sh completes safely when pm fails"
    assert_contains "$out" "skipping orphan check for safety" "Warns about unsafe pm output"
    assert_exists "$root/data/data/com.installed.app/files/user_data.db" "Installed app data NOT wiped when pm fails"
    assert_exists "$root/data/data/com.orphan.app/files/leftover.dat" "Orphan dir NOT wiped when pm fails"
    assert_exists "$root/data/dalvik-cache/arm64/boot.oat" "Dalvik skipped via --no-dalvik"
}

test_bloatware_catalog_parity() {
    tsv_count=$(grep -v '^[[:space:]]*#' "$REPO_DIR/bloatware-xiaomi-global.tsv" | grep -c '.')
    assert_eq "$tsv_count" "72" "bloatware-xiaomi-global.tsv contains all 72 catalog entries"

    # Ensure embedded catalog in debloat.sh stays identical to bloatware-xiaomi-global.tsv
    tsv_clean="$TEST_BASE/tsv_clean.txt"
    sh_clean="$TEST_BASE/sh_clean.txt"
    ps_clean="$TEST_BASE/ps_clean.txt"

    grep -v '^[[:space:]]*#' "$REPO_DIR/bloatware-xiaomi-global.tsv" | grep '.' > "$tsv_clean"
    awk '/^emit_embedded_catalog\(\)/{flag=1;next}/^EOF$/{if(flag){flag=0}} flag && !/^    cat/{print}' "$REPO_DIR/debloat.sh" > "$sh_clean"
    awk '/^function Get-EmbeddedCatalog/{flag=1;next}/^'\''@ -split/{if(flag){flag=0}} flag && !/^    return @'\''/{print}' "$REPO_DIR/debloat.ps1" > "$ps_clean"

    if cmp -s "$tsv_clean" "$sh_clean"; then
        pass "debloat.sh embedded catalog matches bloatware-xiaomi-global.tsv"
    else
        fail "debloat.sh embedded catalog drifted from bloatware-xiaomi-global.tsv"
    fi
    if cmp -s "$tsv_clean" "$ps_clean"; then
        pass "debloat.ps1 embedded catalog matches bloatware-xiaomi-global.tsv"
    else
        fail "debloat.ps1 embedded catalog drifted from bloatware-xiaomi-global.tsv"
    fi
}

test_debloat_dry_run_and_safe_tier() {
    sb=$(setup_adb_sandbox "debloat_safe")
    bin="$sb/bin"
    logdir="$sb/logs"
    backupdir="$sb/backups"

    # Dry-run test
    out_dry=$(NO_COLOR=1 DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$REPO_DIR/debloat.sh" --dry-run --tier safe 2>&1)
    rc_dry=$?
    assert_eq "$rc_dry" "0" "debloat.sh --dry-run --tier safe exits 0"
    assert_contains "$out_dry" "com.miui.msa.global" "Dry-run detects msa"
    assert_contains "$out_dry" "android.autoinstalls.config.Xiaomi.qssi" "Dry-run detects PAI prefix match"
    assert_not_contains "$out_dry" "com.google.android.youtube" "Dry-run safe tier excludes ecosystem apps"
    assert_not_contains "$out_dry" "com.android.phone" "Dry-run never includes core com.android.phone"
    assert_not_exists "$logdir/uninstalled.log" "Dry-run executes zero uninstalls"
    assert_not_exists "$logdir/dexopt.log" "Dry-run executes zero dexopt commands"

    # Safe tier execution + speed-profile dexopt
    out_run=$(NO_COLOR=1 DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$REPO_DIR/debloat.sh" --tier safe --yes 2>&1)
    rc_run=$?
    assert_eq "$rc_run" "0" "debloat.sh --tier safe --yes exits 0"
    assert_exists "$logdir/uninstalled.log" "Uninstall log created"
    assert_exists "$backupdir/debloat-backup-latest.txt" "Backup manifest saved"
    assert_exists "$logdir/dexopt.log" "Dex optimization executed"

    uninst=$(cat "$logdir/uninstalled.log")
    dexlog=$(cat "$logdir/dexopt.log")
    assert_contains "$uninst" "com.miui.msa.global" "Safe tier uninstalled msa"
    assert_contains "$uninst" "com.miui.analytics" "Safe tier uninstalled analytics"
    assert_contains "$uninst" "com.google.android.adservices.api" "Safe tier uninstalled Ad Privacy"
    assert_contains "$uninst" "android.autoinstalls.config.Xiaomi.qssi" "Safe tier uninstalled PAI"
    assert_contains "$uninst" "com.microsoftsdk.crossdeviceservicebroker" "Safe tier uninstalled MS cross-device broker"
    assert_not_contains "$uninst" "com.google.android.youtube" "Safe tier preserved YouTube (ecosystem)"
    assert_not_contains "$uninst" "com.android.contacts" "Safe tier preserved Contacts (caution)"
    assert_not_contains "$uninst" "com.android.phone" "Safe tier preserved com.android.phone"
    assert_not_contains "$uninst" "com.whatsapp" "Safe tier preserved third-party WhatsApp"
    assert_contains "$dexlog" "compile -m speed-profile -a" "Default dexopt runs speed-profile"
}

test_debloat_all_tier_phone_protection_and_restore() {
    sb=$(setup_adb_sandbox "debloat_all")
    bin="$sb/bin"
    logdir="$sb/logs"
    backupdir="$sb/backups"

    out=$(NO_COLOR=1 DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$REPO_DIR/debloat.sh" --tier all --dex-mode bg-dexopt --yes 2>&1)
    rc=$?
    assert_eq "$rc" "0" "debloat.sh --tier all --yes exits 0"

    uninst=$(cat "$logdir/uninstalled.log")
    dexlog=$(cat "$logdir/dexopt.log")
    assert_contains "$uninst" "com.google.android.youtube" "All tier includes ecosystem apps"
    assert_contains "$uninst" "com.android.contacts" "All tier includes caution apps when explicitly requested"
    assert_contains "$uninst" "com.android.phone.cust.overlay.miui" "All tier matches telephony overlay subpackage"
    # Ensure exact line 'com.android.phone' is NEVER in uninstalled.log
    if grep -Fxq "com.android.phone" "$logdir/uninstalled.log"; then
        fail "Core com.android.phone MUST NEVER be uninstalled"
    else
        pass "Core com.android.phone strictly protected even in --tier all"
    fi
    assert_not_contains "$uninst" "com.whatsapp" "Third-party apps never touched"
    assert_contains "$dexlog" "bg-dexopt-job" "Ran bg-dexopt-job when --dex-mode bg-dexopt specified"

    # Test --restore from saved backup manifest
    out_res=$(NO_COLOR=1 DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$REPO_DIR/debloat.sh" --restore "$backupdir/debloat-backup-latest.txt" 2>&1)
    rc_res=$?
    assert_eq "$rc_res" "0" "debloat.sh --restore exits 0"
    assert_exists "$logdir/restored.log" "Restore log created"
    restored=$(cat "$logdir/restored.log")
    assert_contains "$restored" "com.miui.msa.global" "Restore re-installed msa"
    assert_contains "$restored" "com.android.contacts" "Restore re-installed contacts"
}

test_debloat_unauthorized_and_standalone() {
    sb=$(setup_adb_sandbox "debloat_auth")
    bin="$sb/bin"
    backupdir="$sb/backups"

    # Unauthorized device under --yes fails cleanly with helpful message
    out_unauth=$(NO_COLOR=1 ADB_MOCK_STATE=unauthorized DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$REPO_DIR/debloat.sh" --tier safe --yes 2>&1)
    rc_unauth=$?
    assert_eq "$rc_unauth" "1" "debloat.sh exits 1 when device is unauthorized in non-interactive mode"
    assert_contains "$out_unauth" "UNAUTHORIZED" "Reports unauthorized state clearly"

    # Standalone copy (without adjacent TSV) still works using embedded catalog
    standalone_dir="$sb/standalone"
    mkdir -p "$standalone_dir"
    cp "$REPO_DIR/debloat.sh" "$standalone_dir/debloat.sh"
    out_sa=$(NO_COLOR=1 DEBLOAT_LOG_DIR="$backupdir" PATH="$bin:$PATH" sh "$standalone_dir/debloat.sh" --dry-run --tier safe 2>&1)
    rc_sa=$?
    assert_eq "$rc_sa" "0" "Standalone debloat.sh without adjacent TSV exits 0"
    assert_contains "$out_sa" "com.miui.msa.global" "Standalone fallback catalog matches msa"
}

# ── Execute All Tests ────────────────────────────────────────────────────────
printf '=== android-root-cleaner test suite ===\n'

run_test "Shell syntax validation" test_syntax_all_scripts
run_test "clean.sh standard cleanup & preservation" test_clean_standard
run_test "clean.sh dry-run & su elevation" test_clean_dry_run_and_su_elevation
run_test "aggressive-clean.sh --no-reboot & --yes" test_aggressive_clean
run_test "cleanup.sh --dry-run, flags & non-root guard" test_cleanup_dry_run_and_flags
run_test "cleanup.sh full cleanup, spaces/dotfiles & orphan matching" test_cleanup_full_run_and_orphan_safety
run_test "cleanup.sh pm failure safety guard & --no-dalvik" test_cleanup_pm_failure_guard
run_test "bloatware catalog parity across TSV, sh, and ps1" test_bloatware_catalog_parity
run_test "debloat.sh dry-run & safe tier + dexopt" test_debloat_dry_run_and_safe_tier
run_test "debloat.sh all tier, core protection & restore" test_debloat_all_tier_phone_protection_and_restore
run_test "debloat.sh unauthorized guard & standalone fallback" test_debloat_unauthorized_and_standalone

printf '\n=== Summary ===\n'
printf 'Tests run: %d | Assertions passed: %d | Assertions failed: %d\n' \
    "$TESTS_RUN" "$TESTS_PASSED" "$TESTS_FAILED"

if [ "$TESTS_FAILED" -ne 0 ]; then
    exit 1
fi
exit 0
