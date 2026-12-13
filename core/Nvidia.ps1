#requires -version 5.1
# Majestic Optimizer - optional NVIDIA profile automation via NVIDIA Profile Inspector (NPI).

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function Get-NpiPath {
    $candidates = @(
        (Join-Path $script:RootDir 'tools\nvidiaProfileInspector\nvidiaProfileInspector.exe'),
        (Join-Path $script:RootDir 'tools\nvidiaProfileInspector.exe'),
        (Join-Path $script:RootDir 'nvidiaProfileInspector.exe'),
        (Join-Path $env:ProgramFiles 'nvidiaProfileInspector\nvidiaProfileInspector.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'nvidiaProfileInspector\nvidiaProfileInspector.exe'),
        (Join-Path $env:LOCALAPPDATA 'nvidiaProfileInspector\nvidiaProfileInspector.exe')
    )

    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) { return $path }
    }

    foreach ($dir in @((Join-Path $script:RootDir 'tools'), (Join-Path $env:LOCALAPPDATA 'nvidiaProfileInspector'))) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            $found = Get-ChildItem -LiteralPath $dir -Recurse -Filter 'nvidiaProfileInspector.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { return $found.FullName }
        } catch { }
    }

    $cmd = Get-Command 'nvidiaProfileInspector.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Get-NpiProfilePath {
    param([ValidateSet('Max', 'Default')][string]$Kind = 'Max')
    $name = if ($Kind -eq 'Default') { 'GTA5-Default.nip' } else { 'GTA5-Majestic.nip' }
    return (Join-Path $script:RootDir ('nvidia\' + $name))
}

function Invoke-NpiProcess {
    param(
        [Parameter(Mandatory = $true)][string]$NpiPath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [int]$TimeoutSeconds = 90
    )

    try {
        $proc = Start-Process -FilePath $NpiPath -ArgumentList $Arguments -PassThru -ErrorAction Stop
        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
            Write-Warn ('NPI не завершился за ' + $TimeoutSeconds + ' сек; процесс закрыт.')
            return $null
        }
        return $proc.ExitCode
    } catch {
        Write-Warn ('Не удалось запустить NPI: ' + $_.Exception.Message)
        return $null
    }
}

function Backup-NpiProfiles {
    param([Parameter(Mandatory = $true)][string]$NpiPath)

    try {
        $npiDir = Split-Path -Parent $NpiPath
        $before = @(Get-ChildItem -LiteralPath $npiDir -Filter '*.nip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        $beforeNames = @($before | ForEach-Object { $_.FullName })

        $code = Invoke-NpiProcess -NpiPath $NpiPath -Arguments @('-exportCustomized') -TimeoutSeconds 60
        if ($null -eq $code) { return $null }
        Start-Sleep -Milliseconds 500

        $after = @(Get-ChildItem -LiteralPath $npiDir -Filter '*.nip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
        if ($after.Count -eq 0) { return $null }
        if ($beforeNames -contains $after[0].FullName) { return $null }

        $backupDir = Join-Path $script:DataRoot 'nvidia-backup'
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        $dest = Join-Path $backupDir ('npi-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.nip')
        Copy-Item -LiteralPath $after[0].FullName -Destination $dest -Force

        $state = Get-State
        $state.NvidiaBackupPath = $dest
        Save-State $state
        Write-Info ('Резервная копия профилей NVIDIA: ' + $dest)
        return $dest
    } catch {
        Write-Warn ('Не удалось сделать резервную копию профилей NVIDIA: ' + $_.Exception.Message)
        return $null
    }
}

function Invoke-NpiImport {
    param(
        [ValidateSet('Max', 'Default')][string]$Kind = 'Max'
    )

    $npi = Get-NpiPath
    if (-not $npi) {
        Write-Warn 'NVIDIA Profile Inspector не найден.'
        Write-Info 'Скачай: https://github.com/Orbmu2k/nvidiaProfileInspector/releases'
        Write-Info 'Распакуй в: ' + (Join-Path $script:RootDir 'tools\nvidiaProfileInspector')
        return $false
    }

    $profile = Get-NpiProfilePath -Kind $Kind
    if (-not (Test-Path -LiteralPath $profile)) {
        Write-Warn ('Профиль не найден: ' + $profile)
        return $false
    }

    if ($Kind -eq 'Max') {
        $stateBefore = Get-State
        if (-not $stateBefore.NvidiaProfileApplied -and (-not $stateBefore.NvidiaBackupPath -or -not (Test-Path -LiteralPath $stateBefore.NvidiaBackupPath))) {
            Backup-NpiProfiles -NpiPath $npi | Out-Null
        }
    }

    Write-Info 'Применяю NVIDIA-профиль через NPI...'

    try {
        $argList = @('-silentImport', '-mergeImport', ('"' + $profile + '"'))
        $code = Invoke-NpiProcess -NpiPath $npi -Arguments $argList -TimeoutSeconds 90
        if ($null -eq $code) {
            Write-Warn 'NPI не применил профиль. Проверь настройки вручную.'
            return $false
        }
        if ($code -ne 0) {
            Write-Warn ('NPI вернул код ' + $code + '. Проверь настройки вручную.')
            return $false
        }

        if ($Kind -eq 'Max') {
            $state = Get-State
            $state.NvidiaProfileApplied = $true
            Save-State $state
            Write-Ok 'NVIDIA-профиль GTA5 применён: Power max, Low Latency Ultra, VSync off, High performance.'
            Write-Info 'Если NPI не нашёл профиль "Grand Theft Auto V", открой NPI и выбери его вручную.'
        } else {
            $state = Get-State
            $state.NvidiaProfileApplied = $false
            Save-State $state
            Write-Ok 'NVIDIA-профиль GTA5 возвращён к дефолту.'
        }
        return $true
    } catch {
        Write-Warn ('Не удалось запустить NPI: ' + $_.Exception.Message)
        return $false
    }
}

function Restore-NpiProfile {
    $state = Get-State
    if (-not $state.NvidiaProfileApplied) { return $true }

    $npi = Get-NpiPath
    if (-not $npi) {
        Write-Warn 'NPI не найден: верни настройки NVIDIA вручную (NVIDIA App / Control Panel).'
        return $false
    }

    if ($state.NvidiaBackupPath -and (Test-Path -LiteralPath $state.NvidiaBackupPath)) {
        try {
            $argList = @('-silentImport', '-mergeImport', ('"' + $state.NvidiaBackupPath + '"'))
            $code = Invoke-NpiProcess -NpiPath $npi -Arguments $argList -TimeoutSeconds 90
            if ($null -ne $code -and $code -eq 0) {
                Write-Ok 'Резервная копия профилей NVIDIA импортирована.'
                $state.NvidiaProfileApplied = $false
                Save-State $state
                return $true
            }
        } catch {
            Write-Warn ('Не удалось импортировать резервную копию NPI: ' + $_.Exception.Message)
        }
    }

    return (Invoke-NpiImport -Kind Default)
}

function Show-NvidiaMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== NVIDIA ПРОФИЛЬ (NPI) ===' -ForegroundColor Cyan
        Write-Host ''
        $npi = Get-NpiPath
        $hw = Get-HardwareInfo
        Write-Host ('GPU: ' + $hw.GpuName + ' (' + $hw.GpuVram + ')') -ForegroundColor Gray
        if ($npi) {
            Write-Host ('NPI: ' + $npi) -ForegroundColor Green
        } else {
            Write-Host 'NPI: не найден' -ForegroundColor Yellow
            Write-Host 'Скачай: https://github.com/Orbmu2k/nvidiaProfileInspector/releases' -ForegroundColor Gray
            Write-Host ('Распакуй в: ' + (Join-Path $script:RootDir 'tools\nvidiaProfileInspector')) -ForegroundColor Gray
        }
        Write-Host ''
        Write-Host '  1. Применить профиль GTA5 (Power max, Low Latency Ultra, VSync off)'
        Write-Host '  2. Вернуть профиль GTA5 к дефолту'
        Write-Host '  3. Открыть страницу загрузки NPI'
        Write-Host '  4. Открыть папку NPI'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' { Invoke-NpiImport -Kind Max; Pause-Menu }
            '2' { Invoke-NpiImport -Kind Default; Pause-Menu }
            '3' { Start-Process 'https://github.com/Orbmu2k/nvidiaProfileInspector/releases' }
            '4' {
                if ($npi) { Start-Process explorer.exe -ArgumentList ('/select,"' + $npi + '"') }
                else { Write-Warn 'NPI не найден.'; Pause-Menu }
            }
            '0' { return }
            default { }
        }
    }
}
