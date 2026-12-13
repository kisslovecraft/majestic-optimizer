#requires -version 5.1
# Majestic Optimizer - full rollback.

param([switch]$Run)

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}
if (-not (Get-Command Restore-NpiProfile -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Nvidia.ps1')
}

function Get-RestoreSummary {
    $journal = Get-RegistryJournal
    $state = Get-State

    return [pscustomobject]@{
        RegistryItems      = @($journal.Items).Count
        Services           = @($state.Services).Count
        DefenderExclusions = @($state.DefenderExclusions).Count
        DebloatTasks       = @($state.DebloatTasks).Count
        GtaBackup          = $state.GtaOriginalBackup
        MajesticJsonBackup = $state.MajesticJsonBackup
        OriginalPower      = $state.OriginalPowerScheme
        CreatedPower       = $state.CreatedPowerScheme
        VbsChanged         = ($null -ne $state.BcdHypervisorLaunchType -or [bool]$state.BcdHypervisorWasPresent)
        DefenderChanged    = ($null -ne $state.DefenderRealtimeWasEnabled)
        NvidiaChanged      = [bool]$state.NvidiaProfileApplied
    }
}

function Restore-RegistryJournal {
    $journal = Get-RegistryJournal
    $items = @($journal.Items)
    if ($items.Count -eq 0) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    $failed = 0
    for ($i = $items.Count - 1; $i -ge 0; $i--) {
        $item = $items[$i]
        if (-not $item.Path -or -not $item.Name) { continue }
        if (-not (Test-Path -LiteralPath $item.Path)) { continue }

        try {
            if ($item.Existed) {
                $kind = [Microsoft.Win32.RegistryValueKind]$item.Kind
                $value = $item.Value
                switch ($kind.ToString()) {
                    'DWord'       { $value = ConvertTo-UInt32 $value }
                    'QWord'       { $value = [uint64]$value }
                    'MultiString' { $value = @($value) }
                    'Binary'      { $value = [byte[]]$value }
                    'String'      { $value = [string]$value }
                    'ExpandString' { $value = [string]$value }
                }
                New-ItemProperty -LiteralPath $item.Path -Name $item.Name -Value $value -PropertyType $kind -Force -ErrorAction Stop | Out-Null
            } else {
                Remove-ItemProperty -LiteralPath $item.Path -Name $item.Name -Force -ErrorAction SilentlyContinue
            }
        } catch {
            $failed++
            Write-Warn ('Не восстановлено: ' + $item.Path + '\' + $item.Name + ' - ' + $_.Exception.Message)
        }
    }

    return [pscustomobject]@{ Ok = ($failed -eq 0); Failed = $failed }
}

function Restore-Services {
    $state = Get-State
    $list = @($state.Services)
    if ($list.Count -eq 0) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    $failed = 0
    foreach ($s in $list) {
        try {
            $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $s.Name + "'") -ErrorAction SilentlyContinue
            if (-not $svc) { continue }

            $startType = 'Manual'
            switch ([string]$s.StartMode) {
                'Auto'     { $startType = 'Automatic' }
                'Manual'   { $startType = 'Manual' }
                'Disabled' { $startType = 'Disabled' }
            }

            Set-Service -Name $s.Name -StartupType $startType -ErrorAction Stop | Out-Null
            if ($s.State -eq 'Running') {
                Start-Service -Name $s.Name -ErrorAction SilentlyContinue
            } else {
                Stop-Service -Name $s.Name -Force -ErrorAction SilentlyContinue
            }
            Write-Ok ('Служба восстановлена: ' + $s.Name + ' -> ' + $startType)
        } catch {
            $failed++
            Write-Warn ('Не удалось восстановить службу ' + $s.Name + ': ' + $_.Exception.Message)
        }
    }

    return [pscustomobject]@{ Ok = ($failed -eq 0); Failed = $failed }
}

function Restore-DefenderExclusions {
    $state = Get-State
    $list = @($state.DefenderExclusions)
    if ($list.Count -eq 0) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    $failed = 0
    foreach ($path in $list) {
        try {
            Remove-MpPreference -ExclusionPath $path -ErrorAction Stop
            Write-Ok ('Исключение Defender удалено: ' + $path)
        } catch {
            $failed++
            Write-Warn ('Не удалось удалить исключение ' + $path + ': ' + $_.Exception.Message)
        }
    }

    return [pscustomobject]@{ Ok = ($failed -eq 0); Failed = $failed }
}

function Restore-PowerScheme {
    $state = Get-State
    if (-not $state.OriginalPowerScheme) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    try {
        powercfg /setactive $state.OriginalPowerScheme 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'powercfg /setactive вернул ошибку' }
        Write-Ok ('Схема питания восстановлена: ' + $state.OriginalPowerScheme)

        if ($state.CreatedPowerScheme -and $state.CreatedPowerScheme -ne $state.OriginalPowerScheme) {
            powercfg /delete $state.CreatedPowerScheme 2>$null | Out-Null
        }
        return [pscustomobject]@{ Ok = $true; Failed = 0 }
    } catch {
        Write-Warn ('Не удалось восстановить схему питания: ' + $_.Exception.Message)
        return [pscustomobject]@{ Ok = $false; Failed = 1 }
    }
}

function Restore-GtaSettings {
    $state = Get-State
    if (-not $state.GtaOriginalBackup) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    if (Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue) {
        Write-Warn 'GTA V запущена: настройки settings.xml сейчас не восстанавливаются.'
        return [pscustomobject]@{ Ok = $false; Failed = 1 }
    }

    $manifestPath = Join-Path $state.GtaOriginalBackup 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Write-Warn 'Резервная копия настроек GTA не найдена.'
        return [pscustomobject]@{ Ok = $false; Failed = 1 }
    }

    $failed = 0
    try {
        $manifestRaw = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $manifest = @($manifestRaw | ForEach-Object { $_ })
        foreach ($item in $manifest) {
            if (-not $item.Source -or -not $item.Backup) { continue }
            if (-not (Test-Path -LiteralPath $item.Backup)) {
                $failed++
                Write-Warn ('Нет файла резервной копии: ' + $item.Backup)
                continue
            }
            try {
                $parent = Split-Path -Parent $item.Source
                if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
                Copy-Item -LiteralPath $item.Backup -Destination $item.Source -Force -ErrorAction Stop
                Write-Ok ('Настройки GTA восстановлены: ' + $item.Source)
            } catch {
                $failed++
                Write-Warn ('Не удалось восстановить ' + $item.Source + ': ' + $_.Exception.Message)
            }
        }
    } catch {
        $failed++
        Write-Warn ('Ошибка чтения manifest.json: ' + $_.Exception.Message)
    }

    return [pscustomobject]@{ Ok = ($failed -eq 0); Failed = $failed }
}

function Restore-DebloatTasks {
    $state = Get-State
    $list = @($state.DebloatTasks)
    if ($list.Count -eq 0) { return [pscustomobject]@{ Ok = $true; Failed = 0 } }

    $failed = 0
    foreach ($t in $list) {
        try {
            $task = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
            if (-not $task) { continue }
            if ([string]$t.State -ne 'Disabled') {
                Enable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop | Out-Null
                Write-Ok ('Задача включена: ' + $t.Path + $t.Name)
            }
        } catch {
            $failed++
            Write-Warn ('Не удалось включить задачу ' + $t.Path + $t.Name + ': ' + $_.Exception.Message)
        }
    }

    return [pscustomobject]@{ Ok = ($failed -eq 0); Failed = $failed }
}

function Restore-MajesticJson {
    $state = Get-State
    if (-not $state.MajesticJsonBackup -or -not $state.MajesticJsonTarget) {
        return [pscustomobject]@{ Ok = $true; Failed = 0 }
    }

    try {
        if (-not (Test-Path -LiteralPath $state.MajesticJsonBackup)) {
            throw ('нет файла ' + $state.MajesticJsonBackup)
        }
        $parent = Split-Path -Parent $state.MajesticJsonTarget
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $state.MajesticJsonBackup -Destination $state.MajesticJsonTarget -Force -ErrorAction Stop
        Write-Ok ('majestic.json восстановлен: ' + $state.MajesticJsonTarget)
        return [pscustomobject]@{ Ok = $true; Failed = 0 }
    } catch {
        Write-Warn ('Не удалось восстановить majestic.json: ' + $_.Exception.Message)
        return [pscustomobject]@{ Ok = $false; Failed = 1 }
    }
}

function Stop-BoostFromRestore {
    $pidPath = Join-Path $script:DataRoot 'boost.pid'
    if (-not (Test-Path -LiteralPath $pidPath)) { return }
    try {
        $procId = [int](Get-Content -LiteralPath $pidPath -Raw).Trim()
        Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
        Write-Info 'Вотчер приоритета остановлен.'
    } catch { }
}

function Invoke-Restore {
    param(
        [switch]$NoConfirm,
        [switch]$Silent
    )

    $summary = Get-RestoreSummary
    $total = $summary.RegistryItems + $summary.Services + $summary.DefenderExclusions + $summary.DebloatTasks
    if ($summary.GtaBackup) { $total++ }
    if ($summary.MajesticJsonBackup) { $total++ }
    if ($summary.OriginalPower) { $total++ }
    if ($summary.VbsChanged) { $total++ }
    if ($summary.DefenderChanged) { $total++ }
    if ($summary.NvidiaChanged) { $total++ }

    if ($total -eq 0) {
        $stateNow = Get-State
        if ($stateNow.GuardianSessionActive -or $stateNow.SessionActive) {
            try { Remove-Item -LiteralPath $script:StatePath -Force -ErrorAction SilentlyContinue } catch { }
            Write-Info 'Сессия закрыта: активных изменений для отката нет.'
        } else {
            Write-Info 'Нечего восстанавливать: активных изменений нет.'
        }
        return
    }

    Write-Host ''
    Write-Host '=== БУДЕТ ВОЗВРАЩЕНО ===' -ForegroundColor Cyan
    Write-Host ('  Изменений реестра : ' + $summary.RegistryItems)
    Write-Host ('  Служб             : ' + $summary.Services)
    Write-Host ('  Исключений Defender: ' + $summary.DefenderExclusions)
    Write-Host ('  Задач телеметрии  : ' + $summary.DebloatTasks)
    Write-Host ('  Настройки GTA     : ' + $(if ($summary.GtaBackup) { 'да' } else { 'нет' }))
    Write-Host ('  majestic.json     : ' + $(if ($summary.MajesticJsonBackup) { 'да' } else { 'нет' }))
    Write-Host ('  Схема питания     : ' + $(if ($summary.OriginalPower) { 'да' } else { 'нет' }))
    Write-Host ('  VBS / Hyper-V     : ' + $(if ($summary.VbsChanged) { 'да' } else { 'нет' }))
    Write-Host ('  Defender real-time: ' + $(if ($summary.DefenderChanged) { 'да' } else { 'нет' }))
    Write-Host ('  NVIDIA профиль    : ' + $(if ($summary.NvidiaChanged) { 'да' } else { 'нет' }))
    Write-Host ''
    Write-Host 'Кэш и логи, удалённые очисткой, не восстанавливаются.' -ForegroundColor Gray
    Write-Host ''

    if (-not $NoConfirm) {
        if (-not (Confirm-Action 'Восстановить всё?')) {
            Write-Info 'Отмена.'
            return
        }
    }

    $gameRunning = $false
    $gtaSkipped = $false
    $needsGtaRestore = [bool]$summary.GtaBackup
    if ($needsGtaRestore -and (Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue)) {
        $gameRunning = $true
        Write-Warn 'GTA V запущена. Настройки settings.xml не будут восстановлены, пока игра работает.'
        if (-not $Silent) {
            if (-not (Confirm-Action 'Продолжить без восстановления настроек GTA?')) {
                return
            }
        }
    }

    Stop-BoostFromRestore

    $failed = 0
    Write-Step 'Реестр'
    $r = Restore-RegistryJournal
    if (-not $r.Ok) { $failed += $r.Failed }
    if ($r.Ok) { Write-Ok 'Реестр восстановлен.' }

    Write-Step 'Службы'
    $r = Restore-Services
    if (-not $r.Ok) { $failed += $r.Failed }

    Write-Step 'Задачи телеметрии'
    $r = Restore-DebloatTasks
    if (-not $r.Ok) { $failed += $r.Failed }

    Write-Step 'Defender'
    $r = Restore-DefenderExclusions
    if (-not $r.Ok) { $failed += $r.Failed }

    Write-Step 'Defender real-time'
    if (-not (Restore-DefenderRealtime)) { $failed++ }

    Write-Step 'Питание'
    $r = Restore-PowerScheme
    if (-not $r.Ok) { $failed += $r.Failed }

    Write-Step 'VBS / Hyper-V'
    if (-not (Restore-VbsSettings)) { $failed++ }

    Write-Step 'NVIDIA профиль'
    if (-not (Restore-NpiProfile)) { $failed++ }

    if ($needsGtaRestore) {
        if (-not $gameRunning) {
            Write-Step 'Настройки GTA V'
            $r = Restore-GtaSettings
            if (-not $r.Ok) { $failed += $r.Failed }
        } else {
            Write-Warn 'Настройки GTA пропущены: игра запущена.'
            $gtaSkipped = $true
            $failed++
        }
    }

    Write-Step 'majestic.json'
    $r = Restore-MajesticJson
    if (-not $r.Ok) { $failed += $r.Failed }

    Write-Host ''
    if ($failed -eq 0) {
        Write-Ok 'Всё восстановлено. Если менял HAGS/Memory Integrity - перезагрузись.'
        try {
            $archive = Join-Path $script:BackupDir ('restored-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            New-Item -ItemType Directory -Path $archive -Force | Out-Null
            if (Test-Path -LiteralPath $script:JournalPath) { Move-Item -LiteralPath $script:JournalPath -Destination $archive -Force }
            if (Test-Path -LiteralPath $script:StatePath)   { Move-Item -LiteralPath $script:StatePath -Destination $archive -Force }
            Set-Content -LiteralPath (Join-Path $archive 'restore-report.txt') -Value ('Восстановление выполнено ' + (Get-Date -Format 'dd.MM.yyyy HH:mm')) -Encoding UTF8
        } catch { }
    } else {
        Write-Warn ('Не удалось восстановить часть изменений (' + $failed + '). Журнал сохранён - запусти Restore ещё раз.')
        if ($gtaSkipped) {
            Write-Warn 'Закрой GTA V и запусти Restore.bat ещё раз, чтобы вернуть settings.xml.'
        }
        Write-Info ('Журнал: ' + $script:JournalPath)
    }
}

if ($Run) {
    Initialize-Environment
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host '  MAJESTIC OPTIMIZER - ВОССТАНОВЛЕНИЕ' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Invoke-Restore
    Write-Host ''
    Read-Host 'Нажми Enter, чтобы закрыть' | Out-Null
}
