#requires -version 5.1
# Majestic Optimizer - portable ZIP builder.

$ErrorActionPreference = 'Continue'

if (-not (Get-Command Write-Step -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Common.ps1')
}

function New-PortableZip {
    Write-Step 'Подготовка ZIP для передачи'

    $stage = Join-Path $env:TEMP ('MajesticOptimizer-portable-' + $PID)
    try {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
        New-Item -ItemType Directory -Path (Join-Path $stage 'core') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $stage 'docs') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $stage 'nvidia') -Force | Out-Null

        foreach ($file in @('Start.bat', 'Restore.bat', 'WindowsDebloat.bat', 'WindowsDebloatRestore.bat', 'Guardian.bat', 'GuardianRestore.bat', 'Uninstall.bat', 'README.md', 'README_EN.md', 'README.txt', 'CHANGELOG.md', 'VERSION.txt', 'LICENSE')) {
            $src = Join-Path $script:RootDir $file
            if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination $stage -Force }
        }

        Get-ChildItem -LiteralPath (Join-Path $script:RootDir 'core') -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $stage 'core') -Force }

        Get-ChildItem -LiteralPath (Join-Path $script:RootDir 'docs') -File -ErrorAction SilentlyContinue |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $stage 'docs') -Force }

        Get-ChildItem -LiteralPath (Join-Path $script:RootDir 'nvidia') -File -ErrorAction SilentlyContinue |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $stage 'nvidia') -Force }

        $zip = Join-Path $script:RootDir ('MajesticOptimizer-v' + $script:ToolVersion + '-portable.zip')
        try {
            Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force -ErrorAction Stop
        } catch {
            $zip = Join-Path ([Environment]::GetFolderPath('Desktop')) ('MajesticOptimizer-v' + $script:ToolVersion + '-portable.zip')
            Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force -ErrorAction Stop
        }

        Write-Ok ('ZIP готов: ' + $zip)
        Write-Info 'В архив не входят backups/logs: личные данные не утекут.'
        Write-Info 'Передавай другу ZIP. Ему нужно запустить Start.bat от администратора.'
    } catch {
        Write-Err ('Не удалось собрать ZIP: ' + $_.Exception.Message)
    } finally {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
    }
}
