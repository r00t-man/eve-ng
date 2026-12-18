#!/usr/bin/env bash
#
# eve-ng-node-role-unlock.sh
#
# Stage 2 for EVE-NG 7.4.0-2-PRO: allows editor/user roles and changes the
# freemium node ceiling from 7 to 100.
#
# The node ceiling and the admin-only role gate live in ionCube-protected
# PHP.  This script installs a small LD_PRELOAD library that patches the
# decoded in-memory op_arrays of three EVE-NG functions.  It does not modify
# functions.php, api.php, the license file or unl_wrapper on disk.
#
# Install stage 1 (eve-ng-admin-session-unlock) first.  See README.md.
#
set -Eeuo pipefail

SCRIPT_VERSION="2.0.0"
TESTED_VERSION="7.4.0-2-PRO"
DEFAULT_DB="eve_ng_db"

TRIGGER_NAME="trg_eve_license_editor_user_session_mask"
EXPECTED_BODY="set new.session = if(new.role in ('editor','user') and new.session is not null, 0, new.session)"
ADMIN_TRIGGER_NAME="trg_eve_license_admin_session_mask"

PATCH_DIR="/opt/eve-ng-patch"
PATCH_SO="${PATCH_DIR}/ic_patch.so"
PATCH_ENV="${PATCH_DIR}/env"
PATCH_SRC="${PATCH_DIR}/ic_patch.c"
PATCH_SO_SHA256="bb05f2e512a5ffb8db54e434209596b24d844fc13df286a1113e00a6ffbffa53"
SUDOERS_FILE="/etc/sudoers.d/eve-ng-patch"
APACHE_DROPIN="/etc/systemd/system/apache2.service.d/eve-ng-patch.conf"
APACHE_DROPIN_CONTENT="[Service]
Environment=LD_PRELOAD=${PATCH_SO}"
SUDOERS_CONTENT="Defaults:www-data env_file=\"${PATCH_ENV}\""

ACTION=""
DRY_RUN=0
FORCE=0
SKIP_SELFTEST=0
DB_NAME="${EVE_DB_NAME:-$DEFAULT_DB}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PAYLOAD_SO="${SCRIPT_DIR}/payload/ic_patch.so"
PAYLOAD_SRC="${SCRIPT_DIR}/payload/ic_patch.c"

usage() {
    cat <<'EOF'
EVE-NG node/role limit bypass — stage 2 installer

Usage:
  bash eve-ng-node-role-unlock.sh install  [--dry-run] [--force] [--database DB] [--skip-selftest]
  bash eve-ng-node-role-unlock.sh status   [--database DB]
  bash eve-ng-node-role-unlock.sh rollback [--dry-run] [--database DB]

Actions:
  install       Install the runtime hook, Apache/systemd and sudoers wiring,
                the editor/user session trigger, then self-test the result.
  status        Check installed components. Exit code 0 only when all required
                pieces are present and the session trigger matches.
  rollback      Remove the stage-2 hook, its wiring and its trigger. The stage-1
                admin-session trigger is left untouched.

Options:
  -n, --dry-run        Print actions without changing the host.
  -f, --force          Replace a conflicting trigger with the expected name.
      --database DB    Database name (default: eve_ng_db).
      --skip-selftest  Skip the HTTP self-test (useful if HTTP(S) is not reachable
                       from the host).
  -h, --help           Show this help.

Prerequisites:
  * EVE-NG 7.4.0-2-PRO on Ubuntu 24.04 with PHP 8.3 / ionCube Loader 15.5.0.
  * root on the EVE-NG host.
  * Stage 1 (eve-ng-admin-session-unlock) should already be installed.
  * Run from the extracted package directory; payload/ic_patch.so must exist
    next to this script.

MySQL connection:
  By default the script uses the local Unix socket as root. For another
  connection set EVE_DB_HOST, EVE_DB_PORT, EVE_DB_USER, EVE_DB_PASSWORD and
  EVE_DB_NAME.

The script restarts apache2. Do this in a maintenance window.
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
        --skip-selftest)
            SKIP_SELFTEST=1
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

[[ $(id -u) -eq 0 ]] || die "Run this script as root on the EVE-NG host."
[[ "$DB_NAME" =~ ^[A-Za-z0-9_]+$ ]] || die "Invalid database name: $DB_NAME"

command -v mysql >/dev/null 2>&1 || die "mysql client not found in PATH"
command -v systemctl >/dev/null 2>&1 || die "systemctl not found in PATH"
command -v php >/dev/null 2>&1 || die "php CLI not found in PATH"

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

print_header() {
    printf 'EVE-NG node/role limit bypass (stage 2) v%s\n' "$SCRIPT_VERSION"
    info "EVE-NG version: ${EVE_VERSION:-unknown}"
    info "Database: ${DB_NAME}; MySQL: ${CONNECTION_DESC}"
    if [[ "$EVE_VERSION" != "$TESTED_VERSION" ]]; then
        warn "Tested on EVE-NG ${TESTED_VERSION}; this stand reports '${EVE_VERSION:-unknown}'."
        warn "This patch depends on exact EVE-NG function/literal structure. Verify on a test stand."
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

check_first_patch() {
    local count
    count="$(run_sql "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='${DB_NAME}' AND TRIGGER_NAME='${ADMIN_TRIGGER_NAME}'")"
    if [[ "$count" == "1" ]]; then
        return 0
    fi
    warn "Stage-1 trigger '${ADMIN_TRIGGER_NAME}' was not found. Install eve-ng-admin-session-unlock first to remove the 2-admin session limit."
    return 1
}

check_payload() {
    [[ -f "$PAYLOAD_SO" ]] || die "Payload not found: ${PAYLOAD_SO}. Run from the extracted package directory."
    if ! command -v sha256sum >/dev/null 2>&1; then
        warn "sha256sum not found; payload checksum cannot be verified."
        return 0
    fi
    local actual
    actual="$(sha256sum "$PAYLOAD_SO" | awk '{print $1}')"
    if [[ "$actual" != "$PATCH_SO_SHA256" ]]; then
        die "Payload checksum mismatch for ${PAYLOAD_SO}. Expected ${PATCH_SO_SHA256}, got ${actual}. Re-extract the package or use the matching hook build."
    fi
}

check_runtime_environment() {
    local php_mm apache_active sudo_list

    php_mm="$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || true)"
    if [[ "$php_mm" != "8.3" ]]; then
        warn "PHP CLI reports ${php_mm:-unknown}; the prebuilt hook was tested with PHP 8.3."
    fi
    if ! php -m 2>/dev/null | grep -qi 'ioncube'; then
        warn "ionCube Loader is not reported by the PHP CLI. EVE-NG's own PHP setup must still load it for Apache/unl_wrapper."
    fi

    command -v apache2 >/dev/null 2>&1 || die "Apache binary not found; this patch targets the EVE-NG Apache frontend."
    apache_active="$(systemctl is-active apache2 2>/dev/null || true)"
    if [[ "$apache_active" != "active" ]]; then
        die "apache2.service is not active (${apache_active:-unknown}). Start EVE-NG services first."
    fi

    id www-data >/dev/null 2>&1 || die "User www-data not found; this patch targets the standard Ubuntu EVE-NG web user."
    [[ -x /opt/unetlab/wrappers/unl_wrapper ]] || die "EVE-NG unl_wrapper was not found at /opt/unetlab/wrappers/unl_wrapper."

    if command -v sudo >/dev/null 2>&1; then
        sudo_list="$(sudo -l -U www-data 2>/dev/null || true)"
        if ! printf '%s\n' "$sudo_list" | grep -Fq '/opt/unetlab/wrappers/unl_wrapper'; then
            die "User www-data is not allowed to run unl_wrapper via sudo. Fix the EVE-NG sudoers rule before installing this patch."
        fi
    else
        die "sudo not found in PATH."
    fi

    if ! head -n 1 /opt/unetlab/wrappers/unl_wrapper 2>/dev/null | grep -Fxq '#!/usr/bin/php'; then
        warn "unl_wrapper first line is not '#!/usr/bin/php'. This patch expects the stock file; it does not modify the wrapper."
    fi

    command -v curl >/dev/null 2>&1 || warn "curl not found; install self-test will be skipped unless curl is available."
    command -v runuser >/dev/null 2>&1 || warn "runuser not found; the wrapper smoke test will be skipped."
}

backup_existing() {
    local backup_dir f
    backup_dir="/root/eve-ng-node-role-unlock-backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$backup_dir"
    for f in "$SUDOERS_FILE" "$APACHE_DROPIN" "$PATCH_ENV" "$PATCH_SO" "$PATCH_SRC"; do
        if [[ -e "$f" ]]; then
            mkdir -p "${backup_dir}$(dirname "$f")"
            cp -a "$f" "${backup_dir}${f}"
        fi
    done
    info "Backup of replaced stage-2 files: ${backup_dir}"
}

cleanup_selftest() {
    if [[ -n "${SELFTEST_FILE:-}" && -e "${SELFTEST_FILE:-}" ]]; then
        rm -f -- "$SELFTEST_FILE"
    fi
}
trap cleanup_selftest EXIT

run_selftest() {
    local token test_name json parser_status
    command -v curl >/dev/null 2>&1 || { warn "curl not found; skipping runtime self-test."; return 0; }

    token="$(date +%s)-$$-${RANDOM}"
    test_name="_eve_patch_selftest_$$_${RANDOM}.php"
    SELFTEST_FILE="/opt/unetlab/html/${test_name}"
    cat > "$SELFTEST_FILE" <<PHPEOF
<?php
if ((\$_GET['t'] ?? '') !== '${token}') {
    http_response_code(403);
    exit('forbidden');
}
require_once '/opt/unetlab/html/includes/functions.php';
\$p = new_ioncube_license_properties();
header('Content-Type: application/json');
echo json_encode([
    'cap' => eveFreemiumNodeCap(),
    'allow_admin' => freemiumAllowsAdminOnly('admin'),
    'allow_editor' => freemiumAllowsAdminOnly('editor'),
    'allow_user' => freemiumAllowsAdminOnly('user'),
    'allow_node_editor' => freemiumAllowsNodeStart('editor'),
    'allow_node_user' => freemiumAllowsNodeStart('user'),
    'editors' => \$p['editors']['value'] ?? null,
    'users' => \$p['users']['value'] ?? null,
]);
PHPEOF
    chmod 644 "$SELFTEST_FILE"

    json="$(curl -sk --max-time 15 "https://127.0.0.1/${test_name}?t=${token}" || true)"
    parser_status=0
    printf '%s' "$json" | php -r '
        $d = json_decode(stream_get_contents(STDIN), true);
        if (!is_array($d)) exit(10);
        if (($d["cap"] ?? null) !== 100) exit(11);
        foreach (["allow_admin", "allow_editor", "allow_user", "allow_node_editor", "allow_node_user"] as $k) {
            if (($d[$k] ?? null) !== true) exit(12);
        }
        if (($d["editors"] ?? 0) < 1000 || ($d["users"] ?? 0) < 1000) exit(13);
        exit(0);
    ' || parser_status=$?

    if [[ "$parser_status" -ne 0 ]]; then
        cleanup_selftest
        SELFTEST_FILE=""
        warn "Runtime self-test failed (parser status ${parser_status}). Response: ${json:0:1000}"
        return 1
    fi

    cleanup_selftest
    SELFTEST_FILE=""
    ok "Runtime self-test passed: node cap is 100, role gates allow editor/user, license counts are patched."
    return 0
}

status_cmd() {
    local rc=0 main_pid env_ok=false hook_ok=false env_file_ok=false sudoers_ok=false dropin_ok=false trigger_ok=false first_ok=false

    print_header
    connect_and_check_schema
    check_trigger_state
    check_first_patch && first_ok=true || true

    if [[ -x "$PATCH_SO" ]]; then
        hook_ok=true
        ok "Hook library is installed: ${PATCH_SO}"
    else
        warn "Hook library is missing: ${PATCH_SO}"
        rc=1
    fi

    if [[ -f "$PATCH_ENV" ]] && grep -Fxq "LD_PRELOAD=${PATCH_SO}" "$PATCH_ENV"; then
        env_file_ok=true
    else
        warn "Hook environment file is missing or unexpected: ${PATCH_ENV}"
        rc=1
    fi

    if [[ -f "$SUDOERS_FILE" ]] && grep -Fq "env_file=\"${PATCH_ENV}\"" "$SUDOERS_FILE"; then
        sudoers_ok=true
    else
        warn "sudoers drop-in is missing or unexpected: ${SUDOERS_FILE}"
        rc=1
    fi

    if [[ -f "$APACHE_DROPIN" ]] && grep -Fxq "Environment=LD_PRELOAD=${PATCH_SO}" "$APACHE_DROPIN"; then
        dropin_ok=true
    else
        warn "Apache systemd drop-in is missing or unexpected: ${APACHE_DROPIN}"
        rc=1
    fi

    if [[ "$TRIGGER_STATUS" == "match" ]]; then
        trigger_ok=true
        ok "Session trigger '${TRIGGER_NAME}' is installed and matches the expected definition."
    else
        warn "Session trigger '${TRIGGER_NAME}' is ${TRIGGER_STATUS}."
        [[ "$TRIGGER_STATUS" == "conflict" ]] && printf '       %s\n' "$TRIGGER_DETAIL" >&2
        rc=1
    fi

    main_pid="$(systemctl show -p MainPID --value apache2 2>/dev/null || true)"
    if [[ -n "$main_pid" && -r "/proc/${main_pid}/environ" ]] && tr '\0' '\n' < "/proc/${main_pid}/environ" | grep -Fxq "LD_PRELOAD=${PATCH_SO}"; then
        env_ok=true
        ok "Apache master process ${main_pid} carries LD_PRELOAD=${PATCH_SO}."
    else
        warn "Apache master process does not carry LD_PRELOAD=${PATCH_SO}; restart Apache after installing the drop-in."
        rc=1
    fi

    if [[ "$first_ok" == "true" ]]; then
        ok "Stage-1 admin-session trigger '${ADMIN_TRIGGER_NAME}' is present."
    fi

    if [[ "$hook_ok" == true && "$env_file_ok" == true && "$sudoers_ok" == true && "$dropin_ok" == true && "$trigger_ok" == true && "$env_ok" == true ]]; then
        ok "Stage-2 patch status: installed."
        info "Functional verification still requires logging in as editor/user and checking node start."
        return 0
    fi

    warn "Stage-2 patch is not fully installed (check the messages above)."
    return 1
}

install_cmd() {
    local tmp_sudoers tmp_dropin first_ok=false

    print_header
    connect_and_check_schema
    if check_first_patch; then
        first_ok=true
    fi
    check_payload
    check_runtime_environment
    check_trigger_state

    if [[ "$TRIGGER_STATUS" == "conflict" && "$FORCE" != "1" ]]; then
        warn "A trigger named '${TRIGGER_NAME}' exists with a different definition:"
        printf '       %s\n' "$TRIGGER_DETAIL" >&2
        die "Refusing to replace it. Re-run with --force if this is intended."
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Install ${PATCH_SO} (payload checksum verified)."
        info "[dry-run] Write ${PATCH_ENV} with LD_PRELOAD=${PATCH_SO}."
        info "[dry-run] Install ${SUDOERS_FILE}: ${SUDOERS_CONTENT}"
        info "[dry-run] Install ${APACHE_DROPIN}: Environment=LD_PRELOAD=${PATCH_SO}"
        info "[dry-run] systemctl daemon-reload && systemctl restart apache2"
        if [[ "$SKIP_SELFTEST" != "1" ]]; then
            info "[dry-run] Run HTTP runtime self-test."
        else
            info "[dry-run] Skip HTTP runtime self-test (--skip-selftest)."
        fi
        if [[ "$TRIGGER_STATUS" == "absent" ]]; then
            info "[dry-run] CREATE TRIGGER ${TRIGGER_NAME} BEFORE UPDATE ON users ..."
        elif [[ "$TRIGGER_STATUS" == "conflict" ]]; then
            info "[dry-run] DROP TRIGGER IF EXISTS ${TRIGGER_NAME}; CREATE TRIGGER ${TRIGGER_NAME} ..."
        else
            info "[dry-run] Trigger ${TRIGGER_NAME} already matches; keep it."
        fi
        info "[dry-run] UPDATE users SET session=0 WHERE role IN ('editor','user') AND session IS NOT NULL;"
        info "[dry-run] Smoke-test unl_wrapper via sudo as www-data."
        return 0
    fi

    backup_existing

    info "Installing hook library and environment file..."
    install -d -m 755 "$PATCH_DIR"
    install -m 755 "$PAYLOAD_SO" "$PATCH_SO"
    if [[ -f "$PAYLOAD_SRC" ]]; then
        install -m 644 "$PAYLOAD_SRC" "$PATCH_SRC"
    fi
    printf '%s\n' "LD_PRELOAD=${PATCH_SO}" > "$PATCH_ENV"
    chmod 644 "$PATCH_ENV"
    if ! LD_PRELOAD="$PATCH_SO" /bin/true >/dev/null 2>&1; then
        die "The hook library could not be loaded by the dynamic linker: ${PATCH_SO}"
    fi
    ok "Hook library installed at ${PATCH_SO}."

    info "Installing sudoers env_file rule..."
    tmp_sudoers="$(mktemp /tmp/eve-ng-node-role-sudoers.XXXXXX)"
    printf '%s\n' "$SUDOERS_CONTENT" > "$tmp_sudoers"
    chmod 440 "$tmp_sudoers"
    if ! visudo -cf "$tmp_sudoers" >/dev/null 2>&1; then
        rm -f -- "$tmp_sudoers"
        die "Generated sudoers file failed validation."
    fi
    install -m 440 "$tmp_sudoers" "$SUDOERS_FILE"
    rm -f -- "$tmp_sudoers"
    ok "Sudoers env_file rule installed at ${SUDOERS_FILE}."

    info "Installing Apache systemd drop-in..."
    install -d -m 755 "$(dirname "$APACHE_DROPIN")"
    tmp_dropin="$(mktemp /tmp/eve-ng-node-role-apache.XXXXXX)"
    printf '%s\n' "$APACHE_DROPIN_CONTENT" > "$tmp_dropin"
    install -m 644 "$tmp_dropin" "$APACHE_DROPIN"
    rm -f -- "$tmp_dropin"
    systemctl daemon-reload

    info "Restarting Apache to load the hook..."
    if ! systemctl restart apache2; then
        warn "Apache failed to restart after installing the drop-in."
        warn "Attempting to remove the new drop-in and restore Apache..."
        rm -f -- "$APACHE_DROPIN"
        systemctl daemon-reload
        systemctl restart apache2 || true
        die "Apache restart failed. Inspect 'systemctl status apache2' and 'journalctl -u apache2'; the hook files may remain and can be removed with rollback."
    fi
    sleep 1
    systemctl is-active --quiet apache2 || die "Apache is not active after restart."

    if [[ "$SKIP_SELFTEST" != "1" ]]; then
        if ! run_selftest; then
            die "Installation did not pass the runtime self-test. The hook and Apache wiring are installed; fix the issue or run rollback."
        fi
    else
        warn "Skipping runtime self-test (--skip-selftest)."
    fi

    if [[ "$TRIGGER_STATUS" == "conflict" ]]; then
        info "Replacing conflicting trigger (--force)..."
        run_sql "DROP TRIGGER IF EXISTS ${TRIGGER_NAME}"
    fi
    if [[ "$TRIGGER_STATUS" != "match" ]]; then
        run_sql "CREATE TRIGGER ${TRIGGER_NAME} BEFORE UPDATE ON users FOR EACH ROW SET NEW.session = IF(NEW.role IN ('editor','user') AND NEW.session IS NOT NULL, 0, NEW.session)"
    fi
    run_sql "UPDATE users SET session = 0 WHERE role IN ('editor','user') AND session IS NOT NULL"

    check_trigger_state
    [[ "$TRIGGER_STATUS" == "match" ]] || die "Trigger verification failed after creation. Check SHOW TRIGGERS LIKE '${TRIGGER_NAME}';"
    ok "Editor/user session trigger '${TRIGGER_NAME}' is installed and verified."
    info "Existing editor/user session counters were set to 0."

    if command -v runuser >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1; then
        if runuser -u www-data -- sudo -n /opt/unetlab/wrappers/unl_wrapper -a platform >/dev/null 2>&1; then
            ok "unl_wrapper smoke test passed as www-data via sudo."
        else
            warn "unl_wrapper smoke test failed. Check sudoers and the hook path."
        fi
    fi

    ok "Stage-2 patch installation completed."
    info "Log in again and verify editor/user roles and node starts. See README.md for the test steps."
    if [[ "$first_ok" == "true" ]]; then
        info "Stage-1 admin-session patch is present."
    fi
}

rollback_cmd() {
    local was_trigger=0 bad_sudoers=0

    print_header
    connect_and_check_schema
    check_trigger_state

    if [[ "$TRIGGER_STATUS" == "absent" ]]; then
        info "Stage-2 trigger '${TRIGGER_NAME}' is already absent."
    elif [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] DROP TRIGGER IF EXISTS ${TRIGGER_NAME};"
    else
        run_sql "DROP TRIGGER IF EXISTS ${TRIGGER_NAME}"
        was_trigger=1
    fi

    if [[ "$DRY_RUN" == "1" ]]; then
        info "[dry-run] Remove ${SUDOERS_FILE}, ${APACHE_DROPIN}, ${PATCH_ENV}, ${PATCH_SO}, ${PATCH_SRC}."
        info "[dry-run] systemctl daemon-reload && systemctl restart apache2"
        info "[dry-run] Leave the stage-1 trigger ${ADMIN_TRIGGER_NAME} untouched."
        return 0
    fi

    if [[ -f "$SUDOERS_FILE" ]]; then
        rm -f -- "$SUDOERS_FILE"
    fi
    if [[ -f "$APACHE_DROPIN" ]]; then
        rm -f -- "$APACHE_DROPIN"
    fi
    systemctl daemon-reload

    info "Restarting Apache without the stage-2 preload..."
    if ! systemctl restart apache2; then
        die "Apache failed to restart during rollback. The hook files still exist; inspect 'systemctl status apache2' and 'journalctl -u apache2'."
    fi
    systemctl is-active --quiet apache2 || die "Apache is not active after rollback."

    rm -f -- "$PATCH_SO" "$PATCH_ENV" "$PATCH_SRC"
    rmdir "$PATCH_DIR" 2>/dev/null || true

    check_trigger_state
    [[ "$TRIGGER_STATUS" == "absent" ]] || die "The stage-2 trigger is still present after rollback."
    ok "Stage-2 hook, wiring and session trigger have been removed."
    info "The stage-1 admin-session trigger is not touched."
    if [[ "$was_trigger" == "1" ]]; then
        info "Existing editor/user session counters were left masked; new logins will update them again."
    fi
}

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
