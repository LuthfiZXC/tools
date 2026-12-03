#!/usr/bin/env bash
# Standalone OverlayFS Enabler (Production Power-Cut Protection for RPi 4B / 5)
# Usage:
#   wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-enable.sh | sudo bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan sebagai root (gunakan sudo)."
  exit 1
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

echo "==> OverlayFS akan AKTIF setelah reboot. Jalankan 'sudo reboot'."
