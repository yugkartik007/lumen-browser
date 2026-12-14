#!/bin/bash
# Probe v3: per-process CPU over a strict 30s idle window for browser + WebKit children.
cd /workspaces/lumen-browser

BPID=$(pgrep -x lumen-browser | head -1)
if [ -z "$BPID" ]; then
  echo "BROWSER_NOT_RUNNING - relaunching"
  nohup xvfb-run -a -s "-screen 0 1280x800x16" ./target/release/lumen-browser --local-fixtures --react-native > /tmp/lumen-run.log 2>&1 < /dev/null &
  disown
  sleep 15
  BPID=$(pgrep -x lumen-browser | head -1)
fi
echo "BROWSER_PID=$BPID"
sleep 20

# Collect descendants (2 levels: webkit procs + their bwrap wrappers skipped, we want procs with comm WebKit*)
pids="$BPID"
for c in $(pgrep -P $BPID); do
  pids="$pids $c"
  for g in $(pgrep -P $c); do pids="$pids $g"; done
done
echo "TRACKED_PIDS: $pids"

tick() { awk '{print $14+$15}' /proc/$1/stat 2>/dev/null || echo 0; }

declare -A T0
for p in $pids; do T0[$p]=$(tick $p); done
date -u +"T0=%H:%M:%S"
sleep 30
date -u +"T1=%H:%M:%S"

total_delta=0
for p in $pids; do
  d=$(( $(tick $p) - ${T0[$p]} ))
  name=$(ps -p $p -o comm= 2>/dev/null)
  pct=$(awk -v t="$d" 'BEGIN{printf "%.2f", t/3000*100}')
  echo "PROC $p $name delta_ticks=$d cpu_percent_over_30s=$pct"
  total_delta=$((total_delta+d))
done
awk -v t="$total_delta" 'BEGIN{printf "TOTAL delta_ticks=%d | over 30s on 2-core box = %.1f%% of one core | %.2f%% of whole machine\n", t, t/3000*100, t/6000*100}'
echo "=== top snapshot at end of idle window ==="
top -b -n 1 | head -8
