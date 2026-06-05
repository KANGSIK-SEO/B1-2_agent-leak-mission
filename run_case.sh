#!/usr/bin/env bash
set -euo pipefail

case_name="${1:?case name required}"
memory_limit="${2:?MEMORY_LIMIT required}"
cpu_limit="${3:?CPU_MAX_OCCUPY required}"
multi_thread="${4:?MULTI_THREAD_ENABLE required}"
timeout_sec="${5:-90}"

export AGENT_HOME="/work"
export AGENT_PORT="15034"
export AGENT_UPLOAD_DIR="$AGENT_HOME/upload_files"
export AGENT_KEY_PATH="$AGENT_HOME/api_keys"
export AGENT_LOG_DIR="$AGENT_HOME/logs/$case_name"
export MEMORY_LIMIT="$memory_limit"
export CPU_MAX_OCCUPY="$cpu_limit"
export MULTI_THREAD_ENABLE="$multi_thread"

mkdir -p "$AGENT_UPLOAD_DIR" "$AGENT_KEY_PATH" "$AGENT_LOG_DIR" "/work/evidence/$case_name"

app="/app/agent-leak-app-arm64"
run_log="/work/evidence/$case_name/app.stdout.log"
monitor_log="/work/evidence/$case_name/monitor.csv"
ps_log="/work/evidence/$case_name/ps.txt"
threads_log="/work/evidence/$case_name/threads.txt"
sampler_log="/work/evidence/$case_name/ps-samples.txt"

echo "CASE=$case_name MEMORY_LIMIT=$MEMORY_LIMIT CPU_MAX_OCCUPY=$CPU_MAX_OCCUPY MULTI_THREAD_ENABLE=$MULTI_THREAD_ENABLE" | tee "$run_log"

MONITOR_OUT="$monitor_log" MONITOR_INTERVAL=1 /work/monitor.sh /app/agent-leak-app-arm64 > "/work/evidence/$case_name/monitor.stdout.log" 2>&1 &
monitor_pid="$!"

set +e
timeout "$timeout_sec" "$app" >> "$run_log" 2>&1 &
app_pid="$!"
sleep 3
(
  while kill -0 "$app_pid" >/dev/null 2>&1; do
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    target_pid="$(ps -eo pid=,comm=,args= | awk '
      index($0, "/app/agent-leak-app-arm64") && $2 !~ /^(bash|sh|timeout)$/ {
        pid=$1
      }
      END { if (pid != "") print pid }' || true)"
    {
      echo "===== $ts ====="
      ps -ef | grep agent-leak-app-arm64 | grep -v grep || true
      if [[ -n "$target_pid" ]]; then
        ps -L -p "$target_pid" -o pid,tid,pcpu,pmem,rss,stat,comm || true
      fi
    } >> "$sampler_log" 2>&1
    sleep 5
  done
) &
sampler_pid="$!"
cp "$sampler_log" "$ps_log" 2>/dev/null || true
cp "$sampler_log" "$threads_log" 2>/dev/null || true
wait "$app_pid"
exit_code="$?"
set -e

sleep 1
kill "$sampler_pid" >/dev/null 2>&1 || true
wait "$sampler_pid" >/dev/null 2>&1 || true
cp "$sampler_log" "$ps_log" 2>/dev/null || true
cp "$sampler_log" "$threads_log" 2>/dev/null || true
ps -ef | grep agent-leak-app-arm64 | grep -v grep >> "$ps_log" 2>&1 || true
kill "$monitor_pid" >/dev/null 2>&1 || true
wait "$monitor_pid" >/dev/null 2>&1 || true

echo "EXIT_CODE=$exit_code" | tee -a "$run_log"
find "$AGENT_LOG_DIR" -maxdepth 2 -type f -print > "/work/evidence/$case_name/generated-log-files.txt" 2>/dev/null || true
