# Changelog

All notable changes to **android-root-cleaner** will be documented in this file.

## [1.0.0] - 2026-12-08

### Added
- **No-root ADB Xiaomi Global (MIUI / HyperOS) Debloater & ART/Dex Optimizer**:
  - `debloat.sh`: Beginner-friendly POSIX shell script for macOS, Linux, Git Bash, and WSL with interactive ADB setup guide, authorization retry loop, multi-device selector, 3 safety tiers (`safe`, `ecosystem`, `all`), `--dry-run`, automatic backup manifests, `--restore`, and ART/Dex optimization (`speed-profile`, `speed`, `bg-dexopt`).
  - `debloat.ps1` & `debloat-windows.bat`: Full Windows PowerShell equivalent and double-click launcher.
  - `bloatware-xiaomi-global.tsv`: Curated 72-app catalog grouped into `safe` (41), `ecosystem` (23), and `caution` (8) tiers, with strict protection against ever touching `com.android.phone`.
- **Unit & Integration Tests**:
  - Expanded `tests/run_tests.sh` to 11 test suites (159 assertions) covering `debloat.sh` mocked ADB workflows, catalog parity across TSV/`sh`/`ps1`, `com.android.phone` protection, `--restore`, and standalone fallback mode.
- **Documentation**:
  - Updated `README.md` with step-by-step beginner instructions for Mac, Windows, and Linux alongside the full 72-app catalog.

### Existing Foundation
- `clean.sh`, `aggressive-clean.sh`, and `cleanup.sh` for rooted Android devices (`mksh` / `/system/bin/sh`, Termux, ADB shell).
