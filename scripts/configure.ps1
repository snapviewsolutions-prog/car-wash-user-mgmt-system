<#
.SYNOPSIS
    Re-run install-time API secrets only (apps/api_server/.env).
#>

param(
    [switch]$SkipDocker
)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'setup.ps1') -SkipDocker
