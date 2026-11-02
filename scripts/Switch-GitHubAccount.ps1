[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$User,

    [ValidateNotNullOrEmpty()]
    [string]$HostName = 'github.com'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'GitHub CLI (gh) is required and was not found on PATH.'
}

# Environment tokens override the account stored by GitHub CLI.
Remove-Item Env:GITHUB_TOKEN -ErrorAction SilentlyContinue
Remove-Item Env:GH_TOKEN -ErrorAction SilentlyContinue

& gh auth switch --hostname $HostName --user $User
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host "Account '$User' is not authenticated. Add it once with:"
    Write-Host "  gh auth login --hostname $HostName --git-protocol https --web"
    Write-Host ''
    Write-Host 'Stored accounts:'
    & gh auth status --hostname $HostName
    throw "Unable to switch to GitHub account '$User'."
}

$activeUser = & gh api user --jq '.login'
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($activeUser)) {
    throw "Switched to '$User', but GitHub authentication verification failed."
}

Write-Host "Active GitHub account: $activeUser"
Write-Host 'VS Code Git will use this account on its next Git operation.'
