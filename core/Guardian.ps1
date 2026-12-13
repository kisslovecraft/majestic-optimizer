#requires -version 5.1
# Majestic Optimizer Guardian - hidden watcher for GTA5.
# Applies a no-reboot Game Session when the game/launcher starts and restores on exit.

param([switch]$Restore)

$ErrorActionPreference = 'Continue'

. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Detect.ps1')
. (Join-Path $PSScriptRoot 'Tweaks.ps1')
. (Join-Path $PSScriptRoot 'Game.ps1')
. (Join-Path $PSScriptRoot 'Nvidia.ps1')
. (Join-Path $PSScriptRoot 'Restore.ps1')

$guardianData = Join-Path $script:RootDir 'data\guardian'
Initialize-Environment -DataRoot $guardianData -Quiet

if (-not (Test-Admin)) {
    Write-Log 'Guardian: administrator rights required; exit'
    exit 1
}

function Invoke-GuardianApply {
    param($GameInfo)

    Write-Log 'Guardian: applying game session'

    $state = Get-State
    $state.GuardianSessionActive = $true
    Save-State $state

    try {
        Invoke-SessionTweaks -GameInfo $GameInfo | Out-Null

        if (-not (Test-GameRunning)) {
            Invoke-GameTweaks -GameInfo $GameInfo | Out-Null
            Invoke-ReduceTweaks -GameInfo $GameInfo | Out-Null
        } else {
            Write-Log 'Guardian: GTA5 already running, GTA settings skipped this time'
        }

        if (Get-NpiPath) {
            Invoke-NpiImport -Kind Max | Out-Null
        }

        Write-Log 'Guardian: session applied'
    } catch {
        Write-Log ('Guardian apply error: ' + $_.Exception.Message)
    }
}

function Invoke-GuardianRestore {
    try {
        Write-Log 'Guardian: restoring session'
        Invoke-Restore -NoConfirm -Silent
        Write-Log 'Guardian: session restored'
    } catch {
        Write-Log ('Guardian restore error: ' + $_.Exception.Message)
    }
}

if ($Restore) {
    Invoke-GuardianRestore
    exit 0
}

$state = Get-State
$game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($state.GuardianSessionActive) {
    if ($game) {
        Write-Log 'Guardian: active session found, GTA5 running; keeping'
        $armed = $true
        $gameSeen = $true
    } else {
        Write-Log 'Guardian: stale session found; restoring'
        Invoke-GuardianRestore
        $armed = $false
        $gameSeen = $false
    }
} else {
    $armed = $false
    $gameSeen = $false
}

$missingSince = $null
$appliedAt = $null
$suppressLauncher = $false

Write-Log 'Guardian: watcher started'

while ($true) {
    $game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1
    $launcher = Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue | Select-Object -First 1
    $altv = Get-Process -Name 'altv' -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($suppressLauncher -and -not $launcher -and -not $altv) {
        $suppressLauncher = $false
    }

    $trigger = $game -or ((-not $suppressLauncher) -and ($launcher -or $altv))

    if (-not $armed -and $trigger) {
        $armed = $true
        $appliedAt = Get-Date
        $gameSeen = [bool]$game
        $state = Get-State
        if (-not $state.GuardianSessionActive) {
            Invoke-GuardianApply -GameInfo (Get-GameInfo)
        }
        Write-Log 'Guardian: armed'
    }

    if ($armed) {
        if ($game) {
            $gameSeen = $true
            $missingSince = $null
            try {
                if ($game.PriorityClass -ne [System.Diagnostics.ProcessPriorityClass]::High) {
                    $game.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::High
                    Write-Log ('Guardian: GTA5 PID ' + $game.Id + ' priority High')
                }
            } catch { }
        } elseif ($gameSeen) {
            if (-not $missingSince) { $missingSince = Get-Date }
            if (((Get-Date) - $missingSince).TotalSeconds -ge 60) {
                Invoke-GuardianRestore
                $armed = $false
                $gameSeen = $false
                $missingSince = $null
                $appliedAt = $null
                if ($launcher -or $altv) { $suppressLauncher = $true }
            }
        } elseif (-not $launcher -and -not $altv) {
            if ($appliedAt -and ((Get-Date) - $appliedAt).TotalSeconds -ge 10) {
                Invoke-GuardianRestore
                $armed = $false
                $gameSeen = $false
                $missingSince = $null
                $appliedAt = $null
                $suppressLauncher = $true
            }
        } elseif ($appliedAt -and ((Get-Date) - $appliedAt).TotalMinutes -ge 15) {
            Invoke-GuardianRestore
            $armed = $false
            $gameSeen = $false
            $missingSince = $null
            $appliedAt = $null
            $suppressLauncher = $true
        }
    }

    Start-Sleep -Seconds 3
}
