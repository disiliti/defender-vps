#!/usr/bin/env bash
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run as root"; exit 1; }

echo "[+] Enabling SYNPROXY (80/443) and installing Fail2Ban with nft integration"

# Ensure ddguard installed baseline first
command -v ddos-guardian.sh >/dev/null 2>&1 || { echo "ddos-guardian not found; run install.sh first."; exit 1; }

CONF="/etc/ddguard/ddguard.conf"
touch "$CONF"
# enable SYNPROXY
if grep -q '^ENABLE_SYNPROXY=' "$CONF"; then
  sed -i 's/^ENABLE_SYNPROXY=.*/ENABLE_SYNPROXY=yes/' "$CONF"
else
  echo 'ENABLE_SYNPROXY=yes' >> "$CONF"
fi

# restart baseline to apply SYNPROXY
ddos-guardian.sh install || true
systemctl restart nftables || true
systemctl restart ddguard || true

# --- Fail2Ban setup with ddguard-nft action ---
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y fail2ban

# action to ban via ddguard nft set
install -d -m 0755 /etc/fail2ban/action.d
cat >/etc/fail2ban/action.d/ddguard-nft.conf <<'EOF'
[Definition]
actionstart =
actionstop =
actioncheck = nft list set inet ddguard block_v4 >/dev/null 2>&1
actionban = nft add element inet ddguard block_v4 { <ip> timeout 900s }
             /usr/bin/test -n "<ip6>" && nft add element inet ddguard block_v6 { <ip6> timeout 900s } || true
actionunban = nft delete element inet ddguard block_v4 { <ip> } 2>/dev/null || true
              /usr/bin/test -n "<ip6>" && nft delete element inet ddguard block_v6 { <ip6> } 2>/dev/null || true
EOF

# basic jails: sshd and nginx-http-auth (adjust paths if needed)
cat >/etc/fail2ban/jail.d/ddguard.local <<'EOF'
[DEFAULT]
banaction = ddguard-nft
backend = systemd
# override bantime if you like; ddguard-nft default uses 900s in action
# bantime = 900
findtime = 600
maxretry = 5

[sshd]
enabled = true
port = ssh
logpath = %(sshd_log)s
mode = aggressive

[nginx-http-auth]
enabled = true
port = http,https
logpath = /var/log/nginx/error.log
EOF

systemctl enable --now fail2ban
fail2ban-client reload || true
echo "[+] Hardening complete: SYNPROXY on 80/443 + Fail2Ban active (sshd, nginx-http-auth)"
