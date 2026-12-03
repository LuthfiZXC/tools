#!/usr/bin/env bash
# GPA Field Tool — Auto-Cek OverlayFS + Menu Interaktif (Enable / Disable / Uninstall GPA)
# Aman dijalankan langsung via pipe:
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | sudo bash
#
# Mode non-interaktif (opsional):
#   ... | sudo bash -s -- --status
#   ... | sudo bash -s -- --disable [--reboot|--no-reboot]
#   ... | sudo bash -s -- --enable  [--reboot|--no-reboot]
#   ... | sudo bash -s -- --uninstall [--no-backup]
set -euo pipefail

# ------------------------------------------------------------------ Helpers
need_root() {
  if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Aksi ini butuh akses root. Jalankan dengan 'sudo bash'."
    exit 1
  fi
}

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

show_overlay_status() {
  local model="Raspberry Pi"
  [ -r /proc/device-tree/model ] && model="$(tr -d '\0' </proc/device-tree/model)"
  local ip fs src or_val rpi_ov rpi_bro j_vol
  ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  fs="$(root_fstype)"
  src="$(root_source)"
  or_val="$(overlayroot_conf_val /etc/overlayroot.conf)"
  rpi_ov="$(raspi_overlay_conf)"
  rpi_bro="$(raspi_bootro_conf)"
  j_vol="no"
  [ -f /etc/systemd/journald.conf.d/gpa.conf ] && j_vol="yes (/etc/systemd/journald.conf.d/gpa.conf)"

  echo ""
  echo "=============================================="
  echo "  GPA Field Tool — Status OverlayFS"
  echo "  Device   : $model"
  echo "  Hostname : $(hostname) | IP: ${ip:-none}"
  echo "=============================================="
  printf "  Root mount (/)       : %s (%s)\n" "${src:-unknown}" "${fs:-unknown}"
  if is_overlay_active; then
    echo "  Status OverlayFS     : AKTIF (Read-Only Overlay)"
  else
    echo "  Status OverlayFS     : NONAKTIF (RootFS Normal RW)"
  fi
  printf "  /etc/overlayroot.conf: %s\n" "${or_val:-kosong/nonaktif}"
  printf "  raspi-config overlay : %s\n" "$rpi_ov"
  printf "  raspi-config boot-ro : %s\n" "$rpi_bro"
  printf "  Journald volatile    : %s\n" "$j_vol"
  echo "=============================================="
}

ask_reboot() {
  local mode="${1:-prompt}"
  if [ "$mode" = "yes" ]; then
    echo "==> Melakukan reboot sekarang..."
    reboot
  elif [ "$mode" = "no" ]; then
    echo "==> Reboot dilewati (--no-reboot). Jalankan 'sudo reboot' agar perubahan aktif."
    return 0
  fi
  local ans=""
  if [ -r /dev/tty ]; then
    read -r -p "Reboot Raspberry Pi sekarang agar perubahan aktif? [Y/n] " ans </dev/tty || true
  fi
  if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
    echo "==> Melakukan reboot..."
    reboot
  else
    echo "==> Reboot ditunda. Jalankan 'sudo reboot' secara manual."
  fi
}

do_disable_overlay() {
  need_root
  local reboot_mode="${1:-prompt}"
  local changed=0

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
    local cur_val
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
    return 0
  fi

  echo "==> OverlayFS berhasil dinonaktifkan pada konfigurasi boot."
  ask_reboot "$reboot_mode"
}

do_enable_overlay() {
  need_root
  local reboot_mode="${1:-prompt}"

  if is_overlay_active; then
    echo "==> OverlayFS saat ini sudah AKTIF."
    return 0
  fi

  echo "==> Memasang overlayroot..."
  apt-get update -qq >/dev/null 2>&1 || true
  apt-get install -y -qq overlayroot >/dev/null 2>&1 || true

  cat > /etc/overlayroot.conf <<'EOF'
overlayroot="tmpfs"
overlayroot_cfgdisk="disabled"
EOF

  mkdir -p /var/lib/gpa /etc/gpa /etc/systemd/journald.conf.d
  cat > /etc/systemd/journald.conf.d/gpa.conf <<'EOF'
[Journal]
Storage=volatile
EOF

  sed -i 's/\(defaults\)/\1,noatime/' /etc/fstab 2>/dev/null || true
  sed -i 's/^#RuntimeWatchdogSec=.*/RuntimeWatchdogSec=10/' /etc/systemd/system.conf 2>/dev/null \
    || echo "RuntimeWatchdogSec=10" >> /etc/systemd/system.conf

  echo "==> OverlayFS siap aktif setelah reboot."
  ask_reboot "$reboot_mode"
}

do_uninstall_gpa() {
  need_root
  local no_backup="${1:-0}"

  if is_overlay_active; then
    echo ""
    echo "ERROR: OverlayFS masih AKTIF! Uninstall akan hilang setelah reboot."
    echo "Pilih menu [1] Matikan OverlayFS lalu reboot terlebih dahulu."
    return 1
  fi

  local backup_file="/root/gpa-uninstall-$(date +%Y%m%d-%H%M%S).tar.gz"
  if [ "$no_backup" = 0 ]; then
    local to_save=()
    [ -d /etc/gpa ] && to_save+=(etc/gpa)
    [ -d /var/lib/gpa ] && to_save+=(var/lib/gpa)
    if [ "${#to_save[@]}" -gt 0 ]; then
      echo "==> Membuat backup ke $backup_file..."
      tar -czf "$backup_file" -C / "${to_save[@]}" 2>/dev/null || true
    fi
  fi

  echo "==> Menghentikan & menghapus semua layanan GPA-V2 dan legacy..."
  for svc in gpa-backend gpa-maintenance gpa-rs485d gpa-nano-bridge gpa-usb-power nano-bridge gpa-usb-recover; do
    systemctl stop "$svc" 2>/dev/null || true
    systemctl disable "$svc" 2>/dev/null || true
    rm -f "/etc/systemd/system/${svc}.service"
  done
  systemctl daemon-reload 2>/dev/null || true

  echo "==> Menghapus file, config, & data GPA..."
  rm -rf /opt/gpa /etc/gpa /var/lib/gpa /var/log/gpa
  rm -f /etc/udev/rules.d/99-gpa-usb-serial.rules
  rm -f /etc/modprobe.d/gpa-usbcore.conf
  rm -f /usr/local/sbin/gpa-usb-poweron.sh
  rm -f /etc/tmpfiles.d/gpa.conf
  rm -f /etc/logrotate.d/gpa
  rm -f /etc/sudoers.d/gpa
  rm -f /etc/systemd/journald.conf.d/gpa.conf

  if id -u gpa >/dev/null 2>&1; then
    userdel -r gpa 2>/dev/null || userdel gpa 2>/dev/null || true
  fi

  for dir in /home/gpa-node/GPA-PLATFORM /home/gpa-node/GPA-MASTER /home/gpa-node/GPA; do
    [ -d "$dir" ] && rm -rf "$dir"
  done

  udevadm control --reload-rules 2>/dev/null || true

  echo ""
  echo "==> Uninstall penuh GPA selesai (0 sisa, user SSH gpa-node tetap aman)."
  [ "$no_backup" = 0 ] && [ -f "$backup_file" ] && echo "    Backup: $backup_file"
}

# ------------------------------------------------------------------ Args / Menu
ACTION=""
REBOOT_MODE="prompt"
NO_BACKUP=0
for arg in "$@"; do
  case "$arg" in
    --status) ACTION="status" ;;
    --disable) ACTION="disable" ;;
    --enable) ACTION="enable" ;;
    --uninstall) ACTION="uninstall" ;;
    --reboot|-r) REBOOT_MODE="yes" ;;
    --no-reboot) REBOOT_MODE="no" ;;
    --no-backup) NO_BACKUP=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
  esac
done

# Otomatis cek & tampilkan status OverlayFS saat dijalankan
show_overlay_status

if [ -n "$ACTION" ]; then
  case "$ACTION" in
    status) exit 0 ;;
    disable) do_disable_overlay "$REBOOT_MODE"; exit 0 ;;
    enable) do_enable_overlay "$REBOOT_MODE"; exit 0 ;;
    uninstall) do_uninstall_gpa "$NO_BACKUP"; exit 0 ;;
  esac
fi

# Menu Interaktif (membaca dari /dev/tty agar jalan saat di-pipe via wget/curl)
if [ ! -r /dev/tty ]; then
  echo "Mode non-interaktif terdeteksi. Gunakan flag: --status | --disable | --enable | --uninstall"
  exit 0
fi

while true; do
  echo ""
  echo "Pilih aksi:"
  echo "  1) Matikan OverlayFS (Disable + Reboot)"
  echo "  2) Aktifkan OverlayFS (Enable + Reboot)"
  echo "  3) Uninstall Penuh GPA-V2 & Legacy (dengan backup)"
  echo "  4) Cek Ulang Status OverlayFS"
  echo "  0) Keluar"
  echo "----------------------------------------------"
  read -r -p "Pilihan [0-4]: " choice </dev/tty || exit 0
  case "$choice" in
    1) do_disable_overlay "prompt" ;;
    2) do_enable_overlay "prompt" ;;
    3) do_uninstall_gpa 0 ;;
    4) show_overlay_status ;;
    0) echo "Selesai."; exit 0 ;;
    *) echo "Pilihan tidak dikenal." ;;
  esac
done
