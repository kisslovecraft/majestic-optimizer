#requires -version 5.1
# Majestic Optimizer - main menu.

param([switch]$NoPause)

$ErrorActionPreference = 'Continue'

try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $OutputEncoding = [Text.Encoding]::UTF8
} catch { }

try { $Host.UI.RawUI.WindowTitle = 'Majestic Optimizer' } catch { }

. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Detect.ps1')
. (Join-Path $PSScriptRoot 'Tweaks.ps1')
. (Join-Path $PSScriptRoot 'Game.ps1')
. (Join-Path $PSScriptRoot 'Diagnostics.ps1')
. (Join-Path $PSScriptRoot 'Boost.ps1')
. (Join-Path $PSScriptRoot 'Restore.ps1')
. (Join-Path $PSScriptRoot 'Pack.ps1')
. (Join-Path $PSScriptRoot 'Nvidia.ps1')
. (Join-Path $PSScriptRoot 'History.ps1')
. (Join-Path $PSScriptRoot 'Analyze.ps1')
. (Join-Path $PSScriptRoot 'RestoreTools.ps1')
. (Join-Path $PSScriptRoot 'Update.ps1')

Initialize-Environment

if (-not (Test-Admin)) {
    Write-Host ''
    Write-Err 'Нужны права администратора. Запусти Start.bat (он сам запросит UAC).'
    Write-Host ''
    if (-not $NoPause) { Read-Host 'Нажми Enter' | Out-Null }
    exit 1
}

$script:Hardware = Get-HardwareInfo
$script:GameInfo = Get-GameInfo
$script:Fps      = Get-LastFpsReport -LogPath $script:GameInfo.FpsLog

# The old Boost priority watcher (pre-1.3.0) raised GTA5 priority to High and broke input.
try {
    if (Stop-AppBoostWatcherProcess) {
        Write-Log 'Main: legacy Boost priority watcher stopped'
    }
} catch { }

function Update-CachedInfo {
    $script:Hardware = Get-HardwareInfo
    $script:GameInfo = Get-GameInfo
    $script:Fps      = Get-LastFpsReport -LogPath $script:GameInfo.FpsLog
}

function Show-GuardianMenu {
    $guardianMenu = Join-Path $PSScriptRoot 'GuardianMenu.ps1'
    if (-not (Test-Path -LiteralPath $guardianMenu)) {
        Write-Warn 'Не найден core\GuardianMenu.ps1.'
        Pause-Menu
        return
    }

    try {
        & $guardianMenu
    } catch {
        Write-Warn ('Guardian: ' + $_.Exception.Message)
        Pause-Menu
    }
    Update-CachedInfo
}

function Show-Disclaimer {
    $flag = Join-Path $script:DataRoot 'first-run.flag'
    if (Test-Path -LiteralPath $flag) { return }

    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  ВАЖНО ПЕРЕД ЗАПУСКОМ' -ForegroundColor Yellow
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ''
    Write-Host '1. Инструмент меняет настройки Windows и файл настроек GTA V.'
    Write-Host '   Все изменения обратимы: Restore.bat / пункт 9.'
    Write-Host ''
    $cpu = if ($script:Hardware) { $script:Hardware.CpuName } else { 'твой CPU' }
    $gpu = if ($script:Hardware) { $script:Hardware.GpuName } else { 'твоя GPU' }
    Write-Host ('2. 300-400 FPS на Majestic с ' + $cpu + ' + ' + $gpu + ' практически недостижимы.')
    Write-Host '   Majestic упирается в CPU и скрипты сервера.'
    if ($script:Fps) {
        Write-Host ('   Твой лог показывает ' + $script:Fps.Min + '-' + $script:Fps.Max + ' FPS (среднее ' + $script:Fps.Avg + ').')
    } else {
        Write-Host '   Свежих замеров FPS в логе нет.'
    }
    Write-Host '   Реальный результат: +5-25% в максимуме, меньше фризов и стабильнее 1% low.'
    Write-Host ''
    Write-Host '3. Закрой GTA V перед оптимизацией настроек игры.'
    Write-Host '4. Не запускай игру во время изменения settings.xml.'
    Write-Host '5. Античит не трогается: файлы игры и клиент Majestic не изменяются.'
    Write-Host '6. Пункт 1 (Enter) - временная игровая сессия: без VBS/Hyper-V и без reboot.' -ForegroundColor Green
    Write-Host '   Пункт 13 - постоянный максимум: отключает VBS/Hyper-V, WSL/Docker до Restore.bat.' -ForegroundColor Yellow
    Write-Host ''
    $refresh = if ($script:Hardware -and $script:Hardware.RefreshRate -gt 0) { [string]$script:Hardware.RefreshRate } else { '' }
    if ($refresh) {
        Write-Host ('Твой монитор: ' + $refresh + ' Гц. Выше ' + $refresh + ' FPS ты физически не увидишь.') -ForegroundColor Gray
    }
    Write-Host ''
    Read-Host 'Нажми Enter, чтобы продолжить' | Out-Null
    Set-Content -LiteralPath $flag -Value ('first run ' + (Get-Date).ToString('s')) -Encoding ASCII
}

function Show-MainMenu {
    Show-ToolHeader -Hardware $script:Hardware -Game $script:GameInfo -Fps $script:Fps
    Write-Host ''
    Write-Host '  1. ИГРОВАЯ СЕССИЯ (временно, без перезагрузки) [Enter]' -ForegroundColor Cyan
    Write-Host '  2. Система и Windows'
    Write-Host '  3. Сеть и пинг'
    Write-Host '  4. GTA V / Majestic'
    Write-Host '  5. Игровой буст (закрыть фоновые программы)'
    Write-Host '  6. Очистка кэша и мусора'
    Write-Host '  7. Диагностика и замер FPS'
    Write-Host '  8. Дополнительно / агрессивные твики' -ForegroundColor Yellow
    Write-Host '  9. ВЕРНУТЬ КАК БЫЛО (Restore)' -ForegroundColor Red
    Write-Host ' 10. Подготовить ZIP для передачи'
    Write-Host ' 11. Гайд: почему нет 300 FPS и что реально помогает'
    Write-Host ' 12. Безопасная оптимизация (без VBS/Hyper-V/служб)' -ForegroundColor Green
    Write-Host ' 13. МАКСИМАЛЬНАЯ ЭФФЕКТИВНОСТЬ (постоянно, VBS/Hyper-V)' -ForegroundColor Magenta
    Write-Host ' 14. GUARDIAN — автопилот Majestic (установка/статус/откат)' -ForegroundColor Cyan
    Write-Host '  0. Выход'
    Write-Host ''
    Write-Host '  Сессия: запустил перед игрой -> после игры пункт 9. Без reboot.' -ForegroundColor DarkGray
    Write-Host '  Все изменения обратимы. Игра и античит не модифицируются.' -ForegroundColor DarkGray
    Write-Host '  Guardian: пункт 14 | WindowsDebloat: отдельный файл | Удаление: Uninstall.bat' -ForegroundColor DarkGray
    Write-Host '  Автообновление: проверка GitHub при каждом запуске (8 -> 15 - вручную).' -ForegroundColor DarkGray
    Write-Host ''
}

function Show-SessionOptimization {
    Show-ToolHeader -Hardware $script:Hardware -Game $script:GameInfo -Fps $script:Fps
    Write-Host ''
    Write-Host '=== ИГРОВАЯ СЕССИЯ (ВРЕМЕННО) ===' -ForegroundColor Cyan
    Write-Host 'Всё, что можно применить без перезагрузки: питание, Game DVR, MMCSS, сеть,'
    Write-Host 'Defender-исключения, fullscreen-флаг, агрессивные службы, визуальные эффекты,'
    Write-Host 'фон, Power Throttling, глобальный FSO-off, настройки GTA и NVIDIA-профиль (NPI скачается сам).'
    Write-Host 'GTA: fullscreen + Majestic Reduce (AF0, replay-буфер, heapSize) без изменения разрешения.'
    Write-Host ''
    Write-Host 'HAGS, VBS/Hyper-V и Memory Integrity НЕ трогаются: перезагрузка не нужна.' -ForegroundColor Green
    Write-Warn 'После игры нажми "9. ВЕРНУТЬ КАК БЫЛО" или запусти Restore.bat - всё вернётся без reboot.'
    Write-Host ''

    if (Test-GameRunning) {
        Write-Err 'GTA V запущена. Закрой игру и повтори.'
        Pause-Menu
        return
    }

    if (-not (Confirm-Action 'Запустить игровую сессию?' -DefaultYes)) {
        return
    }

    $result = Invoke-SessionTweaks -GameInfo $script:GameInfo
    Invoke-GameTweaks -GameInfo $script:GameInfo | Out-Null
    Invoke-ReduceTweaks -GameInfo $script:GameInfo | Out-Null

    if (Get-NpiPath) {
        if (Confirm-Action 'Найден NVIDIA Profile Inspector. Применить NVIDIA-профиль GTA5?' -DefaultYes) {
            Invoke-NpiImport -Kind Max | Out-Null
        }
    } elseif (Test-NvidiaGpuPresent) {
        if (Confirm-Action 'NVIDIA-профиль не настроен. Скачать NPI с GitHub (~0,4 МБ) и применить профиль GTA5?' -DefaultYes) {
            Install-AndApplyNpi | Out-Null
        }
    } else {
        Write-Info 'NVIDIA GPU не найден: настройки драйвера не применяются.'
    }

    $state = Get-State
    $state.SessionActive = $true
    $state.SessionStarted = (Get-Date).ToString('s')
    Save-State $state

    Write-Host ''
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  СЕССИЯ АКТИВНА' -ForegroundColor Green
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Запускай Majestic и играй. Перезагрузка не нужна.' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Когда закончишь:' -ForegroundColor Yellow
    Write-Host '  - закрой GTA;'
    Write-Host '  - запусти Start.bat и выбери 9 "ВЕРНУТЬ КАК БЫЛО";'
    Write-Host '  - или просто запусти Restore.bat.'
    Write-Host ''
    Write-Host 'Службы, питание, FSO и NVIDIA вернутся без reboot. Часть визуальных эффектов - после перезахода.' -ForegroundColor Gray
    Write-Host ''
    Pause-Menu
}

function Show-MaximumOptimization {
    Show-ToolHeader -Hardware $script:Hardware -Game $script:GameInfo -Fps $script:Fps
    Write-Host ''
    Write-Host '=== МАКСИМАЛЬНАЯ ЭФФЕКТИВНОСТЬ ===' -ForegroundColor Magenta
    Write-Host 'Будет применено ВСЁ: питание, Game DVR, MMCSS, приоритеты, сеть, Defender-исключения,'
    Write-Host 'fullscreen-флаг, HAGS, настройки GTA, агрессивные службы, визуальные эффекты,'
    Write-Host 'фоновые приложения, Power Throttling, глобальный FSO-off, VBS/Hyper-V/Memory Integrity off.'
    Write-Host 'GTA: fullscreen + Majestic Reduce (AF0, replay-буфер, heapSize) без изменения разрешения.'
    Write-Host 'NVIDIA-профиль GTA5: если NPI нет, предложит скачать его с GitHub и применить.'
    Write-Host ''
    Write-Warn 'ПОСЛЕ ПЕРЕЗАГРУЗКИ WSL2, Docker Desktop, Windows Sandbox и Android-подсистема НЕ БУДУТ работать.'
    Write-Warn 'Вернуть: Restore.bat + перезагрузка. Defender real-time остаётся включён (исключения уже есть).'
    Write-Warn 'Ожидание: +5-25% и меньше фризов. Это не x4 и не 300 FPS.'
    Write-Host ''

    if (Test-GameRunning) {
        Write-Err 'GTA V запущена. Закрой игру и повтори.'
        Pause-Menu
        return
    }

    if (-not (Confirm-Action 'Включить максимум? VBS/Hyper-V будут выключены.' -DefaultYes)) {
        return
    }

    if (Confirm-Action 'Создать точку восстановления Windows перед изменениями? (рекомендуется)' -DefaultYes) {
        New-OptimizerRestorePoint | Out-Null
    }

    $result = Invoke-MaximumTweaks -GameInfo $script:GameInfo
    Invoke-GameTweaks -GameInfo $script:GameInfo | Out-Null
    Invoke-ReduceTweaks -GameInfo $script:GameInfo | Out-Null

    if (Get-NpiPath) {
        if (Confirm-Action 'Найден NVIDIA Profile Inspector. Применить NVIDIA-профиль GTA5?' -DefaultYes) {
            Invoke-NpiImport -Kind Max | Out-Null
        }
    } elseif (Test-NvidiaGpuPresent) {
        if (Confirm-Action 'NVIDIA-профиль не настроен. Скачать NPI с GitHub (~0,4 МБ) и применить профиль GTA5?' -DefaultYes) {
            Install-AndApplyNpi | Out-Null
        }
    } else {
        Write-Info 'NVIDIA GPU не найден: настройки драйвера не применяются.'
    }

    if (-not (Test-LauncherRunning)) {
        Clear-SafeCaches -GameInfo $script:GameInfo | Out-Null
    } else {
        Write-Info 'Кэш CEF не очищался: Majestic Launcher запущен.'
    }

    Write-Host ''
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  МАКСИМУМ ПРИМЕНЁН' -ForegroundColor Green
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Warn 'ОБЯЗАТЕЛЬНО ПЕРЕЗАГРУЗИ WINDOWS: HAGS и VBS/Hyper-V меняются только после reboot.'
    Write-Warn 'После reboot WSL/Docker/Windows Sandbox не запустятся, пока не сделаешь Restore.bat.'
    Write-Host ''
    Write-Host 'Что сделать дальше:' -ForegroundColor Cyan
    Write-Host '  1. Перезагрузись.'
    Write-Host '  2. NVIDIA: Low Latency Mode = Ultra, Power = Prefer max performance, VSync = Off.'
    Write-Host '  3. Закрой браузер/торрент/Qwen через "Игровой буст".'
    Write-Host '  4. Запусти Majestic, зайди на сервер.'
    Write-Host '  5. Диагностика -> замер 60 сек: покажет CPU/GPU-упор и FPS.'
    Write-Host ''
    Write-Host 'Честно: 300 FPS не будет. Цель - стабильные 100-140 и меньше просадок.' -ForegroundColor Yellow
    Write-Host ''
    Pause-Menu
}

function Show-SafeOptimization {
    Show-ToolHeader -Hardware $script:Hardware -Game $script:GameInfo -Fps $script:Fps
    Write-Host ''
    Write-Host '=== БЕЗОПАСНАЯ ОПТИМИЗАЦИЯ ===' -ForegroundColor Green
    Write-Host 'Без VBS/Hyper-V, служб и глобального FSO. Подходит для передачи друзьям и работы в Docker/WSL.'
    Write-Host 'Будет применено: питание, Game DVR, MMCSS, приоритеты, сеть, Defender-исключения,'
    Write-Host 'fullscreen-флаг, HAGS (если поддерживается), настройки GTA (полный экран, AF4).'
    Write-Host ''
    Write-Warn 'Ожидание: +5-20% и меньше фризов. Это не x4 и не 300 FPS.'
    Write-Host ''

    if (Test-GameRunning) {
        Write-Err 'GTA V запущена. Закрой игру и повтори.'
        Pause-Menu
        return
    }

    if (-not (Confirm-Action 'Применить безопасную оптимизацию?' -DefaultYes)) {
        return
    }

    if (Confirm-Action 'Создать точку восстановления Windows перед изменениями? (рекомендуется)' -DefaultYes) {
        New-OptimizerRestorePoint | Out-Null
    }

    $result = Invoke-RecommendedTweaks -GameInfo $script:GameInfo
    Invoke-GameTweaks -GameInfo $script:GameInfo | Out-Null

    if (-not (Test-LauncherRunning)) {
        Clear-SafeCaches -GameInfo $script:GameInfo | Out-Null
    } else {
        Write-Info 'Кэш CEF не очищался: Majestic Launcher запущен.'
    }

    Write-Host ''
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  ГОТОВО' -ForegroundColor Green
    Write-Host '============================================================' -ForegroundColor DarkCyan
    if ($result.RebootRequired) {
        Write-Warn 'HAGS изменён: ПЕРЕЗАГРУЗИ WINDOWS, иначе эффекта не будет.'
    }
    Write-Host ''
    Write-Host 'Что сделать дальше:' -ForegroundColor Cyan
    Write-Host '  1. Перезагрузись, если было сказано выше.'
    Write-Host '  2. NVIDIA: Low Latency Mode = Ultra, Power = Prefer max performance, VSync = Off.'
    Write-Host '  3. Закрой браузер/торрент/Qwen через "Игровой буст".'
    Write-Host '  4. Запусти Majestic, зайди на сервер.'
    Write-Host '  5. Диагностика -> замер 60 сек: покажет CPU/GPU-упор и FPS.'
    Write-Host ''
    Write-Host 'Честно: 300 FPS не будет. Цель - стабильные 100-140 и меньше просадок.' -ForegroundColor Yellow
    Write-Host ''
    Pause-Menu
}

function Show-SystemMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== СИСТЕМА И WINDOWS ===' -ForegroundColor Cyan
        Write-Host ''
        Write-Host '  1. Питание и CPU (Ultimate Performance, парковка ядер)'
        Write-Host '  2. Game DVR / Game Bar / Game Mode'
        Write-Host '  3. MMCSS / приоритеты / сетевая очередь'
        Write-Host '  4. Память (DisablePagingExecutive)'
        Write-Host '  5. Fullscreen Optimizations для GTA5.exe'
        Write-Host '  6. Исключения Defender для игры и кэша'
        Write-Host '  7. HAGS (аппаратное планирование GPU)'
        Write-Host '  8. Всё рекомендованное (без игры)'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Invoke-PowerTweaks; Pause-Menu }
            '2' { Invoke-GameDvrTweaks; Pause-Menu }
            '3' { Invoke-MmcssTweaks; Pause-Menu }
            '4' { Invoke-MemoryTweaks; Pause-Menu }
            '5' { Invoke-AppCompatFlags -GameInfo $script:GameInfo; Pause-Menu }
            '6' { Invoke-DefenderExclusions -GameInfo $script:GameInfo; Pause-Menu }
            '7' { Invoke-HagsTweak -Force; Pause-Menu }
            '8' {
                $r = Invoke-RecommendedTweaks -GameInfo $script:GameInfo
                if ($r.RebootRequired) { Write-Warn 'Нужна перезагрузка (HAGS).' }
                Pause-Menu
            }
            '0' { return }
            default { }
        }
    }
}

function Show-NetworkMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== СЕТЬ И ПИНГ ===' -ForegroundColor Cyan
        Write-Host ''
        Write-Host '  1. Применить твики Nagle / MMCSS (пинг, отзывчивость)'
        Write-Host '  2. Замерить пинг до Majestic и 1.1.1.1'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Invoke-MmcssTweaks; Invoke-NetworkTweaks; Pause-Menu }
            '2' {
                Clear-Host
                Write-Host '=== ПИНГ ===' -ForegroundColor Cyan
                foreach ($hostName in @('api.majestic-files.net', '1.1.1.1')) {
                    Write-Host ''
                    Write-Host ('Цель: ' + $hostName) -ForegroundColor White
                    try {
                        $pings = @(Test-Connection -ComputerName $hostName -Count 4 -ErrorAction SilentlyContinue)
                        $times = @($pings | ForEach-Object { $_.ResponseTime } | Where-Object { $null -ne $_ })
                        if ($times.Count -gt 0) {
                            $avg = [math]::Round(($times | Measure-Object -Average).Average, 1)
                            Write-Host ('  Ответов: ' + $times.Count + '/4, средний пинг: ' + $avg + ' мс') -ForegroundColor Green
                        } else {
                            Write-Host '  Нет ответа (ICMP заблокирован или хост недоступен).' -ForegroundColor Yellow
                        }
                    } catch {
                        Write-Host ('  Ошибка: ' + $_.Exception.Message) -ForegroundColor Yellow
                    }
                }
                Write-Host ''
                Write-Host 'Пинг зависит от провайдера и сервера, а не только от твиков.' -ForegroundColor Gray
                Pause-Menu
            }
            '0' { return }
            default { }
        }
    }
}

function Show-GameSubMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== GTA V / MAJESTIC ===' -ForegroundColor Cyan
        Write-Host ''
        if ($script:GameInfo.GtaPath) {
            Write-Host ('GTA: ' + $script:GameInfo.GtaPath) -ForegroundColor Gray
        } else {
            Write-Host 'GTA: не найдена' -ForegroundColor Yellow
        }
        Write-Host ''
        Write-Host '  1. Применить настройки GTA (полный экран, AF4, VSync off)'
        Write-Host '  2. Безопасно очистить кэш CEF и логи'
        Write-Host '  3. Удалить старые кэши серверов (>30 дней)'
        Write-Host '  4. Показать пути, версии и размер кэша'
        Write-Host '  5. Указать путь к GTA V вручную'
        Write-Host '  6. Majestic Reduce (AF0, replay, heap; без разрешения)' -ForegroundColor Green
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Invoke-GameTweaks -GameInfo $script:GameInfo; Pause-Menu }
            '2' { Clear-SafeCaches -GameInfo $script:GameInfo; Pause-Menu }
            '3' { Clear-OldServerCaches -GameInfo $script:GameInfo; Pause-Menu }
            '4' { Show-GamePaths -GameInfo $script:GameInfo }
            '5' {
                Resolve-ManualGtaPath | Out-Null
                Update-CachedInfo
                Pause-Menu
            }
            '6' { Invoke-ReduceTweaks -GameInfo $script:GameInfo; Pause-Menu }
            '0' { return }
            default { }
        }
    }
}

function Show-CleanupMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== ОЧИСТКА ===' -ForegroundColor Cyan
        Write-Host ''
        Write-Host '  1. Безопасная очистка (CEF, логи, crashdumps, temp)'
        Write-Host '  2. Старые кэши серверов Majestic (>30 дней)'
        Write-Host '  3. Менеджер кэша 2.0 (размер/дата/выборочно)'
        Write-Host '  4. Очистить корзину'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Clear-SafeCaches -GameInfo $script:GameInfo; Pause-Menu }
            '2' { Clear-OldServerCaches -GameInfo $script:GameInfo; Pause-Menu }
            '3' { Show-CacheManager -GameInfo $script:GameInfo }
            '4' {
                if (Confirm-Action 'Очистить корзину?') {
                    try {
                        Clear-RecycleBin -Force -ErrorAction Stop
                        Write-Ok 'Корзина очищена.'
                    } catch {
                        Write-Warn ('Не удалось очистить корзину: ' + $_.Exception.Message)
                    }
                }
                Pause-Menu
            }
            '0' { return }
            default { }
        }
    }
}

function Show-DiagnosticsMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== ДИАГНОСТИКА ===' -ForegroundColor Cyan
        Write-Host ''
        Write-Host '  1. Полная диагностика (железо, FPS, настройки, ошибки)'
        Write-Host '  2. Замер 60 секунд в игре (CPU/GPU/FPS)'
        Write-Host '  3. Анализ логов Majestic (ошибки/варнинги)'
        Write-Host '  4. Game-Ready Check (готов ли ПК к игре)'
        Write-Host '  5. Smart Auto-Tune (30 сек, вердикт CPU/GPU/VRAM)'
        Write-Host '  6. Собрать диагностический ZIP'
        Write-Host '  7. Открыть последний отчёт (диагностика/auto-tune/логи)'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Show-Diagnostics }
            '2' { Measure-Performance }
            '3' { Show-LogAnalysis }
            '4' { Show-Preflight }
            '5' { Show-AutoTune }
            '6' {
                $zip = New-DiagnosticZip
                if ($zip) { Write-Ok ('ZIP: ' + $zip) }
                Pause-Menu
            }
            '7' {
                $latest = Get-ChildItem -LiteralPath $script:LogDir -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '^(diagnostic|autotune|log-analysis|change-report)-' } |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if ($latest) {
                    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $latest.FullName + '"')
                } else {
                    Write-Info 'Отчётов пока нет. Сначала запусти диагностику.'
                    Pause-Menu
                }
            }
            '0' { return }
            default { }
        }
    }
}

function Show-AdvancedMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== ДОПОЛНИТЕЛЬНО / АГРЕССИВНО ===' -ForegroundColor Yellow
        Write-Host 'Для понимающих. Всё обратимо через Restore.' -ForegroundColor Gray
        Write-Host ''
        Write-Host '  1. Отключить лишние службы Windows'
        Write-Host '  2. HAGS: включить'
        Write-Host '  3. HAGS: выключить'
        Write-Host '  4. Memory Integrity (HVCI): выключить (риск безопасности)'
        Write-Host '  5. Memory Integrity (HVCI): включить'
        Write-Host '  6. Глобальный FSO-off (может сломать оверлеи)'
        Write-Host '  7. Создать точку восстановления Windows'
        Write-Host '  8. Win32PrioritySeparation = 38'
        Write-Host '  9. VBS / Hyper-V / Memory Integrity: выключить (жёстко)' -ForegroundColor Red
        Write-Host ' 10. VBS / Hyper-V: вернуть как было'
        Write-Host ' 11. Defender real-time: выключить (риск безопасности)' -ForegroundColor Red
        Write-Host ' 12. Defender real-time: включить'
        Write-Host ' 13. NVIDIA профиль (NPI): Low Latency Ultra / Power max'
        Write-Host ' 14. Точечный откат / отчёт изменений'
        Write-Host ' 15. Проверить и установить обновление (GitHub)'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Show-ServicesMenu }
            '2' { Invoke-HagsTweak -Force; Pause-Menu }
            '3' { Invoke-HagsTweak -Disable -Force; Pause-Menu }
            '4' { Invoke-HvciOff; Pause-Menu }
            '5' { Invoke-HvciOn; Pause-Menu }
            '6' { Invoke-GlobalFsoOff; Pause-Menu }
            '7' { New-OptimizerRestorePoint; Pause-Menu }
            '8' { Invoke-PriorityTweaks; Pause-Menu }
            '9' {
                Write-Warn 'Будет отключён hypervisor/VBS: WSL2, Docker, Sandbox и Android перестанут работать до Restore.'
                if (Confirm-Action 'Точно выключить VBS/Hyper-V?' ) {
                    Invoke-VbsOff | Out-Null
                }
                Pause-Menu
            }
            '10' { Invoke-VbsOn; Pause-Menu }
            '11' { Invoke-DefenderRealtimeOff; Pause-Menu }
            '12' { Invoke-DefenderRealtimeOn; Pause-Menu }
            '13' { Show-NvidiaMenu }
            '14' { Show-SelectiveRestore }
            '15' { Invoke-UpdateCheck }
            '0' { return }
            default { }
        }
    }
}

function Show-FpsGuide {
    Clear-Host
    Write-Host '=== ПОЧЕМУ НЕТ 300 FPS И ЧТО РЕАЛЬНО ПОМОГАЕТ ===' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '1. Majestic - это RP-сервер на GTA V Legacy. Скрипты, машины, одежда,'
    Write-Host '   дома и 100+ игроков грузят ОДИН главный поток CPU. GPU часто ждёт.'
    Write-Host ''
    $cpu = if ($script:Hardware) { $script:Hardware.CpuName } else { 'твой CPU' }
    $gpu = if ($script:Hardware) { $script:Hardware.GpuName } else { 'твоя GPU' }
    Write-Host ('2. ' + $cpu + ' + ' + $gpu + ' в 1080p на минималках:')
    Write-Host '   реально 40-100 FPS в городе и 80-140 в тихих местах (пример).'
    if ($script:Fps) {
        Write-Host ('   В твоём логе уже видно ' + $script:Fps.Min + '-' + $script:Fps.Max + ' FPS. Батник не делает x4.')
    }
    Write-Host ''
    Write-Host '3. 300 FPS требует 9800X3D/14900K + быструю RAM, и даже тогда'
    Write-Host '   на тяжёлом RP-сервере в толпе 300 не гарантированы.'
    Write-Host ''
    $refresh = if ($script:Hardware -and $script:Hardware.RefreshRate -gt 0) { [string]$script:Hardware.RefreshRate } else { '' }
    if ($refresh) {
        Write-Host ('4. Твой монитор ' + $refresh + ' Гц: выше ' + $refresh + ' FPS не отображаются.')
        Write-Host '   Гораздо важнее стабильный FPS на герцовке монитора и высокий 1% low.'
    }
    Write-Host ''
    Write-Host 'Что реально даёт прирост:' -ForegroundColor Green
    Write-Host '  - закрыть браузер/Discord-оверлей/Qwen/торрент/Docker (5-15%)'
    Write-Host '  - PBO + Curve Optimizer -15/-20 в BIOS (5-10%)'
    Write-Host '  - Ryzen 7 5700X3D/5800X3D на AM4 (самый большой апгрейд, +30-60%)'
    Write-Host '  - полный экран вместо borderless (5-10%)'
    Write-Host '  - NVIDIA Low Latency Ultra + Prefer max performance'
    Write-Host '  - HAGS + схема Ultimate Performance + исключения Defender'
    Write-Host ''
    Write-Host 'Подробный гайд: docs\FPS_GUIDE.txt' -ForegroundColor DarkGray
    Write-Host ''
    if (Confirm-Action 'Открыть подробный гайд в Notepad?' -DefaultYes) {
        $guide = Join-Path $script:RootDir 'docs\FPS_GUIDE.txt'
        if (Test-Path -LiteralPath $guide) {
            Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $guide + '"')
        } else {
            Write-Warn 'Файл гайда не найден.'
            Pause-Menu
        }
    }
}

Show-Disclaimer

$sessionState = Get-State
if ($sessionState.SessionActive) {
    Clear-Host
    Write-Host '=== АКТИВНА ИГРОВАЯ СЕССИЯ ===' -ForegroundColor Yellow
    Write-Host 'Ты уже запускал временную оптимизацию.' -ForegroundColor Gray
    Write-Host 'После игры верни всё: пункт 9 "ВЕРНУТЬ КАК БЫЛО" или Restore.bat.' -ForegroundColor Gray
    Write-Host ''
    if (Confirm-Action 'Вернуть всё сейчас?' ) {
        Invoke-Restore -NoConfirm
        Pause-Menu
    }
}

try { Invoke-StartupUpdateCheck } catch { Write-Log ('Update startup check error: ' + $_.Exception.Message) }

while ($true) {
    Show-MainMenu
    $choice = Read-Host 'Выбор (Enter = 1)'
    if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '1' }

    switch ($choice) {
        '1' { Show-SessionOptimization }
        '2' { Show-SystemMenu }
        '3' { Show-NetworkMenu }
        '4' { Show-GameSubMenu }
        '5' { Show-BoostMenu }
        '6' { Show-CleanupMenu }
        '7' { Show-DiagnosticsMenu }
        '8' { Show-AdvancedMenu }
        '9' {
            $summary = Get-RestoreSummary
            $total = $summary.RegistryItems + $summary.Services + $summary.DefenderExclusions + $summary.DebloatTasks
            if ($summary.VbsChanged) { $total++ }
            if ($summary.DefenderChanged) { $total++ }
            if ($summary.NvidiaChanged) { $total++ }
            if ($summary.MajesticJsonBackup) { $total++ }
            if ($total -eq 0 -and -not $summary.GtaBackup -and -not $summary.MajesticJsonBackup -and -not $summary.OriginalPower) {
                Write-Info 'Нечего восстанавливать.'
                Pause-Menu
            } elseif (Confirm-Action 'Восстановить все изменения?') {
                Invoke-Restore -NoConfirm
                Pause-Menu
            }
        }
        '10' { New-PortableZip; Pause-Menu }
        '11' { Show-FpsGuide }
        '12' { Show-SafeOptimization }
        '13' { Show-MaximumOptimization }
        '14' { Show-GuardianMenu }
        '0' {
            Write-Log 'Выход.'
            exit 0
        }
        default { }
    }
}
