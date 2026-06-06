#!/usr/bin/env bash
set -euo pipefail

run_dir="${1:?usage: summarize_run.sh runs/<case-dir>}"

echo "# Run Summary"
echo
echo "Run directory: $run_dir"
echo

echo "## Environment"
sed -n '1,120p' "$run_dir/env.log" 2>/dev/null || true
echo

echo "## Last monitor rows"
tail -n 12 "$run_dir/monitor.log" 2>/dev/null || true
echo

echo "## Important application log lines"
grep -Ein 'memory|limit|self|watchdog|sigterm|waiting|blocked|deadlock|abort' "$run_dir"/app.*.log 2>/dev/null || true
echo

echo "## Thread snapshot"
tail -n 20 "$run_dir/threads.log" 2>/dev/null || true

