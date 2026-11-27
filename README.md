# Android Root Cleaner

Minimal, POSIX-compatible cleanup scripts for rooted Android devices (`mksh` / `/system/bin/sh`, Termux, and ADB shell).

## Scripts Overview

| Script | Purpose | Dalvik/ART Wipe | Orphaned App Data | Auto Reboot |
| --- | --- | --- | --- | --- |
| [`clean.sh`](clean.sh) | Fast, safe standard cleanup | No | No | No |
| [`aggressive-clean.sh`](aggressive-clean.sh) | Deep cleanup + Dalvik wipe + reboot | Yes | No | Yes (5s countdown, `--no-reboot` supported) |
| [`cleanup.sh`](cleanup.sh) | Verbose, section-by-section cleaner with size & free-space summary | Yes (`--no-dalvik` supported) | Yes (`--no-orphans` supported) | No (prints reboot tip) |

## Features

- **App caches**: Clears `/data/data/*/cache`, `/data/data/*/code_cache`, `/data/user/0/*/cache`, `/data/user_de/0/*/cache`, and `/sdcard/Android/{data,obb}/*/cache` while preserving parent `cache/` directories and SELinux contexts.
- **System cache & OTA leftovers**: Cleans `/cache/*`, `/cache/ota/*`, `/cache/*.zip`, `/cache/recovery/last_log*`, `/cache/recovery/last_kmsg*`, `/data/ota_package/*`, and `/data/system/package_cache/*` while preserving `/cache/lost+found`, `/cache/recovery/`, and `/cache/recovery/command`.
- **Thumbnails & empty folders**: Clears `.thumbnails` caches while preserving `.nomedia` markers, and removes nested empty SD card directories without deleting `/sdcard/Android` or top-level media folders (`DCIM`, `Download`, etc.).
- **Logs & temp files**: Removes `/data/local/tmp/*`, `/data/log/*`, `/data/anr/*`, `/data/tombstones/*`, `/data/bugreports/*`, and incomplete downloads (`*.tmp`, `*.crdownload`, `*.part`).
- **Guarded orphaned app data cleanup (`cleanup.sh`)**: Compares `/data/data/*` against `pm list packages -u` using exact fixed-string matching and automatically aborts if `pm` is unavailable or returns empty output.
- **Dry-run support**: Preview everything with `-n` / `--dry-run` before deleting any files.

## Requirements

- Rooted Android device (`su` via Magisk, KernelSU, APatch, or SuperSU)
- Termux, a local terminal emulator, or `adb shell`

## Installation

### On-device (Termux)

```sh
git clone https://github.com/shovon05/android-root-cleaner.git
cd android-root-cleaner
```

### Via ADB from a computer

```sh
adb push clean.sh aggressive-clean.sh cleanup.sh /data/local/tmp/
adb shell 'su -c "sh /data/local/tmp/cleanup.sh --dry-run"'
```

## Usage

> [!TIP]
> Run with `--dry-run` first to preview what will be cleaned without modifying anything.

### 1. Standard Cleanup (`clean.sh`)

```sh
sh clean.sh
# Preview without deleting:
sh clean.sh --dry-run
```

Options:
- `-n`, `--dry-run` — Preview actions without deleting files
- `--root DIR` — Prefix all target paths with `DIR` (for offline/sandbox testing)
- `-h`, `--help` — Show usage information

### 2. Aggressive Cleanup (`aggressive-clean.sh`)

```sh
sh aggressive-clean.sh
# Clean without automatic reboot:
sh aggressive-clean.sh --no-reboot
# Skip the 5-second countdown before reboot:
sh aggressive-clean.sh --yes
```

Options:
- `-n`, `--dry-run` — Preview actions without deleting or rebooting
- `--no-reboot` — Run cleanup and `sync`, then skip reboot
- `-y`, `--yes` — Reboot immediately without the 5-second countdown
- `--root DIR` — Prefix all target paths with `DIR`
- `-h`, `--help` — Show usage information

### 3. Full Verbose Cleanup (`cleanup.sh`)

```sh
su -c "sh cleanup.sh"
# Preview with size estimates:
su -c "sh cleanup.sh --dry-run"
# Full cleanup without Dalvik wipe or orphan removal:
su -c "sh cleanup.sh --no-dalvik --no-orphans"
```

Options:
- `-n`, `--dry-run` — Preview all 8 sections and estimated reclaimable space
- `--no-dalvik` — Skip Section 2 (Dalvik/ART cache)
- `--no-orphans` — Skip Section 7 (Orphaned `/data/data` directories)
- `--root DIR` — Prefix all target paths with `DIR`
- `-h`, `--help` — Show usage information

## Running Unit Tests

The repository includes an isolated unit and integration test suite in [`tests/run_tests.sh`](tests/run_tests.sh) that runs against a temporary sandbox with mocked system binaries (`id`, `su`, `pm`, `df`, `sync`, `reboot`):

```sh
sh tests/run_tests.sh
```

You can also verify cross-shell compatibility under `dash` and `bash`:

```sh
dash tests/run_tests.sh && bash tests/run_tests.sh
```

## Warnings

- **Use at your own risk.** Root scripts directly modify `/data` and `/cache`.
- **First boot after Dalvik/ART cleanup**: Both [`aggressive-clean.sh`](aggressive-clean.sh) and [`cleanup.sh`](cleanup.sh) (unless `--no-dalvik` is passed) wipe `/data/dalvik-cache`, forcing Android to re-optimize apps on reboot. The first boot will take longer than usual—**do not interrupt it**.
- **Orphaned app data**: In [`cleanup.sh`](cleanup.sh), Section 7 removes `/data/data/<package>` directories for packages not reported by `pm list packages -u`. Run `--dry-run` first or pass `--no-orphans` if you use multiple Android user profiles or custom package setups.

## License

[MIT](License)
