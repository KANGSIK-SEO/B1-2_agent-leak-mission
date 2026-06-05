#!/usr/bin/env bash
set -u

target="${1:-/app/agent-leak-app-arm64}"
interval="${MONITOR_INTERVAL:-1}"
out="${MONITOR_OUT:-monitor.log}"

echo "timestamp,pid,process,cpu_percent,mem_percent,rss_kb,vsz_kb,threads,state" > "$out"

while true; do
  pid="$(ps -eo pid=,comm=,args= | awk -v target="$target" '
    index($0, target) && $2 !~ /^(bash|sh|timeout)$/ && index($0, "monitor.sh") == 0 {
      pid=$1
    }
    END { if (pid != "") print pid }' || true)"
  ts="$(date '+%Y-%m-%d %H:%M:%S')"

  if [[ -z "$pid" ]]; then
    echo "$ts,-,$target,PROCESS_NOT_FOUND,-,-,-,-,-" >> "$out"
    sleep "$interval"
    continue
  fi

  ps -p "$pid" -o pid=,comm=,%cpu=,%mem=,rss=,vsz=,nlwp=,stat= \
    | awk -v ts="$ts" '{
      printf "%s,%s,%s,%s,%s,%s,%s,%s,%s\n", ts, $1, $2, $3, $4, $5, $6, $7, $8
    }' >> "$out"

  sleep "$interval"
done
