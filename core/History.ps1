#requires -version 5.1
# Majestic Optimizer - session history, change report, diagnostic ZIP, update check.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Get-GuardianHistoryPath {
    return (Join-Path (Get-GuardianDataDir) 'sessions.json')
}

function Get-GuardianSessions {
    $p = Get-GuardianHistoryPath
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    try {
        $obj = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
        return @($obj.Items)
    } catch {
        return @()
    }
}

function Add-GuardianSession {
    param([Parameter(Mandatory = $true)]$Session)

    $list = @(Get-GuardianSessions)
    $list += $Session
    if ($list.Count -gt 50) { $list = @($list | Select-Object -Last 50) }

    $p = Get-GuardianHistoryPath
    $dir = Split-Path -Parent $p
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [pscustomobject]@{ Version = 1; Items = $list } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $p -Encoding UTF8
}

function Show-GuardianHistory {
    $sessions = @(Get-GuardianSessions)
    Clear-Host
    Write-Host '=== ИСТОРИЯ ИГРОВЫХ СЕССИЙ ===' -ForegroundColor Cyan
    Write-Host ''

    if ($sessions.Count -eq 0) {
        Write-Info 'Пока нет записанных сессий. Guardian запишет первую после игры.'
        Pause-Menu
        return
    }

    $rows = @()
    foreach ($s in ($sessions | Sort-Object Ended -Descending | Select-Object -First 20)) {
        $dateText = '?'
        if ($s.Ended) {
            try { $dateText = ([datetime]$s.Ended).ToString('dd.MM HH:mm') } catch { }
        }
        $rows += [pscustomobject]@{
            Date     = $dateText
            Server   = $s.Server
            Minutes  = $s.DurationMin
            FPS      = if ($s.FpsMin -ne $null) { ('' + $s.FpsMin + '-' + $s.FpsMax) } else { 'н/д' }
            Average  = $s.FpsAvg
            Restored = if ($s.Restored) { 'да' } else { 'нет' }
        }
    }
    $rows | Format-Table -AutoSize | Out-Host

    $fpsRows = @($sessions | Where-Object { $_.FpsAvg -ne $null })
    if ($fpsRows.Count -gt 0) {
        $avg = [math]::Round(($fpsRows | Measure-Object -Property FpsAvg -Average).Average, 1)
        Write-Host ('Средний FPS по всем сессиям: ' + $avg) -ForegroundColor Gray
    }

    $totalMin = [math]::Round((($sessions | Measure-Object -Property DurationMin -Sum).Sum), 0)
    if ($totalMin -gt 0) {
        if ($totalMin -ge 60) {
            $hours = [math]::Round($totalMin / 60, 1)
            Write-Host ('Всего в игре: ' + $totalMin + ' мин (' + $hours + ' ч)') -ForegroundColor Gray
        } else {
            Write-Host ('Всего в игре: ' + $totalMin + ' мин') -ForegroundColor Gray
        }
    }

    $servers = @($sessions | Where-Object { $_.Server } | Group-Object -Property Server)
    if ($servers.Count -gt 0) {
        Write-Host ''
        Write-Host 'По серверам:' -ForegroundColor Yellow
        $serverRows = @()
        foreach ($grp in $servers) {
            $grpFps = @($grp.Group | Where-Object { $_.FpsAvg -ne $null })
            $serverRows += [pscustomobject]@{
                Server   = $grp.Name
                Sessions = $grp.Count
                Minutes  = [math]::Round((($grp.Group | Measure-Object -Property DurationMin -Sum).Sum), 0)
                AvgFps   = if ($grpFps.Count -gt 0) { [math]::Round((($grpFps | Measure-Object -Property FpsAvg -Average).Average), 1) } else { $null }
            }
        }
        $serverRows | Sort-Object Minutes -Descending | Format-Table -AutoSize | Out-Host
    }

    Write-Host ''
    Pause-Menu
}

function Get-ChangeReport {
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('Majestic Optimizer - change report')
    $lines.Add('Generated: ' + (Get-Date -Format 'dd.MM.yyyy HH:mm'))
    $lines.Add('Data root: ' + $script:DataRoot)
    $lines.Add('')

    $journal = Get-RegistryJournal
    $items = @($journal.Items)
    if ($items.Count -gt 0) {
        $lines.Add('--- REGISTRY (' + $items.Count + ') ---')
        $i = 0
        foreach ($item in $items) {
            $i++
            $current = Get-RegValue -Path $item.Path -Name $item.Name
            $oldText = if ($item.Existed) { [string]$item.Value } else { '(absent)' }
            $newText = if ($null -ne $current) { [string]$current } else { '(absent)' }
            $lines.Add(('{0}. {1}\{2}' -f $i, $item.Path, $item.Name))
            $lines.Add('   was: ' + $oldText)
            $lines.Add('   now: ' + $newText)
        }
        $lines.Add('')
    }

    $state = Get-State
    if (@($state.Services).Count -gt 0) {
        $lines.Add('--- SERVICES (' + @($state.Services).Count + ') ---')
        foreach ($s in @($state.Services)) {
            $currentSvc = Get-Service -Name $s.Name -ErrorAction SilentlyContinue
            $nowText = if ($currentSvc) { [string]$currentSvc.Status } else { '(absent)' }
            $lines.Add(('{0}: was {1}/{2}, now {3}' -f $s.Name, $s.StartMode, $s.State, $nowText))
        }
        $lines.Add('')
    }

    if (@($state.DebloatTasks).Count -gt 0) {
        $lines.Add('--- SCHEDULED TASKS (' + @($state.DebloatTasks).Count + ') ---')
        foreach ($t in @($state.DebloatTasks)) {
            $currentTask = Get-ScheduledTask -TaskName $t.Name -ErrorAction SilentlyContinue
            $nowText = if ($currentTask) { [string]$currentTask.State } else { '(absent)' }
            $lines.Add(($t.Path + $t.Name + ': was ' + $t.State + ', now ' + $nowText))
        }
        $lines.Add('')
    }

    if (@($state.DefenderExclusions).Count -gt 0) {
        $lines.Add('--- DEFENDER EXCLUSIONS ---')
        foreach ($p in @($state.DefenderExclusions)) { $lines.Add($p) }
        $lines.Add('')
    }

    $lines.Add('--- POWER ---')
    $lines.Add('Original scheme: ' + $state.OriginalPowerScheme)
    $lines.Add('Created scheme : ' + $state.CreatedPowerScheme)
    $lines.Add('')
    $lines.Add('--- VBS/HYPER-V ---')
    $lines.Add('Original hypervisorlaunchtype: ' + $state.BcdHypervisorLaunchType + ' (present=' + $state.BcdHypervisorWasPresent + ')')
    $lines.Add('')
    $lines.Add('--- NVIDIA ---')
    $lines.Add('Profile applied: ' + $state.NvidiaProfileApplied)
    $lines.Add('Backup: ' + $state.NvidiaBackupPath)
    $lines.Add('')
    $lines.Add('--- GAME ---')
    $lines.Add('GTA settings backup: ' + $state.GtaOriginalBackup)
    $lines.Add('majestic.json backup: ' + $state.MajesticJsonBackup)
    $lines.Add('')

    $path = Join-Path $script:LogDir ('change-report-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    Set-Content -LiteralPath $path -Value ($lines -join [Environment]::NewLine) -Encoding UTF8
    return $path
}

function Show-ChangeReport {
    $path = Get-ChangeReport
    Write-Ok ('Отчёт изменений сохранён: ' + $path)
    if (Confirm-Action 'Открыть в Notepad?' -DefaultYes) {
        Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $path + '"')
    }
    Pause-Menu
}

function New-DiagnosticZip {
    Write-Step 'Сбор диагностического ZIP'

    $stage = Join-Path $env:TEMP ('majestic-diag-' + $PID)
    try {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
        New-Item -ItemType Directory -Path $stage -Force | Out-Null
        $game = Get-GameInfo

        $logSources = @(
            @{ Dir = $script:LogDir; Name = 'main-logs' },
            @{ Dir = (Join-Path (Get-GuardianDataDir) 'logs'); Name = 'guardian-logs' },
            @{ Dir = (Join-Path $script:RootDir 'data\debloat\logs'); Name = 'debloat-logs' }
        )
        foreach ($source in $logSources) {
            $dir = [string]$source.Dir
            if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { continue }
            $target = Join-Path $stage ([string]$source.Name)
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 20 |
                ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Force }
        }

        if (Get-Command Get-MajesticClientLogPath -ErrorAction SilentlyContinue) {
            $clientLog = Get-MajesticClientLogPath -GameInfo $game
            if ($clientLog -and (Test-Path -LiteralPath $clientLog)) {
                try {
                    $target = Join-Path $stage 'majestic-logs'
                    New-Item -ItemType Directory -Path $target -Force | Out-Null
                    Copy-Item -LiteralPath $clientLog -Destination $target -Force -ErrorAction Stop
                } catch { }
            }
        }

        $summary = @()
        $summary += 'Majestic Optimizer diagnostic report'
        $summary += 'Version: ' + $script:ToolVersion
        $summary += 'Generated: ' + (Get-Date -Format 'dd.MM.yyyy HH:mm')
        $hw = Get-HardwareInfo
        $summary += ('CPU: ' + $hw.CpuName + ' (' + $hw.CpuCores + 'C/' + $hw.CpuThreads + 'T)')
        $summary += ('GPU: ' + $hw.GpuName + ' (' + $hw.GpuVram + ')')
        $summary += ('RAM: ' + $hw.RamTotalGB + ' GB @ ' + $hw.RamSpeed + ' MHz')
        $summary += ('Disk free: ' + $hw.DiskFreeGB + ' GB')
        $summary += ('OS: ' + $hw.OsCaption + ' build ' + $hw.OsBuild)
        $summary += ''
        $summary += 'Recent FPS:'
        $fps = Get-LastFpsReport -LogPath $game.FpsLog
        if ($fps) {
            $summary += ('' + $fps.Min + '-' + $fps.Max + ' avg ' + $fps.Avg + ', last ' + $fps.Last)
        } else {
            $summary += 'no data'
        }
        $summary += ''
        $summary += 'Game path: ' + $game.GtaPath
        $summary += 'Launcher: ' + $game.LauncherPath
        $summary += 'Cache: ' + $game.CachePath
        $summary += 'NPI: ' + (Get-NpiPath)
        Set-Content -LiteralPath (Join-Path $stage 'summary.txt') -Value ($summary -join [Environment]::NewLine) -Encoding UTF8

        $zip = Join-Path $script:RootDir ('MajesticOptimizer-diagnostics-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip')
        Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force -ErrorAction Stop
        Write-Ok ('Диагностика собрана: ' + $zip)
        Write-Info 'В ZIP входят логи и локальные пути; бэкапы и GTA settings не входят.'
        return $zip
    } catch {
        Write-Err ('Не удалось собрать диагностику: ' + $_.Exception.Message)
        Write-Log ('Diagnostic ZIP stack: ' + $_.ScriptStackTrace)
        return $null
    } finally {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-UpdateCheck {
    Write-Step 'Проверка обновлений'
    try {
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/kisslovecraft/majestic-optimizer/releases/latest' `
            -Headers @{ 'User-Agent' = 'MajesticOptimizer'; 'Accept' = 'application/vnd.github+json' } -ErrorAction Stop
        $latest = [string]$rel.tag_name
        Write-Info ('Установлено: v' + $script:ToolVersion)
        Write-Info ('На GitHub: ' + $latest)
        if ($latest.TrimStart('v') -ne $script:ToolVersion) {
            Write-Warn 'Есть более новая версия.'
            if (Confirm-Action 'Открыть страницу релиза?' -DefaultYes) {
                Start-Process $rel.html_url
            }
        } else {
            Write-Ok 'Установлена последняя версия.'
        }
    } catch {
        Write-Warn ('Не удалось проверить обновления: ' + $_.Exception.Message)
    }
    Pause-Menu
}
