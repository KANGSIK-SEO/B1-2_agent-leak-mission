#!/usr/bin/env bash
set -euo pipefail

case_name="${1:-manual}"
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root_dir/app/agent-leak-app"
run_dir="$root_dir/runs/$case_name-$(date '+%Y%m%d-%H%M%S')"

mkdir -p "$run_dir"

if [[ ! -x "$app" ]]; then
  echo "[FAIL] executable missing: $app" >&2
  echo "Copy the right binary to app/agent-leak-app and run chmod +x app/agent-leak-app" >&2
  exit 1
fi

mkdir -p "$AGENT_UPLOAD_DIR" "$AGENT_KEY_PATH" "$AGENT_LOG_DIR"
printf 'agent_api_key_test\n' > "$AGENT_KEY_PATH/secret.key"

"$root_dir/scripts/validate_env.sh" | tee "$run_dir/env-check.log"
env | sort | grep -E '^(AGENT_|MEMORY_LIMIT|CPU_MAX_OCCUPY|MULTI_THREAD_ENABLE)=' > "$run_dir/env.log"

"$root_dir/scripts/monitor.sh" agent-leak-app "$run_dir" &
monitor_pid="$!"

set +e
"$app" > "$run_dir/app.stdout.log" 2> "$run_dir/app.stderr.log" &
app_pid="$!"
echo "$app_pid" > "$run_dir/app.pid"

timeout_seconds="${TIMEOUT_SECONDS:-900}"
timeout "$timeout_seconds" tail --pid="$app_pid" -f /dev/null
app_status=$?
set -e

kill "$monitor_pid" 2>/dev/null || true
wait "$monitor_pid" 2>/dev/null || true

ps -ef > "$run_dir/ps-ef.txt"
if ps -p "$app_pid" >/dev/null 2>&1; then
  ps -L -p "$app_pid" -o pid,tid,stat,pcpu,pmem,etime,comm > "$run_dir/ps-L.txt"
else
  echo "process no longer exists" > "$run_dir/ps-L.txt"
fi

echo "$app_status" > "$run_dir/exit-status.txt"
echo "[DONE] case=$case_name run_dir=$run_dir status=$app_status"

