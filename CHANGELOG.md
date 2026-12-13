# Changelog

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
