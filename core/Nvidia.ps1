#requires -version 5.1
# Majestic Optimizer - optional NVIDIA profile automation via NVIDIA Profile Inspector (NPI).

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

# Pinned official NPI release. The ZIP is downloaded only from GitHub and its
# SHA256 is verified before anything is extracted or executed.
$script:NpiReleaseVersion = '3.0.2.1'
$script:NpiZipUrl         = 'https://github.com/Orbmu2k/nvidiaProfileInspector/releases/download/v3.0.2.1/nvidiaProfileInspector.zip'
$script:NpiZipSha256      = '88DCF3514111E8DE630688467C03C36D8C2A8AD9EBC8073F27C069F82B75BB40'
$script:NpiZipSize        = 433354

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

function Test-NpiNetFramework {
    # NVIDIA Profile Inspector 3.x requires .NET Framework 4.8 (release 528040+).
    $release = Get-RegValue -Path 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name 'Release'
    if (-not $release) { return $false }
    try { return ([int]$release -ge 528040) } catch { return $false }
}

function Test-NvidiaGpuPresent {
    try {
        if (Get-Command Get-NvidiaInfo -ErrorAction SilentlyContinue) {
            if (Get-NvidiaInfo) { return $true }
        }
    } catch { }
    try {
        $gpu = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'NVIDIA' } |
            Select-Object -First 1
        if ($gpu) { return $true }
    } catch { }
    return $false
}

function Install-NpiAutomatically {
    <#
        Downloads the pinned official NVIDIA Profile Inspector release from
        GitHub, verifies its SHA256, and installs it into
        tools\nvidiaProfileInspector. No NPI binary is bundled with the tool.
    #>
    $existing = Get-NpiPath
    if ($existing) { return $existing }

    if (-not (Test-NvidiaGpuPresent)) {
        Write-Warn 'NVIDIA GPU/драйвер не найден: профиль NVIDIA не нужен.'
        return $null
    }

    if (-not (Test-NpiNetFramework)) {
        Write-Warn 'Для NPI нужен .NET Framework 4.8. Установи его и повтори.'
        Write-Info 'https://dotnet.microsoft.com/download/dotnet-framework/net48'
        return $null
    }

    $tempDir = Join-Path ([IO.Path]::GetTempPath()) ('mo-npi-' + [guid]::NewGuid().ToString('N'))
    $zip = Join-Path $tempDir 'nvidiaProfileInspector.zip'
    $extractDir = Join-Path $tempDir 'extract'

    try {
        New-Item -ItemType Directory -Path $tempDir -Force -ErrorAction Stop | Out-Null
        Write-Info ('Скачиваю NVIDIA Profile Inspector ' + $script:NpiReleaseVersion + ' с GitHub (~0,4 МБ)...')

        $oldProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            } catch { }
            Invoke-WebRequest -Uri $script:NpiZipUrl -OutFile $zip -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop
        } finally {
            $ProgressPreference = $oldProgress
        }

        if (-not (Test-Path -LiteralPath $zip)) { throw 'архив не скачался' }
        $size = (Get-Item -LiteralPath $zip).Length
        if ($size -ne $script:NpiZipSize) {
            throw ('неверный размер архива: ' + $size + ' вместо ' + $script:NpiZipSize)
        }

        $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
        if ($hash -ne $script:NpiZipSha256) {
            throw ('SHA256 не совпал: ' + $hash)
        }

        Expand-Archive -LiteralPath $zip -DestinationPath $extractDir -Force -ErrorAction Stop
        $srcExe = Get-ChildItem -LiteralPath $extractDir -Recurse -Filter 'nvidiaProfileInspector.exe' -File -ErrorAction Stop |
            Select-Object -First 1
        if (-not $srcExe) { throw 'в архиве нет nvidiaProfileInspector.exe' }

        $fileVersion = $srcExe.VersionInfo.FileVersion
        if ($fileVersion -and ($fileVersion -notlike ($script:NpiReleaseVersion + '*'))) {
            throw ('неожиданная версия NPI: ' + $fileVersion)
        }

        $target = Join-Path $script:RootDir 'tools\nvidiaProfileInspector'
        New-Item -ItemType Directory -Path $target -Force -ErrorAction Stop | Out-Null
        Get-ChildItem -LiteralPath $srcExe.DirectoryName -File -ErrorAction Stop |
            Where-Object { $_.Extension -ne '.pdb' } |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Force -ErrorAction Stop }

        $exe = Join-Path $target 'nvidiaProfileInspector.exe'
        if (-not (Test-Path -LiteralPath $exe)) { throw 'не удалось скопировать NPI' }
        try { Unblock-File -LiteralPath $exe -ErrorAction SilentlyContinue } catch { }

        Write-Ok ('NVIDIA Profile Inspector ' + $script:NpiReleaseVersion + ' установлен: ' + $target)
        Write-Info 'SHA256 архива проверен. NPI взят с официального GitHub-релиза.'
        return $exe
    } catch {
        Write-Warn ('Не удалось установить NPI автоматически: ' + $_.Exception.Message)
        Write-Info 'Скачай вручную: https://github.com/Orbmu2k/nvidiaProfileInspector/releases'
        Write-Info ('Распакуй в: ' + (Join-Path $script:RootDir 'tools\nvidiaProfileInspector'))
        return $null
    } finally {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-AndApplyNpi {
    $npi = Install-NpiAutomatically
    if (-not $npi) { return $false }
    return (Invoke-NpiImport -Kind Max)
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

    if (-not (Test-Admin)) {
        Write-Warn 'NPI требует права администратора. Запусти Start.bat от администратора.'
        return $false
    }

    $npi = Get-NpiPath
    if (-not $npi) {
        Write-Warn 'NVIDIA Profile Inspector не найден.'
        Write-Info 'Установи автоматически: Start.bat -> 8 -> 13 -> 1.'
        Write-Info 'Или скачай: https://github.com/Orbmu2k/nvidiaProfileInspector/releases'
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
        Write-Info 'NPI не найден: пробую скачать его для отката профиля...'
        $npi = Install-NpiAutomatically
    }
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
            Write-Host 'NPI: не найден (пункт 1 скачает автоматически, ~0,4 МБ)' -ForegroundColor Yellow
            Write-Host 'Вручную: https://github.com/Orbmu2k/nvidiaProfileInspector/releases' -ForegroundColor Gray
        }
        Write-Host ''
        Write-Host '  1. Установить NPI автоматически (GitHub) и применить профиль'
        Write-Host '  2. Применить профиль GTA5 (Power max, Low Latency Ultra, VSync off)'
        Write-Host '  3. Вернуть профиль GTA5 к дефолту'
        Write-Host '  4. Открыть страницу загрузки NPI'
        Write-Host '  5. Открыть папку NPI'
        Write-Host '  0. Назад'
        Write-Host ''
        $choice = Read-Host 'Выбор'
        switch ($choice) {
            '1' {
                $installed = Install-NpiAutomatically
                if ($installed) { Invoke-NpiImport -Kind Max | Out-Null }
                Pause-Menu
            }
            '2' { Invoke-NpiImport -Kind Max; Pause-Menu }
            '3' { Invoke-NpiImport -Kind Default; Pause-Menu }
            '4' { Start-Process 'https://github.com/Orbmu2k/nvidiaProfileInspector/releases' }
            '5' {
                if ($npi) { Start-Process explorer.exe -ArgumentList ('/select,"' + $npi + '"') }
                else { Write-Warn 'NPI не найден.'; Pause-Menu }
            }
            '0' { return }
            default { }
        }
    }
}
