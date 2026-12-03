#!/usr/bin/env bash
# Standalone Full Uninstaller for GPA-V2 + Legacy GPA-V1/Old Stack
# Safe: NEVER deletes the SSH user (gpa-node). Refuses to run if OverlayFS is active.
# Usage:
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/gpa-uninstall-all.sh | sudo bash
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/gpa-uninstall-all.sh | sudo bash -s -- --no-backup
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan sebagai root (gunakan sudo)."
  exit 1
fi

NO_BACKUP=0
for arg in "$@"; do
  case "$arg" in
    --no-backup) NO_BACKUP=1 ;;
  esac
done

# 1. OverlayFS Guard
fs="$(findmnt -n -o FSTYPE / 2>/dev/null || awk '$2 == "/" {print $3; exit}' /proc/mounts)"
src="$(findmnt -n -o SOURCE / 2>/dev/null || awk '$2 == "/" {print $1; exit}' /proc/mounts)"
if [ "$fs" = "overlay" ] || [ "$src" = "overlay" ] || [ "$src" = "overlayroot" ]; then
  echo "ERROR: OverlayFS sedang AKTIF ($src / $fs)."
  echo "Matikan overlay dulu lalu reboot:"
  echo "  wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --reboot"
  exit 1
fi

# 2. Backup config + data if requested
BACKUP_FILE="/root/gpa-uninstall-$(date +%Y%m%d-%H%M%S).tar.gz"
if [ "$NO_BACKUP" = 0 ]; then
  TO_SAVE=()
  [ -d /etc/gpa ] && TO_SAVE+=(etc/gpa)
  [ -d /var/lib/gpa ] && TO_SAVE+=(var/lib/gpa)
  if [ "${#TO_SAVE[@]}" -gt 0 ]; then
    echo "==> Membuat backup ke $BACKUP_FILE..."
    tar -czf "$BACKUP_FILE" -C / "${TO_SAVE[@]}" 2>/dev/null || true
  fi
fi

# 3. Stop & remove ALL GPA-V2 + Legacy systemd services
echo "==> Menghentikan dan menghapus layanan systemd GPA..."
SERVICES=(
  gpa-backend
  gpa-maintenance
  gpa-rs485d
  gpa-nano-bridge
  gpa-usb-power
  nano-bridge
  gpa-usb-recover
)
for svc in "${SERVICES[@]}"; do
  systemctl stop "$svc" 2>/dev/null || true
  systemctl disable "$svc" 2>/dev/null || true
  rm -f "/etc/systemd/system/${svc}.service"
done
systemctl daemon-reload 2>/dev/null || true

# 4. Remove GPA-V2 code, config, data, system helpers
echo "==> Menghapus direktori & konfigurasi GPA-V2..."
rm -rf /opt/gpa /etc/gpa /var/lib/gpa /var/log/gpa
rm -f /etc/udev/rules.d/99-gpa-usb-serial.rules
rm -f /etc/modprobe.d/gpa-usbcore.conf
rm -f /usr/local/sbin/gpa-usb-poweron.sh
rm -f /etc/tmpfiles.d/gpa.conf
rm -f /etc/logrotate.d/gpa
rm -f /etc/sudoers.d/gpa
rm -f /etc/systemd/journald.conf.d/gpa.conf

# Remove dedicated gpa system user (NEVER touch gpa-node)
if id -u gpa >/dev/null 2>&1; then
  echo "==> Menghapus user sistem 'gpa'..."
  userdel -r gpa 2>/dev/null || userdel gpa 2>/dev/null || true
fi

# 5. Remove legacy directories under /home/gpa-node (keep SSH user intact)
for dir in /home/gpa-node/GPA-PLATFORM /home/gpa-node/GPA-MASTER /home/gpa-node/GPA; do
  if [ -d "$dir" ]; then
    echo "==> Menghapus direktori legacy: $dir"
    rm -rf "$dir"
  fi
done

udevadm control --reload-rules 2>/dev/null || true

echo ""
echo "=========================================="
echo "  Uninstall penuh GPA selesai (0 sisa)."
[ "$NO_BACKUP" = 0 ] && [ -f "$BACKUP_FILE" ] && echo "  Backup : $BACKUP_FILE"
echo "=========================================="
