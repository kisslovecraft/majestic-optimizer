#requires -version 5.1
# Majestic Optimizer - common helpers, logging, backups, registry journal.

$ErrorActionPreference = 'Continue'

$script:ToolName    = 'Majestic Optimizer'
$script:ToolVersion = '1.3.0'
$script:CoreDir     = $PSScriptRoot
$script:RootDir     = Split-Path -Parent $PSScriptRoot
$script:DataRoot    = $null
$script:BackupDir   = $null
$script:LogDir      = $null
$script:LogFile     = $null
$script:JournalPath = $null
$script:StatePath   = $null

function Initialize-Environment {
    param(
        [switch]$Quiet,
        [string]$DataRoot
    )

    if ($DataRoot) {
        $requested = [IO.Path]::GetFullPath($DataRoot)
        if ($script:DataRoot -and (Test-Path -LiteralPath $script:DataRoot)) {
            $current = [IO.Path]::GetFullPath($script:DataRoot)
            if ($current -eq $requested) { return }
        }
        $script:DataRoot = $null
        $candidates = @($requested)
    } else {
        if ($script:DataRoot -and (Test-Path -LiteralPath $script:DataRoot)) { return }
        $candidates = @(
            (Join-Path $script:RootDir 'data'),
            (Join-Path $env:LOCALAPPDATA 'MajesticOptimizer')
        )
    }

    foreach ($dir in $candidates) {
        try {
            $backup = Join-Path $dir 'backups'
            $logs   = Join-Path $dir 'logs'
            New-Item -ItemType Directory -Path $backup -Force -ErrorAction Stop | Out-Null
            New-Item -ItemType Directory -Path $logs   -Force -ErrorAction Stop | Out-Null
            $probe = Join-Path $dir '.write-test'
            Set-Content -LiteralPath $probe -Value 'ok' -Encoding ASCII -ErrorAction Stop
            Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
            $script:DataRoot    = $dir
            $script:BackupDir   = $backup
            $script:LogDir      = $logs
            break
        } catch {
            continue
        }
    }

    if (-not $script:DataRoot) {
        throw 'Не удалось создать папку для логов и резервных копий.'
    }

    # Single persistent log for the whole tool (main, Guardian, Debloat, restore/update children).
    # The Guardian tray button "Открыть лог" opens exactly this file: data\guardian\logs\guardian.log.
    $unifiedDir = $null
    try {
        $resolvedData = [IO.Path]::GetFullPath($script:DataRoot)
        $leaf = Split-Path -Leaf $resolvedData
        if ($leaf -eq 'guardian') {
            $unifiedDir = Join-Path $resolvedData 'logs'
        } elseif ($leaf -eq 'debloat') {
            $unifiedDir = Join-Path (Split-Path -Parent $resolvedData) 'guardian\logs'
        } else {
            $unifiedDir = Join-Path $resolvedData 'guardian\logs'
        }
    } catch { $unifiedDir = $null }

    $unifiedLog = $null
    if ($unifiedDir) {
        try {
            New-Item -ItemType Directory -Path $unifiedDir -Force -ErrorAction Stop | Out-Null
            $probeLog = Join-Path $unifiedDir '.write-test'
            Set-Content -LiteralPath $probeLog -Value 'ok' -Encoding ASCII -ErrorAction Stop
            Remove-Item -LiteralPath $probeLog -Force -ErrorAction SilentlyContinue
            $unifiedLog = Join-Path $unifiedDir 'guardian.log'
        } catch { $unifiedLog = $null }
    }
    if (-not $unifiedLog) { $unifiedLog = Join-Path $script:LogDir 'guardian.log' }

    # Keep one previous log when the unified file grows too large.
    try {
        if ((Test-Path -LiteralPath $unifiedLog) -and ((Get-Item -LiteralPath $unifiedLog -ErrorAction Stop).Length -gt 4MB)) {
            $oldLog = Join-Path (Split-Path -Parent $unifiedLog) 'guardian.old.log'
            Move-Item -LiteralPath $unifiedLog -Destination $oldLog -Force -ErrorAction SilentlyContinue
        }
    } catch { }

    $script:LogFile     = $unifiedLog
    $script:JournalPath = Join-Path $script:BackupDir 'registry-journal.json'
    $script:StatePath   = Join-Path $script:BackupDir 'state.json'

    if (-not $Quiet) {
        Write-Log ("=== $script:ToolName $script:ToolVersion ===")
        Write-Log ("Папка данных: $script:DataRoot")
    }
}

function Get-GuardianDataDir {
    if ($script:DataRoot) {
        $current = [IO.Path]::GetFullPath($script:DataRoot)
        if ((Split-Path -Leaf $current) -eq 'guardian') { return $current }
        return (Join-Path $current 'guardian')
    }
    return (Join-Path $script:RootDir 'data\guardian')
}

function Get-ProcessCommandLine {
    param([Parameter(Mandatory = $true)][int]$ProcessId)
    try {
        $proc = Get-CimInstance Win32_Process -Filter ('ProcessId=' + $ProcessId) -ErrorAction SilentlyContinue
        if ($proc -and $proc.CommandLine) { return [string]$proc.CommandLine }
    } catch { }
    return ''
}

function Get-GuardianWatcherProcesses {
    # Matches only real watcher launches (-File "...\core\Guardian.ps1"), not any PowerShell
    # whose command text merely mentions Guardian.ps1.
    $result = @()
    try {
        $result = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -match '^(powershell|pwsh)(\.exe)?$' -and
            $_.CommandLine -and
            $_.CommandLine -match '(?i)-File\s+["'']?[^"''\r\n]*core[\\/]Guardian\.ps1(?:["'']|\s|$)' -and
            $_.ProcessId -ne $PID
        })
    } catch { }
    return $result
}

function Wait-ProcessExit {
    param([Parameter(Mandatory = $true)][int]$ProcessId, [int]$TimeoutMs = 5000)
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) -and ((Get-Date) -lt $deadline)) {
        Start-Sleep -Milliseconds 100
    }
}

function Stop-GuardianWatcherProcesses {
    $stopped = 0
    foreach ($p in @(Get-GuardianWatcherProcesses)) {
        $procId = [int]$p.ProcessId
        try {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            Wait-ProcessExit -ProcessId $procId -TimeoutMs 5000
            $stopped++
        } catch { }
    }
    return $stopped
}

function Test-BoostWatcherProcess {
    param([Parameter(Mandatory = $true)][int]$ProcessId)
    $cmd = Get-ProcessCommandLine -ProcessId $ProcessId
    if (-not $cmd) { return $false }
    return (($cmd -match '(?i)Boost\.ps1') -and ($cmd -match '(?i)-Watch'))
}

function Stop-AppBoostWatcherProcess {
    # Stops the Boost priority watcher only if the PID from boost.pid is really Boost.ps1 -Watch.
    # A stale or recycled PID never kills an unrelated process.
    param([string]$DataRoot = $null)
    $dir = $DataRoot
    if (-not $dir) {
        if ($script:DataRoot) { $dir = $script:DataRoot } else { $dir = Join-Path $script:RootDir 'data' }
    }
    $pidPath = Join-Path $dir 'boost.pid'
    if (-not (Test-Path -LiteralPath $pidPath)) { return $false }

    $stopped = $false
    try {
        $raw = Get-Content -LiteralPath $pidPath -Raw -ErrorAction SilentlyContinue
        $procId = 0
        if ([int]::TryParse(([string]$raw).Trim(), [ref]$procId)) {
            if (Test-BoostWatcherProcess -ProcessId $procId) {
                $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
                if ($proc) {
                    Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
                    Wait-ProcessExit -ProcessId $procId -TimeoutMs 5000
                    $stopped = $true
                }
            }
        }
    } catch { }
    Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
    return $stopped
}

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERR', 'STEP')][string]$Level = 'INFO'
    )

    $line = '[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '][' + $Level + '] ' + $Message
    if ($script:LogFile) {
        for ($i = 0; $i -lt 3; $i++) {
            try {
                Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 -ErrorAction Stop
                break
            } catch {
                Start-Sleep -Milliseconds 40
            }
        }
    }
}

function Write-Info { param([string]$Text) Write-Log $Text 'INFO';  Write-Host $Text -ForegroundColor Gray }
function Write-Ok   { param([string]$Text) Write-Log $Text 'OK';    Write-Host $Text -ForegroundColor Green }
function Write-Warn { param([string]$Text) Write-Log $Text 'WARN';  Write-Host $Text -ForegroundColor Yellow }
function Write-Err  { param([string]$Text) Write-Log $Text 'ERR';   Write-Host $Text -ForegroundColor Red }
function Write-Step { param([string]$Text) Write-Log $Text 'STEP';  Write-Host ''; Write-Host ('>>> ' + $Text) -ForegroundColor Cyan }

function Write-EmptyLine { Write-Host '' }

function Pause-Menu {
    param([string]$Text = 'Нажми Enter, чтобы продолжить')
    Write-Host ''
    Read-Host $Text | Out-Null
}

function Confirm-Action {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [switch]$DefaultYes
    )

    if ($DefaultYes) {
        $answer = Read-Host ($Text + ' [Д/н]')
        if ([string]::IsNullOrWhiteSpace($answer)) { return $true }
        return ($answer -match '^(д|да|y|yes|1)$')
    }

    $answer = Read-Host ($Text + ' [д/Н]')
    if ([string]::IsNullOrWhiteSpace($answer)) { return $false }
    return ($answer -match '^(д|да|y|yes|1)$')
}

function Test-Admin {
    try {
        $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Format-Bytes {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} ГБ' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} МБ' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} КБ' -f ($Bytes / 1KB)) }
    return ('{0:N0} Б' -f $Bytes)
}

function Invoke-Step {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Action
    )

    Write-Step $Name
    try {
        & $Action
        return $true
    } catch {
        Write-Err ('Ошибка: ' + $_.Exception.Message)
        return $false
    }
}

# ---------------------------------------------------------------------------
# Registry journal: stores the original value before the first change.
# ---------------------------------------------------------------------------

function Get-RegistryJournal {
    if (-not $script:JournalPath -or -not (Test-Path -LiteralPath $script:JournalPath)) {
        return [pscustomobject]@{ Version = 1; Items = @() }
    }

    try {
        $raw = Get-Content -LiteralPath $script:JournalPath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { throw 'empty' }
        $obj = $raw | ConvertFrom-Json
        if (-not $obj.Items) { $obj | Add-Member -NotePropertyName Items -NotePropertyValue @() -Force }
        return $obj
    } catch {
        return [pscustomobject]@{ Version = 1; Items = @() }
    }
}

function Save-RegistryJournal {
    param([Parameter(Mandatory = $true)]$Journal)

    try {
        $json = $Journal | ConvertTo-Json -Depth 8
        Set-Content -LiteralPath $script:JournalPath -Value $json -Encoding UTF8
    } catch {
        Write-Err ('Не удалось сохранить журнал реестра: ' + $_.Exception.Message)
    }
}

function ConvertTo-UInt32 {
    param($Value)
    $v = [int64]$Value
    if ($v -lt 0) { $v += 4294967296 }
    return [uint32]$v
}

function Test-ValueEqual {
    param($Left, $Right)

    if ($null -eq $Left -and $null -eq $Right) { return $true }
    if ($null -eq $Left -or $null -eq $Right) { return $false }

    if ($Left -is [array] -or $Right -is [array]) {
        $a = @($Left)  | ForEach-Object { [string]$_ }
        $b = @($Right) | ForEach-Object { [string]$_ }
        return (($a -join "`n") -eq ($b -join "`n"))
    }

    return ($Left -eq $Right)
}

function Set-RegValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)]$Value,
        [Microsoft.Win32.RegistryValueKind]$Kind = [Microsoft.Win32.RegistryValueKind]::DWord,
        [switch]$CreateKey,
        [switch]$Quiet
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        if (-not $CreateKey) {
            Write-Warn ('Ключ не найден, пропуск: ' + $Path)
            return $false
        }
        try {
            New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
        } catch {
            Write-Err ('Не удалось создать ключ ' + $Path + ': ' + $_.Exception.Message)
            return $false
        }
    }

    $key = $null
    try { $key = Get-Item -LiteralPath $Path -ErrorAction Stop } catch {
        Write-Err ('Не удалось открыть ключ ' + $Path + ': ' + $_.Exception.Message)
        return $false
    }

    $exists   = $false
    $oldValue = $null
    $oldKind  = $null

    try {
        if ($key.GetValueNames() -contains $Name) {
            $exists   = $true
            $oldValue = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $oldKind  = $key.GetValueKind($Name)
        }
    } catch { }

    switch ($Kind.ToString()) {
        'DWord'       { $desired = ConvertTo-UInt32 $Value }
        'QWord'       { $desired = [uint64]$Value }
        'MultiString' { $desired = @($Value) }
        'Binary'      { $desired = [byte[]]$Value }
        default       { $desired = [string]$Value }
    }

    $same = $false
    if ($exists -and $oldKind -eq $Kind) {
        if ($Kind -eq [Microsoft.Win32.RegistryValueKind]::DWord) {
            try { $same = ((ConvertTo-UInt32 $oldValue) -eq (ConvertTo-UInt32 $desired)) } catch { $same = $false }
        } else {
            $same = Test-ValueEqual $oldValue $desired
        }
    }

    if ($same) {
        if (-not $Quiet) { Write-Info ('Уже настроено: ' + $Name) }
        return $true
    }

    $journal = Get-RegistryJournal
    $id = $Path + '|' + $Name
    $already = $false
    foreach ($item in @($journal.Items)) {
        if ($item.Id -eq $id) { $already = $true; break }
    }

    if (-not $already) {
        $entry = [pscustomobject]@{
            Id      = $id
            Path    = $Path
            Name    = $Name
            Existed = $exists
            Kind    = $(if ($exists -and $oldKind) { $oldKind.ToString() } else { $null })
            Value   = $(if ($exists) { $oldValue } else { $null })
        }
        $journal.Items = @($journal.Items) + $entry
        Save-RegistryJournal $journal
    }

    try {
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $desired -PropertyType $Kind -Force -ErrorAction Stop | Out-Null
        if (-not $Quiet) { Write-Ok ('Изменено: ' + $Name + ' = ' + ($desired -join ',')) }
        return $true
    } catch {
        Write-Err ('Не удалось записать ' + $Path + '\' + $Name + ': ' + $_.Exception.Message)
        return $false
    }
}

function Get-RegValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name
    )

    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $null }
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($key.GetValueNames() -contains $Name) {
            return $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    } catch { }
    return $null
}

# ---------------------------------------------------------------------------
# Non-registry state (power plan, services, Defender exclusions, game backup).
# ---------------------------------------------------------------------------

function Get-State {
    $default = [pscustomobject]@{
        Version            = 1
        Created            = (Get-Date).ToString('s')
        OriginalPowerScheme = $null
        CreatedPowerScheme  = $null
        Services            = @()
        DefenderExclusions  = @()
        GtaOriginalBackup   = $null
        BoostPid            = $null
        BcdHypervisorLaunchType = $null
        BcdHypervisorWasPresent = $false
        DefenderRealtimeWasEnabled = $null
        NvidiaProfileApplied = $false
        NvidiaBackupPath = $null
        SessionActive = $false
        SessionStarted = $null
        GuardianSessionActive = $false
        GuardianSessionStarted = $null
        MajesticJsonBackup = $null
        MajesticJsonTarget = $null
        DebloatTasks = @()
    }

    if (-not $script:StatePath -or -not (Test-Path -LiteralPath $script:StatePath)) {
        return $default
    }

    try {
        $raw = Get-Content -LiteralPath $script:StatePath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return $default }
        $state = $raw | ConvertFrom-Json
        foreach ($prop in $default.PSObject.Properties.Name) {
            if ($null -eq $state.PSObject.Properties[$prop]) {
                $state | Add-Member -NotePropertyName $prop -NotePropertyValue $default.$prop -Force
            }
        }
        if (-not $state.Services)           { $state.Services = @() }
        if (-not $state.DefenderExclusions) { $state.DefenderExclusions = @() }
        if (-not $state.DebloatTasks)       { $state.DebloatTasks = @() }
        return $state
    } catch {
        return $default
    }
}

function Save-State {
    param([Parameter(Mandatory = $true)]$State)
    try {
        $json = $State | ConvertTo-Json -Depth 8
        Set-Content -LiteralPath $script:StatePath -Value $json -Encoding UTF8
    } catch {
        Write-Err ('Не удалось сохранить состояние: ' + $_.Exception.Message)
    }
}

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text
    )

    # Windows PowerShell 5.1 writes a BOM with -Encoding UTF8.
    # Majestic Launcher parses majestic.json via JSON.parse, which rejects
    # a BOM and then silently falls back to default settings.
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Text, $encoding)
}

# ---------------------------------------------------------------------------
# Power scheme helpers.
# ---------------------------------------------------------------------------

function Get-ActivePowerScheme {
    try {
        $out = (powercfg /getactivescheme 2>&1) -join ' '
        $m = [regex]::Match($out, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
        if ($m.Success) { return $m.Groups[1].Value.ToLower() }
    } catch { }
    return $null
}

function Get-PowerSchemeByName {
    param([Parameter(Mandatory = $true)][string]$Name)

    try {
        $lines = @(powercfg /list 2>&1)
        foreach ($line in $lines) {
            if ($line -match [regex]::Escape($Name)) {
                $m = [regex]::Match($line, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
                if ($m.Success) { return $m.Groups[1].Value.ToLower() }
            }
        }
    } catch { }
    return $null
}

function Test-IsLaptop {
    try {
        $types = @((Get-CimInstance Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes)
        $laptop = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
        foreach ($t in $types) {
            if ($laptop -contains [int]$t) { return $true }
        }
    } catch { }
    return $false
}

function Get-HypervisorLaunchType {
    try {
        $out = (bcdedit /enum '{current}' 2>&1) -join "`n"
        $m = [regex]::Match($out, '(?im)^\s*hypervisorlaunchtype\s+(\S+)')
        if ($m.Success) {
            return [pscustomobject]@{ Present = $true; Value = $m.Groups[1].Value }
        }
    } catch { }
    return [pscustomobject]@{ Present = $false; Value = $null }
}

function Set-HypervisorLaunchType {
    param(
        [string]$Value,
        [switch]$Delete
    )

    if ($Delete) {
        bcdedit /deletevalue hypervisorlaunchtype 2>$null | Out-Null
        Write-Ok 'hypervisorlaunchtype удалён (возврат к исходному состоянию).'
        return $true
    }

    bcdedit /set hypervisorlaunchtype $Value 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn ('bcdedit не смог выставить hypervisorlaunchtype=' + $Value)
        return $false
    }
    Write-Ok ('hypervisorlaunchtype = ' + $Value)
    return $true
}

function Restore-VbsSettings {
    $state = Get-State
    if ($null -eq $state.BcdHypervisorLaunchType -and -not $state.BcdHypervisorWasPresent) {
        return $true
    }

    if ($state.BcdHypervisorWasPresent) {
        return (Set-HypervisorLaunchType -Value ([string]$state.BcdHypervisorLaunchType))
    }

    return (Set-HypervisorLaunchType -Delete)
}

function Restore-DefenderRealtime {
    $state = Get-State
    if ($null -eq $state.DefenderRealtimeWasEnabled) { return $true }
    if (-not $state.DefenderRealtimeWasEnabled) { return $true }

    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop
        Write-Ok 'Defender real-time protection включена обратно.'
        return $true
    } catch {
        Write-Warn ('Не удалось включить Defender real-time: ' + $_.Exception.Message)
        return $false
    }
}

function New-OptimizerRestorePoint {
    Write-Step 'Создание точки восстановления Windows'
    try {
        Checkpoint-Computer -Description 'Majestic Optimizer' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-Ok 'Точка восстановления создана.'
        return $true
    } catch {
        Write-Warn 'Точку восстановления создать не удалось (System Restore выключен или лимит 24 часа).'
        Write-Info ('Причина: ' + $_.Exception.Message)
        return $false
    }
}

# ---------------------------------------------------------------------------
# Small UI helpers.
# ---------------------------------------------------------------------------

function Show-ToolHeader {
    param($Hardware, $Game, $Fps)

    Clear-Host
    $line = '=' * 66
    Write-Host $line -ForegroundColor DarkCyan
    Write-Host ('  ' + $script:ToolName.ToUpper() + '  v' + $script:ToolVersion) -ForegroundColor Cyan
    Write-Host '  GTA 5 / Majestic RP - максимум FPS и стабильности' -ForegroundColor Gray
    Write-Host $line -ForegroundColor DarkCyan

    if ($Hardware) {
        Write-Host ('  CPU  : ' + $Hardware.CpuName) -ForegroundColor White
        Write-Host ('  GPU  : ' + $Hardware.GpuName + ' (' + $Hardware.GpuVram + ')') -ForegroundColor White
        Write-Host ('  RAM  : ' + $Hardware.RamTotalGB + ' ГБ @ ' + $Hardware.RamSpeed + ' МГц (' + $Hardware.RamChannels + ')' ) -ForegroundColor White
        Write-Host ('  Диск : ' + $Hardware.DiskName + ', свободно ' + $Hardware.DiskFreeGB + ' ГБ') -ForegroundColor White
        Write-Host ('  Экран: ' + $Hardware.Screen + ' @ ' + $Hardware.RefreshRate + ' Гц') -ForegroundColor White
        Write-Host ('  ОС   : Windows ' + $Hardware.OsBuild + ' (' + $Hardware.OsArch + ')') -ForegroundColor White
    }

    if ($Game -and $Game.GtaPath) {
        Write-Host ('  Игра : ' + $Game.GtaPath) -ForegroundColor White
    } elseif ($Game) {
        Write-Host '  Игра : не найдена (системные твики доступны)' -ForegroundColor Yellow
    }
    if ($Game -and $Game.CachePath) {
        Write-Host ('  Кэш  : ' + $Game.CachePath) -ForegroundColor White
    }

    if ($Fps) {
        Write-Host ('  FPS  : последняя сессия ' + $Fps.Min + '-' + $Fps.Max + ' (среднее ' + $Fps.Avg + ')') -ForegroundColor Yellow
    }

    Write-Host $line -ForegroundColor DarkCyan
}
