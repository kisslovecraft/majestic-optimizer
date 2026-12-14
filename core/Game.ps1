#requires -version 5.1
# Majestic Optimizer - GTA V settings, Majestic cache and cleanup.

$ErrorActionPreference = 'Continue'

function Test-GameRunning {
    $names = @('GTA5', 'GTA5_Enhanced')
    foreach ($n in $names) {
        if (Get-Process -Name $n -ErrorAction SilentlyContinue) { return $true }
    }
    return $false
}

function Test-LauncherRunning {
    if (Get-Process -Name 'Majestic Launcher' -ErrorAction SilentlyContinue) { return $true }
    return $false
}

function Set-GtaXmlValue {
    param(
        [Parameter(Mandatory = $true)][System.Xml.XmlDocument]$Document,
        [Parameter(Mandatory = $true)][string]$XPath,
        [Parameter(Mandatory = $true)][string]$Value
    )

    $node = $Document.SelectSingleNode($XPath)
    if (-not $node) { return $null }
    $attr = $node.Attributes['value']
    if (-not $attr) { return $null }

    $old = [string]$attr.Value
    if ($old -ne $Value) {
        $attr.Value = $Value
        return [pscustomobject]@{ Path = $XPath; Old = $old; New = $Value }
    }
    return $null
}

function Backup-GtaSettings {
    param([Parameter(Mandatory = $true)]$GameInfo)

    $state = Get-State
    if ($state.GtaOriginalBackup) {
        $manifest = Join-Path $state.GtaOriginalBackup 'manifest.json'
        if (Test-Path -LiteralPath $manifest) {
            return $state.GtaOriginalBackup
        }
    }

    $files = @($GameInfo.SettingsFiles | Where-Object { $_ -and (Test-Path -LiteralPath $_) })
    if ($files.Count -eq 0) { return $null }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $dir = Join-Path $script:BackupDir ('gta-settings\original-' + $stamp)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null

    $manifestItems = @()
    $i = 0
    foreach ($file in $files) {
        $i++
        $name = 'settings-' + $i + '.xml'
        if ($file -match '\\GTA V\\settings\.xml$') { $name = 'legacy-settings.xml' }
        elseif ($file -match '\\profile\\settings\.xml$') { $name = 'profile-settings.xml' }
        elseif ($file -match '\\GTAV Enhanced\\settings\.xml$') { $name = 'enhanced-settings.xml' }

        $dest = Join-Path $dir $name
        Copy-Item -LiteralPath $file -Destination $dest -Force
        $manifestItems += [pscustomobject]@{ Source = $file; Backup = $dest }
    }

    $manifestItems | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dir 'manifest.json') -Encoding UTF8

    $state.GtaOriginalBackup = $dir
    Save-State $state

    Write-Info ('Резервная копия настроек GTA: ' + $dir)
    return $dir
}

function Backup-MajesticJson {
    param($GameInfo)

    if (-not $GameInfo -or -not $GameInfo.MultiplayerDir) { return $null }
    $src = Join-Path $GameInfo.MultiplayerDir 'majestic.json'
    if (-not (Test-Path -LiteralPath $src)) { return $null }

    $state = Get-State
    if ($state.MajesticJsonBackup -and (Test-Path -LiteralPath $state.MajesticJsonBackup)) {
        return $state.MajesticJsonBackup
    }

    $dir = Join-Path $script:BackupDir 'majestic-json'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $dest = Join-Path $dir ('majestic.json.' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Copy-Item -LiteralPath $src -Destination $dest -Force

    $state.MajesticJsonBackup = $dest
    $state.MajesticJsonTarget = $src
    Save-State $state

    Write-Info ('Резервная копия majestic.json: ' + $dest)
    return $dest
}

function Update-GtaSettingsFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][array]$Changes
    )

    if (-not (Test-Path -LiteralPath $Path)) { return $null }

    try {
        $doc = New-Object System.Xml.XmlDocument
        $doc.PreserveWhitespace = $true
        $doc.Load($Path)
    } catch {
        Write-Warn ('Не удалось прочитать XML: ' + $Path + ' (' + $_.Exception.Message + ')')
        return $null
    }

    $applied = @()
    foreach ($change in $Changes) {
        $result = Set-GtaXmlValue -Document $doc -XPath $change.XPath -Value $change.Value
        if ($result) { $applied += $result }
    }

    if ($applied.Count -eq 0) {
        return [pscustomobject]@{ Path = $Path; Applied = @() }
    }

    try {
        $doc.Save($Path)
    } catch {
        Write-Warn ('Не удалось сохранить XML: ' + $Path + ' (' + $_.Exception.Message + ')')
        return $null
    }

    return [pscustomobject]@{ Path = $Path; Applied = $applied }
}

function Invoke-GameTweaks {
    param($GameInfo)

    Write-Step 'Настройки GTA V / Majestic'

    if (-not $GameInfo) {
        Write-Warn 'Игра не найдена. Пропуск.'
        return $false
    }

    if (Test-GameRunning) {
        Write-Err 'GTA V запущена. Закрой игру и повтори, иначе настройки перезапишутся.'
        return $false
    }

    $files = @($GameInfo.SettingsFiles |
        Where-Object { $_ -and (Test-Path -LiteralPath $_) -and ($_ -notmatch 'GTAV Enhanced') } |
        Select-Object -Unique)

    if ($files.Count -eq 0) {
        Write-Warn 'settings.xml не найден. Запусти GTA V один раз, чтобы игра создала настройки.'
        return $false
    }

    if (Test-LauncherRunning) {
        Write-Info 'Majestic Launcher запущен. Настройки всё равно применятся, но лучше закрыть лаунчер.'
    }

    Backup-GtaSettings -GameInfo $GameInfo | Out-Null

    $changes = @(
        @{ XPath = '//video/Windowed';                          Value = '0' },
        @{ XPath = '//video/VSync';                             Value = '0' },
        @{ XPath = '//graphics/AnisotropicFiltering';           Value = '4' },
        @{ XPath = '//graphics/Tessellation';                   Value = '0' },
        @{ XPath = '//graphics/ShadowQuality';                  Value = '0' },
        @{ XPath = '//graphics/ReflectionQuality';              Value = '0' },
        @{ XPath = '//graphics/ReflectionMSAA';                 Value = '0' },
        @{ XPath = '//graphics/SSAO';                           Value = '0' },
        @{ XPath = '//graphics/MSAA';                           Value = '0' },
        @{ XPath = '//graphics/MSAAFragments';                  Value = '0' },
        @{ XPath = '//graphics/MSAAQuality';                    Value = '0' },
        @{ XPath = '//graphics/TextureQuality';                 Value = '0' },
        @{ XPath = '//graphics/ParticleQuality';                Value = '0' },
        @{ XPath = '//graphics/WaterQuality';                   Value = '0' },
        @{ XPath = '//graphics/GrassQuality';                   Value = '0' },
        @{ XPath = '//graphics/ShaderQuality';                  Value = '0' },
        @{ XPath = '//graphics/PostFX';                         Value = '0' },
        @{ XPath = '//graphics/CityDensity';                    Value = '0.000000' },
        @{ XPath = '//graphics/PedVarietyMultiplier';           Value = '0.000000' },
        @{ XPath = '//graphics/VehicleVarietyMultiplier';       Value = '0.000000' },
        @{ XPath = '//graphics/LodScale';                       Value = '0.000000' },
        @{ XPath = '//graphics/MaxLodScale';                    Value = '0.000000' },
        @{ XPath = '//graphics/DoF';                            Value = 'false' },
        @{ XPath = '//graphics/MotionBlurStrength';             Value = '0.000000' },
        @{ XPath = '//graphics/FXAA_Enabled';                   Value = 'false' },
        @{ XPath = '//graphics/TXAA_Enabled';                   Value = 'false' },
        @{ XPath = '//graphics/HdStreamingInFlight';            Value = 'false' },
        @{ XPath = '//graphics/Shadow_SoftShadows';             Value = '0' },
        @{ XPath = '//graphics/UltraShadows_Enabled';           Value = 'false' },
        @{ XPath = '//graphics/Shadow_ParticleShadows';         Value = 'false' },
        @{ XPath = '//graphics/Shadow_LongShadows';             Value = 'false' },
        @{ XPath = '//graphics/Lighting_FogVolumes';            Value = 'false' },
        @{ XPath = '//graphics/Shader_SSA';                     Value = 'false' },
        @{ XPath = '//graphics/Reflection_MipBlur';             Value = 'false' }
    )

    $totalChanged = 0
    foreach ($file in $files) {
        $result = Update-GtaSettingsFile -Path $file -Changes $changes
        if (-not $result) { continue }

        if ($result.Applied.Count -eq 0) {
            Write-Info ('Уже минимальные настройки: ' + $file)
        } else {
            Write-Ok ('Обновлено ' + $result.Applied.Count + ' параметров: ' + $file)
            foreach ($a in $result.Applied) {
                Write-Info ('  ' + $a.Path + ': ' + $a.Old + ' -> ' + $a.New)
            }
            $totalChanged += $result.Applied.Count
        }
    }

    if ($totalChanged -eq 0) {
        Write-Info 'Все ключевые параметры уже стояли на максимум FPS. Главное изменение - полный экран, если он был borderless.'
    } else {
        Write-Ok ('Всего изменено параметров: ' + $totalChanged)
    }

    Write-Warn 'Если игра перестанет запускаться в полноэкранном режиме - Restore.bat вернёт настройки.'
    Write-Info 'Остальные настройки уже стоят на минимуме: чудесного x4 от батника не будет.'
    return $true
}

function Invoke-ReduceTweaks {
    param($GameInfo)

    Write-Step 'Majestic Reduce (без изменения разрешения)'

    if (-not $GameInfo) {
        Write-Warn 'Игра не найдена. Пропуск.'
        return $false
    }

    if (Test-GameRunning) {
        Write-Err 'GTA V запущена. Закрой игру и повтори.'
        return $false
    }

    if (Test-LauncherRunning) {
        Write-Info 'Majestic Launcher запущен. Конфиг будет дополнен, но heapSize применится после перезапуска клиента.'
    }

    $files = @($GameInfo.SettingsFiles |
        Where-Object { $_ -and (Test-Path -LiteralPath $_) -and ($_ -notmatch 'GTAV Enhanced') } |
        Select-Object -Unique)

    if ($files.Count -eq 0) {
        Write-Warn 'settings.xml не найден.'
        return $false
    }

    Backup-GtaSettings -GameInfo $GameInfo | Out-Null

    $changes = @(
        @{ XPath = '//graphics/AnisotropicFiltering';           Value = '0' },
        @{ XPath = '//graphics/Tessellation';                   Value = '0' },
        @{ XPath = '//graphics/ShadowQuality';                  Value = '0' },
        @{ XPath = '//graphics/ReflectionQuality';              Value = '0' },
        @{ XPath = '//graphics/ReflectionMSAA';                 Value = '0' },
        @{ XPath = '//graphics/SSAO';                           Value = '0' },
        @{ XPath = '//graphics/MSAA';                           Value = '0' },
        @{ XPath = '//graphics/MSAAFragments';                  Value = '0' },
        @{ XPath = '//graphics/MSAAQuality';                    Value = '0' },
        @{ XPath = '//graphics/TextureQuality';                 Value = '0' },
        @{ XPath = '//graphics/ParticleQuality';                Value = '0' },
        @{ XPath = '//graphics/WaterQuality';                   Value = '0' },
        @{ XPath = '//graphics/GrassQuality';                   Value = '0' },
        @{ XPath = '//graphics/ShaderQuality';                  Value = '0' },
        @{ XPath = '//graphics/PostFX';                         Value = '0' },
        @{ XPath = '//graphics/CityDensity';                    Value = '0.000000' },
        @{ XPath = '//graphics/PedVarietyMultiplier';           Value = '0.000000' },
        @{ XPath = '//graphics/VehicleVarietyMultiplier';       Value = '0.000000' },
        @{ XPath = '//graphics/LodScale';                       Value = '0.000000' },
        @{ XPath = '//graphics/MaxLodScale';                    Value = '0.000000' },
        @{ XPath = '//graphics/DoF';                            Value = 'false' },
        @{ XPath = '//graphics/MotionBlurStrength';             Value = '0.000000' },
        @{ XPath = '//graphics/FXAA_Enabled';                   Value = 'false' },
        @{ XPath = '//graphics/TXAA_Enabled';                   Value = 'false' },
        @{ XPath = '//graphics/HdStreamingInFlight';            Value = 'false' },
        @{ XPath = '//graphics/Shadow_SoftShadows';             Value = '0' },
        @{ XPath = '//graphics/UltraShadows_Enabled';           Value = 'false' },
        @{ XPath = '//graphics/Shadow_ParticleShadows';         Value = 'false' },
        @{ XPath = '//graphics/Shadow_LongShadows';             Value = 'false' },
        @{ XPath = '//graphics/Lighting_FogVolumes';            Value = 'false' },
        @{ XPath = '//graphics/Shader_SSA';                     Value = 'false' },
        @{ XPath = '//graphics/Reflection_MipBlur';             Value = 'false' },
        @{ XPath = '//system/numBytesPerReplayBlock';           Value = '4500000' },
        @{ XPath = '//system/numReplayBlocks';                  Value = '15' },
        @{ XPath = '//system/maxSizeOfStreamingReplay';         Value = '512' }
    )

    $changed = 0
    foreach ($file in $files) {
        $result = Update-GtaSettingsFile -Path $file -Changes $changes
        if ($result -and $result.Applied.Count -gt 0) {
            $changed += $result.Applied.Count
            foreach ($a in $result.Applied) {
                Write-Info ('  ' + $a.Path + ': ' + $a.Old + ' -> ' + $a.New)
            }
        }
    }

    if ($changed -gt 0) {
        Write-Ok ('Reduce: AF=0, replay-буфер уменьшен. Изменено параметров: ' + $changed)
    } else {
        Write-Info 'Reduce-параметры уже стояли.'
    }

    $jsonPath = if ($GameInfo.MultiplayerDir) { Join-Path $GameInfo.MultiplayerDir 'majestic.json' } else { $null }
    if ($jsonPath -and (Test-Path -LiteralPath $jsonPath)) {
        Backup-MajesticJson -GameInfo $GameInfo | Out-Null
        try {
            $raw = Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8
            $json = $raw | ConvertFrom-Json
            if (-not ($json -is [pscustomobject])) {
                throw 'ожидался JSON-объект'
            }

            $json | Add-Member -NotePropertyName 'heapSize' -NotePropertyValue 2048 -Force
            $json | Add-Member -NotePropertyName 'discordRichPresence' -NotePropertyValue $false -Force
            $json | Add-Member -NotePropertyName 'textureBudgetPatch' -NotePropertyValue $true -Force

            # Launcher uses JSON.parse and rejects a UTF-8 BOM; with a BOM it
            # silently overwrites the config with defaults.
            $text = $json | ConvertTo-Json -Depth 8
            Write-Utf8NoBom -Path $jsonPath -Text $text

            $keys = @((Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties).Count
            Write-Ok ('majestic.json: heapSize=2048, Discord RPC off, textureBudgetPatch=true (ключей: ' + $keys + ').')
        } catch {
            Write-Warn ('Не удалось обновить majestic.json: ' + $_.Exception.Message)
        }
    }

    Write-Info 'Разрешение, герцовка, оконный режим и DX_Version не изменялись.'
    Write-Warn 'Это безопасный reduce без файлов игры. Настоящий visual reduce (visualsettings/timecycle) требует OpenIV и несёт риск античита.'
    return $true
}

function Show-GamePaths {
    param($GameInfo)

    Clear-Host
    Write-Host '=== ПУТИ И ВЕРСИИ ===' -ForegroundColor Cyan
    Write-Host ''

    if (-not $GameInfo) {
        Write-Warn 'Игра не найдена.'
        Pause-Menu
        return
    }

    Write-Host ('GTA V            : ' + $(if ($GameInfo.GtaPath) { $GameInfo.GtaPath } else { 'не найдена' }))
    Write-Host ('Majestic Launcher: ' + $(if ($GameInfo.LauncherPath) { $GameInfo.LauncherPath } else { 'не найден' }))
    Write-Host ('Multiplayer      : ' + $(if ($GameInfo.MultiplayerDir) { $GameInfo.MultiplayerDir } else { 'не найден' }))
    Write-Host ('Кэш              : ' + $(if ($GameInfo.CachePath) { $GameInfo.CachePath } else { 'не найден' }))
    Write-Host ('Версия лаунчера  : ' + $(if ($GameInfo.LauncherVersion) { $GameInfo.LauncherVersion } else { 'н/д' }))
    Write-Host ('Версия клиента   : ' + $(if ($GameInfo.ClientVersion) { $GameInfo.ClientVersion } else { 'н/д' }))
    Write-Host ''
    Write-Host 'settings.xml:' -ForegroundColor Gray
    if (@($GameInfo.SettingsFiles).Count -eq 0) {
        Write-Host '  не найдены'
    } else {
        foreach ($f in @($GameInfo.SettingsFiles)) { Write-Host ('  ' + $f) }
    }

    Write-Host ''
    if ($GameInfo.CachePath -and (Test-Path -LiteralPath $GameInfo.CachePath)) {
        if (Confirm-Action 'Посчитать размер кэша? Это может занять 10-30 секунд' -DefaultYes) {
            Write-Host 'Считаю...' -ForegroundColor Gray
            $size = Get-FolderSize -Path $GameInfo.CachePath
            Write-Host ('Размер кэша: ' + (Format-Bytes $size) + ' (' + ('{0:N1}' -f ($size / 1GB)) + ' ГБ)') -ForegroundColor White
        }
    }

    Pause-Menu
}

function Clear-SafeCaches {
    param($GameInfo)

    Write-Step 'Безопасная очистка кэша CEF и логов'

    if (Test-GameRunning) {
        Write-Err 'Сначала закрой GTA V.'
        return $false
    }

    if (Test-LauncherRunning) {
        Write-Warn 'Majestic Launcher запущен. Закрой его, иначе часть файлов будет занята.'
        if (-not (Confirm-Action 'Продолжить без закрытия лаунчера?')) { return $false }
    }

    $mp = $GameInfo.MultiplayerDir
    $app = Join-Path $env:APPDATA 'majestic-launcher'
    $oldAlt = Join-Path $env:LOCALAPPDATA 'altv-majestic'

    $dirs = @()
    if ($mp) {
        try {
            $dirs += @(Get-ChildItem -LiteralPath (Join-Path $mp 'cef') -Directory -Filter 'cache*' -ErrorAction SilentlyContinue)
        } catch { }
        foreach ($name in @('Code Cache', 'GPUCache', 'DawnCache', 'DawnGraphiteCache', 'GraphiteDawnCache', 'ShaderCache', 'GrShaderCache')) {
            $p = Join-Path $mp ('cef\' + $name)
            if (Test-Path -LiteralPath $p) { $dirs += Get-Item -LiteralPath $p }
        }
    }

    foreach ($name in @('Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache', 'ShaderCache')) {
        $p = Join-Path $app $name
        if (Test-Path -LiteralPath $p) { $dirs += Get-Item -LiteralPath $p }
    }

    $p = Join-Path $oldAlt 'cef\cache'
    if (Test-Path -LiteralPath $p) { $dirs += Get-Item -LiteralPath $p }

    $freed = [int64]0
    foreach ($d in $dirs) {
        try {
            $size = Get-FolderSize -Path $d.FullName
            Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction Stop
            $freed += $size
            Write-Ok ('Удалено: ' + $d.FullName + ' (' + (Format-Bytes $size) + ')')
        } catch {
            Write-Warn ('Пропущено (занято): ' + $d.FullName)
        }
    }

    # Logs: keep 5 newest files, delete older than 7 days
    $logDirs = @()
    if ($mp) { $logDirs += (Join-Path $mp 'logs') }
    $logDirs += (Join-Path $app 'logs')
    $logDirs += (Join-Path $oldAlt 'logs')

    foreach ($dir in $logDirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            $files = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -Skip 5)
            foreach ($f in $files) {
                if ($f.LastWriteTime -lt (Get-Date).AddDays(-7)) {
                    try {
                        $len = $f.Length
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        $freed += $len
                    } catch { }
                }
            }
        } catch { }
    }

    # Crash dumps older than 30 days
    $crashDirs = @()
    if ($mp) { $crashDirs += (Join-Path $mp 'crashdumps') }
    $crashDirs += (Join-Path $oldAlt 'crashdumps')
    foreach ($dir in $crashDirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        try {
            $files = @(Get-ChildItem -LiteralPath $dir -File -Recurse -ErrorAction SilentlyContinue)
            foreach ($f in $files) {
                if ($f.LastWriteTime -lt (Get-Date).AddDays(-30)) {
                    try {
                        $len = $f.Length
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        $freed += $len
                    } catch { }
                }
            }
        } catch { }
    }

    # Temp: only old top-level files
    foreach ($tmp in @($env:TEMP, (Join-Path $env:SystemRoot 'Temp'))) {
        if (-not (Test-Path -LiteralPath $tmp)) { continue }
        try {
            $files = @(Get-ChildItem -LiteralPath $tmp -File -ErrorAction SilentlyContinue)
            foreach ($f in $files) {
                if ($f.LastWriteTime -lt (Get-Date).AddDays(-2)) {
                    try {
                        $len = $f.Length
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        $freed += $len
                    } catch { }
                }
            }
        } catch { }
    }

    Write-Ok ('Освобождено примерно: ' + (Format-Bytes $freed))
    Write-Info 'Текущий кэш сервера (57+ ГБ) не тронут. Его удаление = повторная загрузка при входе.'
    return $true
}

function Clear-OldServerCaches {
    param($GameInfo)

    Write-Step 'Старые кэши серверов Majestic'

    if (Test-GameRunning) {
        Write-Err 'Сначала закрой GTA V.'
        return $false
    }

    if (-not $GameInfo -or -not $GameInfo.CachePath -or -not (Test-Path -LiteralPath $GameInfo.CachePath)) {
        Write-Warn 'Папка кэша не найдена.'
        return $false
    }

    $cutoff = (Get-Date).AddDays(-30)
    $old = @()
    try {
        $old = @(Get-ChildItem -LiteralPath $GameInfo.CachePath -Directory -ErrorAction Stop |
            Where-Object { $_.Name -ne 'dlccache' -and $_.LastWriteTime -lt $cutoff })
    } catch { }

    if ($old.Count -eq 0) {
        Write-Info 'Старых кэшей (старше 30 дней) нет.'
        return $false
    }

    Write-Host ''
    Write-Host 'Найдены старые кэши. Текущий (свежий) кэш не будет тронут.' -ForegroundColor Yellow
    Write-Host 'После удаления при заходе на старый сервер ресурсы скачаются заново.' -ForegroundColor Yellow
    Write-Host ''

    $rows = @()
    $i = 1
    $total = [int64]0
    foreach ($d in $old) {
        Write-Host ('  Считаю ' + $d.Name + '...') -ForegroundColor Gray
        $size = Get-FolderSize -Path $d.FullName
        $total += $size
        $rows += [pscustomobject]@{
            Num   = $i
            Name  = $d.Name
            Size  = (Format-Bytes $size)
            Last  = $d.LastWriteTime.ToString('dd.MM.yyyy')
            Bytes = $size
        }
        $i++
    }

    $rows | Format-Table Num, Name, Size, Last -AutoSize | Out-Host
    Write-Host ('Итого: ' + (Format-Bytes $total)) -ForegroundColor White
    Write-Host ''

    if (-not (Confirm-Action 'Удалить все перечисленные старые кэши?')) {
        Write-Info 'Отмена.'
        return $false
    }

    $freed = [int64]0
    foreach ($row in $rows) {
        $path = Join-Path $GameInfo.CachePath $row.Name
        try {
            Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
            $freed += $row.Bytes
            Write-Ok ('Удалено: ' + $row.Name + ' (' + $row.Size + ')')
        } catch {
            Write-Warn ('Не удалось удалить ' + $row.Name + ': ' + $_.Exception.Message)
        }
    }

    Write-Ok ('Освобождено: ' + (Format-Bytes $freed))
    return $true
}
