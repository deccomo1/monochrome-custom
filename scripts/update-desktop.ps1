[CmdletBinding()]
param(
    [string]$DesktopDir = '',
    [string]$InstalledExe = '',
    [switch]$NoBuild,
    [switch]$NoPush,
    [switch]$SkipPatches,
    [switch]$InstallWebDeps
)

. "$PSScriptRoot\common.ps1"

if (-not $DesktopDir) { $DesktopDir = $DesktopDirDefault }
if (-not $InstalledExe) { $InstalledExe = $InstalledExeDefault }
if (-not (Test-Path $DesktopDir)) { throw "Desktop source folder not found: $DesktopDir" }

$DesktopDir = (Resolve-Path $DesktopDir).Path
$web = Join-Path $DesktopDir 'web'
$toolkit = Split-Path $PSScriptRoot -Parent
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$today = Get-Date -Format 'yyyy-MM-dd'
$env:GIT_TERMINAL_PROMPT = '0'

function Get-RepoValue {
    param([string]$Dir, [string[]]$GitArgs)
    $out = & git -C $Dir @GitArgs 2>$null
    if ($LASTEXITCODE -ne 0) { return $null }
    return (($out | Out-String).Trim())
}

function Assert-CleanRepo {
    param([string]$Dir, [string]$Label, [string]$ExpectedBranch)
    $isRepo = Get-RepoValue $Dir @('rev-parse', '--is-inside-work-tree')
    if ($isRepo -ne 'true') { throw "$Label not found as a git repo at $Dir." }
    $dirty = @(& git -C $Dir status --porcelain 2>&1 | Where-Object { "$_".Trim() })
    if ($LASTEXITCODE -ne 0) { throw "git status failed in $Label at $Dir." }
    if ($dirty.Count -gt 0) {
        throw "$Label has uncommitted changes. Commit or stash them before updating:`n$($dirty -join "`n")"
    }
    $branch = Get-RepoValue $Dir @('symbolic-ref', '--quiet', '--short', 'HEAD')
    if ($branch -ne $ExpectedBranch) {
        throw "$Label is on branch '$branch'; expected '$ExpectedBranch'. Switch with: git -C `"$Dir`" checkout $ExpectedBranch"
    }
    $gitDir = Get-RepoValue $Dir @('rev-parse', '--absolute-git-dir')
    foreach ($marker in @('rebase-merge', 'rebase-apply')) {
        if (Test-Path (Join-Path $gitDir $marker)) {
            throw "$Label has a rebase already in progress. Finish it with `"git -C `"$Dir`" rebase --continue`" or cancel it with `"git -C `"$Dir`" rebase --abort`", then run update-desktop.cmd again."
        }
    }
}

function Ensure-Remote {
    param([string]$Dir, [string]$Name, [string]$Url)
    $current = Get-RepoValue $Dir @('remote', 'get-url', $Name)
    if (-not $current) {
        & git -C $Dir remote add $Name $Url | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not add git remote '$Name' in $Dir." }
    }
}

function Update-Repo {
    param([string]$Dir, [string]$Label, [string]$UpstreamRef)

    $oldHead = Get-RepoValue $Dir @('rev-parse', 'HEAD')
    $upstreamHead = Get-RepoValue $Dir @('rev-parse', $UpstreamRef)
    if (-not $upstreamHead) { throw "Could not resolve $UpstreamRef in $Label." }

    & git -C $Dir merge-base --is-ancestor $UpstreamRef HEAD 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  $Label already includes $UpstreamRef ($($upstreamHead.Substring(0, 7)))."
        return [pscustomobject]@{
            Label = $Label; Dir = $Dir; Changed = $false; Conflict = $false
            OldHead = $oldHead; NewHead = $oldHead; Upstream = $upstreamHead; Backup = $null; Conflicts = @()
        }
    }

    $short = Get-RepoValue $Dir @('rev-parse', '--short', 'HEAD')
    $upShort = Get-RepoValue $Dir @('rev-parse', '--short', $UpstreamRef)
    $backup = "backup/pre-update-$stamp"
    & git -C $Dir branch -f $backup HEAD | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not create backup branch $backup in $Label." }

    Write-Step "$Label - rebasing your custom changes from $short onto official $upShort"
    $incoming = @(& git -C $Dir log --oneline --no-decorate "HEAD..$UpstreamRef" 2>$null)
    if ($incoming.Count -gt 0) {
        $incoming | Select-Object -First 12 | ForEach-Object { Write-Host "  new upstream: $_" }
        if ($incoming.Count -gt 12) { Write-Host "  ... and $($incoming.Count - 12) more" }
    }

    & git -C $Dir -c core.editor=true rebase $UpstreamRef 2>&1 | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        $conflicts = @(& git -C $Dir diff --name-only --diff-filter=U 2>$null | Where-Object { "$_".Trim() })
        return [pscustomobject]@{
            Label = $Label; Dir = $Dir; Changed = $false; Conflict = $true
            OldHead = $oldHead; NewHead = $oldHead; Upstream = $upstreamHead; Backup = $backup; Conflicts = $conflicts
        }
    }

    $newHead = Get-RepoValue $Dir @('rev-parse', 'HEAD')
    return [pscustomobject]@{
        Label = $Label; Dir = $Dir; Changed = $true; Conflict = $false
        OldHead = $oldHead; NewHead = $newHead; Upstream = $upstreamHead; Backup = $backup; Conflicts = @()
    }
}

function Stop-ForConflict {
    param($Result)
    Write-Host ""
    Write-Host "Update paused: official changes conflict with your custom changes in $($Result.Label)." -ForegroundColor Yellow
    if ($Result.Conflicts.Count -gt 0) {
        Write-Host "Conflicting files:"
        foreach ($file in $Result.Conflicts) { Write-Host "  $file" }
    }
    Write-Host ""
    Write-Host "The installed Monochrome app was NOT changed."
    Write-Host "Your previous custom source is saved on branch: $($Result.Backup)"
    Write-Host "Cancel the update:"
    Write-Host "  git -C `"$($Result.Dir)`" rebase --abort"
    Write-Host "Or resolve the conflicts above, then continue:"
    Write-Host "  git -C `"$($Result.Dir)`" add <resolved-file>"
    Write-Host "  git -C `"$($Result.Dir)`" rebase --continue"
    Write-Host "Then run update-desktop.cmd again. For help, give this output and AI-HANDOFF.md to an AI."
    exit 1
}

function Update-PatchFolder {
    param([string]$Dir, [string]$Ref, [string]$OutDir)
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    Get-ChildItem $OutDir -Filter '*.patch' -ErrorAction SilentlyContinue | Remove-Item -Force
    $formatted = @(& git -C $Dir format-patch "$Ref..HEAD" -o $OutDir --zero-commit 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Could not write patches in $OutDir.`n$($formatted -join "`n")" }
    $diff = @(& git -C $Dir diff "$Ref..HEAD" 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Could not write combined.patch in $OutDir." }
    Set-Content -Path (Join-Path $OutDir 'combined.patch') -Value $diff -Encoding UTF8
}

function Update-ToolkitDocs {
    param(
        [string]$OuterHead, [string]$OuterBase, [int]$OuterCount,
        [string]$WebHead, [string]$WebBase, [int]$WebCount,
        [string]$Version
    )

    $patchReadme = Join-Path $toolkit 'patches\README.md'
    if (Test-Path $patchReadme) {
        $outerRow = '| `desktop-outer/` | `{0}` | `monochrome-music/desktop-app` `main` | `{1}` ({2} commits) | `deccomo1/monochrome-desktop-custom` `main` |' -f $OuterBase, $OuterHead, $OuterCount
        $webRow = '| `web-v2/` | `{0}` | `monochrome-music/monochrome` `v2` | `{1}` ({2} commits) | `deccomo1/monochrome` `v2` |' -f $WebBase, $WebHead, $WebCount
        $text = Get-Content $patchReadme -Raw
        $text = [regex]::Replace($text, '(?m)^\| Folder \| Base commit \| Base branch \| Custom HEAD at .* \| Backup source \|$', "| Folder | Base commit | Base branch | Custom HEAD at $today | Backup source |")
        $text = [regex]::Replace($text, '(?m)^\| `desktop-outer/` \|.*$', $outerRow)
        $text = [regex]::Replace($text, '(?m)^\| `web-v2/` \|.*$', $webRow)
        $tipsNote = '- Upstream tips: run `scripts\status.ps1`. Desktop custom bases above were refreshed on {0}; rebase custom branches onto newer upstream tips before applying these patches blindly.' -f $today
        $text = [regex]::Replace($text, '(?m)^(?:- )?Upstream tips .*$', $tipsNote)
        Set-Content -Path $patchReadme -Value $text -NoNewline -Encoding UTF8
    }

    $statePath = Join-Path $toolkit 'STATE.md'
    if (Test-Path $statePath) {
        $installedLine = '- Desktop installed: `{0}`, Monochrome Desktop {1} (custom exe from desktop HEAD `{2}` + web v2 `{3}`, rebuilt/installed by `update-desktop.ps1`).' -f $InstalledExe, $Version, $OuterHead, $WebHead
        $outerLine = '- Desktop outer repo: `main` @ `{0}`, {1} custom commits over upstream base `{2}`; backup `deccomo1/monochrome-desktop-custom` `main`.' -f $OuterHead, $OuterCount, $OuterBase
        $webLine = '- Desktop web v2 repo: `v2` @ `{0}`, {1} custom commits over base `{2}`; fork `deccomo1/monochrome` `v2`.' -f $WebHead, $WebCount, $WebBase
        $text = Get-Content $statePath -Raw
        $text = [regex]::Replace($text, '(?m)^# State snapshot .*$', "# State snapshot - $today")
        $text = [regex]::Replace($text, '(?m)^- Desktop installed:.*$', $installedLine)
        $text = [regex]::Replace($text, '(?m)^- Desktop outer repo:.*$', $outerLine)
        $text = [regex]::Replace($text, '(?m)^- Desktop web v2 repo:.*$', $webLine)
        $tipsPrefix = '- Upstream tips checked on {0}: desktop-app `{1}`, monochrome v2 `{2}`,' -f $today, $OuterBase, $WebBase
        $text = [regex]::Replace($text, '- Upstream tips checked on [^:]+: desktop-app `[^`]+`, monochrome v2 `[^`]+`,', $tipsPrefix)
        Set-Content -Path $statePath -Value $text -NoNewline -Encoding UTF8
    }

    $handoffPath = Join-Path $toolkit 'AI-HANDOFF.md'
    if (Test-Path $handoffPath) {
        $statePrefix = '- Current state ({0}): desktop outer HEAD `{1}` ({2} custom commits on base `{3}`), web v2 HEAD `{4}` ({5} custom commits on base `{6}`)' -f $today, $OuterHead, $OuterCount, $OuterBase, $WebHead, $WebCount, $WebBase
        $pattern = '(?m)^- Current state \([^)]*\): desktop outer HEAD `[^`]+` \(\d+ custom commits on base `[^`]+`\), web v2 HEAD `[^`]+` \(\d+ custom commits on base `[^`]+`\)'
        $text = Get-Content $handoffPath -Raw
        $text = [regex]::Replace($text, $pattern, $statePrefix)
        Set-Content -Path $handoffPath -Value $text -NoNewline -Encoding UTF8
    }
}

# Make sure the repos are safe to modify.
Assert-CleanRepo $DesktopDir 'Desktop outer repo' 'main'
Assert-CleanRepo $web 'Web frontend repo' 'v2'

Ensure-Remote $DesktopDir 'custom' 'https://github.com/deccomo1/monochrome-desktop-custom.git'
Ensure-Remote $web 'origin' 'https://github.com/deccomo1/monochrome.git'
Ensure-Remote $web 'upstream' 'https://github.com/monochrome-music/monochrome.git'

Write-Step 'Fetching latest official Monochrome Desktop and web updates'
& git -C $DesktopDir fetch origin --prune 2>&1 | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { throw 'Could not fetch Monochrome Desktop upstream from origin. Check your internet connection.' }
& git -C $web fetch upstream --prune 2>&1 | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { throw 'Could not fetch Monochrome web upstream from upstream. Check your internet connection.' }

$outerResult = Update-Repo $DesktopDir 'Desktop outer repo' 'origin/main'
if ($outerResult.Conflict) { Stop-ForConflict $outerResult }
$webResult = Update-Repo $web 'Web frontend repo' 'upstream/v2'
if ($webResult.Conflict) { Stop-ForConflict $webResult }

if ($webResult.Changed) {
    $packageFiles = @(& git -C $web diff --name-only $webResult.OldHead $webResult.NewHead -- package.json package-lock.json bun.lock bun.lockb 2>$null | Where-Object { "$_".Trim() })
    if ($packageFiles.Count -gt 0) {
        Write-Step 'Updating web frontend dependencies (npm install)'
        Push-Location $web
        try { npm install --no-audit --no-fund --no-package-lock } finally { Pop-Location }
        if ($LASTEXITCODE -ne 0) { throw 'npm install failed after the web update. Fix the npm error, then run build-desktop.cmd (source is already updated).' }
    }
}

$sourceVersion = 'unknown'
try { $sourceVersion = (Get-Content (Join-Path $DesktopDir 'src-tauri\tauri.conf.json') -Raw | ConvertFrom-Json).version } catch {}
$installedVersion = 'not installed'
if (Test-Path $InstalledExe) {
    try { $installedVersion = (Get-Item $InstalledExe).VersionInfo.ProductVersion } catch {}
}
Write-Host ""
Write-Host "  Installed exe: $installedVersion  ->  Source after update: $sourceVersion"

if ($NoBuild) {
    Write-Host "Source is updated (build skipped with -NoBuild). Run build-desktop.cmd when ready."
    exit 0
}

Write-Step "Building and installing custom Monochrome Desktop $sourceVersion"
$buildArgs = @{ DesktopDir = $DesktopDir; InstalledExe = $InstalledExe }
if ($InstallWebDeps) { $buildArgs['InstallWebDeps'] = $true }
try {
    & (Join-Path $PSScriptRoot 'build-desktop.ps1') @buildArgs
} catch {
    Write-Host ""
    Write-Host "Source update succeeded, but building/installing failed: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "The installed app was NOT changed. Your source is already rebased; fix the build error, then run build-desktop.cmd."
    Write-Host "Previous source backups: $($outerResult.Backup) (desktop), $($webResult.Backup) (web)"
    exit 1
}

# Cargo updates the root package version in Cargo.lock during the build when upstream
# bumped Cargo.toml without committing the matching lockfile entry.
$lockDirty = @(& git -C $DesktopDir status --porcelain -- src-tauri/Cargo.lock 2>$null | Where-Object { "$_".Trim() })
if ($lockDirty.Count -gt 0) {
    & git -C $DesktopDir add src-tauri/Cargo.lock 2>&1 | Out-Null
    & git -C $DesktopDir commit -m "Update Cargo.lock for version $sourceVersion" 2>&1 | ForEach-Object { Write-Host "  $_" }
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Could not commit the Cargo.lock version update.' }
}
$outerLeft = @(& git -C $DesktopDir status --porcelain 2>$null | Where-Object { "$_".Trim() })
if ($outerLeft.Count -gt 0) { Write-Warning "Desktop repo has uncommitted changes after the build: $($outerLeft -join ', ')" }
$webLeft = @(& git -C $web status --porcelain 2>$null | Where-Object { "$_".Trim() })
if ($webLeft.Count -gt 0) { Write-Warning "Web repo has uncommitted changes after the build: $($webLeft -join ', ')" }

if (-not $NoPush) {
    Write-Step 'Saving updated custom source to backup remotes'
    & git -C $DesktopDir push --force-with-lease custom main 2>&1 | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not push desktop outer repo to custom/main. The app is installed; retry later with: git -C `"$DesktopDir`" push --force-with-lease custom main"
    }
    & git -C $web push --force-with-lease origin v2 2>&1 | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not push web repo to origin/v2. The app is installed; retry later with: git -C `"$web`" push --force-with-lease origin v2"
    }
}

if (-not $SkipPatches) {
    Write-Step 'Refreshing toolkit patches and state'
    $outerHeadFull = Get-RepoValue $DesktopDir @('rev-parse', 'HEAD')
    $outerHead = Get-RepoValue $DesktopDir @('rev-parse', '--short', 'HEAD')
    $outerBase = Get-RepoValue $DesktopDir @('rev-parse', '--short', 'origin/main')
    $outerCount = [int](Get-RepoValue $DesktopDir @('rev-list', '--count', 'origin/main..HEAD'))
    $webHead = Get-RepoValue $web @('rev-parse', '--short', 'HEAD')
    $webBase = Get-RepoValue $web @('rev-parse', '--short', 'upstream/v2')
    $webCount = [int](Get-RepoValue $web @('rev-list', '--count', 'upstream/v2..HEAD'))
    $patchRoot = Join-Path $toolkit 'patches'
    Update-PatchFolder $DesktopDir 'origin/main' (Join-Path $patchRoot 'desktop-outer')
    Update-PatchFolder $web 'upstream/v2' (Join-Path $patchRoot 'web-v2')
    Update-ToolkitDocs -OuterHead $outerHead -OuterBase $outerBase -OuterCount $outerCount -WebHead $webHead -WebBase $webBase -WebCount $webCount -Version $sourceVersion
    Write-Host "  Patches and docs refreshed for desktop $outerHead and web $webHead."
}

Write-Host ""
Write-Host "Update complete: custom changes are on top of the latest official update and installed." -ForegroundColor Green
