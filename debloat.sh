#!/usr/bin/env sh
# ==============================================================================
# debloat.sh — Xiaomi Global (MIUI / HyperOS) ADB Debloater & Dex Optimizer
#
# Beginner-friendly, NO-ROOT script to run from macOS or Linux (or Git Bash/WSL).
# Connects to your Xiaomi phone over ADB, safely uninstalls bloatware for user 0
# (reversible anytime via --restore), and runs ART/Dex bytecode optimization.
#
# Usage:
#   sh debloat.sh                        # Guided interactive mode
#   sh debloat.sh --tier safe            # Remove Safe bloatware + speed-profile dexopt
#   sh debloat.sh --tier ecosystem       # Remove Safe + Optional Ecosystem apps
#   sh debloat.sh --tier all             # Remove Safe + Ecosystem + Caution (with warning)
#   sh debloat.sh --dry-run --tier safe  # Preview what would be removed
#   sh debloat.sh --dex-only             # Only run ART/Dex optimization
#   sh debloat.sh --restore <file|pkg>   # Restore previously uninstalled package(s)
# ==============================================================================

set -u

SCRIPT_DIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd || pwd)

TIER=""
DRY_RUN=0
DEX_MODE="speed-profile"
DEX_ONLY=0
RESTORE_TARGET=""
RESTORE_MODE=0
SERIAL=""
AUTO_YES=0
CATALOG_PATH=""
BACKUP_DIR="${DEBLOAT_LOG_DIR:-${HOME:-/tmp}/.android-root-cleaner}"
ADB_BIN=""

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

info()    { printf '%b\n' "${CYAN}[INFO]${RESET}  $1"; }
ok()      { printf '%b\n' "${GREEN}[DONE]${RESET}  $1"; }
drylog()  { printf '%b\n' "${CYAN}[DRY] ${RESET}  $1"; }
warn()    { printf '%b\n' "${YELLOW}[WARN]${RESET}  $1"; }
err()     { printf '%b\n' "${RED}[ERR] ${RESET}  $1" >&2; }
divider() { printf '%b\n' "${BOLD}──────────────────────────────────────────────────────────${RESET}"; }

usage() {
    cat <<'EOF'
Usage: sh debloat.sh [options]

Xiaomi Global (MIUI / HyperOS) ADB Debloater & Dex Optimizer (No Root Needed)

Options:
  --tier MODE       Debloat tier: safe | ecosystem | all
                    - safe:      Ads, telemetry, OEM/Meta/Microsoft bloat (recommended)
                    - ecosystem: safe + optional Google/Xiaomi ecosystem apps
                    - all:       safe + ecosystem + caution (Dialer, SMS, Gallery, etc.)
  --safe            Shortcut for --tier safe
  --ecosystem       Shortcut for --tier ecosystem
  --all             Shortcut for --tier all
  --dex-only        Skip debloating and only run ART/Dex optimization
  --dex-mode MODE   Dex optimization mode: speed-profile (default) | speed | bg-dexopt | none
  --no-dexopt       Skip ART/Dex optimization (same as --dex-mode none)
  -n, --dry-run     Preview matched apps without uninstalling or running dexopt
  --restore TARGET  Restore package(s) from a backup manifest file or a single package name
  -s, --serial ID   Target a specific ADB device serial
  --catalog FILE    Use a custom TSV bloatware catalog file
  -y, --yes         Skip confirmation prompts (for automation)
  -h, --help        Show this help message

Examples:
  sh debloat.sh
  sh debloat.sh --dry-run --tier safe
  sh debloat.sh --tier safe --yes
  sh debloat.sh --dex-only --dex-mode speed
  sh debloat.sh --restore ~/.android-root-cleaner/debloat-backup-latest.txt
EOF
}

# ── Parse arguments ──────────────────────────────────────────────────────────
while [ "$#" -gt 0 ]; do
    case "$1" in
        --tier)
            shift
            if [ "$#" -eq 0 ] || [ -z "$1" ]; then
                err "--tier requires one of: safe, ecosystem, all"
                exit 1
            fi
            TIER="$1"
            ;;
        --tier=*)
            TIER="${1#--tier=}"
            ;;
        --safe)
            TIER="safe"
            ;;
        --ecosystem)
            TIER="ecosystem"
            ;;
        --all)
            TIER="all"
            ;;
        --dex-only)
            DEX_ONLY=1
            ;;
        --dex-mode)
            shift
            if [ "$#" -eq 0 ] || [ -z "$1" ]; then
                err "--dex-mode requires one of: speed-profile, speed, bg-dexopt, none"
                exit 1
            fi
            DEX_MODE="$1"
            ;;
        --dex-mode=*)
            DEX_MODE="${1#--dex-mode=}"
            ;;
        --no-dexopt)
            DEX_MODE="none"
            ;;
        -n|--dry-run)
            DRY_RUN=1
            ;;
        --restore)
            RESTORE_MODE=1
            if [ "$#" -gt 1 ]; then
                case "$2" in
                    -*) ;;
                    *) shift; RESTORE_TARGET="$1" ;;
                esac
            fi
            ;;
        --restore=*)
            RESTORE_MODE=1
            RESTORE_TARGET="${1#--restore=}"
            ;;
        -s|--serial)
            shift
            if [ "$#" -eq 0 ] || [ -z "$1" ]; then
                err "--serial requires a device serial"
                exit 1
            fi
            SERIAL="$1"
            ;;
        --serial=*)
            SERIAL="${1#--serial=}"
            ;;
        --catalog)
            shift
            if [ "$#" -eq 0 ] || [ -z "$1" ]; then
                err "--catalog requires a file path"
                exit 1
            fi
            CATALOG_PATH="$1"
            ;;
        --catalog=*)
            CATALOG_PATH="${1#--catalog=}"
            ;;
        -y|--yes)
            AUTO_YES=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            err "Unknown option: $1"
            usage >&2
            exit 1
            ;;
    esac
    shift
done

if [ -n "$TIER" ]; then
    case "$TIER" in
        safe|ecosystem|all) ;;
        *)
            err "Invalid --tier '$TIER'. Expected: safe, ecosystem, or all."
            exit 1
            ;;
    esac
fi

case "$DEX_MODE" in
    speed-profile|speed|bg-dexopt|none) ;;
    *)
        err "Invalid --dex-mode '$DEX_MODE'. Expected: speed-profile, speed, bg-dexopt, or none."
        exit 1
        ;;
esac

# ── Locate ADB binary ────────────────────────────────────────────────────────
find_adb() {
    if command -v adb >/dev/null 2>&1; then
        ADB_BIN=$(command -v adb)
        return 0
    fi
    for candidate in \
        "/opt/homebrew/bin/adb" \
        "/usr/local/bin/adb" \
        "${HOME:-}/Library/Android/sdk/platform-tools/adb" \
        "${HOME:-}/Android/Sdk/platform-tools/adb" \
        "/usr/bin/adb"
    do
        if [ -x "$candidate" ]; then
            ADB_BIN="$candidate"
            return 0
        fi
    done
    return 1
}

print_adb_install_help() {
    err "ADB (Android Debug Bridge) was not found on this computer."
    printf '\n'
    printf 'Install Android Platform Tools first, then re-run this script:\n'
    printf '  - macOS (Homebrew):     brew install android-platform-tools\n'
    printf '  - Ubuntu / Debian:      sudo apt update && sudo apt install -y android-tools-adb\n'
    printf '  - Fedora:               sudo dnf install -y android-tools\n'
    printf '  - Arch Linux:           sudo pacman -S android-tools\n'
    printf '  - Or download ZIP from: https://developer.android.com/tools/releases/platform-tools\n\n'
}

adb_cmd() {
    if [ -n "$SERIAL" ]; then
        "$ADB_BIN" -s "$SERIAL" "$@"
    else
        "$ADB_BIN" "$@"
    fi
}

print_phone_setup_guide() {
    printf '\n'
    printf '%b\n' "${BOLD}How to enable USB Debugging on your Xiaomi phone:${RESET}"
    printf '  1. Open Settings -> About phone\n'
    printf '  2. Tap "OS version" (HyperOS) or "MIUI version" 7 times until it says you are a developer\n'
    printf '  3. Go to Settings -> Additional settings -> Developer options\n'
    printf '  4. Turn ON "USB debugging"\n'
    printf '  5. (Recommended on Xiaomi) Also turn ON "USB debugging (Security settings)"\n'
    printf '  6. Connect your phone via USB cable (choose "File Transfer / Android Auto" if asked)\n'
    printf '  7. Tap "Allow" on the "Allow USB debugging?" popup on your phone screen\n\n'
}

# ── Connect & authorize device ───────────────────────────────────────────────
ensure_device_connected() {
    "$ADB_BIN" start-server >/dev/null 2>&1 || true

    while :; do
        raw_devices=$("$ADB_BIN" devices 2>/dev/null | tr -d '\r' | awk 'NR > 1 && NF >= 2 { print $1 "\t" $2 }')

        if [ -n "$SERIAL" ]; then
            dev_state=$(printf '%s\n' "$raw_devices" | awk -v s="$SERIAL" -F'\t' '$1 == s { print $2; exit }')
            if [ "$dev_state" = "device" ]; then
                return 0
            elif [ "$dev_state" = "unauthorized" ]; then
                warn "Device '$SERIAL' is connected but UNAUTHORIZED."
                printf 'Check your phone screen, tick "Always allow from this computer", and tap Allow.\n'
            elif [ -n "$dev_state" ]; then
                warn "Device '$SERIAL' is currently in state: $dev_state"
            else
                warn "Device '$SERIAL' was not found."
            fi
        else
            ready_list=$(printf '%s\n' "$raw_devices" | awk -F'\t' '$2 == "device" { print $1 }')
            unauth_list=$(printf '%s\n' "$raw_devices" | awk -F'\t' '$2 == "unauthorized" { print $1 }')
            ready_count=$(printf '%s\n' "$ready_list" | grep -c '.' || true)

            if [ "$ready_count" -eq 1 ]; then
                SERIAL=$(printf '%s\n' "$ready_list" | head -n 1)
                return 0
            elif [ "$ready_count" -gt 1 ]; then
                if [ "$AUTO_YES" -eq 1 ] || [ ! -t 0 ]; then
                    err "Multiple ADB devices detected. Re-run with --serial <ID>:"
                    printf '%s\n' "$ready_list" >&2
                    exit 1
                fi
                info "Multiple connected devices found:"
                idx=1
                for dev in $ready_list; do
                    printf '  [%d] %s\n' "$idx" "$dev"
                    idx=$((idx + 1))
                done
                printf 'Select device number [1]: '
                read -r dev_choice
                [ -z "$dev_choice" ] && dev_choice=1
                SERIAL=$(printf '%s\n' "$ready_list" | sed -n "${dev_choice}p")
                if [ -n "$SERIAL" ]; then
                    return 0
                fi
                err "Invalid selection."
                exit 1
            elif [ -n "$unauth_list" ]; then
                warn "Phone detected (state: UNAUTHORIZED), waiting for ADB permission!"
                printf 'Look at your phone screen -> check "Always allow from this computer" -> tap Allow.\n'
            else
                warn "No Xiaomi / Android device detected over ADB."
                print_phone_setup_guide
            fi
        fi

        if [ "$AUTO_YES" -eq 1 ] || [ ! -t 0 ]; then
            err "No authorized ADB device available. Enable USB debugging, accept the prompt, and try again."
            exit 1
        fi

        printf 'Press Enter to re-check connection (or type q + Enter to quit): '
        read -r retry_ans
        case "$retry_ans" in
            q|Q) exit 1 ;;
        esac
    done
}

# ── Embedded fallback catalog (mirrors bloatware-xiaomi-global.tsv) ──────────
emit_embedded_catalog() {
    cat <<'EOF'
safe	Ad Privacy	com.google.android.adservices.api,com.google.android.adservices.*	Google Privacy Sandbox ad topics and measurement APIs
safe	AI Services	com.miui.aiservice	Xiaomi on-device AI features backend
safe	AI Subtitles	com.xiaomi.aiasst.vision	Real-time AI captions/subtitles for audio and video
safe	Analytics	com.miui.analytics	Xiaomi usage and telemetry data collection
safe	Android Setup	com.google.android.setupwizard	Initial device setup wizard (only needed after factory reset)
safe	Android Switch	com.google.android.apps.restore,com.google.android.apps.pixelmigrate,com.google.android.apps.setupwizard.searchselector	Data transfer/migration from an old phone
safe	App finder	com.miui.appfinder	Xiaomi app search tool
safe	App vault	com.miui.globalminusscreen	Xiaomi home-screen left-page widgets and shortcuts
safe	Bullet screen notifications	com.miui.barrage	Floating bullet notifications while gaming or watching video
safe	Cleaner	com.miui.cleaner	Xiaomi storage/junk cleaner (contains ads/telemetry)
safe	Google Events Service	com.google.android.events.*	Google background events system component
safe	Cross-Device Service Broker	com.microsoftsdk.crossdeviceservicebroker,com.microsoftsdk.crossdevice*	Microsoft cross-device SDK broker for Link to Windows
safe	Device Integration Service	com.microsoft.deviceintegrationservice,com.microsoft.crossdevice*	Microsoft Phone Link / Link to Windows OS integration
safe	Digital Wellbeing	com.google.android.apps.wellbeing	Screen time, app timers, and focus mode
safe	Feedback	com.miui.bugreport	Send bug reports and feedback to Xiaomi
safe	Game Center	com.xiaomi.glb	Xiaomi games hub and launcher
safe	GetApps	com.xiaomi.mipicks	Xiaomi app store
safe	Google One Time Init	com.google.android.onetimeinitializer	One-time Google initialization tasks after setup
safe	Google Partner Setup	com.google.android.partnersetup	Partner/OEM setup and configuration for Google services
safe	Google TV	com.google.android.videos	Google TV app for movies and shows
safe	Heart rate	com.mi.healthglobal	Xiaomi Health / heart-rate measurement
safe	Hey Google Hotword	com.android.hotwordenrollment.xgoogle,com.google.android.hotwordenrollment.xgoogle	Hey Google voice trigger enrollment
safe	Link to Windows	com.microsoft.appmanager	Link your phone to a Windows PC (Phone Link)
safe	Market Feedback Agent	com.google.android.feedback	Google Play feedback and survey agent
safe	MConnService	com.miui.vsimcore	Xiaomi virtual SIM / roaming connectivity service
safe	Meta App Installer	com.facebook.system	Meta/Facebook preinstalled app installer stub
safe	Meta App Manager	com.facebook.appmanager	Meta preinstalled app updater and manager
safe	Meta Services	com.facebook.services	Meta background services for Facebook apps
safe	Mi Browser	com.mi.globalbrowser	Xiaomi web browser
safe	Mi Video	com.miui.videoplayer	Xiaomi video player
safe	msa	com.miui.msa.global	MIUI System Ads (MSA) ad delivery daemon
safe	Music	com.miui.player	Xiaomi music player
safe	OK Google Hotword	com.android.hotwordenrollment.okgoogle,com.google.android.hotwordenrollment.okgoogle	OK Google voice trigger enrollment
safe	PAI (Play Auto Installs)	android.autoinstalls.config.*	Auto-installs OEM/carrier partner apps during setup
safe	Quick ball	com.miui.touchassistant	Floating shortcut ball
safe	Services & feedback	com.miui.miservice	Xiaomi help, support, and feedback app
safe	System parental controls	com.google.android.gms.supervision	Google Family Link system parental controls
safe	Xiaomi HyperAI Engine	com.xiaomi.aicr	HyperAI background engine for Xiaomi AI features
safe	XRCB	com.qualcomm.qti.xrcb	Qualcomm XR (extended reality) component
safe	XRVD	com.qualcomm.qti.xrvd.service	Qualcomm XR video/display diagnostic service
safe	Yellow pages	com.miui.yellowpage	Xiaomi caller ID and business directory
ecosystem	Android Accessibility Suite	com.google.android.marvin.talkback	Google TalkBack and accessibility suite
ecosystem	Android Auto	com.google.android.projection.gearhead	Phone projection to car head units
ecosystem	Android System Intelligence	com.google.android.as	Smart suggestions, Now Playing, Live Caption, Smart Reply
ecosystem	Backup	com.miui.backup	Xiaomi local backup and restore
ecosystem	Bokeh	com.miui.extraphoto	Camera portrait/background-blur effects
ecosystem	Chrome	com.android.chrome	Google Chrome web browser
ecosystem	Cloud backup	com.miui.cloudbackup	Backs up phone data to Xiaomi Cloud
ecosystem	Google Health System	com.google.android.healthconnect.controller,com.google.android.health.connect.backuprestore,com.google.android.health.*	Google Health Connect system controller and backup
ecosystem	Xiaomi Cloud SDK	com.xiaomi.micloud.sdk	Xiaomi Cloud SDK component
ecosystem	Cross-Device Services	com.google.ambient.streaming,com.google.android.stream*	Google cross-device app streaming, call casting, and sharing
ecosystem	Google One	com.google.android.apps.subscriptions.red	Google One storage and subscription management
ecosystem	Health Connect	com.google.android.apps.healthdata,com.android.healthconnect.controller	Shared health/fitness data hub between apps
ecosystem	Interconnectivity	com.xiaomi.mirror	Xiaomi cross-device connectivity (phone/PC/tablet)
ecosystem	Meet	com.google.android.apps.tachyon	Google Meet video calling
ecosystem	Mi Ditto	com.miui.accessibility	Xiaomi accessibility service
ecosystem	MiCloudSync	com.miui.micloudsync	Syncs contacts, notes, and data with Xiaomi Cloud
ecosystem	Private Compute Services	com.google.android.as.oss	Privacy-preserving ML backend for Android System Intelligence
ecosystem	Switch Access	com.google.android.accessibility.switchaccess	Accessibility via external switches or buttons
ecosystem	Terminal	com.android.virtualization.terminal	Android Linux virtualization terminal
ecosystem	Work Setup	com.android.managedprovisioning	Managed/work profile provisioning (needed for Shelter/Island/Work)
ecosystem	Xiaomi Cloud	com.miui.cloudservice	Xiaomi Cloud account and sync
ecosystem	YouTube	com.google.android.youtube	YouTube video app
ecosystem	YouTube Music	com.google.android.apps.youtube.music	YouTube Music streaming app
caution	Telephony Overlay/Subpackage	com.android.phone.cust.overlay.miui,com.android.phone.recorder,com.android.phone.*	Telephony overlay/customization component (never touches com.android.phone)
caution	Contacts and dialer	com.android.contacts	Default dialer & contacts (install another dialer/contacts app first!)
caution	Gallery	com.miui.gallery	Xiaomi gallery (may break camera thumbnail preview without replacement)
caution	Media viewer	com.miui.mediaviewer	Xiaomi media viewer component used by Gallery/Files
caution	Messaging	com.android.mms	Default SMS/MMS app (install another SMS app like Google/Fossify Messages first!)
caution	Package installer	com.miui.global.packageinstaller	Default APK installer (removing breaks sideloading unless Google installer is present)
caution	Updater	com.android.updater	Xiaomi system OTA updater (removing blocks official MIUI/HyperOS updates)
caution	Xiaomi SIM Activation Service	com.xiaomi.simactivate.service	SIM activation (may affect Find Device, Mi Message, or carrier SMS on some ROMs)
EOF
}

read_catalog_lines() {
    if [ -n "$CATALOG_PATH" ]; then
        if [ ! -f "$CATALOG_PATH" ]; then
            err "Catalog file not found: $CATALOG_PATH"
            exit 1
        fi
        cat "$CATALOG_PATH"
    elif [ -f "$SCRIPT_DIR/bloatware-xiaomi-global.tsv" ]; then
        cat "$SCRIPT_DIR/bloatware-xiaomi-global.tsv"
    else
        emit_embedded_catalog
    fi
}

# ── Restore helper ───────────────────────────────────────────────────────────
run_restore() {
    target="$1"
    if [ -z "$target" ]; then
        if [ -f "$BACKUP_DIR/debloat-backup-latest.txt" ]; then
            target="$BACKUP_DIR/debloat-backup-latest.txt"
            info "Using latest backup manifest: $target"
        else
            err "No backup manifest found. Pass a package name or file: --restore <pkg|file>"
            exit 1
        fi
    fi

    if [ -f "$target" ]; then
        restore_pkgs=$(tr -d '\r' < "$target" | grep -v '^#' | grep '.')
    else
        restore_pkgs="$target"
    fi

    if [ -z "$restore_pkgs" ]; then
        warn "Nothing to restore."
        return 0
    fi

    restored=0
    failed=0
    for pkg in $restore_pkgs; do
        if [ "$DRY_RUN" -eq 1 ]; then
            drylog "Would restore: $pkg"
            restored=$((restored + 1))
        else
            out=$(adb_cmd shell cmd package install-existing --user 0 "$pkg" 2>&1 | tr -d '\r' || true)
            case "$out" in
                *"installed for user"*|*"Success"*)
                    ok "Restored: $pkg"
                    restored=$((restored + 1))
                    ;;
                *)
                    # Fallback without --user 0 for older Android builds
                    out2=$(adb_cmd shell cmd package install-existing "$pkg" 2>&1 | tr -d '\r' || true)
                    case "$out2" in
                        *"installed"*|*"Success"*)
                            ok "Restored: $pkg"
                            restored=$((restored + 1))
                            ;;
                        *)
                            warn "Could not restore $pkg ($out2)"
                            failed=$((failed + 1))
                            ;;
                    esac
                    ;;
            esac
        fi
    done

    divider
    printf 'Restore finished: %d succeeded, %d failed.\n' "$restored" "$failed"
}

# ── Dex optimization helper ──────────────────────────────────────────────────
run_dex_optimization() {
    mode="$1"
    if [ "$mode" = "none" ]; then
        info "Skipping ART/Dex optimization (--no-dexopt)."
        return 0
    fi

    printf '\n'
    divider
    printf '%b\n' "${BOLD}Running ART / Dex Bytecode Optimization ($mode)${RESET}"
    divider

    if [ "$DRY_RUN" -eq 1 ]; then
        case "$mode" in
            speed-profile) drylog "Would run: adb -s $SERIAL shell cmd package compile -m speed-profile -a" ;;
            speed)         drylog "Would run: adb -s $SERIAL shell cmd package compile -m speed -a" ;;
            bg-dexopt)     drylog "Would run: adb -s $SERIAL shell cmd package bg-dexopt-job" ;;
        esac
        return 0
    fi

    info "Optimizing installed apps on device (this can take 1-5 minutes; keep USB connected)..."
    dex_rc=0
    case "$mode" in
        speed-profile)
            dex_out=$(adb_cmd shell cmd package compile -m speed-profile -a 2>&1 | tr -d '\r') || dex_rc=$?
            ;;
        speed)
            dex_out=$(adb_cmd shell cmd package compile -m speed -a 2>&1 | tr -d '\r') || dex_rc=$?
            ;;
        bg-dexopt)
            dex_out=$(adb_cmd shell cmd package bg-dexopt-job 2>&1 | tr -d '\r') || dex_rc=$?
            ;;
    esac

    if [ "$dex_rc" -eq 0 ] && [ "$dex_out" != "Failure" ]; then
        ok "Dex optimization ($mode) completed: ${dex_out:-Success}"
        return 0
    fi

    warn "Primary dexopt command returned: ${dex_out:-exit $dex_rc}"
    if [ "$mode" = "bg-dexopt" ]; then
        info "Falling back to profile-guided compilation (cmd package compile -m speed-profile -a)..."
        fb_rc=0
        fb_out=$(adb_cmd shell cmd package compile -m speed-profile -a 2>&1 | tr -d '\r') || fb_rc=$?
        if [ "$fb_rc" -eq 0 ]; then
            ok "Fallback dex optimization completed: ${fb_out:-Success}"
            return 0
        fi
        warn "Fallback dexopt returned: ${fb_out:-exit $fb_rc}"
    fi
    warn "Dex optimization did not fully complete. You can retry with: sh debloat.sh --dex-only"
    return 0
}

# ── Interactive menu ─────────────────────────────────────────────────────────
prompt_interactive_menu() {
    printf '\n'
    printf '%b\n' "${BOLD}Choose what you want to do:${RESET}"
    printf '  [1] Safe Debloat (Recommended) — Ads, telemetry, Meta/Microsoft/OEM bloat + Dexopt\n'
    printf '  [2] Safe + Ecosystem Debloat   — Also removes Chrome, YouTube, Xiaomi Cloud, Auto, etc.\n'
    printf '  [3] Full Debloat (All 72)      — Includes Caution apps (Dialer, SMS, Gallery, Updater)\n'
    printf '  [4] Preview Only (Dry Run)     — Scan phone and show matching Safe bloatware\n'
    printf '  [5] Dex Optimization Only      — Speed up app launches without uninstalling apps\n'
    printf '  [6] Restore Apps               — Re-enable apps from last backup manifest\n'
    printf '  [0] Exit\n\n'
    printf 'Enter choice [1]: '
    read -r menu_choice
    [ -z "$menu_choice" ] && menu_choice=1

    case "$menu_choice" in
        1) TIER="safe" ;;
        2) TIER="ecosystem" ;;
        3) TIER="all" ;;
        4) TIER="safe"; DRY_RUN=1 ;;
        5) DEX_ONLY=1 ;;
        6) RESTORE_MODE=1 ;;
        0) exit 0 ;;
        *)
            err "Invalid choice: $menu_choice"
            exit 1
            ;;
    esac
}

# ══════════════════════════════════════════════════════════════════════════════
#  MAIN
# ══════════════════════════════════════════════════════════════════════════════
divider
printf '%b\n' "${BOLD}  Xiaomi Global ADB Debloater & Dex Optimizer${RESET}"
divider

if ! find_adb; then
    print_adb_install_help
    exit 1
fi

ensure_device_connected

# Gather friendly device metadata
dev_brand=$(adb_cmd shell getprop ro.product.manufacturer 2>/dev/null | tr -d '\r' || true)
dev_model=$(adb_cmd shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)
dev_android=$(adb_cmd shell getprop ro.build.version.release 2>/dev/null | tr -d '\r' || true)
dev_miui=$(adb_cmd shell getprop ro.miui.ui.version.name 2>/dev/null | tr -d '\r' || true)

ok "Connected: ${dev_brand:-Android} ${dev_model:-Device} (Serial: $SERIAL | Android ${dev_android:-?} | MIUI/HyperOS ${dev_miui:-Global})"

if [ "$RESTORE_MODE" -eq 1 ]; then
    run_restore "$RESTORE_TARGET"
    exit 0
fi

# Show interactive menu if neither --tier nor --dex-only was supplied
if [ -z "$TIER" ] && [ "$DEX_ONLY" -eq 0 ]; then
    if [ ! -t 0 ]; then
        TIER="safe"
    else
        prompt_interactive_menu
        if [ "$RESTORE_MODE" -eq 1 ]; then
            run_restore "$RESTORE_TARGET"
            exit 0
        fi
    fi
fi

if [ "$DEX_ONLY" -eq 1 ]; then
    run_dex_optimization "$DEX_MODE"
    exit 0
fi

# Default fallback if still empty
[ -z "$TIER" ] && TIER="safe"

# Query currently installed packages for user 0
info "Scanning installed packages on device (user 0)..."
INSTALLED_RAW=$(adb_cmd shell pm list packages --user 0 2>/dev/null | tr -d '\r' | sed -n 's/^package://p')
if [ -z "$INSTALLED_RAW" ]; then
    INSTALLED_RAW=$(adb_cmd shell pm list packages 2>/dev/null | tr -d '\r' | sed -n 's/^package://p')
fi

pkg_total=$(printf '%s\n' "$INSTALLED_RAW" | grep -c '.' || true)
if [ "$pkg_total" -eq 0 ]; then
    err "Could not retrieve installed packages from device."
    exit 1
fi
info "Found $pkg_total installed packages on device."

# Match catalog rows against installed packages using awk for fast, safe matching
MATCH_LIST=$(
    INSTALLED_LIST="$INSTALLED_RAW" \
    TARGET_TIER="$TIER" \
    awk '
        BEGIN {
            FS = "\t"
            n_inst = split(ENVIRON["INSTALLED_LIST"], inst_arr, "\n")
            tier_mode = ENVIRON["TARGET_TIER"]
        }
        /^[[:space:]]*#/ || NF < 3 { next }
        {
            row_tier = $1
            app_name = $2
            patterns = $3
            note     = (NF >= 4 ? $4 : "")

            include = 0
            if (tier_mode == "safe" && row_tier == "safe") include = 1
            else if (tier_mode == "ecosystem" && (row_tier == "safe" || row_tier == "ecosystem")) include = 1
            else if (tier_mode == "all" && (row_tier == "safe" || row_tier == "ecosystem" || row_tier == "caution")) include = 1
            if (!include) next

            n_pat = split(patterns, pat_arr, ",")
            for (p = 1; p <= n_pat; p++) {
                pat = pat_arr[p]
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", pat)
                if (pat == "") continue

                is_prefix = 0
                if (substr(pat, length(pat), 1) == "*") {
                    is_prefix = 1
                    pat = substr(pat, 1, length(pat) - 1)
                }

                for (i = 1; i <= n_inst; i++) {
                    pkg = inst_arr[i]
                    if (pkg == "" || pkg == "com.android.phone") continue

                    matched = 0
                    if (is_prefix) {
                        if (index(pkg, pat) == 1) matched = 1
                    } else {
                        if (pkg == pat) matched = 1
                    }

                    if (matched && !(pkg in seen)) {
                        seen[pkg] = 1
                        print row_tier "\t" app_name "\t" pkg "\t" note
                    }
                }
            }
        }
    ' <<EOF_CATALOG
$(read_catalog_lines)
EOF_CATALOG
)

match_count=$(printf '%s\n' "$MATCH_LIST" | grep -c '.' || true)

printf '\n'
divider
printf '%b\n' "${BOLD}Matched Bloatware Packages (Tier: $TIER)${RESET}"
divider

if [ "$match_count" -eq 0 ]; then
    ok "No matching bloatware packages are currently installed for user 0."
    run_dex_optimization "$DEX_MODE"
    exit 0
fi

# Print review list
caution_present=0
printf '%s\n' "$MATCH_LIST" | while IFS='	' read -r m_tier m_name m_pkg m_note; do
    [ -z "$m_pkg" ] && continue
    case "$m_tier" in
        safe)      printf '  [safe]      %-28s %s\n' "$m_name" "$m_pkg" ;;
        ecosystem) printf '  [ecosystem] %-28s %s\n' "$m_name" "$m_pkg" ;;
        caution)   printf '  [CAUTION]   %-28s %s  (%s)\n' "$m_name" "$m_pkg" "$m_note" ;;
    esac
done

if printf '%s\n' "$MATCH_LIST" | grep -q '^caution	'; then
    caution_present=1
fi

printf '\nTotal matched packages: %d\n' "$match_count"

if [ "$DRY_RUN" -eq 1 ]; then
    printf '\n'
    drylog "Dry-run mode: no apps were uninstalled."
    run_dex_optimization "$DEX_MODE"
    exit 0
fi

if [ "$AUTO_YES" -eq 0 ] && [ -t 0 ]; then
    if [ "$caution_present" -eq 1 ]; then
        printf '\n'
        warn "CAUTION packages are included! Removing Contacts/Dialer, Messaging, Gallery, or"
        warn "Package Installer can break calls, SMS, camera preview, or APK sideloading unless"
        warn "you already installed alternatives."
        printf 'Type YES in all caps to proceed with uninstalling %d packages: ' "$match_count"
        read -r confirm
        if [ "$confirm" != "YES" ]; then
            info "Cancelled by user. Nothing was changed."
            exit 0
        fi
    else
        printf '\nProceed with uninstalling %d packages for user 0? [Y/n]: ' "$match_count"
        read -r confirm
        case "$confirm" in
            ""|y|Y|yes|YES) ;;
            *)
                info "Cancelled by user. Nothing was changed."
                exit 0
                ;;
        esac
    fi
fi

# Prepare backup manifest directory
if ! mkdir -p "$BACKUP_DIR" 2>/dev/null; then
    BACKUP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/arc_debloat.XXXXXX")
fi
ts=$(date '+%Y%m%d-%H%M%S' 2>/dev/null || printf 'latest')
safe_serial=$(printf '%s' "$SERIAL" | tr -c 'A-Za-z0-9._-' '_')
MANIFEST_FILE="$BACKUP_DIR/debloat-backup-${safe_serial}-${ts}.txt"
LATEST_LINK="$BACKUP_DIR/debloat-backup-latest.txt"

printf '# Android Root Cleaner ADB Debloat Backup (%s)\n' "$ts" > "$MANIFEST_FILE"
printf '# Device: %s %s (%s) | Tier: %s\n' "${dev_brand:-Android}" "${dev_model:-Device}" "$SERIAL" "$TIER" >> "$MANIFEST_FILE"
printf '# Restore with: sh debloat.sh --restore "%s"\n' "$MANIFEST_FILE" >> "$MANIFEST_FILE"

removed_count=0
failed_count=0

printf '\n'
info "Uninstalling matched packages for user 0..."

# Write matched package IDs to a temp list so loop updates shell counters cleanly
tmp_pkgs=$(mktemp "${TMPDIR:-/tmp}/arc_pkgs.XXXXXX")
trap 'rm -f "$tmp_pkgs"' EXIT INT TERM
printf '%s\n' "$MATCH_LIST" | awk -F'\t' 'NF >= 3 { print $3 }' > "$tmp_pkgs"

while IFS= read -r pkg; do
    [ -z "$pkg" ] && continue
    res=$(adb_cmd shell pm uninstall --user 0 "$pkg" 2>&1 | tr -d '\r' || true)
    case "$res" in
        *Success*)
            ok "Uninstalled: $pkg"
            printf '%s\n' "$pkg" >> "$MANIFEST_FILE"
            removed_count=$((removed_count + 1))
            ;;
        *)
            warn "Skipped/Failed ($pkg): ${res:-unknown error}"
            failed_count=$((failed_count + 1))
            ;;
    esac
done < "$tmp_pkgs"

cp "$MANIFEST_FILE" "$LATEST_LINK" 2>/dev/null || true

printf '\n'
divider
ok "Debloat complete: $removed_count uninstalled, $failed_count skipped/failed."
info "Restore manifest saved: $MANIFEST_FILE"
info "To undo anytime: sh debloat.sh --restore \"$MANIFEST_FILE\""

run_dex_optimization "$DEX_MODE"

printf '\n'
divider
ok "All done! Reboot your phone once if you want a completely fresh start."
divider
