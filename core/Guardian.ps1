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
. (Join-Path $PSScriptRoot 'GuardianTray.ps1')

$guardianData = Join-Path $script:RootDir 'data\guardian'
$script:NpiAutoTried = $false
Initialize-Environment -DataRoot $guardianData -Quiet

if (-not (Test-Admin)) {
    Write-Log 'Guardian: administrator rights required; exit'
    exit 1
}

# Old Boost priority watcher (pre-1.3.0) raised GTA5 priority to High and caused
# stuck/phantom input. Stop it if it is still running.
try {
    $mainDataDir = Join-Path $script:RootDir 'data'
    if (Stop-AppBoostWatcherProcess -DataRoot $mainDataDir) {
        Write-Log 'Guardian: legacy Boost priority watcher stopped'
    }
} catch { }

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
        } elseif (-not $script:NpiAutoTried) {
            $script:NpiAutoTried = $true
            if (Test-NvidiaGpuPresent) {
                Write-Log 'Guardian: NPI not found, installing automatically'
                if (Install-AndApplyNpi) {
                    Write-Log 'Guardian: NVIDIA profile applied'
                } else {
                    Write-Log 'Guardian: NVIDIA profile not applied (NPI unavailable)'
                }
            }
        }

        Write-Log 'Guardian: session applied'
        $script:GuardianTrayError = ''
    } catch {
        $script:GuardianTrayError = 'apply'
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
        $script:GuardianTrayError = if ($restored) { '' } else { 'restore' }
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
        $script:GuardianTrayError = 'restore'
        Write-Log ('Guardian restore error: ' + $_.Exception.Message)
    }
}

# --- Tray icon -------------------------------------------------------------

$script:GuardianTray = $null
$script:GuardianTrayIcons = @{}
$script:GuardianTrayAction = ''
$script:GuardianTrayState = ''
$script:GuardianTrayError = ''

function Open-GuardianMenuWindow {
    try {
        $bat = Join-Path $script:RootDir 'Guardian.bat'
        if (Test-Path -LiteralPath $bat) {
            Start-Process -FilePath $bat -WorkingDirectory $script:RootDir -ErrorAction Stop | Out-Null
            return
        }
        $menu = Join-Path $PSScriptRoot 'GuardianMenu.ps1'
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $menu + '"')) -WorkingDirectory $script:RootDir -ErrorAction Stop | Out-Null
    } catch {
        Write-Log ('Guardian tray: menu error: ' + $_.Exception.Message)
        try {
            [System.Windows.Forms.MessageBox]::Show('Не удалось открыть меню Guardian. Подробности в логе.', 'Majestic Guardian', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
        } catch { }
    }
}

function Open-GuardianLogWindow {
    try {
        $dir = Join-Path $guardianData 'logs'
        $logPath = Join-Path $dir 'guardian.log'
        if (-not (Test-Path -LiteralPath $logPath)) {
            $old = Get-ChildItem -LiteralPath $dir -Filter 'optimizer-*.log' -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($old) { $logPath = $old.FullName }
        }
        if (-not (Test-Path -LiteralPath $logPath)) {
            [System.Windows.Forms.MessageBox]::Show('Логов Guardian пока нет.', 'Majestic Guardian', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
            return
        }
        Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $logPath + '"') -ErrorAction Stop | Out-Null
    } catch {
        Write-Log ('Guardian tray: log error: ' + $_.Exception.Message)
    }
}

function Toggle-GuardianTrayPause {
    try {
        $cfg = Get-GuardianConfig
        $cfg.Paused = -not $cfg.Paused
        Save-GuardianConfig -Config $cfg
        Write-Log ('Guardian: paused=' + $cfg.Paused + ' (tray)')
        Update-GuardianTrayState
    } catch {
        Write-Log ('Guardian tray: pause error: ' + $_.Exception.Message)
    }
}

function Request-GuardianTrayRestore {
    $game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($game) {
        [System.Windows.Forms.MessageBox]::Show('Сначала закрой GTA5. Пока игра запущена, откат небезопасен.', 'Majestic Guardian', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
        return
    }
    $answer = [System.Windows.Forms.MessageBox]::Show('Вернуть все изменения Guardian сейчас?', 'Majestic Guardian', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $script:GuardianTrayAction = 'restore'
}

function Update-GuardianTrayState {
    param($Config)

    if (-not $script:GuardianTray) { return }
    if (-not $Config) { $Config = Get-GuardianConfig }

    $trayState = if ($script:GuardianTrayError) { 'error' } elseif ($script:armed) { 'session' } elseif ($Config.Paused) { 'paused' } else { 'idle' }
    $key = $trayState + '|' + [string]([bool]$Config.Paused) + '|' + [string]$script:GuardianTrayError
    if ($script:GuardianTrayState -eq $key) { return }

    Set-GuardianTrayVisual -Tray $script:GuardianTray -Icons $script:GuardianTrayIcons -State $trayState -Paused ([bool]$Config.Paused) -SessionActive ([bool]$script:armed)
    $script:GuardianTrayState = $key
}

function Initialize-GuardianTray {
    $ni = $null
    try {
        $script:GuardianTrayIcons = Initialize-GuardianTrayIcons -DataDir $guardianData

        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = $script:GuardianTrayIcons['idle']
        $ni.Text = 'Majestic Guardian: следит за GTA5'

        $menu = New-Object System.Windows.Forms.ContextMenuStrip
        $title = New-Object System.Windows.Forms.ToolStripMenuItem('Majestic Guardian')
        $title.Enabled = $false
        [void]$menu.Items.Add($title)
        $status = New-Object System.Windows.Forms.ToolStripMenuItem('Статус: следит')
        $status.Enabled = $false
        [void]$menu.Items.Add($status)
        [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

        $open = New-Object System.Windows.Forms.ToolStripMenuItem('Открыть меню Guardian')
        $open.add_Click({ Open-GuardianMenuWindow })
        [void]$menu.Items.Add($open)

        $pause = New-Object System.Windows.Forms.ToolStripMenuItem('Пауза')
        $pause.add_Click({ Toggle-GuardianTrayPause })
        [void]$menu.Items.Add($pause)

        $restore = New-Object System.Windows.Forms.ToolStripMenuItem('Вернуть всё сейчас…')
        $restore.add_Click({ Request-GuardianTrayRestore })
        [void]$menu.Items.Add($restore)

        [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
        $log = New-Object System.Windows.Forms.ToolStripMenuItem('Открыть лог')
        $log.add_Click({ Open-GuardianLogWindow })
        [void]$menu.Items.Add($log)

        $ni.ContextMenuStrip = $menu
        $ni.add_DoubleClick({ Open-GuardianMenuWindow })

        $script:GuardianTray = [pscustomobject]@{
            NotifyIcon  = $ni
            Menu        = $menu
            StatusItem  = $status
            PauseItem   = $pause
            RestoreItem = $restore
        }
        $script:GuardianTrayState = ''
        $ni.Visible = $true
        Update-GuardianTrayState
        Write-Log 'Guardian: tray icon started'
    } catch {
        Write-Log ('Guardian: tray icon unavailable: ' + $_.Exception.Message)
        if ($script:GuardianTray) {
            try { $script:GuardianTray.NotifyIcon.Visible = $false; $script:GuardianTray.NotifyIcon.Dispose() } catch { }
            $script:GuardianTray = $null
        } elseif ($ni) {
            try { $ni.Visible = $false; $ni.Dispose() } catch { }
        }
        if ($script:GuardianTrayIcons) {
            Remove-GuardianTray -Tray $null -Icons $script:GuardianTrayIcons
            $script:GuardianTrayIcons = @{}
        }
    }
}

function Close-GuardianTray {
    Remove-GuardianTray -Tray $script:GuardianTray -Icons $script:GuardianTrayIcons
    $script:GuardianTray = $null
    $script:GuardianTrayIcons = @{}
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

Initialize-GuardianTray
Write-Log 'Guardian: watcher started'

while ($true) {
    if ($script:GuardianTrayAction -eq 'restore') {
        $script:GuardianTrayAction = ''
        Write-Log 'Guardian: tray restore requested'
        Invoke-GuardianRestore
        $armed = $false
        $gameSeen = $false
        $missingSince = $null
        $appliedAt = $null
        $suppressLauncher = $true
        Update-GuardianTrayState
        Wait-GuardianTrayTick -Tray $script:GuardianTray
        continue
    }

    $game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1
    $launcher = Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue | Select-Object -First 1
    $altv = Get-Process -Name 'altv' -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($suppressLauncher -and -not $launcher -and -not $altv) {
        $suppressLauncher = $false
    }

    $trigger = $game -or ((-not $suppressLauncher) -and ($launcher -or $altv))

    $guardianConfig = Get-GuardianConfig
    Update-GuardianTrayState -Config $guardianConfig
    if ($guardianConfig.Paused -and -not $armed) {
        Wait-GuardianTrayTick -Tray $script:GuardianTray
        continue
    }

    if (-not $armed -and $trigger) {
        $armed = $true
        $appliedAt = Get-Date
        $gameSeen = [bool]$game
        $state = Get-State
        if (-not $state.GuardianSessionActive) {
            Invoke-GuardianApply -GameInfo (Get-GameInfo)
            Update-GuardianTrayState -Config $guardianConfig
        }
        Write-Log 'Guardian: armed'
    }

    if ($armed) {
        if ($game) {
            $gameSeen = $true
            $missingSince = $null
            # Do NOT raise GTA5 priority: High priority starves USB/input handling on
            # weak CPUs and causes stuck keys / phantom steering and reverse.
            # If an old watcher or shortcut already set High, put it back to Normal.
            try {
                if ($game.PriorityClass -eq [System.Diagnostics.ProcessPriorityClass]::High -or
                    $game.PriorityClass -eq [System.Diagnostics.ProcessPriorityClass]::RealTime) {
                    $game.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
                    Write-Log ('Guardian: GTA5 PID ' + $game.Id + ' priority ' + $game.PriorityClass + ' (High priority breaks input)')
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

    Update-GuardianTrayState -Config $guardianConfig
    Wait-GuardianTrayTick -Tray $script:GuardianTray
}
