#requires -version 5.1
# Majestic Optimizer - Guardian tray icon helpers.

$ErrorActionPreference = 'Continue'

function Initialize-GuardianTrayNative {
    if (-not ([System.Management.Automation.PSTypeName]'GuardianTrayNative').Type) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class GuardianTrayNative {
    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr handle);
}
"@
    }
}

function New-GuardianTrayIconFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$HtmlColor
    )

    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap -ArgumentList 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.Clear([System.Drawing.Color]::Transparent)

        $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 15, 19, 27))
        try { $g.FillEllipse($bg, 1, 1, 30, 30) } finally { $bg.Dispose() }

        $accent = [System.Drawing.ColorTranslator]::FromHtml($HtmlColor)
        $pen = New-Object System.Drawing.Pen($accent, 3)
        try { $g.DrawEllipse($pen, 2, 2, 28, 28) } finally { $pen.Dispose() }

        $font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        try {
            $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
            try {
                $fmt = New-Object System.Drawing.StringFormat
                try {
                    $fmt.Alignment = [System.Drawing.StringAlignment]::Center
                    $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center
                    $rect = New-Object System.Drawing.RectangleF(0, 0, 32, 32)
                    $g.DrawString('M', $font, $brush, $rect, $fmt)
                } finally { $fmt.Dispose() }
            } finally { $brush.Dispose() }
        } finally { $font.Dispose() }
    } finally {
        $g.Dispose()
    }

    $hicon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hicon)
    try {
        $stream = [System.IO.File]::Create($Path)
        try { $icon.Save($stream) } finally { $stream.Dispose() }
    } finally {
        $icon.Dispose()
        [GuardianTrayNative]::DestroyIcon($hicon) | Out-Null
        $bmp.Dispose()
    }
}

function Initialize-GuardianTrayIcons {
    param([Parameter(Mandatory = $true)][string]$DataDir)

    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Initialize-GuardianTrayNative

    $dir = Join-Path $DataDir 'tray'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null

    $colors = @{
        idle    = '#3DDC84'
        session = '#FFC857'
        paused  = '#8A94A6'
        error   = '#FF5C5C'
    }

    $icons = @{}
    foreach ($state in @('idle', 'session', 'paused', 'error')) {
        $path = Join-Path $dir ($state + '.ico')
        if (-not (Test-Path -LiteralPath $path)) {
            New-GuardianTrayIconFile -Path $path -HtmlColor $colors[$state]
        }
        try {
            $icons[$state] = New-Object System.Drawing.Icon -ArgumentList $path
        } catch {
            Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
            New-GuardianTrayIconFile -Path $path -HtmlColor $colors[$state]
            $icons[$state] = New-Object System.Drawing.Icon -ArgumentList $path
        }
    }
    return $icons
}

function Get-GuardianTrayInfo {
    param([string]$State)

    switch ($State) {
        'session' {
            return [pscustomobject]@{
                Icon   = 'session'
                Text   = 'Majestic Guardian: сессия активна'
                Status = 'Статус: игровая сессия'
            }
        }
        'paused' {
            return [pscustomobject]@{
                Icon   = 'paused'
                Text   = 'Majestic Guardian: пауза'
                Status = 'Статус: пауза'
            }
        }
        'error' {
            return [pscustomobject]@{
                Icon   = 'error'
                Text   = 'Majestic Guardian: ошибка'
                Status = 'Статус: ошибка'
            }
        }
        default {
            return [pscustomobject]@{
                Icon   = 'idle'
                Text   = 'Majestic Guardian: следит за GTA5'
                Status = 'Статус: следит'
            }
        }
    }
}

function Set-GuardianTrayVisual {
    param(
        [Parameter(Mandatory = $true)]$Tray,
        [Parameter(Mandatory = $true)]$Icons,
        [Parameter(Mandatory = $true)][string]$State,
        [bool]$Paused = $false,
        [bool]$SessionActive = $false
    )

    $info = Get-GuardianTrayInfo -State $State
    try {
        if ($Icons.ContainsKey($info.Icon)) {
            $Tray.NotifyIcon.Icon = $Icons[$info.Icon]
        }
        $Tray.NotifyIcon.Text = $info.Text
        if ($Tray.StatusItem) { $Tray.StatusItem.Text = $info.Status }
        if ($Tray.PauseItem) {
            $Tray.PauseItem.Text = if ($Paused) { 'Продолжить' } else { 'Пауза' }
        }
        if ($Tray.RestoreItem) {
            $Tray.RestoreItem.Enabled = $SessionActive
        }
    } catch { }
}

function Wait-GuardianTrayTick {
    param(
        $Tray,
        [int]$Milliseconds = 3000
    )

    if (-not $Tray -or -not $Tray.NotifyIcon) {
        Start-Sleep -Milliseconds $Milliseconds
        return
    }

    $end = (Get-Date).AddMilliseconds($Milliseconds)
    while ((Get-Date) -lt $end) {
        try { [System.Windows.Forms.Application]::DoEvents() } catch { }
        Start-Sleep -Milliseconds 100
    }
}

function Remove-GuardianTray {
    param($Tray, $Icons)

    if ($Tray -and $Tray.NotifyIcon) {
        try { $Tray.NotifyIcon.Visible = $false } catch { }
        try { $Tray.NotifyIcon.Dispose() } catch { }
    }
    if ($Icons) {
        foreach ($icon in @($Icons.Values)) {
            try { $icon.Dispose() } catch { }
        }
    }
}
