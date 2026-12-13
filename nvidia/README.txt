NVIDIA ПРОФИЛЬ ДЛЯ GTA 5 / MAJESTIC
===================================

Это необязательный модуль. Он автоматически выставляет настройки NVIDIA
для gta5.exe через NVIDIA Profile Inspector (NPI).

ЧТО НУЖНО СДЕЛАТЬ
-----------------
1. Скачай NVIDIA Profile Inspector (MIT, бесплатно):
   https://github.com/Orbmu2k/nvidiaProfileInspector/releases
2. Распакуй архив в:
   <папка MajesticOptimizer>\tools\nvidiaProfileInspector\
   Внутри должен быть nvidiaProfileInspector.exe.
3. Запусти Start.bat -> "8. Дополнительно" -> "13. NVIDIA профиль (NPI)".
   Или просто выбери "1. Максимальная эффективность": если NPI найден,
   инструмент предложит применить профиль.
4. NPI требует права администратора; Start.bat их уже даёт.
5. После применения проверь NVIDIA App / Control Panel.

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
- Пункт "2. Вернуть профиль GTA5 к дефолту" в меню NPI.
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
- Это сторонний инструмент, не входит в ZIP. Скачивай только с GitHub
  Orbmu2k/nvidiaProfileInspector.
