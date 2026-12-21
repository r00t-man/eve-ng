# Журнал проверок

Здесь собраны проверки репозитория на EVE-NG Pro 7.4.0-2-PRO. Команды установки, диагностика и ограничения описаны в [README.md](README.md) и [README.node-role.md](README.node-role.md).

## Чистая установка EVE-NG — 19.12.2026

Стенд: Ubuntu 24.04, EVE-NG Pro **7.4.0-2-PRO**, 16 vCPU, 15 ГБ RAM. EVE-NG установлена из **EVE-NG Pro Full ISO 7.4.0-2** (10 ГБ, with dockers): [страница загрузки](https://www.eve-ng.net/index.php/download/), [MEGA](https://mega.nz/file/WlYB3RZR#ezOCEn5yo1YrYdaLAd3iyTW2QyEa2Ak6qQWxFZuXde4), [direct](https://customers.eve-ng.net/eve-pro-prod-bm-7.4.0-2-full.iso) (`eve-pro-prod-bm-7.4.0-2-full.iso`, 10 549 059 584 байт).

Проверялся клон `main` из GitHub; `sha256sum -c SHA256SUMS` — все файлы `OK`.

| Проверка | Результат |
|---|---|
| До патча: третий одновременный `admin` | `402 Insufficient Licenses` |
| До патча: вход `editor`/`user` | `401` |
| Этап 1: 31 одновременная admin-сессия | все входы `200` |
| Этап 1: 31 × `GET /api/auth` через 85 с с периодическими запросами | 31/31 `200` |
| Этап 1: лицензионный счётчик `users.session` | `0` |
| Этап 1: `status` | `0`, триггер установлен |
| Этап 2: установщик и HTTP self-test | пройдены |
| Этап 2: вход `editor`/`user` | `200`, роли `editor`/`user` сохранены |
| Этап 2: `editor` запускает 8 VPCS-нод подряд | все `status=2` |
| Этап 2: admin-сессия после перезапуска Apache | `200` |
| Этап 2: `status` | `0`, хук и триггер установлены |
| Повторная идемпотентная установка и `--dry-run` | пройдены |
| `rollback` обоих этапов + повторная установка | пройдены; откат этапа 2 не удаляет триггер этапа 1 |

### Особенности проверочной VM

- Проверочная EVE-NG работает в виртуальной машине Proxmox; вложенная виртуализация не была включена, поэтому `/dev/kvm` отсутствовал. QEMU-образы и QEMU-ноды на этой VM не запускались; проверка лимита нод и ролей выполнена на VPCS.
- Для QEMU-образов из [IMAGE-PACK.md](IMAGE-PACK.md) нужен `/dev/kvm` и вложенная виртуализация на гипервизоре. Сами образы ранее проверялись на 8-ГБ стенде с KVM.

## Изолированный стенд — 21.12.2026

На хосте `eve-nur` при первом запуске скрипта MySQL вернул:

```text
ERROR 1045 (28000): Access denied for user 'root'@'localhost' (using password: NO)
```

Это не ошибка патча: на этом хосте `root@localhost` была настроена парольная аутентификация, тогда как скрипты по умолчанию подключаются через Unix-socket как `root` без пароля. На чистом проверочном стенде выше у `root` был `auth_socket`.

Решение, применённое на `eve-nur`:

```bash
set -e
test ! -e /root/.mylogin.cnf
umask 077
mysql_config_editor set --login-path=client --host=localhost --user=root --password
```

После этого оба этапа проходят проверку: `status` этапов 1 и 2 возвращает `[ OK ]`. Порядок и альтернатива через `EVE_DB_PASSWORD` описаны в разделе [«Этап 0: проверка стенда»](README.md#этап-0-проверка-стенда) в README.

## Eltex vESR 1.46.2 — 21.12.2026

Проверено на EVE-NG Pro 7.4.0-2-PRO в виртуальной машине Proxmox с доступным `/dev/kvm` (вложенная виртуализация включена):

- официальный `vesr-1.46.2-build17-serial.qcow2` из облачного комплекта загружен в `/opt/unetlab/addons/qemu/vesr-1.46.2/hda.qcow2`;
- нода запущена с официальным шаблоном (4 CPU, 3072 МБ RAM, 4× e1000, QEMU 2.12.0, KVM, serial-консоль);
- `config_script` не использовался — образ запускается без него;
- консоль: `show console-type` → `serial`;
- первый вход `admin`/`password`, принудительная смена пароля, `commit` и `confirm` прошли;
- `show version` → `1.46.2 build 17`;
- `show licence` → `System serial number: VESR0000000`, `System licence key: not configured`; активны только WIFI-DEMO, BRAS-DEMO и IPS-DEMO (режим vESR-Demo);
- нода оставалась в состоянии `status=2` после запуска;
- MD5 всех файлов комплекта сверены с `vesr-1.46.2-build17.md5`.

На проверочной VM `.85` `/dev/kvm` отсутствует, поэтому там официальный vESR не запускался; проверка на физическом `eve-nur` выполняется отдельным тестировщиком. Инструкция для физического сервера и Proxmox — в [ELTEX-VESR.md](ELTEX-VESR.md).
