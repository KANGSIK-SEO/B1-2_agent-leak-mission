#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "[FAIL] $*" >&2
  exit 1
}

is_int() {
  [[ "${1:-}" =~ ^[0-9]+$ ]]
}

case_bool() {
  case "${1:-}" in
    true|false|1|0|yes|no) return 0 ;;
    *) return 1 ;;
  esac
}

[[ "$(id -u)" != "0" ]] || fail "agent-leak-app must run as a non-root user"

: "${AGENT_HOME:?AGENT_HOME is required}"
: "${AGENT_PORT:?AGENT_PORT is required}"
: "${AGENT_UPLOAD_DIR:?AGENT_UPLOAD_DIR is required}"
: "${AGENT_KEY_PATH:?AGENT_KEY_PATH is required}"
: "${AGENT_LOG_DIR:?AGENT_LOG_DIR is required}"
: "${MEMORY_LIMIT:?MEMORY_LIMIT is required}"
: "${CPU_MAX_OCCUPY:?CPU_MAX_OCCUPY is required}"
: "${MULTI_THREAD_ENABLE:?MULTI_THREAD_ENABLE is required}"

[[ "$AGENT_PORT" == "15034" ]] || fail "AGENT_PORT must be fixed to 15034"
[[ -d "$AGENT_UPLOAD_DIR" ]] || fail "AGENT_UPLOAD_DIR does not exist: $AGENT_UPLOAD_DIR"
[[ -d "$AGENT_KEY_PATH" ]] || fail "AGENT_KEY_PATH does not exist: $AGENT_KEY_PATH"
[[ -d "$AGENT_LOG_DIR" ]] || fail "AGENT_LOG_DIR does not exist: $AGENT_LOG_DIR"
[[ -w "$AGENT_LOG_DIR" ]] || fail "AGENT_LOG_DIR is not writable: $AGENT_LOG_DIR"
[[ -f "$AGENT_KEY_PATH/secret.key" ]] || fail "secret.key is missing"
grep -qx 'agent_api_key_test' "$AGENT_KEY_PATH/secret.key" || fail "secret.key must contain agent_api_key_test"

is_int "$MEMORY_LIMIT" || fail "MEMORY_LIMIT must be an integer"
(( MEMORY_LIMIT >= 50 && MEMORY_LIMIT <= 512 )) || fail "MEMORY_LIMIT must be 50..512 MB"

is_int "$CPU_MAX_OCCUPY" || fail "CPU_MAX_OCCUPY must be an integer"
(( CPU_MAX_OCCUPY >= 10 && CPU_MAX_OCCUPY <= 100 )) || fail "CPU_MAX_OCCUPY must be 10..100 percent"

case_bool "$MULTI_THREAD_ENABLE" || fail "MULTI_THREAD_ENABLE must be true/false, 1/0, or yes/no"

echo "[OK] environment is valid"

