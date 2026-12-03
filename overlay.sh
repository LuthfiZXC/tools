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

# ------------------------------------------------------------------ ANSI Colors
if [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_CYAN=$'\033[36m'
  C_BCYAN=$'\033[1;36m'
  C_GREEN=$'\033[32m'
  C_BGREEN=$'\033[1;32m'
  C_YELLOW=$'\033[33m'
  C_BYELLOW=$'\033[1;33m'
  C_RED=$'\033[31m'
  C_BRED=$'\033[1;31m'
  C_WHITE=$'\033[1;37m'
  C_BG_GREEN=$'\033[42;30;1m'
  C_BG_YELLOW=$'\033[43;30;1m'
  C_BG_RED=$'\033[41;37;1m'
else
  C_RESET="" C_BOLD="" C_DIM="" C_CYAN="" C_BCYAN="" C_GREEN="" C_BGREEN=""
  C_YELLOW="" C_BYELLOW="" C_RED="" C_BRED="" C_WHITE=""
  C_BG_GREEN="" C_BG_YELLOW="" C_BG_RED=""
fi

# ------------------------------------------------------------------ Stable Box Engine
BOX_W=62

repeat_char() {
  local ch="$1" n="$2" out=""
  while [ "$n" -gt 0 ]; do
    out+="$ch"
    n=$((n - 1))
  done
  printf '%s' "$out"
}

strip_ansi() {
  printf '%s' "$1" | sed -E $'s/\033\\[[0-9;]*[a-zA-Z]//g'
}

box_top() {
  printf '%s+%s+%s\n' "$C_BCYAN" "$(repeat_char '-' "$BOX_W")" "$C_RESET"
}

box_sep() {
  printf '%s+%s+%s\n' "$C_BCYAN" "$(repeat_char '-' "$BOX_W")" "$C_RESET"
}

box_bot() {
  printf '%s+%s+%s\n' "$C_BCYAN" "$(repeat_char '-' "$BOX_W")" "$C_RESET"
}

# Prints a single line inside | ... | with exact right-border alignment
# regardless of ANSI escape sequences. Uses strictly 1-cell ASCII characters.
box_row() {
  local content="$1"
  local plain vis_len pad
  plain="$(strip_ansi "$content")"
  vis_len="${#plain}"
  local max_inner=$((BOX_W - 2))
  if [ "$vis_len" -gt "$max_inner" ]; then
    content="${plain:0:$((max_inner - 3))}..."
    vis_len="$max_inner"
  fi
  pad=$((max_inner - vis_len))
  printf '%s|%s %s%*s %s|%s\n' "$C_BCYAN" "$C_RESET" "$content" "$pad" "" "$C_BCYAN" "$C_RESET"
}

box_kv() {
  local key="$1" val="$2"
  local kfmt
  kfmt="$(printf '%-18s' "$key")"
  box_row "${C_DIM}${kfmt}${C_RESET}: ${val}"
}

ok()   { printf '%s[OK]%s %s\n' "$C_BGREEN" "$C_RESET" "$*"; }
warn() { printf '%s[!]%s  %s\n' "$C_BYELLOW" "$C_RESET" "$*"; }
err()  { printf '%s[X]%s  %s\n' "$C_BRED" "$C_RESET" "$*"; }
info() { printf '%s[>]%s  %s\n' "$C_BCYAN" "$C_RESET" "$*"; }

# ------------------------------------------------------------------ Helpers
need_root() {
  if [ "$(id -u)" -ne 0 ]; then
    err "${C_BRED}Aksi ini butuh akses root.${C_RESET} Jalankan dengan ${C_WHITE}sudo bash${C_RESET}."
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

fmt_state() {
  case "$1" in
    enabled|yes|tmpfs|device*) printf '%s%s%s' "$C_BYELLOW" "$1" "$C_RESET" ;;
    disabled|no|kosong/nonaktif) printf '%s%s%s' "$C_GREEN" "$1" "$C_RESET" ;;
    *) printf '%s%s%s' "$C_DIM" "$1" "$C_RESET" ;;
  esac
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
  [ -f /etc/systemd/journald.conf.d/gpa.conf ] && j_vol="yes"

  echo ""
  box_top
  box_row "${C_WHITE}GPA FIELD TOOL${C_RESET} ${C_DIM}- OverlayFS & Maintenance Manager${C_RESET}"
  box_sep
  box_kv "Device" "${C_WHITE}${model}${C_RESET}"
  box_kv "Host / IP" "${C_CYAN}$(hostname)${C_RESET} ${C_DIM}(${ip:-no-ip})${C_RESET}"
  box_sep

  if is_overlay_active; then
    box_kv "Status OverlayFS" "${C_BG_YELLOW} AKTIF (Read-Only Overlay) ${C_RESET}"
    box_row "${C_YELLOW}[!] Perubahan sistem akan hilang setelah reboot.${C_RESET}"
  elif [ -n "$or_val" ] || [ "$rpi_ov" = "enabled" ]; then
    box_kv "Status OverlayFS" "${C_BG_YELLOW} SIAP AKTIF (Menunggu Reboot) ${C_RESET}"
    box_row "${C_YELLOW}[!] Konfigurasi overlay terpasang, aktif setelah reboot.${C_RESET}"
  else
    box_kv "Status OverlayFS" "${C_BG_GREEN} NONAKTIF (RootFS Normal RW) ${C_RESET}"
    box_row "${C_GREEN}[OK] RootFS normal RW (aman untuk install / uninstall).${C_RESET}"
  fi

  box_sep
  box_kv "Root mount (/)" "${C_WHITE}${src:-unknown}${C_RESET} ${C_DIM}(${fs:-unknown})${C_RESET}"
  box_kv "overlayroot.conf" "$(fmt_state "${or_val:-kosong/nonaktif}")"
  box_kv "raspi-config ovl" "$(fmt_state "$rpi_ov")"
  box_kv "raspi-config bro" "$(fmt_state "$rpi_bro")"
  box_kv "Journald volatile" "$(fmt_state "$j_vol")"
  box_bot
}

show_menu() {
  echo ""
  box_top
  box_row "${C_WHITE}MENU AKSI${C_RESET}"
  box_sep
  box_row "${C_BYELLOW}[1]${C_RESET} Matikan OverlayFS   ${C_DIM}(Disable overlayroot/raspi + Reboot)${C_RESET}"
  box_row "${C_BGREEN}[2]${C_RESET} Aktifkan OverlayFS  ${C_DIM}(Mode produksi tahan mati listrik)${C_RESET}"
  box_row "${C_BRED}[3]${C_RESET} Uninstall Penuh GPA ${C_DIM}(V2 + Legacy, backup otomatis)${C_RESET}"
  box_row "${C_BCYAN}[4]${C_RESET} Cek Ulang Status    ${C_DIM}(Refresh informasi OverlayFS)${C_RESET}"
  box_row "${C_DIM}[0] Keluar${C_RESET}"
  box_bot
}

pause_tty() {
  if [ -r /dev/tty ]; then
    echo ""
    printf '%sTekan [Enter] untuk kembali ke menu...%s' "$C_DIM" "$C_RESET"
    read -r _ </dev/tty || true
  fi
}

ask_reboot() {
  local mode="${1:-prompt}"
  if [ "$mode" = "yes" ]; then
    info "Melakukan reboot sekarang..."
    reboot
  elif [ "$mode" = "no" ]; then
    warn "Reboot dilewati (--no-reboot). Jalankan ${C_WHITE}sudo reboot${C_RESET} agar perubahan aktif."
    return 0
  fi
  local ans=""
  if [ -r /dev/tty ]; then
    printf '%s[?] Reboot Raspberry Pi sekarang agar perubahan aktif? [Y/n]: %s' "$C_BYELLOW" "$C_RESET"
    read -r ans </dev/tty || true
  fi
  if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
    info "Melakukan reboot..."
    reboot
  else
    warn "Reboot ditunda. Jalankan ${C_WHITE}sudo reboot${C_RESET} secara manual."
  fi
}

do_disable_overlay() {
  need_root
  local reboot_mode="${1:-prompt}"
  local changed=0

  echo ""
  if is_overlay_active && command -v overlayroot-chroot >/dev/null 2>&1; then
    info "Menonaktifkan ${C_WHITE}overlayroot${C_RESET} via ${C_CYAN}overlayroot-chroot${C_RESET}..."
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
      info "Menonaktifkan ${C_WHITE}/etc/overlayroot.conf${C_RESET}..."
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
      info "Menonaktifkan OverlayFS via ${C_CYAN}raspi-config${C_RESET}..."
      raspi-config nonint do_overlayfs 1 || true
      changed=1
    fi
    if [ "$(raspi_bootro_conf)" = "enabled" ]; then
      info "Menonaktifkan boot read-only via ${C_CYAN}raspi-config${C_RESET}..."
      raspi-config nonint do_bootro 1 || true
      changed=1
    fi
  fi

  if [ "$changed" = 0 ] && ! is_overlay_active; then
    ok "OverlayFS sudah ${C_BGREEN}NONAKTIF${C_RESET} (rootfs normal RW). Tidak perlu reboot."
    return 0
  fi

  ok "OverlayFS berhasil dinonaktifkan pada konfigurasi boot."
  ask_reboot "$reboot_mode"
}

do_enable_overlay() {
  need_root
  local reboot_mode="${1:-prompt}"

  echo ""
  if is_overlay_active; then
    warn "OverlayFS saat ini sudah ${C_BYELLOW}AKTIF${C_RESET}."
    return 0
  fi

  info "Memasang paket ${C_WHITE}overlayroot${C_RESET}..."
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

  ok "OverlayFS siap aktif setelah reboot."
  ask_reboot "$reboot_mode"
}

do_uninstall_gpa() {
  need_root
  local no_backup="${1:-0}"

  echo ""
  if is_overlay_active; then
    err "${C_BG_RED} DITOLAK ${C_RESET} ${C_BRED}OverlayFS masih AKTIF!${C_RESET}"
    warn "Pilih menu ${C_WHITE}[1] Matikan OverlayFS${C_RESET} lalu reboot terlebih dahulu."
    return 1
  fi

  local backup_file="/root/gpa-uninstall-$(date +%Y%m%d-%H%M%S).tar.gz"
  if [ "$no_backup" = 0 ]; then
    local to_save=()
    [ -d /etc/gpa ] && to_save+=(etc/gpa)
    [ -d /var/lib/gpa ] && to_save+=(var/lib/gpa)
    if [ "${#to_save[@]}" -gt 0 ]; then
      info "Membuat backup ke ${C_CYAN}$backup_file${C_RESET}..."
      tar -czf "$backup_file" -C / "${to_save[@]}" 2>/dev/null || true
    fi
  fi

  info "Menghentikan & menghapus layanan GPA-V2 dan legacy..."
  for svc in gpa-backend gpa-maintenance gpa-rs485d gpa-nano-bridge gpa-usb-power nano-bridge gpa-usb-recover; do
    systemctl stop "$svc" 2>/dev/null || true
    systemctl disable "$svc" 2>/dev/null || true
    rm -f "/etc/systemd/system/${svc}.service"
  done
  systemctl daemon-reload 2>/dev/null || true

  info "Menghapus file, config, & data GPA..."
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
  ok "${C_BGREEN}Uninstall penuh GPA selesai (0 sisa, user SSH gpa-node tetap aman).${C_RESET}"
  [ "$no_backup" = 0 ] && [ -f "$backup_file" ] && info "Backup tersimpan di: ${C_CYAN}$backup_file${C_RESET}"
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

if [ -n "$ACTION" ]; then
  show_overlay_status
  case "$ACTION" in
    status) exit 0 ;;
    disable) do_disable_overlay "$REBOOT_MODE"; exit 0 ;;
    enable) do_enable_overlay "$REBOOT_MODE"; exit 0 ;;
    uninstall) do_uninstall_gpa "$NO_BACKUP"; exit 0 ;;
  esac
fi

# Menu Interaktif (membaca dari /dev/tty agar jalan saat di-pipe via wget/curl)
if [ ! -r /dev/tty ]; then
  show_overlay_status
  warn "Mode non-interaktif terdeteksi. Gunakan flag: ${C_WHITE}--status | --disable | --enable | --uninstall${C_RESET}"
  exit 0
fi

while true; do
  [ -t 1 ] && clear || true
  show_overlay_status
  show_menu
  echo ""
  printf '%s> Pilih menu [0-4]: %s' "$C_BCYAN" "$C_RESET"
  read -r choice </dev/tty || exit 0
  case "$choice" in
    1) do_disable_overlay "prompt"; pause_tty ;;
    2) do_enable_overlay "prompt"; pause_tty ;;
    3) do_uninstall_gpa 0 || true; pause_tty ;;
    4) ;;
    0) echo ""; ok "Selesai."; exit 0 ;;
    *) err "Pilihan tidak dikenal: ${choice}"; pause_tty ;;
  esac
done
