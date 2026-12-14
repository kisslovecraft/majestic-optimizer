NVIDIA ПРОФИЛЬ ДЛЯ GTA 5 / MAJESTIC
===================================

Модуль выставляет настройки NVIDIA для gta5.exe через NVIDIA Profile
Inspector (NPI). С версии 1.2.6 NPI скачивается автоматически.

КАК ЭТО РАБОТАЕТ
----------------
1. В игровой сессии или максимуме ответь "Да" на предложение скачать NPI
   с GitHub (~0,4 МБ) и применить профиль GTA5.
2. Инструмент скачивает закреплённый официальный релиз 3.0.2.1, проверяет
   SHA256 архива, распаковывает в tools\nvidiaProfileInspector и применяет
   nvidia\GTA5-Majestic.nip.
3. Guardian (Start.bat -> 14) делает это сам при первой игровой сессии,
   если NPI ещё нет.
4. Вручную: Start.bat -> "8. Дополнительно" -> "13. NVIDIA профиль (NPI)"
   -> "1. Установить NPI автоматически и применить профиль".
5. Нужен .NET Framework 4.8 (в Windows 10 22H2 уже есть) и права
   администратора; Start.bat их даёт.
6. Если GitHub недоступен, скачай NPI вручную:
   https://github.com/Orbmu2k/nvidiaProfileInspector/releases
   и распакуй в <папка MajesticOptimizer>\tools\nvidiaProfileInspector\.
7. После применения проверь NVIDIA Control Panel / NVIDIA App.

ЧТО ВЫСТАВЛЯЕТСЯ (GTA5-Majestic.nip)
------------------------------------
- Power Management - Mode: Prefer maximum performance
- Ultra Low Latency - CPL State: Ultra
- Ultra Low Latency - Enabled: On
- Maximum Pre-Rendered Frames: 1
- Vertical Sync: Force off
- Texture Filtering - Quality: High performance
- Texture Filtering - Negative LOD bias: Allow
- Anisotropic Filter - Sample Optimization: On
- Anisotropic Filter - Optimization: On
- Texture Filtering - Trilinear Optimization: On
- Threaded Optimization: On
- Shader Cache - Cache Size: 10 GB
- Frame Rate Limiter V3: Off

ОТКАТ
-----
- Пункт "3. Вернуть профиль GTA5 к дефолту" в меню NPI.
- Или Restore.bat: если NPI доступен, он импортирует резервную копию
  профилей, сделанную перед изменением.
- Если NPI не найден при откате, выставь настройки вручную в NVIDIA App.

ВАЖНО
-----
- Профиль называется "Grand Theft Auto V" и привязан к gta5.exe.
- Если NPI пишет, что приложение уже занято другим профилем, открой NPI,
  выбери профиль Grand Theft Auto V в списке и импортируй .nip вручную
  (Import -> Merge).
- Настройки NVIDIA сохраняются в драйвере. После обновления драйвера
  профиль может сброситься - примени заново.
- "High performance" фильтрация чуть ухудшает качество текстур ради FPS.
- Low Latency Ultra может вызывать фризы на некоторых связках; тогда
  поставь On/Off в NVIDIA App.
- Это сторонний инструмент (MIT), в ZIP не входит. Автоматическая загрузка
  идёт только с GitHub Orbmu2k/nvidiaProfileInspector, SHA256 закреплён.
- Профиль пишется в ту же базу драйвера, что и NVIDIA Control Panel.
  NVIDIA App может показывать не все скрытые параметры.
- Если в NVIDIA App нажать "Optimize" после применения, он может перезаписать
  настройки. Запусти профиль заново.
- После обновления драйвера профиль может сброситься: следующая сессия или
  Guardian применят его снова.
- SHA256 автоматической загрузки NPI 3.0.2.1:
  88DCF3514111E8DE630688467C03C36D8C2A8AD9EBC8073F27C069F82B75BB40
