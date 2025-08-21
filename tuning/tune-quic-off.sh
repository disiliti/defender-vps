#!/usr/bin/env bash
set -euo pipefail
CONF="/etc/ddguard/ddguard.conf"
[ -f "$CONF" ] || { echo "Config $CONF not found. Install defender-vps first."; exit 1; }
cp -a "$CONF" "${CONF}.bak.$(date +%s)"

apply() { key="$1"; val="$2"; if grep -qE "^\s*${key}=" "$CONF"; then sed -i "s#^\s*${key}=.*#${key}=${val}#g" "$CONF"; else echo "${key}=${val}" >> "$CONF"; fi; }

# Ports per rondosemok profile
apply ALLOW_TCP '"22,81,80,443,8080,2086,8880,8443"'
apply ALLOW_UDP '""'  # QUIC/HTTP3 off

# Thresholds
apply NEW_CONN_RATE_LIMIT '300'
apply TOTAL_CONN_LIMIT '1200'
apply PORT_RULES '"80:600,443:600,8080:400,2086:400,8880:400,8443:400,81:200"'

systemctl restart ddguard
echo "Applied QUIC-OFF tuning and restarted ddguard."
