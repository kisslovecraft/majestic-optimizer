MAJESTIC OPTIMIZER 1.1
======================

Оптимизация GTA 5 / Majestic RP для Windows 10/11.
Все изменения обратимы через Restore.bat. Файлы игры и античит не трогаются.

БЫСТРЫЙ СТАРТ
-------------
1. Закрой GTA V и Majestic Launcher.
2. Запусти Start.bat (UAC -> Да).
3. Нажми Enter -> "1. МАКСИМАЛЬНАЯ ЭФФЕКТИВНОСТЬ".
4. Перезагрузись: HAGS, VBS/Hyper-V и часть эффектов применятся только после reboot.
5. После reboot WSL2, Docker, Windows Sandbox и Android НЕ БУДУТ работать - это ожидаемо.
   Вернуть: Restore.bat + перезагрузка. Если Docker/WSL нужны - используй пункт 12.
6. Настрой NVIDIA вручную или подключи NPI (nvidia\README.txt).
7. Закрой фон через "5. Игровой буст".
8. Запусти Majestic, зайди на сервер.
9. Проверь FPS: "7. Диагностика" -> "2. Замер 60 секунд".

МАКСИМУМ vs БЕЗОПАСНЫЙ РЕЖИМ
----------------------------
1 (Enter) - максимум: службы, визуальные эффекты, фон, Power Throttling,
глобальный FSO-off, VBS/Hyper-V/Memory Integrity off, HAGS, GTA fullscreen,
NPI-профиль (если найден). Ломает WSL/Docker/Android до Restore.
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

ЧТО ДЕЛАЕТ МАКСИМУМ
-------------------
- Ultimate Performance, парковка ядер off, PCIe/USB не засыпают.
- Game DVR/захват off, Game Mode on, Game Bar/виджеты/фон off.
- MMCSS, приоритеты, Nagle off (пинг).
- Fullscreen Optimizations off (глобально + GTA5.exe).
- Исключения Defender для игры и кэша.
- HAGS (нужна перезагрузка).
- GTA settings: полный экран вместо borderless, VSync off, AF=4.
- Агрессивные службы: DiagTrack, WSearch, SysMain, Spooler, Xbox, WerSvc и др.
- Power Throttling off, визуальные эффекты Windows off.
- VBS/Hyper-V/Memory Integrity/Credential Guard off (нужна перезагрузка).
- NVIDIA-профиль через NPI (опционально): Power max, Low Latency Ultra, VSync off.
- Безопасная очистка CEF/логов/temp.
- Игровой буст: закрыть фон + приоритет GTA5 High.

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
В ZIP не входят backups/logs (личные данные) и NPI (скачивается отдельно).
Другу: распаковать, Start.bat от администратора, Enter (максимум) или 12 (безопасно).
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
- Docker/WSL не работают после максимума -> Restore.bat + перезагрузка.
- NPI не нашёл профиль -> открой NPI, выбери Grand Theft Auto V, Import -> Merge.
- Не найдена игра -> "4. GTA V / Majestic" -> "5. Указать путь вручную".

ФАЙЛЫ
-----
Start.bat, Restore.bat, core\*.ps1, nvidia\*.nip, nvidia\README.txt,
docs\FPS_GUIDE.txt, data\ (создаётся: backups/logs).
