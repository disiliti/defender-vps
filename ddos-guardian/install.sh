#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root"; exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y nftables iproute2 conntrack net-tools grepcidr python3 python3-venv curl jq

install -d -m 0755 /etc/ddguard /var/lib/ddguard /usr/local/sbin
touch /var/log/ddguard.log; chmod 0640 /var/log/ddguard.log

# Copy scripts
install -m 0755 "$REPO_DIR/ddos-guardian.sh" /usr/local/sbin/ddos-guardian.sh
install -m 0644 "$REPO_DIR/systemd/ddguard.service" /etc/systemd/system/ddguard.service
install -m 0644 "$REPO_DIR/systemd/ddguard-bot.service" /etc/systemd/system/ddguard-bot.service
install -m 0644 "$REPO_DIR/LICENSE" /usr/share/doc/ddguard.LICENSE || true

# Config skeleton
CONF_FILE="/etc/ddguard/ddguard.conf"
IGNORE_IP="/etc/ddguard/ignore.ip"
IGNORE_HOST="/etc/ddguard/ignore.host"
[ -f "$CONF_FILE" ] || cat >"$CONF_FILE" <<'EOF'
# ddguard.conf — override variable di sini (opsional)
# DAEMON_FREQ=2
# WINDOW_SEC=10
# NEW_CONN_RATE_LIMIT=200
# TOTAL_CONN_LIMIT=800
# PORT_RULES="80:400,443:400"
# BAN_SECONDS=900
# ALLOW_TCP="22,80,443"
# ALLOW_UDP=""
# ENABLE_BASELINE=yes
# TELEGRAM_TOKEN=""
# TELEGRAM_CHAT_ID=""
EOF
touch "$IGNORE_IP" "$IGNORE_HOST"

# Prompt Telegram
read -rp "Telegram Bot Token (opsional, kosongkan jika tidak pakai): " TG_TOKEN || true
read -rp "Telegram Chat ID (opsional): " TG_CHAT || true

if [ -n "${TG_TOKEN:-}" ]; then
  sed -i 's|^#\?\s*TELEGRAM_TOKEN=.*$||' "$CONF_FILE"
  echo "TELEGRAM_TOKEN=\"$TG_TOKEN\"" >> "$CONF_FILE"
fi
if [ -n "${TG_CHAT:-}" ]; then
  sed -i 's|^#\?\s*TELEGRAM_CHAT_ID=.*$||' "$CONF_FILE"
  echo "TELEGRAM_CHAT_ID=\"$TG_CHAT\"" >> "$CONF_FILE"
fi

# Initialize baseline rules & sysctl via ddos-guardian
/usr/local/sbin/ddos-guardian.sh install || true

# Bot virtualenv (optional, but we can run plain python3)
# Copy bot
install -m 0755 "$REPO_DIR/bot/bot.py" /usr/local/sbin/ddguard-bot.py

systemctl daemon-reload
systemctl enable --now ddguard
if [ -n "${TG_TOKEN:-}" ] && [ -n "${TG_CHAT:-}" ]; then
  systemctl enable --now ddguard-bot || true
fi

echo "Done. Edit /etc/ddguard/ddguard.conf bila perlu."
