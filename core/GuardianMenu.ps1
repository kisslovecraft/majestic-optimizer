#requires -version 5.1
# Majestic Optimizer Guardian - install/status/restore menu.

$ErrorActionPreference = 'Continue'

. (Join-Path $PSScriptRoot 'Common.ps1')
Initialize-Environment -Quiet

if (-not (Test-Admin)) {
    Write-Err 'Нужны права администратора. Запусти Guardian.bat (он запросит UAC).'
    Read-Host 'Нажми Enter' | Out-Null
    exit 1
}

$taskName = 'MajesticOptimizerGuardian'
$guardianData = Join-Path $script:RootDir 'data\guardian'
$guardianScript = Join-Path $script:RootDir 'core\Guardian.ps1'

function Get-GuardianTask {
    try { return Get-ScheduledTask -TaskName $taskName -ErrorAction Stop } catch { return $null }
}

function Get-GuardianState {
    $p = Join-Path $guardianData 'backups\state.json'
    if (-not (Test-Path -LiteralPath $p)) { return $null }
    try { return Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $null }
}

function Invoke-GuardianChildRestore {
    if (-not (Test-Path -LiteralPath $guardianScript)) { return }
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-WindowStyle', 'Hidden',
            '-File', ('"' + $guardianScript + '"'),
            '-Restore'
        ) -WindowStyle Hidden -Wait -ErrorAction Stop | Out-Null
    } catch {
        Write-Warn ('Не удалось запустить Guardian -Restore: ' + $_.Exception.Message)
    }
}

function Install-Guardian {
    $existing = Get-GuardianTask
    if ($existing) {
        try { Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue } catch { }
        try { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue } catch { }
    }

    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $guardianScript + '"'

    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg -WorkingDirectory $script:RootDir
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries `
        -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Days 3650) `
        -MultipleInstances IgnoreNew `
        -Hidden

    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings -Force `
        -Description 'Majestic Optimizer Guardian: applies a temporary game session on GTA5 launch and restores on exit.' | Out-Null

    Start-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    Write-Ok 'Автопилот установлен: задача MajesticOptimizerGuardian запущена скрытно.'
    Write-Info 'Он сам применит сессию при запуске Majestic и вернёт всё после выхода из GTA5.'
}

function Uninstall-Guardian {
    if (-not (Get-GuardianTask)) {
        Write-Info 'Автопилот не установлен.'
        return
    }

    try { Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue } catch { }
    Invoke-GuardianChildRestore
    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction Stop
        Write-Ok 'Автопилот удалён, изменения возвращены.'
    } catch {
        Write-Warn ('Не удалось удалить задачу: ' + $_.Exception.Message)
    }
}

function Show-GuardianStatus {
    Write-Host ''
    $task = Get-GuardianTask
    if ($task) {
        Write-Host ('Задача: ' + $task.TaskName + ' — ' + $task.State) -ForegroundColor Green
        try {
            $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction Stop
            Write-Host ('Последний запуск: ' + $info.LastRunTime + ', код: ' + $info.LastTaskResult) -ForegroundColor Gray
            Write-Host ('Следующий запуск: ' + $info.NextRunTime) -ForegroundColor Gray
        } catch { }
    } else {
        Write-Host 'Задача: не установлена' -ForegroundColor Yellow
    }

    $procs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'Guardian\.ps1' })
    Write-Host ('Процессов Guardian: ' + $procs.Count) -ForegroundColor Gray

    $state = Get-GuardianState
    if ($state -and $state.GuardianSessionActive) {
        Write-Host 'Сессия: АКТИВНА (оптимизация применена)' -ForegroundColor Yellow
    } else {
        Write-Host 'Сессия: не активна' -ForegroundColor Green
    }
    Write-Host ''
}

while ($true) {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  MAJESTIC GUARDIAN - АВТОПИЛОТ' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host 'Скрытно следит за GTA5: запуск -> сессия, выход -> откат.' -ForegroundColor Gray
    Write-Host ''
    Show-GuardianStatus
    Write-Host '  1. Включить автопилот (задача при входе в Windows)'
    Write-Host '  2. Выключить автопилот и вернуть всё'
    Write-Host '  3. Вернуть всё сейчас (если сессия зависла)'
    Write-Host '  4. Обновить статус'
    Write-Host '  0. Выход'
    Write-Host ''
    $choice = Read-Host 'Выбор'
    switch ($choice) {
        '1' { Install-Guardian; Pause-Menu }
        '2' { Uninstall-Guardian; Pause-Menu }
        '3' { Invoke-GuardianChildRestore; Write-Ok 'Команда восстановления выполнена.'; Pause-Menu }
        '4' { }
        '0' { exit 0 }
        default { }
    }
}
