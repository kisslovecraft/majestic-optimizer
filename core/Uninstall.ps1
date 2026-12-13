#requires -version 5.1
# Majestic Optimizer - cleanup/uninstall helper.

$ErrorActionPreference = 'Continue'

. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Detect.ps1')
. (Join-Path $PSScriptRoot 'Tweaks.ps1')
. (Join-Path $PSScriptRoot 'Game.ps1')
. (Join-Path $PSScriptRoot 'Nvidia.ps1')
. (Join-Path $PSScriptRoot 'Restore.ps1')
. (Join-Path $PSScriptRoot 'GuardianConfig.ps1')
. (Join-Path $PSScriptRoot 'History.ps1')

Initialize-Environment

if (-not (Test-Admin)) {
    Write-Err 'Нужны права администратора.'
    Read-Host 'Нажми Enter' | Out-Null
    exit 1
}

if ((Get-Process -Name 'GTA5' -ErrorAction SilentlyContinue) -or
    (Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue)) {
    Write-Err 'Закрой GTA V и Majestic Launcher перед удалением.'
    Read-Host 'Нажми Enter' | Out-Null
    exit 1
}

Clear-Host
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host '  MAJESTIC OPTIMIZER - УДАЛЕНИЕ' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host ''
Write-Host 'Будет сделано:' -ForegroundColor Yellow
Write-Host '  - остановлен и удалён Majestic Guardian;'
Write-Host '  - возвращены main-изменения;'
Write-Host '  - возвращён debloat;'
Write-Host '  - по желанию удалена папка data.'
Write-Host ''
Write-Host 'Папку с программой нужно будет удалить вручную.' -ForegroundColor Gray
Write-Host ''
if (-not (Confirm-Action 'Продолжить?')) {
    Write-Info 'Отмена.'
    Read-Host 'Нажми Enter' | Out-Null
    exit 0
}

# Guardian
$taskName = 'MajesticOptimizerGuardian'
try {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($task) {
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-Ok 'Задача Guardian удалена.'
    }
} catch { }

try {
    $guardianProcs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^powershell' -and $_.CommandLine -match 'Guardian\.ps1' })
    foreach ($p in $guardianProcs) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
} catch { }

$guardianScript = Join-Path $PSScriptRoot 'Guardian.ps1'
if (Test-Path -LiteralPath $guardianScript) {
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
            '-File', ('"' + $guardianScript + '"'), '-Restore'
        ) -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue | Out-Null
        $guardianState = Join-Path $script:RootDir 'data\guardian\backups\state.json'
        if (Test-Path -LiteralPath $guardianState) {
            Write-Warn 'Guardian-откат выполнен не полностью. Запусти GuardianRestore.bat ещё раз.'
        } else {
            Write-Ok 'Guardian-изменения возвращены.'
        }
    } catch {
        Write-Warn 'Не удалось запустить откат Guardian.'
    }
}

# Main restore
Invoke-Restore -NoConfirm -Silent
if (Test-Path -LiteralPath $script:StatePath) {
    Write-Warn 'Main-откат выполнен не полностью. Закрой игры и запусти Restore.bat ещё раз.'
} else {
    Write-Ok 'Main-изменения возвращены.'
}

# Debloat restore
$debloatScript = Join-Path $PSScriptRoot 'WindowsDebloat.ps1'
if (Test-Path -LiteralPath $debloatScript) {
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
            '-File', ('"' + $debloatScript + '"'), '-Restore', '-Silent'
        ) -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue | Out-Null
        $debloatState = Join-Path $script:RootDir 'data\debloat\backups\state.json'
        if (Test-Path -LiteralPath $debloatState) {
            Write-Warn 'Debloat-откат выполнен не полностью. Запусти WindowsDebloatRestore.bat ещё раз.'
        } else {
            Write-Ok 'Debloat-изменения возвращены.'
        }
    } catch {
        Write-Warn 'Не удалось запустить откат debloat.'
    }
}

# Data
$restoreIncomplete = (Test-Path -LiteralPath $script:StatePath) -or
    (Test-Path -LiteralPath (Join-Path $script:RootDir 'data\guardian\backups\state.json')) -or
    (Test-Path -LiteralPath (Join-Path $script:RootDir 'data\debloat\backups\state.json'))

if (Test-Path -LiteralPath $script:DataRoot) {
    if ($restoreIncomplete) {
        Write-Warn 'Папка data не удалена: остались незавершённые откаты и бэкапы.'
    } elseif (Confirm-Action 'Удалить папку data (бэкапы/логи)?') {
        try {
            Remove-Item -LiteralPath $script:DataRoot -Recurse -Force -ErrorAction Stop
            Write-Ok 'Папка data удалена.'
        } catch {
            Write-Warn ('Не удалось удалить data: ' + $_.Exception.Message)
        }
    }
}

Write-Host ''
Write-Ok 'Готово. Удали папку MajesticOptimizer вручную.'
Read-Host 'Нажми Enter' | Out-Null
