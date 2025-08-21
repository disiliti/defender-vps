#!/usr/bin/env python3
import os, time, json, subprocess, urllib.request, urllib.parse, sys, shutil, socket

CONF_FILE = "/etc/ddguard/ddguard.conf"
STATE_DIR = "/var/lib/ddguard"
OFFSET_FILE = os.path.join(STATE_DIR, "bot.offset")

def load_conf():
    data = {}
    if os.path.exists(CONF_FILE):
        with open(CONF_FILE, "r") as f:
            for line in f:
                line=line.strip()
                if not line or line.startswith("#") or "=" not in line: continue
                k,v = line.split("=",1)
                v=v.strip().strip('"').strip("'")
                data[k.strip()] = v
    return data

def api_call(token, method, params=None):
    url = f"https://api.telegram.org/bot{token}/{method}"
    if params:
        data = urllib.parse.urlencode(params).encode()
        req = urllib.request.Request(url, data=data)
    else:
        req = urllib.request.Request(url)
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read().decode())

def send_msg(token, chat_id, text):
    try:
        api_call(token, "sendMessage", {"chat_id": chat_id, "text": text})
    except Exception as e:
        print("send_msg error:", e, file=sys.stderr)

def run_cmd(cmd):
    try:
        out = subprocess.check_output(cmd, shell=True, stderr=subprocess.STDOUT, timeout=25)
        return out.decode(errors="ignore")
    except subprocess.CalledProcessError as e:
        return e.output.decode(errors="ignore")
    except Exception as e:
        return f"ERR: {e}"

def get_bans():
    # Show nft set items (truncate to first 50 lines)
    out_v4 = run_cmd("nft list set inet ddguard block_v4 2>/dev/null | sed -n '1,200p'")
    out_v6 = run_cmd("nft list set inet ddguard block_v6 2>/dev/null | sed -n '1,200p'")
    return (out_v4 + "\n" + out_v6)[:3500]

def top_talkers():
    # Uses ddos-guardian view (includes snapshot and sets)
    return run_cmd("ddos-guardian.sh view | sed -n '1,80p'")

def status():
    s1 = run_cmd("systemctl is-active ddguard || true").strip()
    s2 = run_cmd("systemctl is-active ddguard-bot || true").strip()
    loadavg = " ".join(map(str, os.getloadavg()))
    banned = run_cmd("nft list set inet ddguard block_v4 2>/dev/null | grep -cE '[0-9]+' || true").strip()
    return f"ddguard: {s1}\nbot: {s2}\nloadavg: {loadavg}\nbanned_v4_items: {banned}"

def main():
    conf = load_conf()
    token = conf.get("TELEGRAM_TOKEN","").strip()
    chat_id = conf.get("TELEGRAM_CHAT_ID","").strip()
    if not token or not chat_id:
        print("Telegram token/chat id not configured; exiting.")
        return

    # Ensure state dir
    os.makedirs(STATE_DIR, exist_ok=True)

    offset = 0
    if os.path.exists(OFFSET_FILE):
        try:
            offset = int(open(OFFSET_FILE).read().strip())
        except: pass

    send_msg(token, chat_id, "✅ ddguard-bot online. Ketik /help untuk bantuan.")

    while True:
        try:
            resp = api_call(token, "getUpdates", {"timeout": 50, "offset": offset+1})
            for upd in resp.get("result", []):
                offset = max(offset, upd.get("update_id", 0))
                open(OFFSET_FILE, "w").write(str(offset))

                msg = upd.get("message") or upd.get("edited_message")
                if not msg: continue
                if str(msg.get("chat",{}).get("id")) != chat_id:
                    continue  # ignore unauthorized chats

                text = (msg.get("text") or "").strip()
                if not text: continue
                cmd, *args = text.split()

                if cmd == "/help":
                    send_msg(token, chat_id,
                        "/status — status layanan\n"
                        "/bans — daftar block set (dipotong)\n"
                        "/ban <ip> [detik] — blokir manual\n"
                        "/unban <ip> — hapus blokir\n"
                        "/view — top talkers & ringkasan\n"
                        "/help — bantuan")
                elif cmd == "/status":
                    send_msg(token, chat_id, status())
                elif cmd == "/bans":
                    send_msg(token, chat_id, get_bans())
                elif cmd == "/view":
                    send_msg(token, chat_id, top_talkers())
                elif cmd == "/ban" and args:
                    ip = args[0]
                    secs = args[1] if len(args)>1 else ""
                    if secs:
                        out = run_cmd(f"ddos-guardian.sh ban {ip} {secs}")
                    else:
                        out = run_cmd(f"ddos-guardian.sh ban {ip}")
                    send_msg(token, chat_id, out[:3500])
                elif cmd == "/unban" and args:
                    ip = args[0]
                    out = run_cmd(f"ddos-guardian.sh unban {ip}")
                    send_msg(token, chat_id, out[:3500])
                else:
                    send_msg(token, chat_id, "Perintah tidak dikenal. /help untuk bantuan.")
        except Exception as e:
            print("loop error:", e, file=sys.stderr)
            time.sleep(3)

if __name__ == "__main__":
    main()
