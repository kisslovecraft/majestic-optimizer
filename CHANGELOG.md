# Changelog

## 1.3.0 - 2026-12-14

- Fixed phantom vehicle control on keyboard + mouse: the car steering its wheels and reversing by itself was caused by raising `GTA5.exe` to High process priority. High priority starves USB/input handling on weak CPUs. Guardian no longer sets priority High; it resets `High`/`Realtime` back to `Normal` if a legacy watcher or shortcut set it.
- The legacy Boost priority watcher is disabled (`Boost.ps1 -Watch` exits immediately), removed from the Boost menu and stopped automatically by `Start.bat` and Guardian at startup.
- `Win32PrioritySeparation=38` is no longer applied automatically in Game Session / Safe / Maximum; it remains a manual item (`8 → 8`) with a warning.
- Unified persistent log for the whole tool: `data\guardian\logs\guardian.log` (main, Guardian, debloat, restore and update children all append there) with full date and time; rotated to `guardian.old.log` above 4 MB. Guardian tray → “Open log” and Guardian menu → “Open log” open this file (fallback to the newest legacy `optimizer-*.log`).
- `Write-Log` retries appends to tolerate concurrent writers; `Stop-BoostWatcher` waits for process exit.

## 1.2.9 - 2026-12-14

- Fixed phantom vehicle control in GTA V (car steering its wheels and reversing by itself with no input) caused by the aggressive session disabling Xbox controller services, especially `XboxGipSvc`.
- `Invoke-AggressiveServices` no longer touches `XblAuthManager`, `XblGameSave`, `XboxNetApiSvc` or `XboxGipSvc` in Game Session and Maximum. Those services remain available only in the manual services menu (`8 → 1`) with an explicit warning.
- Updated docs and troubleshooting notes (gamepad drift check, how to restore Xbox services after an old-version session).

## 1.2.8 - 2026-12-14

- Guardian watcher process lookup is now exact (`-File ...\core\Guardian.ps1`) everywhere: Guardian menu, Uninstall and auto-update. Unrelated PowerShell processes whose command text merely mentions `Guardian.ps1` are not stopped.
- Boost priority watcher PID is validated against `Boost.ps1 -Watch` before stopping (in Update, Restore, Boost menu and Uninstall); stale or recycled PIDs never kill an unrelated process.
- `Uninstall.bat` now also stops the Boost priority watcher.
- Stopping Guardian/Boost processes waits until they actually exit (up to 5 seconds).
- Shared helpers added to `Common.ps1`: `Get-ProcessCommandLine`, `Get-GuardianWatcherProcesses`, `Stop-GuardianWatcherProcesses`, `Test-BoostWatcherProcess`, `Stop-AppBoostWatcherProcess`, `Wait-ProcessExit`.
- Manual update screen formats the release publish date in local time.

## 1.2.7 - 2026-12-14

- GitHub auto-update: the latest release is checked on every `Start.bat` launch, and manually via `8 → 15`.
- Before replacing any file, all changes applied by the old version are rolled back: Boost priority watcher stopped, Guardian task/processes stopped and its changes restored, main session/settings/NVIDIA profile restored, Windows Debloat restored. If any rollback step fails, the update is aborted and app files stay untouched.
- The update downloads the release ZIP, checks its size and SHA256 (GitHub asset digest, fallback to the release notes), verifies `VERSION.txt`, `core/Common.ps1` and PowerShell syntax of every `core/*.ps1`.
- App files are replaced as a whole from the release ZIP and stale `core/*.ps1` files are removed, so updating works from any old version even after skipping many releases/commits.
- `data/` and `tools/` are preserved. Old app files are backed up to `data/backups/app-before-update-<version>-<date>.zip`.
- The Guardian scheduled task is restarted after the update if it was installed; the app then offers to restart.
- Version comparison is numeric (`1.2.10 > 1.2.9`, `v` prefix stripped), not string equality. The current release can also be reinstalled (repair).

## 1.2.6 - 2026-12-14

- NVIDIA driver profile automation no longer requires a manual NPI download.
- The tool downloads the pinned official NVIDIA Profile Inspector 3.0.2.1 ZIP from GitHub, verifies its SHA256 and size, extracts it into `tools\nvidiaProfileInspector` and imports `nvidia\GTA5-Majestic.nip`.
- Game Session and Maximum offer the automatic NPI setup after the regular tweaks; Guardian performs it silently on the first game session when NPI is missing.
- NPI is still not bundled in the portable ZIP; only the official GitHub release is downloaded, and the pinned SHA256 is enforced.
- Added `.NET Framework 4.8` and NVIDIA GPU checks with clear messages. NPI always runs elevated because it requires administrator rights.

## 1.2.5 - 2026-12-14

- The Guardian tray icon turns red when the session apply or restore fails, and clears after a successful action.
- Tray state still distinguishes watching (green), active session (yellow) and paused (gray).

## 1.2.4 - 2026-12-14

- Guardian now shows a tray icon while the watcher is running: green (watching), yellow (game session active), gray (paused), red (error).
- The tray menu opens the Guardian menu, toggles pause, restores changes now (only when GTA5 is closed) and opens the latest log.
- Double-clicking the icon opens the Guardian menu. If the icon is absent, Guardian is not running.
- The icon is generated locally in `data\guardian\tray`; no binary assets are bundled.

## 1.2.3 - 2026-12-14

- Guardian is now built into `Start.bat`: main menu item **14** opens install/status/history/mode/pause/log/rollback. `Guardian.bat` remains a direct shortcut to the same menu.
- The Guardian menu now returns to the main menu instead of closing the whole optimizer.
- Windows Debloat remains a separate tool; its services/journal are not merged into `Start.bat`.
- Updated the menu hints and docs for the single-entry workflow.

## 1.2.2 - 2026-12-14

- Fixed `majestic.json` being reset by Majestic Launcher: the optimizer now writes it as UTF-8 **without BOM**. The launcher parses this file with `JSON.parse`; a BOM made it silently fall back to defaults and replace a 48-key config with 8 keys.
- `Majestic Reduce` no longer forces `DX_Version=0` (DirectX 10). The DirectX version is left untouched, so a previously forced DX10 setting does not come back after re-applying.
- `majestic.json` update preserves every existing launcher key and verifies the written file can be read back.
- `Restore` still returns the original `majestic.json` byte-for-byte.
- Verified Guardian rollback in a live GTA V session: state removed, power scheme and GTA settings restored, session recorded in history.

## 1.2.1 - 2026-12-13

Bug-fix patch after review:

- Diagnostic ZIP now separates `main-logs`, `guardian-logs`, `debloat-logs` and adds the latest `majestic-logs\client_*.log`; same-named files no longer overwrite each other.
- Cache Manager refuses to delete while GTA5 or Majestic Launcher is running and asks for extra confirmation before deleting the newest cache.
- Selective GTA restore now also refuses to overwrite `settings.xml` while GTA5 is running.
- `Uninstall.bat` closes GTA/launcher first, stops stray Guardian processes, reports incomplete restore, and runs the debloat restore hidden with `-Silent` (no hanging `Read-Host`).
- `Uninstall.bat` will not delete `data` while any rollback state remains, so backups are not lost.
- Guardian menu now reports whether the restore actually completed; stale Guardian processes are stopped before rollback.
- Guardian session history ignores stale FPS from a previous game and tolerates malformed session dates.
- Change report now shows current service/task state next to the original state; “last report” opens auto-tune/log-analysis/change reports too.

## 1.2.0 - 2026-12-13

- **Guardian 2.0**:
  - soft (no aggressive services/visual effects/FSO) and aggressive session modes;
  - pause/resume of the auto-pilot;
  - session history with duration, server, FPS min/max/avg and per-server summary;
  - open the latest Guardian log from the menu;
  - session history is recorded after auto-restore.
- **Smart Auto-Tune**: 30-second CPU/GPU/VRAM/temperature sample with a CPU-bound / GPU-bound / VRAM / 80-FPS-cap verdict.
- **Majestic log analyzer**: errors, warnings, object-model failures, promise rejections and top repeated messages.
- **Game-Ready Check**: power plan, Game Mode, HAGS, HVCI, GTA fullscreen, NPI, disk space and GPU temperature in one screen.
- **Cache Manager 2.0**: cache folders with size/date and selective deletion; never deletes the newest cache automatically.
- **Selective restore**: GTA settings, NVIDIA profile, services, power, Defender exclusions and main telemetry tasks separately.
- **Change report**: registry/service/backup “before → after” report in `data\logs`.
- **Diagnostic ZIP** for support (logs + hardware summary, no personal backups).
- **`Uninstall.bat`**: removes Guardian, restores main/debloat changes and optionally deletes `data`.
- **Update check** against the latest GitHub release.
- **`README_EN.md`** quick guide for sharing.
- Fixed FPS report parsing in the diagnostic ZIP and stale Guardian session cleanup when there is nothing to restore.

## 1.1.0 - 2026-12-13

- **Game Session** is now the default mode (press Enter): temporary, no reboot, no VBS/Hyper-V/HAGS changes.
- Added **Permanent Maximum Efficiency** as menu item 13: adds HAGS and disables VBS/Hyper-V/Memory Integrity/Credential Guard (requires reboot; breaks WSL/Docker until Restore).
- Added **Majestic Reduce** (GTA menu 4 → 6): AF=0, smaller replay buffer, `heapSize=2048`, Discord RPC off; does not change resolution, refresh rate, window mode or VSync.
- Added **Majestic Guardian** (`Guardian.bat`): hidden scheduled task watches Majestic/GTA5, applies the no-reboot Game Session on launch, sets GTA5 priority High, and restores automatically 60 seconds after the game exits. Own `data\guardian` journal/state; `GuardianRestore.bat` for emergency rollback.
- **WindowsDebloat** now has its own `data\debloat` journal and `WindowsDebloatRestore.bat`; it no longer mixes with the main optimizer's Restore.
- Added **WindowsDebloat.bat**: separate one-click telemetry/ads/services/tasks cleanup with Windows 10/11 auto-detection, optional aggressive Windows Search/SysMain/Xbox.
- Added aggressive services, visual effects, background UWP apps, Power Throttling, global FSO-off.
- Added optional **NVIDIA Profile Inspector** integration with `.nip` profiles:
  - `GTA5-Majestic.nip`: Power max, Low Latency Ultra, VSync off, High performance, Shader Cache 10 GB.
  - `GTA5-Default.nip`: rollback profile.
- Added **Safe optimization** (menu item 12) for Docker/WSL users.
- Added Defender real-time toggle (advanced, off by default).
- Restore now brings back VBS/Hyper-V, services, Defender, NVIDIA profile and GTA settings.
- Added MIT license.

## 1.0.0

- Initial release: Windows tweaks, GTA settings, cache cleanup, game boost, diagnostics, rollback.
