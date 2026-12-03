# GPA Field Tools

Kumpulan script **standalone** untuk maintenance Raspberry Pi 4B / 5 di lapangan tanpa perlu `git clone` repo utama dulu. Cukup jalankan langsung lewat `wget` atau `curl`.

---

## 1. Cek Status OverlayFS (Read-Only RootFS)
```bash
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-status.sh | bash
```

## 2. Matikan OverlayFS (Otomatis `overlayroot` & `raspi-config`)
```bash
# Dengan konfirmasi reboot:
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash

# Langsung reboot otomatis:
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --reboot

# Tanpa reboot dulu:
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --no-reboot
```

## 3. Aktifkan OverlayFS (Mode Produksi Tahan Mati Listrik)
```bash
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-enable.sh | sudo bash
```

## 4. Uninstall Penuh GPA-V2 & Legacy Lama
Menghapus seluruh service, `/opt/gpa`, `/etc/gpa`, `/var/lib/gpa`, udev, sudoers, user sistem `gpa`, serta folder legacy `/home/gpa-node/GPA-*` (**aman — tidak pernah menghapus user SSH `gpa-node`**). Otomatis menolak jalan jika OverlayFS masih aktif.
```bash
# Dengan backup otomatis data & config ke /root/gpa-uninstall-*.tar.gz:
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/gpa-uninstall-all.sh | sudo bash

# Hapus total tanpa backup:
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/gpa-uninstall-all.sh | sudo bash -s -- --no-backup
```

---

## Alur Cepat Migrasi Site Lawas (Copy-Paste)
```bash
# 1. Matikan overlay & reboot (jika aktif)
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-disable.sh | sudo bash -s -- --reboot

# --- Setelah Pi hidup kembali ---
# 2. Pastikan overlay sudah NONAKTIF
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay-status.sh | bash

# 3. Uninstall penuh versi lama
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/gpa-uninstall-all.sh | sudo bash

# 4. Install GPA-V2 terbaru
git clone -b dev/audit-hardening-redesign https://github.com/LuthfiZXC/GPA-V2.git ~/GPA-V2
cd ~/GPA-V2 && sudo ./gpa.sh install
```
