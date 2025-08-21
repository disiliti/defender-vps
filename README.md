# defender-vps

![License](https://img.shields.io/github/license/disiliti/defender-vps)
![Stars](https://img.shields.io/github/stars/disiliti/defender-vps?style=social)
![Issues](https://img.shields.io/github/issues/disiliti/defender-vps)
![Last Commit](https://img.shields.io/github/last-commit/disiliti/defender-vps/main)
![Repo Size](https://img.shields.io/github/repo-size/disiliti/defender-vps)

Perlindungan ringan anti-DDoS untuk VPS Debian/Ubuntu berbasis **nftables**, daemon pemantau koneksi, notifikasi & kontrol **Telegram**, preset **Xray (rondosemok)**, **Cloudflare whitelist auto-sync**, serta addon **hardening** (SYNPROXY + Fail2Ban).

---

## ✨ Fitur
- Firewall **nftables** default-deny + ruleset ringan.
- Proteksi flood:
  - limit **laju koneksi baru per-IP** (sliding window),
  - limit **total koneksi per-IP**,
  - limit **per-port** (80/443 dst).
- **Dynamic ban/unban** via nft set (timeout).
- **Telegram bot**: `/status`, `/bans`, `/ban`, `/unban`, `/view`, `/help`.
- **Cloudflare whitelist sync** (timer harian).
- **Profil port Xray (rondosemok)** → `22,81,80,443,8080,2086,8880,8443`.
- **Hardening (opsional)** → SYNPROXY (80/443) + Fail2Ban.
- **Tuning scripts** siap pakai (QUIC on/off).

---

## 🚀 Instalasi

### 1) One-liner installer
```bash
curl -fsSL https://raw.githubusercontent.com/disiliti/defender-vps/main/ddos-guardian/install.sh -o install.sh
sudo bash install.sh
```
> Saat instal, masukkan **Telegram Bot Token** & **Chat ID** bila ingin notifikasi.

### 2) Terapkan preset rondosemok (Xray tunneling)
```bash
curl -fsSL https://raw.githubusercontent.com/disiliti/defender-vps/main/ddos-guardian/addons/rondosemok/install-rondosemok.sh | sudo bash
```
Preset ini otomatis:
- membuka port `22,81,80,443,8080,2086,8880,8443`,
- menutup UDP (QUIC default off),
- sinkron whitelist Cloudflare (timer harian).

### 3) (Opsional) Tambah hardening
```bash
bash ddos-guardian/addons/hardening/install-hardening.sh
```
Menambahkan:
- **SYNPROXY 80/443** (anti-SYN flood di kernel),
- **Fail2Ban** → aksi ban ke nft set (jail default: `sshd`, `nginx-http-auth`).

### 4) (Opsional) Tuning QUIC
```bash
# QUIC/HTTP3 OFF (default/ketat)
sudo ./tuning/tune-quic-off.sh

# QUIC/HTTP3 ON (UDP 443/8443 dibuka + ambang disetel)
sudo ./tuning/tune-quic-on.sh
```

---

## 🔧 Konfigurasi
File utama: `/etc/ddguard/ddguard.conf`

- **Ambang**
  - `NEW_CONN_RATE_LIMIT`, `TOTAL_CONN_LIMIT`, `PORT_RULES`
- **Port**
  - `ALLOW_TCP="22,81,80,443,8080,2086,8880,8443"`
  - `ALLOW_UDP=""` (atau `"443,8443"` bila pakai QUIC)
- **Telegram**
  - `TELEGRAM_TOKEN="..."`
  - `TELEGRAM_CHAT_ID="..."`

Whitelist:
- IP: `/etc/ddguard/ignore.ip`
- Host: `/etc/ddguard/ignore.host`

Restart setelah ubah:
```bash
sudo systemctl restart ddguard
```

---

## 📊 Cek layanan
```bash
# Mitigasi utama
systemctl status ddguard
journalctl -u ddguard -n 100 --no-pager

# Bot Telegram
systemctl status ddguard-bot

# Cloudflare whitelist timer
systemctl status cloudflare-sync.timer

# Fail2Ban (jika diaktifkan)
systemctl status fail2ban
fail2ban-client status
```

---

## 🤖 Perintah penting
### CLI
```bash
ddos-guardian.sh view
ddos-guardian.sh ban 1.2.3.4 1800
ddos-guardian.sh unban 1.2.3.4
```

### Telegram Bot
- `/status` → info server (uptime, load, jumlah ban)
- `/bans` → daftar IP terblokir
- `/ban <ip> [detik]`
- `/unban <ip>`
- `/view` → top talkers & statistik
- `/help` → daftar perintah

---

## 📷 Contoh Bot Telegram
![status](https://raw.githubusercontent.com/disiliti/defender-vps/main/.github/screenshots/status.png)
![bans](https://raw.githubusercontent.com/disiliti/defender-vps/main/.github/screenshots/bans.png)

> Ganti placeholder PNG di `.github/screenshots/` dengan screenshot asli Anda.

---

## ⚡ Tips
- Uji dulu dengan **dry-run**:
  ```bash
  ddos-guardian.sh test
  ```
- Whitelist IP admin:
  ```bash
  echo "YOUR.IP.ADDR" | sudo tee -a /etc/ddguard/ignore.ip
  sudo systemctl restart ddguard
  ```
- Rollback cepat (debug):
  ```bash
  sudo systemctl stop ddguard
  nft flush ruleset
  ```

---

## 📜 Lisensi
MIT — lihat `LICENSE`.

### Struktur Repo (ringkas)
```
ddos-guardian/                # core + installer
  addons/
    rondosemok/               # preset Xray
    hardening/                # SYNPROXY + Fail2Ban
tuning/
  tune-quic-off.sh
  tune-quic-on.sh
.github/screenshots/
  status.png
  bans.png
README.md
LICENSE
```
