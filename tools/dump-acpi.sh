#!/usr/bin/env bash
# Dump and decompile the firmware ACPI tables so the dGPU power methods
# (HGON/HGOF) can be inspected. Run with sudo.
#
#   sudo ./tools/dump-acpi.sh [outdir]
#
# Default outdir is /tmp/acpi-dump, made world-readable so a normal user (or an
# agent) can read the result. Decompilation needs acpica's `iasl`:
#   sudo pacman -S --needed acpica
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }

out=${1:-/tmp/acpi-dump}
tables=/sys/firmware/acpi/tables

mkdir -p "$out"
rm -f "$out"/*.aml "$out"/*.dsl 2>/dev/null || true

n=0
copy() { cp -- "$1" "$out/$2" && n=$((n + 1)); }
copy "$tables/DSDT" DSDT.aml
for f in "$tables"/SSDT*; do
  [ -e "$f" ] || continue
  copy "$f" "$(basename "$f").aml"
done
if [ -d "$tables/dynamic" ]; then
  for f in "$tables/dynamic"/SSDT*; do
    [ -e "$f" ] || continue
    copy "$f" "dyn-$(basename "$f").aml"
  done
fi
chmod -R a+rX "$out"
echo "copied $n ACPI table(s) to $out"

if command -v iasl >/dev/null 2>&1; then
  for aml in "$out"/*.aml; do
    [ -e "$aml" ] || continue
    iasl -d -p "${aml%.aml}" "$aml" >/dev/null 2>&1 || true
  done
  chmod -R a+rX "$out"
  echo "decompiled; tables defining the dGPU power methods:"
  grep -l -E 'HGON|HGOF' "$out"/*.dsl 2>/dev/null || echo "  (no HGON/HGOF found in decompiled output)"
else
  echo "tables copied but not decompiled; install acpica and rerun:"
  echo "  sudo pacman -S --needed acpica && sudo $0"
fi
