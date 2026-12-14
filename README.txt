MAJESTIC OPTIMIZER 1.2.6
========================

Оптимизация GTA 5 / Majestic RP для Windows 10/11.
Все изменения обратимы через Restore.bat. Файлы игры и античит не трогаются.

БЫСТРЫЙ СТАРТ
-------------
1. Закрой GTA V и Majestic Launcher.
2. Запусти Start.bat (UAC -> Да).
3. Нажми Enter -> "1. ИГРОВАЯ СЕССИЯ". Перезагрузка НЕ нужна.
4. NVIDIA: ответь "Да" на предложение скачать NPI - инструмент поставит его сам.
5. Закрой фон через "5. Игровой буст".
6. Запусти Majestic, зайди на сервер.
7. Проверь FPS: "7. Диагностика" -> "2. Замер 60 секунд".
8. После игры: "9. ВЕРНУТЬ КАК БЫЛО" или Restore.bat. Без reboot.

ОТДЕЛЬНЫЙ WINDOWS DEBLOAT
------------------------
Рядом лежит WindowsDebloat.bat - отдельный one-click для Windows 10/11.
Сам определяет версию, отключает телеметрию, рекламу, Copilot/виджеты,
Bing/Cortana, службы DiagTrack/dmwappushservice/WerSvc/RetailDemo/Maps/Fax/
RemoteRegistry/WMP и задачи телеметрии.
По желанию - Windows Search, SysMain, Xbox-службы.
НЕ трогает Defender, Windows Update, аудио, сеть, печать.
Откат: WindowsDebloatRestore.bat (свой журнал, не смешивается с main).

СКРЫТЫЙ АВТОПИЛОТ GUARDIAN
--------------------------
Start.bat -> 14 (или Guardian.bat) ставит скрытую задачу Windows:
- при запуске Majestic/GTA5 применяет игровую сессию без reboot;
- ставит GTA5 High;
- после выхода из GTA5 ждёт 60 сек и возвращает всё;
- если игра перезапустилась - откат отменяется;
- иконка в трее: зелёная - следит, жёлтая - сессия, серая - пауза;
- если NPI нет, скачивает и применяет NVIDIA-профиль сам.
Меню Guardian: 1 установить, 2 удалить+вернуть, 3 вернуть сейчас,
4 статус, 5 история, 6 режим, 7 пауза, 8 лог, 0 назад.
Трей: правый клик - меню, пауза/продолжить, вернуть всё, лог.
Если иконки нет - Guardian не запущен (Start.bat -> 14 -> 1).
Windows может спрятать иконку в переполнение - вытащи её на панель.
GuardianRestore.bat - аварийный откат.
Guardian использует data\guardian, не конфликтует с main и debloat.

НОВОЕ В 1.2 / 1.2.6
-------------------
- Guardian 2.0: мягкий/агрессивный режим, пауза, история сессий (FPS/время/сервер/сводка), лог.
- Smart Auto-Tune: 30 сек, вердикт CPU/GPU/VRAM/температура/лимит 80 FPS.
- Анализ логов Majestic (топ ошибок/предупреждений), Game-Ready Check, диагностический ZIP.
- Менеджер кэша 2.0: размер/дата/выборочное удаление.
- Точечный откат и отчёт изменений (8 -> 14).
- Uninstall.bat, проверка обновлений, README_EN.md.
- 1.2.6: NPI скачивается автоматически с GitHub (SHA256 проверяется),
  кладётся в tools\nvidiaProfileInspector и применяет профиль GTA5.
- 1.2.5: красная иконка Guardian при ошибке применения/отката.
- 1.2.4: иконка Guardian в трее со статусом (следит/сессия/пауза), меню
  быстрых действий и открытие главного меню двойным кликом.
- 1.2.3: Guardian встроен в Start.bat (пункт 14); меню автопилота возвращает
  в главное меню. WindowsDebloat остаётся отдельным.
- 1.2.2: majestic.json пишется без BOM (лаунчер больше не сбрасывает конфиг),
  DX_Version больше не навязывается, остальные ключи лаунчера сохраняются.
- 1.2.1: исправлены папки логов в diag ZIP, защита кэша/GTA при запущенной игре,
  скрытый debloat-restore в Uninstall, устаревший FPS в истории сессий.

СЕССИЯ vs МАКСИМУМ vs БЕЗОПАСНЫЙ
--------------------------------
1 (Enter) - игровая сессия: всё, что можно без reboot. Службы, визуальные эффекты,
фон, Power Throttling, глобальный FSO-off, GTA fullscreen, NPI. HAGS и VBS/Hyper-V
НЕ трогает, Docker/WSL работают. После игры пункт 9 возвращает всё.
13 - постоянный максимум: дополнительно HAGS on и VBS/Hyper-V/Memory Integrity off.
После reboot WSL2, Docker, Sandbox и Android не работают до Restore.bat + reboot.
12 - безопасно: без VBS/Hyper-V, служб и глобального FSO. Для работы в Docker/WSL.

ВАЖНО ПРО 300 FPS
-----------------
300-400 FPS на Majestic с Ryzen 5 5600 + RTX 4060 НЕВОЗМОЖНЫ.
Majestic - тяжёлый RP-сервер, он упирается в один поток CPU.
В твоём логе за 13.12.2026 клиент писал 32-80 FPS.
Инструмент даёт +5-25%, меньше фризов и стабильнее 1% low.
Твой монитор 143 Гц: выше 143 FPS ты не увидишь.
Реальная цель - стабильные 120-141 FPS.
Подробно: docs\FPS_GUIDE.txt

ЧТО ДЕЛАЕТ СЕССИЯ
-----------------
- Ultimate Performance, парковка ядер off, PCIe/USB не засыпают.
- Game DVR/захват off, Game Mode on, Game Bar/виджеты/фон off.
- MMCSS, приоритеты, Nagle off (пинг).
- Fullscreen Optimizations off (глобально + GTA5.exe).
- Исключения Defender для игры и кэша.
- GTA settings: полный экран вместо borderless, VSync off, AF=4.
- Агрессивные службы: DiagTrack, WSearch, SysMain, Spooler, Xbox, WerSvc и др.
- Power Throttling off, визуальные эффекты Windows off.
- NVIDIA-профиль через NPI (авто-загрузка): Power max, Low Latency Ultra, VSync off.
- Игровой буст: закрыть фон + приоритет GTA5 High.
- HAGS и VBS/Hyper-V НЕ трогает, reboot не нужен.

ПОСТОЯННЫЙ МАКСИМУМ (13)
------------------------
Дополнительно: HAGS on, VBS/Hyper-V/Memory Integrity/Credential Guard off.
После reboot WSL/Docker/Android не работают до Restore.bat + reboot.

MAJESTIC REDUCE (4 -> 6)
------------------------
Безопасный reduce без изменения разрешения, герцовки, оконного режима, VSync
и версии DirectX:
- AF=0;
- replay-буфер меньше (экономия ~200 МБ RAM);
- majestic.json: heapSize=2048, Discord RPC off, textureBudgetPatch=true;
  остальные ключи лаунчера сохраняются, файл пишется без BOM;
- все графические эффекты в settings.xml в минимум, кроме ScreenWidth/Height,
  RefreshRate, Windowed, VSync, DX_Version - их не трогает.
Это не visualsettings/timecycle. Настоящий визуальный reduce - OpenIV и риск античита.

ЧЕГО НЕ ДЕЛАЕТ
--------------
- Не меняет GTA5.exe, архивы игры и majestic-client.dll.
- Не трогает античит.
- Не отключает Defender real-time в максимуме (есть пункт 11 в "Дополнительно").
- Не отключает Windows Update, аудио, сеть и критические службы.
- Не обещает 300 FPS.

ПЕРЕДАТЬ ДРУГУ
--------------
Меню -> "10. Подготовить ZIP для передачи".
В ZIP не входят backups/logs (личные данные) и NPI (скачивается автоматически).
Другу: распаковать, Start.bat от администратора, Enter (сессия) или 12/13.
Откат: Restore.bat.

ОТКАТ
-----
Restore.bat возвращает реестр, службы, схему питания, исключения Defender,
VBS/Hyper-V, NVIDIA-профиль (если NPI) и settings.xml.
Кэш/логи/корзина, удалённые очисткой, не восстанавливаются.
После HAGS/VBS/Hyper-V нужна перезагрузка.

ЕСЛИ ЧТО-ТО СЛОМАЛОСЬ
--------------------
- Игра не запускается в fullscreen -> Restore.bat.
- Пропал оверлей Majestic -> Restore.bat.
- После HAGS фризы -> "8. Дополнительно" -> HAGS выключить, перезагрузка.
- Docker/WSL не работают после постоянного максимума -> Restore.bat + перезагрузка.
- После сессии всё вернулось не сразу -> часть визуальных эффектов применится после перезахода.
- NPI не нашёл профиль -> открой NPI, выбери Grand Theft Auto V, Import -> Merge.
- NPI не скачался -> проверь интернет/GitHub; скачай вручную и распакуй в
  tools\nvidiaProfileInspector, затем "8" -> "13" -> "2".
- Не найдена игра -> "4. GTA V / Majestic" -> "5. Указать путь вручную".

ФАЙЛЫ
-----
Start.bat, Restore.bat, WindowsDebloat.bat, WindowsDebloatRestore.bat,
Guardian.bat, GuardianRestore.bat, Uninstall.bat, README.md, README_EN.md,
README.txt, CHANGELOG.md, core\*.ps1, nvidia\*.nip, nvidia\README.txt,
docs\FPS_GUIDE.txt, data\ (создаётся: backups/logs),
tools\ (создаётся: NPI скачивается при первом применении).
