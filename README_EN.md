# Majestic Optimizer 1.3.0 (English quick guide)

Portable Windows 10/11 optimizer for **GTA 5 Legacy / Majestic RP**. The UI is Russian; this file explains the main modes.

> This is not a “300 FPS” miracle. Majestic is CPU-bound: server scripts, custom assets and 100+ players. Expect +5–25%, fewer stutters and better 1% lows.

**1.3.0:** fixed phantom vehicle control (car steering its wheels and reversing by itself) on keyboard + mouse. The real cause was raising `GTA5.exe` process priority to **High** (Guardian did it on every launch, the Boost watcher on demand): on a weak CPU High priority starves input/USB handling, so keys stick or fire by themselves. Priority is no longer raised anywhere; Guardian resets `High → Normal` if an old watcher/shortcut set it, the legacy Boost watcher is stopped and disabled, and `Win32PrioritySeparation=38` is no longer applied automatically (manual item `8 → 8` only). Unified log: every event (main, Guardian, debloat, restore, update) goes to one persistent file `data\guardian\logs\guardian.log` with date and time; Guardian tray → “Open log” opens it. It rotates to `guardian.old.log` above 4 MB.

**1.2.9:** fixed phantom vehicle control (steering wheels turning and car reversing by itself) with a gamepad. Xbox services (`XblAuthManager`, `XblGameSave`, `XboxNetApiSvc`, `XboxGipSvc`) are no longer disabled automatically in Game Session or Maximum: stopping `XboxGipSvc` breaks Xbox controller input, so GTA V receives a constant phantom stick/trigger. They remain only in the manual services menu (`8 → 1`) with a warning. Keyboard/mouse settings were never touched.

**1.2.8:** safer background process handling. Guardian watcher detection now matches only a real `-File ...\core\Guardian.ps1` launch in Guardian menu, Uninstall and the updater, so unrelated PowerShell processes that merely mention `Guardian.ps1` are never touched. The Boost priority watcher is stopped only when the PID in `boost.pid` really belongs to `Boost.ps1 -Watch`; stale/recycled PIDs no longer risk killing an unrelated process. `Uninstall.bat` now also stops the Boost watcher, and stopping waits for processes to actually exit. The manual update screen shows the release date in local time.

**1.2.7:** GitHub auto-update. Every launch checks the latest release and offers an update if it is newer (manual: `8 → 15`). **Before replacing files, every change applied by the old version is rolled back** (main session, Guardian, Windows Debloat, NVIDIA profile, GTA settings, Boost watcher). The app files are then replaced as a whole from the release ZIP with SHA256 verification, so the update works even from a very old version that skipped many releases and commits. `data\` and `tools\` are preserved, the Guardian task is restarted, and the app offers to restart.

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
- applies a no-reboot session on launch; does **not** raise GTA5 priority (High priority breaks input);
- waits 60 seconds after GTA5 exits and restores everything;
- if the game restarts, restore is cancelled;
- shows a tray icon: green — watching, yellow — session active, gray — paused;
- own `data\guardian` journal; `GuardianRestore.bat` is the emergency rollback;
- one persistent log for everything: `data\guardian\logs\guardian.log` (tray → “Open log”).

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

## Auto-update (GitHub)

- Checked automatically on every `Start.bat` launch; manual check/install: `8 → 15`.
- Downloads `MajesticOptimizer-vX.Y.Z-portable.zip`, verifies size, SHA256 (GitHub asset digest; fallback — release notes), `VERSION.txt`, `core\Common.ps1` and PowerShell syntax of every `core\*.ps1`.
- Before touching app files it stops the Guardian task/processes and the Boost watcher, then rolls back main, Guardian and Windows Debloat changes. If any rollback step fails, the update is aborted and files stay untouched.
- Replaces all app files from the release ZIP (stale `core\*.ps1` removed); `data\` and `tools\` are never touched. A backup of the old files is saved to `data\backups\app-before-update-<version>-<date>.zip`.
- Restarts the Guardian scheduled task if it was installed and offers to restart the app.
- Works from any older version in one step — skipped releases/commits do not matter. GTA V and Majestic Launcher must be closed.

## Restore / uninstall

- `Restore.bat` — main optimizer rollback.
- `GuardianRestore.bat` — Guardian rollback.
- `WindowsDebloatRestore.bat` — debloat rollback.
- `Uninstall.bat` — stop Guardian, restore main/debloat, optionally remove data.
- `Start.bat` → `8 → 14` — selective rollback (GTA/NVIDIA/services/power/Defender) and a “before → after” change report.
- `Start.bat` → `8 → 15` — check GitHub and install the latest update (or repair/reinstall the current release).

## Safety

No game files or anti-cheat modifications. No Windows Update/Defender real-time disabling by default. System tweaks are reversible; use at your own risk.
