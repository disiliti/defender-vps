# ddos-guardian

Perlindungan ringan anti-DDoS untuk Debian/Ubuntu berbasis **nftables** dengan daemon pemantau koneksi dan bot **Telegram** untuk notifikasi & kontrol dasar.

## Fitur
- Baseline **nftables** (default-deny) + hardening **sysctl**.
- Auto-ban IP via **nftables set** dengan **timeout** (sangat cepat & ringan).
- Deteksi **laju koneksi baru per-IP** (sliding window) dan **total koneksi** per-IP.
- Batas per **port** (mis. 80/443) + whitelist IP/host.
- Notifikasi Telegram saat ada ban/serangan + perintah bot: `/status`, `/bans`, `/ban`, `/unban`, `/view`, `/help`.
- Service **systemd**: `ddguard` (mitigasi) & `ddguard-bot` (bot Telegram).


> **Profil port (sesuai `disiliti/rondosemok`)**  
> TCP dibuka: `22,81,80,443,8080,2086,8880,8443`  
> UDP default **ditutup** (QUIC/HTTP3 nonaktif). Jika Anda memakai QUIC, set `ALLOW_UDP="443,8443"` di `/etc/ddguard/ddguard.conf` lalu `systemctl restart ddguard`.


## Instalasi (One-Installer)
> Jalankan sebagai **root** di Debian/Ubuntu 20.04+
```bash
curl -fsSL https://raw.githubusercontent.com/disiliti/defender-vps/main/install.sh -o install.sh
bash install.sh
```
Selama instalasi, Anda akan diminta memasukkan **Telegram Bot Token** & **Chat ID** (opsional). Jika diisi, notifikasi & bot segera aktif.

### Alternatif lokal (tanpa curl)
```bash
# clone repo ini atau download ZIP lalu:
cd ddos-guardian
bash install.sh
```

## Konfigurasi
- File konfigurasi utama: `/etc/ddguard/ddguard.conf`
- Whitelist IP: `/etc/ddguard/ignore.ip`
- Whitelist host: `/etc/ddguard/ignore.host`

Contoh override di `ddguard.conf`:
```bash
NEW_CONN_RATE_LIMIT=300
TOTAL_CONN_LIMIT=1200
PORT_RULES="80:600,443:600"
BAN_SECONDS=1200
ALLOW_TCP="22,80,443"
ALLOW_UDP=""
TELEGRAM_TOKEN="123456:ABC..."
TELEGRAM_CHAT_ID="123456789"
```

## Menjalankan
```bash
# Mitigasi
systemctl enable --now ddguard
systemctl status ddguard

# Bot Telegram
systemctl enable --now ddguard-bot
systemctl status ddguard-bot
```

## Perintah CLI
```bash
ddos-guardian.sh {install|start|stop|status|test|ban|unban|view}
# Contoh:
ddos-guardian.sh view
ddos-guardian.sh ban 1.2.3.4 1800
ddos-guardian.sh unban 1.2.3.4
```

## Perintah Telegram
- `/help` — bantuan dan daftar perintah.
- `/status` — status layanan, load, total banned IP.
- `/bans` — daftar IP yang sedang diblokir (dipotong 50 baris).
- `/ban <ip> [detik]` — memblokir IP manual (default detik = 900).
- `/unban <ip>` — membuka blokir IP.
- `/view` — ringkasan **top talkers** (IP terbanyak koneksi) dan statistik snapshot.

> Bot hanya akan merespons **chat id** yang diizinkan (konfigurasi `TELEGRAM_CHAT_ID`).

## Lisensi
MIT — lihat berkas [LICENSE](LICENSE).


## Contoh Bot Telegram

![status](https://raw.githubusercontent.com/disiliti/defender-vps/main/.github/screenshots/status.png)
![bans](https://raw.githubusercontent.com/disiliti/defender-vps/main/.github/screenshots/bans.png)

Bot Telegram mendukung perintah:
- `/status` — cek status server (load, uptime, jumlah ban)
- `/bans` — lihat IP yang terblokir
- `/ban <ip> [detik]` — ban manual
- `/unban <ip>` — unban manual
- `/view` — top talkers & statistik
- `/help` — daftar perintah

