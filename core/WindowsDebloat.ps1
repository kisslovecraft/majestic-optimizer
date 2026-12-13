#requires -version 5.1
# Windows Debloat - telemetry, ads and unnecessary services.
# Restore: WindowsDebloatRestore.bat (own data\debloat journal/state).

param(
    [switch]$Aggressive,
    [switch]$Restore,
    [switch]$Silent
)

$ErrorActionPreference = 'Continue'

. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Tweaks.ps1')
. (Join-Path $PSScriptRoot 'Restore.ps1')

$debloatData = Join-Path $script:RootDir 'data\debloat'
Initialize-Environment -DataRoot $debloatData

if (-not (Test-Admin)) {
    Write-Err 'Нужны права администратора. Запусти WindowsDebloat.bat (он запросит UAC).'
    Read-Host 'Нажми Enter' | Out-Null
    exit 1
}

if ($Restore) {
    Invoke-Restore -NoConfirm -Silent:$Silent
    if (-not $Silent) { Read-Host 'Нажми Enter, чтобы закрыть' | Out-Null }
    exit 0
}

$build = [Environment]::OSVersion.Version.Build
$isWin11 = $build -ge 22000
$osName = if ($isWin11) { 'Windows 11' } else { 'Windows 10' }

function Disable-DebloatTask {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $task = $null
    try { $task = Get-ScheduledTask -TaskPath $Path -TaskName $Name -ErrorAction SilentlyContinue } catch { }
    if (-not $task) { return $false }
    if ([string]$task.State -eq 'Disabled') { return $false }

    $state = Get-State
    $already = $false
    foreach ($t in @($state.DebloatTasks)) {
        if ($t.Path -eq $Path -and $t.Name -eq $Name) { $already = $true; break }
    }
    if (-not $already) {
        $state.DebloatTasks = @($state.DebloatTasks) + [pscustomobject]@{
            Path  = $Path
            Name  = $Name
            State = [string]$task.State
        }
        Save-State $state
    }

    try {
        Disable-ScheduledTask -TaskPath $Path -TaskName $Name -ErrorAction Stop | Out-Null
        Write-Ok ('Задача отключена: ' + $Path + $Name)
        return $true
    } catch {
        Write-Warn ('Не удалось отключить задачу ' + $Path + $Name + ': ' + $_.Exception.Message)
        return $false
    }
}

function Set-TelemetryRegistry {
    $items = @(
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name='AllowTelemetry'; Value=0; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection'; Name='AllowTelemetry'; Value=0; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name='DoNotShowFeedbackNotifications'; Value=1; Kind='DWord' },

        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name='DisableWindowsConsumerFeatures'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name='DisableThirdPartySuggestions'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name='DisableConsumerAccountStateContent'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name='DisableSoftLanding'; Value=1; Kind='DWord' },

        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Name='Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy'; Name='TailoredExperiencesWithDiagnosticDataEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='ShowSyncProviderNotifications'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement'; Name='ScoobeSystemSettingEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested'; Name='Enabled'; Value=0; Kind='DWord' },

        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SilentInstalledAppsEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SystemPaneSuggestionsEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SoftLandingEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='PreInstalledAppsEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='OemPreInstalledAppsEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338388Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338389Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353694Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353696Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-310093Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338387Enabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='RotatingLockScreenOverlayEnabled'; Value=0; Kind='DWord' },

        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata'; Name='PreventDeviceMetadataFromNetwork'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata'; Name='PreventDeviceMetadataFromNetwork'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting'; Name='Disabled'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting'; Name='Disabled'; Value=1; Kind='DWord' },

        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name='AllowCortana'; Value=0; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name='DisableWebSearch'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name='ConnectedSearchUseWeb'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name='BingSearchEnabled'; Value=0; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name='CortanaConsent'; Value=0; Kind='DWord' },

        @{ Path='HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot'; Name='TurnOffWindowsCopilot'; Value=1; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; Name='TurnOffWindowsCopilot'; Value=1; Kind='DWord' },
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='ShowCopilotButton'; Value=0; Kind='DWord' },

        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='TaskbarDa'; Value=0; Kind='DWord' },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; Name='AllowNewsAndInterests'; Value=0; Kind='DWord' }
    )

    $count = 0
    foreach ($item in $items) {
        $params = @{
            Path = $item.Path
            Name = $item.Name
            Value = $item.Value
            Kind = $item.Kind
            CreateKey = $true
            Quiet = $true
        }
        if (Set-RegValue @params) { $count++ }
    }

    Write-Ok ('Телеметрия/реклама/предложения: обработано ключей ' + $count + '.')
}

function Set-SafeServices {
    $names = @(
        'DiagTrack',
        'dmwappushservice',
        'WerSvc',
        'RetailDemo',
        'MapsBroker',
        'Fax',
        'RemoteRegistry',
        'WMPNetworkSvc'
    )

    foreach ($name in $names) {
        Disable-ServiceSafe -Name $name | Out-Null
    }
    Write-Ok 'Службы телеметрии и ошибок отключены.'
    Write-Info 'Defender, Windows Update, аудио, сеть и печать не тронуты.'
}

function Set-AggressiveServices {
    $names = @(
        'WSearch',
        'SysMain',
        'XblAuthManager',
        'XblGameSave',
        'XboxNetApiSvc',
        'XboxGipSvc'
    )

    foreach ($name in $names) {
        Disable-ServiceSafe -Name $name | Out-Null
    }
    Write-Warn 'Windows Search, SysMain и Xbox/геймпад отключены. Вернуть: Restore.bat.'
}

function Set-TelemetryTasks {
    $tasks = @(
        @{ Path='\Microsoft\Windows\Application Experience\'; Name='Microsoft Compatibility Appraiser' },
        @{ Path='\Microsoft\Windows\Application Experience\'; Name='ProgramDataUpdater' },
        @{ Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='Consolidator' },
        @{ Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='UsbCeip' },
        @{ Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClient' },
        @{ Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClientOnScenarioDownload' },
        @{ Path='\Microsoft\Windows\Windows Error Reporting\'; Name='QueueReporting' },
        @{ Path='\Microsoft\Windows\DiskDiagnostic\'; Name='Microsoft-Windows-DiskDiagnosticDataCollector' },
        @{ Path='\Microsoft\Windows\Maintenance\'; Name='WinSAT' },
        @{ Path='\Microsoft\Windows\CloudExperienceHost\'; Name='CreateObjectTask' },
        @{ Path='\Microsoft\Windows\PI\'; Name='Sqm-Tasks' },
        @{ Path='\Microsoft\Windows\Autochk\'; Name='Proxy' },
        @{ Path='\Microsoft\Windows\Device Information\'; Name='Device' }
    )

    $count = 0
    foreach ($t in $tasks) {
        if (Disable-DebloatTask -Path $t.Path -Name $t.Name) { $count++ }
    }
    Write-Ok ('Задачи телеметрии отключены: ' + $count + '.')
}

Clear-Host
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host '  WINDOWS DEBLOAT' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host ''
Write-Host ('Обнаружено: ' + $osName + ', build ' + $build + ' (' + [Environment]::OSVersion.VersionString + ')') -ForegroundColor Gray
Write-Host ''
Write-Host 'Будет отключено:' -ForegroundColor Yellow
Write-Host '  - телеметрия, рекламные ID, предложения, Copilot/виджеты, Bing/Cortana;'
Write-Host '  - службы DiagTrack, dmwappushservice, WerSvc, RetailDemo, Maps, Fax, RemoteRegistry, WMP;'
Write-Host '  - задачи телеметрии Windows.'
Write-Host ''
Write-Host 'НЕ трогаю: Defender, Windows Update, аудио, сеть, печать и критические службы.' -ForegroundColor Green
Write-Host 'Откат: WindowsDebloatRestore.bat (рядом с этим батником).' -ForegroundColor Gray
Write-Host ''

if (-not (Confirm-Action 'Применить debloat?' -DefaultYes)) {
    Write-Info 'Отмена.'
    Read-Host 'Нажми Enter' | Out-Null
    exit 0
}

Invoke-Step -Name 'Телеметрия, реклама и предложения' -Action { Set-TelemetryRegistry } | Out-Null
Invoke-Step -Name 'Службы телеметрии' -Action { Set-SafeServices } | Out-Null
Invoke-Step -Name 'Задачи телеметрии' -Action { Set-TelemetryTasks } | Out-Null

$doAggressive = [bool]$Aggressive
if (-not $doAggressive) {
    $doAggressive = Confirm-Action 'Агрессивно отключить Windows Search, SysMain и Xbox-службы?'
}
if ($doAggressive) {
    Invoke-Step -Name 'Агрессивные службы' -Action { Set-AggressiveServices } | Out-Null
}

if ($isWin11) {
    Write-Info 'Windows 11: Copilot и виджеты отключены, политики применены.'
} else {
    Write-Info 'Windows 10: Cortana/Bing-поиск отключены, локальный поиск оставлен.'
}

Write-Host ''
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host '  ГОТОВО' -ForegroundColor Green
Write-Host '============================================================' -ForegroundColor DarkCyan
Write-Host 'Часть изменений применится после перезагрузки или перезахода.' -ForegroundColor Gray
Write-Host 'Вернуть всё: WindowsDebloatRestore.bat.' -ForegroundColor Yellow
Write-Host ''
Read-Host 'Нажми Enter, чтобы закрыть' | Out-Null
