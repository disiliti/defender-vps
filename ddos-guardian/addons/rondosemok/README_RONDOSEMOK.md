# Preset: rondosemok (Xray tunneling)

Preset ini menyetel `ddos-guardian` agar kompatibel dengan skrip Xray di repo *rondosemok*:
- Membuka port TCP: 22,80,443,8080,2082,2086,8880,2083,8443
- (Opsional) UDP 443 untuk QUIC/HTTP3
- Menambah limit per-port yang sesuai trafik HTTP/HTTPS
- Menyiapkan **whitelist Cloudflare** (sinkron otomatis harian)

## Cara pakai (setelah unzip repo)
```bash
cd ddos-guardian/addons/rondosemok
sudo bash install-rondosemok.sh
```

Selama base installer berjalan, Anda akan diminta (opsional) **Telegram bot token** dan **chat id** untuk notifikasi/kontrol bot.

## Periksa
```bash
sudo systemctl status ddguard
sudo systemctl status cloudflare-sync.timer
sudo journalctl -u ddguard --no-pager | tail -n 50
```

## Catatan
- Isi `ALLOW_UDP="443"` hanya jika Anda memang melayani QUIC/HTTP3 pada Xray.
- Daftar IP Cloudflare akan otomatis dibarui setiap hari via systemd timer.
