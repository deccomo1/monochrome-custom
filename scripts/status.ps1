[CmdletBinding()]
param()

. "$PSScriptRoot\common.ps1"

function Show-Repo([string]$Label, [string]$Dir, [string]$UpstreamRef, [string]$CustomRef) {
    Write-Step $Label
    if (-not (Test-Path (Join-Path $Dir '.git'))) { Write-Host "  Not found: $Dir"; return }
    $branch = (& git -C $Dir symbolic-ref --quiet --short HEAD 2>$null)
    $head = (& git -C $Dir rev-parse --short HEAD 2>$null)
    $dirty = (& git -C $Dir status --porcelain)
    Write-Host "  Path: $Dir"
    Write-Host "  Branch: $branch   HEAD: $head   Dirty files: $(@($dirty | Where-Object { $_ }).Count)"
    if ($UpstreamRef) {
        $counts = (& git -C $Dir rev-list --left-right --count "$CustomRef...$UpstreamRef" 2>$null)
        if ($LASTEXITCODE -eq 0 -and $counts) {
            $parts = ($counts -join ' ').Trim() -split '\s+'
            Write-Host "  Commits vs ${UpstreamRef}: ahead $($parts[0]), behind $($parts[1])  (run git fetch to refresh remote refs)"
        }
    }
    $log = (& git -C $Dir log --oneline -3 2>$null)
    foreach ($line in $log) { Write-Host "    $line" }
}

Write-Step 'Installed Monochrome Desktop'
if (Test-Path $InstalledExeDefault) {
    $f = Get-Item $InstalledExeDefault
    $hash = (Get-FileHash $InstalledExeDefault -Algorithm SHA256).Hash.Substring(0, 16)
    Write-Host "  Exe: $($f.FullName)  ($($f.Length) bytes, modified $($f.LastWriteTime), sha256 $hash...)"
    $procs = Get-Process | Where-Object { $_.ProcessName -eq 'monochromedesktop' }
    if ($procs) { Write-Host "  Running: PID $(($procs | ForEach-Object { $_.Id }) -join ', ')" } else { Write-Host '  Running: no' }
} else {
    Write-Host "  Not installed at $InstalledExeDefault"
}

$cfgPath = Join-Path $env:APPDATA 'com.monochrome-music.monochrome\local_sync.json'
if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    Write-Host "  Shared folder: $($cfg.folder)"
    try {
        $lib = Invoke-RestMethod -Uri "http://127.0.0.1:48321/api/library?token=$($cfg.token)" -TimeoutSec 8
        Write-Host "  Sync server on 48321: $($lib.name) - $($lib.tracks.Count) tracks / $($lib.albums.Count) albums"
    } catch {
        Write-Host "  Sync server on 48321: not reachable (app closed, port busy, or firewall)"
    }
} else {
    Write-Host '  local_sync.json: not found (folder not shared yet)'
}

Show-Repo 'Desktop outer repo (monochromeDESKTOP)' $DesktopDirDefault 'origin/main' 'HEAD'
Show-Repo 'Desktop web frontend (monochromeDESKTOP\web, v2 checkout)' (Join-Path $DesktopDirDefault 'web') 'origin/v2' 'HEAD'
Show-Repo 'iOS repo (monochromeMOBILE, branch desktop-local-sync)' $MobileDirDefault 'origin/main' 'desktop-local-sync'

Write-Step 'IPA in Downloads'
if (Test-Path $IpaDefault) {
    $f = Get-Item $IpaDefault
    Write-Host "  $($f.FullName)  ($($f.Length) bytes, modified $($f.LastWriteTime))"
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($python) { & python (Join-Path $PSScriptRoot 'ipa-info.py') $IpaDefault }
} else {
    Write-Host "  Not found at $IpaDefault"
}

try {
    $headers = Get-GitHubHeaders
    Write-Step 'Latest mirror build run'
    $runs = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepoDefault/actions/runs?per_page=5"
    $mine = $runs.workflow_runs | Where-Object { $_.name -eq $WorkflowName } | Select-Object -First 1
    if ($mine) {
        Write-Host "  #$($mine.run_number) $($mine.status) / $($mine.conclusion)  head $($mine.head_sha.Substring(0,7))  $($mine.created_at)"
        Write-Host "  $($mine.html_url)"
    } else {
        Write-Host "  No '$WorkflowName' runs found."
    }

    Write-Step 'Latest upstream commits (for update checks)'
    foreach ($spec in @(
        @{ Label = 'desktop-app main'; Uri = 'https://api.github.com/repos/monochrome-music/desktop-app/commits/main' },
        @{ Label = 'monochrome v2'; Uri = 'https://api.github.com/repos/monochrome-music/monochrome/commits/v2' },
        @{ Label = 'mobile main'; Uri = 'https://api.github.com/repos/monochrome-music/mobile/commits/main' }
    )) {
        try {
            $c = Invoke-RestMethod -Headers $headers -Uri $spec.Uri
            $msg = ($c.commit.message -split "`n")[0]
            Write-Host "  $($spec.Label): $($c.sha.Substring(0,7)) ($($c.commit.author.date)) $msg"
        } catch {
            Write-Host "  $($spec.Label): could not query GitHub"
        }
    }
} catch {
    Write-Host ""
    Write-Warning "GitHub API check skipped: $($_.Exception.Message)"
}
