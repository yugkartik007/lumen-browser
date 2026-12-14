#!/bin/bash
# LUMEN IDLE CPU BUG - live video proof (runs inside xterm, output teed to log)
cd /workspaces/lumen-browser
export TERM=xterm

echo "==============================================================="
echo " LUMEN BROWSER - IDLE CPU BURN - LIVE PROOF  $(date -u)"
echo " Condition: browser fully loaded, NO input for many minutes"
echo " Machine: 2 cores. 100 ticks = 1 second of one core."
echo "==============================================================="
echo
echo "### PART 1: live top - CPU% of lumen-browser + WebKit processes"
echo "###          while NOTHING is happening (6 samples, 5s apart)"
echo
top -b -d 5 -n 6 -w 160 | grep -E "top -|%Cpu|lumen|WebKit"
echo
echo "### PART 2: strict tick audit - 30s idle window, zero input"
BPID=$(pgrep -x lumen-browser | head -1)
echo "main process PID=$BPID"
T0B=$(awk '{print $14+$15}' /proc/$BPID/stat)
for w in $(pgrep -x WebKitWebProcess); do eval "W0$w=\$(awk '{print \$14+\$15}' /proc/$w/stat)"; done
WPIDS=$(pgrep -x WebKitWebProcess | tr '\n' ' ')
T0=$(date +%s)
sleep 30
T1=$(date +%s)
T1B=$(awk '{print $14+$15}' /proc/$BPID/stat)
echo "window: ${T0}s -> ${T1}s ($((T1-T0))s)"
echo "lumen-browser main   : +$((T1B-T0B)) ticks = $(awk -v d=$((T1B-T0B)) 'BEGIN{printf "%.2f", d/3000*100}')% of one core"
for w in $WPIDS; do
  eval "W1$w=\$(awk '{print \$14+\$15}' /proc/$w/stat 2>/dev/null || echo 0)"
  eval "DW=\$(( W1$w - W0$w ))"
  echo "WebKitWebProcess $w : +$DW ticks = $(awk -v d=$DW 'BEGIN{printf "%.2f", d/3000*100}')% of one core"
done
echo
echo "### A healthy idle browser shows ~0 ticks here. END OF PROOF."
date -u
sleep 5400
