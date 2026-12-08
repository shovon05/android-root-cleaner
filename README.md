# Android Root Cleaner & Xiaomi Global ADB Debloater

Minimal, POSIX-compatible **root cache cleaners** (`mksh` / `/system/bin/sh`, Termux, ADB shell) **plus** a beginner-friendly, **no-root ADB Xiaomi Global (MIUI / HyperOS) Debloater & ART/Dex Optimizer** for macOS, Linux, and Windows.

---

## Scripts Overview

### A. No-Root PC/Mac ADB Debloater & Dex Optimizer (Xiaomi Global ROM)

| File | Platform | Purpose | Root Required |
| --- | --- | --- | --- |
| [`debloat.sh`](debloat.sh) | macOS / Linux / Git Bash / WSL | Interactive & CLI ADB debloater (72 curated apps in 3 safety tiers) + ART/Dex optimization + 1-command restore | **No** |
| [`debloat.ps1`](debloat.ps1) | Windows (PowerShell 5.1+ / 7+) | Full Windows PowerShell equivalent of `debloat.sh` | **No** |
| [`debloat-windows.bat`](debloat-windows.bat) | Windows (Double-click launcher) | Runs `debloat.ps1` with execution-policy bypass for beginners | **No** |
| [`bloatware-xiaomi-global.tsv`](bloatware-xiaomi-global.tsv) | Cross-platform | Human-readable catalog of all 72 Xiaomi Global bloatware entries (`safe`, `ecosystem`, `caution`) | — |

### B. On-Device Root Cache & Junk Cleaners

| Script | Purpose | Dalvik/ART Wipe | Orphaned App Data | Auto Reboot |
| --- | --- | --- | --- | --- |
| [`clean.sh`](clean.sh) | Fast, safe standard cleanup | No | No | No |
| [`aggressive-clean.sh`](aggressive-clean.sh) | Deep cleanup + Dalvik wipe + reboot | Yes | No | Yes (5s countdown, `--no-reboot` supported) |
| [`cleanup.sh`](cleanup.sh) | Verbose, section-by-section cleaner with size & free-space summary | Yes (`--no-dalvik` supported) | Yes (`--no-orphans` supported) | No (prints reboot tip) |

---

## Quick Start: Xiaomi Global Debloat + Dex Optimization (Mac / Windows / Linux)

> [!TIP]
> No root or unlocked bootloader is needed. Apps are uninstalled for `user 0`, a backup manifest is saved automatically, and any app can be restored anytime with `--restore`.

### Step 1: Install ADB on Your Computer (one-time)

- **macOS (Homebrew):**
  ```sh
  brew install android-platform-tools
  ```
- **Windows 10 / 11 (PowerShell / CMD):**
  ```powershell
  winget install Google.PlatformTools
  ```
- **Ubuntu / Debian:**
  ```sh
  sudo apt update && sudo apt install -y android-tools-adb
  ```

### Step 2: Enable USB Debugging on Your Xiaomi Phone

1. Open **Settings → About phone**.
2. Tap **OS version** (HyperOS) or **MIUI version** **7 times** until it says *"You are now a developer!"*.
3. Go to **Settings → Additional settings → Developer options**.
4. Turn ON **USB debugging**.
5. *(Recommended on Xiaomi)* Also turn ON **USB debugging (Security settings)**.
6. Connect your phone to your Mac/PC via USB cable (choose **File Transfer** if prompted).
7. On your phone screen, tick **"Always allow from this computer"** and tap **Allow**.

### Step 3: Run the Debloater & Dex Optimizer

**macOS / Linux:**
```sh
git clone https://github.com/shovon05/android-root-cleaner.git
cd android-root-cleaner
sh debloat.sh
```

Or run directly without cloning:
```sh
curl -fsSLO https://raw.githubusercontent.com/shovon05/android-root-cleaner/main/debloat.sh
sh debloat.sh
```

**Windows:**
- Double-click **`debloat-windows.bat`**, or open PowerShell in the folder and run:
  ```powershell
  .\debloat.ps1
  ```

### Step 4: Choose Your Debloat Tier

When running interactively, you can choose:
1. **`Safe Debloat` (Recommended)** — Removes 41 ad, telemetry, OEM, Meta, Microsoft, and Qualcomm bloatware items (`msa`, `Analytics`, `GetApps`, `Mi Browser`, `Mi Video`, `Music`, `Cleaner`, `App vault`, `Meta Services`, `Link to Windows`, `Ad Privacy`, `PAI`, etc.), then runs ART/Dex optimization.
2. **`Safe + Ecosystem`** — Also removes 23 optional Google & Xiaomi ecosystem apps (`Chrome`, `YouTube`, `YouTube Music`, `Meet`, `Google One`, `Android Auto`, `Health Connect`, `Xiaomi Cloud`, `Cloud backup`, `Interconnectivity`, `Work Setup`, etc.).
3. **`Full Debloat (All 72)`** — Includes 8 **`Caution`** system apps (`Contacts and dialer`, `Messaging`, `Gallery`, `Media viewer`, `Package installer`, `Updater`, `Xiaomi SIM Activation Service`, telephony overlays). Requires typing `YES` in all caps to confirm.
4. **`Preview Only (Dry Run)`** — Scans your phone and lists matched packages without uninstalling anything.
5. **`Dex Optimization Only`** — Optimizes ART bytecode (`speed-profile` / `speed` / `bg-dexopt`) without removing apps.
6. **`Restore Apps`** — Re-installs previously uninstalled apps from your saved backup manifest.

### CLI Examples & Flags

```sh
# Preview Safe bloatware installed on your phone without touching anything
sh debloat.sh --dry-run --tier safe

# Non-interactive Safe debloat + speed-profile dex optimization
sh debloat.sh --tier safe --yes

# Full AOT compilation (fastest app launch, uses slightly more storage)
sh debloat.sh --dex-only --dex-mode speed

# Trigger Android's native background dexopt job
sh debloat.sh --dex-only --dex-mode bg-dexopt

# Restore everything from your latest backup manifest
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

## Curated 72-App Xiaomi Global Catalog

Full machine-readable list: [`bloatware-xiaomi-global.tsv`](bloatware-xiaomi-global.tsv).

<details>
<summary><strong>Tier 1: Safe Bloatware (41 entries — Recommended Default)</strong></summary>

| App Name | Package Pattern | Purpose |
| --- | --- | --- |
| Ad Privacy | `com.google.android.adservices.api` | Google Privacy Sandbox ad topics & measurement |
| AI Services | `com.miui.aiservice` | Xiaomi on-device AI backend |
| AI Subtitles | `com.xiaomi.aiasst.vision` | Real-time AI captions/subtitles |
| Analytics | `com.miui.analytics` | Xiaomi usage & telemetry collection |
| Android Setup | `com.google.android.setupwizard` | Initial device setup wizard |
| Android Switch | `com.google.android.apps.restore` | Old phone data migration tool |
| App finder | `com.miui.appfinder` | Xiaomi app search tool |
| App vault | `com.miui.globalminusscreen` | Home-screen left-page feed & widgets |
| Bullet screen notifications | `com.miui.barrage` | Floating gaming/video notifications |
| Cleaner | `com.miui.cleaner` | Xiaomi built-in cleaner |
| Google Events Service | `com.google.android.events.*` | Google background events component |
| Cross-Device Service Broker | `com.microsoftsdk.crossdeviceservicebroker` | Microsoft Phone Link SDK broker |
| Device Integration Service | `com.microsoft.deviceintegrationservice` | Microsoft Link to Windows integration |
| Digital Wellbeing | `com.google.android.apps.wellbeing` | Screen time & focus mode |
| Feedback | `com.miui.bugreport` | Xiaomi bug report & feedback |
| Game Center | `com.xiaomi.glb` | Xiaomi games hub/launcher |
| GetApps | `com.xiaomi.mipicks` | Xiaomi app store |
| Google One Time Init | `com.google.android.onetimeinitializer` | Post-setup Google initialization |
| Google Partner Setup | `com.google.android.partnersetup` | OEM partner configuration |
| Google TV | `com.google.android.videos` | Google TV / Play Movies |
| Heart rate | `com.mi.healthglobal` | Xiaomi Health / heart rate |
| Hey Google Hotword | `com.android.hotwordenrollment.xgoogle` | Hey Google voice wake trigger |
| Link to Windows | `com.microsoft.appmanager` | Microsoft Phone Link companion |
| Market Feedback Agent | `com.google.android.feedback` | Google Play feedback agent |
| MConnService | `com.miui.vsimcore` | Xiaomi virtual SIM service |
| Meta App Installer | `com.facebook.system` | Meta preinstalled app installer |
| Meta App Manager | `com.facebook.appmanager` | Meta preinstalled app updater |
| Meta Services | `com.facebook.services` | Meta background services |
| Mi Browser | `com.mi.globalbrowser` | Xiaomi web browser |
| Mi Video | `com.miui.videoplayer` | Xiaomi video player |
| msa | `com.miui.msa.global` | MIUI System Ads daemon |
| Music | `com.miui.player` | Xiaomi music player |
| OK Google Hotword | `com.android.hotwordenrollment.okgoogle` | OK Google voice wake trigger |
| PAI (Play Auto Installs) | `android.autoinstalls.config.*` | Auto-installs partner apps after reset |
| Quick ball | `com.miui.touchassistant` | Floating shortcut ball |
| Services & feedback | `com.miui.miservice` | Xiaomi help & support app |
| System parental controls | `com.google.android.gms.supervision` | Google Family Link controls |
| Xiaomi HyperAI Engine | `com.xiaomi.aicr` | HyperAI background engine |
| XRCB | `com.qualcomm.qti.xrcb` | Qualcomm XR component |
| XRVD | `com.qualcomm.qti.xrvd.service` | Qualcomm XR display/diagnostic service |
| Yellow pages | `com.miui.yellowpage` | Caller ID & business directory |

</details>

<details>
<summary><strong>Tier 2: Optional Ecosystem (23 entries)</strong></summary>

`Android Accessibility Suite` (`com.google.android.marvin.talkback`), `Android Auto` (`com.google.android.projection.gearhead`), `Android System Intelligence` (`com.google.android.as`), `Backup` (`com.miui.backup`), `Bokeh` (`com.miui.extraphoto`), `Chrome` (`com.android.chrome`), `Cloud backup` (`com.miui.cloudbackup`), `Google Health System` (`com.google.android.healthconnect.controller`), `Xiaomi Cloud SDK` (`com.xiaomi.micloud.sdk`), `Cross-Device Services` (`com.google.ambient.streaming`), `Google One` (`com.google.android.apps.subscriptions.red`), `Health Connect` (`com.google.android.apps.healthdata`), `Interconnectivity` (`com.xiaomi.mirror`), `Meet` (`com.google.android.apps.tachyon`), `Mi Ditto` (`com.miui.accessibility`), `MiCloudSync` (`com.miui.micloudsync`), `Private Compute Services` (`com.google.android.as.oss`), `Switch Access` (`com.google.android.accessibility.switchaccess`), `Terminal` (`com.android.virtualization.terminal`), `Work Setup` (`com.android.managedprovisioning`), `Xiaomi Cloud` (`com.miui.cloudservice`), `YouTube` (`com.google.android.youtube`), `YouTube Music` (`com.google.android.apps.youtube.music`).

</details>

<details>
<summary><strong>Tier 3: Caution / Core Replacement Needed (8 entries)</strong></summary>

> [!WARNING]
> Only remove these if you have already installed replacement apps (e.g., Fossify/Google Phone, Messages, Gallery) and understand the trade-offs. Core `com.android.phone` is **explicitly protected** and will never be removed.

- **Contacts and dialer** (`com.android.contacts`)
- **Messaging** (`com.android.mms`)
- **Gallery** (`com.miui.gallery`)
- **Media viewer** (`com.miui.mediaviewer`)
- **Package installer** (`com.miui.global.packageinstaller`)
- **Updater** (`com.android.updater`)
- **Xiaomi SIM Activation Service** (`com.xiaomi.simactivate.service`)
- **Telephony Overlay/Subpackage** (`com.android.phone.cust.overlay.miui` / `com.android.phone.*` — never `com.android.phone`)

</details>

---

## Root On-Device Cache Cleaners (`clean.sh`, `aggressive-clean.sh`, `cleanup.sh`)

### Features

- **App caches**: Clears `/data/data/*/cache`, `/data/data/*/code_cache`, `/data/user/0/*/cache`, `/data/user_de/0/*/cache`, and `/sdcard/Android/{data,obb}/*/cache` while preserving parent `cache/` directories and SELinux contexts.
- **System cache & OTA leftovers**: Cleans `/cache/*`, `/cache/ota/*`, `/cache/*.zip`, `/cache/recovery/last_log*`, `/cache/recovery/last_kmsg*`, `/data/ota_package/*`, and `/data/system/package_cache/*` while preserving `/cache/lost+found`, `/cache/recovery/`, and `/cache/recovery/command`.
- **Thumbnails & empty folders**: Clears `.thumbnails` caches while preserving `.nomedia` markers, and removes nested empty SD card directories without deleting `/sdcard/Android` or top-level media folders (`DCIM`, `Download`, etc.).
- **Logs & temp files**: Removes `/data/local/tmp/*`, `/data/log/*`, `/data/anr/*`, `/data/tombstones/*`, `/data/bugreports/*`, and incomplete downloads (`*.tmp`, `*.crdownload`, `*.part`).
- **Guarded orphaned app data cleanup (`cleanup.sh`)**: Compares `/data/data/*` against `pm list packages -u` using exact fixed-string matching and automatically aborts if `pm` is unavailable or returns empty output.
- **Dry-run support**: Preview everything with `-n` / `--dry-run` before deleting any files.

### Requirements & Installation (Root Cleaners)

- Rooted Android device (`su` via Magisk, KernelSU, APatch, or SuperSU)
- Termux, a local terminal emulator, or `adb shell`

```sh
adb push clean.sh aggressive-clean.sh cleanup.sh /data/local/tmp/
adb shell 'su -c "sh /data/local/tmp/cleanup.sh --dry-run"'
```

### Usage

#### 1. Standard Cleanup (`clean.sh`)
```sh
sh clean.sh
sh clean.sh --dry-run
```
Options: `-n` / `--dry-run`, `--root DIR`, `-h` / `--help`.

#### 2. Aggressive Cleanup (`aggressive-clean.sh`)
```sh
sh aggressive-clean.sh
sh aggressive-clean.sh --no-reboot
sh aggressive-clean.sh --yes
```
Options: `-n` / `--dry-run`, `--no-reboot`, `-y` / `--yes`, `--root DIR`, `-h` / `--help`.

#### 3. Full Verbose Cleanup (`cleanup.sh`)
```sh
su -c "sh cleanup.sh"
su -c "sh cleanup.sh --dry-run"
su -c "sh cleanup.sh --no-dalvik --no-orphans"
```
Options: `-n` / `--dry-run`, `--no-dalvik`, `--no-orphans`, `--root DIR`, `-h` / `--help`.

---

## Running Unit Tests

The repository includes an isolated unit and integration test suite in [`tests/run_tests.sh`](tests/run_tests.sh) that runs against temporary sandboxes with mocked system binaries (`id`, `su`, `pm`, `df`, `sync`, `reboot`, `adb`):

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
