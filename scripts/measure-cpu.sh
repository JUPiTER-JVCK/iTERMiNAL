#!/usr/bin/env bash
# usage: scripts/measure-cpu.sh 60 iTERMiNAL btop spf top
# 100% is one core busy the whole time.
set -euo pipefail
secs="${1:?seconds}"; shift
cpu() { ps -o time= -p "$1" 2>/dev/null |
  awk '{n=split($1,t,":"); s=0; for(i=1;i<=n;i++) s=s*60+t[i]; print s}'; }
pids=(); names=(); start=()
for name in "$@"; do
  for pid in $(pgrep -x "$name" || true); do
    pids+=("$pid"); names+=("$name"); start+=("$(cpu "$pid")")
  done
done
[ "${#pids[@]}" -gt 0 ] || { echo "none of those are running" >&2; exit 1; }
sleep "$secs"
for i in "${!pids[@]}"; do
  end="$(cpu "${pids[$i]}")"
  rss="$(ps -o rss= -p "${pids[$i]}" 2>/dev/null || true)"
  [ -n "$end" ] || { echo "${names[$i]} ended"; continue; }
  awk -v n="${names[$i]}" -v a="${start[$i]}" -v b="$end" -v s="$secs" -v m="$rss" \
    -v p="${pids[$i]}" \
    'BEGIN{printf "%-10s pid %-6s %6.2f%% of one core  %6.0f MB\n", n, p, (b-a)/s*100, m/1024}'
done
