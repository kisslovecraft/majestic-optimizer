#requires -version 5.1
# Majestic Optimizer - diagnostics (read-only) and 60-second performance sample.

$ErrorActionPreference = 'Continue'
$script:DiagReport = $null

function Write-Diag {
    param(
        [string]$Text = '',
        [ConsoleColor]$Color = 'Gray'
    )
    Write-Host $Text -ForegroundColor $Color
    if ($script:DiagReport) { $script:DiagReport.Add($Text) | Out-Null }
}

function Write-DiagTable {
    param($Rows, [string[]]$Properties, [hashtable]$Headers)
    try {
        $text = ($Rows | Format-Table $Properties -AutoSize | Out-String).TrimEnd()
        foreach ($line in ($text -split "`r?`n")) {
            Write-Diag $line 'Gray'
        }
    } catch { }
}

function Show-Diagnostics {
    $script:DiagReport = New-Object System.Collections.Generic.List[string]

    $hw = Get-HardwareInfo
    $game = Get-GameInfo
    $fps = Get-LastFpsReport -LogPath $game.FpsLog
    $state = Get-State

    Write-Diag ''
    Write-Diag '============================================================' 'DarkCyan'
    Write-Diag '  ДИАГНОСТИКА MAJESTIC OPTIMIZER' 'Cyan'
    Write-Diag ('  ' + (Get-Date -Format 'dd.MM.yyyy HH:mm')) 'DarkGray'
    Write-Diag '============================================================' 'DarkCyan'
    Write-Diag ''

    Write-Diag '--- ЖЕЛЕЗО ---' 'Cyan'
    Write-Diag ('CPU  : ' + $hw.CpuName + ' (' + $hw.CpuCores + ' ядер / ' + $hw.CpuThreads + ' потоков)')
    Write-Diag ('GPU  : ' + $hw.GpuName + ' (' + $hw.GpuVram + ')')
    Write-Diag ('RAM  : ' + $hw.RamTotalGB + ' ГБ @ ' + $hw.RamSpeed + ' МГц, реально ' + $hw.RamConfigured + ' МГц, ' + $hw.RamChannels)
    Write-Diag ('Диск : ' + $hw.DiskName + ', свободно ' + $hw.DiskFreeGB + ' ГБ')
    Write-Diag ('Экран: ' + $hw.Screen + ' @ ' + $hw.RefreshRate + ' Гц')
    Write-Diag ('ОС   : ' + $hw.OsCaption + ' build ' + $hw.OsBuild + ' (' + $hw.OsArch + ')')
    Write-Diag ''

    Write-Diag '--- FPS ПО ПОСЛЕДНЕМУ ЛОГУ ---' 'Cyan'
    if ($fps) {
        Write-Diag ('Значения: ' + $fps.Min + '-' + $fps.Max + ' FPS, среднее ' + $fps.Avg + ', последнее ' + $fps.Last + '.')
        Write-Diag ('Замеров: ' + $fps.Count + ', лог обновлён ' + $fps.LogAgeHours + ' ч. назад.')
        if ($fps.Stale) { Write-Diag 'Данные старые: запусти игру и вернись.' 'Yellow' }
    } else {
        Write-Diag 'Свежих FPS-замеров в логе нет.' 'Yellow'
    }
    Write-Diag ''

    Write-Diag '--- ПРОВЕРКИ ---' 'Cyan'

    # RAM XMP / channels
    if ($hw.RamSpeed -gt 0 -and $hw.RamConfigured -gt 0 -and $hw.RamConfigured -lt $hw.RamSpeed) {
        Write-Diag ('RAM: XMP/DOCP не включён! Модули ' + $hw.RamSpeed + ' МГц, работают на ' + $hw.RamConfigured + ' МГц. Это сильно бьёт по Ryzen.') 'Red'
    } else {
        Write-Diag ('RAM: частота в порядке (' + $hw.RamConfigured + ' МГц).') 'Green'
    }
    if ($hw.RamChannelCount -lt 2) {
        Write-Diag 'RAM: одноканальный режим. Для Ryzen это потеря 10-20% FPS. Нужны 2 планки.' 'Red'
    } else {
        Write-Diag 'RAM: двухканальный режим.' 'Green'
    }

    if ($hw.DiskFreeGB -lt 50) {
        Write-Diag ('Диск: мало места (' + $hw.DiskFreeGB + ' ГБ). Кэш Majestic может расти до 100+ ГБ.') 'Yellow'
    } else {
        Write-Diag ('Диск: свободно ' + $hw.DiskFreeGB + ' ГБ.') 'Green'
    }

    # Power plan
    $activePower = Get-ActivePowerScheme
    $majesticPower = $state.CreatedPowerScheme
    if (-not $majesticPower) { $majesticPower = Get-PowerSchemeByName 'Majestic Optimizer' }
    if ($majesticPower -and $activePower -eq [string]$majesticPower) {
        Write-Diag 'Питание: схема Majestic Optimizer активна.' 'Green'
    } else {
        Write-Diag ('Питание: активна не оптимизированная схема (' + $activePower + '). Запусти полную оптимизацию.') 'Yellow'
    }

    # Game Mode
    $gameMode = Get-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled'
    if ($null -ne $gameMode -and [int]$gameMode -eq 1) {
        Write-Diag 'Game Mode: включён.' 'Green'
    } else {
        Write-Diag 'Game Mode: не включён.' 'Yellow'
    }

    # HAGS
    $hags = Get-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode'
    if ($null -ne $hags -and [int]$hags -eq 2) {
        Write-Diag 'HAGS: включён.' 'Green'
    } else {
        $hagsText = if ($null -ne $hags) { [string]$hags } else { 'нет значения' }
        Write-Diag ('HAGS: не включён (' + $hagsText + '). Можно включить в полной оптимизации.') 'Yellow'
    }

    # HVCI / VBS
    $hvci = Get-HvciState
    if ($hvci.Running) {
        Write-Diag 'Memory Integrity / HVCI: ВКЛЮЧЕНА. Может стоить 3-10% в CPU-bound играх.' 'Yellow'
        Write-Diag '  Отключение снижает защиту ядра; WSL/Docker продолжат работать. Есть в "Дополнительно".' 'DarkGray'
    } else {
        Write-Diag 'Memory Integrity / HVCI: выключена.' 'Green'
    }

    # Defender exclusions
    try {
        $prefs = Get-MpPreference -ErrorAction Stop
        $exclusions = @($prefs.ExclusionPath | Where-Object { $_ })
        $need = @($game.GtaPath, $game.LauncherDir, $game.MultiplayerDir, $game.CachePath) | Where-Object { $_ }
        $missing = @()
        foreach ($n in $need) {
            $found = $false
            foreach ($e in $exclusions) { if ($e -and $e -ieq $n) { $found = $true; break } }
            if (-not $found) { $missing += $n }
        }
        if ($need.Count -eq 0) {
            Write-Diag 'Defender: пути игры не найдены, проверка исключений пропущена.' 'DarkGray'
        } elseif ($missing.Count -eq 0) {
            Write-Diag 'Defender: папки игры и кэша в исключениях.' 'Green'
        } else {
            Write-Diag ('Defender: нет исключений для ' + $missing.Count + ' папок. Это может добавлять микрофризы.') 'Yellow'
        }
    } catch {
        Write-Diag 'Defender: не удалось прочитать исключения (нужен админ).' 'DarkGray'
    }

    # GTA settings
    $legacySettings = $game.SettingsFiles | Where-Object { $_ -match '\\GTA V\\settings\.xml$' } | Select-Object -First 1
    if ($legacySettings) {
        try {
            [xml]$doc = Get-Content -LiteralPath $legacySettings -Raw -Encoding UTF8
            $wNode = $doc.SelectSingleNode('//video/Windowed')
            $vNode = $doc.SelectSingleNode('//video/VSync')
            $aNode = $doc.SelectSingleNode('//graphics/AnisotropicFiltering')
            $w = if ($wNode) { [string]$wNode.Attributes['value'].Value } else { '?' }
            $v = if ($vNode) { [string]$vNode.Attributes['value'].Value } else { '?' }
            $a = if ($aNode) { [string]$aNode.Attributes['value'].Value } else { '?' }

            if ($w -eq '0') { Write-Diag 'GTA: полноэкранный режим (Windowed=0).' 'Green' }
            else { Write-Diag ('GTA: НЕ полноэкранный режим (Windowed=' + $w + '). Borderless стоит FPS.') 'Yellow' }
            if ($v -eq '0') { Write-Diag 'GTA: VSync выключен.' 'Green' }
            else { Write-Diag ('GTA: VSync=' + $v + '. Лучше выключить.') 'Yellow' }
            Write-Diag ('GTA: AnisotropicFiltering=' + $a + ' (для max FPS ставят 4).') 'Gray'
        } catch {
            Write-Diag 'GTA: не удалось прочитать settings.xml.' 'Yellow'
        }
    } else {
        Write-Diag 'GTA: settings.xml не найден.' 'Yellow'
    }

    # GPU telemetry
    $nvidia = Get-NvidiaInfo
    if ($nvidia) {
        $gpuContext = if (Test-GameRunning) { 'в игре' } else { 'в простое/браузере' }
        Write-Diag ('GPU сейчас (' + $gpuContext + '): ' + $nvidia.TemperatureC + '°C, загрузка ' + $nvidia.Utilization + '%, ' + $nvidia.MemoryTotalMB + ' МБ VRAM, драйвер ' + $nvidia.DriverVersion + '.') 'Gray'
        try {
            if (-not (Test-GameRunning) -and [int]$nvidia.Utilization -ge 20) {
                Write-Diag ('GPU загружен на ' + $nvidia.Utilization + '% в простое/браузере. Фоновые приложения съедают кадры. Закрой Qwen/Edge/оверлеи.') 'Yellow'
            }
        } catch { }
    }

    # Crashes / WHEA
    try {
        $since = (Get-Date).AddDays(-30)
        $appErrors = @(Get-WinEvent -FilterHashtable @{ LogName='Application'; Level=2; StartTime=$since } -MaxEvents 150 -ErrorAction SilentlyContinue |
            Where-Object { $_.Message -match 'GTA5|Grand Theft Auto|majestic' })
        if ($appErrors.Count -gt 0) {
            Write-Diag ('Журнал: ' + $appErrors.Count + ' ошибок GTA/Majestic за 30 дней. Последняя: ' + $appErrors[0].TimeCreated) 'Yellow'
        } else {
            Write-Diag 'Журнал: ошибок GTA/Majestic за 30 дней нет.' 'Green'
        }
    } catch { }

    try {
        $whea = @(Get-WinEvent -FilterHashtable @{ LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=(Get-Date).AddDays(-30) } -ErrorAction SilentlyContinue)
        if ($whea.Count -gt 0) {
            Write-Diag ('WHEA: ' + $whea.Count + ' аппаратных ошибок за 30 дней! Возможен нестабильный разгон/память/БП.') 'Red'
        } else {
            Write-Diag 'WHEA: аппаратных ошибок нет.' 'Green'
        }
    } catch { }

    if ($hw.RefreshRate -gt 0 -and $hw.RefreshRate -lt 100) {
        Write-Diag ('Монитор ' + $hw.RefreshRate + ' Гц: 300 FPS не имеет смысла, ты увидишь максимум ' + $hw.RefreshRate + '.') 'Yellow'
    }

    if ([int]$hw.OsBuild -ge 26000) {
        Write-Diag ('Windows build ' + $hw.OsBuild + ': нестандартная/инсайдерская сборка. При проблемах ставь стабильную 24H2/25H2.') 'Yellow'
    }

    Write-Diag ''
    Write-Diag '--- ТОП ПРОЦЕССОВ ПО ПАМЯТИ ---' 'Cyan'
    $procs = Get-TopProcesses -Count 10 -SortBy RAM
    $rows = $procs | ForEach-Object {
        $mark = ''
        if ($_.ProcessName -match 'msedge|chrome|firefox|Discord|Qwen|qbittorrent|Docker|Ollama|Overwolf|Curse|AnyDesk|Telegram|Steam') { $mark = ' <-- можно закрыть' }
        [pscustomobject]@{
            Process = $_.ProcessName
            RAM_MB  = [math]::Round($_.WorkingSet64 / 1MB)
            Note    = $mark
        }
    }
    Write-DiagTable -Rows $rows -Properties @('Process', 'RAM_MB', 'Note')

    Write-Diag ''
    Write-Diag '--- ВЫВОД ---' 'Cyan'
    Write-Diag 'На Majestic FPS упирается в один поток CPU и скрипты сервера, а не в батник.' 'Yellow'
    Write-Diag ('На ' + $hw.CpuName + ' в Majestic реалистично 40-100 FPS в городе после оптимизации, не 300.') 'Yellow'
    Write-Diag 'Что даст максимум: закрыть фон, PBO/Curve Optimizer, 5700X3D/5800X3D, полный экран, NVIDIA low latency.' 'Gray'
    Write-Diag 'Твой монитор 143 Гц: целься в стабильные 120-141 FPS, а не в 300.' 'Gray'
    Write-Diag ''

    $reportPath = Join-Path $script:LogDir ('diagnostic-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    try {
        Set-Content -LiteralPath $reportPath -Value ($script:DiagReport -join [Environment]::NewLine) -Encoding UTF8
        Write-Diag ('Отчёт сохранён: ' + $reportPath) 'DarkGray'
    } catch { }

    Pause-Menu
}

function Measure-Performance {
    Write-Step 'Замер производительности (60 секунд)'

    if (-not (Test-GameRunning)) {
        Write-Err 'GTA V не запущена. Зайди на сервер, затем запусти замер.'
        return
    }

    $smi = Get-NvidiaSmiPath
    if (-not $smi) {
        Write-Warn 'nvidia-smi не найден. Замер GPU будет недоступен (AMD/Intel не поддерживаются).'
    }

    $fpsBefore = Get-LastFpsReport -LogPath (Get-GameInfo).FpsLog
    $countBefore = if ($fpsBefore) { $fpsBefore.Count } else { 0 }

    $rows = @()
    $gpuValues = @()
    $cpuValues = @()
    $ramValues = @()
    $tempValues = @()

    Write-Host 'Снимаю нагрузку. Не сворачивай игру, побегай/постой в городе.' -ForegroundColor Yellow
    Write-Host ''

    for ($i = 1; $i -le 30; $i++) {
        $cpu = $null
        try {
            $cpu = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop |
                Where-Object { $_.Name -eq '_Total' } | Select-Object -First 1).PercentProcessorTime
        } catch { }

        $ramFree = $null
        try {
            $ramFree = (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).FreePhysicalMemory / 1MB
        } catch { }

        $gpuUtil = $null
        $gpuMem = $null
        $gpuTemp = $null
        if ($smi) {
            try {
                $out = & $smi '--query-gpu=utilization.gpu,memory.used,temperature.gpu' '--format=csv,noheader,nounits' 2>$null
                if ($LASTEXITCODE -eq 0 -and $out) {
                    $parts = ([string]$out).Split(',') | ForEach-Object { $_.Trim() }
                    if ($parts.Count -ge 3) {
                        $gpuUtil = [double]$parts[0]
                        $gpuMem  = [double]$parts[1]
                        $gpuTemp = [double]$parts[2]
                    }
                }
            } catch { }
        }

        if ($null -ne $gpuUtil) { $gpuValues += $gpuUtil }
        if ($null -ne $cpu)     { $cpuValues += [double]$cpu }
        if ($null -ne $ramFree) { $ramValues += [double]$ramFree }
        if ($null -ne $gpuTemp) { $tempValues += [double]$gpuTemp }

        $rows += [pscustomobject]@{
            Time      = (Get-Date -Format 'HH:mm:ss')
            CPU_Pct   = $cpu
            GPU_Pct   = $gpuUtil
            VRAM_MB   = $gpuMem
            GPU_TempC = $gpuTemp
            RAM_FreeGB = if ($null -ne $ramFree) { [math]::Round($ramFree, 1) } else { $null }
        }

        if ($i % 5 -eq 0) {
            $ramText = if ($null -ne $ramFree) { [string][math]::Round($ramFree, 1) } else { 'н/д' }
            Write-Host ('  ' + $i + '/30: CPU ' + $cpu + '%, GPU ' + $gpuUtil + '%, RAM free ' + $ramText + ' ГБ') -ForegroundColor Gray
        }

        Start-Sleep -Seconds 2
    }

    $fpsAfter = Get-LastFpsReport -LogPath (Get-GameInfo).FpsLog

    $csv = Join-Path $script:LogDir ('perf-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv')
    try { $rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8 } catch { }

    Write-Host ''
    Write-Host '=== РЕЗУЛЬТАТ ===' -ForegroundColor Cyan

    $avgCpu = if ($cpuValues.Count) { [math]::Round(($cpuValues | Measure-Object -Average).Average, 1) } else { $null }
    $avgGpu = if ($gpuValues.Count) { [math]::Round(($gpuValues | Measure-Object -Average).Average, 1) } else { $null }
    $maxTemp = if ($tempValues.Count) { ($tempValues | Measure-Object -Maximum).Maximum } else { $null }

    if ($null -ne $avgCpu) { Write-Host ('CPU средняя: ' + $avgCpu + '%') }
    if ($null -ne $avgGpu) { Write-Host ('GPU средняя: ' + $avgGpu + '%') }
    if ($null -ne $maxTemp) { Write-Host ('GPU макс. температура: ' + $maxTemp + '°C') }

    if ($fpsAfter -and $fpsAfter.Count -gt $countBefore) {
        $newCount = $fpsAfter.Count - $countBefore
        $newValues = @($fpsAfter.Values | Select-Object -Last $newCount)
        $stat = $newValues | Measure-Object -Minimum -Maximum -Average
        Write-Host ('FPS за замер: ' + [int]$stat.Minimum + '-' + [int]$stat.Maximum + ' (среднее ' + [int][math]::Round($stat.Average) + ')') -ForegroundColor Yellow
    } elseif ($fpsAfter) {
        Write-Host ('FPS по логу (последние данные): ' + $fpsAfter.Min + '-' + $fpsAfter.Max + ', среднее ' + $fpsAfter.Avg) -ForegroundColor Yellow
        Write-Host 'Лог мог не обновиться за 60 секунд; смотри счётчик в игре или MSI Afterburner.' -ForegroundColor DarkGray
    }

    Write-Host ''
    if ($null -ne $avgGpu -and $null -ne $avgCpu) {
        if ($avgGpu -lt 80 -and $avgCpu -ge 55) {
            Write-Host 'ВЫВОД: упор в CPU (main thread). GPU ждёт. Поможет PBO/Curve Optimizer, 5700X3D/5800X3D, закрытие фона.' -ForegroundColor Yellow
        } elseif ($avgGpu -ge 90) {
            Write-Host 'ВЫВОД: упор в GPU. Поможет снизить разрешение/настройки, но у тебя они уже низкие.' -ForegroundColor Yellow
        } else {
            Write-Host 'ВЫВОД: смешанный упор CPU/GPU. Смотри 1% low и температуру.' -ForegroundColor Yellow
        }
    }

    Write-Host ''
    Write-Host ('CSV сохранён: ' + $csv) -ForegroundColor DarkGray
    Pause-Menu
}
