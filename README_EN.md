# Majestic Optimizer 1.2.6 (English quick guide)

Portable Windows 10/11 optimizer for **GTA 5 Legacy / Majestic RP**. The UI is Russian; this file explains the main modes.

> This is not a “300 FPS” miracle. Majestic is CPU-bound: server scripts, custom assets and 100+ players. Expect +5–25%, fewer stutters and better 1% lows.

**1.2.6:** the NVIDIA driver profile is now applied automatically. The tool downloads the pinned official NVIDIA Profile Inspector release (3.0.2.1) from GitHub, verifies its SHA256, installs it into `tools\nvidiaProfileInspector`, and imports `nvidia\GTA5-Majestic.nip`. Game Session and Maximum ask for confirmation; Guardian downloads and applies it silently. NPI is still not bundled in the ZIP.

**1.2.5:** the Guardian tray icon turns red when applying or restoring a session fails, and returns to green/yellow/gray after a successful action.

**1.2.4:** Guardian has a tray icon: green — watching, yellow — game session active, gray — paused, red — error. Right-click for menu, pause/resume, restore now and log. The icon exists only while Guardian is actually running.

**1.2.3:** Guardian is built into `Start.bat` (item **14**); its menu returns to the main menu instead of closing the app. Windows Debloat stays separate.

**1.2.2:** `majestic.json` is written without a BOM, so Majestic Launcher keeps all keys instead of resetting the config; `DX_Version` is no longer forced to DirectX 10.

## Quick start

1. Close GTA V and Majestic Launcher.
2. Run `Start.bat` as administrator (UAC).
3. Press **Enter** for **Game Session** (temporary, no reboot) or choose a mode below.
4. Launch Majestic, play.
5. After the game: `9. Return as it was` or `Restore.bat`.

## Modes

- **1 — Game Session (default):** temporary Windows/GTA optimization. No HAGS/VBS/Hyper-V changes, no reboot, Docker/WSL keep working. Restores automatically/manually.
- **13 — Permanent Maximum:** adds HAGS and disables VBS/Hyper-V/Memory Integrity/Credential Guard. Requires reboot; WSL2/Docker/Sandbox/Android stop working until `Restore.bat` + reboot.
- **12 — Safe optimization:** no VBS/Hyper-V, services or global FSO.
- **4 → 6 — Majestic Reduce:** AF=0, smaller replay buffer, `heapSize=2048`, Discord RPC off. Does **not** change resolution, refresh rate, window mode, VSync or DirectX version. Keeps all other launcher keys and writes `majestic.json` without a BOM. No game-file mods.

## Guardian (hidden auto-pilot)

Run `Start.bat` → `14` (or `Guardian.bat`) → `1. Enable`:

- installs a hidden scheduled task at logon with highest privileges;
- watches Majestic Launcher / GTA5;
- applies a no-reboot session on launch, sets GTA5 priority High;
- waits 60 seconds after GTA5 exits and restores everything;
- if the game restarts, restore is cancelled;
- shows a tray icon: green — watching, yellow — session active, gray — paused;
- own `data\guardian` journal; `GuardianRestore.bat` is the emergency rollback.

Menu options: status, history (FPS/time/server plus per-server summary), soft/aggressive mode, pause, open log, uninstall.

Tray: right-click for open menu, pause/resume, restore now, open log; double-click opens the menu. If the icon is missing, Guardian is not running (`Start.bat` → `14` → `1`). Windows may hide new icons in the overflow area — drag it onto the taskbar to keep the status visible.

## Windows Debloat (separate)

`WindowsDebloat.bat` auto-detects Windows 10/11, disables telemetry/ads/Copilot/widgets/Bing/Cortana, telemetry services and scheduled tasks. Optional aggressive: Windows Search, SysMain, Xbox services.

It has its **own** `data\debloat` journal and `WindowsDebloatRestore.bat`. It does not touch Defender, Windows Update, audio, network or printing.

## Diagnostics

`Start.bat` → `7. Diagnostics`:

- full hardware/FPS/settings report;
- 60-second CPU/GPU/FPS sample;
- Majestic log analyzer (top errors and warnings);
- Game-Ready Check;
- Smart Auto-Tune (CPU/GPU/VRAM verdict);
- diagnostic ZIP for support.

## NVIDIA (automatic)

`nvidia\GTA5-Majestic.nip` contains Power max, Low Latency Ultra, VSync off, High performance, Shader Cache 10 GB. The tool now does everything itself:

1. In Game Session or Maximum, accept “Download NPI from GitHub (~0.4 MB) and apply the GTA5 profile?”.
2. It downloads the pinned official **NPI 3.0.2.1**, verifies the ZIP SHA256, extracts it to `tools\nvidiaProfileInspector` and imports the `.nip`.
3. Guardian does this silently on the first game session if NPI is missing.
4. Manually: `8 → 13 → 1`.

NPI needs .NET Framework 4.8 (included in current Windows 10/11) and administrator rights. It is not bundled: it is downloaded only from Orbmu2k’s GitHub releases and verified. The profile is written to the same driver database as NVIDIA Control Panel, so it shows under “Manage 3D settings”; NVIDIA App may not expose every hidden setting. Don’t press **Optimize** in NVIDIA App after applying — re-apply the profile instead. After a driver update the profile may reset; the next session or Guardian will apply it again.

## Restore / uninstall

- `Restore.bat` — main optimizer rollback.
- `GuardianRestore.bat` — Guardian rollback.
- `WindowsDebloatRestore.bat` — debloat rollback.
- `Uninstall.bat` — stop Guardian, restore main/debloat, optionally remove data.
- `Start.bat` → `8 → 14` — selective rollback (GTA/NVIDIA/services/power/Defender) and a “before → after” change report.
- `Start.bat` → `8 → 15` — check for updates on GitHub.

## Safety

No game files or anti-cheat modifications. No Windows Update/Defender real-time disabling by default. System tweaks are reversible; use at your own risk.
