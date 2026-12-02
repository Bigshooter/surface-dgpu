#!/usr/bin/env bash
# Remove the surface-dgpu helper, sudo rule, and bar widget.
set -euo pipefail

BIN=/usr/local/bin/surface-dgpu
SUDOERS=/etc/sudoers.d/surface-dgpu
PLUGIN_ID=local.surface-dgpu
PLUGIN_LINK="$HOME/.config/omarchy/plugins/surface-dgpu"

omarchy plugin disable "$PLUGIN_ID" >/dev/null 2>&1 || true
rm -f "$PLUGIN_LINK"

sudo rm -f "$SUDOERS" "$BIN" /usr/local/lib/surface-dgpu/i2craw
sudo rmdir /usr/local/lib/surface-dgpu 2>/dev/null || true

echo "Removed the widget, helper, and sudo rule."
echo "NVIDIA packages, if installed, were left in place."
echo "Turn the GPU off before removing it if it is currently on: sudo surface-dgpu off"
