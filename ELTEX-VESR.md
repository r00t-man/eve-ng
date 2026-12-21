# Eltex vESR 1.46.2 для EVE-NG

Официальный комплект **Eltex vESR 1.46.2 build17**, полученный от Eltex по запросу. Для EVE-NG нужен только serial-образ; он и контрольная сумма доступны в GitHub Release:

**[GitHub Release eltex-v1.46.2](https://github.com/r00t-man/eve-ng/releases/tag/eltex-v1.46.2)** — [vesr-1.46.2-build17-serial.qcow2](https://github.com/r00t-man/eve-ng/releases/download/eltex-v1.46.2/vesr-1.46.2-build17-serial.qcow2), [vesr-1.46.2-build17.md5](https://github.com/r00t-man/eve-ng/releases/download/eltex-v1.46.2/vesr-1.46.2-build17.md5).

Полный официальный комплект (ISO, VGA-образ, VDI, VMDK, firmware, PDF) остаётся в облаке владельца:

**[Полный комплект vESR 1.46.2](https://cloud.mail.ru/public/rqGu/J8Nch2Hq4)**

## Что это

`vESR` — виртуальный сервисный маршрутизатор Eltex с настоящей ОС **ESR 1.46.2**, а не эмулятором или учебной заглушкой. Это не Cisco IOS и не коммутатор: это полноценный виртуальный маршрутизатор Eltex с собственной CLI. Аппаратные функции линейки ESR, разумеется, не эмулируются.

Без ELM-лицензии vESR работает в режиме **vESR-Demo**. Ограничения демо-режима из руководства 1.46:

- не более 2 IPsec-туннелей;
- пропускная способность до 1 Мбит/с;
- BGP RIB — 1024;
- OSPF RIB — 1000;
- RIP RIB — 1000;
- ISIS RIB — 1000;
- функция SLA отключена.

Дополнительно доступны ограниченные системные демо-лицензии WIFI-DEMO, BRAS-DEMO и IPS-DEMO. В комплекте **нет серийного номера и лицензионного ключа ELM**; на проверенном образе `show licence` показывает:

```text
System serial number:  VESR0000000
System licence key:    not configured
```

Для полного режима нужна лицензия Eltex через ELM. В изолированном контуре с `eve-nur` понадобится локальный **Offline ELM**; Online ELM (`elm.eltex-co.ru:8099`) из закрытого контура недоступен. Пока используем демо-режим — его достаточно для лабораторных заданий по базовой маршрутизации.

## Файлы

| Файл | Назначение |
|---|---|
| `vesr-1.46.2-build17-serial.qcow2` | **Рекомендуется для EVE-NG** — образ с serial-консолью |
| `vesr-1.46.2-build17.qcow2` | Образ с VGA-консолью |
| `vesr-1.46.2-build17.vdi`, `-serial.vdi`, `.vmdk` | Виртуальные диски для VirtualBox/VMware |
| `vesr-1.46.2-build17.iso` | Установочный ISO |
| `vesr-1.46.2-build17.firmware` | Обновление уже установленного vESR, не для первичной установки |
| `vesr-1.46.2-build17.md5` | Контрольные суммы комплекта |
| `vESR_installation_guide_1.46.pdf` | Руководство по установке (включая EVE-NG и Proxmox) |
| `ESR-Series_Release_notes_1.46.pdf`, `ESR-Series_firmware_update_1.46.pdf` | Release notes и руководство по обновлению |

Все MD5 из `vesr-1.46.2-build17.md5` проверены и совпали. Для `vesr-1.46.2-build17-serial.qcow2`:

- MD5: `d8c3d225a1eaa56435b8458000960286`;
- SHA-256: `aa31d5eab246413b2425f168143ba393c2501573d4609b8b440c7991f2ea3d4a`;
- размер: 352 124 928 байт.

## Установка в EVE-NG

Проверено на EVE-NG Pro 7.4.0-2-PRO в Proxmox-VM с включённой вложенной виртуализацией (KVM доступен).

1. Скопируйте `vesr-1.46.2-build17-serial.qcow2` из GitHub Release (или полного облачного комплекта) в EVE-NG **как `hda.qcow2`**:

   ```bash
   mkdir -p /opt/unetlab/addons/qemu/vesr-1.46.2
   cp vesr-1.46.2-build17-serial.qcow2 /opt/unetlab/addons/qemu/vesr-1.46.2/hda.qcow2
   ```

2. Установите шаблон [templates/vesr.yml](templates/vesr.yml):

   ```bash
   # Intel
   cp templates/vesr.yml /opt/unetlab/html/templates/intel/vesr.yml
   # AMD
   cp templates/vesr.yml /opt/unetlab/html/templates/amd/vesr.yml
   ```

   Если файл шаблона уже был, предварительно сохраните его копию. `config_script` для официального образа **не требуется**: проверено, что нода запускается без него.

3. Исправьте права:

   ```bash
   /opt/unetlab/wrappers/unl_wrapper -a fixpermissions
   ```

4. Создайте ноду с шаблоном `vESR` (или `Eltex vESR`) в лаборатории и запустите её.

5. Первый вход в консоль:

   - логин: `admin`;
   - пароль: `password`;
   - система потребует сменить пароль: `password <новый_пароль>`, затем `commit`, затем `confirm`.

Проверка версии и лицензии после входа:

```text
vesr# show version
vesr# show licence
```

## Proxmox и физический eve-nur

- **EVE-NG в виртуальной машине Proxmox**: для QEMU-образов, включая vESR, нужен `/dev/kvm`. Включите вложенную виртуализацию (nested) для VM с EVE-NG и используйте CPU type `host`; после этого проверьте `/dev/kvm` внутри EVE-NG. На VM `.85` вложенная виртуализация не была включена — vESR там не запускался. На VM `.54` KVM включён, и образ успешно прошёл тест.
- **Физический сервер `eve-nur`**: вложенная виртуализация не нужна. Проверьте `/dev/kvm`; если его нет — VT-x/AMD-V в BIOS/UEFI и модули `kvm_intel`/`kvm_amd`. Перед установкой запустите `eve-ng-preflight-check.sh` из репозитория; он различает эти два случая и выводит подсказку.

## Результат проверки 21.12.2026

На EVE-NG Pro 7.4.0-2-PRO с KVM:

- официальный `serial.qcow2` загрузился до `vesr login:`;
- вход `admin` / `password`, принудительная смена пароля, `commit`, `confirm` прошли;
- `show version` вывел `1.46.2 build 17`;
- `show console-type` — `serial`;
- `show licence` — серийный номер `VESR0000000`, лицензионный ключ не настроен, активны только WIFI-DEMO/BRAS-DEMO/IPS-DEMO (режим vESR-Demo);
- нода оставалась рабочей, без перезагрузок;
- официальный шаблон работает без `config_script`.

На физическом `eve-nur` проверку выполняет отдельный тестировщик по этой инструкции и через GitHub. Если на `eve-nur` `/dev/kvm` отсутствует, сначала устраните причину KVM по подсказке этапа 0.

## Лицензии и распространение

Файлы vESR — проприетарное ПО Eltex, не покрываются MIT-лицензией репозитория. В GitHub Release загружены только `vesr-1.46.2-build17-serial.qcow2` и `.md5`; полный комплект лежит в облаке владельца. Перед публичным распространением образа сверьтесь с условиями Eltex; перед использованием в продакшене нужна действующая лицензия ELM.
