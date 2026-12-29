# EVE-NG Pro: этап 2 — лимит нод и роли editor/user

![EVE-NG](https://img.shields.io/badge/EVE--NG-7.4.0--2--PRO-2b6cb0?style=flat-square)
![Платформа](https://img.shields.io/badge/%D0%BF%D0%BB%D0%B0%D1%82%D1%84%D0%BE%D1%80%D0%BC%D0%B0-Ubuntu%2024.04-E95420?style=flat-square)
![PHP](https://img.shields.io/badge/PHP-8.3-777BB4?style=flat-square)
![Версия](https://img.shields.io/badge/%D0%B2%D0%B5%D1%80%D1%81%D0%B8%D1%8F-2.0.1-blue?style=flat-square)
[![Лицензия: MIT](https://img.shields.io/badge/%D0%BB%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-MIT-green?style=flat-square)](LICENSE)
![Статус](https://img.shields.io/badge/%D1%81%D1%82%D0%B0%D1%82%D1%83%D1%81%20%D0%BF%D1%80%D0%BE%D0%B2%D0%B5%D1%80%D0%B5%D0%BD%D0%BE-2ea44f?style=flat-square)
![GiS_NUR](https://img.shields.io/badge/GiS__NUR-blue?style=flat-square)

Второй этап обхода лимитов **EVE-NG 7.4.0-2-PRO** в режиме `unlicensed/freemium`:

- лимит нод увеличен с **7 до 100**;
- ролям `editor` и `user` разрешены вход, запуск нод и обычная работа без перевода в `admin` на уровне API;
- лицензионный подсчёт активных сессий для `editor`/`user` обнулён MySQL-триггером, аналогично первому этапу для `admin`.

Первый этап (`eve-ng-admin-session-unlock`, снятие лимита одновременных admin-сессий) нужно установить **до** этого патча. Второй этап его не заменяет и не изменяет.

> [!WARNING]
> Это не подмена лицензии и не взлом лицензионного файла. Патч предназначен для стендов и тестовых сред, где у вас есть право вносить изменения. Он изменяет поведение PHP-процессов EVE-NG в памяти и добавляет системную обвязку: MySQL-триггер, `systemd`-drop-in для Apache и правило `sudoers` с `env_file`. Перед установкой сделайте снимок/бэкап стенда.

> [!NOTE]
> **Root и sudo.** В примерах ниже команды показаны с `sudo`. Если вы уже вошли на сервер как `root` (`id -u` → `0`), `sudo` можно не писать: например, `bash eve-ng-node-role-unlock.sh install`. Установщик всё равно проверяет, что запущен от root.

## Содержание

- [Комплект из двух этапов](#комплект-из-двух-этапов)
- [Скачать](#скачать)
- [Проверка целостности](#проверка-целостности)
- [Что делает патч](#что-делает-патч)
- [Как это работает](#как-это-работает)
- [Что изменяется на диске](#что-изменяется-на-диске)
- [Требования и совместимость](#требования-и-совместимость)
- [Порядок установки](#порядок-установки)
- [Проверка после установки](#проверка-после-установки)
- [Результаты тестирования](#результаты-тестирования)
- [Откат](#откат)
- [Ограничения и известные особенности](#ограничения-и-известные-особенности)
- [Диагностика](#диагностика)
- [Безопасность](#безопасность)
- [Структура пакета](#структура-пакета)
- [Сторонний код и лицензии](#сторонний-код-и-лицензии)
- [История изменений](#история-изменений)
- [Лицензия](#лицензия)
- [Дисклеймер](#дисклеймер)

## Комплект из двух этапов

| Этап | Что снимает | Пакет |
|---|---|---|
| 1 | Лимит 2 одновременных `admin`-сессий (проверено на 30) | `eve-ng-admin-session-unlock` v1.0.1 |
| 2 | Лимит 7 нод → 100; доступ и сессии `editor`/`user`; сохранение ролей `editor`/`user` в API | **этот пакет**, v2.0.1 |

Оба этапа рассчитаны на **EVE-NG 7.4.0-2-PRO**. Ставьте сначала этап 1, затем этап 2. Если MySQL `root@localhost` требует пароль, перед ними выполните подготовительный [Этап 0](README.md#этап-0-проверка-стенда).

## Скачать

| Артефакт | Ссылка |
|---|---|
| **Этап 2, архив v2.0.1** (скрипт + `payload/` + README + лицензии) | [eve-ng-node-role-unlock-v2.0.1.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/v2.0.1/eve-ng-node-role-unlock-v2.0.1.tar.gz) |
| **Этап 1** (обязателен для admin-сессий) | [eve-ng-admin-session-unlock-v1.0.1.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/v1.0.1/eve-ng-admin-session-unlock-v1.0.1.tar.gz) |
| **Контрольные суммы** | [SHA256SUMS](https://raw.githubusercontent.com/r00t-man/eve-ng/main/SHA256SUMS) |
| **Исходник runtime-хука** | [payload/ic_patch.c](payload/ic_patch.c) |
| **Репозиторий** | [r00t-man/eve-ng](https://github.com/r00t-man/eve-ng) |

Скрипт этапа 2 требует каталог `payload/` рядом с собой. Скачивайте именно архив (или клонируйте репозиторий), а не один starter-скрипт.

```bash
git clone https://github.com/r00t-man/eve-ng.git
cd eve-ng
```

## Проверка целостности

После скачивания архива проверьте `SHA256SUMS` и распакуйте его:

```bash
sha256sum eve-ng-node-role-unlock-v2.0.1.tar.gz
sha256sum -c SHA256SUMS
tar -xzf eve-ng-node-role-unlock-v2.0.1.tar.gz
cd eve-ng-node-role-unlock
sha256sum -c SHA256SUMS
```

Внутренний `SHA256SUMS` покрывает скрипт, `payload/ic_patch.so`, `payload/ic_patch.c`, README, лицензию и уведомления о стороннем коде. Дополнительно установщик перед установкой сверяет SHA-256 `payload/ic_patch.so`.

## Что делает патч

Технически патч меняет три функции в уже расшифрованном ionCube-байткоде PHP, не трогая зашифрованные файлы на диске:

1. `eveFreemiumNodeCap()` — возвращаемое значение `7` заменяется на `100`.
2. `freemiumAllowsAdminOnly($role, $licprops)` — внутренняя проверка `isfreemiumlicensestate` заменяется на проверку, которая всегда даёт «не freemium», поэтому функция разрешает все роли (`admin`, `editor`, `user`).
3. `new_ioncube_license_properties()` — в возвращаемом массиве свойства `editors` и `users` поднимаются с `0` до `1000`. Это нужно, чтобы API-авторизация EVE не воспринимала `editor`/`user` как роль без лицензии и не превращала её в `admin`. Значения используются также при подсчёте лицензионных сессий; фактическую сессионную нагрузку снимает MySQL-триггер.

Дополнительно установщик создаёт MySQL-триггер для `editor`/`user`:

```sql
CREATE TRIGGER trg_eve_license_editor_user_session_mask
BEFORE UPDATE ON users
FOR EACH ROW
SET NEW.session = IF(NEW.role IN ('editor','user') AND NEW.session IS NOT NULL, 1, NEW.session);
```

Триггер первого этапа `trg_eve_license_admin_session_mask` остаётся на месте.

## Как это работает

### Почему нельзя обойтись только SQL

В EVE-NG 7.4.0-2-PRO лимит нод и запрет для `editor`/`user` реализованы не в настройках БД, а в зашифрованном PHP:

- `eveFreemiumNodeCap()` возвращает `7`;
- `freemiumAllowsAdminOnly()` проверяет `isfreemiumlicensestate()`;
- `checkFreemiumCapacity()` считает строки в таблице `console`;
- `apiStartLabNode()` дополнительно вызывает `denyFreemiumNodeStartIfNeeded()`;
- сам `unl_wrapper` (отдельный PHP CLI-процесс) повторно проверяет роль и лимит нод.

Лимит admin-сессий удавалось снять SQL-триггером, потому что проверка сессий идёт по `users.session`. Для нод и ролей такой же простой SQL-точки нет: функция возвращает константу `7`, а роль проверяется в коде. Поэтому понадобился runtime-хук.

### Куда загружается хук

- **Apache/mod_php**: systemd-drop-in `/etc/systemd/system/apache2.service.d/eve-ng-patch.conf` задаёт `Environment=LD_PRELOAD=/opt/eve-ng-patch/ic_patch.so`. После рестарта Apache хука получает master и workers; он перехватывает вызовы ionCube-исполнителя и патчит нужные `op_array` в памяти.
- **unl_wrapper через API**: API вызывает `sudo /opt/unetlab/wrappers/unl_wrapper ...`. Sudo по умолчанию не передаёт `LD_PRELOAD` дочернему процессу, а wrapper — отдельный PHP CLI-процесс со своей проверкой роли/лимита. Поэтому установщик добавляет `/etc/sudoers.d/eve-ng-patch` с `Defaults:www-data env_file="/opt/eve-ng-patch/env"`. Файл `/opt/eve-ng-patch/env` содержит `LD_PRELOAD=/opt/eve-ng-patch/ic_patch.so`. В результате wrapper, запущенный из API через `sudo` пользователем `www-data`, тоже получает хук.
- **Первый этап и сессии**: SQL-триггеры продолжают обнулять `users.session`; активные сессии остаются в `users_session_mem`.

Файлы `functions.php`, `api.php`, `unl_wrapper`, `eve-ng.lic` и `eve-ng.nolic` **не изменяются**. Не меняется и сам механизм проверки ionCube-лицензии в файле лицензии. Хук не отключает проверку онлайн-статуса freemium (см. ограничения).

### Опорные функции

Хук определяет нужные функции по именам (`eveFreemiumNodeCap`, `freemiumAllowsAdminOnly`, `new_ioncube_license_properties`) и меняет только заранее известные литералы/вызовы. Если на стенде версия EVE-NG или ionCube Loader отличается от протестированной, поведение нужно проверять отдельно.

## Что изменяется на диске

Установщик создаёт или заменяет:

```text
/opt/eve-ng-patch/ic_patch.so          runtime-хук
/opt/eve-ng-patch/ic_patch.c           исходник хука для аудита/пересборки
/opt/eve-ng-patch/env                  LD_PRELOAD=...
/etc/sudoers.d/eve-ng-patch            env_file для www-data
/etc/systemd/system/apache2.service.d/eve-ng-patch.conf
                                        Environment=LD_PRELOAD=...
/root/eve-ng-node-role-unlock-backup-<timestamp>/
                                        копии заменённых файлов
```

В MySQL:

- создаётся триггер `trg_eve_license_editor_user_session_mask`;
- существующие значения `users.session` для `editor`/`user` обнуляются один раз;
- триггер `trg_eve_license_admin_session_mask` не трогается.

Установщик **не** меняет:

- `/opt/unetlab/html/includes/functions.php`;
- `/opt/unetlab/html/api.php`;
- `/opt/unetlab/wrappers/unl_wrapper`;
- `/opt/unetlab/html/eve-ng.lic` и `eve-ng.nolic`;
- файлы первого этапа.

## Требования и совместимость

Проверено на:

- EVE-NG **7.4.0-2-PRO**;
- Ubuntu 24.04;
- PHP **8.3.6**, ionCube Loader **15.5.0**, Apache 2.4 + mod_php;
- x86_64;
- MySQL 8.0;
- повторная проверка 19.12.2026 — чистая установка EVE-NG Pro 7.4.0-2-PRO из **EVE-NG Pro Full ISO 7.4.0-2** (10 ГБ, with dockers; ссылки и подробности — в [README.md](README.md#чистая-установка-eve-ng)).

Ожидаются:

- root-доступ к стенду;
- если MySQL `root@localhost` требует пароль (ошибка `1045 ... using password: NO`), выполните [Этап 0](README.md#этап-0-проверка-стенда) — `.mylogin.cnf` login-path `client` или `EVE_DB_PASSWORD`;
- установленный этап 1 (проверка предупреждает, если триггер этапа 1 не найден);
- стандартный пользователь Apache `www-data`;
- стандартное правило EVE-NG, разрешающее `www-data` запускать `sudo /opt/unetlab/wrappers/unl_wrapper`;
- `payload/ic_patch.so` из этого архива (SHA-256 проверяется установщиком).

Пакет содержит заранее собранный `payload/ic_patch.so` для PHP 8.3 x86_64. Исходник `payload/ic_patch.c` приложен для аудита и пересборки. При другой версии PHP/ionCube/архитектуры пересоберите `.so` и обновите хеш в скрипте (или используйте `--force` только после осознанной проверки).

## Порядок установки

> [!IMPORTANT]
> Сначала установите этап 1. Он снимает лимит 2 admin-сессии. Этап 2 рассчитан на работу **совместно** с ним. Если установить только этап 2, лимит 7 нод и роли editor/user снимутся, но лимит 2 admin-сессий останется.

> [!WARNING]
> Если ранее был установлен этап 2 **v2.0.0**, его триггер записывал `users.session = 0`. Для обновления до **v2.0.1** выполните `bash eve-ng-node-role-unlock.sh install --force` либо `rollback`, затем `install`.

> [!TIP]
> Если оба архива уже скопированы на сервер вручную, готовые команды распаковки и установки — в разделе [«Если архивы уже скопированы вручную»](README.md#если-архивы-уже-скопированы-вручную).

> [!NOTE]
> Если MySQL root требует пароль и подключение даёт `ERROR 1045`, сначала выполните [Этап 0](README.md#этап-0-проверка-стенда).

### 1. Этап 1 — admin-сессии

```bash
cd eve-ng-admin-session-unlock
sudo bash eve-ng-admin-session-unlock.sh install
sudo bash eve-ng-admin-session-unlock.sh status
```

Подробности — в README этапа 1. Проверьте, что триггер `trg_eve_license_admin_session_mask` присутствует.

### 2. Этап 2 — ноды и роли

Распакуйте архив и проверьте хеши:

```bash
tar -xzf eve-ng-node-role-unlock-v2.0.1.tar.gz
cd eve-ng-node-role-unlock
sha256sum -c SHA256SUMS
```

Предварительный просмотр без изменений:

```bash
sudo bash eve-ng-node-role-unlock.sh install --dry-run
```

Установка:

```bash
sudo bash eve-ng-node-role-unlock.sh install
```

Установщик:

1. проверит версии, MySQL, пользователя `www-data`, правило sudo для `unl_wrapper` и SHA-256 хука;
2. установит `ic_patch.so`, `ic_patch.c` и `env`;
3. установит `sudoers`-правило и systemd-drop-in;
4. перезапустит `apache2`;
5. выполнит HTTP self-test: `eveFreemiumNodeCap()` должен вернуть `100`, роли `admin`/`editor`/`user` должны быть разрешены, `editors`/`users` в license props — не меньше 1000;
6. создаст/проверит триггер сессий `editor`/`user` и обнулит существующие счётчики;
7. выполнит smoke-тест `unl_wrapper -a platform` через sudo от `www-data`.

После установки:

```bash
sudo bash eve-ng-node-role-unlock.sh status
```

Ожидаемый результат: `[ OK ] Stage-2 patch status: installed.`.

### 3. Если установка прервалась

- Если ошибка возникла до перезапуска Apache, проверьте `status` и журналы; при необходимости запустите `rollback`.
- Если ошибка возникла после установки файлов/перезапуска, `status` покажет, какие компоненты отсутствуют. Для чистого удаления используйте:

```bash
sudo bash eve-ng-node-role-unlock.sh rollback
```

## Проверка после установки

1. Создайте тестовые учётные записи с ролями `editor` и `user` (через UI/API/БД) с известным паролем.
2. Войдите под `editor` и под `user` в веб-интерфейс EVE-NG. Оба входа должны завершиться успешно.
3. Проверьте, что API сохраняет роли:
   - `GET /api/auth` для `editor` возвращает `"role":"editor"`;
   - `GET /api/auth` для `user` возвращает `"role":"user"`.
   Если видите `"role":"admin"` у editor/user, значит, хук в Apache не применился или license props не пропатчены.
4. Создайте лабораторию от имени `editor`, добавьте в неё ноду и запустите её. Запуск должен пройти без ошибок `Freemium edition: only administrators may start nodes (30)` и без `Insufficient Licenses` при входе.
5. Проверьте, что `admin` по-прежнему может войти и работает (этап 1 не сломан).
6. Проверьте лимит нод:
   - в тесте на стенде были добавлены 8 фиктивных строк `console` с `template='qemu'` (не `vpcs`); `checkFreemiumCapacity(1)` разрешал старт, а при 8+93=101 возвращал код 29;
   - через API и `unl_wrapper` была запущена реальная VPCS-нода при 8 фиктивных строках — это подтверждает, что старый лимит 7 больше не срабатывает.
   Обычный сценарий: до 100 одновременно работающих нод; 101-я должна отклоняться с кодом 29.

> [!NOTE]
> Полный нагрузочный тест 100 реальных QEMU-нод на тестовом стенде не проводился: проверялись логика `eveFreemiumNodeCap()`/`checkFreemiumCapacity()`, поведение API и `unl_wrapper`, а также реальный запуск VPCS-нод при наличии 8 фиктивных строк `console`. На вашем стенде с образами можно повторить старт 8–100 нод.

## Результаты тестирования

Проверено **18.12.2026** на тестовом стенде EVE-NG 7.4.0-2-PRO:

| Проверка | Результат |
|---|---|
| Вход `admin` (этап 1) | успешно, 200 |
| Вход `admin` после этапа 2 | успешно, 200 |
| Вход `editor` до этапа 2 | ограничение входа / 402 Insufficient Licenses |
| Вход `editor` после этапа 2 | успешно, 200 |
| Вход `user` после этапа 2 | успешно, 200 |
| `/api/auth` для `editor` | `"role":"editor"` (роль сохранена) |
| `/api/auth` для `user` | `"role":"user"` (роль сохранена) |
| Старт VPCS-ноды от `editor` через API и `unl_wrapper` | успешно, 200 |
| `eveFreemiumNodeCap()` после хука | `100` |
| `checkFreemiumCapacity()` при 8 строках qemu: +1 | `allowed=true, cap=100` |
| `checkFreemiumCapacity()` при 8 строках qemu: +93 (итого 101) | `allowed=false, code=29` |
| Старт реальной VPCS-ноды при 8 фиктивных строках qemu | успешно (API 200, wrapper start) |
| Self-test установщика | пройден |

Повторная проверка **19.12.2026** на чистой установке EVE-NG Pro 7.4.0-2-PRO из Full ISO подтвердила: этап 1 выдержал 31 admin-сессию (31/31 `GET /api/auth` через 85 с с периодическими запросами), `editor`/`user` входят после этапа 2 с сохранением ролей, а `editor` запустил 8 VPCS-нод подряд. На проверочной VM отсутствовал `/dev/kvm`, поэтому QEMU-образы в этой проверке не запускались; для них нужна вложенная виртуализация.

**29.12.2026:** после исправления значение `users.session` изменено с `0` на `1`; на чистой EVE-NG Pro 7.4.0-2-PRO проверены 30 одновременных admin-сессий (все входы и `GET /api/auth` — `200`), сохранение сессий admin/editor/user без запросов более 45 с и лицензионный счётчик `0`. Подробности — в [VERIFICATION.md](VERIFICATION.md).

## Откат

```bash
sudo bash eve-ng-node-role-unlock.sh rollback
```

Откат:

- удаляет триггер `trg_eve_license_editor_user_session_mask`;
- удаляет `/etc/sudoers.d/eve-ng-patch` и systemd-drop-in;
- перезапускает Apache без хука;
- удаляет `/opt/eve-ng-patch/ic_patch.so`, `/opt/eve-ng-patch/env`, `/opt/eve-ng-patch/ic_patch.c`;
- **не трогает** триггер этапа 1 `trg_eve_license_admin_session_mask`.

Если нужно вернуть лимит 2 admin-сессии, после этапа 2 выполните откат этапа 1:

```bash
cd eve-ng-admin-session-unlock
sudo bash eve-ng-admin-session-unlock.sh rollback
```

Значения `users.session`, обнулённые триггерами, не восстанавливаются. После отката новые входы снова будут их заполнять обычным образом.

## Ограничения и известные особенности

- **Онлайн-проверка freemium остаётся.** Патч меняет лимит нод (7 → 100) и ролевую проверку, но не отключает `isOnlineFreemiumGranted()`/`resolveAndEnforceLicenseState()`. При недействительном онлайн-состоянии EVE-NG старт нод всё ещё может быть отклонён (коды 98/99), а фоновая проверка может остановить ноды. На протестированном стенде онлайн-состояние было валидно. Это не «полностью офлайн-лицензия».
- **Текст ошибки 29** в штатных сообщениях EVE-NG может по-прежнему содержать «maximum 7 running nodes»; фактический лимит в коде — 100. Сообщение находится в зашифрованных языковых данных и в этом патче не переписывается.
- **`users.session` для ролей устанавливается в 1.** Это ненулевое, но заведомо старое значение: лицензионный счётчик `session > now-60` его не учитывает, а EVE-NG не считает сессию отсутствующей. Значение `0` в некоторых сборках приводило к удалению записи из `users_session_mem` и разлогину. Активные сессии хранятся в `users_session_mem`; нормальный idle-timeout сессий сохраняется.
- **Не-UTC часовой пояс.** Даже при `users.session = 1` сервис `session-sync` на не-UTC стенде может удалять записи `users_session_mem` с запасом по часовому поясу и разлогинивать пользователей. Проверьте `bash eve-ng-session-sync-tz-fix.sh status`; при необходимости выполните `bash eve-ng-session-sync-tz-fix.sh install` (см. [README.md](README.md#часовой-пояс-session-sync)).
- **В API-ответе license counts** для `editors`/`users` могут отображаться как `1000`, потому что хук поднимает эти свойства в памяти. Это не реальные купленные лицензии, а часть обхода.
- **Только PHP-путь через Apache и `unl_wrapper` под sudo.** Прямой запуск `unl_wrapper` от root в обход sudo/`www-data` может не получить хук и будет использовать старые проверки. Штатный UI/API использует `sudo` и покрыт патчем.
- **Зависимость от версии.** Хук рассчитан на EVE-NG 7.4.0-2-PRO / ionCube Loader 15.5.0 / PHP 8.3 и имена функций, указанные выше. После обновления EVE-NG установщик нужно перепроверить; при изменении структуры ionCube-исполнителя может потребоваться пересборка/адаптация хука.
- **Фоновые PHP-сервисы** (`licserver`, `cpulimit_daemon`) не загружают хук. На тестовом стенде лимиты нод/ролей проверялись через API и `unl_wrapper`; если в вашей версии фоновый сервис начнёт применять лицензионный cap, это потребует отдельного анализа.
- **Онлайн/оффлайн-лицензия:** для полностью автономной вечной лицензии этот патч не предназначен; он снимает конкретные ограничения freemium-режима.
- **Безопасность sudoers-обвязки:** `env_file` задаёт `LD_PRELOAD` для всех `sudo`-команд пользователя `www-data` (в штатной EVE это `unl_wrapper` и `/bin/fuser`). Это сделано намеренно, чтобы wrapper получил хук; учитывайте при аудите.

## Диагностика

```bash
# Состояние установки
sudo bash eve-ng-node-role-unlock.sh status

# Ручная runtime-проверка через локальный Apache (аналог self-test установщика)
cat > /opt/unetlab/html/_eve_check.php <<'PHP'
<?php
require_once '/opt/unetlab/html/includes/functions.php';
header('Content-Type: application/json');
echo json_encode([
    'cap' => eveFreemiumNodeCap(),
    'admin' => freemiumAllowsAdminOnly('admin'),
    'editor' => freemiumAllowsAdminOnly('editor'),
    'user' => freemiumAllowsAdminOnly('user'),
    'node_editor' => freemiumAllowsNodeStart('editor'),
]);
PHP
curl -sk --max-time 15 https://127.0.0.1/_eve_check.php
rm -f -- /opt/unetlab/html/_eve_check.php
# Ожидается: {"cap":100,"admin":true,"editor":true,"user":true,"node_editor":true}

# Проверка systemd/Apache
systemctl status apache2
systemctl cat apache2 | grep -A2 'eve-ng-patch'
journalctl -u apache2 --since '10 minutes ago'

# Проверка env_file
cat /etc/sudoers.d/eve-ng-patch
cat /opt/eve-ng-patch/env

# Проверка триггеров
mysql eve_ng_db -e "SHOW TRIGGERS LIKE 'trg_eve_license_%';"

# Проверка, что Apache-процесс получил LD_PRELOAD
pid=$(systemctl show -p MainPID --value apache2)
tr '\0' '\n' < /proc/$pid/environ | grep '^LD_PRELOAD='
```

Если установщик запускался с `--skip-selftest`, выполните функциональную проверку вручную (editor/user login + `/api/auth` + старт ноды).

## Безопасность

- Скрипт и хук не меняют зашифрованные файлы EVE-NG и лицензионный файл; проверяйте `eve-ng.lic` после установки.
- Хук устанавливается с правами root и загружается в root-процессы; используйте только проверенный архив и сверяйте SHA-256.
- `ic_patch.so` собирается из предоставленного `ic_patch.c`; исходник приложен для аудита.
- Установщик создаёт резервные копии заменённых файлов в `/root/eve-ng-node-role-unlock-backup-*`.
- Не запускайте `unl_wrapper` и не меняйте `functions.php` во время установки/отката.
- После установки перезапустите браузер/заново войдите, чтобы получить свежие сессии.
- Удалите временные тестовые учётные записи после проверки.

## Структура пакета

```text
eve-ng-node-role-unlock/
├── eve-ng-node-role-unlock.sh   установщик/статус/откат
├── payload/
│   ├── ic_patch.c               исходник runtime-хука
│   └── ic_patch.so              собранный хук для PHP 8.3 x86_64
├── README.md                    этот файл
├── LICENSE                      MIT
├── THIRD-PARTY-NOTICES.md       лицензия ionCube unpacker и атрибуция
└── SHA256SUMS                   хеши файлов пакета
```

Репозиторий проекта: [r00t-man/eve-ng](https://github.com/r00t-man/eve-ng).

## Сторонний код и лицензии

`payload/ic_patch.c` основан на проекте [portbuster/ioncube-unpacker](https://codeberg.org/portbuster/ioncube-unpacker) (MIT, Copyright (c) 2026 ionCube unpacker contributors). Исходный проект, в свою очередь, следует технике из статьи Julien Voisin «Unpacking ionCube». Полный текст MIT-лицензии и атрибуция находятся в `THIRD-PARTY-NOTICES.md`.

## История изменений

### v2.0.1 — 2026-12-29

- Триггер сессий `editor`/`user` теперь записывает `users.session = 1` вместо `0` (ненулевое значение вне 60-секундного окна учёта лицензии). Это устраняет разлогин, который мог возникать из-за удаления записи `users_session_mem` при `session = 0`.
- Совместимо с этапом 1 v1.0.1; при обновлении установите его с `--force` или через `rollback` → `install`.

### v2.0.0 — 2026-12-18

- Добавлен runtime-хук для `eveFreemiumNodeCap()`: лимит 7 → 100.
- Роли `editor` и `user` допущены к входу, запуску нод и HTML5 Desktop (в пределах онлайн-режима).
- Сохранение фактической роли `editor`/`user` в API через поднятие `editors`/`users` в license props.
- MySQL-триггер для сессий `editor`/`user`.
- Установщик: systemd-drop-in для Apache, `sudoers env_file` для `unl_wrapper`, проверка payload SHA-256, self-test, `status`, `rollback`.

## Лицензия

Код установщика и документация распространяются по MIT. См. [LICENSE](LICENSE). Сторонние компоненты — по их лицензиям (см. `THIRD-PARTY-NOTICES.md`).

## Дисклеймер

EVE-NG — продукт EVE-NG Ltd. Этот репозиторий не является официальным продуктом EVE-NG. Патч изменяет поведение лицензионных проверок в тестовой среде и может не соответствовать условиям вашей лицензии/договора. Используйте только на стендах, где у вас есть право на такие изменения. Автор не несёт ответственности за потерю данных, нарушение лицензионных соглашений или простой.
