<#
.SYNOPSIS
    Install dependencies and prepare a new developer machine for the carwash monorepo.

.DESCRIPTION
    Wrapper around scripts/setup.mjs. Requires Node.js >= 20 and npm >= 10.

.EXAMPLE
    .\scripts\setup.ps1
#>

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Write-Error 'Node.js not found. Install Node >= 20 from https://nodejs.org/'
}

& node "$PSScriptRoot\setup.mjs"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
