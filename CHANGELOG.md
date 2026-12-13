# Changelog

## 1.1.0 — 2026-12-13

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
