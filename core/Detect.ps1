#requires -version 5.1
# Majestic Optimizer - hardware / Majestic / GTA detection.

$ErrorActionPreference = 'Continue'

function Get-NvidiaSmiPath {
    $cmd = Get-Command 'nvidia-smi.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
    if (Test-Path -LiteralPath $fallback) { return $fallback }
    return $null
}

function Get-NvidiaInfo {
    $smi = Get-NvidiaSmiPath
    if (-not $smi) { return $null }

    try {
        $out = & $smi '--query-gpu=name,driver_version,memory.total,temperature.gpu,utilization.gpu,clocks.current.graphics' '--format=csv,noheader,nounits' 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $out) { return $null }
        $line = @($out)[0]
        $parts = ([string]$line).Split(',') | ForEach-Object { $_.Trim() }
        if ($parts.Count -lt 6) { return $null }
        return [pscustomobject]@{
            Name          = $parts[0]
            DriverVersion = $parts[1]
            MemoryTotalMB = $parts[2]
            TemperatureC  = $parts[3]
            Utilization   = $parts[4]
            ClockMHz      = $parts[5]
        }
    } catch {
        return $null
    }
}

function Get-HardwareInfo {
    $cpu = $null
    try { $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1 } catch { }

    $gpu = $null
    try {
        $gpu = Get-CimInstance Win32_VideoController -ErrorAction Stop |
            Where-Object { $_.Name -notmatch 'Basic Display|Remote|Virtual|Parsec|SwiftShader' } |
            Sort-Object AdapterRAM -Descending |
            Select-Object -First 1
    } catch { }

    $nvidia = Get-NvidiaInfo
    $gpuName = if ($gpu) { $gpu.Name } elseif ($nvidia) { $nvidia.Name } else { 'не найдена' }
    $vramText = 'н/д'
    if ($nvidia -and $nvidia.MemoryTotalMB -match '^\d+$') {
        $vramText = ('{0:N0} ГБ' -f ([double]$nvidia.MemoryTotalMB / 1024))
    } elseif ($gpu -and $gpu.AdapterRAM -gt 0) {
        $vramText = ('{0:N0} ГБ' -f ([double]$gpu.AdapterRAM / 1GB))
    }

    $ramModules = @()
    try { $ramModules = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop) } catch { }
    $ramTotal = 0
    $ramSpeed = 0
    $ramConfigured = 0
    $channels = 0
    if ($ramModules.Count -gt 0) {
        $ramTotal = [math]::Round((($ramModules | Measure-Object -Property Capacity -Sum).Sum) / 1GB, 1)
        $ramSpeed = ($ramModules | Measure-Object -Property Speed -Maximum).Maximum
        $ramConfigured = ($ramModules | Measure-Object -Property ConfiguredClockSpeed -Maximum).Maximum
        $labels = @($ramModules | Where-Object { $_.BankLabel } | Select-Object -ExpandProperty BankLabel -Unique)
        if ($labels.Count -eq 0) {
            $labels = @($ramModules | Where-Object { $_.DeviceLocator } | Select-Object -ExpandProperty DeviceLocator -Unique)
        }
        $channels = $labels.Count
        if ($channels -lt 1) { $channels = 1 }
    }

    $diskName = 'не найден'
    $diskFree = 0
    try {
        $sysLetter = $env:SystemDrive.TrimEnd(':')
        $vol = Get-Volume -DriveLetter $sysLetter -ErrorAction Stop
        $diskFree = [math]::Round($vol.SizeRemaining / 1GB, 1)
        $pd = Get-PhysicalDisk -ErrorAction Stop | Sort-Object Size -Descending | Select-Object -First 1
        if ($pd) {
            $media = if ($pd.MediaType -and $pd.MediaType -ne 'Unspecified') { $pd.MediaType } else { 'диск' }
            $diskName = ($pd.FriendlyName + ' (' + $media + ')')
        }
    } catch { }

    $resW = 0; $resH = 0; $refresh = 0
    if ($gpu) {
        [void][int]::TryParse([string]$gpu.CurrentHorizontalResolution, [ref]$resW)
        [void][int]::TryParse([string]$gpu.CurrentVerticalResolution, [ref]$resH)
        [void][int]::TryParse([string]$gpu.CurrentRefreshRate, [ref]$refresh)
    }

    $os = $null
    try { $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { }

    return [pscustomobject]@{
        CpuName      = if ($cpu) { $cpu.Name.Trim() } else { 'не найден' }
        CpuCores     = if ($cpu) { $cpu.NumberOfCores } else { 0 }
        CpuThreads   = if ($cpu) { $cpu.NumberOfLogicalProcessors } else { 0 }
        GpuName      = $gpuName
        GpuVram      = $vramText
        RamTotalGB   = $ramTotal
        RamSpeed     = $ramSpeed
        RamConfigured = $ramConfigured
        RamChannels  = if ($channels -ge 2) { '2 канала' } elseif ($channels -eq 1) { '1 канал' } else { 'н/д' }
        RamChannelCount = $channels
        DiskName     = $diskName
        DiskFreeGB   = $diskFree
        Screen       = if ($resW -gt 0) { ($resW.ToString() + 'x' + $resH.ToString()) } else { 'н/д' }
        RefreshRate  = $refresh
        OsBuild      = if ($os) { [string]$os.BuildNumber } else { [Environment]::OSVersion.Version.Build.ToString() }
        OsCaption    = if ($os) { $os.Caption } else { '' }
        OsArch       = if ($os) { $os.OSArchitecture } else { 'x64' }
        OsVersion    = if ($os) { $os.Version } else { [Environment]::OSVersion.Version.ToString() }
        IsLaptop     = Test-IsLaptop
        Nvidia       = $nvidia
    }
}

function Get-ManualConfig {
    $path = Join-Path $script:DataRoot 'config.json'
    if (Test-Path -LiteralPath $path) {
        try {
            $cfg = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cfg) { return $cfg }
        } catch { }
    }
    return [pscustomobject]@{ GtaPath = $null; CachePath = $null; LauncherPath = $null }
}

function Save-ManualConfig {
    param([Parameter(Mandatory = $true)]$Config)
    $path = Join-Path $script:DataRoot 'config.json'
    try {
        $Config | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8
    } catch {
        Write-Warn ('Не удалось сохранить config.json: ' + $_.Exception.Message)
    }
}

function Get-LauncherFromRegistry {
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($root in $roots) {
        try {
            $apps = Get-ItemProperty -Path $root -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayName -match 'Majestic' }
            foreach ($app in $apps) {
                $install = $app.InstallLocation
                if ($install) {
                    $exe = Join-Path $install 'Majestic Launcher.exe'
                    if (Test-Path -LiteralPath $exe) { return $exe }
                }
                $icon = [string]$app.DisplayIcon
                if ($icon) {
                    $icon = $icon.Trim('"')
                    $icon = ($icon -split ',')[0].Trim('"')
                    if ($icon -match 'Majestic Launcher\.exe$' -and (Test-Path -LiteralPath $icon)) { return $icon }
                }
            }
        } catch { }
    }
    return $null
}

function Get-LauncherFromStartMenu {
    $dirs = @(
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs')
    )
    foreach ($dir in $dirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            $links = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter '*Majestic*.lnk' -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notmatch 'Uninstall|Удал' })
            $shell = New-Object -ComObject WScript.Shell
            foreach ($lnk in $links) {
                $target = $shell.CreateShortcut($lnk.FullName).TargetPath
                if ($target -and $target -match 'Majestic Launcher\.exe$' -and (Test-Path -LiteralPath $target)) { return $target }
            }
        } catch { }
    }
    return $null
}

function Get-GtaFromSteam {
    try {
        $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue).SteamPath
        if (-not $steam) { $steam = 'C:\Program Files (x86)\Steam' }
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        $roots = @($steam)
        if (Test-Path -LiteralPath $vdf) {
            $content = Get-Content -LiteralPath $vdf -Raw -ErrorAction SilentlyContinue
            foreach ($m in [regex]::Matches($content, '"path"\s+"([^"]+)"')) {
                $p = $m.Groups[1].Value -replace '\\\\', '\'
                if ($p) { $roots += $p }
            }
        }
        foreach ($root in ($roots | Select-Object -Unique)) {
            $candidates = @(
                (Join-Path $root 'steamapps\common\Grand Theft Auto V Legacy'),
                (Join-Path $root 'steamapps\common\Grand Theft Auto V'),
                (Join-Path $root 'steamapps\common\Grand Theft Auto V Enhanced')
            )
            foreach ($c in $candidates) {
                if (Test-Path -LiteralPath (Join-Path $c 'GTA5.exe')) { return $c }
                if (Test-Path -LiteralPath (Join-Path $c 'GTA5_Enhanced.exe')) { return $c }
            }
        }
    } catch { }
    return $null
}

function Get-GtaFromRegistry {
    $keys = @(
        'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Grand Theft Auto V',
        'HKLM:\SOFTWARE\Rockstar Games\Grand Theft Auto V',
        'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Grand Theft Auto V Enhanced',
        'HKLM:\SOFTWARE\Rockstar Games\Grand Theft Auto V Enhanced'
    )
    foreach ($key in $keys) {
        try {
            $folder = (Get-ItemProperty -Path $key -Name InstallFolder -ErrorAction SilentlyContinue).InstallFolder
            if ($folder -and (Test-Path -LiteralPath $folder)) { return $folder }
        } catch { }
    }
    return $null
}

function Get-GameInfo {
    $manual = Get-ManualConfig
    $candidates = @()

    # Launcher
    $launcherCandidates = @(
        $manual.LauncherPath,
        (Join-Path $env:LOCALAPPDATA 'MajesticLauncher\Majestic Launcher.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Majestic Launcher\Majestic Launcher.exe'),
        (Join-Path $env:ProgramFiles 'Majestic Launcher\Majestic Launcher.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Majestic Launcher\Majestic Launcher.exe'),
        'C:\Majestic Launcher\Majestic Launcher.exe',
        (Get-LauncherFromRegistry),
        (Get-LauncherFromStartMenu)
    )
    $launcher = $launcherCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

    # Multiplayer client folder (new launcher first, then old alt:V)
    $multiplayerCandidates = @(
        (Join-Path $env:APPDATA 'majestic-launcher\Multiplayer'),
        (Join-Path $env:LOCALAPPDATA 'altv-majestic')
    )
    $multiplayer = $null
    $configJson = $null
    $bestTime = [datetime]::MinValue

    foreach ($dir in $multiplayerCandidates) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        $mj = Join-Path $dir 'majestic.json'
        $toml = Join-Path $dir 'altv.toml'
        $stamp = [datetime]::MinValue
        if (Test-Path -LiteralPath $mj) {
            try { $stamp = (Get-Item -LiteralPath $mj).LastWriteTime } catch { }
            if ($stamp -gt $bestTime) {
                $bestTime = $stamp
                $multiplayer = $dir
                try { $configJson = Get-Content -LiteralPath $mj -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $configJson = $null }
            }
        } elseif (Test-Path -LiteralPath $toml) {
            try { $stamp = (Get-Item -LiteralPath $toml).LastWriteTime } catch { }
            if ($stamp -gt $bestTime) {
                $bestTime = $stamp
                $multiplayer = $dir
                $configJson = $null
            }
        }
    }

    # If no config folder was found, try a shallow search for majestic.json
    if (-not $multiplayer) {
        $searchRoots = @(
            (Join-Path $env:APPDATA 'majestic-launcher'),
            (Join-Path $env:LOCALAPPDATA 'altv-majestic')
        )
        foreach ($root in $searchRoots) {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            try {
                $found = Get-ChildItem -LiteralPath $root -Recurse -Depth 3 -Filter 'majestic.json' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($found) {
                    $multiplayer = $found.DirectoryName
                    $configJson = Get-Content -LiteralPath $found.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    break
                }
            } catch { }
        }
    }

    # Read old altv.toml if needed
    $tomlValues = @{}
    if ($multiplayer) {
        $toml = Join-Path $multiplayer 'altv.toml'
        if (Test-Path -LiteralPath $toml) {
            try {
                foreach ($line in Get-Content -LiteralPath $toml -ErrorAction SilentlyContinue) {
                    $m = [regex]::Match($line, "^\s*([A-Za-z0-9_]+)\s*=\s*'([^']*)'")
                    if ($m.Success) { $tomlValues[$m.Groups[1].Value] = $m.Groups[2].Value }
                }
            } catch { }
        }
    }

    # GTA path
    $prefsPath = Join-Path $env:APPDATA 'majestic-launcher\prefs.latest.json'
    $prefs = $null
    if (Test-Path -LiteralPath $prefsPath) {
        try { $prefs = Get-Content -LiteralPath $prefsPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }

    $gtaCandidates = @(
        $manual.GtaPath,
        $(if ($configJson) { $configJson.gtapath }),
        $tomlValues['gtapath'],
        $(if ($prefs -and $prefs.gameInstall -and $prefs.gameInstall.persisted) { $prefs.gameInstall.persisted.path }),
        (Get-GtaFromRegistry),
        (Get-GtaFromSteam),
        'C:\Program Files\Rockstar Games\Grand Theft Auto V Legacy',
        'C:\Program Files\Rockstar Games\Grand Theft Auto V',
        'C:\Program Files\Rockstar Games\Grand Theft Auto V Enhanced',
        'C:\Program Files\Epic Games\GTAV',
        'C:\Program Files\Epic Games\GTAVEnhanced',
        'C:\Games\Grand Theft Auto V',
        'C:\Games\Grand Theft Auto V Legacy'
    )

    $gtaPath = $null
    foreach ($c in $gtaCandidates) {
        if (-not $c) { continue }
        if (Test-Path -LiteralPath (Join-Path $c 'GTA5.exe')) { $gtaPath = $c; break }
        if (Test-Path -LiteralPath (Join-Path $c 'GTA5_Enhanced.exe')) { $gtaPath = $c; break }
    }

    # Cache path
    $cacheCandidates = @(
        $manual.CachePath,
        $(if ($configJson) { $configJson.cachePath }),
        $tomlValues['cachePath'],
        'C:\Games\MAJESTIC_GTA\cache'
    )
    $cachePath = $null
    foreach ($c in $cacheCandidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { $cachePath = $c; break }
    }

    # Settings files
    $settingsFiles = @()
    try {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        $legacy = Join-Path $docs 'Rockstar Games\GTA V\settings.xml'
        if (Test-Path -LiteralPath $legacy) { $settingsFiles += $legacy }
        $enhanced = Join-Path $docs 'Rockstar Games\GTAV Enhanced\settings.xml'
        if (Test-Path -LiteralPath $enhanced) { $settingsFiles += $enhanced }
    } catch { }
    if ($multiplayer) {
        $profile = Join-Path $multiplayer 'profile\settings.xml'
        if (Test-Path -LiteralPath $profile) { $settingsFiles += $profile }
    }

    $launcherVersion = ''
    if ($launcher) {
        try {
            $vi = (Get-Item -LiteralPath $launcher).VersionInfo
            $launcherVersion = if ($vi.ProductVersion) { $vi.ProductVersion } else { $vi.FileVersion }
        } catch { }
    }

    $clientVersion = ''
    if ($multiplayer) {
        $dll = Join-Path $multiplayer 'majestic-client.dll'
        if (Test-Path -LiteralPath $dll) {
            try {
                $vi = (Get-Item -LiteralPath $dll).VersionInfo
                $clientVersion = if ($vi.ProductVersion) { $vi.ProductVersion } else { $vi.FileVersion }
            } catch { }
        }
    }

    $fpsLog = Join-Path $env:APPDATA 'majestic-launcher\logs\main.log'
    if (-not (Test-Path -LiteralPath $fpsLog)) {
        $fpsLog = Join-Path $env:APPDATA 'majestic-launcher\logs\main.old.log'
    }

    return [pscustomobject]@{
        LauncherPath      = $launcher
        LauncherDir       = $(if ($launcher) { Split-Path -Parent $launcher } else { $null })
        MultiplayerDir    = $multiplayer
        GtaPath           = $gtaPath
        CachePath         = $cachePath
        SettingsFiles     = @($settingsFiles | Select-Object -Unique)
        LauncherVersion   = $launcherVersion
        ClientVersion     = $clientVersion
        FpsLog            = $fpsLog
        IsLegacy          = $(if ($gtaPath -and (Test-Path -LiteralPath (Join-Path $gtaPath 'GTA5.exe'))) { $true } else { $false })
        IsEnhanced        = $(if ($gtaPath -and (Test-Path -LiteralPath (Join-Path $gtaPath 'GTA5_Enhanced.exe'))) { $true } else { $false })
    }
}

function Get-LastFpsReport {
    param([string]$LogPath)

    if (-not $LogPath -or -not (Test-Path -LiteralPath $LogPath)) { return $null }

    try {
        $matchesLines = @(Select-String -LiteralPath $LogPath -Pattern 'the game runs at (\d+) fps' -ErrorAction SilentlyContinue | Select-Object -Last 120)
        if ($matchesLines.Count -eq 0) { return $null }

        $values = @()
        foreach ($line in $matchesLines) {
            foreach ($m in $line.Matches) {
                $values += [int]$m.Groups[1].Value
            }
        }
        if ($values.Count -eq 0) { return $null }

        $stat = $values | Measure-Object -Minimum -Maximum -Average
        $ageHours = ((Get-Date) - (Get-Item -LiteralPath $LogPath).LastWriteTime).TotalHours

        return [pscustomobject]@{
            Count  = $values.Count
            Min    = [int]$stat.Minimum
            Max    = [int]$stat.Maximum
            Avg    = [int][math]::Round($stat.Average)
            Last   = $values[-1]
            Values = $values
            LogAgeHours = [math]::Round($ageHours, 1)
            Stale  = ($ageHours -gt 168)
            LogPath = $LogPath
        }
    } catch {
        return $null
    }
}

function Get-FolderSize {
    param([Parameter(Mandatory = $true)][string]$Path)
    try {
        $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
        if ($null -eq $sum) { return 0 }
        return [int64]$sum
    } catch {
        return 0
    }
}

function Resolve-ManualGtaPath {
    Write-Host ''
    Write-Host 'Автопоиск не нашёл GTA V. Укажи папку, где лежит GTA5.exe.' -ForegroundColor Yellow
    Write-Host 'Пример: C:\Program Files\Rockstar Games\Grand Theft Auto V Legacy' -ForegroundColor Gray
    $path = Read-Host 'Путь к GTA V (Enter - отмена)'
    if ([string]::IsNullOrWhiteSpace($path)) { return $null }
    $path = $path.Trim('"').Trim()
    if (-not (Test-Path -LiteralPath (Join-Path $path 'GTA5.exe'))) {
        Write-Err 'В этой папке нет GTA5.exe.'
        return $null
    }

    $cfg = Get-ManualConfig
    $new = [pscustomobject]@{
        GtaPath      = $path
        CachePath    = $cfg.CachePath
        LauncherPath = $cfg.LauncherPath
    }
    Save-ManualConfig $new
    Write-Ok ('Путь сохранён: ' + $path)
    return $path
}

function Get-TopProcesses {
    param(
        [int]$Count = 12,
        [ValidateSet('RAM', 'CPU')][string]$SortBy = 'RAM'
    )

    $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $PID }
    if ($SortBy -eq 'CPU') {
        return $procs | Sort-Object CPU -Descending | Select-Object -First $Count
    }
    return $procs | Sort-Object WorkingSet64 -Descending | Select-Object -First $Count
}

function Test-ModernGpu {
    param([string]$GpuName)
    if (-not $GpuName) { return $false }
    if ($GpuName -match 'RTX\s*(20|30|40|50)|RX\s*(6|7|9)|Arc\s') { return $true }
    return $false
}
