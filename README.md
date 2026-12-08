<p align="center">
  <img src="assets/banner.svg" alt="Android Root Cleaner & Xiaomi Global ADB Debloater" width="100%">
</p>

<p align="center">
  <a href="#quick-start-xiaomi-global-debloat--dex-optimization">Quick Start</a> ·
  <a href="#xiaomi-global-72-app-catalog">72-App Catalog</a> ·
  <a href="#on-device-root-cache-cleaners">Root Cleaners</a> ·
  <a href="https://shovon05.github.io/android-root-cleaner/">Interactive Web Studio</a> ·
  <a href="https://github.com/shovon05/android-root-cleaner/releases/tag/v1.0.0">Release v1.0.0</a>
</p>

---

Clean Xiaomi Global (MIUI / HyperOS) bloatware over USB **without root**, optimize ART/Dex bytecode for faster app launches, and keep rooted Android partitions clean with POSIX-safe shell scripts.

## Scripts at a Glance

### No-Root PC & Mac ADB Debloater + Dex Optimizer

| File | Platform | What It Does | Root Needed |
| --- | --- | --- | --- |
| [`debloat.sh`](debloat.sh) | macOS, Linux, Git Bash, WSL | Guided ADB debloater (72 apps in 3 tiers), ART/Dex optimization, backup manifest, and 1-command restore | **No** |
| [`debloat.ps1`](debloat.ps1) | Windows (PowerShell 5.1+ / 7+) | Windows PowerShell equivalent of `debloat.sh` | **No** |
| [`debloat-windows.bat`](debloat-windows.bat) | Windows | Double-click launcher for `debloat.ps1` | **No** |
| [`bloatware-xiaomi-global.tsv`](bloatware-xiaomi-global.tsv) | Cross-platform | Machine-readable 72-app catalog (`safe`, `ecosystem`, `caution`) | — |
| [`docs/index.html`](https://shovon05.github.io/android-root-cleaner/) | Browser | Interactive package explorer & custom ADB command builder | — |

### On-Device Root Cache & Junk Cleaners

| Script | Purpose | Dalvik/ART Wipe | Orphaned App Data | Auto Reboot |
| --- | --- | --- | --- | --- |
| [`clean.sh`](clean.sh) | Fast standard cache, temp, thumbnail & empty-dir cleanup | No | No | No |
| [`aggressive-clean.sh`](aggressive-clean.sh) | Deep cleanup + Dalvik/ART wipe + `sync` & reboot | Yes | No | Yes (`--no-reboot` supported) |
| [`cleanup.sh`](cleanup.sh) | Verbose 8-section cleaner with `df` free-space summary | Yes (`--no-dalvik`) | Yes (`--no-orphans`) | No |

---

## Quick Start: Xiaomi Global Debloat + Dex Optimization

> [!TIP]
> Apps are uninstalled only for `user 0` (no root or unlocked bootloader required). Every run saves a restore manifest automatically so you can bring back any app with `--restore`.

### 1. Install ADB on your computer

| OS | Command |
| --- | --- |
| **macOS** | `brew install android-platform-tools` |
| **Windows 10 / 11** | `winget install Google.PlatformTools` |
| **Ubuntu / Debian** | `sudo apt update && sudo apt install -y android-tools-adb` |

### 2. Allow USB debugging on your Xiaomi phone

1. Open **Settings → About phone**.
2. Tap **OS version** (HyperOS) or **MIUI version** **7 times** until developer mode unlocks.
3. Open **Settings → Additional settings → Developer options**.
4. Turn on **USB debugging** and **USB debugging (Security settings)**.
5. Connect your USB cable (choose **File Transfer** if prompted), tick **Always allow from this computer**, and tap **Allow**.

### 3. Run the debloater

**macOS / Linux:**
```sh
git clone https://github.com/shovon05/android-root-cleaner.git
cd android-root-cleaner
sh debloat.sh
```

**Windows:**
Double-click [`debloat-windows.bat`](debloat-windows.bat) or run in PowerShell:
```powershell
.\debloat.ps1
```

### 4. Useful CLI shortcuts

```sh
# Preview matching Safe bloatware without uninstalling anything
sh debloat.sh --dry-run --tier safe

# Non-interactive Safe debloat + speed-profile ART/Dex optimization
sh debloat.sh --tier safe --yes

# Full AOT compilation (fastest app launch, uses slightly more storage)
sh debloat.sh --dex-only --dex-mode speed

# Trigger Android's built-in background dexopt job
sh debloat.sh --dex-only --dex-mode bg-dexopt

# Restore apps from the latest backup manifest
sh debloat.sh --restore ~/.android-root-cleaner/debloat-backup-latest.txt
```

Windows PowerShell equivalents:
```powershell
.\debloat.ps1 -DryRun -Tier safe
.\debloat.ps1 -Tier safe -Yes
.\debloat.ps1 -DexOnly -DexMode speed
.\debloat.ps1 -RestoreLatest
```

---

## Xiaomi Global 72-App Catalog

All 72 packages from the catalog ([`bloatware-xiaomi-global.tsv`](bloatware-xiaomi-global.tsv)) are listed below with their exact Android package IDs and safety tier.

### Tier 1 — Safe Bloatware (41 apps, default)

Ads, telemetry, preinstalled Meta/Microsoft stubs, Qualcomm XR diagnostics, and redundant OEM utilities.

| # | App Name | Package Name(s) | What It Does |
| --- | --- | --- | --- |
| 1 | **Ad Privacy** | `com.google.android.adservices.api`, `com.google.android.adservices.*` | Google Privacy Sandbox ad topics and measurement APIs |
| 2 | **AI Services** | `com.miui.aiservice` | Xiaomi on-device AI features backend |
| 3 | **AI Subtitles** | `com.xiaomi.aiasst.vision` | Real-time AI captions/subtitles for audio and video |
| 4 | **Analytics** | `com.miui.analytics` | Xiaomi usage and telemetry data collection |
| 5 | **Android Setup** | `com.google.android.setupwizard` | Initial device setup wizard (only needed after factory reset) |
| 6 | **Android Switch** | `com.google.android.apps.restore`, `com.google.android.apps.pixelmigrate`, `com.google.android.apps.setupwizard.searchselector` | Data transfer/migration from an old phone |
| 7 | **App finder** | `com.miui.appfinder` | Xiaomi app search tool |
| 8 | **App vault** | `com.miui.globalminusscreen` | Xiaomi home-screen left-page widgets and shortcuts |
| 9 | **Bullet screen notifications** | `com.miui.barrage` | Floating bullet notifications while gaming or watching video |
| 10 | **Cleaner** | `com.miui.cleaner` | Xiaomi storage/junk cleaner (contains ads/telemetry) |
| 11 | **Google Events Service** | `com.google.android.events.*` | Google background events system component |
| 12 | **Cross-Device Service Broker** | `com.microsoftsdk.crossdeviceservicebroker`, `com.microsoftsdk.crossdevice*` | Microsoft cross-device SDK broker for Link to Windows |
| 13 | **Device Integration Service** | `com.microsoft.deviceintegrationservice`, `com.microsoft.crossdevice*` | Microsoft Phone Link / Link to Windows OS integration |
| 14 | **Digital Wellbeing** | `com.google.android.apps.wellbeing` | Screen time, app timers, and focus mode |
| 15 | **Feedback** | `com.miui.bugreport` | Send bug reports and feedback to Xiaomi |
| 16 | **Game Center** | `com.xiaomi.glb` | Xiaomi games hub and launcher |
| 17 | **GetApps** | `com.xiaomi.mipicks` | Xiaomi app store |
| 18 | **Google One Time Init** | `com.google.android.onetimeinitializer` | One-time Google initialization tasks after setup |
| 19 | **Google Partner Setup** | `com.google.android.partnersetup` | Partner/OEM setup and configuration for Google services |
| 20 | **Google TV** | `com.google.android.videos` | Google TV app for movies and shows |
| 21 | **Heart rate** | `com.mi.healthglobal` | Xiaomi Health / heart-rate measurement |
| 22 | **Hey Google Hotword** | `com.android.hotwordenrollment.xgoogle`, `com.google.android.hotwordenrollment.xgoogle` | Hey Google voice trigger enrollment |
| 23 | **Link to Windows** | `com.microsoft.appmanager` | Link your phone to a Windows PC (Phone Link) |
| 24 | **Market Feedback Agent** | `com.google.android.feedback` | Google Play feedback and survey agent |
| 25 | **MConnService** | `com.miui.vsimcore` | Xiaomi virtual SIM / roaming connectivity service |
| 26 | **Meta App Installer** | `com.facebook.system` | Meta/Facebook preinstalled app installer stub |
| 27 | **Meta App Manager** | `com.facebook.appmanager` | Meta preinstalled app updater and manager |
| 28 | **Meta Services** | `com.facebook.services` | Meta background services for Facebook apps |
| 29 | **Mi Browser** | `com.mi.globalbrowser` | Xiaomi web browser |
| 30 | **Mi Video** | `com.miui.videoplayer` | Xiaomi video player |
| 31 | **msa** | `com.miui.msa.global` | MIUI System Ads (MSA) ad delivery daemon |
| 32 | **Music** | `com.miui.player` | Xiaomi music player |
| 33 | **OK Google Hotword** | `com.android.hotwordenrollment.okgoogle`, `com.google.android.hotwordenrollment.okgoogle` | OK Google voice trigger enrollment |
| 34 | **PAI (Play Auto Installs)** | `android.autoinstalls.config.*` | Auto-installs OEM/carrier partner apps during setup |
| 35 | **Quick ball** | `com.miui.touchassistant` | Floating shortcut ball |
| 36 | **Services & feedback** | `com.miui.miservice` | Xiaomi help, support, and feedback app |
| 37 | **System parental controls** | `com.google.android.gms.supervision` | Google Family Link system parental controls |
| 38 | **Xiaomi HyperAI Engine** | `com.xiaomi.aicr` | HyperAI background engine for Xiaomi AI features |
| 39 | **XRCB** | `com.qualcomm.qti.xrcb` | Qualcomm XR (extended reality) component |
| 40 | **XRVD** | `com.qualcomm.qti.xrvd.service` | Qualcomm XR video/display diagnostic service |
| 41 | **Yellow pages** | `com.miui.yellowpage` | Xiaomi caller ID and business directory |

### Tier 2 — Optional Ecosystem (23 apps, `--tier ecosystem`)

Google and Xiaomi ecosystem services — safe to remove if you use alternatives or don't rely on Xiaomi Cloud / Google media apps.

| # | App Name | Package Name(s) | What It Does |
| --- | --- | --- | --- |
| 42 | **Android Accessibility Suite** | `com.google.android.marvin.talkback` | Google TalkBack and accessibility suite |
| 43 | **Android Auto** | `com.google.android.projection.gearhead` | Phone projection to car head units |
| 44 | **Android System Intelligence** | `com.google.android.as` | Smart suggestions, Now Playing, Live Caption, Smart Reply |
| 45 | **Backup** | `com.miui.backup` | Xiaomi local backup and restore |
| 46 | **Bokeh** | `com.miui.extraphoto` | Camera portrait/background-blur effects |
| 47 | **Chrome** | `com.android.chrome` | Google Chrome web browser |
| 48 | **Cloud backup** | `com.miui.cloudbackup` | Backs up phone data to Xiaomi Cloud |
| 49 | **Google Health System** | `com.google.android.healthconnect.controller`, `com.google.android.health.connect.backuprestore`, `com.google.android.health.*` | Google Health Connect system controller and backup |
| 50 | **Xiaomi Cloud SDK** | `com.xiaomi.micloud.sdk` | Xiaomi Cloud SDK component |
| 51 | **Cross-Device Services** | `com.google.ambient.streaming`, `com.google.android.stream*` | Google cross-device app streaming, call casting, and sharing |
| 52 | **Google One** | `com.google.android.apps.subscriptions.red` | Google One storage and subscription management |
| 53 | **Health Connect** | `com.google.android.apps.healthdata`, `com.android.healthconnect.controller` | Shared health/fitness data hub between apps |
| 54 | **Interconnectivity** | `com.xiaomi.mirror` | Xiaomi cross-device connectivity (phone/PC/tablet) |
| 55 | **Meet** | `com.google.android.apps.tachyon` | Google Meet video calling |
| 56 | **Mi Ditto** | `com.miui.accessibility` | Xiaomi accessibility service |
| 57 | **MiCloudSync** | `com.miui.micloudsync` | Syncs contacts, notes, and data with Xiaomi Cloud |
| 58 | **Private Compute Services** | `com.google.android.as.oss` | Privacy-preserving ML backend for Android System Intelligence |
| 59 | **Switch Access** | `com.google.android.accessibility.switchaccess` | Accessibility via external switches or buttons |
| 60 | **Terminal** | `com.android.virtualization.terminal` | Android Linux virtualization terminal |
| 61 | **Work Setup** | `com.android.managedprovisioning` | Managed/work profile provisioning (needed for Shelter/Island/Work) |
| 62 | **Xiaomi Cloud** | `com.miui.cloudservice` | Xiaomi Cloud account and sync |
| 63 | **YouTube** | `com.google.android.youtube` | YouTube video app |
| 64 | **YouTube Music** | `com.google.android.apps.youtube.music` | YouTube Music streaming app |

### Tier 3 — Caution / Core Replacement Needed (8 apps, `--tier all`)

> [!WARNING]
> Only remove these if you have already installed replacement apps (such as Fossify/Google Phone, Messages, and Gallery) and understand the trade-offs. Core `com.android.phone` is **explicitly protected** and will never be removed.

| # | App Name | Package Name(s) | What It Does |
| --- | --- | --- | --- |
| 65 | **Telephony Overlay / Subpackage** | `com.android.phone.cust.overlay.miui`, `com.android.phone.recorder`, `com.android.phone.*` | Telephony overlay/customization component (never touches `com.android.phone`) |
| 66 | **Contacts and dialer** | `com.android.contacts` | Default dialer & contacts (install another dialer/contacts app first) |
| 67 | **Gallery** | `com.miui.gallery` | Xiaomi gallery (may break camera thumbnail preview without replacement) |
| 68 | **Media viewer** | `com.miui.mediaviewer` | Xiaomi media viewer component used by Gallery/Files |
| 69 | **Messaging** | `com.android.mms` | Default SMS/MMS app (install another SMS app first) |
| 70 | **Package installer** | `com.miui.global.packageinstaller` | Default APK installer (removing breaks sideloading unless Google installer is present) |
| 71 | **Updater** | `com.android.updater` | Xiaomi system OTA updater (removing blocks official MIUI/HyperOS updates) |
| 72 | **Xiaomi SIM Activation Service** | `com.xiaomi.simactivate.service` | SIM activation (may affect Find Device, Mi Message, or carrier SMS on some ROMs) |

---

## On-Device Root Cache Cleaners

For rooted Android devices (`su` via Magisk, KernelSU, APatch, or SuperSU) using Termux or `adb shell`:

- **App caches**: Clears `/data/data/*/cache`, `/data/data/*/code_cache`, `/data/user/0/*/cache`, `/data/user_de/0/*/cache`, and `/sdcard/Android/{data,obb}/*/cache` while preserving parent `cache/` directories and SELinux contexts.
- **System cache & OTA leftovers**: Cleans `/cache/*`, `/cache/ota/*`, `/cache/*.zip`, `/cache/recovery/last_log*`, `/cache/recovery/last_kmsg*`, `/data/ota_package/*`, and `/data/system/package_cache/*` while preserving `/cache/lost+found`, `/cache/recovery/`, and `/cache/recovery/command`.
- **Thumbnails & empty folders**: Clears `.thumbnails` caches while preserving `.nomedia` markers, and removes nested empty SD card directories without deleting `/sdcard/Android` or top-level media folders (`DCIM`, `Download`, etc.).
- **Logs & temp files**: Removes `/data/local/tmp/*`, `/data/log/*`, `/data/anr/*`, `/data/tombstones/*`, `/data/bugreports/*`, and incomplete downloads (`*.tmp`, `*.crdownload`, `*.part`).
- **Guarded orphaned app data cleanup (`cleanup.sh`)**: Compares `/data/data/*` against `pm list packages -u` using exact fixed-string matching and automatically aborts if `pm` is unavailable or returns empty output.

```sh
adb push clean.sh aggressive-clean.sh cleanup.sh /data/local/tmp/
adb shell 'su -c "sh /data/local/tmp/cleanup.sh --dry-run"'
```

---

## Running Unit Tests

```sh
sh tests/run_tests.sh
```

Cross-shell verification:
```sh
dash tests/run_tests.sh && bash tests/run_tests.sh
```

## Warnings

- **Use at your own risk.** Root scripts directly modify `/data` and `/cache`.
- **First boot after Dalvik/ART cleanup**: Both [`aggressive-clean.sh`](aggressive-clean.sh) and [`cleanup.sh`](cleanup.sh) (unless `--no-dalvik` is passed) wipe `/data/dalvik-cache`, forcing Android to re-optimize apps on reboot. The first boot will take longer than usual—**do not interrupt it**.
- **Orphaned app data**: In [`cleanup.sh`](cleanup.sh), Section 7 removes `/data/data/<package>` directories for packages not reported by `pm list packages -u`. Run `--dry-run` first or pass `--no-orphans` if you use multiple Android user profiles or custom package setups.

## License

[MIT](License)
