#requires -version 5.1
# Majestic Optimizer - Windows / network / GPU tweaks.

$ErrorActionPreference = 'Continue'

function Get-MajesticPowerPlan {
    param([switch]$Create)

    $state = Get-State

    if ($state.CreatedPowerScheme) {
        try {
            $list = (powercfg /list 2>&1) -join "`n"
            if ($list -match [regex]::Escape([string]$state.CreatedPowerScheme)) {
                return [string]$state.CreatedPowerScheme
            }
        } catch { }
    }

    $byName = Get-PowerSchemeByName 'Majestic Optimizer'
    if ($byName) {
        if (-not $state.CreatedPowerScheme) {
            $state.CreatedPowerScheme = $byName
            Save-State $state
        }
        return $byName
    }

    if (-not $Create) { return $null }

    $guid = $null
    foreach ($template in @('e9a42b02-d5df-448d-aa00-03f14749eb61', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c')) {
        $out = (powercfg /duplicatescheme $template 2>&1) -join ' '
        $m = [regex]::Match($out, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
        if ($m.Success) {
            $guid = $m.Groups[1].Value.ToLower()
            break
        }
    }

    if (-not $guid) {
        Write-Warn 'Не удалось создать схему электропитания. Пропускаю этот шаг.'
        return $null
    }

    try {
        powercfg /changename $guid 'Majestic Optimizer' 'Схема создана Majestic Optimizer для максимального FPS' 2>$null | Out-Null
    } catch { }

    $state.CreatedPowerScheme = $guid
    Save-State $state
    Write-Ok ('Создана схема питания: Majestic Optimizer (' + $guid + ')')
    return $guid
}

function Invoke-PowerTweaks {
    Write-Step 'Питание и процессор'

    $state = Get-State
    $current = Get-ActivePowerScheme

    if (-not $state.OriginalPowerScheme) {
        if (-not ($state.CreatedPowerScheme -and $current -eq [string]$state.CreatedPowerScheme)) {
            $state.OriginalPowerScheme = $current
            Save-State $state
            Write-Info ('Исходная схема питания: ' + $current)
        }
    }

    $guid = Get-MajesticPowerPlan -Create
    if (-not $guid) { return $false }

    $minState = if (Test-IsLaptop) { '5' } else { '100' }
    $settings = @(
        @('SUB_PROCESSOR', 'CPMINCORES',      '100'),
        @('SUB_PROCESSOR', 'CPMAXCORES',      '100'),
        @('SUB_PROCESSOR', 'PROCTHROTTLEMIN', $minState),
        @('SUB_PROCESSOR', 'PROCTHROTTLEMAX', '100'),
        @('SUB_PROCESSOR', 'PERFBOOSTMODE',   '2'),
        @('2a737441-1930-4402-8d77-b2bebba308a3', '48e6b7a6-50f5-4782-a5d4-53bb8f07e226', '0'),
        @('501a4d13-42af-4429-9fd1-a8218c268e20', 'ee12f906-d277-404b-b6da-e5fa1a576df5', '0')
    )

    foreach ($s in $settings) {
        try {
            powercfg /setacvalueindex $guid $s[0] $s[1] $s[2] 2>$null | Out-Null
        } catch { }
    }

    try {
        powercfg /setactive $guid 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'powercfg /setactive вернул ошибку' }
        Write-Ok 'Активна схема Majestic Optimizer: мин. частота CPU 100%, парковка ядер выключена, PCIe/USB не засыпают.'
        if (Test-IsLaptop) {
            Write-Warn 'Ноутбук: минимальная частота CPU оставлена 5%, чтобы не перегревался.'
        }
        return $true
    } catch {
        Write-Warn ('Не удалось активировать схему питания: ' + $_.Exception.Message)
        return $false
    }
}

function Invoke-GameDvrTweaks {
    Write-Step 'Game DVR, Game Bar и Game Mode'

    Set-RegValue -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'HistoricalCaptureEnabled' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' -Name 'AllowGameDVR' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null

    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AllowAutoGameMode' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'ShowStartupPanel' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null

    Write-Ok 'Запись Game DVR отключена, Game Mode включён.'
}

function Invoke-MmcssTweaks {
    Write-Step 'MMCSS, приоритеты и сетевая очередь'

    $profile = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Set-RegValue -Path $profile -Name 'SystemResponsiveness' -Value 10 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path $profile -Name 'NetworkThrottlingIndex' -Value ([uint32]::MaxValue) -Kind DWord -Quiet | Out-Null

    $games = Join-Path $profile 'Tasks\Games'
    Set-RegValue -Path $games -Name 'GPU Priority' -Value 8 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path $games -Name 'Priority' -Value 6 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path $games -Name 'Scheduling Category' -Value 'High' -Kind String -Quiet | Out-Null
    Set-RegValue -Path $games -Name 'SFIO Priority' -Value 'High' -Kind String -Quiet | Out-Null

    Write-Ok 'MMCSS настроен: игры получают высокий приоритет GPU/CPU, сетевой троттлинг отключён.'
}

function Invoke-PriorityTweaks {
    Write-Step 'Приоритет активного окна'

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' -Name 'Win32PrioritySeparation' -Value 38 -Kind DWord -Quiet | Out-Null
    Write-Ok 'Win32PrioritySeparation = 38 (короткий квант, буст активного окна 3:1).'
    Write-Warn 'Ручной твик планировщика. Если есть лаги ввода/залипание клавиш - верни Restore.bat.'
}

function Invoke-MemoryTweaks {
    Write-Step 'Память и файл подкачки'

    $ramGB = 0
    try {
        $ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB, 1)
    } catch { }

    if ($ramGB -lt 16) {
        Write-Warn ('ОЗУ ' + $ramGB + ' ГБ: DisablePagingExecutive пропущен (нужно 16 ГБ+).')
        return $false
    }

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'DisablePagingExecutive' -Value 1 -Kind DWord -Quiet | Out-Null
    Write-Ok 'DisablePagingExecutive = 1 (ядро остаётся в RAM; безопасно при 16 ГБ+).'
    return $true
}

function Invoke-NetworkTweaks {
    Write-Step 'Сеть: Nagle / задержка пакетов'

    $adapters = @()
    try {
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
    } catch { }

    if ($adapters.Count -eq 0) {
        try {
            $adapters = @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' -and $_.InterfaceDescription -notmatch 'Loopback' })
        } catch { }
    }

    if ($adapters.Count -eq 0) {
        Write-Warn 'Активные сетевые адаптеры не найдены. Пропуск.'
        return $false
    }

    $applied = 0
    foreach ($adapter in $adapters) {
        $guid = $adapter.InterfaceGuid
        if (-not $guid) { continue }

        $hasIp = $false
        try {
            $ips = @(Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                Where-Object { $_.IPAddress -and $_.IPAddress -notlike '169.254.*' })
            if ($ips.Count -gt 0) { $hasIp = $true }
        } catch { }

        if (-not $hasIp) { continue }

        $path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid
        if (-not (Test-Path -LiteralPath $path)) { continue }

        Set-RegValue -Path $path -Name 'TcpAckFrequency' -Value 1 -Kind DWord -Quiet | Out-Null
        Set-RegValue -Path $path -Name 'TCPNoDelay' -Value 1 -Kind DWord -Quiet | Out-Null
        Set-RegValue -Path $path -Name 'TcpDelAckTicks' -Value 0 -Kind DWord -Quiet | Out-Null
        Write-Ok ('Nagle отключён: ' + $adapter.Name)
        $applied++
    }

    if ($applied -eq 0) {
        Write-Warn 'Не удалось применить сетевые твики ни к одному адаптеру.'
        return $false
    }

    Write-Info 'Это влияет на пинг/отзывчивость, но не на FPS.'
    return $true
}

function Invoke-AppCompatFlags {
    param($GameInfo)

    Write-Step 'Fullscreen Optimizations для GTA5.exe'

    if (-not $GameInfo -or -not $GameInfo.GtaPath) {
        Write-Warn 'GTA V не найдена. Пропуск.'
        return $false
    }

    $exe = Join-Path $GameInfo.GtaPath 'GTA5.exe'
    if (-not (Test-Path -LiteralPath $exe)) {
        Write-Warn 'GTA5.exe не найден. Пропуск.'
        return $false
    }

    $key = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    if (-not (Test-Path -LiteralPath $key)) {
        New-Item -Path $key -Force | Out-Null
    }

    $current = ''
    try {
        $item = Get-Item -LiteralPath $key -ErrorAction Stop
        if ($item.GetValueNames() -contains $exe) {
            $current = [string]$item.GetValue($exe)
        }
    } catch { }

    if ($current -match 'DISABLEDXMAXIMIZEDWINDOWEDMODE') {
        Write-Info 'Fullscreen Optimizations уже отключены для GTA5.exe.'
        return $true
    }

    $newValue = if ([string]::IsNullOrWhiteSpace($current)) {
        '~ DISABLEDXMAXIMIZEDWINDOWEDMODE'
    } else {
        $current.TrimEnd() + ' DISABLEDXMAXIMIZEDWINDOWEDMODE'
    }

    $ok = Set-RegValue -Path $key -Name $exe -Value $newValue -Kind String -Quiet
    if ($ok) {
        Write-Ok 'Для GTA5.exe отключены Fullscreen Optimizations (истинный эксклюзивный полный экран).'
        Write-Info 'Если пропадёт оверлей Majestic или сломается Alt+Tab - сделай Restore.'
    }
    return $ok
}

function Invoke-DefenderExclusions {
    param($GameInfo)

    Write-Step 'Microsoft Defender: исключения для игры и кэша'

    try {
        $status = Get-MpComputerStatus -ErrorAction Stop
        if (-not $status.AntivirusEnabled) {
            Write-Info 'Defender выключен или недоступен. Пропуск.'
            return $false
        }
    } catch {
        Write-Warn 'Не удалось получить статус Defender. Пропуск.'
        return $false
    }

    if (-not $GameInfo) { return $false }

    $paths = @(
        $GameInfo.GtaPath,
        $GameInfo.LauncherDir,
        $GameInfo.MultiplayerDir,
        $GameInfo.CachePath
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique

    if ($paths.Count -eq 0) {
        Write-Warn 'Нечего исключать: пути игры не найдены.'
        return $false
    }

    $prefs = $null
    try { $prefs = Get-MpPreference -ErrorAction Stop } catch {
        Write-Warn 'Не удалось прочитать исключения Defender (Tamper Protection?).'
        return $false
    }

    $existing = @($prefs.ExclusionPath)
    $state = Get-State
    $added = @($state.DefenderExclusions)

    foreach ($path in $paths) {
        $already = $false
        foreach ($e in $existing) {
            if ($e -and ($e -ieq $path)) { $already = $true; break }
        }

        if ($already) {
            Write-Info ('Уже в исключениях: ' + $path)
            continue
        }

        try {
            Add-MpPreference -ExclusionPath $path -ErrorAction Stop
            if (-not ($added -icontains $path)) { $added += $path }
            Write-Ok ('Добавлено в исключения: ' + $path)
        } catch {
            Write-Warn ('Не удалось добавить исключение ' + $path + ': ' + $_.Exception.Message)
        }
    }

    $state.DefenderExclusions = @($added)
    Save-State $state

    if ($added.Count -gt 0) {
        Write-Info 'Исключения ускоряют загрузку 100 ГБ кэша и снижают микрофризы. Это компромисс по безопасности.'
    }
    return $true
}

function Invoke-HagsTweak {
    param(
        [switch]$Disable,
        [switch]$Force
    )

    Write-Step 'Аппаратное планирование GPU (HAGS)'

    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 19041) {
        Write-Warn 'HAGS требует Windows 10 2004+ / Windows 11. Пропуск.'
        return $false
    }

    if (-not $Disable -and -not $Force) {
        $hw = Get-HardwareInfo
        if (-not (Test-ModernGpu $hw.GpuName)) {
            Write-Warn ('GPU "' + $hw.GpuName + '" не в списке современных. HAGS не включаю автоматически.')
            return $false
        }
    }

    $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
    $target = if ($Disable) { 1 } else { 2 }
    $old = Get-RegValue -Path $path -Name 'HwSchMode'

    if ($null -ne $old -and [int]$old -eq $target) {
        Write-Info ('HAGS уже ' + $(if ($Disable) { 'выключен' } else { 'включён' }) + '.')
        return $false
    }

    $ok = Set-RegValue -Path $path -Name 'HwSchMode' -Value $target -Kind DWord -Quiet
    if ($ok) {
        Write-Ok ('HAGS ' + $(if ($Disable) { 'выключен' } else { 'включён' }) + '. Нужна перезагрузка Windows.')
    }
    return $ok
}

function Get-HvciState {
    $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'
    $enabled = Get-RegValue -Path $regPath -Name 'Enabled'

    $running = $false
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName 'Win32_DeviceGuard' -ErrorAction Stop
        if ($dg.SecurityServicesRunning -contains 2) { $running = $true }
    } catch { }

    return [pscustomobject]@{
        RegEnabled = $enabled
        Running    = $running
        RegPath    = $regPath
    }
}

function Invoke-HvciOff {
    Write-Step 'Изоляция ядра (Memory Integrity / HVCI)'

    $state = Get-HvciState
    if ($null -ne $state.RegEnabled -and [int]$state.RegEnabled -eq 0 -and -not $state.Running) {
        Write-Info 'Memory Integrity уже выключена.'
        return $false
    }

    Write-Host ''
    Write-Warn 'ВНИМАНИЕ: это отключает защиту ядра Windows (HVCI).'
    Write-Warn 'Плюс: в CPU-зависимых играх может дать 3-10%.'
    Write-Warn 'Минус: снижается защита от драйверов-зловредов. WSL/Docker продолжат работать.'
    if (-not (Confirm-Action 'Точно отключить Memory Integrity?')) {
        Write-Info 'Отмена.'
        return $false
    }

    $ok = Set-RegValue -Path $state.RegPath -Name 'Enabled' -Value 0 -Kind DWord -Quiet
    if ($ok) {
        Write-Ok 'Memory Integrity выключена. Нужна перезагрузка. Вернуть: Restore.bat.'
    }
    return $ok
}

function Invoke-HvciOn {
    Write-Step 'Включение изоляции ядра (Memory Integrity)'

    $state = Get-HvciState
    $ok = Set-RegValue -Path $state.RegPath -Name 'Enabled' -Value 1 -Kind DWord -Quiet
    if ($ok) {
        Write-Ok 'Memory Integrity включена. Нужна перезагрузка.'
    }
    return $ok
}

function Set-GlobalFsoOff {
    Set-RegValue -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_FSEBehaviorMode' -Value 2 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_HonorUserFSEBehaviorMode' -Value 1 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_DXGIHonorFSEWindowsCompatible' -Value 1 -Kind DWord -Quiet | Out-Null
    Write-Ok 'Глобальный Fullscreen Optimizations off применён.'
    return $true
}

function Invoke-GlobalFsoOff {
    Write-Step 'Глобальное отключение Fullscreen Optimizations'

    Write-Warn 'Это глобальный твик: может сломать оверлеи и Alt+Tab в других играх.'
    if (-not (Confirm-Action 'Применить глобально?')) { return $false }

    return (Set-GlobalFsoOff)
}

function Invoke-VisualEffectsTweaks {
    Write-Step 'Визуальные эффекты Windows'

    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' -Name 'VisualFXSetting' -Value 2 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'EnableTransparency' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarAnimations' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ListviewAlphaSelect' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ListviewShadow' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Control Panel\Desktop' -Name 'MenuShowDelay' -Value '0' -Kind String -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Control Panel\Desktop' -Name 'DragFullWindows' -Value '0' -Kind String -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name 'MinAnimate' -Value '0' -Kind String -Quiet | Out-Null

    Write-Ok 'Анимации/прозрачность выключены, Windows переведён в режим максимальной производительности.'
    Write-Info 'Часть эффектов применится после перезагрузки или перезахода.'
}

function Invoke-BackgroundAppsTweaks {
    Write-Step 'Фоновые приложения Windows'

    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Name 'GlobalUserDisabled' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarDa' -Value 0 -Kind DWord -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'UseNexusForGameBarEnabled' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0 -Kind DWord -Quiet | Out-Null

    Write-Ok 'Фоновые UWP-приложения, виджеты и Game Bar отключены.'
}

function Invoke-PowerThrottlingOff {
    Write-Step 'Power Throttling'

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling' -Name 'PowerThrottlingOff' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null
    Write-Ok 'Power Throttling отключён: Windows не будет искусственно тормозить фоновые/игровые потоки.'
    Write-Info 'Может немного увеличить нагрев и энергопотребление.'
}

function Disable-ServiceSafe {
    param([Parameter(Mandatory = $true)][string]$Name)

    $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $Name + "'") -ErrorAction SilentlyContinue
    if (-not $svc) { return $false }

    $state = Get-State
    $already = $false
    foreach ($s in @($state.Services)) {
        if ($s.Name -eq $svc.Name) { $already = $true; break }
    }
    if (-not $already) {
        $state.Services = @($state.Services) + [pscustomobject]@{
            Name      = $svc.Name
            StartMode = $svc.StartMode
            State     = $svc.State
        }
        Save-State $state
    }

    try {
        Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction Stop
        Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
        Write-Ok ('Служба отключена: ' + $svc.Name)
        return $true
    } catch {
        Write-Warn ('Не удалось отключить ' + $svc.Name + ': ' + $_.Exception.Message)
        return $false
    }
}

function Invoke-AggressiveServices {
    Write-Step 'Агрессивное отключение служб'

    # Xbox/controller services (XblAuthManager, XblGameSave, XboxNetApiSvc, XboxGipSvc)
    # are intentionally NOT touched here: stopping XboxGipSvc corrupts controller
    # input (phantom steering/triggers in GTA V). They remain only in the manual
    # services menu with an explicit warning.
    $names = @(
        'DiagTrack',
        'dmwappushservice',
        'RemoteRegistry',
        'RetailDemo',
        'MapsBroker',
        'Fax',
        'WSearch',
        'SysMain',
        'PrintSpooler',
        'WMPNetworkSvc',
        'WerSvc'
    )

    $count = 0
    foreach ($name in $names) {
        if (Disable-ServiceSafe -Name $name) { $count++ }
    }

    Write-Ok ('Отключено служб: ' + $count + '.')
    Write-Warn 'Печать, поиск Windows и часть медиа-функций могут не работать до Restore.'
    Write-Info 'Службы Xbox/контроллеров не отключаются автоматически (ломают ввод геймпада).'
}

function Invoke-VbsOff {
    Write-Step 'VBS / Hyper-V / Memory Integrity'

    $state = Get-State
    if ($null -eq $state.BcdHypervisorLaunchType -and -not $state.BcdHypervisorWasPresent) {
        $bcd = Get-HypervisorLaunchType
        $state.BcdHypervisorWasPresent = [bool]$bcd.Present
        $state.BcdHypervisorLaunchType = $bcd.Value
        Save-State $state
        if ($bcd.Present) {
            Write-Info ('Исходный hypervisorlaunchtype: ' + $bcd.Value)
        } else {
            Write-Info 'hypervisorlaunchtype изначально отсутствовал.'
        }
    }

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard' -Name 'EnableVirtualizationBasedSecurity' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name 'Enabled' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\CredentialGuard' -Name 'Enabled' -Value 0 -Kind DWord -CreateKey -Quiet | Out-Null

    Set-HypervisorLaunchType -Value 'off' | Out-Null

    Write-Ok 'VBS, Memory Integrity и Hyper-V выключены (после перезагрузки).'
    Write-Warn 'WSL2, Docker Desktop, Windows Sandbox и Android-подсистема перестанут работать до Restore.bat.'
    Write-Warn 'Это снижает защиту ядра Windows. Возврат: Restore.bat + перезагрузка.'
    return $true
}

function Invoke-VbsOn {
    Write-Step 'VBS / Hyper-V / Memory Integrity: включение'

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard' -Name 'EnableVirtualizationBasedSecurity' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null
    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name 'Enabled' -Value 1 -Kind DWord -CreateKey -Quiet | Out-Null

    Restore-VbsSettings | Out-Null
    Write-Ok 'VBS/HVCI включены, hypervisorlaunchtype возвращён к исходному.'
    Write-Warn 'Нужна перезагрузка.'
    return $true
}

function Invoke-DefenderRealtimeOff {
    Write-Step 'Defender real-time protection'

    try {
        $status = Get-MpComputerStatus -ErrorAction Stop
    } catch {
        Write-Warn 'Не удалось получить статус Defender.'
        return $false
    }

    if (-not $status.RealTimeProtectionEnabled) {
        Write-Info 'Defender real-time уже выключен.'
        return $false
    }

    Write-Host ''
    Write-Warn 'ВНИМАНИЕ: отключение real-time защиты снижает безопасность системы.'
    Write-Warn 'Для GTA исключения уже добавлены; в игре это даст немного.'
    if (-not (Confirm-Action 'Отключить Defender real-time?')) {
        return $false
    }

    $state = Get-State
    if ($null -eq $state.DefenderRealtimeWasEnabled) {
        $state.DefenderRealtimeWasEnabled = $true
        Save-State $state
    }

    try {
        Set-MpPreference -DisableRealtimeMonitoring $true -ErrorAction Stop
        Write-Ok 'Defender real-time выключен. Вернуть: Restore.bat.'
        return $true
    } catch {
        Write-Warn ('Не удалось отключить: ' + $_.Exception.Message)
        return $false
    }
}

function Invoke-DefenderRealtimeOn {
    Write-Step 'Defender real-time protection: включение'

    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop
        Write-Ok 'Defender real-time включён.'
        return $true
    } catch {
        Write-Warn ('Не удалось включить: ' + $_.Exception.Message)
        return $false
    }
}

function Get-ServiceCandidateList {
    return @(
        [pscustomobject]@{ Name='DiagTrack';        Title='Телеметрия Windows';                 Risk='Низкий';     Note='Отправляет телеметрию. Безопасно отключить.' },
        [pscustomobject]@{ Name='dmwappushservice'; Title='WAP Push / телеметрия';              Risk='Низкий';     Note='Служебная телеметрия. Безопасно.' },
        [pscustomobject]@{ Name='RemoteRegistry';   Title='Удалённый реестр';                   Risk='Низкий';     Note='Нужен только для удалённого администрирования.' },
        [pscustomobject]@{ Name='RetailDemo';       Title='Демо-режим магазина';                Risk='Низкий';     Note='Для витрин. Безопасно.' },
        [pscustomobject]@{ Name='MapsBroker';       Title='Загрузка карт';                      Risk='Низкий';     Note='Фоновые карты. Безопасно.' },
        [pscustomobject]@{ Name='Fax';              Title='Факс';                               Risk='Низкий';     Note='Если не пользуешься факсом.' },
        [pscustomobject]@{ Name='WSearch';          Title='Windows Search';                     Risk='Средний';    Note='Индексация файлов. Поиск в меню Пуск станет медленнее.' },
        [pscustomobject]@{ Name='SysMain';          Title='Superfetch / SysMain';               Risk='Средний';    Note='На SSD пользы мало; отключение уменьшает фоновый диск.' },
        [pscustomobject]@{ Name='PrintSpooler';     Title='Диспетчер печати';                   Risk='Средний';    Note='Нужен для принтеров/сканеров.' },
        [pscustomobject]@{ Name='XblAuthManager';   Title='Xbox Live Auth';                     Risk='Средний';    Note='Нужен для Xbox/Game Pass/части контроллеров. Может сломать ввод геймпада.' },
        [pscustomobject]@{ Name='XblGameSave';      Title='Xbox Live Game Save';                Risk='Средний';    Note='Облачные сохранения Xbox.' },
        [pscustomobject]@{ Name='XboxNetApiSvc';    Title='Xbox Live Networking';               Risk='Средний';    Note='Сетевая часть Xbox.' },
        [pscustomobject]@{ Name='XboxGipSvc';       Title='Xbox Controller';                    Risk='Высокий';    Note='Управляет вводом Xbox-контроллеров. Отключение может сломать или исказить ввод геймпада (машина сама рулит/едет).' }
    )
}

function Show-ServicesMenu {
    while ($true) {
        Clear-Host
        Write-Host '=== СЛУЖБЫ WINDOWS (для понимающих) ===' -ForegroundColor Cyan
        Write-Host 'Отключение может сломать поиск, печать, Xbox и геймпады.' -ForegroundColor Yellow
        Write-Host 'Всё возвращается через Restore.bat.' -ForegroundColor Gray
        Write-Host ''

        $candidates = Get-ServiceCandidateList
        $i = 1
        $rows = @()
        foreach ($c in $candidates) {
            $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $c.Name + "'") -ErrorAction SilentlyContinue
            if (-not $svc) { continue }
            $rows += [pscustomobject]@{
                Num     = $i
                Name    = $c.Name
                Title   = $c.Title
                Start   = $svc.StartMode
                State   = $svc.State
                Risk    = $c.Risk
                Note    = $c.Note
            }
            $i++
        }

        if ($rows.Count -eq 0) {
            Write-Warn 'Службы не найдены.'
            Pause-Menu
            return
        }

        $rows | Format-Table Num, Name, Start, State, Risk -AutoSize | Out-Host
        Write-Host 'Введи номера через запятую (например 1,2,3). Enter - назад.' -ForegroundColor Gray
        $answer = Read-Host 'Службы'
        if ([string]::IsNullOrWhiteSpace($answer)) { return }

        $numbers = @()
        foreach ($part in ($answer -split '[,; ]+')) {
            if ($part -match '^\d+$') { $numbers += [int]$part }
        }

        foreach ($n in ($numbers | Select-Object -Unique)) {
            $row = $rows | Where-Object { $_.Num -eq $n }
            if (-not $row) { continue }
            $cand = $candidates | Where-Object { $_.Name -eq $row.Name }
            Write-Host ''
            Write-Host ('  ' + $row.Title + ' (' + $row.Name + ')') -ForegroundColor White
            Write-Host ('  Риск: ' + $row.Risk + '. ' + $cand.Note) -ForegroundColor Yellow
            if (-not (Confirm-Action ('Отключить ' + $row.Name + '?'))) { continue }

            $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $row.Name + "'") -ErrorAction SilentlyContinue
            if (-not $svc) { continue }

            $state = Get-State
            $already = $false
            foreach ($s in @($state.Services)) {
                if ($s.Name -eq $svc.Name) { $already = $true; break }
            }
            if (-not $already) {
                $state.Services = @($state.Services) + [pscustomobject]@{
                    Name      = $svc.Name
                    StartMode = $svc.StartMode
                    State     = $svc.State
                }
                Save-State $state
            }

            try {
                Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction Stop
                Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
                Write-Ok ('Отключено: ' + $svc.Name)
            } catch {
                Write-Warn ('Не удалось отключить ' + $svc.Name + ': ' + $_.Exception.Message)
            }
        }

        Pause-Menu
    }
}

function Invoke-RecommendedTweaks {
    param($GameInfo, [switch]$SkipHags)

    $reboot = $false

    $steps = @(
        @{ Name='Питание и CPU';                 Action={ Invoke-PowerTweaks } },
        @{ Name='Game DVR / Game Mode';          Action={ Invoke-GameDvrTweaks } },
        @{ Name='MMCSS и приоритеты';            Action={ Invoke-MmcssTweaks } },
        @{ Name='Память';                        Action={ Invoke-MemoryTweaks } },
        @{ Name='Сеть';                          Action={ Invoke-NetworkTweaks } },
        @{ Name='Fullscreen Optimizations';      Action={ Invoke-AppCompatFlags -GameInfo $GameInfo } },
        @{ Name='Исключения Defender';           Action={ Invoke-DefenderExclusions -GameInfo $GameInfo } }
    )

    foreach ($step in $steps) {
        Invoke-Step -Name $step.Name -Action $step.Action | Out-Null
    }

    $hw = Get-HardwareInfo
    if (-not $SkipHags -and (Get-Command Test-ModernGpu -ErrorAction SilentlyContinue) -and (Test-ModernGpu $hw.GpuName)) {
        $changed = Invoke-HagsTweak
        if ($changed) { $reboot = $true }
    }

    return [pscustomobject]@{ RebootRequired = $reboot }
}

function Invoke-SessionTweaks {
    param($GameInfo)

    $result = Invoke-RecommendedTweaks -GameInfo $GameInfo -SkipHags

    $steps = @(
        @{ Name='Агрессивные службы';             Action={ Invoke-AggressiveServices } },
        @{ Name='Визуальные эффекты Windows';     Action={ Invoke-VisualEffectsTweaks } },
        @{ Name='Фоновые приложения Windows';     Action={ Invoke-BackgroundAppsTweaks } },
        @{ Name='Power Throttling';               Action={ Invoke-PowerThrottlingOff } },
        @{ Name='Глобальный FSO-off';             Action={ Set-GlobalFsoOff } }
    )

    foreach ($step in $steps) {
        Invoke-Step -Name $step.Name -Action $step.Action | Out-Null
    }

    $result.RebootRequired = $false
    return $result
}

function Invoke-SoftSessionTweaks {
    param($GameInfo)
    return (Invoke-RecommendedTweaks -GameInfo $GameInfo -SkipHags)
}

function Invoke-MaximumTweaks {
    param($GameInfo)

    $result = Invoke-RecommendedTweaks -GameInfo $GameInfo

    $steps = @(
        @{ Name='Агрессивные службы';             Action={ Invoke-AggressiveServices } },
        @{ Name='Визуальные эффекты Windows';     Action={ Invoke-VisualEffectsTweaks } },
        @{ Name='Фоновые приложения Windows';     Action={ Invoke-BackgroundAppsTweaks } },
        @{ Name='Power Throttling';               Action={ Invoke-PowerThrottlingOff } },
        @{ Name='Глобальный FSO-off';             Action={ Set-GlobalFsoOff } },
        @{ Name='VBS / Hyper-V / Memory Integrity'; Action={ Invoke-VbsOff } }
    )

    foreach ($step in $steps) {
        Invoke-Step -Name $step.Name -Action $step.Action | Out-Null
    }

    $result.RebootRequired = $true
    return $result
}
