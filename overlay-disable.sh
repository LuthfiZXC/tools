#!/usr/bin/env bash
# Standalone OverlayFS Disabler (handles overlayroot & raspi-config OverlayFS)
# Usage:
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --reboot
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --no-reboot
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan sebagai root (gunakan sudo)."
  exit 1
fi

AUTO_REBOOT=""
for arg in "$@"; do
  case "$arg" in
    --reboot|-r) AUTO_REBOOT="yes" ;;
    --no-reboot) AUTO_REBOOT="no" ;;
  esac
done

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

echo "==> Root mount saat ini: $(root_source) ($(root_fstype))"
changed=0

# 1. Disable overlayroot
if is_overlay_active && command -v overlayroot-chroot >/dev/null 2>&1; then
  echo "==> Menonaktifkan overlayroot via overlayroot-chroot..."
  overlayroot-chroot /bin/bash -c '
    if [ -f /etc/overlayroot.conf ]; then
      if grep -qE "^[[:space:]]*overlayroot=" /etc/overlayroot.conf; then
        sed -i "s/^[[:space:]]*overlayroot=.*/overlayroot=\"\"/" /etc/overlayroot.conf
      else
        echo "overlayroot=\"\"" >> /etc/overlayroot.conf
      fi
    fi
    rm -f /etc/systemd/journald.conf.d/gpa.conf
  '
  changed=1
elif [ -f /etc/overlayroot.conf ]; then
  cur_val="$(overlayroot_conf_val /etc/overlayroot.conf)"
  if [ -n "$cur_val" ]; then
    echo "==> Menonaktifkan /etc/overlayroot.conf..."
    sed -i 's/^[[:space:]]*overlayroot=.*/overlayroot=""/' /etc/overlayroot.conf
    changed=1
  fi
  if [ -f /etc/systemd/journald.conf.d/gpa.conf ]; then
    rm -f /etc/systemd/journald.conf.d/gpa.conf
    changed=1
  fi
fi

# 2. Disable raspi-config OverlayFS & boot-ro
if command -v raspi-config >/dev/null 2>&1; then
  if [ "$(raspi_overlay_conf)" = "enabled" ] || is_overlay_active; then
    echo "==> Menonaktifkan OverlayFS via raspi-config..."
    raspi-config nonint do_overlayfs 1 || true
    changed=1
  fi
  if [ "$(raspi_bootro_conf)" = "enabled" ]; then
    echo "==> Menonaktifkan boot read-only via raspi-config..."
    raspi-config nonint do_bootro 1 || true
    changed=1
  fi
fi

if [ "$changed" = 0 ] && ! is_overlay_active; then
  echo "==> OverlayFS sudah NONAKTIF (rootfs normal RW). Tidak perlu reboot."
  exit 0
fi

echo "==> OverlayFS telah dinonaktifkan pada konfigurasi boot."
if [ "$AUTO_REBOOT" = "yes" ]; then
  echo "==> Melakukan reboot sekarang..."
  reboot
elif [ "$AUTO_REBOOT" = "no" ]; then
  echo "==> Reboot dilewati (--no-reboot). Jalankan 'sudo reboot' agar rootfs kembali RW."
else
  ans=""
  if [ -r /dev/tty ]; then
    read -r -p "Reboot Raspberry Pi sekarang agar rootfs kembali RW? [Y/n] " ans </dev/tty || true
  fi
  if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
    echo "==> Melakukan reboot..."
    reboot
  else
    echo "==> Reboot ditunda. Jalankan 'sudo reboot' sebelum install/uninstall."
  fi
fi
