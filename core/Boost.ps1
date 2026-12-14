#requires -version 5.1
# Majestic Optimizer - game session boost: background apps + GTA5 priority watcher.

param(
    [switch]$Watch,
    [int]$TimeoutMinutes = 480
)

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Get-BoostPidPath {
    return (Join-Path $script:DataRoot 'boost.pid')
}

function Get-BoostStatus {
    $pidPath = Get-BoostPidPath
    if (-not (Test-Path -LiteralPath $pidPath)) {
        return [pscustomobject]@{ Running = $false; Pid = $null }
    }

    $text = Get-Content -LiteralPath $pidPath -Raw -ErrorAction SilentlyContinue
    $procId = 0
    if (-not [int]::TryParse(([string]$text).Trim(), [ref]$procId)) {
        Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
        return [pscustomobject]@{ Running = $false; Pid = $null }
    }

    $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
    if ($proc -and (Test-BoostWatcherProcess -ProcessId $procId)) {
        return [pscustomobject]@{ Running = $true; Pid = $procId }
    }

    Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Running = $false; Pid = $null }
}

function Start-BoostWatcher {
    $status = Get-BoostStatus
    if ($status.Running) {
        Write-Warn ('Вотчер уже запущен, PID ' + $status.Pid + '.')
        return
    }

    $scriptPath = Join-Path $PSScriptRoot 'Boost.ps1'
    $argList = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', ('"' + $scriptPath + '"'),
        '-Watch',
        '-TimeoutMinutes', [string]$TimeoutMinutes
    )

    $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -WindowStyle Hidden -PassThru
    if ($proc) {
        Set-Content -LiteralPath (Get-BoostPidPath) -Value $proc.Id -Encoding ASCII
        Write-Ok ('Вотчер запущен (PID ' + $proc.Id + '). Он поднимет приоритет GTA5.exe до High.')
        Write-Info 'Запусти Majestic Launcher вручную - игра подхватится автоматически.'
    } else {
        Write-Err 'Не удалось запустить вотчер.'
    }
}

function Stop-BoostWatcher {
    $status = Get-BoostStatus
    if (-not $status.Running) {
        Write-Info 'Вотчер не запущен.'
        Remove-Item -LiteralPath (Get-BoostPidPath) -Force -ErrorAction SilentlyContinue
        return
    }

    try {
        Stop-Process -Id $status.Pid -Force -ErrorAction Stop
        Remove-Item -LiteralPath (Get-BoostPidPath) -Force -ErrorAction SilentlyContinue
        Write-Ok ('Вотчер остановлен (PID ' + $status.Pid + ').')
    } catch {
        Write-Warn ('Не удалось остановить вотчер: ' + $_.Exception.Message)
    }
}

function Invoke-BoostWatcher {
    $pidPath = Get-BoostPidPath
    try { Set-Content -LiteralPath $pidPath -Value $PID -Encoding ASCII } catch { }

    $seen = $false
    $missingSince = $null
    $deadline = (Get-Date).AddMinutes([math]::Max(5, $TimeoutMinutes))
    $lastPriorityLog = [datetime]::MinValue

    Write-Log ('Boost watcher started, PID ' + $PID)

    while ($true) {
        $game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1

        if ($game) {
            $seen = $true
            $missingSince = $null
            try {
                if ($game.PriorityClass -ne [System.Diagnostics.ProcessPriorityClass]::High) {
                    $game.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::High
                    Write-Log ('GTA5.exe PID ' + $game.Id + ' -> High priority')
                }
            } catch {
                if (((Get-Date) - $lastPriorityLog).TotalMinutes -ge 5) {
                    Write-Log ('Cannot set priority: ' + $_.Exception.Message)
                    $lastPriorityLog = Get-Date
                }
            }
        } elseif ($seen) {
            if (-not $missingSince) { $missingSince = Get-Date }
            if (((Get-Date) - $missingSince).TotalSeconds -ge 60) {
                Write-Log 'GTA5.exe closed, watcher exits.'
                break
            }
        }

        if ((Get-Date) -gt $deadline) {
            Write-Log 'Watcher timeout, exits.'
            break
        }

        Start-Sleep -Seconds 3
    }

    try {
        $current = (Get-Content -LiteralPath $pidPath -Raw -ErrorAction SilentlyContinue).Trim()
        if ($current -eq [string]$PID) {
            Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
        }
    } catch { }
}

function Get-BoostCandidates {
    $candidates = @(
        [pscustomobject]@{ Names=@('msedge');                                  Label='Microsoft Edge';        Recommended=$true;  Note='Все вкладки закроются. Сохрани работу.' },
        [pscustomobject]@{ Names=@('chrome');                                  Label='Google Chrome';         Recommended=$true;  Note='Все вкладки закроются.' },
        [pscustomobject]@{ Names=@('firefox');                                 Label='Firefox';               Recommended=$true;  Note='Все вкладки закроются.' },
        [pscustomobject]@{ Names=@('opera', 'brave', 'vivaldi', 'browser');    Label='Браузер';               Recommended=$true;  Note='Opera/Brave/Vivaldi/Yandex.' },
        [pscustomobject]@{ Names=@('qbittorrent', 'utorrent', 'transmission', 'deluge'); Label='Торрент';     Recommended=$true;  Note='Качает/раздаёт, грузит диск и сеть.' },
        [pscustomobject]@{ Names=@('Telegram', 'WhatsApp', 'Viber', 'Skype');  Label='Мессенджер';            Recommended=$true;  Note='Освободит RAM/CPU.' },
        [pscustomobject]@{ Names=@('Qwen');                                    Label='Qwen Chat';             Recommended=$true;  Note='Может грузить GPU/RAM.' },
        [pscustomobject]@{ Names=@('ollama', 'ollama_llama_server', 'lmstudio', 'LM Studio'); Label='Локальный ИИ'; Recommended=$true; Note='Модели едят RAM/CPU/GPU.' },
        [pscustomobject]@{ Names=@('Overwolf', 'CurseForge');                   Label='Overwolf / CurseForge'; Recommended=$true;  Note='Оверлеи и фон.' },
        [pscustomobject]@{ Names=@('OneDrive', 'Dropbox', 'YandexDisk', 'GoogleDriveFS', 'MEGAsync'); Label='Облачная синхронизация'; Recommended=$true; Note='Постоянно грузит диск/сеть.' },
        [pscustomobject]@{ Names=@('Docker Desktop', 'com.docker.backend', 'docker', 'vmmem', 'wslservice', 'wslhost'); Label='Docker / WSL'; Recommended=$false; Note='Закроет контейнеры/WSL. Только если не нужно.' },
        [pscustomobject]@{ Names=@('FACEIT', 'faceitclient');                   Label='FACEIT';                Recommended=$true;  Note='Фоновый античит, для GTA не нужен.' },
        [pscustomobject]@{ Names=@('XboxPcApp', 'GameBar', 'XboxGameBarWidgets'); Label='Xbox / Game Bar';    Recommended=$true;  Note='Оверлеи Xbox.' },
        [pscustomobject]@{ Names=@('Discord', 'DiscordCanary', 'DiscordPTB');   Label='Discord';               Recommended=$false; Note='Нужен для голоса. Оверлей в Majestic уже выключен.' },
        [pscustomobject]@{ Names=@('Steam', 'steamwebhelper');                  Label='Steam';                 Recommended=$false; Note='Может быть нужен для запуска игр.' },
        [pscustomobject]@{ Names=@('EpicGamesLauncher', 'GalaxyClient', 'Battle.net'); Label='Другие лаунчеры'; Recommended=$false; Note='Не нужны во время Majestic.' },
        [pscustomobject]@{ Names=@('MSIAfterburner', 'RTSS', 'RivaTuner64');     Label='MSI Afterburner / RTSS'; Recommended=$false; Note='Может управлять кулерами; оверлей может давать микрофризы.' },
        [pscustomobject]@{ Names=@('NVIDIA Overlay', 'NVIDIA Share', 'nvsphelper64'); Label='NVIDIA Overlay'; Recommended=$false; Note='Пропадёт оверлей/Instant Replay.' },
        [pscustomobject]@{ Names=@('AnyDesk', 'TeamViewer', 'Tailscale', 'RustDesk'); Label='Удалённый доступ'; Recommended=$false; Note='Отключит удалённый доступ/VPN.' },
        [pscustomobject]@{ Names=@('Spotify', 'iTunes', 'MusicBee');             Label='Музыка';                Recommended=$false; Note='Можно оставить.' },
        [pscustomobject]@{ Names=@('hex', 'Code', 'cursor', 'devenv', 'idea64', 'pycharm64'); Label='Рабочие приложения'; Recommended=$false; Note='Сохрани работу перед закрытием.' }
    )

    $all = @(Get-Process -ErrorAction SilentlyContinue)
    $result = @()
    $index = 1

    foreach ($cand in $candidates) {
        $found = @($all | Where-Object { $cand.Names -contains $_.ProcessName })
        if ($found.Count -eq 0) { continue }

        $ram = ($found | Measure-Object -Property WorkingSet64 -Sum).Sum
        $result += [pscustomobject]@{
            Num         = $index
            Label       = $cand.Label
            Processes   = ($found | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
            Count       = $found.Count
            RamMB       = [math]::Round($ram / 1MB)
            Recommended = [bool]$cand.Recommended
            Note        = $cand.Note
            Pids        = @($found | Select-Object -ExpandProperty Id)
            Names       = $cand.Names
        }
        $index++
    }

    return $result
}

function Close-BoostProcesses {
    $candidates = @(Get-BoostCandidates)
    if ($candidates.Count -eq 0) {
        Write-Info 'Подходящих фоновых процессов не найдено.'
        return
    }

    Clear-Host
    Write-Host '=== ФОНОВЫЕ ПРОГРАММЫ ===' -ForegroundColor Cyan
    Write-Host 'Отметь номера, которые можно закрыть. Рекомендуемые помечены [x].' -ForegroundColor Gray
    Write-Host ''

    $rows = $candidates | ForEach-Object {
        [pscustomobject]@{
            Num      = $_.Num
            Rec      = $(if ($_.Recommended) { '[x]' } else { '[ ]' })
            Программа = $_.Label
            Процессов = $_.Count
            RAM_MB   = $_.RamMB
            Примечание = $_.Note
        }
    }
    $rows | Format-Table Num, Rec, Программа, Процессов, RAM_MB, Примечание -AutoSize | Out-Host

    Write-Host 'Введи номера через запятую, "all" - все, Enter - только рекомендуемые, "none" - ничего.' -ForegroundColor Gray
    $answer = Read-Host 'Выбор'

    $selected = @()
    if ($answer -match '^(none|нет|0)$') {
        Write-Info 'Отмена.'
        return
    } elseif ([string]::IsNullOrWhiteSpace($answer)) {
        $selected = @($candidates | Where-Object { $_.Recommended })
    } elseif ($answer -match '^(all|все)$') {
        $selected = @($candidates)
    } else {
        $nums = @()
        foreach ($part in ($answer -split '[,; ]+')) {
            if ($part -match '^\d+$') { $nums += [int]$part }
        }
        $selected = @($candidates | Where-Object { $nums -contains $_.Num })
    }

    if ($selected.Count -eq 0) {
        Write-Info 'Ничего не выбрано.'
        return
    }

    Write-Host ''
    Write-Warn 'Несохранённые данные в выбранных программах могут потеряться.'
    if (-not (Confirm-Action ('Закрыть ' + $selected.Count + ' групп процессов?'))) {
        return
    }

    $freed = [int64]0
    foreach ($group in $selected) {
        $procs = @()
        foreach ($procId in $group.Pids) {
            $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
            if (-not $p) { continue }
            if ($p.ProcessName -match '^(GTA5|GTA5_Enhanced|Majestic Launcher|majestic-webengine|explorer|audiodg|dwm|csrss|winlogon|MsMpEng|OpenCode|opencode-cli)$') {
                continue
            }
            $procs += $p
        }

        # First pass: ask windows to close gracefully.
        foreach ($p in $procs) {
            try {
                if ($p.MainWindowHandle -ne 0) { $null = $p.CloseMainWindow() }
            } catch { }
        }
        if ($procs.Count -gt 0) { Start-Sleep -Seconds 1 }

        # Second pass: force only processes without a window that are still alive.
        foreach ($p in $procs) {
            try { $p.Refresh() } catch { continue }
            if ($p.HasExited) { continue }

            $mem = [int64]0
            try { $mem = $p.WorkingSet64 } catch { }

            try {
                if ($p.MainWindowHandle -ne 0) {
                    Write-Warn ('Не закрылось само: ' + $p.ProcessName + ' (PID ' + $p.Id + ') - закрой вручную.')
                    continue
                }
                Stop-Process -Id $p.Id -Force -ErrorAction Stop
                $freed += $mem
            } catch {
                Write-Warn ('Не удалось закрыть ' + $p.ProcessName + ' (PID ' + $p.Id + ').')
            }
        }
        Write-Ok ('Закрыто: ' + $group.Label)
    }

    Write-Ok ('Примерно освобождено RAM: ' + (Format-Bytes $freed))
    Write-Info 'Majestic Launcher специально не закрывается: он убивает игру через job object.'
}

function Show-BoostMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== ИГРОВОЙ БУСТ ===' -ForegroundColor Cyan
        Write-Host ''

        $status = Get-BoostStatus
        if ($status.Running) {
            Write-Host ('Вотчер приоритета: РАБОТАЕТ (PID ' + $status.Pid + ')') -ForegroundColor Green
        } else {
            Write-Host 'Вотчер приоритета: остановлен' -ForegroundColor Gray
        }

        $game = Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($game) {
            $prio = '?'
            try { $prio = $game.PriorityClass } catch { }
            Write-Host ('GTA5.exe: запущен, приоритет ' + $prio) -ForegroundColor Green
        } else {
            Write-Host 'GTA5.exe: не запущен' -ForegroundColor Gray
        }

        $hw = Get-HardwareInfo
        Write-Host ('RAM свободно: ' + [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1) + ' ГБ из ' + $hw.RamTotalGB + ' ГБ') -ForegroundColor Gray

        Write-Host ''
        Write-Host '  1. Закрыть фоновые программы (браузер, торрент, Qwen, Docker...)'
        Write-Host '  2. Запустить вотчер приоритета GTA5.exe'
        Write-Host '  3. Остановить вотчер'
        Write-Host '  4. Показать топ процессов'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'

        switch ($choice) {
            '1' { Close-BoostProcesses; Pause-Menu }
            '2' { Start-BoostWatcher; Pause-Menu }
            '3' { Stop-BoostWatcher; Pause-Menu }
            '4' {
                $procs = Get-TopProcesses -Count 15 -SortBy RAM
                $procs | Select-Object ProcessName, Id, @{n='RAM_MB';e={[math]::Round($_.WorkingSet64/1MB)}}, CPU | Format-Table -AutoSize | Out-Host
                Pause-Menu
            }
            '0' { return }
            default { }
        }
    }
}

if ($Watch) {
    Initialize-Environment -Quiet
    Invoke-BoostWatcher
    exit 0
}
