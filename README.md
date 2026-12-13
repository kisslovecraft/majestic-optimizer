# Majestic Optimizer 1.1

**Оптимизация GTA 5 / Majestic RP для Windows 10/11.**  
Не чудо-батник с «300 FPS», а набор обратимых настроек. По умолчанию — **игровая сессия**: запустил перед игрой, после игры нажал **9. ВЕРНУТЬ КАК БЫЛО** — без перезагрузки. Постоянный максимум с VBS/Hyper-V — отдельный пункт 13.

---

## Сразу честно: 300 FPS на Majestic не будет

На твоём железе (**Ryzen 5 5600 + RTX 4060, 32 ГБ, 1080p, 143 Гц**) в логе Majestic за 13.12.2026 клиент писал **32–80 FPS**. Это нормальная картина для тяжёлого RP-сервера.

> Цифры в этом README — пример для Ryzen 5 5600 + RTX 4060. На другом железе результат будет другим: инструмент всё равно подстроится, но 300 FPS не появятся.

Почему:

- Majestic — это GTA V Legacy + тысячи серверных скриптов, машин, одежды, домов и 100+ игроков. Вся эта логика грузит **один главный поток CPU**, а не видеокарту.
- RTX 4060 в 1080p на низких настройках часто простаивает и ждёт CPU.
- Батник не может ускорить серверные скрипты и не отменяет законы физики. Он даёт **+5–20%**, убирает фризы и поднимает 1% low, но не делает x4.
- Твой монитор **143 Гц**: выше 143 FPS ты физически не увидишь. Цель — стабильные **120–141 FPS**, а не 300.
- 300 FPS в Majestic — это уровень 9800X3D/14900K с быстрой RAM, и даже там в толпе 300 не гарантированы.

**Реалистичная цель после оптимизации:** 50–100 FPS в городе, 90–140 в тихих местах, меньше просадок. Если нужен большой апгрейд — Ryzen 7 5700X3D/5800X3D на твою AM4-плату (см. ниже).

---

## Быстрый старт

1. Закрой GTA V и Majestic Launcher.
2. Запусти **`Start.bat`** (двойной клик; UAC попросит права администратора).
3. Нажми **Enter** — запустится **`1. ИГРОВАЯ СЕССИЯ`**.
4. Перезагрузка **не нужна**: HAGS и VBS/Hyper-V сессия не трогает.
5. Настрой NVIDIA (раздел ниже) или подключи NPI (раздел «NVIDIA автоматически»).
6. Закрой фон через **`5. Игровой буст`**.
7. Запусти Majestic, зайди на сервер.
8. **`7. Диагностика` → `2. Замер 60 секунд`** — покажет CPU/GPU-упор и FPS.
9. После игры: **`9. ВЕРНУТЬ КАК БЫЛО`** или `Restore.bat`. Всё вернётся без reboot.

Если нужен постоянный максимум с VBS/Hyper-V — пункт **13**. Если нужен Docker/WSL — пункт **12** (без VBS/Hyper-V/служб).

Откат: **`Restore.bat`** или пункт **`9`** в меню. Вернёт реестр, службы, схему питания, исключения Defender, VBS/Hyper-V (если применял 13), NVIDIA-профиль (если NPI) и `settings.xml`.

---

## Игровая сессия (по умолчанию)

Пункт **1** и просто **Enter** включают временный максимум:

- питание, Game DVR, MMCSS, приоритеты, сеть, Defender-исключения;
- fullscreen-флаг и настройки GTA;
- агрессивные службы, визуальные эффекты, фон/виджеты/Game Bar, Power Throttling, глобальный FSO-off;
- NVIDIA-профиль, если найден NPI;
- **Majestic Reduce**: AF=0, уменьшенный replay-буфер, heapSize 2048, Discord RPC off.

**Не трогает:** HAGS, VBS/Hyper-V, Memory Integrity. Поэтому **reboot не нужен**, Docker/WSL не ломаются.
После игры пункт **9** возвращает всё без перезагрузки (часть визуальных эффектов — после перезахода).

---

## Majestic Reduce (пункт 4 → 6)

Отдельный безопасный «редукс» без изменения разрешения, герцовки, оконного режима и VSync:

- AF=0;
- replay-буфер меньше (экономия ~200 МБ RAM и меньше фоновой работы);
- `majestic.json`: `heapSize=2048`, `discordRichPresence=false`, `textureBudgetPatch=true`;
- все графические эффекты в `settings.xml` — в минимум, **кроме** `ScreenWidth`, `ScreenHeight`, `RefreshRate`, `Windowed`, `VSync` (их не трогает).

Это **не** замена `visualsettings.dat`/`timecycle`. Настоящий визуальный reduce (туман, тени, дальность) — это правка файлов игры через OpenIV, риск античита и конфликтов с серверными ассетами. В инструмент такое не входит.

---

## Постоянный максимум (пункт 13)

Дополнительно к сессии:

- **HAGS on**;
- **VBS / Hyper-V / Memory Integrity / Credential Guard off**.

После reboot **WSL2, Docker Desktop, Windows Sandbox и Android-подсистема не будут работать** — это ожидаемо. Вернуть: `Restore.bat` + reboot. Если это не нужно — используй сессию (1) или безопасный режим (12).

**Чего максимум не делает:** не отключает Defender real-time (для этого отдельный пункт 11 в «Дополнительно»), не выключает Windows Update, не трогает аудио/сеть/критические службы и файлы игры. «Не бойся сломать» не означает «превратить Windows в кирпич».

---

## Windows Debloat (отдельный батник)

Рядом лежит **`WindowsDebloat.bat`** — отдельный one-click для Windows 10/11:

- автоматически определяет Windows 10 или 11;
- отключает телеметрию, рекламные ID, предложения, Copilot/виджеты, Bing/Cortana;
- отключает службы DiagTrack, dmwappushservice, WerSvc, RetailDemo, Maps, Fax, RemoteRegistry, WMP;
- отключает задачи телеметрии;
- по желанию (вопрос в конце) — Windows Search, SysMain и Xbox-службы.

**Не трогает:** Defender, Windows Update, аудио, сеть, печать и критические службы.
**Откат:** `WindowsDebloatRestore.bat` — у debloat теперь **своя** папка данных и свой журнал, он не смешивается с остальным инструментом.

---

## Majestic Guardian — скрытый автопилот

`Guardian.bat` устанавливает скрытую задачу Windows, которая сидит в фоне:

- при запуске **Majestic Launcher / GTA5** применяет игровую сессию (без reboot, без VBS/HAGS);
- ставит `GTA5.exe` приоритет High;
- когда GTA5 закрылась — ждёт 60 секунд и **автоматически возвращает всё** («красивую винду»);
- если игра перезапустилась — откат отменяется, сессия продолжается;
- если игра не запустилась, а лаунчер закрылся — откат через 10 секунд.

В меню `Guardian.bat`:

1. Включить автопилот (задача при входе в Windows).
2. Выключить и вернуть всё.
3. Вернуть всё сейчас.
4. Статус.

`GuardianRestore.bat` — аварийный откат, если что-то зависло. Guardian использует **свою** папку `data\guardian`, поэтому не конфликтует с main-оптимизацией и debloat.

---

## Что делает инструмент

| Что | Эффект | Откат |
|---|---|---|
| Схема питания **Ultimate Performance**: мин. частота CPU 100%, парковка ядер off, PCIe/USB не засыпают | +1–5%, меньше просадок частоты | `Restore` |
| **Game DVR / захват Game Bar** off, **Game Mode** on | Убирает фоновую запись и оверлеи | `Restore` |
| **MMCSS**: SystemResponsiveness=10, NetworkThrottlingIndex=off, Games GPU Priority=8 | Чуть меньше фоновой нагрузки | `Restore` |
| **Win32PrioritySeparation=38** | Буст активного окна 3:1 | `Restore` |
| **DisablePagingExecutive** (при 16 ГБ+) | Ядро не уходит в pagefile | `Restore` |
| **Nagle off** на активных адаптерах | Ниже пинг/отзывчивость | `Restore` |
| **Fullscreen Optimizations off** для `GTA5.exe` | Истинный эксклюзивный полный экран | `Restore` |
| **Defender exclusions** для папок игры и кэша | Быстрее загрузка 100 ГБ кэша, меньше микрофризов | `Restore` |
| **HAGS** (аппаратное планирование GPU) | Может улучшить frame pacing; нужна перезагрузка | `Restore` + reboot |
| **GTA settings**: `Windowed=0` (fullscreen), `VSync=0`, AF=4, остальное low | +5–10% против borderless, ниже input lag | `Restore` |
| **Majestic Reduce** (AF0, replay-буфер, heapSize 2048) | Чуть меньше нагрузки/RAM и скриптовых пауз; разрешение/герцовка/режим не меняются | `Restore` |
| **Агрессивные службы** (DiagTrack, WSearch, SysMain, Spooler, Xbox, WerSvc и др.) | Меньше фоновой нагрузки; ломает поиск/печать/геймпад | `Restore` |
| **Визуальные эффекты / фон / виджеты / Game Bar** off | Чуть меньше DWM/CPU/фоновой работы | `Restore` |
| **Power Throttling off** | Windows не тормозит игровые потоки | `Restore` |
| **Глобальный FSO-off** | Истинный exclusive fullscreen для всех игр | `Restore` |
| **VBS / Hyper-V / Memory Integrity off** | +3–10% в CPU-bound; ломает WSL/Docker/Sandbox/Android до Restore | `Restore` + reboot |
| **NVIDIA-профиль через NPI** (опционально) | Power max, Low Latency Ultra, VSync off, High performance | NPI default / `Restore` |
| **Безопасная очистка** CEF-кэша, логов, crashdumps, temp | Свободное место, меньше мусора | Необратимо |
| **Старые кэши серверов** (>30 дней) | Освобождает десятки ГБ | Необратимо |
| **Игровой буст**: закрыть браузер/торрент/Qwen/Docker + приоритет `GTA5.exe` High | +5–15% и меньше фризов | Перезапуск приложений |

### Чего инструмент НЕ делает

- Не меняет `GTA5.exe`, архивы игры, `majestic-client.dll` и не трогает античит.
- Не отключает Defender real-time в максимуме по умолчанию (есть отдельный пункт 11 в «Дополнительно»).
- Не отключает Windows Update, аудио, сеть и критические службы.
- Не устанавливает моды, «FPS-конфиги» и сомнительные «оптимизаторы».
- Не обещает 300 FPS.

---

## Настройки NVIDIA: вручную или автоматически

NVIDIA App → **Graphics** → выбери **GTA V** → **Driver Settings** (или старый NVIDIA Control Panel → «Управление параметрами 3D» → «Программные настройки» → `GTA5.exe`):

- **Power management mode** — `Prefer maximum performance`
- **Low Latency Mode** — `Ultra` (если появятся фризы — `On`)
- **Vertical sync** — `Off`
- **Max frame rate** — `Off` (или `141` при 143 Гц, если хочешь ровный frame pacing)
- **Texture filtering — Quality** — `High performance`
- **Anisotropic sample optimization** — `On`
- **Negative LOD bias** — `Allow`
- **Threaded optimization** — `On`
- **Shader Cache Size** — `10 GB` (или `Unlimited`)
- **Monitor Technology** — `G-SYNC Compatible`, если монитор поддерживает
- **OpenGL rendering GPU** — RTX 4060 (для GTA не критично, DX11)

В NVIDIA App отключи **Instant Replay / оверлей**, если не пользуешься. Не жми «Optimize» — он может поднять настройки обратно.

### NVIDIA автоматически (NPI, опционально)

Чистым батником 3D-настройки NVIDIA не выставить: они лежат в бинарной базе профилей драйвера. Но есть **NVIDIA Profile Inspector** (MIT, portable), у которого есть CLI:

1. Скачай NPI: https://github.com/Orbmu2k/nvidiaProfileInspector/releases
2. Распакуй в `<папка MajesticOptimizer>\tools\nvidiaProfileInspector\`.
3. Запусти `Start.bat` → `8. Дополнительно` → `13. NVIDIA профиль (NPI)`.
4. Или просто выбери максимум: если NPI найден, инструмент предложит применить профиль.

В комплекте лежат `nvidia\GTA5-Majestic.nip` (Power max, Low Latency Ultra, VSync off, High performance, Shader Cache 10 ГБ) и `nvidia\GTA5-Default.nip` для отката. Если NPI не нашёл профиль `Grand Theft Auto V`, открой NPI вручную, выбери профиль и импортируй `.nip` через **Import → Merge**. Подробнее: `nvidia\README.txt`.

NPI — сторонний инструмент, в ZIP не входит. Скачивай только с GitHub Orbmu2k.

---

## BIOS / CPU: самый большой реальный прирост

У тебя AM4 (MSI MS-7C91) и Ryzen 5 5600. Это главное узкое место Majestic.

1. **XMP/DOCP** уже включён: 3600 МГц, 2 канала — хорошо.
2. **PBO + Curve Optimizer**:
   - BIOS → Precision Boost Overdrive → Advanced → Curve Optimizer → All Cores → Negative `-15` (начни с -10, тестируй).
   - Это даёт +5–10% в CPU-bound и чуть ниже температуры.
3. **Охлаждение**: проверь температуры в HWiNFO64. Если CPU в игре 90°C+ — башня/вентиляция, иначе троттлинг съест весь буст.
4. **Апгрейд без смены платформы**: Ryzen 7 **5700X3D** или **5800X3D** (AM4, 96 МБ кэша). Для Majestic это +30–60% и лучший апгрейд за деньги. Проверь поддержку BIOS на сайте MSI.
5. Обнови BIOS и чипсетные драйверы AMD. Включи Resizable BAR, если BIOS поддерживает.

---

## Настройки GTA / Majestic

Инструмент сам ставит:

- `Windowed = 0` — **Fullscreen**, не Borderless (это важно; у тебя стояло `2`).
- `VSync = 0`.
- `AnisotropicFiltering = 4` (было 16; экономит 1–2 FPS, визуально почти незаметно).
- Остальное уже стоит на минимуме: текстуры, тени, отражения, трава, вода, PostFX, плотность города — `0`.

В игре проверь:

- Resolution: `1920x1080`, Refresh: `143 Hz`, Screen Type: **Fullscreen**.
- VSync: **Off**.
- MSAA/FXAA/TXAA: **Off**.
- Advanced: Long Shadows off, High Detail Streaming off, Extended Distance Scaling `0`, Frame Scaling `1.0`.
- Population Density/Variety: `0` (сервер может переопределять).

**Не ставь** «FPS configs», не заменяй `gameconfig.xml` и не кидай моды в Majestic — античит и стабильность.

---

## Фоновые приложения

Перед игрой закрой:

- Браузер (Edge/Chrome с десятком вкладок) — часто 1–3 ГБ RAM и GPU.
- qBittorrent — диск/сеть.
- Qwen Chat / Ollama / локальные LLM — GPU/RAM.
- Docker Desktop / WSL — если не нужны.
- Overwolf/CurseForge, FACEIT, Xbox Game Bar.
- Discord — если не нужен голос; оверлей в Majestic уже выключен.
- MSI Afterburner/RTSS — могут давать микрофризы; если нужен FPS-счётчик, поставь polling 1000 мс.
- AnyDesk/Tailscale — если не нужны.

**Majestic Launcher не закрывай во время игры** — он держит игру в job object, и закрытие лаунчера убьёт GTA. Инструмент это учитывает.

Игровой буст (пункт 5) показывает список и закрывает выбранное, плюс поднимает приоритет `GTA5.exe` до High.

---

## Кэш Majestic

У тебя кэш `C:\Games\MAJESTIC_GTA\cache` — **101,6 ГБ**:

- `701b...` — 57,8 ГБ, текущий сервер (трогать не надо).
- `d24e...` — 43,8 ГБ, старый кэш (август 2026). Его можно удалить через «Очистка → старые кэши»; при заходе на тот сервер ресурсы скачаются заново.
- CEF-кэш и логи чистить безопасно; текущий серверный кэш инструмент не трогает.

---

## Передача другу

Меню → **`10. Подготовить ZIP для передачи`**. Получишь `MajesticOptimizer-v1.1.0-portable.zip`.

В ZIP **не входят** `data/backups/logs` — твои пути и история не утекут. Другу нужно:

1. Распаковать.
2. Запустить `Start.bat` от администратора.
3. Выбрать сессию (Enter), постоянный максимум (13) или безопасный режим (12), если он использует Docker/WSL.
4. `Restore.bat` — если что-то не понравится.

Инструмент сам находит Majestic Launcher (новый и старый alt:V), GTA V (Rockstar/Steam/Epic), кэш и `settings.xml`. Если не нашёл — пункт `4 → 5`, указать путь вручную.

---

## Откат

- **`Restore.bat`** — полный откат.
- Восстанавливаются: реестр (журнал оригинальных значений), службы, схема питания, исключения Defender, VBS/Hyper-V (`hypervisorlaunchtype`), NVIDIA-профиль через NPI (если был применён), `settings.xml` (оригинал из `data/backups/gta-settings`).
- **Не восстанавливаются**: удалённые кэши/логи/корзина — это очистка.
- После HAGS/VBS/Hyper-V нужна перезагрузка. После отката максимума WSL/Docker снова заработают.

---

## Безопасность

- Все изменения реестра журналируются до записи; повторный запуск не перезаписывает оригинал.
- **Игровая сессия** не трогает VBS/Hyper-V/HAGS и откатывается без reboot.
- **Постоянный максимум (13)** отключает VBS/Hyper-V/Memory Integrity/Credential Guard и часть служб. Это снижает защиту ядра и ломает WSL2/Docker/Sandbox/Android до `Restore.bat` + reboot. Так задумано.
- **Безопасный режим (12)** не трогает VBS/Hyper-V и службы; его можно передавать друзьям, которые работают в Docker/WSL.
- Defender real-time protection в максимуме **остаётся включён** — только исключения для папок игры/кэша. Отдельный пункт 11 в «Дополнительно» отключает его, если очень нужно.
- Windows Update, аудио, сеть и критические службы не отключаются.
- Твики реестра, питания и `bcdedit` — на свой риск; `Restore.bat` и точка восстановления Windows снижают риск.

---

## Если что-то пошло не так

| Проблема | Что делать |
|---|---|
| «Игра не найдена» | `4. GTA V / Majestic` → `5. Указать путь вручную` (папка с `GTA5.exe`) |
| Игра не запускается в fullscreen / чёрный экран | `Restore.bat`, вернуть `Windowed=2` |
| Пропал оверлей Majestic / сломался Alt+Tab | `Restore.bat` (fullscreen-флаги) |
| После HAGS фризы | `8. Дополнительно` → `3. HAGS выключить`, перезагрузка |
| После максимума не работают Docker/WSL/Android | Это ожидаемо: `Restore.bat` + перезагрузка |
| NPI не нашёл профиль GTA V | Открой NPI, выбери `Grand Theft Auto V`, Import → Merge `.nip` вручную |
| Defender не даёт добавить исключения | Tamper Protection / политика; добавь вручную или пропусти |
| Античит ругается | Инструмент не трогает файлы игры; сделай `Restore.bat`, проверь целостность игры |
| 300 FPS так и нет | Так и должно быть; см. раздел выше и `docs/FPS_GUIDE.txt` |
| Нужен лог | Папка `data/logs` (в ZIP не входит) |

---

## Файлы

```
Start.bat                  запуск (UAC)
Restore.bat                полный откат main-инструмента
WindowsDebloat.bat         отдельный debloat Windows 10/11
WindowsDebloatRestore.bat  откат только debloat
Guardian.bat               установка/статус скрытого автопилота
GuardianRestore.bat        аварийный откат автопилота
LICENSE                    MIT
core/Common.ps1            логи, журнал реестра, состояние
core/Detect.ps1            железо, пути Majestic/GTA, FPS из логов
core/Tweaks.ps1            питание, GameDVR, MMCSS, сеть, Defender, HAGS, HVCI
core/Game.ps1              settings.xml, кэш, очистка
core/Diagnostics.ps1       диагностика и замер 60 сек
core/Boost.ps1             фоновые процессы + вотчер приоритета
core/Restore.ps1           восстановление
core/Pack.ps1              сборка ZIP
core/Nvidia.ps1            NVIDIA Profile Inspector (опционально)
core/WindowsDebloat.ps1    телеметрия/службы Windows
core/Guardian.ps1          скрытый вотчер GTA5
core/GuardianMenu.ps1      установка/статус автопилота
core/Main.ps1              меню
nvidia/GTA5-Majestic.nip   профиль NVIDIA для GTA5
nvidia/GTA5-Default.nip    откат профиля NVIDIA
nvidia/README.txt          инструкция по NPI
docs/FPS_GUIDE.txt         подробный гайд по FPS/железу
data/                      создаётся при запуске: backups, logs (не в ZIP)
```

---

## FAQ

**Это безопасно?**  
Да, насколько может быть безопасна автоматизация твиков Windows. Все изменения обратимы, файлы игры не трогаются. Но это не официальная утилита Rockstar/Majestic; используй на свой риск.

**Меня забанят?**  
Инструмент не изменяет файлы игры и не вмешивается в античит. Он меняет настройки Windows, `settings.xml`, кэш и приоритет процесса. Это не читы. Но не добавляй сторонние моды/скрипты.

**Почему не отключён Defender?**  
В максимуме real-time защита остаётся включённой: исключения для папок игры дают почти тот же эффект для GTA и безопаснее. Если очень нужно — пункт `11` в «Дополнительно».

**Почему не отключён VBS/Hyper-V?**  
В **игровой сессии** и **безопасном режиме** — не отключён, чтобы не ломать Docker/WSL и не требовать reboot. В **постоянном максимуме (13)** — отключён, как ты просил. Вернуть: `Restore.bat` + перезагрузка.

**Docker/WSL перестали работать после постоянного максимума. Что делать?**  
Это ожидаемо: `Restore.bat` + перезагрузка. Либо используй игровую сессию (1) или безопасный режим (12).

**NPI обязателен?**  
Нет. Без него NVIDIA-настройки выставляются вручную в NVIDIA App. С NPI они применяются автоматически из `.nip`.

**Где настоящий visual reduce (туман/тени/дальность)?**  
Это правка `visualsettings.dat` / `timecycle` / `gameconfig.xml` через OpenIV. Инструмент этого не делает: риск античита, крашей и конфликтов с серверными ассетами. Безопасный reduce — `4. GTA V / Majestic` → `6. Majestic Reduce`.

**Можно на ноутбуке?**  
Да, но инструмент ставит минимальную частоту CPU 5% на ноутбуках и предупреждает о нагреве.

**Как удалить?**  
`Restore.bat`, затем удали папку. Точка восстановления Windows — дополнительная страховка.

**Будет 300 FPS?**  
Нет. См. первый раздел и `docs/FPS_GUIDE.txt`.
