#requires -version 5.1
# Majestic Optimizer - GitHub auto-update: release check, rollback of old changes, file replacement.
# Works from any older version: the latest release ZIP replaces the app files as a whole.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Log -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}
if (-not (Get-Command Invoke-Restore -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Restore.ps1')
}

$script:UpdateRepo = 'kisslovecraft/majestic-optimizer'
$script:UpdateGuardianTaskName = 'MajesticOptimizerGuardian'

# ---------------------------------------------------------------------------
# Version helpers
# ---------------------------------------------------------------------------

function ConvertTo-AppVersion {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $clean = ($Text.Trim() -replace '^[vV]', '')
    $core = ($clean -split '[-+]', 2)[0]
    if ($core -notmatch '^\d+(\.\d+){0,3}$') { return $null }
    $parts = @($core.Split('.'))
    while ($parts.Count -lt 3) { $parts += '0' }
    try { return [version]($parts -join '.') } catch { return $null }
}

function Compare-AppVersion {
    param([string]$Left, [string]$Right)
    $l = ConvertTo-AppVersion -Text $Left
    $r = ConvertTo-AppVersion -Text $Right
    if ($null -eq $l -or $null -eq $r) { return $null }
    return $l.CompareTo($r)
}

# ---------------------------------------------------------------------------
# GitHub release helpers
# ---------------------------------------------------------------------------

function Get-LatestAppRelease {
    param([int]$TimeoutSec = 15)

    try {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        } catch { }

        $headers = @{
            'User-Agent' = 'MajesticOptimizer/' + $script:ToolVersion
            'Accept'     = 'application/vnd.github+json'
        }
        $uri = 'https://api.github.com/repos/' + $script:UpdateRepo + '/releases/latest'
        $rel = Invoke-RestMethod -Uri $uri -Headers $headers -TimeoutSec $TimeoutSec -ErrorAction Stop
        if (-not $rel -or -not $rel.tag_name) { return $null }
        return $rel
    } catch {
        Write-Log ('Update: GitHub check failed: ' + $_.Exception.Message)
        return $null
    }
}

function Get-AppUpdateAsset {
    param($Release)
    if (-not $Release -or -not $Release.assets) { return $null }

    $assets = @($Release.assets) | Where-Object { $_.name -and (-not $_.state -or $_.state -eq 'uploaded') }
    $zip = $assets | Where-Object { $_.name -match '^MajesticOptimizer-v.*-portable\.zip$' } | Select-Object -First 1
    if (-not $zip) { $zip = $assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1 }
    if (-not $zip) { return $null }

    $expected = $null
    if ($zip.digest -and ([string]$zip.digest -match '^sha256:([0-9a-fA-F]{64})$')) {
        $expected = $Matches[1].ToUpperInvariant()
    }
    if (-not $expected -and $Release.body) {
        if ([string]$Release.body -match '(?im)^\s*SHA256\s*[:\-]\s*([0-9a-fA-F]{64})\s*$') {
            $expected = $Matches[1].ToUpperInvariant()
        }
    }

    $size = 0
    try { $size = [int64]$zip.size } catch { $size = 0 }

    return [pscustomobject]@{
        Name   = [string]$zip.name
        Url    = [string]$zip.browser_download_url
        Size   = $size
        Sha256 = $expected
    }
}

function Expand-AppUpdateZip {
    param(
        [Parameter(Mandatory = $true)][string]$ZipPath,
        [Parameter(Mandatory = $true)][string]$Destination,
        [Parameter(Mandatory = $true)][string]$ExpectedVersion
    )

    Expand-Archive -LiteralPath $ZipPath -DestinationPath $Destination -Force -ErrorAction Stop

    foreach ($required in @('VERSION.txt', 'Start.bat', 'core\Main.ps1', 'core\Common.ps1')) {
        if (-not (Test-Path -LiteralPath (Join-Path $Destination $required))) {
            throw ('в архиве нет ' + $required)
        }
    }

    $versionLine = [string](Get-Content -LiteralPath (Join-Path $Destination 'VERSION.txt') -Encoding UTF8 -TotalCount 1)
    if ($versionLine -notmatch 'Majestic Optimizer\s+([0-9][0-9A-Za-z\.\-]*)') {
        throw 'не удалось прочитать версию из VERSION.txt'
    }
    $fileVersion = $Matches[1].Trim()
    $cmp = Compare-AppVersion -Left $fileVersion -Right $ExpectedVersion
    if ($null -eq $cmp -or $cmp -ne 0) {
        throw ('версия в VERSION.txt (' + $fileVersion + ') не совпадает с релизом (' + $ExpectedVersion + ')')
    }

    $commonText = Get-Content -LiteralPath (Join-Path $Destination 'core\Common.ps1') -Raw -Encoding UTF8
    $commonVersion = $null
    if ($commonText -match "ToolVersion\s*=\s*'([^']+)'") { $commonVersion = $Matches[1] }
    if (-not $commonVersion) { throw 'не найдена версия в core\Common.ps1' }
    $cmp2 = Compare-AppVersion -Left $commonVersion -Right $ExpectedVersion
    if ($null -eq $cmp2 -or $cmp2 -ne 0) {
        throw ('версия в core\Common.ps1 (' + $commonVersion + ') не совпадает с релизом (' + $ExpectedVersion + ')')
    }

    $parseErrors = @()
    Get-ChildItem -LiteralPath (Join-Path $Destination 'core') -Filter '*.ps1' -File -ErrorAction Stop | ForEach-Object {
        $tokens = $null
        $errs = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$errs)
        if ($errs -and $errs.Count -gt 0) {
            $parseErrors += ($_.Name + ': ' + $errs[0].Message + ' (строка ' + $errs[0].Extent.StartLineNumber + ')')
        }
    }
    if ($parseErrors.Count -gt 0) {
        throw ('ошибка синтаксиса в новом релизе: ' + $parseErrors[0])
    }

    return $true
}

# ---------------------------------------------------------------------------
# Rollback of everything applied by the old version
# ---------------------------------------------------------------------------

function Test-AppStatePendingFiles {
    # True when the backup folder still has state.json or a non-empty registry journal.
    # An empty journal alone is harmless (Restore closes a zero-change session by removing state.json).
    param([Parameter(Mandatory = $true)][string]$BackupDir)
    if (Test-Path -LiteralPath (Join-Path $BackupDir 'state.json')) { return $true }
    $journal = Join-Path $BackupDir 'registry-journal.json'
    if (Test-Path -LiteralPath $journal) {
        try {
            $raw = Get-Content -LiteralPath $journal -Raw -Encoding UTF8
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $obj = $raw | ConvertFrom-Json
                if ($obj -and $obj.Items -and @($obj.Items).Count -gt 0) { return $true }
            }
        } catch { return $false }
    }
    return $false
}

function Invoke-PreUpdateRollback {
    $issues = New-Object System.Collections.ArrayList
    $rolledBack = New-Object System.Collections.ArrayList
    $root = $script:RootDir
    $guardianTaskExisted = $false

    try {
        $task = Get-ScheduledTask -TaskName $script:UpdateGuardianTaskName -ErrorAction SilentlyContinue
        if ($task) { $guardianTaskExisted = $true }
    } catch { }

    # 1. Priority watcher (Boost).
    try {
        $dataRoot = if ($script:DataRoot) { $script:DataRoot } else { Join-Path $root 'data' }
        $boostPidPath = Join-Path $dataRoot 'boost.pid'
        if (Test-Path -LiteralPath $boostPidPath) {
            $rawPid = Get-Content -LiteralPath $boostPidPath -Raw -ErrorAction SilentlyContinue
            $boostProcId = 0
            if ([int]::TryParse(([string]$rawPid).Trim(), [ref]$boostProcId)) {
                $bp = Get-Process -Id $boostProcId -ErrorAction SilentlyContinue
                if ($bp) {
                    Stop-Process -Id $boostProcId -Force -ErrorAction SilentlyContinue
                    Write-Info 'Вотчер приоритета GTA5 остановлен.'
                    [void]$rolledBack.Add('boost')
                }
            }
            Remove-Item -LiteralPath $boostPidPath -Force -ErrorAction SilentlyContinue
        }
    } catch { }

    # 2. Guardian: stop task/processes, then restore its changes.
    $guardianBackups = Join-Path $root 'data\guardian\backups'
    $guardianActive = Test-AppStatePendingFiles -BackupDir $guardianBackups

    if ($guardianTaskExisted) {
        try { Stop-ScheduledTask -TaskName $script:UpdateGuardianTaskName -ErrorAction SilentlyContinue } catch { }
    }
    try {
        $guardianProcs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -match '^(powershell|pwsh)' -and
                $_.CommandLine -match '(?i)-File\s+["'']?[^"''\r\n]*core[\\/]Guardian\.ps1(?:["'']|\s|$)' -and
                $_.ProcessId -ne $PID
            })
        foreach ($gp in $guardianProcs) {
            Stop-Process -Id $gp.ProcessId -Force -ErrorAction SilentlyContinue
        }
    } catch { }

    if ($guardianActive) {
        $guardianScript = Join-Path $root 'core\Guardian.ps1'
        if (Test-Path -LiteralPath $guardianScript) {
            Write-Info 'Guardian: откат изменений...'
            try {
                $gpProc = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
                    '-File', ('"' + $guardianScript + '"'), '-Restore'
                ) -WindowStyle Hidden -PassThru -ErrorAction Stop
                if (-not $gpProc.WaitForExit(120000)) {
                    try { Stop-Process -Id $gpProc.Id -Force -ErrorAction SilentlyContinue } catch { }
                    throw 'Guardian -Restore не завершился за 120 сек'
                }
            } catch {
                Write-Warn ('Guardian: ошибка отката: ' + $_.Exception.Message)
            }
        } else {
            Write-Warn 'Guardian: скрипт отката не найден.'
        }

        if (Test-AppStatePendingFiles -BackupDir $guardianBackups) {
            [void]$issues.Add('Guardian')
        } else {
            Write-Ok 'Guardian: изменения возвращены.'
            [void]$rolledBack.Add('guardian')
        }
    }

    # 3. Main optimizer changes (session, tweaks, NVIDIA profile, GTA settings).
    $mainStatePath = if ($script:StatePath) { $script:StatePath } else { Join-Path $root 'data\backups\state.json' }
    $mainBackupDir = Split-Path -Parent $mainStatePath
    if (Test-AppStatePendingFiles -BackupDir $mainBackupDir) {
        Write-Info 'Main: откат изменений...'
        try {
            Invoke-Restore -NoConfirm -Silent | Out-Null
        } catch {
            Write-Warn ('Main: ошибка отката: ' + $_.Exception.Message)
        }
        if (Test-AppStatePendingFiles -BackupDir $mainBackupDir) {
            [void]$issues.Add('Main')
        } else {
            [void]$rolledBack.Add('main')
        }
    }

    # 4. Windows Debloat (separate journal in data\debloat).
    $debloatBackups = Join-Path $root 'data\debloat\backups'
    $debloatActive = Test-AppStatePendingFiles -BackupDir $debloatBackups
    if ($debloatActive) {
        $debloatScript = Join-Path $root 'core\WindowsDebloat.ps1'
        if (Test-Path -LiteralPath $debloatScript) {
            Write-Info 'Windows Debloat: откат изменений...'
            try {
                $dpProc = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
                    '-File', ('"' + $debloatScript + '"'), '-Restore', '-Silent'
                ) -WindowStyle Hidden -PassThru -ErrorAction Stop
                if (-not $dpProc.WaitForExit(120000)) {
                    try { Stop-Process -Id $dpProc.Id -Force -ErrorAction SilentlyContinue } catch { }
                    throw 'WindowsDebloat -Restore не завершился за 120 сек'
                }
            } catch {
                Write-Warn ('Windows Debloat: ошибка отката: ' + $_.Exception.Message)
            }
        } else {
            Write-Warn 'Windows Debloat: скрипт отката не найден.'
        }

        if (Test-AppStatePendingFiles -BackupDir $debloatBackups) {
            [void]$issues.Add('Debloat')
        } else {
            Write-Ok 'Windows Debloat: изменения возвращены.'
            [void]$rolledBack.Add('debloat')
        }
    }

    return [pscustomobject]@{
        Ok                  = ($issues.Count -eq 0)
        Issues              = @($issues)
        RolledBack          = @($rolledBack)
        GuardianTaskExisted = $guardianTaskExisted
    }
}

# ---------------------------------------------------------------------------
# File replacement
# ---------------------------------------------------------------------------

function New-AppBackupZip {
    param(
        [Parameter(Mandatory = $true)][string]$RootDir,
        [Parameter(Mandatory = $true)][string]$BackupDir,
        [Parameter(Mandatory = $true)][string]$Label
    )

    if (-not (Test-Path -LiteralPath $BackupDir)) {
        New-Item -ItemType Directory -Path $BackupDir -Force -ErrorAction Stop | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $zip = Join-Path $BackupDir ('app-' + $Label + '-' + $stamp + '.zip')

    $items = @()
    foreach ($name in @('Start.bat', 'Restore.bat', 'WindowsDebloat.bat', 'WindowsDebloatRestore.bat', 'Guardian.bat', 'GuardianRestore.bat', 'Uninstall.bat', 'README.md', 'README_EN.md', 'README.txt', 'CHANGELOG.md', 'VERSION.txt', 'LICENSE', 'core', 'docs', 'nvidia')) {
        $p = Join-Path $RootDir $name
        if (Test-Path -LiteralPath $p) { $items += $p }
    }
    if ($items.Count -eq 0) { throw 'нет файлов для резервной копии' }

    Compress-Archive -Path $items -DestinationPath $zip -Force -ErrorAction Stop
    return $zip
}

function Copy-AppUpdatePayload {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$TargetDir
    )

    $base = [IO.Path]::GetFullPath($SourceDir).TrimEnd('\')
    $files = @(Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force -ErrorAction Stop)
    $newCore = @()
    $copied = 0

    foreach ($f in $files) {
        $rel = $f.FullName.Substring($base.Length).TrimStart('\')
        if (-not $rel) { continue }
        if ($rel -match '^(data|tools)(\\|$)') { continue }

        $dest = Join-Path $TargetDir $rel
        $destDir = Split-Path -Parent $dest
        if ($destDir -and -not (Test-Path -LiteralPath $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force -ErrorAction Stop | Out-Null
        }
        Copy-Item -LiteralPath $f.FullName -Destination $dest -Force -ErrorAction Stop
        $copied++
        if ($rel -match '^core\\([^\\]+\.ps1)$') { $newCore += $Matches[1] }
    }

    $removed = 0
    if ($newCore.Count -gt 0) {
        $coreDir = Join-Path $TargetDir 'core'
        Get-ChildItem -LiteralPath $coreDir -File -Filter '*.ps1' -ErrorAction SilentlyContinue | ForEach-Object {
            if ($newCore -notcontains $_.Name) {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                $removed++
            }
        }
    }

    return [pscustomobject]@{ Copied = $copied; RemovedStale = $removed }
}

# ---------------------------------------------------------------------------
# Update flow
# ---------------------------------------------------------------------------

function Invoke-AppUpdate {
    param(
        [Parameter(Mandatory = $true)]$Release,
        $Asset = $null,
        [switch]$Reinstall
    )

    $oldVersion = [string]$script:ToolVersion
    $tag = [string]$Release.tag_name
    $newVersion = ($tag -replace '^[vV]', '')
    $result = [pscustomobject]@{
        Success              = $false
        Status               = ''
        Message              = ''
        OldVersion           = $oldVersion
        NewVersion           = $newVersion
        BackupPath           = $null
        GuardianTaskExisted  = $false
        GuardianTaskRestarted = $false
        RolledBack           = @()
        Issues               = @()
    }

    if (-not (Test-Admin)) {
        $result.Status = 'error'
        $result.Message = 'Нужны права администратора. Запусти Start.bat.'
        return $result
    }

    foreach ($procName in @('GTA5', 'GTA5_Enhanced', 'Majestic Launcher', 'altv')) {
        if (Get-Process -Name $procName -ErrorAction SilentlyContinue) {
            $result.Status = 'game-running'
            $result.Message = 'Запущены GTA V / Majestic Launcher / altv. Закрой игру и лаунчер и повтори обновление.'
            return $result
        }
    }

    $cmp = Compare-AppVersion -Left $newVersion -Right $oldVersion
    if ($null -eq $cmp) {
        $result.Status = 'error'
        $result.Message = 'Не удалось сравнить версии: ' + $tag + ' и ' + $oldVersion
        return $result
    }
    if ($cmp -lt 0) {
        $result.Status = 'newer-installed'
        $result.Message = 'Установленная версия новее релиза на GitHub.'
        return $result
    }
    if ($cmp -eq 0 -and -not $Reinstall) {
        $result.Status = 'already-latest'
        $result.Message = 'Установлена последняя версия.'
        return $result
    }

    if (-not $Asset) { $Asset = Get-AppUpdateAsset -Release $Release }
    if (-not $Asset) {
        $result.Status = 'no-asset'
        $result.Message = 'В релизе на GitHub не найден ZIP-архив.'
        return $result
    }

    $tempDir = Join-Path ([IO.Path]::GetTempPath()) ('mo-update-' + [guid]::NewGuid().ToString('N'))
    $zipPath = Join-Path $tempDir 'update.zip'
    $stageDir = Join-Path $tempDir 'stage'
    $rollback = $null

    try {
        New-Item -ItemType Directory -Path $tempDir -Force -ErrorAction Stop | Out-Null
        Write-Info ('Скачиваю ' + $Asset.Name + ' (' + (Format-Bytes $Asset.Size) + ')...')
        $oldProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            } catch { }
            Invoke-WebRequest -Uri $Asset.Url -OutFile $zipPath -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop
        } finally {
            $ProgressPreference = $oldProgress
        }

        if (-not (Test-Path -LiteralPath $zipPath)) { throw 'архив не скачался' }
        $actualSize = (Get-Item -LiteralPath $zipPath).Length
        if ($Asset.Size -gt 0 -and $actualSize -ne $Asset.Size) {
            throw ('размер архива не совпал: ' + $actualSize + ' вместо ' + $Asset.Size)
        }
        $actualHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
        if ($Asset.Sha256 -and $actualHash -ne $Asset.Sha256) {
            throw ('SHA256 не совпал: ' + $actualHash)
        }
        if ($Asset.Sha256) {
            Write-Ok ('SHA256 архива проверен: ' + $actualHash)
        } else {
            Write-Warn ('SHA256 в релизе не указан; проверен размер и содержимое. Хеш: ' + $actualHash)
        }

        [void](Expand-AppUpdateZip -ZipPath $zipPath -Destination $stageDir -ExpectedVersion $newVersion)
        Write-Ok ('Архив проверен: v' + $newVersion + ', синтаксис скриптов в порядке.')
    } catch {
        $result.Status = 'download-failed'
        $result.Message = 'Не удалось скачать или проверить обновление: ' + $_.Exception.Message
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        return $result
    }

    try {
        Write-Step 'Откат применённых изменений старой версии'
        $rollback = Invoke-PreUpdateRollback
        $result.GuardianTaskExisted = [bool]$rollback.GuardianTaskExisted
        $result.RolledBack = @($rollback.RolledBack)

        if (-not $rollback.Ok) {
            $result.Status = 'rollback-failed'
            $result.Issues = @($rollback.Issues)
            $result.Message = 'Не удалось полностью вернуть изменения старой версии: ' + (@($rollback.Issues) -join ', ') + '. Файлы программы не изменены. Запусти Restore.bat / GuardianRestore.bat / WindowsDebloatRestore.bat и повтори.'
            if ($rollback.GuardianTaskExisted) {
                try {
                    Start-ScheduledTask -TaskName $script:UpdateGuardianTaskName -ErrorAction Stop
                    $result.GuardianTaskRestarted = $true
                } catch { }
            }
            return $result
        }
        Write-Ok 'Изменения старой версии возвращены.'

        $backupDir = if ($script:BackupDir) { $script:BackupDir } else { Join-Path $script:RootDir 'data\backups' }
        try {
            $backupPath = New-AppBackupZip -RootDir $script:RootDir -BackupDir $backupDir -Label ('before-update-' + $oldVersion)
            $result.BackupPath = $backupPath
            Write-Info ('Резервная копия файлов: ' + $backupPath)
        } catch {
            throw ('не удалось создать резервную копию файлов: ' + $_.Exception.Message)
        }

        try {
            $copyInfo = Copy-AppUpdatePayload -SourceDir $stageDir -TargetDir $script:RootDir
        } catch {
            $restoreOk = $false
            try {
                if ($result.BackupPath -and (Test-Path -LiteralPath $result.BackupPath)) {
                    Expand-Archive -LiteralPath $result.BackupPath -DestinationPath $script:RootDir -Force -ErrorAction Stop
                    $restoreOk = $true
                }
            } catch { }
            $msg = 'Не удалось заменить файлы: ' + $_.Exception.Message
            if ($restoreOk) { $msg += ' Старые файлы восстановлены из резервной копии.' }
            else { $msg += ' Резервная копия: ' + $result.BackupPath }
            throw $msg
        }

        if ($rollback.GuardianTaskExisted) {
            try {
                Start-ScheduledTask -TaskName $script:UpdateGuardianTaskName -ErrorAction Stop
                $result.GuardianTaskRestarted = $true
            } catch {
                Write-Warn ('Guardian-задача не перезапущена: ' + $_.Exception.Message)
            }
        }

        $result.Success = $true
        $result.Status = 'updated'
        $result.Message = 'Обновление установлено: v' + $oldVersion + ' -> v' + $newVersion + '. Заменено файлов: ' + $copyInfo.Copied + '.'
        Write-Log ('Update applied: ' + $oldVersion + ' -> ' + $newVersion + '; copied=' + $copyInfo.Copied + '; removedStale=' + $copyInfo.RemovedStale + '; guardianRestarted=' + $result.GuardianTaskRestarted)
        return $result
    } catch {
        if ($rollback -and $rollback.GuardianTaskExisted -and -not $result.GuardianTaskRestarted) {
            try {
                Start-ScheduledTask -TaskName $script:UpdateGuardianTaskName -ErrorAction SilentlyContinue
                $result.GuardianTaskRestarted = $true
            } catch { }
        }
        $result.Status = 'error'
        $result.Message = $_.Exception.Message
        Write-Log ('Update error: ' + $_.Exception.Message)
        return $result
    } finally {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Show-AppUpdateResult {
    param(
        [Parameter(Mandatory = $true)]$Result,
        [switch]$ExitIfNoRestart
    )

    if ($Result.Success) {
        Write-Host ''
        Write-Ok $Result.Message
        if ($Result.BackupPath) { Write-Info ('Резервная копия старых файлов: ' + $Result.BackupPath) }
        if ($Result.RolledBack -and $Result.RolledBack.Count -gt 0) {
            $labels = @{ boost = 'вотчер приоритета'; guardian = 'Guardian'; main = 'main-сессия'; debloat = 'Windows Debloat' }
            $names = @($Result.RolledBack | ForEach-Object {
                $key = [string]$_
                if ($labels.ContainsKey($key)) { $labels[$key] } else { $key }
            })
            Write-Info ('Возвращено перед обновлением: ' + ($names -join ', '))
        }
        if ($Result.GuardianTaskExisted) {
            if ($Result.GuardianTaskRestarted) { Write-Info 'Guardian-задача запущена заново (уже на новой версии).' }
            else { Write-Warn 'Guardian-задача не перезапустилась: Start.bat -> 14 -> 1.' }
        }
        Write-Info 'Данные (data) и скачанный NPI (tools) сохранены.'
        Write-Host ''
        if (Confirm-Action 'Перезапустить Majestic Optimizer сейчас?' -DefaultYes) {
            try {
                Start-Process -FilePath (Join-Path $script:RootDir 'Start.bat') -WorkingDirectory $script:RootDir
                Start-Sleep -Milliseconds 500
            } catch {
                Write-Warn ('Не удалось перезапустить автоматически: ' + $_.Exception.Message)
                return $false
            }
            exit 0
        }
        Write-Warn 'Перезапусти Start.bat вручную, чтобы работать в новой версии.'
        if ($ExitIfNoRestart) { exit 0 }
        return $true
    }

    switch ($Result.Status) {
        'already-latest'   { Write-Ok $Result.Message }
        'newer-installed'  { Write-Ok $Result.Message }
        'game-running'     { Write-Warn $Result.Message }
        'rollback-failed'  { Write-Err $Result.Message }
        default            { Write-Err $Result.Message }
    }
    return $false
}

# ---------------------------------------------------------------------------
# Startup check and menu action
# ---------------------------------------------------------------------------

function Invoke-StartupUpdateCheck {
    if ($env:MAJESTIC_OPTIMIZER_NO_UPDATE -eq '1') { return }
    if (-not (Test-Admin)) { return }

    $rel = Get-LatestAppRelease -TimeoutSec 8
    if (-not $rel) { return }

    $latest = [string]$rel.tag_name
    $cmp = Compare-AppVersion -Left $latest -Right $script:ToolVersion
    if ($null -eq $cmp -or $cmp -le 0) { return }

    $asset = Get-AppUpdateAsset -Release $rel
    Write-Host ''
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ('  ДОСТУПНО ОБНОВЛЕНИЕ: ' + $latest + ' (установлено v' + $script:ToolVersion + ')') -ForegroundColor Yellow
    Write-Host '============================================================' -ForegroundColor DarkCyan
    if (-not $asset) {
        Write-Warn 'В релизе на GitHub нет ZIP-архива. Проверь вручную: Start.bat -> 8 -> 15.'
        return
    }
    Write-Host ('Архив: ' + $asset.Name + ' (' + (Format-Bytes $asset.Size) + ')') -ForegroundColor Gray
    Write-Host 'Перед обновлением все применённые изменения старой версии будут возвращены,' -ForegroundColor Gray
    Write-Host 'затем файлы программы заменятся на новую версию. data\ и tools\ сохраняются.' -ForegroundColor Gray
    Write-Host 'GTA V и Majestic Launcher должны быть закрыты.' -ForegroundColor Gray
    Write-Host ''
    if (-not (Confirm-Action ('Обновить до ' + $latest + ' сейчас?') -DefaultYes)) {
        Write-Info 'Обновление отложено. Проверить снова: Start.bat -> 8 -> 15.'
        Start-Sleep -Milliseconds 900
        return
    }

    $result = Invoke-AppUpdate -Release $rel -Asset $asset
    [void](Show-AppUpdateResult -Result $result -ExitIfNoRestart)
    if (-not $result.Success) { Pause-Menu }
}

function Invoke-UpdateCheck {
    Write-Step 'Проверка обновлений GitHub'
    $rel = Get-LatestAppRelease -TimeoutSec 15
    if (-not $rel) {
        Write-Warn 'Не удалось проверить обновления: GitHub недоступен или нет сети.'
        Pause-Menu
        return
    }

    $latest = [string]$rel.tag_name
    $cmp = Compare-AppVersion -Left $latest -Right $script:ToolVersion
    Write-Info ('Установлено: v' + $script:ToolVersion)
    Write-Info ('На GitHub: ' + $latest + ' (' + ([string]$rel.published_at) + ')')

    if ($null -eq $cmp) {
        Write-Warn ('Не удалось разобрать версию релиза: ' + $latest)
        Pause-Menu
        return
    }
    if ($cmp -lt 0) {
        Write-Ok 'Установленная версия новее последнего релиза на GitHub.'
        Pause-Menu
        return
    }
    if ($cmp -eq 0) {
        Write-Ok 'Установлена последняя версия.'
        if (Confirm-Action 'Переустановить файлы из релиза (repair)?') {
            $result = Invoke-AppUpdate -Release $rel -Reinstall
            [void](Show-AppUpdateResult -Result $result)
        }
        Pause-Menu
        return
    }

    $asset = Get-AppUpdateAsset -Release $rel
    Write-Warn ('Доступно обновление: ' + $latest + ' (установлено v' + $script:ToolVersion + ').')
    Write-Info 'Можно обновиться сразу с любой старой версии: архив релиза заменяет файлы целиком.'
    if (-not $asset) {
        Write-Warn 'В релизе нет ZIP-архива.'
        if ($rel.html_url -and (Confirm-Action 'Открыть страницу релиза?' -DefaultYes)) { Start-Process $rel.html_url }
        Pause-Menu
        return
    }
    Write-Info ('Файл: ' + $asset.Name + ' (' + (Format-Bytes $asset.Size) + ')')
    if ($asset.Sha256) { Write-Info ('SHA256: ' + $asset.Sha256) }

    if ($rel.body) {
        $notes = ([string]$rel.body -replace "`r", '').Trim()
        if ($notes.Length -gt 1400) { $notes = $notes.Substring(0, 1400) + '...' }
        Write-Host ''
        Write-Host 'Что нового:' -ForegroundColor Cyan
        ($notes -split "`n") | ForEach-Object { Write-Host ('  ' + $_) -ForegroundColor Gray }
        Write-Host ''
    }

    Write-Host 'Перед заменой файлов все применённые изменения старой версии будут возвращены' -ForegroundColor Yellow
    Write-Host '(main-сессия, Guardian, Windows Debloat, NVIDIA-профиль, настройки GTA).' -ForegroundColor Yellow
    Write-Host 'data\ и tools\ (NPI) сохраняются. Игра и лаунчер должны быть закрыты.' -ForegroundColor Gray
    Write-Host ''
    if (-not (Confirm-Action ('Скачать и установить ' + $latest + '?') -DefaultYes)) {
        Write-Info 'Обновление отменено.'
        Pause-Menu
        return
    }

    $result = Invoke-AppUpdate -Release $rel -Asset $asset
    [void](Show-AppUpdateResult -Result $result)
    Pause-Menu
}
