#requires -version 5.1
# Majestic Optimizer - log analyzer, preflight, auto-tune, cache manager.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Get-MajesticClientLogPath {
    param($GameInfo)

    if (-not $GameInfo) { $GameInfo = Get-GameInfo }
    $dirs = @()
    if ($GameInfo -and $GameInfo.MultiplayerDir) { $dirs += (Join-Path $GameInfo.MultiplayerDir 'logs') }
    $dirs += (Join-Path $env:APPDATA 'majestic-launcher\Multiplayer\logs')

    foreach ($dir in $dirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        $log = Get-ChildItem -LiteralPath $dir -Filter 'client_*.log' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($log) { return $log.FullName }
    }
    return $null
}

function Get-MajesticLogStats {
    param([Parameter(Mandatory = $true)][string]$Path)

    $lines = @(Get-Content -LiteralPath $Path -Tail 20000 -ErrorAction SilentlyContinue)
    $errorLines = @($lines | Where-Object { $_ -match '\[Error\]' })
    $warnLines = @($lines | Where-Object { $_ -match '\[Warning\]' })
    $objectFail = @($lines | Where-Object { $_ -match 'Failed to request object model' }).Count
    $promiseFail = @($lines | Where-Object { $_ -match 'Unhandled promise rejection' }).Count
    $crash = @($lines | Where-Object { $_ -match 'crash|fatal error|exception' }).Count

    $messages = @{}
    foreach ($line in $errorLines) {
        $m = [regex]::Match($line, '\[Error\]\s*(.*)$')
        if ($m.Success) {
            $text = $m.Groups[1].Value.Trim()
            if ($text.Length -gt 140) { $text = $text.Substring(0, 140) }
            if ($text) {
                if ($messages.ContainsKey($text)) { $messages[$text]++ } else { $messages[$text] = 1 }
            }
        }
    }
    $top = @($messages.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 5)

    $warnMessages = @{}
    foreach ($line in $warnLines) {
        $m = [regex]::Match($line, '\[Warning\]\s*(.*)$')
        if ($m.Success) {
            $text = $m.Groups[1].Value.Trim()
            if ($text.Length -gt 140) { $text = $text.Substring(0, 140) }
            if ($text) {
                if ($warnMessages.ContainsKey($text)) { $warnMessages[$text]++ } else { $warnMessages[$text] = 1 }
            }
        }
    }
    $topWarn = @($warnMessages.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 5)

    return [pscustomobject]@{
        Path         = $Path
        SizeMB       = [math]::Round((Get-Item -LiteralPath $Path).Length / 1MB, 2)
        LastWrite    = (Get-Item -LiteralPath $Path).LastWriteTime
        Lines        = $lines.Count
        Errors       = $errorLines.Count
        Warnings     = $warnLines.Count
        ObjectFails  = $objectFail
        PromiseFails = $promiseFail
        CrashWords   = $crash
        TopErrors    = $top
        TopWarnings  = $topWarn
    }
}

function Show-LogAnalysis {
    Write-Step 'Анализ логов Majestic'
    $game = Get-GameInfo
    $log = Get-MajesticClientLogPath -GameInfo $game
    if (-not $log) {
        Write-Warn 'Логи Majestic не найдены.'
        Pause-Menu
        return
    }

    $stats = Get-MajesticLogStats -Path $log
    Clear-Host
    Write-Host '=== АНАЛИЗ ЛОГОВ MAJESTIC ===' -ForegroundColor Cyan
    Write-Host ''
    Write-Host ('Файл: ' + $stats.Path) -ForegroundColor Gray
    Write-Host ('Размер: ' + $stats.SizeMB + ' МБ, обновлён: ' + $stats.LastWrite) -ForegroundColor Gray
    Write-Host ('Строк в анализе: ' + $stats.Lines) -ForegroundColor Gray
    Write-Host ''
    Write-Host ('Ошибок: ' + $stats.Errors) -ForegroundColor $(if ($stats.Errors -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host ('Предупреждений: ' + $stats.Warnings) -ForegroundColor Gray
    Write-Host ('Failed to request object model: ' + $stats.ObjectFails) -ForegroundColor $(if ($stats.ObjectFails -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host ('Unhandled promise rejection: ' + $stats.PromiseFails) -ForegroundColor $(if ($stats.PromiseFails -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host ('Строк с crash/fatal/exception: ' + $stats.CrashWords) -ForegroundColor Gray

    if ($stats.TopErrors.Count -gt 0) {
        Write-Host ''
        Write-Host 'Топ ошибок:' -ForegroundColor Yellow
        foreach ($e in $stats.TopErrors) {
            Write-Host ('  ' + $e.Value + 'x  ' + $e.Key) -ForegroundColor Gray
        }
    }

    if ($stats.TopWarnings.Count -gt 0) {
        Write-Host ''
        Write-Host 'Топ предупреждений:' -ForegroundColor Yellow
        foreach ($w in $stats.TopWarnings) {
            Write-Host ('  ' + $w.Value + 'x  ' + $w.Key) -ForegroundColor Gray
        }
    }

    $lines = @()
    $lines += 'Majestic log analysis'
    $lines += 'File: ' + $stats.Path
    $lines += 'SizeMB: ' + $stats.SizeMB
    $lines += 'Errors: ' + $stats.Errors
    $lines += 'Warnings: ' + $stats.Warnings
    $lines += 'ObjectFails: ' + $stats.ObjectFails
    $lines += 'PromiseFails: ' + $stats.PromiseFails
    foreach ($e in $stats.TopErrors) { $lines += ('ERROR ' + $e.Value.ToString() + 'x ' + $e.Key) }
    foreach ($w in $stats.TopWarnings) { $lines += ('WARN ' + $w.Value.ToString() + 'x ' + $w.Key) }
    $report = Join-Path $script:LogDir ('log-analysis-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    Set-Content -LiteralPath $report -Value ($lines -join [Environment]::NewLine) -Encoding UTF8
    Write-Host ''
    Write-Host ('Отчёт: ' + $report) -ForegroundColor DarkGray
    Write-Host ''
    Write-Info 'Ошибки object model/promise — чаще проблема сервера/стриминга, а не твоего ПК.'
    Pause-Menu
}

function Show-Preflight {
    Write-Step 'Game-Ready Check'
    $hw = Get-HardwareInfo
    $game = Get-GameInfo
    $state = Get-State
    $issues = @()

    Clear-Host
    Write-Host '=== GAME-READY CHECK ===' -ForegroundColor Cyan
    Write-Host ''

    $gtaRunning = [bool](Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue)
    $launcherRunning = [bool](Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue)
    if ($gtaRunning) {
        Write-Host '[!] GTA V запущена. Для настройки/сессии закрой игру.' -ForegroundColor Yellow
        $issues += 'GTA running'
    } else {
        Write-Host '[OK] GTA V закрыта.' -ForegroundColor Green
    }
    if ($launcherRunning) { Write-Host '[i] Majestic Launcher запущен.' -ForegroundColor Gray }

    $power = Get-ActivePowerScheme
    $majesticPower = $state.CreatedPowerScheme
    if (-not $majesticPower) { $majesticPower = Get-PowerSchemeByName 'Majestic Optimizer' }
    if ($majesticPower -and $power -eq [string]$majesticPower) {
        Write-Host '[OK] Питание: Majestic Optimizer.' -ForegroundColor Green
    } else {
        Write-Host '[!] Питание: не оптимизировано.' -ForegroundColor Yellow
        $issues += 'power'
    }

    $gameMode = Get-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled'
    if ($gameMode -eq 1) { Write-Host '[OK] Game Mode включён.' -ForegroundColor Green }
    else { Write-Host '[!] Game Mode выключен.' -ForegroundColor Yellow; $issues += 'game mode' }

    $hags = Get-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode'
    if ($hags -eq 2) { Write-Host '[OK] HAGS включён.' -ForegroundColor Green }
    else { Write-Host '[i] HAGS не включён.' -ForegroundColor Gray }

    $hvci = Get-HvciState
    if ($hvci.Running) { Write-Host '[i] Memory Integrity включена (может стоить 3-10%).' -ForegroundColor Gray }
    else { Write-Host '[OK] Memory Integrity выключена.' -ForegroundColor Green }

    if ($game.SettingsFiles.Count -gt 0) {
        $legacy = $game.SettingsFiles | Where-Object { $_ -match '\\GTA V\\settings\.xml$' } | Select-Object -First 1
        if ($legacy) {
            try {
                [xml]$doc = Get-Content -LiteralPath $legacy -Raw -Encoding UTF8
                $w = [string]$doc.SelectSingleNode('//video/Windowed').Attributes['value'].Value
                if ($w -eq '0') { Write-Host '[OK] GTA: fullscreen.' -ForegroundColor Green }
                else { Write-Host ('[i] GTA: Windowed=' + $w + ' (не fullscreen).') -ForegroundColor Gray }
            } catch { }
        }
    }

    $npi = Get-NpiPath
    if ($npi) { Write-Host '[OK] NVIDIA Profile Inspector найден.' -ForegroundColor Green }
    elseif (Test-NvidiaGpuPresent) { Write-Host '[i] NPI не установлен: сессия скачает его автоматически (нужен интернет).' -ForegroundColor Gray }
    else { Write-Host '[i] NVIDIA GPU не найден: профиль NVIDIA не нужен.' -ForegroundColor Gray }

    $gpu = Get-NvidiaInfo
    if ($gpu) {
        Write-Host ('[i] GPU: ' + $gpu.TemperatureC + '°C, ' + $gpu.Utilization + '%, VRAM ' + $gpu.MemoryTotalMB + ' МБ.') -ForegroundColor Gray
        try { if ([double]$gpu.TemperatureC -ge 85) { Write-Host '[!] GPU горячий: проверь кулер.' -ForegroundColor Yellow; $issues += 'gpu temp' } } catch { }
    }

    if ($hw.DiskFreeGB -lt 50) {
        Write-Host ('[!] Мало места на диске: ' + $hw.DiskFreeGB + ' ГБ.') -ForegroundColor Yellow
        $issues += 'disk'
    } else {
        Write-Host ('[OK] Диск: ' + $hw.DiskFreeGB + ' ГБ свободно.') -ForegroundColor Green
    }

    Write-Host ''
    if ($issues.Count -eq 0) {
        Write-Host 'ВЕРДИКТ: готов к игре.' -ForegroundColor Green
    } else {
        Write-Host ('ВЕРДИКТ: есть что поправить (' + $issues.Count + ').') -ForegroundColor Yellow
        Write-Host 'Запусти Start.bat -> сессию/максимум, закрой фон, проверь диск.' -ForegroundColor Gray
    }
    Pause-Menu
}

function Get-PerformanceSnapshot {
    param([int]$Seconds = 30)

    if (-not (Test-GameRunning)) { return $null }

    $smi = Get-NvidiaSmiPath
    $samples = [math]::Max(5, [int]($Seconds / 2))
    $gpu = @(); $cpu = @(); $vram = @(); $temp = @()

    for ($i = 1; $i -le $samples; $i++) {
        try {
            $c = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop |
                Where-Object { $_.Name -eq '_Total' } | Select-Object -First 1).PercentProcessorTime
            if ($null -ne $c) { $cpu += [double]$c }
        } catch { }

        if ($smi) {
            try {
                $out = & $smi '--query-gpu=utilization.gpu,memory.used,temperature.gpu' '--format=csv,noheader,nounits' 2>$null
                if ($LASTEXITCODE -eq 0 -and $out) {
                    $p = ([string]@($out)[0]).Split(',') | ForEach-Object { $_.Trim() }
                    if ($p.Count -ge 3) {
                        $gpu += [double]$p[0]
                        $vram += [double]$p[1]
                        $temp += [double]$p[2]
                    }
                }
            } catch { }
        }
        if ($i % 5 -eq 0) { Write-Host ('  замер ' + $i + '/' + $samples) -ForegroundColor Gray }
        Start-Sleep -Seconds 2
    }

    $fps = Get-LastFpsReport -LogPath (Get-GameInfo).FpsLog
    $result = [pscustomobject]@{
        CpuAvg = if ($cpu.Count) { [math]::Round(($cpu | Measure-Object -Average).Average, 1) } else { $null }
        CpuMax = if ($cpu.Count) { ($cpu | Measure-Object -Maximum).Maximum } else { $null }
        GpuAvg = if ($gpu.Count) { [math]::Round(($gpu | Measure-Object -Average).Average, 1) } else { $null }
        GpuMax = if ($gpu.Count) { ($gpu | Measure-Object -Maximum).Maximum } else { $null }
        VramMax = if ($vram.Count) { ($vram | Measure-Object -Maximum).Maximum } else { $null }
        TempMax = if ($temp.Count) { ($temp | Measure-Object -Maximum).Maximum } else { $null }
        Fps = $fps
    }
    return $result
}

function Show-AutoTune {
    Write-Step 'Smart Auto-Tune (30 сек)'
    if (-not (Test-GameRunning)) {
        Write-Err 'GTA V не запущена. Зайди на сервер и запусти Auto-Tune.'
        Pause-Menu
        return
    }

    Write-Info 'Побегай/постой в городе 30 секунд.'
    $s = Get-PerformanceSnapshot -Seconds 30
    if (-not $s) { Write-Warn 'Не удалось снять замер.'; Pause-Menu; return }

    Clear-Host
    Write-Host '=== SMART AUTO-TUNE ===' -ForegroundColor Cyan
    Write-Host ''
    if ($s.CpuAvg -ne $null) { Write-Host ('CPU: средняя ' + $s.CpuAvg + '%, макс ' + $s.CpuMax + '%') }
    if ($s.GpuAvg -ne $null) { Write-Host ('GPU: средняя ' + $s.GpuAvg + '%, макс ' + $s.GpuMax + '%') }
    if ($s.VramMax -ne $null) { Write-Host ('VRAM: максимум ' + $s.VramMax + ' МБ') }
    if ($s.TempMax -ne $null) { Write-Host ('GPU temp: максимум ' + $s.TempMax + '°C') }
    if ($s.Fps) { Write-Host ('FPS по логу: ' + $s.Fps.Min + '-' + $s.Fps.Max + ', среднее ' + $s.Fps.Avg) -ForegroundColor Yellow }
    Write-Host ''

    $verdict = @()
    if ($s.GpuAvg -ne $null -and $s.GpuAvg -lt 80 -and $s.CpuAvg -ne $null -and $s.CpuAvg -ge 50) {
        $verdict += 'CPU-bound: GPU ждёт. Помогают закрытый фон, PBO/CO, 5700X3D/5800X3D, сессия.'
    } elseif ($s.GpuAvg -ne $null -and $s.GpuAvg -ge 90) {
        $verdict += 'GPU-bound: упор в видеокарту. Помогают Reduce, AF0, NPI, снижение эффектов (не разрешения).'
    } else {
        $verdict += 'Смешанный/неясный упор. Смотри 1% low и температуру.'
    }
    if ($s.VramMax -ne $null -and $s.VramMax -ge 7600) { $verdict += 'VRAM почти заполнена: Reduce/текстуры/LOD.' }
    if ($s.TempMax -ne $null -and $s.TempMax -ge 85) { $verdict += 'GPU горячий: проверь кулер/корпус, не гони.' }
    if ($s.Fps -and $s.Fps.Max -eq 80 -and $s.Fps.Min -lt 80) { $verdict += 'Максимум ровно 80 FPS — проверь лимит FPS в Majestic/alt:V.' }

    foreach ($v in $verdict) { Write-Host ('  - ' + $v) -ForegroundColor Yellow }
    Write-Host ''
    $report = Join-Path $script:LogDir ('autotune-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    $verdictText = @(
        'Smart Auto-Tune',
        ('CPU avg/max: ' + $(if ($null -ne $s.CpuAvg) { '' + $s.CpuAvg + '/' + $s.CpuMax } else { 'n/a' })),
        ('GPU avg/max: ' + $(if ($null -ne $s.GpuAvg) { '' + $s.GpuAvg + '/' + $s.GpuMax } else { 'n/a' })),
        ('VRAM max: ' + $(if ($null -ne $s.VramMax) { [string]$s.VramMax } else { 'n/a' })),
        ('GPU temp max: ' + $(if ($null -ne $s.TempMax) { [string]$s.TempMax } else { 'n/a' })),
        ('FPS: ' + $(if ($s.Fps) { '' + $s.Fps.Min + '-' + $s.Fps.Max + ' avg ' + $s.Fps.Avg } else { 'n/a' }))
    ) + $verdict
    Set-Content -LiteralPath $report -Value ($verdictText -join [Environment]::NewLine) -Encoding UTF8
    Write-Host ('Отчёт: ' + $report) -ForegroundColor DarkGray
    Pause-Menu
}

function Show-CacheManager {
    param($GameInfo)

    Write-Step 'Менеджер кэша Majestic'
    if (-not $GameInfo -or -not $GameInfo.CachePath -or -not (Test-Path -LiteralPath $GameInfo.CachePath)) {
        Write-Warn 'Папка кэша не найдена.'
        Pause-Menu
        return
    }

    if (Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue) {
        Write-Warn 'GTA V запущена. Закрой игру перед удалением кэша.'
        Pause-Menu
        return
    }
    if (Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue) {
        Write-Warn 'Majestic Launcher запущен. Закрой лаунчер перед удалением кэша.'
        Pause-Menu
        return
    }

    $dirs = @(Get-ChildItem -LiteralPath $GameInfo.CachePath -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne 'dlccache' } | Sort-Object LastWriteTime -Descending)

    if ($dirs.Count -eq 0) { Write-Info 'Кэш пуст.'; Pause-Menu; return }

    $rows = @()
    $i = 1
    foreach ($d in $dirs) {
        Write-Host ('  Считаю ' + $d.Name + '...') -ForegroundColor DarkGray
        $size = Get-FolderSize -Path $d.FullName
        $rows += [pscustomobject]@{
            Num    = $i
            Name   = $d.Name
            GB     = [math]::Round($size / 1GB, 2)
            Last   = $d.LastWriteTime.ToString('dd.MM.yyyy')
            Note   = if ($i -eq 1) { 'самый свежий (вероятно текущий)' } else { '' }
            Bytes  = $size
        }
        $i++
    }

    Clear-Host
    Write-Host '=== МЕНЕДЖЕР КЭША MAJESTIC ===' -ForegroundColor Cyan
    Write-Host 'Самый свежий кэш — вероятно текущий сервер. Не удаляй без причины.' -ForegroundColor Yellow
    Write-Host ''
    $rows | Format-Table Num, Name, GB, Last, Note -AutoSize | Out-Host
    Write-Host 'Введи номера для удаления через запятую, Enter — назад.' -ForegroundColor Gray
    $answer = Read-Host 'Удалить'
    if ([string]::IsNullOrWhiteSpace($answer)) { return }

    $nums = @()
    foreach ($p in ($answer -split '[,; ]+')) { if ($p -match '^\d+$') { $nums += [int]$p } }
    $selected = @($rows | Where-Object { $nums -contains $_.Num })
    if ($selected.Count -eq 0) { Write-Info 'Ничего не выбрано.'; return }

    Write-Host ''
    $total = ($selected | Measure-Object -Property Bytes -Sum).Sum
    Write-Warn ('Будет удалено: ' + (Format-Bytes $total) + '. При следующем входе на сервер ресурсы скачаются заново.')
    if (@($selected | Where-Object { $_.Num -eq 1 }).Count -gt 0) {
        Write-Warn 'Выбран самый свежий кэш — вероятно, текущий сервер.'
        if (-not (Confirm-Action 'Точно удалить самый свежий кэш?')) { return }
    }
    if (-not (Confirm-Action 'Удалить выбранные кэши?')) { return }

    $freed = [int64]0
    foreach ($s in $selected) {
        try {
            Remove-Item -LiteralPath (Join-Path $GameInfo.CachePath $s.Name) -Recurse -Force -ErrorAction Stop
            $freed += $s.Bytes
            Write-Ok ('Удалено: ' + $s.Name + ' (' + $s.GB + ' ГБ)')
        } catch {
            Write-Warn ('Не удалось удалить ' + $s.Name + ': ' + $_.Exception.Message)
        }
    }
    Write-Ok ('Освобождено: ' + (Format-Bytes $freed))
    Pause-Menu
}
