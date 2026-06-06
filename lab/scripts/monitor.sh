#!/usr/bin/env bash
set -euo pipefail

process_name="${1:-agent-leak-app}"
out_dir="${2:-runs/manual}"
interval="${INTERVAL:-2}"

mkdir -p "$out_dir"
metrics_log="$out_dir/monitor.log"
threads_log="$out_dir/threads.log"
system_log="$out_dir/system.log"

echo "timestamp,pid,ppid,state,threads,cpu_percent,mem_percent,rss_kb,vsz_kb,etime,command" > "$metrics_log"
echo "timestamp,pid,tid,state,cpu_percent,mem_percent,command" > "$threads_log"

while true; do
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  pid="$(pgrep -n -f "$process_name" || true)"

  {
    echo "[$ts]"
    uname -a
    free -m
    df -h .
    ss -ltnp 2>/dev/null | grep ':15034' || true
    echo
  } >> "$system_log"

  if [[ -z "$pid" ]]; then
    echo "$ts,,,,,,,,,,PROCESS_NOT_FOUND" >> "$metrics_log"
    sleep "$interval"
    continue
  fi

  ps -p "$pid" -o pid=,ppid=,stat=,nlwp=,pcpu=,pmem=,rss=,vsz=,etime=,comm= \
    | awk -v ts="$ts" '{printf "%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n", ts,$1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' \
    >> "$metrics_log"

  ps -L -p "$pid" -o pid=,tid=,stat=,pcpu=,pmem=,comm= \
    | awk -v ts="$ts" '{printf "%s,%s,%s,%s,%s,%s,%s\n", ts,$1,$2,$3,$4,$5,$6}' \
    >> "$threads_log"

  sleep "$interval"
done

