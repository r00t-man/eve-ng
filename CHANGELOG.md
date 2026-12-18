# Changelog

Все заметные изменения проекта фиксируются в этом файле.

Формат основан на [Keep a Changelog](https://keepachangelog.com/ru/1.0.0/).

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
