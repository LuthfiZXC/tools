#!/usr/bin/env bash
# Standalone OverlayFS / Read-Only RootFS Status Checker (Raspberry Pi 4B / 5)
# Usage:
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-status.sh | bash
set -euo pipefail

root_fstype() {
  findmnt -n -o FSTYPE / 2>/dev/null || awk '$2 == "/" {print $3; exit}' /proc/mounts
}

root_source() {
  findmnt -n -o SOURCE / 2>/dev/null || awk '$2 == "/" {print $1; exit}' /proc/mounts
}

is_overlay_active() {
  local fs src
  fs="$(root_fstype)"
  src="$(root_source)"
  [ "$fs" = "overlay" ] || [ "$src" = "overlay" ] || [ "$src" = "overlayroot" ]
}

overlayroot_conf_val() {
  local f="${1:-/etc/overlayroot.conf}"
  [ -r "$f" ] || { echo ""; return 0; }
  grep -E '^[[:space:]]*overlayroot=' "$f" 2>/dev/null | tail -1 | sed -E 's/^[^=]+=//; s/^["'\'']//; s/["'\'']$//' || true
}

raspi_overlay_conf() {
  command -v raspi-config >/dev/null 2>&1 || { echo "n/a"; return 0; }
  if [ "$(raspi-config nonint get_overlay_conf 2>/dev/null || echo 1)" = "0" ]; then
    echo "enabled"
  else
    echo "disabled"
  fi
}

raspi_bootro_conf() {
  command -v raspi-config >/dev/null 2>&1 || { echo "n/a"; return 0; }
  if [ "$(raspi-config nonint get_bootro_conf 2>/dev/null || echo 1)" = "0" ]; then
    echo "enabled"
  else
    echo "disabled"
  fi
}

fs="$(root_fstype)"
src="$(root_source)"
or_val="$(overlayroot_conf_val /etc/overlayroot.conf)"
rpi_ov="$(raspi_overlay_conf)"
rpi_bro="$(raspi_bootro_conf)"
j_vol="no"
[ -f /etc/systemd/journald.conf.d/gpa.conf ] && j_vol="yes (/etc/systemd/journald.conf.d/gpa.conf)"

echo "=========================================="
echo "  Status OverlayFS / Read-Only RootFS"
echo "=========================================="
printf "  Hostname             : %s\n" "$(hostname)"
printf "  Root mount (/)       : %s (%s)\n" "${src:-unknown}" "${fs:-unknown}"
if is_overlay_active; then
  echo "  Status Saat Ini      : AKTIF (Read-Only Overlay)"
else
  echo "  Status Saat Ini      : NONAKTIF (RootFS Normal RW)"
fi
printf "  /etc/overlayroot.conf: %s\n" "${or_val:-kosong/nonaktif}"
printf "  raspi-config overlay : %s\n" "$rpi_ov"
printf "  raspi-config boot-ro : %s\n" "$rpi_bro"
printf "  Journald volatile    : %s\n" "$j_vol"
echo "=========================================="
