#!/usr/bin/env bash
#
# eve-ng-admin-session-unlock.sh
#
# Removes the LEGAL licence cap on the number of concurrent EVE-NG
# administrator sessions by installing a MySQL trigger that keeps
# users.session at 0 for admin rows.  Active sessions remain in
# users_session_mem, so login-by-cookie continues to work.
#
# Tested on EVE-NG 7.4.0-2-PRO (Ubuntu 24.04, MySQL 8.0).
# Read README.md before running this on any stand.
#
# This script only changes the eve_ng_db database. It does NOT modify
# EVE-NG files, license files, or the ionCube-protected code.
#
set -Eeuo pipefail

SCRIPT_VERSION="1.0.0"
TRIGGER_NAME="trg_eve_license_admin_session_mask"
TESTED_VERSION="7.4.0-2-PRO"
DEFAULT_DB="eve_ng_db"
EXPECTED_BODY="set new.session = if(new.role = 'admin' and new.session is not null, 0, new.session)"

ACTION=""
DRY_RUN=0
FORCE=0
DB_NAME="${EVE_DB_NAME:-$DEFAULT_DB}"

usage() {
    cat <<'EOF'
EVE-NG admin session limit bypass — installer

Usage:
  bash eve-ng-admin-session-unlock.sh install  [--dry-run] [--force] [--database DB]
  bash eve-ng-admin-session-unlock.sh status   [--database DB]
  bash eve-ng-admin-session-unlock.sh rollback [--dry-run] [--database DB]

Actions:
  install       Create the bypass trigger (default). If it already exists with
                the expected definition, nothing is changed.
  status        Show the trigger state and active-session counters.
                Alias: verify. Exit code 0 only if the bypass is active.
  rollback      Drop the bypass trigger. Alias: uninstall.

Options:
  -n, --dry-run  Print what would be done without changing the database.
  -f, --force    If a trigger with the same name exists but has a different
                 definition, replace it.
      --database DB
                 Database name (default: eve_ng_db).

MySQL connection:
  By default the script connects to the local MySQL server through the Unix
  socket as root. Run it as root on the EVE-NG host.
  For a non-default connection use:
    EVE_DB_HOST, EVE_DB_PORT, EVE_DB_USER, EVE_DB_PASSWORD, EVE_DB_NAME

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
        --force|-f)
            FORCE=1
            shift
            ;;
        --database|--db)
            (( $# >= 2 )) || die "Option $1 requires a database name"
            DB_NAME="$2"
            shift 2
            ;;
        --database=*|--db=*)
            DB_NAME="${1#*=}"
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
    ACTION="install"
fi

case "$ACTION" in
    verify)    ACTION="status" ;;
    uninstall) ACTION="rollback" ;;
esac

[[ "$DB_NAME" =~ ^[A-Za-z0-9_]+$ ]] || die "Invalid database name: $DB_NAME"

command -v mysql >/dev/null 2>&1 || die "mysql client not found in PATH"

EVE_VERSION=""
if [[ -r /opt/unetlab/html/VERSION ]]; then
    EVE_VERSION="$(tr -d '\r\n' < /opt/unetlab/html/VERSION)"
fi

DB_USER="${EVE_DB_USER:-root}"
MYSQL_CMD=(mysql --batch --skip-column-names --default-character-set=utf8mb4)
if [[ -n "${EVE_DB_HOST:-}" ]]; then
    MYSQL_CMD+=(--protocol=tcp --host "$EVE_DB_HOST" --port "${EVE_DB_PORT:-3306}" --user "$DB_USER")
    CONNECTION_DESC="tcp ${EVE_DB_HOST}:${EVE_DB_PORT:-3306} as ${DB_USER}"
else
    MYSQL_CMD+=(--protocol=socket --user "$DB_USER")
    CONNECTION_DESC="local socket as ${DB_USER}"
fi

run_sql() {
    local sql="$1"
    if [[ -n "${EVE_DB_PASSWORD:-}" ]]; then
        MYSQL_PWD="$EVE_DB_PASSWORD" "${MYSQL_CMD[@]}" -e "$sql" "$DB_NAME"
    else
        "${MYSQL_CMD[@]}" -e "$sql" "$DB_NAME"
    fi
}

normalize_sql() {
    tr '[:upper:]' '[:lower:]' | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//; s/;$//'
}

TRIGGER_STATUS=""
TRIGGER_DETAIL=""

check_trigger_state() {
    local row timing event table body normalized

    row="$(run_sql "SELECT ACTION_TIMING, EVENT_MANIPULATION, EVENT_OBJECT_TABLE, ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='${TRIGGER_NAME}'")"

    if [[ -z "$row" ]]; then
        TRIGGER_STATUS="absent"
        TRIGGER_DETAIL=""
        return 0
    fi

    IFS=$'\t' read -r timing event table body <<< "$row"
    normalized="$(printf '%s' "$body" | normalize_sql)"

    if [[ "$timing" == "BEFORE" && "$event" == "UPDATE" && "$table" == "users" && "$normalized" == "$EXPECTED_BODY" ]]; then
        TRIGGER_STATUS="match"
    else
        TRIGGER_STATUS="conflict"
    fi
    TRIGGER_DETAIL="timing=${timing}; event=${event}; table=${table}; body=${body}"
}

show_counts() {
    local active mem
    active="$(run_sql "SELECT COUNT(*) FROM users WHERE role='admin' AND session > UNIX_TIMESTAMP()-60")"
    mem="$(run_sql "SELECT COUNT(*) FROM users_session_mem m JOIN users u ON u.username=m.username WHERE u.role='admin' AND m.session > UNIX_TIMESTAMP()-60")"
    info "Admin rows in users.session (license counter, last 60 s): ${active}"
    info "Active admin sessions in users_session_mem: ${mem}"
}

print_header() {
    printf 'EVE-NG admin session limit bypass v%s\n' "$SCRIPT_VERSION"
    info "EVE-NG version: ${EVE_VERSION:-unknown}"
    info "Database: ${DB_NAME}; MySQL: ${CONNECTION_DESC}"
    if [[ "$EVE_VERSION" != "$TESTED_VERSION" ]]; then
        warn "Tested on EVE-NG ${TESTED_VERSION}; this stand reports '${EVE_VERSION:-unknown}'."
        warn "The patch relies on the users table and the admin-session login gate. Verify it on a test stand."
    fi
}

connect_and_check_schema() {
    if ! run_sql "SELECT 1" >/dev/null; then
        die "Could not connect to MySQL database '${DB_NAME}'. Run as root, or set EVE_DB_* variables. See --help."
    fi

    local tables columns
    tables="$(run_sql "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='${DB_NAME}' AND TABLE_NAME IN ('users','users_session_mem')")"
    [[ "$tables" == "2" ]] || die "Tables users/users_session_mem were not found in database '${DB_NAME}'."

    columns="$(run_sql "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='${DB_NAME}' AND TABLE_NAME='users' AND COLUMN_NAME IN ('role','session')")"
    [[ "$columns" == "2" ]] || die "Expected columns role and session were not found in ${DB_NAME}.users."
}

status_cmd() {
    check_trigger_state
    case "$TRIGGER_STATUS" in
        match)
            ok "The bypass trigger '${TRIGGER_NAME}' is installed and matches the expected definition."
            ;;
        conflict)
            warn "A trigger named '${TRIGGER_NAME}' exists, but its definition is different:"
            printf '       %s\n' "$TRIGGER_DETAIL" >&2
            ;;
        *)
            info "The bypass trigger '${TRIGGER_NAME}' is not installed."
            ;;
    esac
    show_counts

    if [[ "$TRIGGER_STATUS" == "match" ]]; then
        return 0
    fi
    return 1
}

install_cmd() {
    check_trigger_state

    if [[ "$TRIGGER_STATUS" == "match" ]]; then
        ok "The bypass trigger '${TRIGGER_NAME}' is already installed; nothing to do."
        show_counts
        info "The current license limit on concurrent admin sessions is not enforced."
        return 0
    fi

    if [[ "$TRIGGER_STATUS" == "conflict" ]]; then
        if [[ "$FORCE" != "1" ]]; then
            warn "A trigger named '${TRIGGER_NAME}' exists with a different definition:"
            printf '       %s\n' "$TRIGGER_DETAIL" >&2
            die "Refusing to replace it. Re-run with --force if this is intended."
        fi
        warn "Replacing the existing trigger '${TRIGGER_NAME}' (--force):"
        printf '       %s\n' "$TRIGGER_DETAIL" >&2
    else
        info "The bypass trigger '${TRIGGER_NAME}' is not present; it will be created."
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        if [[ "$TRIGGER_STATUS" == "conflict" ]]; then
            info "[dry-run] DROP TRIGGER IF EXISTS ${TRIGGER_NAME};"
        fi
        info "[dry-run] CREATE TRIGGER ${TRIGGER_NAME} BEFORE UPDATE ON users FOR EACH ROW SET NEW.session = IF(NEW.role = 'admin' AND NEW.session IS NOT NULL, 0, NEW.session);"
        return 0
    fi

    if [[ "$TRIGGER_STATUS" == "conflict" ]]; then
        run_sql "DROP TRIGGER IF EXISTS ${TRIGGER_NAME}"
    fi

    run_sql "CREATE TRIGGER ${TRIGGER_NAME} BEFORE UPDATE ON users FOR EACH ROW SET NEW.session = IF(NEW.role = 'admin' AND NEW.session IS NOT NULL, 0, NEW.session)"

    check_trigger_state
    [[ "$TRIGGER_STATUS" == "match" ]] || die "The trigger was created, but verification failed. Check: SHOW TRIGGERS LIKE '${TRIGGER_NAME}';"

    ok "The bypass trigger '${TRIGGER_NAME}' has been created and verified."
    show_counts
    info "Next: check that three or more admin accounts can log in at the same time. See README.md for the full procedure."
}

rollback_cmd() {
    check_trigger_state

    if [[ "$TRIGGER_STATUS" == "absent" ]]; then
        ok "The bypass trigger '${TRIGGER_NAME}' is not present; nothing to roll back."
        return 0
    fi

    if [[ "$TRIGGER_STATUS" == "conflict" ]]; then
        warn "A trigger named '${TRIGGER_NAME}' exists with an unexpected definition:"
        printf '       %s\n' "$TRIGGER_DETAIL" >&2
        warn "Rollback will drop it, because that is the requested operation."
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] DROP TRIGGER IF EXISTS ${TRIGGER_NAME};"
        return 0
    fi

    run_sql "DROP TRIGGER IF EXISTS ${TRIGGER_NAME}"

    check_trigger_state
    [[ "$TRIGGER_STATUS" == "absent" ]] || die "The trigger is still present after DROP TRIGGER. Check the database manually."

    ok "The bypass trigger '${TRIGGER_NAME}' has been removed."
    info "The EVE-NG licence check now sees active admin sessions again; the freemium limit of 2 applies to new logins."
}

print_header
connect_and_check_schema

case "$ACTION" in
    install)
        install_cmd
        ;;
    status)
        status_cmd
        ;;
    rollback)
        rollback_cmd
        ;;
    *)
        die "Unsupported action: $ACTION"
        ;;
esac
