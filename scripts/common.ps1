# Shared helpers for the custom Monochrome build scripts.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
    $PSNativeCommandUseErrorActionPreference = $false
}

$script:ProjectsDirDefault = Join-Path $env:USERPROFILE 'OneDrive\Documents\monochrome'
if (-not (Test-Path (Join-Path $script:ProjectsDirDefault 'monochromeDESKTOP'))) {
    $legacyDir = Join-Path $env:USERPROFILE 'OneDrive\Documents'
    if (Test-Path (Join-Path $legacyDir 'monochromeDESKTOP')) { $script:ProjectsDirDefault = $legacyDir }
}
$script:DesktopDirDefault = Join-Path $script:ProjectsDirDefault 'monochromeDESKTOP'
$script:MobileDirDefault  = Join-Path $script:ProjectsDirDefault 'monochromeMOBILE'
$script:InstalledExeDefault = Join-Path $env:LOCALAPPDATA 'Monochrome Desktop\monochromedesktop.exe'
$script:IpaDefault = Join-Path $env:USERPROFILE 'Downloads\Monochrome-DesktopLocalSync-unsigned.ipa'
$script:DesktopBackupRepo = 'deccomo1/monochrome-desktop-custom'
$script:WebForkRepo = 'deccomo1/monochrome'
$script:MobileForkRepo = 'deccomo1/mobile'
$script:MirrorRepoDefault = 'deccomo1/mobile-build'
$script:WorkflowName = 'Build unsigned iOS IPA'

function Get-GitHubToken {
    $env:GIT_TERMINAL_PROMPT = '0'
    $cred = "protocol=https`nhost=github.com`n`n" | git credential fill 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $cred) {
        throw "GitHub credentials not found. Sign in to GitHub with Git Credential Manager (for example: git ls-remote https://github.com/$MobileForkRepo.git) and run this again."
    }
    $line = $cred | Where-Object { $_ -like 'password=*' } | Select-Object -First 1
    if (-not $line) {
        throw "GitHub credentials did not include a token. Sign in with Git Credential Manager and try again."
    }
    return ($line -replace '^password=', '')
}

function Get-GitHubHeaders {
    $token = Get-GitHubToken
    return @{
        Authorization = "Bearer $token"
        'User-Agent' = 'monochrome-custom-scripts'
        Accept = 'application/vnd.github+json'
    }
}

function Write-Step([string]$Text) {
    Write-Host ""
    Write-Host "== $Text ==" -ForegroundColor Cyan
}

function Invoke-Git {
    param([string]$Directory, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
    $output = & git -C $Directory @Arguments 2>&1
    $code = $LASTEXITCODE
    return @{ Output = $output; Code = $code }
}
