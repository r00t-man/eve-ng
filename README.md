# EVE-NG Pro 7.4.0-2-PRO — снятие freemium-ограничений

![EVE-NG](https://img.shields.io/badge/EVE--NG-7.4.0--2--PRO-2b6cb0?style=flat-square)
![Платформа](https://img.shields.io/badge/%D0%BF%D0%BB%D0%B0%D1%82%D1%84%D0%BE%D1%80%D0%BC%D0%B0-Ubuntu%2024.04-E95420?style=flat-square)
![Оболочка](https://img.shields.io/badge/%D0%BE%D0%B1%D0%BE%D0%BB%D0%BE%D1%87%D0%BA%D0%B0-Bash-4EAA25?style=flat-square)
![Версия](https://img.shields.io/badge/%D0%B2%D0%B5%D1%80%D1%81%D0%B8%D1%8F%20%D1%80%D0%B5%D0%BF%D0%BE%D0%B7%D0%B8%D1%82%D0%BE%D1%80%D0%B8%D1%8F-2.0.1-blue?style=flat-square)
[![Лицензия: MIT](https://img.shields.io/badge/%D0%BB%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-MIT-green?style=flat-square)](LICENSE)
![Статус](https://img.shields.io/badge/%D1%81%D1%82%D0%B0%D1%82%D1%83%D1%81%20%D0%BF%D1%80%D0%BE%D0%B2%D0%B5%D1%80%D0%B5%D0%BD%D0%BE-2ea44f?style=flat-square)
![GiS_NUR](https://img.shields.io/badge/GiS__NUR-blue?style=flat-square)

Скрипт снимает ограничение EVE-NG Pro в режиме `unlicensed/freemium` на **две одновременные admin-сессии**. Проверено на **30 одновременно вошедших администраторах**. Файлы лицензии, ionCube-код и PHP-файлы EVE-NG не изменяются.

Проверка 19.12.2026 проведена на чистой EVE-NG Pro **7.4.0-2-PRO**, установленной из **EVE-NG Pro Full ISO 7.4.0-2** (10 ГБ, with dockers). Ссылки на ISO и результаты — в разделе [Чистая установка EVE-NG](#чистая-установка-eve-ng).

## ⚠️ ЭТАП 0 + ДВА ЭТАПА — ВАЖНО

| Шаг | Этап | Что делает | Пакет |
|---|---|---|---|
| **0** | **Проверка стенда** | Проверяет MySQL, версию EVE-NG Pro 7.4.0-2-PRO, схему БД, тела триггеров, `TZ` у `session-sync` и окружение; при ошибке `1045` подсказывает настройку доступа | [eve-ng-preflight-check.sh](https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-preflight-check.sh) |
| **1** | **Admin-сессии** | Снимает лимит **2 одновременных admin-сессий** | [eve-ng-admin-session-unlock v1.0.1](https://github.com/r00t-man/eve-ng/releases/tag/v1.0.1) |
| **2** | **Ноды и роли** | Поднимает лимит **7 → 100**; разрешает `editor`/`user`; сохраняет их роли в API | [eve-ng-node-role-unlock v2.0.1](https://github.com/r00t-man/eve-ng/releases/tag/v2.0.1) |

> [!IMPORTANT]
> **Порядок:** сначала [этап 0 — проверка стенда](#этап-0-проверка-стенда), затем **этап 1**, затем **этап 2**. Этот README описывает **этап 1**. <br>
> Документация этапа 2: [README.node-role.md](README.node-role.md). Если установить только этап 2, лимит 2 admin-сессий останется.

> [!WARNING]
> Это не подмена лицензии и не взлом license-файла. Патч меняет только подсчёт активных администраторов при входе через MySQL-триггер. Применяйте на стендах, где у вас есть право вносить изменения. Если установлен **только** этот первый этап, freemium-ограничения на роли `editor`/`user` и на 7 нод сохраняются; их снимает [второй этап](README.node-role.md).

> [!NOTE]
> **Root и sudo.** В примерах ниже команды показаны с `sudo`. Если вы уже вошли на сервер как `root` (`id -u` → `0`), `sudo` можно не писать: например, `bash eve-ng-admin-session-unlock.sh install`. Установщик всё равно проверяет, что запущен от root.

## С чего начать

**Начните с [этапа 0](#этап-0-проверка-стенда).** Он проверит MySQL, версию EVE-NG Pro 7.4.0-2-PRO, схему базы и окружение, чтобы этапы 1 и 2 прошли без ошибок. Только после зелёной проверки переходите к установке.

Готовая последовательность команд для чистого сервера — в разделе [Быстрый старт на новом сервере](#быстрый-старт-на-новом-сервере).

[![Этап 0 — проверить стенд](https://img.shields.io/badge/%D0%AD%D1%82%D0%B0%D0%BF%200-%D0%BF%D1%80%D0%BE%D0%B2%D0%B5%D1%80%D0%B8%D1%82%D1%8C%20%D1%81%D1%82%D0%B5%D0%BD%D0%B4-2ea44f?style=for-the-badge)](#этап-0-проверка-стенда)
[![Этап 1 — admin сессии](https://img.shields.io/badge/%D0%AD%D1%82%D0%B0%D0%BF%201-admin%20%D1%81%D0%B5%D1%81%D1%81%D0%B8%D0%B8-1f6feb?style=for-the-badge)](#установка)
[![Этап 2 — ноды и роли](https://img.shields.io/badge/%D0%AD%D1%82%D0%B0%D0%BF%202-%D0%BD%D0%BE%D0%B4%D1%8B%20%D0%B8%20%D1%80%D0%BE%D0%BB%D0%B8-8957e5?style=for-the-badge)](README.node-role.md)
[![Образы — набор образов](https://img.shields.io/badge/%D0%9E%D0%B1%D1%80%D0%B0%D0%B7%D1%8B-%D0%BD%D0%B0%D0%B1%D0%BE%D1%80%20%D0%BE%D0%B1%D1%80%D0%B0%D0%B7%D0%BE%D0%B2-6e7781?style=for-the-badge)](IMAGE-PACK.md)
[![Проверка — журнал проверок](https://img.shields.io/badge/%D0%9F%D1%80%D0%BE%D0%B2%D0%B5%D1%80%D0%BA%D0%B0-%D0%B6%D1%83%D1%80%D0%BD%D0%B0%D0%BB%20%D0%BF%D1%80%D0%BE%D0%B2%D0%B5%D1%80%D0%BE%D0%BA-bf8700?style=for-the-badge)](VERIFICATION.md)

## Быстрый старт на новом сервере

Для чистой EVE-NG Pro **7.4.0-2-PRO**, команды от `root`. Перезагрузка сервера не требуется. Если MySQL root требует пароль (ошибка `1045`), сначала выполните команду из примечания после блока — иначе не сработают `mysqldump` и проверка.

```bash
cd /root
git clone https://github.com/r00t-man/eve-ng.git
cd eve-ng
sha256sum -c SHA256SUMS

B=/root/eve-ng-backup-$(date +%Y%m%d-%H%M%S)
mkdir -p "$B"
mysqldump --single-transaction --routines --triggers --events eve_ng_db > "$B/eve_ng_db.sql"

bash eve-ng-preflight-check.sh

# не-UTC сервер: убрать сдвиг TZ у session-sync; на UTC можно пропустить
bash eve-ng-session-sync-tz-fix.sh install
bash eve-ng-preflight-check.sh

bash eve-ng-admin-session-unlock.sh install
bash eve-ng-admin-session-unlock.sh status

bash eve-ng-node-role-unlock.sh install
bash eve-ng-node-role-unlock.sh status

bash eve-ng-preflight-check.sh --no-color
```

Если MySQL вернул `1045`, сначала выполните:

```bash
(umask 077; mysql_config_editor set --login-path=client --host=localhost --user=root --password)
```

Этап 2 перезапускает Apache — это штатно. На сервере со старыми патчами используйте `--force install` для этапов 1 и 2. После установки проверьте вход `editor`/`user` и запуск 8-й ноды. Подробные проверки — в разделах [Проверка](#проверка) и [Диагностика](#диагностика).

## Содержание

<details>
<summary>Полное содержание</summary>

- [Быстрый старт на новом сервере](#быстрый-старт-на-новом-сервере)
- [Скачать](#скачать)
- [Что исправляет каждый этап](#что-исправляет-каждый-этап)
- [Параметры и действия скриптов](#параметры-и-действия-скриптов)
- [Проверка целостности](#проверка-целостности)
- [Что это](#что-это)
- [Второй этап: ноды и роли](#второй-этап-ноды-и-роли)
- [Как добавить пользователя](#как-добавить-пользователя)
- [Образы устройств (набор образов)](#образы-устройств-набор-образов)
- [Eltex vESR](#eltex-vesr)
- [Как это работает](#как-это-работает)
- [Возможности](#возможности)
- [Совместимость](#совместимость)
- [Чистая установка EVE-NG](#чистая-установка-eve-ng)
- [Требования](#требования)
- [Этап 0: проверка стенда](#этап-0-проверка-стенда)
- [Установка](#установка)
- [Если архивы уже скопированы вручную](#если-архивы-уже-скопированы-вручную)
- [Проверка](#проверка)
- [Откат](#откат)
- [Ограничения](#ограничения)
- [Диагностика](#диагностика)
- [Безопасность](#безопасность)
- [Структура репозитория](#структура-репозитория)
- [История изменений](#история-изменений)
- [Лицензия](#лицензия)
- [Дисклеймер](#дисклеймер)
</details>

## Скачать

| Артефакт | Ссылка |
|---|---|
| **Скрипт этапа 0 — проверка стенда** | [eve-ng-preflight-check.sh](https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-preflight-check.sh) |
| **Исправление TZ для session-sync** (нужно на не-UTC стендах) | [eve-ng-session-sync-tz-fix.sh](https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-session-sync-tz-fix.sh) |
| **Скрипт этапа 1** | [eve-ng-admin-session-unlock.sh](https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-admin-session-unlock.sh) |
| **Архив этапа 1 v1.0.1** (скрипт + документация + лицензия) | [eve-ng-admin-session-unlock-v1.0.1.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/v1.0.1/eve-ng-admin-session-unlock-v1.0.1.tar.gz) |
| **Этап 2, архив v2.0.1** (ноды 100 + роли editor/user) | [eve-ng-node-role-unlock-v2.0.1.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/v2.0.1/eve-ng-node-role-unlock-v2.0.1.tar.gz) |
| **Образы устройств, набор образов v1.0.0** (Cisco + MikroTik; опционально Cat9k) | [eve-ng-image-pack-v1.0.0.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/eve-ng-image-pack-v1.0.0.tar.gz) — [инструкция](IMAGE-PACK.md) |
| **Eltex vESR 1.46.2** (официальный, демо; serial-образ) | [GitHub Release](https://github.com/r00t-man/eve-ng/releases/tag/eltex-v1.46.2) — [полный комплект](https://cloud.mail.ru/public/rqGu/J8Nch2Hq4) — [инструкция](ELTEX-VESR.md) |
| **Документация этапа 2** | [README.node-role.md](https://raw.githubusercontent.com/r00t-man/eve-ng/main/README.node-role.md) |
| **Контрольные суммы** | [SHA256SUMS](https://raw.githubusercontent.com/r00t-man/eve-ng/main/SHA256SUMS) |
| **Исходники тега v1.0.1** | [архив GitHub](https://github.com/r00t-man/eve-ng/archive/refs/tags/v1.0.1.tar.gz) |
| **Исходники тега v2.0.1** | [архив GitHub](https://github.com/r00t-man/eve-ng/archive/refs/tags/v2.0.1.tar.gz) |

Клонирование репозитория:

```bash
git clone https://github.com/r00t-man/eve-ng.git
cd eve-ng
```

Если репозиторий приватный, используйте `git clone` или скачивание через GitHub со своей учётной записью.

## Что исправляет каждый этап

| Этап | Скрипт | Что исправляет | Что меняет на стенде |
|---|---|---|---|
| 0 | `eve-ng-preflight-check.sh` v1.0.1 | Проверяет готовность стенда: версию EVE-NG, MySQL, схему `users`/`users_session_mem`, тела триггеров, `TZ` процесса `session-sync`, службы, sudo и `/dev/kvm`. | Ничего; только чтение. |
| 1 | `eve-ng-admin-session-unlock.sh` v1.0.1 | Снимает лимит **2 одновременных admin-сессий**. | MySQL-триггер `trg_eve_license_admin_session_mask`: для `role='admin'` пишет `users.session=1`; лицензионный счётчик видит `0`. |
| 2 | `eve-ng-node-role-unlock.sh` v2.0.1 | Поднимает лимит нод **7 → 100**, разрешает `editor`/`user`, сохраняет их роли в API. | MySQL-триггер `trg_eve_license_editor_user_session_mask`; runtime-хук `ic_patch.so` в Apache и `unl_wrapper`; systemd drop-in и sudoers `env_file`. Перезапускает Apache. |
| TZ | `eve-ng-session-sync-tz-fix.sh` v1.0.0 | Убирает ранний разлогин на не-UTC стендах: `session-sync` перестаёт удалять `users_session_mem` с запасом по часовому поясу. | systemd drop-in `Environment=TZ=UTC` для `session-sync`; перезапускает только `session-sync`. |

Этап 2 не заменяет этап 1. Этап 1 не поднимает лимит нод и не открывает роли `editor`/`user`. TZ helper не меняет триггеры. Файлы лицензии и зашифрованные PHP-файлы EVE-NG не изменяются; экран лицензии может по-прежнему показывать 2 администратора.

## Параметры и действия скриптов

| Действие / параметр | Где | Что делает |
|---|---|---|
| `install` | Этапы 1/2, TZ helper | Создать триггер/хук или добавить `TZ=UTC` для `session-sync`. |
| `status` / `verify` | Все скрипты | Проверить состояние; код `0` — всё корректно. |
| `rollback` / `uninstall` | Этапы 1/2, TZ helper | Откатить только этот этап. |
| `--dry-run` / `-n` | Этапы 1/2, TZ helper | Показать действия без изменений. |
| `--force` / `-f` | Этапы 1/2 | Заменить старый или конфликтующий триггер (нужно для v1.0.0/v2.0.0). |
| `--database DB` / `--db DB` | Этапы 1/2 | Указать другое имя БД (по умолчанию `eve_ng_db`). |
| `--skip-selftest` | Этап 2 | Пропустить HTTP self-test, если HTTP(S) недоступен с хоста. |
| `--color` / `--no-color` | Этап 0 | Включить или выключить цвет; также работают `NO_COLOR=1` и `FORCE_COLOR=1`. |
| `-h` / `--help` | Все скрипты | Показать справку. |
| `EVE_DB_HOST`, `EVE_DB_PORT`, `EVE_DB_USER`, `EVE_DB_PASSWORD`, `EVE_DB_NAME` | Этапы 0/1/2 | Нестандартное подключение к MySQL; по умолчанию локальный Unix-socket, `root`, `eve_ng_db`. |

У этапов 1 и 2 действие по умолчанию — `install`, у TZ helper — `status`.

## Проверка целостности

### Файлы репозитория

После клонирования:

```bash
sha256sum -c SHA256SUMS
```

### Скачанный архив

Скачайте `SHA256SUMS` и архив в один каталог. В `SHA256SUMS` строка архива имеет путь `dist/eve-ng-admin-session-unlock-v1.0.1.tar.gz`. Проверьте хеш:

```bash
grep 'dist/eve-ng-admin-session-unlock-v1.0.1.tar.gz' SHA256SUMS
sha256sum eve-ng-admin-session-unlock-v1.0.1.tar.gz
```

Хеши должны совпасть.

### Содержимое архива

После распаковки:

```bash
cd eve-ng-admin-session-unlock
sha256sum -c SHA256SUMS
```

Внутренний `SHA256SUMS` покрывает скрипт, README.md и LICENSE.

## Что это

Небольшой Bash-инсталлятор для тестовых и учебных стендов EVE-NG Pro **7.4.0-2-PRO**. Он создаёт в базе `eve_ng_db` триггер, из-за которого лицензионный подсчёт активных администраторов всегда возвращает `0`. После этого через штатный веб-интерфейс EVE-NG могут одновременно войти 30 и более администраторов.

Первый этап решает ровно одну задачу: **убрать лимит одновременных admin-сессий**. Он не заменяет лицензионный ключ, не меняет экран `System → License` и не включает в freemium-режиме роли `editor`/`user` или дополнительные ноды. Это делает второй этап.

## Второй этап: ноды и роли

Второй этап — отдельный пакет `eve-ng-node-role-unlock` v2.0.1:

- поднимает лимит нод с **7 до 100**;
- разрешает роли `editor` и `user` и сохраняет их роли в API (без превращения в `admin`);
- обнуляет лицензионный подсчёт сессий `editor`/`user` MySQL-триггером;
- использует runtime-хук, загружаемый в Apache через systemd и в `unl_wrapper` через `sudoers env_file`.

Порядок установки:

1. Установите и проверьте **этап 1** (этот документ).
2. Установите **этап 2**:
   ```bash
   tar -xzf eve-ng-node-role-unlock-v2.0.1.tar.gz
   cd eve-ng-node-role-unlock
   sudo bash eve-ng-node-role-unlock.sh install
   sudo bash eve-ng-node-role-unlock.sh status
   ```
3. Проверьте вход `editor`/`user`, сохранение их роли в `/api/auth` и запуск ноды.

Подробности, механизм, откат, ограничения и результаты тестов — в [README.node-role.md](README.node-role.md). Второй этап не заменяет первый: триггер admin-сессий остаётся на месте.

## Как добавить пользователя

Подробная инструкция: [USER-MANAGEMENT.md](USER-MANAGEMENT.md).

Быстро через веб-интерфейс:

1. Войдите под учётной записью с ролью `admin`.
2. Откройте **Management → User Management**.
3. Нажмите **Add User** и заполните `User Name`, `Password`, `Confirm Password`, `Authentication = internal`, `Name`, `Email`, `Role` (`admin`/`editor`/`user`).
4. Нажмите **Save** и проверьте вход под новой учётной записью.

В [USER-MANAGEMENT.md](USER-MANAGEMENT.md) также описаны варианты через API и MySQL для локальных учётных записей (например, при массовом создании).

## Образы устройств (набор образов)

Готовый базовый набор образов для макетирования — в [GitHub Release images-v1.0.0](https://github.com/r00t-man/eve-ng/releases/tag/images-v1.0.0):

- Cisco vIOS Router (15.9) и vIOS Switch;
- Cisco IOL L3 (15.7) и IOL L2 (две версии);
- Cisco IOS 3725 и 7206VXR для Dynamips;
- MikroTik RouterOS CHR 7.5;
- опционально Catalyst 9000v 17.10.01prd7 (два part-файла; требует ~18 ГБ RAM).

Базовый архив: [eve-ng-image-pack-v1.0.0.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/eve-ng-image-pack-v1.0.0.tar.gz). Просто распакуйте и скопируйте `addons/.` в `/opt/unetlab/addons/`, затем выполните `unl_wrapper -a fixpermissions`. Подробный состав, SHA-256, установка Cat9k и лицензионные оговорки — в [IMAGE-PACK.md](IMAGE-PACK.md).

## Eltex vESR

Официальный комплект **Eltex vESR 1.46.2 build17** получен от Eltex. Для EVE-NG нужен только serial-образ; он и `.md5` доступны в [GitHub Release eltex-v1.46.2](https://github.com/r00t-man/eve-ng/releases/tag/eltex-v1.46.2). Полный комплект (ISO, VGA, VDI, VMDK, firmware, PDF) — в [облаке владельца](https://cloud.mail.ru/public/rqGu/J8Nch2Hq4).

Это настоящая ОС ESR 1.46.2 (не заглушка), но без ELM-лицензии работает в демо-режиме: 1 Мбит/с, 2 IPsec-туннеля, ограничения RIB BGP/OSPF/RIP/ISIS, SLA отключена. Для EVE-NG использовать `vesr-1.46.2-build17-serial.qcow2`; готовый шаблон — [templates/vesr.yml](templates/vesr.yml). Подробная инструкция, проверка версии/лицензии, Proxmox и физический `eve-nur` — в [ELTEX-VESR.md](ELTEX-VESR.md).

## Как это работает

## Как это работает

Ограничение задаётся не строкой `max=2` в конфиге. При входе EVE-NG проверяет количество активных администраторов SQL-запросом:

```sql
SELECT COUNT(session) AS nb
FROM users
WHERE role = 'admin'
  AND session > UNIX_TIMESTAMP() - 60;
```

Если результат превышает лимит из лицензии (для freemium это 2), только что созданная сессия откатывается, а API отвечает:

```json
{"code":402,"data":{"reason":"Insufficient Licenses"}}
```

Патч ставит `BEFORE UPDATE`-триггер на таблицу `users`:

```sql
CREATE TRIGGER trg_eve_license_admin_session_mask
BEFORE UPDATE ON users
FOR EACH ROW
SET NEW.session = IF(NEW.role = 'admin' AND NEW.session IS NOT NULL, 1, NEW.session);
```

Что происходит при входе администратора:

```text
POST /api/auth/login
        │
        ▼
UPDATE users SET session = <now>, cookie = ...
        │
        ▼
BEFORE UPDATE trigger: NEW.session = 1
        │
        ├──► users_session_mem: сохраняется реальная активная сессия
        │
        ▼
SELECT COUNT(session) WHERE role='admin' AND session > now-60  →  0
        │
        ▼
200 OK; cookie выдаётся, пользователь работает
```

Активные сессии продолжают храниться в `users_session_mem`; именно её использует авторизация по cookie. Поле `users.session` у администраторов устанавливается в `1` — это ненулевое, но заведомо старое значение: лицензионный счётчик `session > now-60` его не учитывает, а EVE-NG не считает сессию отсутствующей. Значение `0` в некоторых сборках приводило к тому, что `session-sync` удалял запись из `users_session_mem` и администратора разлогинивало через несколько секунд после входа.

Штатные файлы не меняются: `eve-ng.lic`, `.online_lic_state`, `.freemium_enforce.lock`, `functions.php`, `api.php`, ionCube-код и сервисы `licserver`/`eve-helper` остаются штатными. Изменение находится только в MySQL.

### Часовой пояс `session-sync`

На стендах, где системный часовой пояс не UTC (например, `Asia/Yekaterinburg`, `+05`), `session-sync` сравнивает `users_session_mem.session` с локальным временем и удаляет запись с запасом, равным смещению пояса. Сессия живёт 60 секунд, поэтому запись исчезает на ближайшем 5-секундном цикле, и пользователя разлогинивает, даже если оба триггера записывают `users.session = 1`.

Проверка и исправление:

```bash
curl -fLO https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-session-sync-tz-fix.sh
chmod +x eve-ng-session-sync-tz-fix.sh
bash eve-ng-session-sync-tz-fix.sh status
bash eve-ng-session-sync-tz-fix.sh install
bash eve-ng-session-sync-tz-fix.sh status
```

Скрипт добавляет systemd drop-in `/etc/systemd/system/session-sync.service.d/99-eve-ng-timezone-utc.conf` с `Environment=TZ=UTC`, сохраняет резервную копию и перезапускает только `session-sync` (без перезагрузки сервера). `rollback` удаляет drop-in. На UTC-стендах вмешательство не требуется.

## Возможности

- Идемпотентная установка: повторный запуск не меняет уже корректный триггер.
- Проверка состояния до и после установки.
- `--dry-run` — показать действия без изменения базы.
- `--force` — заменить триггер с тем же именем, если его определение отличается.
- Автоматическая проверка версии EVE-NG и наличия таблиц/колонок.
- Откат одной командой.
- Не требует правки файлов EVE-NG и переустановки пакетов.
- Протестировано на 30 одновременных admin-сессиях и на цикле install → status → rollback → install.
- Технические сообщения скрипта — на английском (для логов и автоматизации); документация — на русском.

### Команды

| Команда | Назначение |
|---|---|
| `bash eve-ng-admin-session-unlock.sh install` | Создать триггер (действие по умолчанию) |
| `bash eve-ng-admin-session-unlock.sh status` | Показать состояние и активные сессии; код `0`, если патч установлен |
| `bash eve-ng-admin-session-unlock.sh rollback` | Удалить триггер и вернуть штатный лимит |
| `bash eve-ng-admin-session-unlock.sh --dry-run install` | Показать, что будет сделано, без изменений |
| `bash eve-ng-admin-session-unlock.sh --force install` | Заменить конфликтующий триггер с тем же именем |
| `bash eve-ng-admin-session-unlock.sh --database eve_ng_db status` | Указать имя базы (по умолчанию `eve_ng_db`) |

## Совместимость

| Компонент | Проверено |
|---|---|
| EVE-NG | 7.4.0-2-PRO |
| ОС | Ubuntu 24.04 |
| MySQL | 8.0.46 |
| PHP | 8.3.6 |
| ionCube Loader | 15.5.0 |
| Клиент MySQL | встроенный `mysql` |

Другие версии EVE-NG не проверялись. Скрипт читает `/opt/unetlab/html/VERSION` и предупреждает, если версия отличается; перед использованием на другой версии проверьте её на тестовом стенде. Скрипт также проверяет наличие таблиц `users` и `users_session_mem` и колонок `users.role`, `users.session`.

## Чистая установка EVE-NG

Проверка 19.12.2026 выполнена на чистой EVE-NG Pro **7.4.0-2-PRO**, установленной с нуля из **EVE-NG Pro Full ISO 7.4.0-2** (10 ГБ, with dockers), а не из обновления или готового образа:

- [EVE-NG Downloads](https://www.eve-ng.net/index.php/download/)
- [EVE-NG-PRO Full ISO 7.4.0-2 — MEGA Mirror](https://mega.nz/file/WlYB3RZR#ezOCEn5yo1YrYdaLAd3iyTW2QyEa2Ak6qQWxFZuXde4)
- [EVE-NG-PRO Full ISO 7.4.0-2 — Direct](https://customers.eve-ng.net/eve-pro-prod-bm-7.4.0-2-full.iso) — `eve-pro-prod-bm-7.4.0-2-full.iso`, 10 549 059 584 байт.

Результаты проверки на чистой установке:

- до патча третий одновременный `admin` получал `402 Insufficient Licenses`, а `editor`/`user` — `401`;
- после этапа 1: 30 admin-сессий одновременно, 30/30 `GET /api/auth` через 85 с с периодическими запросами, лицензионный счётчик `users.session` — `0`;
- после этапа 2: установщик прошёл self-test; `editor`/`user` входят с `200`, их роли сохраняются; `editor` создал лабораторию и запустил 8 VPCS-нод (все `status=2`) — старый лимит 7 пройден; admin-сессия пережила перезапуск Apache;
- `/dev/kvm` на проверочной VM отсутствовал, поэтому QEMU-образы и QEMU-ноды на ней не запускались. Проверка этапов 1/2 выполнена на VPCS. Для QEMU-образов нужен `/dev/kvm` и вложенная виртуализация на гипервизоре.

`status` обоих этапов после установки возвращает `0`; проверены `--dry-run`, повторная идемпотентная установка, а также `rollback` каждого этапа с последующей повторной установкой. Полный журнал проверок — [VERIFICATION.md](VERIFICATION.md).

## Требования

- Для QEMU-нод и образов из [IMAGE-PACK.md](IMAGE-PACK.md) — доступный `/dev/kvm` (проверка: `ls -l /dev/kvm`). Если EVE-NG установлена в виртуальной машине (например, Proxmox), включите вложенную виртуализацию; если это физический сервер (например, `eve-nur`) — проверьте VT-x/AMD-V в BIOS/UEFI и модули `kvm_intel`/`kvm_amd`. Без KVM скрипты этапов 1/2 работают, но QEMU-ноды не запустятся.
- Доступ к стенду по SSH с правами `root` (или другая учётная запись, которой доступен локальный MySQL и право создавать триггеры).
- Запущенный MySQL с базой `eve_ng_db`.
- EVE-NG 7.4.0-2-PRO (тестировалось на этой версии).
- Сделайте резервную копию `eve_ng_db` перед первым применением. Скрипт резервные копии не делает.
- По умолчанию скрипт использует локальный MySQL через Unix-socket как `root`. Если у `root@localhost` парольная аутентификация и `mysql --user=root` не проходит, выполните [Этап 0](#этап-0-проверка-стенда): `.mylogin.cnf` или `EVE_DB_PASSWORD`.

## Этап 0: проверка стенда

Это **не патч**, а обязательная предварительная проверка. Начните с неё, чтобы этапы 1 и 2 прошли без ошибок по MySQL, версии и окружению. Скрипт ничего не меняет: только читает БД, файлы и состояние служб.

```bash
curl -fLO https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-preflight-check.sh
chmod +x eve-ng-preflight-check.sh
bash eve-ng-preflight-check.sh
```

Если репозиторий уже склонирован, достаточно:

```bash
bash eve-ng-preflight-check.sh
```

Скрипт проверяет:

- запуск от `root`;
- что установлена именно **EVE-NG Pro 7.4.0-2-PRO**;
- доступ к MySQL и базе `eve_ng_db`;
- наличие таблиц `users`/`users_session_mem` и нужных колонок;
- какие триггеры этапов 1 и 2 уже установлены и записывают ли они `users.session = 1` (устаревшие v1.0.0/v2.0.0 со значением `0` дают ошибку);
- работает ли `session-sync` с `TZ=UTC` на не-UTC стенде; при сдвиге часового пояса preflight укажет команду исправления;
- активность MySQL и Apache;
- наличие `www-data`, `unl_wrapper` и правила `sudo` для `www-data`;
- тип стенда — виртуальная машина (KVM/Proxmox) или физический сервер;
- наличие `/dev/kvm` — это предупреждение, а не ошибка: без него патчи работают, но QEMU-образы (Cisco, MikroTik, Eltex vESR) не запустятся. Для виртуальной машины скрипт подскажет включить вложенную виртуализацию, для физического сервера — проверить VT-x/AMD-V и модули KVM.

В терминале результат выводится цветом: `[  OK  ]` зелёный, `[ВНИМАНИЕ]` жёлтый, `[ ОШИБКА ]` красный. Для логов есть `--no-color`. Код возврата `0` — ошибок нет (предупреждения допустимы), `1` — есть ошибки; при красном результате этапы 1 и 2 не запускайте.

### Если скрипт показал Access denied 1045

Если для root MySQL задан пароль, а не используется `auth_socket`, проверка и патчи не смогут подключиться. Это особенность конкретной установки MySQL, а не ошибка патча. Настройте доступ одним из способов и повторите этап 0.

**Вариант 0-A — `.mylogin.cnf` (так исправляли на `eve-nur`):**

```bash
(umask 077; mysql_config_editor set --login-path=client --host=localhost --user=root --password)
```

Команда запросит пароль root MySQL и сохранит его в `/root/.mylogin.cnf`. После этого `mysql`-клиент и все скрипты используют эти учётные данные без изменения кода. Проверка:

```bash
mysql --protocol=socket --user=root -N -e "SELECT 1;"
```

Должно вернуться `1`. Файл `.mylogin.cnf` хранит пароль в обфусцированном, но **не зашифрованном** виде; держите его с правами `600` и не копируйте на другие машины.

**Вариант 0-B — переменная окружения:**

```bash
EVE_DB_PASSWORD='ваш_пароль_root' bash eve-ng-preflight-check.sh
EVE_DB_PASSWORD='ваш_пароль_root' bash eve-ng-admin-session-unlock.sh install
EVE_DB_PASSWORD='ваш_пароль_root' bash eve-ng-node-role-unlock.sh install
```

Для длительной работы в текущей сессии можно экспортировать переменную:

```bash
export EVE_DB_PASSWORD='ваш_пароль_root'
```

Пароль передаётся MySQL через `MYSQL_PWD` и не хранится в репозитории. Не меняйте плагин `root` на `auth_socket` вслепую: это может повлиять на другие инструменты. Проверить текущий плагин:

```bash
mysql -u root -p -e "SELECT user,host,plugin FROM mysql.user WHERE user='root';"
```

Когда этап 0 пройден без ошибок, порядок дальше прежний: [этап 1](#установка), затем [этап 2](README.node-role.md).

## Установка

> [!WARNING]
> Если ранее был установлен этап 1 **v1.0.0** и администратора разлогинивает через несколько секунд после входа — обновитесь до **v1.0.1**. Старый триггер записывал `users.session = 0`; новый записывает `1`. Установка поверх старого триггера: `bash eve-ng-admin-session-unlock.sh --force install` либо `rollback`, затем `install`.
>
> Если после обновления триггеров `users.session = 1`, но сессия всё равно исчезает за несколько секунд, проверьте часовой пояс: на не-UTC стендах выполните `bash eve-ng-session-sync-tz-fix.sh install`. Подробности — в разделе [Часовой пояс session-sync](#часовой-пояс-session-sync).

### Если архивы уже скопированы вручную

Если оба архива `eve-ng-admin-session-unlock-v1.0.1.tar.gz` и `eve-ng-node-role-unlock-v2.0.1.tar.gz` уже лежат на сервере (например, в `/opt/unetlab/addons/eve-ng` или `/root`), скопируйте их не нужно — просто распакуйте и установите по порядку:

> [!NOTE]
> Если вместо них лежат исходные архивы тегов `eve-ng-1.0.1.tar.gz` и `eve-ng-2.0.1.tar.gz`, любой из них содержит оба скрипта актуальных версий. Распакуйте архив и запускайте `eve-ng-admin-session-unlock.sh` и `eve-ng-node-role-unlock.sh` из его каталога; отдельный архив этапа 2 не обязателен, `payload/` уже внутри.

```bash
cd /opt/unetlab/addons/eve-ng   # или каталог, куда ты скопировал архивы
tar -xzf eve-ng-admin-session-unlock-v1.0.1.tar.gz
tar -xzf eve-ng-node-role-unlock-v2.0.1.tar.gz

cd eve-ng-admin-session-unlock
sha256sum -c SHA256SUMS
bash eve-ng-admin-session-unlock.sh --force install
bash eve-ng-admin-session-unlock.sh status

cd ../eve-ng-node-role-unlock
sha256sum -c SHA256SUMS
bash eve-ng-node-role-unlock.sh install --force
bash eve-ng-node-role-unlock.sh status
```

Что важно:

- `--force` нужен, если на сервере остался старый триггер **v1.0.0/v2.0.0** со значением `session = 0`; он будет заменён на `1`;
- порядок — сначала этап 1, затем этап 2;
- запускать скрипты нужно из распакованных каталогов: этапу 2 нужен `payload/` рядом со скриптом;
- после обеих команд `status` должен показать `v1.0.1` и `v2.0.1` и `[ OK ]`;
- старый скрипт v1.0.0 тоже печатает `[ OK ]` для своего же устаревшего триггера: проверяйте версию скрипта и тело триггера (должно быть `..., 1, NEW.session`), а не только `[ OK ]`;
- если старый триггер уже удалён, `--force` всё равно безопасен.

### Вариант 1: через архив (рекомендуется)

Скачайте архив на стенд. Если стенд имеет доступ в интернет:

```bash
curl -fLO https://github.com/r00t-man/eve-ng/releases/download/v1.0.1/eve-ng-admin-session-unlock-v1.0.1.tar.gz
```

Если GitHub недоступен со стенда — скачайте архив на рабочую машину и скопируйте:

```bash
scp eve-ng-admin-session-unlock-v1.0.1.tar.gz root@IP_СТЕНДА:/root/
ssh root@IP_СТЕНДА
```

На стенде:

```bash
cd /root
tar -xzf eve-ng-admin-session-unlock-v1.0.1.tar.gz
cd eve-ng-admin-session-unlock
bash eve-ng-admin-session-unlock.sh --dry-run install
bash eve-ng-admin-session-unlock.sh install
bash eve-ng-admin-session-unlock.sh status
```

Ожидаемый результат успешной установки:

```text
[ OK ] The bypass trigger 'trg_eve_license_admin_session_mask' has been created and verified.
[INFO] Next: check that three or more admin accounts can log in at the same time. See README.md for the full procedure.
```

### Вариант 2: только скрипт

```bash
curl -fLO https://raw.githubusercontent.com/r00t-man/eve-ng/main/eve-ng-admin-session-unlock.sh
chmod +x eve-ng-admin-session-unlock.sh
bash eve-ng-admin-session-unlock.sh --dry-run install
bash eve-ng-admin-session-unlock.sh install
bash eve-ng-admin-session-unlock.sh status
```

> [!TIP]
> Не пропускайте `--dry-run`: он не меняет базу и показывает, будет ли создан триггер или уже используется существующий.

`install` идемпотентен. Если триггер с именем `trg_eve_license_admin_session_mask` уже есть и его текст совпадает с ожидаемым, скрипт ничего не делает. Если текст отличается, скрипт остановится; просмотрите определение и при необходимости используйте `--force install`.

## Проверка

### 1. Статус скрипта

```bash
bash eve-ng-admin-session-unlock.sh status
```

При активном патче:

```text
[ OK ] The bypass trigger 'trg_eve_license_admin_session_mask' is installed and matches the expected definition.
```

`status`/`verify` возвращает `0`, если патч установлен и корректен, и `1` в противном случае.

### 2. SQL

```bash
mysql -e "SHOW TRIGGERS LIKE 'trg_eve_license_admin_session_mask'\G"
```

Должен отображаться `BEFORE UPDATE`-триггер на таблице `users`.

Проверка лицензионного счётчика:

```bash
mysql eve_ng_db -e "SELECT COUNT(*) FROM users WHERE role='admin' AND session > UNIX_TIMESTAMP()-60;"
```

При работающем патче команда возвращает `0`, даже когда администраторов онлайн много. Фактические сессии проверяйте здесь:

```bash
mysql eve_ng_db -e "SELECT username, session FROM users_session_mem;"
```

### 3. Вход в веб-интерфейс

1. Создайте в веб-интерфейсе (или через API) **трёх и более** пользователей с ролью `admin`.
2. Откройте три независимых сеанса браузера и войдите под тремя разными администраторами.
3. Все три входа должны завершиться успешно. При старом поведении третий получал `402 Insufficient Licenses`.

Если локальный пользователь создан через API и не может войти, проверьте `extauth`:

```sql
UPDATE users SET extauth='internal', html5=1 WHERE username IN ('admin1','admin2');
```

Веб-интерфейс обычно выставляет `extauth='internal'` автоматически; у пользователей, созданных через `/api/users`, поле может остаться пустым.

### 4. Проверенный результат

На эталонном стенде EVE-NG 7.4.0-2-PRO:

- 30 учёток с ролью `admin`;
- 30 × `POST /api/auth/login` → `200`;
- 30 × `GET /api/auth` → `200`;
- в `users_session_mem` одновременно 30 активных admin-сессий;
- лицензионный запрос `SELECT COUNT(*) ... users.session` → `0`;
- сессии оставались активны при периодических запросах `/api/auth` более 85 секунд.

После проверки тестовые учётки были удалены. На момент публикации инструкции в репозитории нет создаваемых скриптом учётных записей.

## Откат

```bash
cd /root/eve-ng-admin-session-unlock
bash eve-ng-admin-session-unlock.sh rollback
```

Вручную:

```sql
DROP TRIGGER IF EXISTS trg_eve_license_admin_session_mask;
```

После отката штатная проверка снова видит `users.session` и новые входы сверх лимита freemium снова получают `402`. Уже открытые сессии не разрываются; если нужен полный сброс, пользователи должны выйти, а `session-sync` обновит `users.session` из `users_session_mem`.

## Ограничения

- **Это не полноценная лицензионная подмена.** `eve-ng.lic`, `.online_lic_state`, `.freemium_enforce.lock` и онлайн-проверка не изменяются. Экран лицензии и `/api/licrequest` могут по-прежнему показывать `unlicensed` и `admins: 2`.
- **Если установлен только этап 1, роли `editor` и `user` по-прежнему запрещены freemium-режимом.** Их вход вернёт:
  ```json
  {"code":401,"status":"Unauthorized","message":"Freemium edition: only administrators may log in (31)."}
  ```
  Ограничение снимает [второй этап](README.node-role.md).
- **Если установлен только этап 1, лимит 7 одновременно запущенных нод не снимается.** Для 30 пользователей нужны учётки с ролью `admin`; лимит нод — отдельное ограничение. Второй этап поднимает его до 100.
- **`users.session` у администраторов всегда 1.** Реальные сессии хранятся в `users_session_mem`. Если сторонний мониторинг или экран смотрит именно `users.session` для определения «онлайн», его данные могут отличаться от фактической активности. После второго этапа то же относится к `editor`/`user`.
- **Уже открытые сессии после установки этапа 1.** Их строки `users.session` могут оставаться ненулевыми до 60-секундного окна подсчёта; новые входы при этом уже проходят. Если `COUNT(session)` сразу после установки показывает 2, подождите до минуты или перезайдите.
- **API-сессии и бездействие.** В проверке 30 admin-сессий удерживались периодическими запросами `/api/auth` более 85 с; сессия без активности может быть завершена `session-sync`. Для длительных API-клиентов используйте периодический вызов `/api/auth`.
- **Обновление/восстановление БД.** Триггер хранится в MySQL. Восстановление `eve_ng_db` из дампа без триггера или пересоздание базы потребуют повторного `install`.
- **Другая версия EVE-NG.** Проверялась только 7.4.0-2-PRO. На другой версии проверьте механизм входа и схему БД на тестовом стенде; скрипт предупредит о версии.

## Диагностика

### Что может пойти не так

| Симптом | Вероятная причина | Решение |
|---|---|---|
| `[FAIL] Could not connect to MySQL database 'eve_ng_db'` | Запуск не от `root`, MySQL не запущен или нужен другой доступ | Проверьте `systemctl status mysql`, запустите от `root`, при необходимости задайте `EVE_DB_*` (см. ниже) |
| `ERROR 1045 (28000): Access denied for user 'root'@'localhost' (using password: NO)` | У `root@localhost` парольная аутентификация вместо `auth_socket`; скрипт подключается без пароля | Выполните [Этап 0](#этап-0-проверка-стенда): `.mylogin.cnf` login-path `client` или `EVE_DB_PASSWORD` |
| `[FAIL] Tables users/users_session_mem were not found` | Не та база или другая версия EVE-NG | Проверьте `SHOW DATABASES`, `SHOW TABLES FROM eve_ng_db`; не применяйте `--force` вслепую |
| `[FAIL] Refusing to replace it` | Триггер с тем же именем уже есть, но его текст отличается | Посмотрите `SHOW TRIGGERS ...`, затем при необходимости `--force install` |
| Вход всё ещё даёт `402 Insufficient Licenses` | Триггер не установлен или удалён | `status`, `SHOW TRIGGERS`; выполните `install` |
| Вход даёт `401 Freemium edition: only administrators may log in (31)` | Учётка имеет роль `editor` или `user` | Создайте учётку с ролью `admin` |
| Пользователь не входит, ошибка авторизации | У API-созданной локальной учётки пустой `extauth` | `UPDATE users SET extauth='internal', html5=1 WHERE username='...'` |
| `status` показывает активный лицензионный счётчик > 0 | Триггер отсутствует или не сработал | Проверьте `SHOW TRIGGERS`; в 7.4.0-2-PRO вход обновляет `users.session` через `UPDATE` |
| После входа `admin` разлогинивает через несколько секунд, `users_session_mem` пропадает | Версия v1.0.0/v2.0.0 записывала `users.session = 0`; либо `session-sync` работает без `TZ=UTC` на не-UTC стенде и удаляет запись с запасом по часовому поясу | Обновитесь до v1.0.1/v2.0.1 через `--force install`. Если триггеры уже пишут `1`, выполните `bash eve-ng-session-sync-tz-fix.sh status` и при необходимости `bash eve-ng-session-sync-tz-fix.sh install` |
| После обновления/восстановления БД лимит вернулся | Триггер пропал | Повторно выполните `install` |
| Экран лицензии показывает 2 администратора | Это не ошибка патча | Лимит взят из лицензии; скрипт обходит счётчик сессий, а не меняет лицензию |
| Не работают роли `editor`/`user` | Ограничение freemium | Так задумано; патч его не меняет |
| Вход возвращает 500, в логе `stream_socket_client(): Unable to connect to tcp://127.0.0.1:444` | Не запущен `licserver` (не связано с патчем) | `systemctl status licserver eve-helper`; при необходимости перезапустите сервисы |
| Ошибка `Decoding error - Unable to call protected function keygen` | Кто-то менял/подменял зашифрованные PHP-файлы EVE-NG | Верните оригинальные `functions.php`/`api_authentication.php`; helper проверяет целостность `functions.php` |

### Если MySQL root с паролем

Инструкция вынесена в отдельный [Этап 0: проверка стенда](#этап-0-проверка-стенда).

### Диагностические команды

```bash
# Сервисы EVE-NG
systemctl is-active apache2 eve-helper licserver session-sync mysql

# Триггер
mysql -e "SHOW TRIGGERS LIKE 'trg_eve_license_admin_session_mask'\G"

# Лицензионный счётчик и реальные сессии
mysql eve_ng_db -e "SELECT COUNT(*) AS license_count FROM users WHERE role='admin' AND session > UNIX_TIMESTAMP()-60;"
mysql eve_ng_db -e "SELECT username, session FROM users_session_mem;"

# Часовой пояс session-sync
systemctl show -p Environment session-sync
tr '\0' '\n' < /proc/$(systemctl show -p MainPID --value session-sync)/environ | grep '^TZ='
bash eve-ng-session-sync-tz-fix.sh status

# Логи
tail -n 100 /opt/unetlab/data/Logs/php_errors.txt
tail -n 100 /opt/unetlab/data/Logs/session-sync.log
journalctl -u licserver -n 100 --no-pager
```

### Нестандартный доступ к MySQL

По умолчанию:

```text
mysql --protocol=socket --user=root eve_ng_db
```

Если нужен другой пользователь/хост/пароль:

```bash
EVE_DB_HOST=127.0.0.1 \
EVE_DB_PORT=3306 \
EVE_DB_USER=... \
EVE_DB_PASSWORD='...' \
EVE_DB_NAME=eve_ng_db \
bash eve-ng-admin-session-unlock.sh status
```

Пароль не печатается и передаётся MySQL через `MYSQL_PWD`. Не храните пароль в истории команд и в файлах со слабыми правами.

### Не трогайте зашифрованные PHP-файлы

Патч не требует правки `/opt/unetlab/html/includes/*.php`. Helper EVE-NG проверяет целостность `functions.php`; подмена или обёртка этого файла может привести к ошибкам вида `Decoding error - Unable to call protected function keygen`. Если вы экспериментировали с PHP-файлами, верните оригиналы и перезапустите `eve-helper`.

## Безопасность

- Скрипт запускается с локальным доступом к MySQL и создаёт триггер; это привилегированная операция. Не давайте SSH/MySQL-доступ посторонним.
- Скрипт не хранит пароль MySQL в исходниках. Для стандартного подключения используется root через Unix-socket; для нестандартного — переменные окружения.
- Скрипт не меняет пароли и учётные записи EVE-NG.
- Триггер может быть удалён или изменён любым пользователем MySQL с соответствующими правами. Это не средство защиты от администратора БД.
- Перед применением сделайте резервную копию `eve_ng_db`.
- Патч является обходом лицензионного ограничения. Применяйте его на стенде, где это разрешено, и учитывайте условия использования EVE-NG.
- Не размещайте приватные ключи и пароли в репозитории.

## Структура репозитория

```text
.
├── .gitattributes
├── CHANGELOG.md
├── LICENSE
├── README.md
├── README.node-role.md
├── ELTEX-VESR.md
├── IMAGE-PACK.md
├── VERIFICATION.md
├── USER-MANAGEMENT.md
├── THIRD-PARTY-NOTICES.md
├── SHA256SUMS
├── eve-ng-preflight-check.sh
├── eve-ng-admin-session-unlock.sh
├── eve-ng-node-role-unlock.sh
├── eve-ng-session-sync-tz-fix.sh
├── payload
│   ├── ic_patch.c
│   └── ic_patch.so
├── templates
│   └── vesr.yml
└── dist
    ├── eve-ng-admin-session-unlock-v1.0.1.tar.gz
    └── eve-ng-node-role-unlock-v2.0.1.tar.gz
```

- `eve-ng-preflight-check.sh` — этап 0: цветная проверка версии EVE-NG, MySQL, схемы БД, служб и окружения.
- `eve-ng-admin-session-unlock.sh` — установщик/проверка/откат этапа 1.
- `eve-ng-node-role-unlock.sh` — установщик/проверка/откат этапа 2; использует `payload/`.
- `eve-ng-session-sync-tz-fix.sh` — status/install/rollback systemd drop-in с `TZ=UTC` для `session-sync` на не-UTC стендах.
- `README.node-role.md` — полная документация этапа 2 (ноды 100, роли `editor`/`user`, runtime-хук, порядок установки и откат).
- `USER-MANAGEMENT.md` — как добавлять пользователей через веб-интерфейс, API и (как резервный вариант) MySQL.
- `IMAGE-PACK.md` — состав и установка набора образов Cisco/MikroTik, ссылки на release-ассеты и лицензионные оговорки.
- `ELTEX-VESR.md` — официальный Eltex vESR 1.46.2: файлы, установка, демо-лицензия, Proxmox и физический сервер.
- `templates/vesr.yml` — шаблон vESR для EVE-NG.
- `VERIFICATION.md` — журнал проверок на чистой EVE-NG и изолированном стенде.
- `payload/ic_patch.c` — исходник runtime-хука; `payload/ic_patch.so` — собранный хук PHP 8.3 x86_64.
- `THIRD-PARTY-NOTICES.md` — лицензия и атрибуция `ioncube-unpacker`.
- `dist/eve-ng-admin-session-unlock-v1.0.1.tar.gz` — архив этапа 1.
- `dist/eve-ng-node-role-unlock-v2.0.1.tar.gz` — архив этапа 2 (скрипт, `payload/`, README, лицензии, контрольные суммы).
- `SHA256SUMS` — контрольные суммы файлов репозитория.
- `CHANGELOG.md` — история версий.
- `LICENSE` — текст лицензии MIT.
- `.gitattributes` — фиксация LF для shell-скриптов и Markdown.

## История изменений

См. [CHANGELOG.md](CHANGELOG.md).

## Лицензия

Проект распространяется под лицензией **MIT**. Полный текст — в [LICENSE](LICENSE).

## Дисклеймер

EVE-NG является товарным знаком EVE-NG Ltd. Этот проект не связан с EVE-NG Ltd. и не одобрен ею. Скрипт предоставляется «как есть», без гарантий. Перед применением на рабочем стенде проверьте его на тестовой копии и убедитесь, что у вас есть право изменять лицензионное поведение стенда.
