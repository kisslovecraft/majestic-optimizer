#requires -version 5.1
# Majestic Optimizer - selective restore and change report.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Show-SelectiveRestore {
    while ($true) {
        Clear-Host
        Write-Host '=== ТОЧЕЧНЫЙ ОТКАТ ===' -ForegroundColor Cyan
        Write-Host 'Можно вернуть только часть изменений.' -ForegroundColor Gray
        Write-Host ''
        Write-Host '  1. Только настройки GTA V'
        Write-Host '  2. Только NVIDIA-профиль (NPI)'
        Write-Host '  3. Только службы'
        Write-Host '  4. Только схему питания'
        Write-Host '  5. Только исключения Defender'
        Write-Host '  6. Только задачи телеметрии (main)'
        Write-Host '  7. Отчёт изменений (старое → новое)'
        Write-Host '  8. Вернуть всё'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'

        switch ($choice) {
            '1' {
                $r = Restore-GtaSettings
                if ($r.Ok) { Write-Ok 'Настройки GTA восстановлены.' } else { Write-Warn 'Часть настроек GTA не восстановлена.' }
                Pause-Menu
            }
            '2' {
                if (Restore-NpiProfile) { Write-Ok 'NVIDIA-профиль восстановлен.' } else { Write-Warn 'NPI-профиль не восстановлен (нет NPI/бэкапа).' }
                Pause-Menu
            }
            '3' {
                $r = Restore-Services
                if ($r.Ok) { Write-Ok 'Службы восстановлены.' } else { Write-Warn ('Не восстановлено служб: ' + $r.Failed) }
                Pause-Menu
            }
            '4' {
                $r = Restore-PowerScheme
                if ($r.Ok) { Write-Ok 'Схема питания восстановлена.' } else { Write-Warn 'Схему питания восстановить не удалось.' }
                Pause-Menu
            }
            '5' {
                $r = Restore-DefenderExclusions
                if ($r.Ok) { Write-Ok 'Исключения Defender удалены.' } else { Write-Warn ('Не удалено исключений: ' + $r.Failed) }
                Pause-Menu
            }
            '6' {
                $r = Restore-DebloatTasks
                if ($r.Ok) { Write-Ok 'Задачи восстановлены (если были в main-журнале).' } else { Write-Warn ('Не восстановлено задач: ' + $r.Failed) }
                Write-Info 'Задачи отдельного WindowsDebloat откатываются через WindowsDebloatRestore.bat.'
                Pause-Menu
            }
            '7' { Show-ChangeReport }
            '8' {
                if (Confirm-Action 'Вернуть ВСЁ через основной Restore?') {
                    Invoke-Restore -NoConfirm
                    Pause-Menu
                }
            }
            '0' { return }
            default { }
        }
    }
}
