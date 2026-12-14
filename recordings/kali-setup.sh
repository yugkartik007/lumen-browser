#!/bin/bash
# Lumen Browser - one-line Kali setup. Also fixes VMware clipboard (reboot needed).
set -e
echo "=== [1/4] Installing system deps (2 min) ==="
sudo apt update -y
sudo apt install -y build-essential pkg-config curl git ffmpeg x11-xserver-utils \
  xfce4-terminal open-vm-tools open-vm-tools-desktop \
  libgtk-3-dev libwebkit2gtk-4.1-dev

echo "=== [2/4] Installing Rust (2 min) ==="
if ! command -v cargo >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
fi
export PATH="$HOME/.cargo/bin:$PATH"

echo "=== [3/4] Installing bun ==="
if ! command -v bun >/dev/null 2>&1; then
  curl -fsSL https://bun.sh/install | bash
fi
export PATH="$HOME/.bun/bin:$PATH"

echo "=== [4/4] Cloning + building (~5-10 min, be patient) ==="
cd "$HOME"
[ -d lumen-browser ] || git clone https://github.com/opencodeiiita/lumen-browser
cd lumen-browser
git pull origin main || true
cd ui
bun install --frozen-lockfile
bun run build
cd ..
cargo build --release --locked

echo ""
echo "=============================================="
echo " BUILD DONE."
echo " 1) sudo reboot   (fixes copy-paste into VM)"
echo " 2) bash $HOME/lumen-browser/recordings/kali-proof.sh"
echo "=============================================="
