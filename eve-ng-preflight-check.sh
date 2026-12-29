#!/usr/bin/env bash
#
# Этап 0 — предварительная проверка стенда EVE-NG Pro перед установкой
# этапов 1 и 2. Скрипт только читает данные и ничего не меняет.
#
set -u

SCRIPT_VERSION="1.0.1"
EXPECTED_VERSION="7.4.0-2-PRO"
DB_NAME="${EVE_DB_NAME:-eve_ng_db}"
DB_HOST="${EVE_DB_HOST:-}"
DB_PORT="${EVE_DB_PORT:-3306}"
DB_USER="${EVE_DB_USER:-root}"
DB_PASSWORD="${EVE_DB_PASSWORD:-}"

COLOR_MODE="auto"
case "${1:-}" in
    --help|-h)
        cat <<'USAGE'
Этап 0 — проверка стенда EVE-NG Pro перед установкой этапов 1 и 2.

Использование:
  bash eve-ng-preflight-check.sh [--color|--no-color]

Проверяет:
  - запуск от root;
  - версию EVE-NG (ожидается 7.4.0-2-PRO);
  - доступ к MySQL и базе eve_ng_db;
  - таблицы users/users_session_mem и нужные колонки;
  - состояние установленных триггеров этапов 1 и 2 и их тело (session = 1);
  - наличие TZ=UTC у session-sync на не-UTC стендах;
  - MySQL и Apache;
  - наличие www-data, unl_wrapper и правила sudo для www-data;
  - тип стенда (физический сервер или виртуальная машина) и наличие /dev/kvm;
    для виртуальной машины подсказка про вложенную виртуализацию (Proxmox),
    для физического сервера — про VT-x/AMD-V и модули KVM.

Подключение к MySQL:
  по умолчанию — локальный Unix-socket как root.
  Для нестандартного подключения используйте EVE_DB_HOST, EVE_DB_PORT,
  EVE_DB_USER, EVE_DB_PASSWORD, EVE_DB_NAME.

Если MySQL root требует пароль и появляется ошибка 1045, настройте
~/.mylogin.cnf (mysql_config_editor) или EVE_DB_PASSWORD. Подробности — в README.

Код возврата: 0 — ошибок нет (предупреждения допустимы), 1 — есть ошибки.
USAGE
        exit 0
        ;;
    --color)
        COLOR_MODE="always"
        shift
        ;;
    --no-color)
        COLOR_MODE="never"
        shift
        ;;
esac

if [[ "${COLOR_MODE}" == "auto" ]]; then
    if [[ -t 1 && -z "${NO_COLOR:-}" ]] || [[ "${FORCE_COLOR:-}" == "1" ]]; then
        COLOR_MODE="always"
    else
        COLOR_MODE="never"
    fi
fi

if [[ "${COLOR_MODE}" == "always" ]]; then
    GREEN=$'\033[32m'
    YELLOW=$'\033[33m'
    RED=$'\033[31m'
    CYAN=$'\033[36m'
    BOLD=$'\033[1m'
    RESET=$'\033[0m'
else
    GREEN=''
    YELLOW=''
    RED=''
    CYAN=''
    BOLD=''
    RESET=''
fi

PASS_COUNT=0
WARN_COUNT=0
ERROR_COUNT=0
DB_OK=0

print_ok() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf '%s[  OK  ]%s %s\n' "${GREEN}" "${RESET}" "$*"
}

print_warn() {
    WARN_COUNT=$((WARN_COUNT + 1))
    printf '%s[ВНИМАНИЕ]%s %s\n' "${YELLOW}" "${RESET}" "$*"
}

print_error() {
    ERROR_COUNT=$((ERROR_COUNT + 1))
    printf '%s[ ОШИБКА ]%s %s\n' "${RED}" "${RESET}" "$*"
}

print_info() {
    printf '%s[ ИНФО ]%s %s\n' "${CYAN}" "${RESET}" "$*"
}

print_section() {
    printf '\n%s%s%s\n' "${BOLD}" "$*" "${RESET}"
}

normalize_sql() {
    tr '[:upper:]' '[:lower:]' | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//; s/;$//'
}

print_section "Этап 0 — проверка стенда EVE-NG Pro"
printf 'Версия скрипта: %s\n' "${SCRIPT_VERSION}"

if [[ "$(id -u)" -ne 0 ]]; then
    print_error "Запустите скрипт от root (например: sudo bash $0)."
    exit 1
fi
print_ok "Скрипт запущен от root."

VIRT_TYPE="$(systemd-detect-virt 2>/dev/null || true)"
if [[ -z "${VIRT_TYPE}" ]]; then
    HOST_KIND="unknown"
elif [[ "${VIRT_TYPE}" == "none" ]]; then
    HOST_KIND="physical"
else
    HOST_KIND="virtual"
fi
if [[ "${HOST_KIND}" == "virtual" ]]; then
    if [[ "${VIRT_TYPE}" == "kvm" || "${VIRT_TYPE}" == "qemu" ]]; then
        print_info "Тип стенда: виртуальная машина (${VIRT_TYPE}; в Proxmox это обычно kvm)."
    else
        print_info "Тип стенда: виртуальная машина (${VIRT_TYPE})."
    fi
elif [[ "${HOST_KIND}" == "physical" ]]; then
    print_info "Тип стенда: физический сервер."
else
    print_info "Тип стенда: не удалось определить (systemd-detect-virt недоступен)."
fi

print_section "EVE-NG"

EVE_VERSION_FILE="/opt/unetlab/html/VERSION"
if [[ -r "${EVE_VERSION_FILE}" ]]; then
    EVE_VERSION="$(tr -d '\r\n' < "${EVE_VERSION_FILE}")"
    if [[ "${EVE_VERSION}" == "${EXPECTED_VERSION}" ]]; then
        print_ok "Версия EVE-NG: ${EVE_VERSION}."
    else
        print_error "Версия EVE-NG: ${EVE_VERSION}. Ожидается ровно ${EXPECTED_VERSION}."
        print_info "Патчи рассчитаны на ${EXPECTED_VERSION}; проверьте версию на тестовом стенде."
    fi
else
    print_error "Не найден файл версии ${EVE_VERSION_FILE}."
fi

print_section "Доступ к MySQL"

if ! command -v mysql >/dev/null 2>&1; then
    print_error "Клиент mysql не найден в PATH."
else
    MYSQL_CMD=(mysql --batch --skip-column-names --default-character-set=utf8mb4)
    if [[ -n "${DB_HOST}" ]]; then
        MYSQL_CMD+=(--protocol=tcp --host "${DB_HOST}" --port "${DB_PORT}" --user "${DB_USER}")
        CONNECTION_DESC="TCP ${DB_HOST}:${DB_PORT}, пользователь ${DB_USER}"
    else
        MYSQL_CMD+=(--protocol=socket --user "${DB_USER}")
        CONNECTION_DESC="локальный Unix-socket, пользователь ${DB_USER}"
    fi

    if [[ ! "${DB_NAME}" =~ ^[A-Za-z0-9_]+$ ]]; then
        print_error "Недопустимое имя базы данных: ${DB_NAME}."
    else
        run_sql() {
            local sql="$1"
            if [[ -n "${DB_PASSWORD}" ]]; then
                MYSQL_PWD="${DB_PASSWORD}" "${MYSQL_CMD[@]}" -e "${sql}" "${DB_NAME}"
            else
                "${MYSQL_CMD[@]}" -e "${sql}" "${DB_NAME}"
            fi
        }

        if DB_OUT="$(run_sql "SELECT 1" 2>&1)"; then
            DB_OK=1
            print_ok "Подключение к MySQL: ${CONNECTION_DESC}, база ${DB_NAME}."
        else
            print_error "Не удалось подключиться к MySQL (${CONNECTION_DESC}, база ${DB_NAME})."
            printf '%s\n' "${DB_OUT}" | sed 's/^/         /'
            if printf '%s' "${DB_OUT}" | grep -q '1045'; then
                print_info "MySQL вернул 1045: у root, вероятно, парольная аутентификация."
                print_info "Настройте .mylogin.cnf через mysql_config_editor или задайте EVE_DB_PASSWORD."
                print_info "Пример: (umask 077; mysql_config_editor set --login-path=client --host=localhost --user=root --password)"
            fi
        fi
    fi
fi

if [[ "${DB_OK}" -eq 1 ]]; then
    print_section "Схема базы данных"

    TABLES="$(run_sql "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='${DB_NAME}' AND TABLE_NAME IN ('users','users_session_mem')" 2>/dev/null || true)"
    if [[ "${TABLES}" == "2" ]]; then
        print_ok "Таблицы users и users_session_mem найдены."
    else
        print_error "В базе ${DB_NAME} не найдены обе таблицы users/users_session_mem."
    fi

    COLUMNS="$(run_sql "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='${DB_NAME}' AND TABLE_NAME='users' AND COLUMN_NAME IN ('role','session')" 2>/dev/null || true)"
    if [[ "${COLUMNS}" == "2" ]]; then
        print_ok "Колонки users.role и users.session найдены."
    else
        print_error "В таблице users не найдены колонки role/session."
    fi

    TRIGGER_1="$(run_sql "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='trg_eve_license_admin_session_mask'" 2>/dev/null || true)"
    TRIGGER_2="$(run_sql "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='trg_eve_license_editor_user_session_mask'" 2>/dev/null || true)"
    TRIGGER_1_BODY="$(run_sql "SELECT ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='trg_eve_license_admin_session_mask'" 2>/dev/null || true)"
    TRIGGER_2_BODY="$(run_sql "SELECT ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='trg_eve_license_editor_user_session_mask'" 2>/dev/null || true)"
    TRIGGER_1_NORM="$(printf '%s' "${TRIGGER_1_BODY}" | normalize_sql)"
    TRIGGER_2_NORM="$(printf '%s' "${TRIGGER_2_BODY}" | normalize_sql)"
    EXPECTED_BODY_1="set new.session = if(new.role = 'admin' and new.session is not null, 1, new.session)"
    EXPECTED_BODY_2="set new.session = if(new.role in ('editor','user') and new.session is not null, 1, new.session)"

    if [[ "${TRIGGER_1}" == "1" ]]; then
        if [[ "${TRIGGER_1_NORM}" == "${EXPECTED_BODY_1}" ]]; then
            print_ok "Триггер этапа 1 установлен и записывает users.session = 1."
        else
            print_error "Триггер этапа 1 установлен, но его определение не совпадает с v1.0.1 (ожидается users.session = 1)."
            if [[ "${TRIGGER_1_NORM}" == *", 0, new.session"* ]]; then
                print_info "Обнаружена устаревшая версия v1.0.0 — триггер записывает users.session = 0."
            fi
            print_info "Замените триггер: bash eve-ng-admin-session-unlock.sh --force install"
        fi
    else
        print_info "Триггер этапа 1 не установлен — будет создан при установке этапа 1."
    fi

    if [[ "${TRIGGER_2}" == "1" ]]; then
        if [[ "${TRIGGER_2_NORM}" == "${EXPECTED_BODY_2}" ]]; then
            print_ok "Триггер этапа 2 установлен и записывает users.session = 1."
        else
            print_error "Триггер этапа 2 установлен, но его определение не совпадает с v2.0.1 (ожидается users.session = 1)."
            if [[ "${TRIGGER_2_NORM}" == *", 0, new.session"* ]]; then
                print_info "Обнаружена устаревшая версия v2.0.0 — триггер записывает users.session = 0."
            fi
            print_info "Замените триггер: bash eve-ng-node-role-unlock.sh install --force"
        fi
    else
        print_info "Триггер этапа 2 не установлен — будет создан при установке этапа 2."
    fi
fi

print_section "Сессии и часовой пояс"

SESSION_SYNC_ACTIVE=0
SESSION_SYNC_TZ_UTC=0
SESSION_SYNC_PID=""
if systemctl is-active --quiet session-sync 2>/dev/null; then
    SESSION_SYNC_ACTIVE=1
    SESSION_SYNC_PID="$(systemctl show -p MainPID --value session-sync 2>/dev/null || true)"
    if [[ "${SESSION_SYNC_PID}" =~ ^[0-9]+$ && "${SESSION_SYNC_PID}" -gt 0 && -r "/proc/${SESSION_SYNC_PID}/environ" ]]; then
        if tr '\0' '\n' < "/proc/${SESSION_SYNC_PID}/environ" | grep -qE '^TZ=(UTC|Etc/UTC|GMT|UTC0)$'; then
            SESSION_SYNC_TZ_UTC=1
        fi
    fi
fi

SYSTEM_TZ_NAME="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
SYSTEM_TZ_OFFSET="$(date +%z)"

if [[ "${SESSION_SYNC_TZ_UTC}" == "1" ]]; then
    print_ok "session-sync работает с TZ=UTC (системный пояс ${SYSTEM_TZ_NAME:-unknown}, ${SYSTEM_TZ_OFFSET})."
elif [[ "${SESSION_SYNC_ACTIVE}" == "1" && "${SYSTEM_TZ_OFFSET}" == "+0000" ]]; then
    print_ok "Системный часовой пояс UTC (${SYSTEM_TZ_NAME:-UTC}, ${SYSTEM_TZ_OFFSET}); сдвиг session-sync не проявляется."
elif [[ "${SESSION_SYNC_ACTIVE}" == "1" ]]; then
    print_error "session-sync не имеет TZ=UTC при системном поясе ${SYSTEM_TZ_NAME:-unknown} (${SYSTEM_TZ_OFFSET})."
    print_info "На не-UTC стендах session-sync удаляет users_session_mem с запасом по часовому поясу: сессии разлогиниваются через несколько секунд после входа."
    print_info "Исправление: bash eve-ng-session-sync-tz-fix.sh install (systemd drop-in TZ=UTC, перезапускается только session-sync)."
else
    print_warn "Служба session-sync не активна; проверку TZ выполнить не удалось."
fi

print_section "Окружение EVE-NG"

if systemctl is-active --quiet mysql 2>/dev/null; then
    print_ok "Служба MySQL активна."
else
    print_error "Служба MySQL не активна."
fi

if systemctl is-active --quiet apache2 2>/dev/null; then
    print_ok "Служба Apache2 активна."
else
    print_error "Служба Apache2 не активна."
fi

if id www-data >/dev/null 2>&1; then
    print_ok "Пользователь www-data существует."
else
    print_error "Пользователь www-data не найден."
fi

if [[ -x /opt/unetlab/wrappers/unl_wrapper ]]; then
    print_ok "Файл /opt/unetlab/wrappers/unl_wrapper доступен."
else
    print_error "Не найден исполняемый /opt/unetlab/wrappers/unl_wrapper."
fi

if sudo -l -U www-data 2>/dev/null | grep -Fq '/opt/unetlab/wrappers/unl_wrapper'; then
    print_ok "www-data может запускать unl_wrapper через sudo."
else
    print_error "Нет правила sudo для www-data на /opt/unetlab/wrappers/unl_wrapper."
    print_info "Этап 2 ожидает стандартное правило EVE-NG в /etc/sudoers.d/unetlab."
fi

if [[ -e /dev/kvm ]]; then
    print_ok "Устройство /dev/kvm доступно (QEMU-ноды смогут использовать KVM)."
else
    if [[ "${HOST_KIND}" == "virtual" ]]; then
        print_warn "/dev/kvm отсутствует: стенд виртуальный (${VIRT_TYPE}). Вложенная виртуализация не включена."
        print_info "QEMU-ноды и образы (Cisco, MikroTik, Eltex vESR) не запустятся, но патчи этапов 1/2 работают."
        print_info "Proxmox/VM: включите вложенную виртуализацию (nested) для VM с EVE-NG и используйте CPU type host; затем проверьте /dev/kvm внутри EVE-NG."
    elif [[ "${HOST_KIND}" == "physical" ]]; then
        print_warn "/dev/kvm отсутствует на физическом сервере: QEMU-ноды и образы (Cisco, MikroTik, Eltex vESR) не запустятся."
        print_info "Проверьте VT-x/AMD-V в BIOS/UEFI и загрузку модулей kvm_intel/kvm_amd; для физического eve-nur вложенная виртуализация не нужна."
    else
        print_warn "/dev/kvm отсутствует: QEMU-ноды и образы не запустятся, но патчи этапов 1/2 работать будут."
        print_info "Проверьте KVM: на виртуальной машине — вложенная виртуализация, на физическом сервере — VT-x/AMD-V и модули KVM."
    fi
fi

print_section "Итог"

if [[ "${ERROR_COUNT}" -gt 0 ]]; then
    printf '%sПроверка не пройдена:%s ошибок — %d, предупреждений — %d.\n' "${RED}" "${RESET}" "${ERROR_COUNT}" "${WARN_COUNT}"
    print_info "Исправьте ошибки и запустите скрипт повторно перед установкой этапов 1 и 2."
    exit 1
elif [[ "${WARN_COUNT}" -gt 0 ]]; then
    printf '%sПроверка пройдена с предупреждениями:%s ошибок — 0, предупреждений — %d.\n' "${YELLOW}" "${RESET}" "${WARN_COUNT}"
    print_info "Можно переходить к установке этапа 1. Подробности — в README.md."
    exit 0
else
    printf '%sПроверка пройдена:%s ошибок — 0, предупреждений — 0.\n' "${GREEN}" "${RESET}"
    print_info "Можно переходить к установке этапа 1. Подробности — в README.md."
    exit 0
fi
