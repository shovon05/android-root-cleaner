<#
.SYNOPSIS
    Xiaomi Global (MIUI / HyperOS) ADB Debloater & Dex Optimizer for Windows.

.DESCRIPTION
    Beginner-friendly, NO-ROOT PowerShell script for Windows PCs.
    Connects to your Xiaomi phone over ADB, safely uninstalls bloatware for user 0
    (reversible anytime via -Restore), and runs ART/Dex bytecode optimization.

.EXAMPLE
    .\debloat.ps1
    .\debloat.ps1 -DryRun -Tier safe
    .\debloat.ps1 -Tier safe -Yes
    .\debloat.ps1 -DexOnly -DexMode speed
    .\debloat.ps1 -Restore "$env:USERPROFILE\.android-root-cleaner\debloat-backup-latest.txt"
#>

[CmdletBinding()]
param(
    [ValidateSet("safe", "ecosystem", "all", "")]
    [string]$Tier = "",

    [ValidateSet("speed-profile", "speed", "bg-dexopt", "none")]
    [string]$DexMode = "speed-profile",

    [switch]$DexOnly,
    [switch]$NoDexopt,
    [switch]$DryRun,
    [string]$Restore = "",
    [switch]$RestoreLatest,
    [string]$Serial = "",
    [string]$Catalog = "",
    [switch]$Yes,
    [switch]$Help
)

$ErrorActionPreference = "Continue"

if ($NoDexopt) {
    $DexMode = "none"
}

if ($Help) {
    Write-Host @"
Usage: .\debloat.ps1 [options]  (or double-click debloat-windows.bat)

Xiaomi Global (MIUI / HyperOS) ADB Debloater & Dex Optimizer (No Root Needed)

Options:
  -Tier <mode>       Debloat tier: safe | ecosystem | all
                     - safe:      Ads, telemetry, OEM/Meta/Microsoft bloat (recommended)
                     - ecosystem: safe + optional Google/Xiaomi ecosystem apps
                     - all:       safe + ecosystem + caution (Dialer, SMS, Gallery, etc.)
  -DexOnly           Skip debloating and only run ART/Dex optimization
  -DexMode <mode>    speed-profile (default) | speed | bg-dexopt | none
  -NoDexopt          Skip ART/Dex optimization
  -DryRun            Preview matched apps without uninstalling or running dexopt
  -Restore <target>  Restore package(s) from a backup manifest file or package name
  -RestoreLatest     Restore from the latest backup manifest
  -Serial <id>       Target a specific ADB device serial
  -Catalog <file>    Use a custom TSV bloatware catalog file
  -Yes               Skip confirmation prompts
  -Help              Show this help message
"@
    exit 0
}

$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$BackupDir = if ($env:DEBLOAT_LOG_DIR) { $env:DEBLOAT_LOG_DIR } else { Join-Path $env:USERPROFILE ".android-root-cleaner" }

function Write-Info([string]$Msg)   { Write-Host "[INFO]  $Msg" -ForegroundColor Cyan }
function Write-Ok([string]$Msg)     { Write-Host "[DONE]  $Msg" -ForegroundColor Green }
function Write-Dry([string]$Msg)    { Write-Host "[DRY]   $Msg" -ForegroundColor Cyan }
function Write-Warn([string]$Msg)   { Write-Host "[WARN]  $Msg" -ForegroundColor Yellow }
function Write-Err([string]$Msg)    { Write-Host "[ERR]   $Msg" -ForegroundColor Red }
function Write-Divider { Write-Host "----------------------------------------------------------" -ForegroundColor White }

function Find-Adb {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"),
        (Join-Path $env:USERPROFILE "scoop\shims\adb.exe"),
        "C:\platform-tools\adb.exe",
        "C:\ProgramData\chocolatey\bin\adb.exe",
        "C:\Program Files (x86)\Android\android-sdk\platform-tools\adb.exe"
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

function Invoke-Adb {
    param([string[]]$AdbArgs)
    if ($Serial) {
        & $script:AdbBin -s $Serial @AdbArgs 2>&1
    } else {
        & $script:AdbBin @AdbArgs 2>&1
    }
}

function Show-PhoneSetupGuide {
    Write-Host ""
    Write-Host "How to enable USB Debugging on your Xiaomi phone:" -ForegroundColor White
    Write-Host "  1. Open Settings -> About phone"
    Write-Host "  2. Tap 'OS version' (HyperOS) or 'MIUI version' 7 times until you are a developer"
    Write-Host "  3. Go to Settings -> Additional settings -> Developer options"
    Write-Host "  4. Turn ON 'USB debugging'"
    Write-Host "  5. (Recommended on Xiaomi) Also turn ON 'USB debugging (Security settings)'"
    Write-Host "  6. Connect your phone via USB cable (choose 'File Transfer / Android Auto' if asked)"
    Write-Host "  7. Tap 'Allow' on the 'Allow USB debugging?' popup on your phone screen"
    Write-Host ""
}

function Connect-AdbDevice {
    & $script:AdbBin start-server | Out-Null

    while ($true) {
        $lines = & $script:AdbBin devices 2>$null
        $devices = @()
        foreach ($line in $lines) {
            $clean = ($line -replace "`r", "").Trim()
            if (-not $clean -or $clean.StartsWith("List of devices")) { continue }
            $parts = $clean -split "\s+"
            if ($parts.Count -ge 2) {
                $devices += [PSCustomObject]@{ Serial = $parts[0]; State = $parts[1] }
            }
        }

        if ($Serial) {
            $match = $devices | Where-Object { $_.Serial -eq $Serial } | Select-Object -First 1
            if ($match -and $match.State -eq "device") { return }
            elseif ($match -and $match.State -eq "unauthorized") {
                Write-Warn "Device '$Serial' is connected but UNAUTHORIZED."
                Write-Host "Check your phone screen, tick 'Always allow from this computer', and tap Allow."
            } elseif ($match) {
                Write-Warn "Device '$Serial' is in state: $($match.State)"
            } else {
                Write-Warn "Device '$Serial' was not found."
            }
        } else {
            $ready = @($devices | Where-Object { $_.State -eq "device" })
            $unauth = @($devices | Where-Object { $_.State -eq "unauthorized" })

            if ($ready.Count -eq 1) {
                $script:Serial = $ready[0].Serial
                return
            } elseif ($ready.Count -gt 1) {
                if ($Yes) {
                    Write-Err "Multiple ADB devices detected. Re-run with -Serial <ID>."
                    $ready | ForEach-Object { Write-Host "  $($_.Serial)" }
                    exit 1
                }
                Write-Info "Multiple connected devices found:"
                for ($i = 0; $i -lt $ready.Count; $i++) {
                    Write-Host "  [$($i + 1)] $($ready[$i].Serial)"
                }
                $pick = Read-Host "Select device number [1]"
                if (-not $pick) { $pick = "1" }
                $idx = [int]$pick - 1
                if ($idx -ge 0 -and $idx -lt $ready.Count) {
                    $script:Serial = $ready[$idx].Serial
                    return
                }
                Write-Err "Invalid selection."
                exit 1
            } elseif ($unauth.Count -gt 0) {
                Write-Warn "Phone detected, waiting for ADB permission!"
                Write-Host "Look at your phone screen -> tick 'Always allow from this computer' -> tap Allow."
            } else {
                Write-Warn "No Xiaomi / Android device detected over ADB."
                Show-PhoneSetupGuide
            }
        }

        if ($Yes) {
            Write-Err "No authorized ADB device available. Enable USB debugging, accept the prompt, and try again."
            exit 1
        }

        $ans = Read-Host "Press Enter to re-check connection (or type q + Enter to quit)"
        if ($ans -eq "q" -or $ans -eq "Q") { exit 1 }
    }
}

function Get-EmbeddedCatalog {
    return @'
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
'@ -split "`r?`n"
}

function Get-CatalogRows {
    if ($Catalog) {
        if (-not (Test-Path $Catalog)) {
            Write-Err "Catalog file not found: $Catalog"
            exit 1
        }
        $rawLines = Get-Content -Path $Catalog -Encoding UTF8
    } else {
        $adjacent = Join-Path $ScriptDir "bloatware-xiaomi-global.tsv"
        if (Test-Path $adjacent) {
            $rawLines = Get-Content -Path $adjacent -Encoding UTF8
        } else {
            $rawLines = Get-EmbeddedCatalog
        }
    }

    $rows = @()
    foreach ($line in $rawLines) {
        $t = $line.Trim()
        if (-not $t -or $t.StartsWith("#")) { continue }
        $cols = $line -split "`t"
        if ($cols.Count -lt 3) { continue }
        $rows += [PSCustomObject]@{
            Tier     = $cols[0].Trim()
            AppName  = $cols[1].Trim()
            Patterns = $cols[2].Trim()
            Note     = if ($cols.Count -ge 4) { $cols[3].Trim() } else { "" }
        }
    }
    return $rows
}

function Invoke-RestorePackages([string]$Target) {
    if (-not $Target) {
        $latest = Join-Path $BackupDir "debloat-backup-latest.txt"
        if (Test-Path $latest) {
            $Target = $latest
            Write-Info "Using latest backup manifest: $Target"
        } else {
            Write-Err "No backup manifest found. Pass -Restore <file_or_package>."
            exit 1
        }
    }

    $pkgs = @()
    if (Test-Path $Target) {
        $pkgs = Get-Content -Path $Target | ForEach-Object { ($_ -replace "`r", "").Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") }
    } else {
        $pkgs = @($Target.Trim())
    }

    if ($pkgs.Count -eq 0) {
        Write-Warn "Nothing to restore."
        return
    }

    $restored = 0
    $failed = 0
    foreach ($pkg in $pkgs) {
        if ($DryRun) {
            Write-Dry "Would restore: $pkg"
            $restored++
        } else {
            $out = (Invoke-Adb @("shell", "cmd", "package", "install-existing", "--user", "0", $pkg) | Out-String)
            if ($out -match "installed for user|Success") {
                Write-Ok "Restored: $pkg"
                $restored++
            } else {
                $out2 = (Invoke-Adb @("shell", "cmd", "package", "install-existing", $pkg) | Out-String)
                if ($out2 -match "installed|Success") {
                    Write-Ok "Restored: $pkg"
                    $restored++
                } else {
                    Write-Warn "Could not restore $pkg ($($out2.Trim()))"
                    $failed++
                }
            }
        }
    }

    Write-Divider
    Write-Host "Restore finished: $restored succeeded, $failed failed."
}

function Invoke-DexOptimization([string]$Mode) {
    if ($Mode -eq "none") {
        Write-Info "Skipping ART/Dex optimization (-NoDexopt)."
        return
    }

    Write-Host ""
    Write-Divider
    Write-Host "Running ART / Dex Bytecode Optimization ($Mode)" -ForegroundColor White
    Write-Divider

    if ($DryRun) {
        switch ($Mode) {
            "speed-profile" { Write-Dry "Would run: adb -s $Serial shell cmd package compile -m speed-profile -a" }
            "speed"         { Write-Dry "Would run: adb -s $Serial shell cmd package compile -m speed -a" }
            "bg-dexopt"     { Write-Dry "Would run: adb -s $Serial shell cmd package bg-dexopt-job" }
        }
        return
    }

    Write-Info "Optimizing installed apps on device (this can take 1-5 minutes; keep USB connected)..."
    $dexArgs = switch ($Mode) {
        "speed-profile" { @("shell", "cmd", "package", "compile", "-m", "speed-profile", "-a") }
        "speed"         { @("shell", "cmd", "package", "compile", "-m", "speed", "-a") }
        "bg-dexopt"     { @("shell", "cmd", "package", "bg-dexopt-job") }
    }

    $dexOut = (Invoke-Adb $dexArgs | Out-String).Trim()
    $rc = $LASTEXITCODE

    if ($rc -eq 0 -and $dexOut -ne "Failure") {
        Write-Ok "Dex optimization ($Mode) completed: $(if ($dexOut) { $dexOut } else { 'Success' })"
        return
    }

    Write-Warn "Primary dexopt command returned: $dexOut"
    if ($Mode -eq "bg-dexopt") {
        Write-Info "Falling back to profile-guided compilation (cmd package compile -m speed-profile -a)..."
        $fbOut = (Invoke-Adb @("shell", "cmd", "package", "compile", "-m", "speed-profile", "-a") | Out-String).Trim()
        if ($LASTEXITCODE -eq 0) {
            Write-Ok "Fallback dex optimization completed: $(if ($fbOut) { $fbOut } else { 'Success' })"
            return
        }
        Write-Warn "Fallback dexopt returned: $fbOut"
    }
    Write-Warn "Dex optimization did not fully complete. Retry with: .\debloat.ps1 -DexOnly"
}

# ==============================================================================
#  MAIN
# ==============================================================================
Write-Divider
Write-Host "  Xiaomi Global ADB Debloater & Dex Optimizer (Windows)" -ForegroundColor White
Write-Divider

$script:AdbBin = Find-Adb
if (-not $script:AdbBin) {
    Write-Err "ADB (Android Debug Bridge) was not found on this PC."
    Write-Host ""
    Write-Host "Install Android Platform Tools first, then re-run this script:"
    Write-Host "  - Windows 10/11 (winget): winget install Google.PlatformTools"
    Write-Host "  - Scoop:                  scoop install adb"
    Write-Host "  - Or download ZIP from:   https://developer.android.com/tools/releases/platform-tools"
    Write-Host ""
    exit 1
}

Connect-AdbDevice

$devBrand   = ((Invoke-Adb @("shell", "getprop", "ro.product.manufacturer")) | Out-String).Trim()
$devModel   = ((Invoke-Adb @("shell", "getprop", "ro.product.model")) | Out-String).Trim()
$devAndroid = ((Invoke-Adb @("shell", "getprop", "ro.build.version.release")) | Out-String).Trim()
$devMiui    = ((Invoke-Adb @("shell", "getprop", "ro.miui.ui.version.name")) | Out-String).Trim()

Write-Ok "Connected: $(if ($devBrand) { $devBrand } else { 'Android' }) $(if ($devModel) { $devModel } else { 'Device' }) (Serial: $Serial | Android $(if ($devAndroid) { $devAndroid } else { '?' }) | MIUI/HyperOS $(if ($devMiui) { $devMiui } else { 'Global' }))"

if ($Restore -or $RestoreLatest) {
    Invoke-RestorePackages $Restore
    exit 0
}

if (-not $Tier -and -not $DexOnly) {
    Write-Host ""
    Write-Host "Choose what you want to do:" -ForegroundColor White
    Write-Host "  [1] Safe Debloat (Recommended) - Ads, telemetry, Meta/Microsoft/OEM bloat + Dexopt"
    Write-Host "  [2] Safe + Ecosystem Debloat   - Also removes Chrome, YouTube, Xiaomi Cloud, Auto, etc."
    Write-Host "  [3] Full Debloat (All 72)      - Includes Caution apps (Dialer, SMS, Gallery, Updater)"
    Write-Host "  [4] Preview Only (Dry Run)     - Scan phone and show matching Safe bloatware"
    Write-Host "  [5] Dex Optimization Only      - Speed up app launches without uninstalling apps"
    Write-Host "  [6] Restore Apps               - Re-enable apps from last backup manifest"
    Write-Host "  [0] Exit"
    Write-Host ""
    $choice = Read-Host "Enter choice [1]"
    if (-not $choice) { $choice = "1" }

    switch ($choice) {
        "1" { $Tier = "safe" }
        "2" { $Tier = "ecosystem" }
        "3" { $Tier = "all" }
        "4" { $Tier = "safe"; $DryRun = $true }
        "5" { $DexOnly = $true }
        "6" { Invoke-RestorePackages ""; exit 0 }
        "0" { exit 0 }
        default { Write-Err "Invalid choice: $choice"; exit 1 }
    }
}

if ($DexOnly) {
    Invoke-DexOptimization $DexMode
    exit 0
}

if (-not $Tier) { $Tier = "safe" }

Write-Info "Scanning installed packages on device (user 0)..."
$rawPkgs = Invoke-Adb @("shell", "pm", "list", "packages", "--user", "0")
$installed = @()
foreach ($l in $rawPkgs) {
    $clean = ($l -replace "`r", "").Trim()
    if ($clean.StartsWith("package:")) {
        $installed += $clean.Substring(8)
    }
}
if ($installed.Count -eq 0) {
    $rawPkgs = Invoke-Adb @("shell", "pm", "list", "packages")
    foreach ($l in $rawPkgs) {
        $clean = ($l -replace "`r", "").Trim()
        if ($clean.StartsWith("package:")) {
            $installed += $clean.Substring(8)
        }
    }
}

if ($installed.Count -eq 0) {
    Write-Err "Could not retrieve installed packages from device."
    exit 1
}
Write-Info "Found $($installed.Count) installed packages on device."

$catalogRows = Get-CatalogRows
$seen = @{}
$matches = @()

foreach ($row in $catalogRows) {
    $include = ($Tier -eq "safe" -and $row.Tier -eq "safe") -or
               ($Tier -eq "ecosystem" -and ($row.Tier -eq "safe" -or $row.Tier -eq "ecosystem")) -or
               ($Tier -eq "all")
    if (-not $include) { continue }

    foreach ($rawPat in ($row.Patterns -split ",")) {
        $pat = $rawPat.Trim()
        if (-not $pat) { continue }
        $isPrefix = $pat.EndsWith("*")
        $prefix = if ($isPrefix) { $pat.Substring(0, $pat.Length - 1) } else { $pat }

        foreach ($pkg in $installed) {
            if (-not $pkg -or $pkg -eq "com.android.phone") { continue }
            $hit = if ($isPrefix) { $pkg.StartsWith($prefix) } else { $pkg -eq $pat }
            if ($hit -and -not $seen.ContainsKey($pkg)) {
                $seen[$pkg] = $true
                $matches += [PSCustomObject]@{
                    Tier    = $row.Tier
                    AppName = $row.AppName
                    Package = $pkg
                    Note    = $row.Note
                }
            }
        }
    }
}

Write-Host ""
Write-Divider
Write-Host "Matched Bloatware Packages (Tier: $Tier)" -ForegroundColor White
Write-Divider

if ($matches.Count -eq 0) {
    Write-Ok "No matching bloatware packages are currently installed for user 0."
    Invoke-DexOptimization $DexMode
    exit 0
}

$hasCaution = $false
foreach ($m in $matches) {
    switch ($m.Tier) {
        "safe"      { Write-Host ("  [safe]      {0,-28} {1}" -f $m.AppName, $m.Package) }
        "ecosystem" { Write-Host ("  [ecosystem] {0,-28} {1}" -f $m.AppName, $m.Package) }
        "caution"   { Write-Host ("  [CAUTION]   {0,-28} {1}  ({2})" -f $m.AppName, $m.Package, $m.Note) -ForegroundColor Yellow; $hasCaution = $true }
    }
}

Write-Host ""
Write-Host "Total matched packages: $($matches.Count)"

if ($DryRun) {
    Write-Host ""
    Write-Dry "Dry-run mode: no apps were uninstalled."
    Invoke-DexOptimization $DexMode
    exit 0
}

if (-not $Yes) {
    if ($hasCaution) {
        Write-Host ""
        Write-Warn "CAUTION packages are included! Removing Contacts/Dialer, Messaging, Gallery, or"
        Write-Warn "Package Installer can break calls, SMS, camera preview, or APK sideloading unless"
        Write-Warn "you already installed alternatives."
        $confirm = Read-Host "Type YES in all caps to proceed with uninstalling $($matches.Count) packages"
        if ($confirm -cne "YES") {
            Write-Info "Cancelled by user. Nothing was changed."
            exit 0
        }
    } else {
        Write-Host ""
        $confirm = Read-Host "Proceed with uninstalling $($matches.Count) packages for user 0? [Y/n]"
        if ($confirm -and $confirm -notmatch "^(y|yes)$") {
            Write-Info "Cancelled by user. Nothing was changed."
            exit 0
        }
    }
}

if (-not (Test-Path $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}
$ts = Get-Date -Format "yyyyMMdd-HHmmss"
$safeSerial = $Serial -replace "[^A-Za-z0-9._-]", "_"
$manifestPath = Join-Path $BackupDir "debloat-backup-$safeSerial-$ts.txt"
$latestPath = Join-Path $BackupDir "debloat-backup-latest.txt"

@(
    "# Android Root Cleaner ADB Debloat Backup ($ts)"
    "# Device: $devBrand $devModel ($Serial) | Tier: $Tier"
    "# Restore with: .\debloat.ps1 -Restore `"$manifestPath`""
) | Set-Content -Path $manifestPath -Encoding UTF8

$removed = 0
$failed = 0

Write-Host ""
Write-Info "Uninstalling matched packages for user 0..."
foreach ($m in $matches) {
    $res = (Invoke-Adb @("shell", "pm", "uninstall", "--user", "0", $m.Package) | Out-String).Trim()
    if ($res -match "Success") {
        Write-Ok "Uninstalled: $($m.Package)"
        Add-Content -Path $manifestPath -Value $m.Package -Encoding UTF8
        $removed++
    } else {
        Write-Warn "Skipped/Failed ($($m.Package)): $res"
        $failed++
    }
}

Copy-Item -Path $manifestPath -Destination $latestPath -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Divider
Write-Ok "Debloat complete: $removed uninstalled, $failed skipped/failed."
Write-Info "Restore manifest saved: $manifestPath"
Write-Info "To undo anytime: .\debloat.ps1 -Restore `"$manifestPath`""

Invoke-DexOptimization $DexMode

Write-Host ""
Write-Divider
Write-Ok "All done! Reboot your phone once if you want a completely fresh start."
Write-Divider
