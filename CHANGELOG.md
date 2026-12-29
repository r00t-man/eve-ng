# История изменений

Все заметные изменения проекта фиксируются в этом файле.

Формат основан на [Keep a Changelog](https://keepachangelog.com/ru/1.0.0/).

## [Текущие изменения] - 2026-12-29

### Добавлено

- Скрипт `eve-ng-session-sync-tz-fix.sh` (status/install/rollback/--dry-run): добавляет systemd drop-in `Environment=TZ=UTC` для `session-sync`, делает резервную копию и перезапускает только `session-sync`. Нужен на стендах, где системный часовой пояс не UTC: иначе `session-sync` удаляет `users_session_mem` с запасом по часовому поясу и пользователя разлогинивает даже при `users.session = 1`.
- Preflight проверяет тело триггеров этапов 1 и 2 (должно быть `users.session = 1`) и `TZ` процесса `session-sync`; при устаревшем триггере или сдвиге пояса показывает ошибку и команду исправления.
- README: блок «Быстрый старт на новом сервере» и сводные таблицы «Что исправляет каждый этап» и «Параметры и действия скриптов».

### Исправлено

- Preflight больше не считает устаревшие триггеры v1.0.0/v2.0.0 со значением `0` нормальным состоянием.
- Документация: добавлены проверка/исправление часового пояса, ручной сценарий для исходных архивов `eve-ng-1.0.1.tar.gz`/`eve-ng-2.0.1.tar.gz` и предупреждение, что старый скрипт `status` печатает `[ OK ]` для своего устаревшего триггера.

### Проверено

- eve-nur, EVE-NG Pro 7.4.0-2-PRO, `Asia/Yekaterinburg` (+05): после обновления триггеров до v1.0.1/v2.0.1 сессия всё равно удалялась; `session-sync` использовал cutoff `now + 18000`.
- С `TZ=UTC` для `session-sync`: `admin` входил, `/api/auth` и `/api/poll` оставались `200` при периодических запросах более 70 с, `users.session = 1`, лицензионный счётчик `0`, запись в `users_session_mem` сохранялась.
- Повторный вход под тем же `username` заменяет единственную строку в `users_session_mem`; дублей нет.

## [2.0.1] - 2026-12-29

### Исправлено

- Триггер сессий `editor`/`user` записывает `users.session = 1` вместо `0`, чтобы EVE-NG и `session-sync` не считали сессию отсутствующей.
- Установщик обновляет существующие счётчики `editor`/`user` на `1`, сообщение об установке приведено в соответствие.

### Совместимость

- Требуется этап 1 v1.0.1. Если триггер v2.0.0 уже установлен, обновление выполняется через `install --force` или `rollback` → `install`.

## [1.0.1] - 2026-12-29

### Исправлено

- Триггер `trg_eve_license_admin_session_mask` записывает `users.session = 1` вместо `0`.
- Это ненулевое, но старое значение: лицензионный счётчик `session > UNIX_TIMESTAMP()-60` его не учитывает. В старых сборках значение `0` могло восприниматься как отсутствие сессии, из-за чего `session-sync` удалял запись `users_session_mem` и admin разлогинивался через несколько секунд после входа.
- Для обновления с v1.0.0: `install --force` или `rollback` → `install`.

### Проверено

- Чистая EVE-NG Pro 7.4.0-2-PRO: при триггере `0` admin-сессия исчезала при бездействии и `/api/auth` возвращал `401`; при `1` сессии admin/editor/user оставались активными более 45 с.
- 30 одновременных admin-сессий: все входы `200`, `GET /api/auth` — `200`, лицензионный счётчик `0`.

## [Текущие изменения] - 2026-12-21

### Добавлено

- Скрипт `eve-ng-preflight-check.sh` для этапа 0: проверяет MySQL, версию EVE-NG Pro 7.4.0-2-PRO, схему БД, службы, sudo-правило и `/dev/kvm`; выводит результат по-русски зелёным/жёлтым/красным.
- Блок «С чего начать» с кнопками-переходами и свёрнутое содержание README.
- Этап 0 различает виртуальную машину (Proxmox) и физический сервер и даёт разные подсказки по KVM: nested virtualization против VT-x/AMD-V и модулей `kvm_intel`/`kvm_amd`.
- Официальный Eltex vESR 1.46.2: документация [ELTEX-VESR.md](ELTEX-VESR.md), шаблон [templates/vesr.yml](templates/vesr.yml).
- GitHub Release `eltex-v1.46.2` с нужным для EVE-NG файлом `vesr-1.46.2-build17-serial.qcow2` и `.md5`; полный комплект остаётся в облаке владельца.

### Проверено

- 21.12.2026: `eve-ng-preflight-check.sh` проверен на `.85` — успешный сценарий, ошибка `1045` и недоступная БД дают ожидаемый цвет и код возврата; `/dev/kvm` отсутствует и показан жёлтым предупреждением.
- 21.12.2026: официальный Eltex vESR 1.46.2 build17 запущен на `.54` (EVE-NG Pro в Proxmox VM с KVM): serial-консоль, вход, смена пароля; `show version` = 1.46.2 build17; `show licence` = demo (VESR0000000, ключ не задан); образ работает без `config_script`.
- Чистая установка EVE-NG Pro 7.4.0-2-PRO из [EVE-NG Pro Full ISO 7.4.0-2](https://www.eve-ng.net/index.php/download/) (10 ГБ, with dockers).
- До патча: третий admin получает `402 Insufficient Licenses`, `editor`/`user` — `401`.
- После этапа 1: 31 admin-сессия, 31/31 `GET /api/auth` более 85 с с периодическими запросами, лицензионный счётчик 0.
- После этапа 2: `editor`/`user` входят с валидными ролями, `editor` запускает 8 VPCS-нод; self-test и status установщика проходят.
- Проверены `rollback` каждого этапа с последующей установкой; откат второго этапа не удаляет триггер первого.
- На проверочной VM отсутствовал `/dev/kvm`; для QEMU-образов нужна вложенная виртуализация.

### Исправлено/уточнено

- Документирована ошибка `ERROR 1045 ... 'root'@'localhost' ... (using password: NO)`: на изолированном стенде MySQL root был настроен с паролем; решение через `.mylogin.cnf` login-path `client` или `EVE_DB_PASSWORD`.

### Изменено

- В README добавлены ссылки на EVE-NG Full ISO, результаты чистой проверки и предупреждение про `/dev/kvm`.
- Архив этапа 1 в таблице загрузок теперь ведёт на release asset v1.0.0.
- Сценарий MySQL root с паролем вынесен в отдельный **Этап 0** с условием «если ошибка 1045 — делайте так»; ссылки из README.node-role и VERIFICATION.md обновлены.
- Заголовки документации, история изменений, сторонние уведомления и названия разделов переведены на русский.

## [images-v1.0.0] - 2026-12-19

### Добавлено

- Базовый набор образов для EVE-NG 7.4.0-2-PRO: Cisco vIOS Router/Switch, IOL L2/L3, IOS 3725/7206VXR (Dynamips), MikroTik RouterOS CHR 7.5.
- Опциональный Catalyst 9000v 17.10.01prd7 (два part-файла).
- Документация [IMAGE-PACK.md](IMAGE-PACK.md) и ссылки на release-ассеты.

### Проверено

- 19.12.2026 на стенде EVE-NG 7.4.0-2-PRO с 8 ГБ RAM: 7 базовых нод одновременно запущены (vIOS, vIOSL2, два IOL, два Dynamips, MikroTik CHR).
- Catalyst 9000v: шаблон EVE-NG распознан; загрузка не проверялась из-за требования ~18 ГБ RAM.

## [2.0.0] - 2026-12-18

### Добавлено

- Второй этап `eve-ng-node-role-unlock.sh` с действиями `install`, `status`/`verify`, `rollback`/`uninstall`.
- Runtime-хук `payload/ic_patch.so` (исходник `payload/ic_patch.c`), изменяющий в памяти:
  - `eveFreemiumNodeCap()`: лимит нод 7 → 100;
  - `freemiumAllowsAdminOnly()`: разрешение ролей `editor`/`user`;
  - `new_ioncube_license_properties()`: поднятие `editors`/`users` для сохранения ролей в API.
- MySQL-триггер `trg_eve_license_editor_user_session_mask` для сессий `editor`/`user`.
- Systemd-drop-in Apache и `sudoers env_file` для загрузки хука в `unl_wrapper` под `www-data`.
- Автоматический HTTP self-test, проверка SHA-256 payload, smoke-тест wrapper, `--dry-run`, `--skip-selftest`.
- Документация `README.node-role.md`, уведомления `THIRD-PARTY-NOTICES.md`.
- Архив `dist/eve-ng-node-role-unlock-v2.0.0.tar.gz`.

### Проверено

- EVE-NG 7.4.0-2-PRO, Ubuntu 24.04, PHP 8.3.6, ionCube Loader 15.5.0.
- Вход `admin`, `editor` и `user`; роли `editor`/`user` сохраняются в `/api/auth`.
- Старт VPCS-ноды от `editor` через API и `unl_wrapper`.
- Лимит нод: `eveFreemiumNodeCap() = 100`; при 8 фиктивных строках `console` проверка `checkFreemiumCapacity()` разрешает +1 и отклоняет +93 (итого 101) с кодом 29; реальный старт VPCS-ноды при 8 фиктивных строках проходит.
- Установка script → self-test → status; триггер первого этапа остаётся на месте.
- `install`/`rollback` второго этапа не удаляют триггер первого этапа.

## [1.0.0] - 2026-12-18

### Добавлено

- Установщик `eve-ng-admin-session-unlock.sh` с действиями `install`, `status`/`verify`, `rollback`/`uninstall`.
- Режимы `--dry-run`, `--force`, `--database` и автоматическая проверка окружения.
- MySQL-триггер `trg_eve_license_admin_session_mask`, снимающий лимит одновременных admin-сессий.
- Подробная документация: механизм работы, установка, проверка, откат, ограничения и диагностика.
- Готовый архив `dist/eve-ng-admin-session-unlock-v1.0.0.tar.gz` и контрольные суммы.
- Лицензия MIT.

### Проверено

- EVE-NG 7.4.0-2-PRO.
- Ubuntu 24.04, MySQL 8.0.46.
- 30 одновременных admin-сессий: 30 входов `200`, 30 проверок `/api/auth` `200`, 30 строк в `users_session_mem`.
- Сценарии install → status → rollback → install, а также обнаружение конфликтующего триггера и замена через `--force`.
