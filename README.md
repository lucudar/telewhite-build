# telewhite-build

Сборка [Telewhite](https://github.com/lucudar/tdesktop) (форк Telegram Desktop) для Windows x64 через GitHub Actions.

В самом `lucudar/tdesktop` GitHub Actions сейчас не запускаются, поэтому сборка идёт здесь: workflow скачивает код из `lucudar/tdesktop` и собирает его тем же сценарием, что и `win.yml` форка (Release).

## Как собрать

- **Автоматически:** поменяй первую строку `build-ref.txt` (ветка, тег или коммит `lucudar/tdesktop`) и закоммить.
- **Вручную:** Actions → «Build Telewhite.» → Run workflow, поле `ref` (пусто — берётся из `build-ref.txt`).

## Где взять Telewhite

Каждая удачная сборка публикуется как релиз со своим тегом `tw-<версия>-b<номер прогона>`:

| Файл | Что это |
| --- | --- |
| `Telewhite-setup-x64.exe` | Установщик: для текущего пользователя, без прав администратора, в `%LOCALAPPDATA%\Programs\Telewhite`. Ярлык в «Пуске» (и по желанию на рабочем столе), запись в «Приложениях» с удалением. Показывает лицензию GNU GPL v3. |
| `Telewhite-x64.zip` | Портативная версия: `Telewhite.exe` и `LICENSE.txt`, данные хранятся рядом с exe. |
| `SHA256SUMS.txt` | SHA-256 всех файлов релиза. |
| `Telewhite-x64-map.zip` | Карта компоновщика этой сборки для разбора отчётов о падениях (`Telegram/build/telewhite_symbolize.py` в `lucudar/tdesktop`). |

**Каналы.** Если коммит сборки уже есть в ветке `dev` форка, релиз стабильный (Latest), иначе это пререлиз — бета. Встроенное обновление Telewhite (Настройки → Telewhite → «Обновления Telewhite») берёт стабильный канал, переключатель «Бета-сборки» включает и пререлизы. Обновление ставится, только если SHA-256 архива совпал с `SHA256SUMS.txt`. Хранятся 10 последних бета-сборок. Сборки также лежат в Artifacts прогона 7 дней.

Первая сборка холодная, около 5–5,5 часа (лимит GitHub — 6 часов). Потом библиотеки берутся из кэша, и сборка заметно быстрее. Свои ключи API: Secrets `TDESKTOP_API_ID` и `TDESKTOP_API_HASH` в этом репозитории, иначе используются тестовые.

Сразу после клонирования CI проверяет, что все патчи времени сборки (`Telegram/build/telewhite_patch*.py`) ещё применяются (`telewhite_check.py`), а `TELEWHITE_STRICT=1` не даёт собрать «зелёную» сборку без какой-то функции.

## Установка и обновление

Скачайте `Telewhite-setup-x64.exe` из [последнего релиза](https://github.com/lucudar/telewhite-build/releases/latest) и запустите. Или в PowerShell (Пуск → «PowerShell»):

```powershell
irm https://raw.githubusercontent.com/lucudar/telewhite-build/main/install.ps1 | iex
```

Скрипт находит последнюю стабильную сборку, сверяет SHA-256 установщика с `SHA256SUMS.txt` и ставит его тихо, затем запускает Telewhite. Бета-сборку: `$env:TELEWHITE_CHANNEL = 'beta'` перед той же командой.

**Переход со сборок до батча 43** (там exe назывался `Telegram.exe`, а обновление искало релиз `latest`): один раз запустите установщик. Он закроет Telewhite из папки установки, удалит старый `Telegram.exe` и перенесёт на `Telewhite.exe` ярлыки автозапуска, «Отправить», рабочего стола и закреплённый на панели задач. Чаты и настройки (`tdata`) остаются. Дальше Telewhite обновляется сам. Старый релиз `latest` больше не обновляется.

Удаление: «Параметры → Приложения → Telewhite → Удалить». Установщик спросит, удалять ли данные (по умолчанию — нет).

## Лицензия

Telewhite — неофициальный клиент Telegram на основе [Telegram Desktop](https://github.com/telegramdesktop/tdesktop), его не выпускает и не поддерживает Telegram FZ-LLC. Это свободная программа под [GNU GPL v3](https://github.com/lucudar/tdesktop/blob/dev/LICENSE) с исключением для OpenSSL (см. `LEGAL`). Исходный код каждой сборки — коммит `lucudar/tdesktop`, указанный в названии и описании релиза.
