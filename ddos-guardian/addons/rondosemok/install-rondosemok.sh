#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root"; exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Ensure base installed
if ! command -v ddos-guardian.sh >/dev/null 2>&1; then
  echo "Base ddos-guardian not found. Running base install.sh..."
  bash "$REPO_DIR/../install.sh"
fi

# Apply preset config
install -m 0644 "$REPO_DIR/ddguard.conf" /etc/ddguard/ddguard.conf

# Install CF sync helper
install -m 0755 "$REPO_DIR/cloudflare_sync.sh" /usr/local/sbin/cloudflare_sync.sh
install -m 0644 "$REPO_DIR/../systemd/cloudflare-sync.service" /etc/systemd/system/cloudflare-sync.service
install -m 0644 "$REPO_DIR/../systemd/cloudflare-sync.timer" /etc/systemd/system/cloudflare-sync.timer

systemctl daemon-reload
# One-shot sync now, ignore failure if offline
/usr/local/sbin/cloudflare_sync.sh || true
systemctl enable --now cloudflare-sync.timer

# Switch iptables to nft backend (optional but recommended)
if command -v update-alternatives >/dev/null 2>&1; then
  if update-alternatives --list iptables >/dev/null 2>&1; then
    update-alternatives --set iptables /usr/sbin/iptables-nft || true
  fi
  if update-alternatives --list ip6tables >/dev/null 2>&1; then
    update-alternatives --set ip6tables /usr/sbin/ip6tables-nft || true
  fi
fi

systemctl restart ddguard
echo "Preset rondosemok applied. ddguard restarted."
