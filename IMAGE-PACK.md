# Набор образов для EVE-NG

Базовый набор образов для **EVE-NG 7.4.0-2-PRO**: несколько моделей Cisco-маршрутизаторов и коммутаторов, MikroTik CHR и опциональный Catalyst 9000v. Набор проверен на стенде Ubuntu 24.04 с 8 ГБ RAM 19.12.2026: базовые образы установлены, шаблоны EVE-NG распознаны, 7 тестовых нод одновременно запускались.

## Требования к стенду

- EVE-NG Pro 7.4.0-2-PRO. Чистая проверка скриптов репозитория выполнена на установке из [EVE-NG Pro Full ISO 7.4.0-2](https://www.eve-ng.net/index.php/download/); ссылки на ISO и результаты — в [README.md](README.md#чистая-установка-eve-ng).
- **Для QEMU-образов нужен `/dev/kvm`**. Проверьте: `ls -l /dev/kvm`; при отсутствии устройства QEMU-ноды не стартуют. Если EVE-NG установлена в виртуальной машине (например, Proxmox), включите вложенную виртуализацию; если это физический сервер (например, `eve-nur`) — проверьте VT-x/AMD-V в BIOS/UEFI и модули `kvm_intel`/`kvm_amd`. Это относится и к официальному Eltex vESR. На проверочной Proxmox-VM 19.12.2026 `/dev/kvm` отсутствовал, поэтому там проверялись только скрипты этапов 1/2 и VPCS-ноды; сами образы проверены ранее на 8-ГБ стенде с KVM.

## Скачать

Образы лежат в GitHub Release **[images-v1.0.0](https://github.com/r00t-man/eve-ng/releases/tag/images-v1.0.0)** — отдельными ассетами, чтобы не раздувать git-репозиторий.

| Файл | Размер, байт | SHA-256 |
|---|---:|---|
| [eve-ng-image-pack-v1.0.0.tar.gz](https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/eve-ng-image-pack-v1.0.0.tar.gz) | 395 669 437 | `bd2c9192daf10f5746b7efc0bdac7230f1b876fff8958bc944905afe27e591ea` |
| [cat9kv-17.10.01prd7.qcow2.gz.part1](https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/cat9kv-17.10.01prd7.qcow2.gz.part1) | 1 075 824 265 | `25a8e536dc265d8144431e65a7d8e1da2395d8cf60bc5e349ccd8481444f5298` |
| [cat9kv-17.10.01prd7.qcow2.gz.part2](https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/cat9kv-17.10.01prd7.qcow2.gz.part2) | 1 075 824 264 | `2858a8d701f24e1f075e4e0658304043e012eef405b161f44da6e899d67e9f8d` |

Для Cat9k SHA-256 склеенного gzip-файла (после `cat`): `e7c34dbb57741c7ab7f6b6113f68aa576f43e6822852b01db39bf0c895dc6444` (2 151 648 529 байт).

Первый asset — базовый архив. Второй набор — опциональный Catalyst 9000v 17.10.01prd7, разбитый на две части из-за лимита GitHub на один asset (2 ГБ).

## Состав базового архива

| Устройство | Роль | Версия | Шаблон EVE-NG | Путь в архиве |
|---|---|---|---|---|
| Cisco vIOS Router | маршрутизатор | 15.9(3)M6 | `vios` | `addons/qemu/vios-159-3.M6/` |
| Cisco vIOS Switch | коммутатор | 15.2 / 2020-09-29 | `viosl2` | `addons/qemu/viosl2-20200929/` |
| Cisco IOL L3 | маршрутизатор | 15.7(3)M | `iol` | `addons/iol/bin/` |
| Cisco IOL L2 | коммутатор | 15.1a (adventerprisek9), 15.1g (ipbasek9) | `iol` | `addons/iol/bin/` |
| Cisco IOS 3725 | маршрутизатор (Dynamips) | 12.4(15)T14 | `c3725` | `addons/dynamips/` |
| Cisco IOS 7206VXR | маршрутизатор (Dynamips) | 15.3(3)XB12 | `c7200` | `addons/dynamips/` |
| MikroTik RouterOS CHR | маршрутизатор | 7.5 | `mikrotik` | `addons/qemu/mikrotik-7.5/` |

Внутри архива есть `README.md`, `SHA256SUMS` и каталог `addons` с готовой структурой для EVE-NG.

## Установка базового набора

```bash
curl -L -O https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/eve-ng-image-pack-v1.0.0.tar.gz
tar -xzf eve-ng-image-pack-v1.0.0.tar.gz
cd eve-ng-image-pack-v1.0.0
sha256sum -c SHA256SUMS
cp -a addons/. /opt/unetlab/addons/
/opt/unetlab/wrappers/unl_wrapper -a fixpermissions
```

После установки шаблоны `vios`, `viosl2`, `iol`, `c3725`, `c7200`, `mikrotik` должны стать доступными (без `.missing`). Создайте лабораторию и добавьте ноду с нужным шаблоном.

## Catalyst 9000v (опционально)

Скачайте оба part-файла из релиза и склейте:

```bash
curl -L -O https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/cat9kv-17.10.01prd7.qcow2.gz.part1
curl -L -O https://github.com/r00t-man/eve-ng/releases/download/images-v1.0.0/cat9kv-17.10.01prd7.qcow2.gz.part2
cat cat9kv-17.10.01prd7.qcow2.gz.part1 cat9kv-17.10.01prd7.qcow2.gz.part2 > cat9kv-17.10.01prd7.qcow2.gz
mkdir -p /opt/unetlab/addons/qemu/cat9kv-17.10.01-prd7
gunzip -c cat9kv-17.10.01prd7.qcow2.gz > /opt/unetlab/addons/qemu/cat9kv-17.10.01-prd7/virtioa.qcow2
/opt/unetlab/wrappers/unl_wrapper -a fixpermissions
```

В шаблоне `cat9kv` RAM по умолчанию — **18 432 МБ**, CPU — 4. На стенде с 8 ГБ RAM образ не проверялся в загрузке; используйте его на стенде с достаточным объёмом памяти или уменьшайте RAM с осторожностью.

## Eltex vESR 1.46.2 (официальный комплект, демо)

Отдельно от `images-v1.0.0` доступен официальный комплект **Eltex vESR 1.46.2 build17**, полученный от Eltex. Для EVE-NG нужен только serial-образ: он и `.md5` лежат в [GitHub Release eltex-v1.46.2](https://github.com/r00t-man/eve-ng/releases/tag/eltex-v1.46.2). Полный комплект (ISO, VGA, VDI, VMDK, firmware, PDF) — в [облаке владельца](https://cloud.mail.ru/public/rqGu/J8Nch2Hq4).

Для EVE-NG берите `vesr-1.46.2-build17-serial.qcow2`; шаблон — [templates/vesr.yml](templates/vesr.yml). Без ELM-лицензии vESR работает в демо-режиме (1 Мбит/с, 2 IPsec-туннеля, ограничения RIB, SLA отключена). Установка, проверка `show licence`, отличия Proxmox/физического сервера и лицензионные оговорки — в [ELTEX-VESR.md](ELTEX-VESR.md).

## Проверка

- В API `/api/list/templates/` значения `vios`, `viosl2`, `iol`, `c3725`, `c7200`, `mikrotik` без `.missing`; для Cat9k — аналогично после установки.
- В тесте 19.12.2026 на стенде 8 ГБ одновременно запускались 7 нод: vIOS, vIOSL2, два IOL, два Dynamips и MikroTik CHR.
- EVE-NG Pro сам создаёт `iourc` для IOL при запуске; отдельная лицензия IOU не понадобилась. В архиве её нет — она привязана к hostname/domain и генерируется на месте.
- MikroTik CHR: вход `admin`, пароль пустой.
- Cisco vIOS/IOSvL2/IOL/Dynamips могут стартовать без готовой конфигурации; задайте логин/пароль и enable-доступ через консоль.

## Источники и лицензии

Образы — стороннее проприетарное ПО вендоров; они не покрываются MIT-лицензией репозитория.

- Cisco-образы собраны из публичной коллекции [hegdepavankumar/Cisco-Images-for-GNS3-and-EVE-NG](https://github.com/hegdepavankumar/Cisco-Images-for-GNS3-and-EVE-NG).
- MikroTik CHR 7.5 — официальный образ [MikroTik](https://download.mikrotik.com/routeros/7.5/chr-7.5.img.zip).
- Используйте образы только в лабораториях, где у вас есть право на их загрузку и запуск; для распространения и продакшена сверяйтесь с EULA вендоров.
- Автор репозитория не предоставляет лицензий вендоров и не несёт ответственности за использование образов.

Arista vEOS в этот выпуск не вошла: публичные ссылки на файлы на момент сборки были недоступны по квоте Google Drive.
