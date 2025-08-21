#!/usr/bin/env bash
set -euo pipefail
CONF="/etc/ddguard/ddguard.conf"
[ -f "$CONF" ] || { echo "Config $CONF not found. Install defender-vps first."; exit 1; }
cp -a "$CONF" "${CONF}.bak.$(date +%s)"

apply() { key="$1"; val="$2"; if grep -qE "^\s*${key}=" "$CONF"; then sed -i "s#^\s*${key}=.*#${key}=${val}#g" "$CONF"; else echo "${key}=${val}" >> "$CONF"; fi; }

# Ports per rondosemok profile + QUIC
apply ALLOW_TCP '"22,81,80,443,8080,2086,8880,8443"'
apply ALLOW_UDP '"443,8443"'  # enable QUIC/HTTP3

# Slightly higher thresholds to accommodate QUIC burst
apply NEW_CONN_RATE_LIMIT '450'
apply TOTAL_CONN_LIMIT '1800'
apply PORT_RULES '"80:700,443:800,8080:500,2086:500,8880:500,8443:700,81:250"'

systemctl restart ddguard
echo "Applied QUIC-ON tuning and restarted ddguard."
