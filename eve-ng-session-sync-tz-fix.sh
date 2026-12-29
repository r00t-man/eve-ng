#!/usr/bin/env bash
#
# eve-ng-session-sync-tz-fix.sh
#
# EVE-NG session-sync removes users_session_mem rows with a cutoff computed
# from the local timezone. On non-UTC hosts the cutoff is shifted by the UTC
# offset, so short-lived login sessions are deleted on the next sync cycle.
# Running session-sync with TZ=UTC removes the shift.
#
# This script installs a systemd drop-in for session-sync.service and
# restarts only session-sync. It does not reboot the host or change the DB.
#
set -Eeuo pipefail

SCRIPT_VERSION="1.0.0"
SERVICE_NAME="session-sync"
DROPIN_DIR="/etc/systemd/system/session-sync.service.d"
DROPIN_FILE="${DROPIN_DIR}/99-eve-ng-timezone-utc.conf"
ACTION=""
DRY_RUN=0

usage() {
    cat <<'EOF'
EVE-NG session-sync timezone fix

Usage:
  bash eve-ng-session-sync-tz-fix.sh status   [--dry-run]
  bash eve-ng-session-sync-tz-fix.sh install  [--dry-run]
  bash eve-ng-session-sync-tz-fix.sh rollback [--dry-run]

Actions:
  status        Show whether session-sync runs with TZ=UTC.
                Exit code 0 when the session-sync timezone is safe.
                Alias: verify.
  install       Add a systemd drop-in with Environment=TZ=UTC and restart
                only session-sync. Existing drop-in files are backed up.
  rollback      Remove the drop-in added by this script and restart
                session-sync. Alias: uninstall.

Options:
  -n, --dry-run  Print what would be done without changing anything.

Why:
  On a non-UTC host session-sync may use a cutoff shifted by the local UTC
  offset and remove users_session_mem entries early. A user then sees
  /api/auth returning 401 within seconds after a successful login, even when
  both license triggers write users.session = 1.

Tested on EVE-NG 7.4.0-2-PRO.
EOF
}

info() { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die()  { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

while (( $# )); do
    case "$1" in
        install|status|verify|rollback|uninstall)
            ACTION="$1"
            shift
            ;;
        --dry-run|-n)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "Unknown argument: $1 (use --help)"
            ;;
    esac
done

if [[ -z "$ACTION" ]]; then
    ACTION="status"
fi

case "$ACTION" in
    verify)    ACTION="status" ;;
    uninstall) ACTION="rollback" ;;
esac

[[ "$(id -u)" -eq 0 ]] || die "Run this script as root (sudo)."
command -v systemctl >/dev/null 2>&1 || die "systemctl not found in PATH."
systemctl cat "${SERVICE_NAME}" >/dev/null 2>&1 || die "systemd unit ${SERVICE_NAME}.service not found."

system_tz_name() {
    timedatectl show -p Timezone --value 2>/dev/null || true
}

system_tz_offset() {
    date +%z
}

system_is_utc() {
    [[ "$(system_tz_offset)" == "+0000" ]]
}

service_active() {
    systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null
}

proc_tz_is_utc() {
    local pid
    pid="$(systemctl show -p MainPID --value "${SERVICE_NAME}" 2>/dev/null || true)"
    [[ "${pid}" =~ ^[0-9]+$ && "${pid}" -gt 0 ]] || return 1
    [[ -r "/proc/${pid}/environ" ]] || return 1
    tr '\0' '\n' < "/proc/${pid}/environ" | grep -qE '^TZ=(UTC|Etc/UTC|GMT|UTC0)$'
}

dropin_matches() {
    [[ -f "${DROPIN_FILE}" ]] || return 1
    grep -Fxq '[Service]' "${DROPIN_FILE}" || return 1
    grep -Fxq 'Environment=TZ=UTC' "${DROPIN_FILE}" || return 1
}

status_cmd() {
    if service_active; then
        if proc_tz_is_utc; then
            ok "${SERVICE_NAME} is running with TZ=UTC (system timezone: $(system_tz_name) $(system_tz_offset))."
            return 0
        fi
        if system_is_utc; then
            ok "System timezone is UTC ($(system_tz_name) $(system_tz_offset)); no TZ override is required."
            return 0
        fi
        warn "${SERVICE_NAME} is running without TZ=UTC; system timezone is $(system_tz_name) $(system_tz_offset)."
        warn "This can remove users_session_mem entries early and log users out after login."
        info "Fix: bash eve-ng-session-sync-tz-fix.sh install"
        return 1
    fi

    if system_is_utc; then
        ok "System timezone is UTC ($(system_tz_name) $(system_tz_offset)); ${SERVICE_NAME} is not active."
        return 0
    fi
    warn "${SERVICE_NAME} is not active; cannot verify the timezone of its process."
    warn "System timezone is $(system_tz_name) $(system_tz_offset)."
    return 1
}

backup_dir() {
    local dir
    dir="/root/eve-ng-session-sync-tz-backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "${dir}"
    if [[ -f "${DROPIN_FILE}" ]]; then
        cp -a "${DROPIN_FILE}" "${dir}/"
    fi
    systemctl cat "${SERVICE_NAME}" > "${dir}/session-sync.service.txt" 2>/dev/null || true
    systemctl show "${SERVICE_NAME}" -p Environment -p MainPID -p ActiveState > "${dir}/before-state.txt" 2>/dev/null || true
    printf '%s\n' "${dir}"
}

install_cmd() {
    if proc_tz_is_utc && dropin_matches; then
        ok "${SERVICE_NAME} already runs with TZ=UTC and the drop-in matches."
        status_cmd
        return 0
    fi

    if [[ "${DRY_RUN}" == "1" ]]; then
        info "[dry-run] Back up the current drop-in and service state under /root."
        info "[dry-run] Write ${DROPIN_FILE}:"
        info "         [Service]"
        info "         Environment=TZ=UTC"
        info "[dry-run] systemctl daemon-reload && systemctl restart ${SERVICE_NAME}"
        info "[dry-run] Verify that the ${SERVICE_NAME} process has TZ=UTC."
        return 0
    fi

    local backup
    backup="$(backup_dir)"
    info "Backup of replaced files: ${backup}"

    mkdir -p "${DROPIN_DIR}"
    local tmp
    tmp="$(mktemp /tmp/eve-ng-session-sync-tz.XXXXXX)"
    printf '%s\n' '[Service]' 'Environment=TZ=UTC' > "${tmp}"
    install -m 0644 "${tmp}" "${DROPIN_FILE}"
    rm -f "${tmp}"

    systemctl daemon-reload
    systemctl restart "${SERVICE_NAME}"
    service_active || die "${SERVICE_NAME} is not active after restart."

    if ! proc_tz_is_utc; then
        die "${SERVICE_NAME} restarted, but its process does not carry TZ=UTC. Check: systemctl show -p Environment ${SERVICE_NAME}"
    fi

    ok "${SERVICE_NAME} now runs with TZ=UTC."
    info "Only ${SERVICE_NAME} was restarted; the host was not rebooted."
    status_cmd
}

rollback_cmd() {
    if [[ ! -f "${DROPIN_FILE}" ]]; then
        ok "Drop-in ${DROPIN_FILE} is not present; nothing to roll back."
        status_cmd
        return 0
    fi

    if [[ "${DRY_RUN}" == "1" ]]; then
        info "[dry-run] Back up and remove ${DROPIN_FILE}."
        info "[dry-run] systemctl daemon-reload && systemctl restart ${SERVICE_NAME}"
        return 0
    fi

    local backup
    backup="$(backup_dir)"
    info "Backup before rollback: ${backup}"

    rm -f "${DROPIN_FILE}"
    systemctl daemon-reload
    systemctl restart "${SERVICE_NAME}"
    service_active || die "${SERVICE_NAME} is not active after restart."

    ok "Removed ${DROPIN_FILE} and restarted ${SERVICE_NAME}."
    if ! system_is_utc; then
        warn "System timezone is not UTC; the early-logout issue can return after rollback."
    fi
    status_cmd || true
}

printf 'EVE-NG session-sync timezone fix v%s\n' "${SCRIPT_VERSION}"

case "${ACTION}" in
    status)
        status_cmd
        ;;
    install)
        install_cmd
        ;;
    rollback)
        rollback_cmd
        ;;
    *)
        die "Unsupported action: ${ACTION}"
        ;;
esac
