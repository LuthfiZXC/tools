# GPA Field Tools

Kumpulan script **standalone** untuk maintenance Raspberry Pi 4B / 5 di lapangan tanpa perlu `git clone` repo utama. Cukup jalankan 1 baris `wget`.

---

## Menu Utama (Auto-Cek OverlayFS + Enable / Disable / Uninstall)
Saat dijalankan, script ini **otomatis mengecek status OverlayFS** lalu menampilkan menu interaktif untuk **Disable OverlayFS**, **Enable OverlayFS**, atau **Uninstall Penuh GPA**:

```bash
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | sudo bash
```

### Mode Langsung Tanpa Menu (Opsional)
```bash
# Cek status saja
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | bash -s -- --status

# Matikan OverlayFS & langsung reboot
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | sudo bash -s -- --disable --reboot

# Aktifkan OverlayFS & langsung reboot
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | sudo bash -s -- --enable --reboot

# Uninstall penuh GPA-V2 + sisa legacy lama (aman, user SSH gpa-node tidak dihapus)
wget -qO- https://raw.githubusercontent.com/LuthfiZXC/tools/main/overlay.sh | sudo bash -s -- --uninstall
```

---

## Script Terpisah (Jika Ingin Panggil Satu Per Satu)
- `overlay-status.sh` — Cek status OverlayFS saja
- `overlay-disable.sh` — Matikan OverlayFS saja (`--reboot` / `--no-reboot`)
- `overlay-enable.sh` — Aktifkan OverlayFS saja
- `gpa-uninstall-all.sh` — Uninstall penuh GPA-V2 + legacy lama (`--no-backup` opsional)
