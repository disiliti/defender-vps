#!/usr/bin/env bash
set -euo pipefail

IGNORE_IP="/etc/ddguard/ignore.ip"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

echo "# Cloudflare IP ranges (auto-synced)" > "$TMP"
date -u +"# Updated: %Y-%m-%dT%H:%M:%SZ" >> "$TMP"
curl -fsSL https://www.cloudflare.com/ips-v4 >> "$TMP"
echo >> "$TMP"
curl -fsSL https://www.cloudflare.com/ips-v6 >> "$TMP"

# merge with existing ignore.ip (keep manual entries)
if [ -f "$IGNORE_IP" ]; then
  cat "$IGNORE_IP" >> "$TMP"
fi

# normalize: remove comments, blank, dedup, sort
awk '!/^#/ && NF {print $0}' "$TMP" | sort -u > "$IGNORE_IP.new"
mv "$IGNORE_IP.new" "$IGNORE_IP"
echo "Cloudflare IP ranges synced into $IGNORE_IP"
