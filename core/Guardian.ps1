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
. (Join-Path $PSScriptRoot 'GuardianConfig.ps1')
. (Join-Path $PSScriptRoot 'History.ps1')

$guardianData = Join-Path $script:RootDir 'data\guardian'
Initialize-Environment -DataRoot $guardianData -Quiet

if (-not (Test-Admin)) {
    Write-Log 'Guardian: administrator rights required; exit'
    exit 1
}

function Invoke-GuardianApply {
    param($GameInfo)

    $cfg = Get-GuardianConfig
    Write-Log ('Guardian: applying game session (' + $cfg.Mode + ')')

    $state = Get-State
    $state.GuardianSessionActive = $true
    $state.GuardianSessionStarted = (Get-Date).ToString('s')
    Save-State $state

    try {
        if ($cfg.Mode -eq 'soft') {
            Invoke-SoftSessionTweaks -GameInfo $GameInfo | Out-Null
        } else {
            Invoke-SessionTweaks -GameInfo $GameInfo | Out-Null
        }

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
    $stateBefore = Get-State
    $started = $null
    if ($stateBefore.GuardianSessionStarted) {
        try { $started = [datetime]::Parse($stateBefore.GuardianSessionStarted) } catch { }
    }

    $gameInfo = Get-GameInfo
    $fps = Get-LastFpsReport -LogPath $gameInfo.FpsLog
    if ($fps -and $started) {
        try {
            if ((Get-Item -LiteralPath $gameInfo.FpsLog).LastWriteTime -lt $started) { $fps = $null }
        } catch { }
    }

    $server = ''
    try {
        $launchPath = Join-Path $env:APPDATA 'majestic-launcher\Multiplayer\launch-config.json'
        if (Test-Path -LiteralPath $launchPath) {
            $launch = Get-Content -LiteralPath $launchPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $server = [string]$launch.serverName
        }
    } catch { }

    try {
        Write-Log 'Guardian: restoring session'
        Invoke-Restore -NoConfirm -Silent
        $restored = -not (Test-Path -LiteralPath $script:StatePath)
        Write-Log ('Guardian: session restored (ok=' + $restored + ')')

        if ($started) {
            $ended = Get-Date
            $minutes = [math]::Round(($ended - $started).TotalMinutes, 1)
            $session = [pscustomobject]@{
                Started     = $started.ToString('s')
                Ended       = $ended.ToString('s')
                DurationMin = $minutes
                Server      = $server
                FpsMin      = if ($fps) { $fps.Min } else { $null }
                FpsMax      = if ($fps) { $fps.Max } else { $null }
                FpsAvg      = if ($fps) { $fps.Avg } else { $null }
                Restored    = $restored
            }

            if ($minutes -ge 1 -or $server -or $fps) {
                Add-GuardianSession -Session $session
                Write-Log ('Guardian: session history saved (' + $minutes + ' min, server=' + $server + ')')
            } else {
                Write-Log 'Guardian: short idle session, history skipped'
            }
        }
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

    $guardianConfig = Get-GuardianConfig
    if ($guardianConfig.Paused -and -not $armed) {
        Start-Sleep -Seconds 3
        continue
    }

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
