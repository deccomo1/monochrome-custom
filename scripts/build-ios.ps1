[CmdletBinding()]
param(
    [string]$MobileDir = '',
    [string]$Branch = 'desktop-local-sync',
    [string]$MirrorRepo = '',
    [string]$ForkRepo = 'deccomo1/mobile',
    [string]$OutIpa = '',
    [int]$TimeoutMinutes = 90,
    [switch]$SkipForkPush
)

. "$PSScriptRoot\common.ps1"

if (-not $MobileDir) { $MobileDir = $MobileDirDefault }
if (-not $MirrorRepo) { $MirrorRepo = $MirrorRepoDefault }
if (-not $OutIpa) { $OutIpa = $IpaDefault }
$MobileDir = (Resolve-Path $MobileDir).Path

$gitDir = Join-Path $MobileDir '.git'
if (-not (Test-Path $gitDir)) { throw "Mobile source repo not found at $MobileDir." }

$status = & git -C $MobileDir status --porcelain
if ($LASTEXITCODE -ne 0) { throw 'git status failed in the mobile repo.' }
if ($status) {
    throw "The mobile working tree has uncommitted changes. Commit them first - the IPA is built from the committed HEAD snapshot."
}

$currentBranch = (& git -C $MobileDir symbolic-ref --quiet --short HEAD 2>$null)
if ($currentBranch -ne $Branch) {
    Write-Warning "You are on branch '$currentBranch' but building mirror branch '$Branch'. Switch with: git -C `"$MobileDir`" checkout $Branch"
}

$head = (& git -C $MobileDir rev-parse --short HEAD).Trim()
$headers = Get-GitHubHeaders
$env:GIT_TERMINAL_PROMPT = '0'

if (-not $SkipForkPush) {
    Write-Step "Pushing source branch $Branch to $ForkRepo"
    & git -C $MobileDir push "https://github.com/$ForkRepo.git" "HEAD:refs/heads/$Branch" 2>&1 | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not push to $ForkRepo (source backup). Continuing with the mirror build."
    }
}

# Make sure the non-fork build mirror exists (GitHub disables Actions on forks with heavy use).
$mirrorName = $MirrorRepo.Split('/')[-1]
try {
    Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo" | Out-Null
} catch {
    Write-Step "Creating build mirror repo $MirrorRepo"
    $body = @{
        name = $mirrorName
        private = $false
        description = 'Unsigned iOS IPA build mirror for the Monochrome desktop-local-sync branch'
        has_issues = $false
        has_wiki = $false
        has_projects = $false
        auto_init = $false
    } | ConvertTo-Json
    Invoke-RestMethod -Headers $headers -Method Post -Uri 'https://api.github.com/user/repos' -ContentType 'application/json' -Body $body | Out-Null
}

# Build an orphan snapshot of the current tree (works even if the local clone is shallow).
$tree = (& git -C $MobileDir rev-parse 'HEAD^{tree}').Trim()
if ($LASTEXITCODE -ne 0) { throw 'Could not read the HEAD tree.' }
$message = "Monochrome desktop-local-sync build snapshot $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
$snapshot = (& git -C $MobileDir commit-tree $tree -m $message).Trim()
if ($LASTEXITCODE -ne 0 -or -not $snapshot) { throw 'Could not create the snapshot commit.' }

Write-Step "Pushing snapshot $($snapshot.Substring(0,7)) to $MirrorRepo ($Branch) to trigger the IPA build"
& git -C $MobileDir push --force "https://github.com/$MirrorRepo.git" "${snapshot}:refs/heads/$Branch" 2>&1 | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { throw "Could not push the snapshot to https://github.com/$MirrorRepo.git" }

# Find the workflow run created for this snapshot.
$run = $null
$appearDeadline = (Get-Date).AddMinutes(3)
while (-not $run -and (Get-Date) -lt $appearDeadline) {
    Start-Sleep -Seconds 8
    $resp = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo/actions/runs?per_page=15"
    $run = $resp.workflow_runs | Where-Object {
        $_.head_sha -eq $snapshot -and $_.name -eq $WorkflowName
    } | Select-Object -First 1
}
if (-not $run) {
    throw "No '$WorkflowName' run appeared for $snapshot after 3 minutes. Open https://github.com/$MirrorRepo/actions and check for errors."
}

Write-Host "Run #$($run.run_number) started: $($run.html_url)"
$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$lastLine = ''
while ($run.status -ne 'completed') {
    if ((Get-Date) -gt $deadline) { throw "Timed out after $TimeoutMinutes minutes waiting for $($run.html_url)" }
    Start-Sleep -Seconds 15
    $run = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo/actions/runs/$($run.id)"
    $stepName = ''
    try {
        $jobs = (Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo/actions/runs/$($run.id)/jobs").jobs
        $active = $jobs | ForEach-Object { $_.steps } | Where-Object { $_.status -eq 'in_progress' } | Select-Object -First 1
        if ($active) { $stepName = $active.name }
    } catch {}
    $stepText = ''
    if ($stepName) { $stepText = " - $stepName" }
    $line = "$($run.status)$stepText"
    if ($line -ne $lastLine) {
        Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $line)
        $lastLine = $line
    }
}

if ($run.conclusion -ne 'success') {
    $logDir = Join-Path $env:TEMP "monochrome-ios-build-logs-$($run.id)"
    try {
        $logsZip = Join-Path $env:TEMP "monochrome-ios-build-logs-$($run.id).zip"
        Invoke-WebRequest -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo/actions/runs/$($run.id)/logs" -OutFile $logsZip
        if (Test-Path $logDir) { Remove-Item $logDir -Recurse -Force }
        Expand-Archive -Path $logsZip -DestinationPath $logDir -Force
    } catch {
        Write-Warning "Could not download logs: $($_.Exception.Message)"
    }
    $logNote = ''
    if (Test-Path $logDir) { $logNote = " Logs: $logDir" }
    throw "iOS build finished as '$($run.conclusion)'. Run: $($run.html_url)$logNote"
}

# Download the ios-ipa artifact and copy the IPA to Downloads.
$arts = Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$MirrorRepo/actions/runs/$($run.id)/artifacts"
$artifact = $arts.artifacts | Where-Object { $_.name -eq 'ios-ipa' } | Select-Object -First 1
if (-not $artifact) { throw "Run succeeded but no 'ios-ipa' artifact was found: $($run.html_url)" }

Write-Step 'Downloading the IPA artifact'
$zip = Join-Path $env:TEMP "monochrome-ios-ipa-$($run.id).zip"
Invoke-WebRequest -Headers $headers -Uri $artifact.archive_download_url -OutFile $zip
$extract = Join-Path $env:TEMP "monochrome-ios-ipa-$($run.id)"
if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
New-Item -ItemType Directory -Path $extract | Out-Null
Expand-Archive -Path $zip -DestinationPath $extract -Force
$ipa = Get-ChildItem $extract -Filter '*.ipa' | Select-Object -First 1
if (-not $ipa) { throw 'No .ipa file was found inside the artifact.' }

$outDir = Split-Path $OutIpa -Parent
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
Copy-Item $ipa.FullName $OutIpa -Force

Write-Host "IPA saved: $OutIpa"
$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) {
    & python (Join-Path $PSScriptRoot 'ipa-info.py') $OutIpa
}
Write-Host "Source commit: $head | Workflow run: $($run.html_url)"
Write-Host 'Install it OVER the existing Monochrome app (same Apple ID, do not delete the old app) to keep app data.'
