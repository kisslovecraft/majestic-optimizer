#requires -version 5.1
# Majestic Optimizer - Guardian configuration.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Get-GuardianConfigPath {
    return (Join-Path (Get-GuardianDataDir) 'config.json')
}

function Get-GuardianConfig {
    $default = [pscustomobject]@{
        Mode          = 'aggressive'
        Paused        = $false
        Notifications = $false
    }

    $p = Get-GuardianConfigPath
    if (Test-Path -LiteralPath $p) {
        try {
            $cfg = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($prop in $default.PSObject.Properties.Name) {
                if ($null -eq $cfg.PSObject.Properties[$prop]) {
                    $cfg | Add-Member -NotePropertyName $prop -NotePropertyValue $default.$prop -Force
                }
            }
            if ($cfg.Mode -notin @('aggressive', 'soft')) { $cfg.Mode = 'aggressive' }
            $cfg.Paused = [bool]$cfg.Paused
            $cfg.Notifications = [bool]$cfg.Notifications
            return $cfg
        } catch { }
    }
    return $default
}

function Save-GuardianConfig {
    param([Parameter(Mandatory = $true)]$Config)

    $p = Get-GuardianConfigPath
    $dir = Split-Path -Parent $p
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $Config | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $p -Encoding UTF8
}
