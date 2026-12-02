#!/usr/bin/env bash
# Install the surface-dgpu helper, passwordless sudo rule, and Omarchy bar widget.
#
# Run as your normal user (not root); it calls sudo for the privileged parts.
set -euo pipefail

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BIN=/usr/local/bin/surface-dgpu
SUDOERS=/etc/sudoers.d/surface-dgpu
PLUGIN_ID=local.surface-dgpu
PLUGIN_LINK="$HOME/.config/omarchy/plugins/surface-dgpu"

usage() {
  cat <<'EOF'
Usage: ./install.sh [--with-driver]

  --with-driver   also install nvidia-580xx-dkms, nvidia-580xx-utils and
                  nvidia-prime (the last NVIDIA branch supporting Maxwell)

Run as your normal user. This script prompts for sudo itself.
EOF
}

with_driver=0
for arg in "$@"; do
  case "$arg" in
    --with-driver) with_driver=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -ne 0 ] || { echo "Run as your normal user, not with sudo." >&2; exit 1; }
command -v pacman >/dev/null || { echo "This installer targets Arch/Omarchy." >&2; exit 1; }
command -v omarchy >/dev/null || { echo "omarchy CLI not found." >&2; exit 1; }

echo "==> Loading kernel modules"
sudo modprobe acpi_call 2>/dev/null || true
sudo modprobe i2c-dev 2>/dev/null || true

echo "==> Installing $BIN"
sudo install -Dm755 "$REPO_DIR/bin/surface-dgpu" "$BIN"

echo "==> Building the raw-I2C helper"
command -v cc >/dev/null || { echo "cc not found (install base-devel)" >&2; exit 1; }
i2craw_tmp=$(mktemp)
cc -O2 -Wall -o "$i2craw_tmp" "$REPO_DIR/tools/i2craw.c"
sudo install -Dm755 "$i2craw_tmp" /usr/local/lib/surface-dgpu/i2craw
rm -f "$i2craw_tmp"

echo "==> Adding passwordless sudo rule for the helper"
tmp=$(mktemp)
trap 'rm -f "$tmp" "${i2craw_tmp:-}"' EXIT
sed -e "s|@USER@|$USER|g" -e "s|@BIN@|$BIN|g" \
  "$REPO_DIR/system/sudoers-surface-dgpu" > "$tmp"
sudo install -Dm0440 "$tmp" "$SUDOERS"
if ! sudo visudo -cf "$SUDOERS" >/dev/null; then
  sudo rm -f "$SUDOERS"
  echo "sudoers validation failed; removed $SUDOERS" >&2
  exit 1
fi

echo "==> Linking the bar widget into ~/.config/omarchy/plugins"
mkdir -p "$HOME/.config/omarchy/plugins"
if [ -e "$PLUGIN_LINK" ] && [ ! -L "$PLUGIN_LINK" ]; then
  mv "$PLUGIN_LINK" "$PLUGIN_LINK.bak.$(date +%s)"
fi
ln -sfn "$REPO_DIR/plugin" "$PLUGIN_LINK"

echo "==> Validating plugin manifest"
omarchy plugin validate "$REPO_DIR/plugin"

echo "==> Enabling the widget"
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
if ! omarchy plugin enable "$PLUGIN_ID"; then
  echo "Could not enable automatically. Run: omarchy plugin enable $PLUGIN_ID" >&2
fi

if [ "$with_driver" = 1 ]; then
  echo "==> Installing proprietary NVIDIA driver (580xx / Maxwell)"
  sudo pacman -S --needed --noconfirm \
    nvidia-580xx-dkms nvidia-580xx-utils nvidia-prime
fi

cat <<EOF

Done. Left-click the microchip icon in the bar to toggle the dGPU.

Verify:
  surface-dgpu status        # on | off | detached
  sudo surface-dgpu on
  nvidia-smi                 # after the GPU is on

EOF
