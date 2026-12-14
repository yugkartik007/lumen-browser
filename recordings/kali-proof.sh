#!/bin/bash
# Lumen idle-CPU proof: launches browser, records 60s video + tick audit.
# DO NOT touch mouse/keyboard while it records.
cd "$HOME/lumen-browser"
export PATH="$HOME/.cargo/bin:$PATH"

pkill -x lumen-browser 2>/dev/null; sleep 1
nohup ./target/release/lumen-browser --local-fixtures --react-native >/tmp/lumen.log 2>&1 &
sleep 12
BPID=$(pgrep -x lumen-browser | head -1)
if [ -z "$BPID" ]; then
  echo "BROWSER FAILED TO START:"; tail -20 /tmp/lumen.log; exit 1
fi
echo "Browser running (PID $BPID). A live 'top' window will pop up."
echo ">>> Do not touch mouse or keyboard for the next ~75 seconds <<<"
xfce4-terminal -e "top -p $BPID" >/dev/null 2>&1 &
sleep 3

T0=$(awk '{print $14+$15}' /proc/$BPID/stat)
SIZE=$(xrandr | awk '/\*/{print $1; exit}'); [ -z "$SIZE" ] && SIZE=1366x768
echo "Recording screen ($SIZE) for 60s..."
ffmpeg -y -loglevel error -f x11grab -video_size $SIZE -framerate 15 -i :0 -t 60 "$HOME/lumen-idle-proof.mp4"

T1=$(awk '{print $14+$15}' /proc/$BPID/stat)
echo ""
echo "================ RESULT ================"
echo "CPU ticks burned while fully idle: $((T1-T0))   (healthy browser = ~0)"
echo "Video saved to: $HOME/lumen-idle-proof.mp4"
echo "Upload it to: https://github.com/opencodeiiita/lumen-browser/issues/47"
echo "  (drag-and-drop the mp4 into the comment box on that page)"
echo "========================================"
