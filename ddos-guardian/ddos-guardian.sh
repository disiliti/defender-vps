#!/usr/bin/env bash
# ddos-guardian.sh — lightweight DDoS mitigation for Debian/Ubuntu
set -euo pipefail

CONF_DIR="/etc/ddguard"
STATE_DIR="/var/lib/ddguard"
LOG_FILE="/var/log/ddguard.log"
CONF_FILE="$CONF_DIR/ddguard.conf"
IGNORE_IP="$CONF_DIR/ignore.ip"
IGNORE_HOST="$CONF_DIR/ignore.host"
PID_FILE="/run/ddguard.pid"

DAEMON_FREQ="${DAEMON_FREQ:-2}"
WINDOW_SEC="${WINDOW_SEC:-10}"
NEW_CONN_RATE_LIMIT="${NEW_CONN_RATE_LIMIT:-200}"
TOTAL_CONN_LIMIT="${TOTAL_CONN_LIMIT:-800}"
PORT_RULES="${PORT_RULES:-80:400,443:400}"
BAN_SECONDS="${BAN_SECONDS:-900}"
MAX_BANS_PER_LOOP="${MAX_BANS_PER_LOOP:-100}"
ALLOW_TCP="${ALLOW_TCP:-22,80,443}"
ALLOW_UDP="${ALLOW_UDP:-}"
ENABLE_BASELINE="${ENABLE_BASELINE:-yes}"
ENABLE_SYNPROXY="${ENABLE_SYNPROXY:-no}"
TEST_MODE=0

NFT_TABLE="inet ddguard"
NFT_SET_V4="block_v4"
NFT_SET_V6="block_v6"

TELEGRAM_TOKEN="${TELEGRAM_TOKEN:-}"
TELEGRAM_CHAT_ID="${TELEGRAM_CHAT_ID:-}"

log() { printf '[%(%Y-%m-%d %H:%M:%S)T] %s\n' -1 "$*" | tee -a "$LOG_FILE" >/dev/null; }
need_root(){ [ "$(id -u)" -eq 0 ] || { echo "Run as root"; exit 1; }; }
exists(){ command -v "$1" >/dev/null 2>&1; }

tg_send() {
  local msg="$1"
  if [ -n "${TELEGRAM_TOKEN:-}" ] && [ -n "${TELEGRAM_CHAT_ID:-}" ]; then
    local api="https://api.telegram.org/bot${TELEGRAM_TOKEN}/sendMessage"
    curl -sS -X POST "$api" -d chat_id="$TELEGRAM_CHAT_ID" -d parse_mode=Markdown -d text="$msg" >/dev/null || true
  fi
}

install_baseline() {
  need_root
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y nftables iproute2 conntrack net-tools grepcidr curl

  install -d -m 0755 "$CONF_DIR" "$STATE_DIR"
  touch "$LOG_FILE"; chmod 0640 "$LOG_FILE"
  : > "$IGNORE_IP"; : > "$IGNORE_HOST"

  if [ -f "$CONF_FILE" ]; then . "$CONF_FILE"; fi

  nft -f - <<EOF
flush ruleset
table $NFT_TABLE {
  # Optional SYNPROXY for 80/443
  $( [ "$ENABLE_SYNPROXY" = "yes" ] && cat <<'EOS'
  set synproxy_ports { type inet_service; flags interval; elements = { 80, 443 } }
  chain synproxy_prerouting {
    type filter hook prerouting priority -300; policy accept;
    tcp flags syn ct state new tcp dport @synproxy_ports synproxy mss 1460 wscale 7 sack-perm timestamp
  }
EOS
)

  set $NFT_SET_V4 { type ipv4_addr; flags timeout; timeout ${BAN_SECONDS}s; }
  set $NFT_SET_V6 { type ipv6_addr; flags timeout; timeout ${BAN_SECONDS}s; }

  chain input {
    type filter hook input priority 0; policy drop;
    iif lo accept
    ct state established,related accept
    ct state invalid drop

    ip saddr @$NFT_SET_V4 drop
    ip6 saddr @$NFT_SET_V6 drop

    ip protocol icmp icmp type echo-request limit rate 5/second burst 25 packets accept
    ip6 nexthdr ipv6-icmp limit rate 5/second burst 25 packets accept

    $( [ "$ENABLE_SYNPROXY" = "yes" ] && echo 'tcp flags syn ct state new tcp dport {80,443} drop')
    tcp dport { ${ALLOW_TCP} } ct state new,established accept
    $( [ -n "$ALLOW_UDP" ] && echo "udp dport { ${ALLOW_UDP} } limit rate 200/second accept" )
    drop
  }
  chain forward { type filter hook forward priority 0; policy drop; }
  chain output  { type filter hook output  priority 0; policy accept; }
}
EOF

  systemctl enable nftables >/dev/null 2>&1 || true
  modprobe nf_synproxy_core 2>/dev/null || true
  systemctl restart nftables

  if [ "${ENABLE_BASELINE}" = "yes" ]; then
    cat >/etc/sysctl.d/99-ddguard.conf <<'SYS'
net.ipv4.tcp_syncookies=1
net.ipv4.tcp_timestamps=0
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_synack_retries=3
net.ipv4.icmp_echo_ignore_broadcasts=1
net.ipv4.icmp_ignore_bogus_error_responses=1
net.ipv4.conf.all.rp_filter=1
net.ipv4.conf.default.rp_filter=1
net.ipv4.conf.all.accept_redirects=0
net.ipv4.conf.default.accept_redirects=0
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0
net.ipv4.conf.all.accept_source_route=0
net.ipv4.conf.default.accept_source_route=0
net.netfilter.nf_conntrack_max=1048576
SYS
    sysctl --system >/dev/null
  fi
  log "Baseline installed."
}

build_whitelist() {
  local wl tmp
  wl="$(tr -d '\r' < "$IGNORE_IP" | sed '/^\s*#/d;/^\s*$/d' || true)"
  tmp="$(mktemp)"; : > "$tmp"
  while read -r h; do
    [ -z "$h" ] && continue
    if echo "$h" | grep -Eq '^[0-9a-fA-F:.]+$'; then
      echo "$h" >> "$tmp"
    else
      getent ahosts "$h" | awk '{print $1}' >> "$tmp" || true
    fi
  done < <(tr -d '\r' < "$IGNORE_HOST" | sed '/^\s*#/d;/^\s*$/d' || true)
  wl="$wl"$'\n'"$(sort -u "$tmp" || true)"
  rm -f "$tmp"
  echo "$wl" | sed '/^\s*$/d' | sort -u
}

snapshot_conns() {
  if exists ss; then
    ss -tnH state syn-recv,syn-sent,established | awk '{print $5" "$4}' \
      | awk -F'[: ]' '{src=$(NF-3);dport=$(NF);print src" "dport}' \
      | sed -E 's/^\[|\]//g'
  else
    netstat -nt | awk 'NR>2 && $6 ~ /SYN_RCVD|SYN_SENT|ESTABLISHED/ {print $5" "$4}' \
      | awk -F'[: ]' '{src=$1; split($2,a,":"); dport=a[2]; print src" "dport}'
  fi
}

ban_ip() {
  local ip="$1" seconds="${2:-$BAN_SECONDS}"
  if [[ "$ip" == *:* ]]; then
    nft add element $NFT_TABLE $NFT_SET_V6 "{ $ip timeout ${seconds}s }" 2>/dev/null || true
  else
    nft add element $NFT_TABLE $NFT_SET_V4 "{ $ip timeout ${seconds}s }" 2>/dev/null || true
  fi
  log "BAN $ip for ${seconds}s"
  tg_send "*BAN* `${ip}` for ${seconds}s"
}
unban_ip() {
  local ip="$1"
  if [[ "$ip" == *:* ]]; then
    nft delete element $NFT_TABLE $NFT_SET_V6 "{ $ip }" 2>/dev/null || true
  else
    nft delete element $NFT_TABLE $NFT_SET_V4 "{ $ip }" 2>/dev/null || true
  fi
  log "UNBAN $ip"
  tg_send "*UNBAN* `${ip}`"
}

start_daemon() {
  need_root
  [ -f "$CONF_FILE" ] && . "$CONF_FILE"
  echo $$ > "$PID_FILE"
  log "ddguard daemon started"
  local hist_file="$STATE_DIR/window.hist"; : > "$hist_file"
  declare -A port_max=()
  IFS=',' read -ra prules <<< "$PORT_RULES"
  for r in "${prules[@]}"; do
    [ -z "$r" ] && continue
    p="${r%%:*}"; m="${r##*:}"
    port_max["$p"]="$m"
  done
  local WL wl_re
  WL="$(build_whitelist || true)"
  wl_re="$(echo "$WL" | tr '\n' ' ' )"
  local loop_ts last_window_ts=$(( $(date +%s) ))
  declare -A new_count total_count port_count

  while true; do
    loop_ts=$(date +%s)
    new_count=(); total_count=(); port_count=()
    mapfile -t LINES < <(snapshot_conns || true)

    for line in "${LINES[@]}"; do
      src="${line% *}"; dport="${line##* }"
      [[ -z "$src" || -z "$dport" ]] && continue
      total_count["$src"]=$(( ${total_count["$src"]:-0} + 1 ))
      if [[ -n "${port_max[$dport]:-}" ]]; then
        key="${src}|${dport}"
        port_count["$key"]=$(( ${port_count["$key"]:-0} + 1 ))
      fi
    done

    mapfile -t NEWSAMPLE < <(
      if exists ss; then
        ss -tnH state syn-recv,syn-sent | awk '{print $5}' | awk -F'[: ]' '{print $(NF-3)}' | sed -E 's/^\[|\]//g'
      else
        netstat -nt | awk 'NR>2 && $6 ~ /SYN_RCVD|SYN_SENT/ {print $5}' | awk -F':' '{print $1}'
      fi
    )

    if (( loop_ts - last_window_ts >= WINDOW_SEC )); then
      : > "$hist_file"
      last_window_ts="$loop_ts"
    fi

    declare -A was_seen
    while read -r h; do [ -n "$h" ] && was_seen["$h"]=1; done < "$hist_file" || true
    for ip in "${NEWSAMPLE[@]}"; do
      [[ -z "$ip" ]] && continue
      echo "$ip" >> "$hist_file"
      new_count["$ip"]=$(( ${new_count["$ip"]:-0} + 1 ))
    done

    local bans=0
    for ip in "${!total_count[@]}"; do
      if echo " $wl_re " | grep -qw "$ip"; then continue; fi
      if (( ${total_count["$ip"]} >= TOTAL_CONN_LIMIT )); then
        (( TEST_MODE==1 )) && { echo "[TEST] BAN total $ip"; continue; }
        ban_ip "$ip" "$BAN_SECONDS"; ((bans++))
        [ "$bans" -ge "$MAX_BANS_PER_LOOP" ] && break; continue
      fi
      for k in "${!port_count[@]}"; do
        [[ "$k" != "$ip|"* ]] && continue
        p="${k##*|}"; max="${port_max[$p]}"
        if (( ${port_count["$k"]} >= max )); then
          (( TEST_MODE==1 )) && { echo "[TEST] BAN port $ip:$p"; continue 2; }
          ban_ip "$ip" "$BAN_SECONDS"; ((bans++)); break
        fi
      done
      [ "$bans" -ge "$MAX_BANS_PER_LOOP" ] && break
      if (( ${new_count["$ip"]:-0} >= NEW_CONN_RATE_LIMIT )); then
        (( TEST_MODE==1 )) && { echo "[TEST] BAN rate $ip"; continue; }
        ban_ip "$ip" "$BAN_SECONDS"; ((bans++))
        [ "$bans" -ge "$MAX_BANS_PER_LOOP" ] && break
      fi
    done
    if (( bans > 0 )); then
      tg_send "*Alert:* ${bans} IP diblokir pada siklus ini."
    fi
    sleep "$DAEMON_FREQ"
  done
}

stop_daemon() {
  if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    kill "$(cat "$PID_FILE")" || true
    rm -f "$PID_FILE"
    log "ddguard daemon stopped"
  else
    echo "not running"
  fi
}
status_daemon() {
  if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo "running (pid $(cat "$PID_FILE"))"
  else
    echo "stopped"
  fi
}

view_stats() {
  echo "Top talkers (live snapshot):"
  snapshot_conns | awk '{print $1}' | sort | uniq -c | sort -nr | head -n 30
  echo
  echo "Current block sets:"
  nft list set $NFT_TABLE $NFT_SET_V4 2>/dev/null | sed -n '1,120p' || true
  nft list set $NFT_TABLE $NFT_SET_V6 2>/dev/null | sed -n '1,120p' || true
}

cmd="${1:-}"
case "$cmd" in
  install) install_baseline ;;
  start)   start_daemon ;;
  stop)    stop_daemon ;;
  status)  status_daemon ;;
  test)    TEST_MODE=1; DAEMON_FREQ=5; start_daemon ;;
  ban)     shift; ip="${1:-}"; secs="${2:-$BAN_SECONDS}"; [ -n "$ip" ] || { echo "Usage: $0 ban <IP> [seconds]"; exit 1; }; ban_ip "$ip" "$secs" ;;
  unban)   shift; ip="${1:-}"; [ -n "$ip" ] || { echo "Usage: $0 unban <IP>"; exit 1; }; unban_ip "$ip" ;;
  view)    view_stats ;;
  *) echo "Usage: $0 {install|start|stop|status|test|ban|unban|view}"; exit 1 ;;
esac
