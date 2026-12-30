[CmdletBinding()]
param(
    [string]$DesktopDir = '',
    [string]$InstalledExe = '',
    [switch]$NoInstall,
    [switch]$NoRelaunch,
    [switch]$InstallWebDeps
)

. "$PSScriptRoot\common.ps1"

if (-not $DesktopDir) { $DesktopDir = $DesktopDirDefault }
if (-not $InstalledExe) { $InstalledExe = $InstalledExeDefault }

$DesktopDir = (Resolve-Path $DesktopDir).Path
$web = Join-Path $DesktopDir 'web'
$tauriConf = Join-Path $DesktopDir 'src-tauri\tauri.conf.json'
$builtExe = Join-Path $DesktopDir 'src-tauri\target\release\monochromedesktop.exe'

if (-not (Test-Path $tauriConf)) { throw "Desktop source not found at $DesktopDir (missing src-tauri\tauri.conf.json)." }
if (-not (Test-Path (Join-Path $web 'package.json'))) { throw "Web frontend not found at $web. Clone deccomo1/monochrome (branch v2) into that folder." }

# Frontend dependencies (only installed when missing or requested).
$nodeModules = Join-Path $web 'node_modules'
if ($InstallWebDeps -or -not (Test-Path $nodeModules)) {
    Write-Step 'Installing web frontend dependencies (npm install)'
    Push-Location $web
    try { npm install --no-audit --no-fund --no-package-lock } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'npm install failed in web/.' }
}

$clang = Join-Path $env:APPDATA 'Python\Python310\site-packages\clang\native'
if (Test-Path $clang) {
    $env:LIBCLANG_PATH = $clang
} else {
    Write-Warning "Expected libclang folder not found: $clang. If the Tauri build fails with a bindgen/libclang error, install clang or set LIBCLANG_PATH."
}

$version = 'unknown'
try { $version = (Get-Content $tauriConf -Raw | ConvertFrom-Json).version } catch {}

Write-Step "Building Monochrome Desktop $version (npx tauri build --no-bundle)"
Push-Location $DesktopDir
try {
    npx tauri build --no-bundle
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
if ($code -ne 0) { throw "Desktop build failed (exit $code). The installed app was NOT changed." }
if (-not (Test-Path $builtExe)) { throw "Build finished but $builtExe was not found." }

if ($NoInstall) {
    Write-Host "Built: $builtExe"
    exit 0
}

if (-not (Test-Path (Split-Path $InstalledExe -Parent))) {
    throw "Installed app folder not found: $(Split-Path $InstalledExe -Parent). Install Monochrome Desktop once or pass -InstalledExe."
}

# Keep the previous installed exe so a bad build can be rolled back.
if (Test-Path $InstalledExe) {
    Copy-Item $InstalledExe "$InstalledExe.bak" -Force
    Write-Host "Backed up previous exe to $InstalledExe.bak"
}

Write-Step 'Stopping the running desktop app, installing the new exe'
Get-Process | Where-Object { $_.ProcessName -eq 'monochromedesktop' } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Copy-Item $builtExe $InstalledExe -Force
if ((Get-FileHash $builtExe).Hash -ne (Get-FileHash $InstalledExe).Hash) {
    throw "Installed exe hash does not match the built exe. Try copying $builtExe to $InstalledExe manually."
}
Write-Host "Installed: $InstalledExe"

if ($NoRelaunch) { exit 0 }

Start-Process -FilePath $InstalledExe
Start-Sleep -Seconds 4

$cfgPath = Join-Path $env:APPDATA 'com.monochrome-music.monochrome\local_sync.json'
if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    try {
        $lib = Invoke-RestMethod -Uri "http://127.0.0.1:48321/api/library?token=$($cfg.token)" -TimeoutSec 15
        Write-Host "Local sync server: $($lib.name) - $($lib.tracks.Count) tracks / $($lib.albums.Count) albums"
        Write-Host "Local Files panel should show the address/port and pairing code (same code as before)."
    } catch {
        Write-Warning "Desktop started, but the local sync server did not answer on port 48321 yet: $($_.Exception.Message)"
        Write-Warning 'Open Library > Local Files in the app and press Rescan if needed.'
    }
} else {
    Write-Warning 'No local_sync.json yet. In the desktop app open Library > Local Files and choose the shared music folder.'
}
