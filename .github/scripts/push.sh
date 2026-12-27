#!/bin/bash
# Usage: push.sh TITLE MESSAGE [LINK] - sends a message to the owner (ICON: 🚨)
# via the Telegram bot (TELEGRAM_BOT_TOKEN) or ntfy (NTFY_TOPIC, NTFY_TOKEN).
title="$1"; message="$2"; link="${3:-}"
if [ -n "$TELEGRAM_BOT_TOKEN" ]; then
  api="https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN"
  chat="${TELEGRAM_CHAT_ID:-1407461590}"; [ -n "$chat" ] || chat="${TELEGRAM_CHAT_ID:-$(curl -s "$api/getUpdates" | python3 -c 'import sys,json
r=json.load(sys.stdin).get("result",[])
c=[u["message"]["chat"]["id"] for u in r if u.get("message",{}).get("chat",{}).get("type")=="private"]
print(c[0] if c else "")')}"
  [ -z "$chat" ] && { echo "no Telegram chat yet (send /start to the bot)"; exit 0; }
  python3 - "$chat" "$title" "$message" "$link" > /tmp/tg.json <<'PY'
import json,os,sys
chat,title,msg,link=sys.argv[1:5]
b={"chat_id":chat,"text":f"{os.environ.get('ICON') or '🚨'} <b>{title}</b>\n{msg}","parse_mode":"HTML"}
if link: b["reply_markup"]={"inline_keyboard":[[{"text":"Öffnen","url":link}]]}
print(json.dumps(b))
PY
  curl -fsS "$api/sendMessage" -H 'content-type: application/json' -d @/tmp/tg.json > /dev/null
elif [ -n "$NTFY_TOPIC" ]; then
  auth=(); [ -n "$NTFY_TOKEN" ] && auth=(-H "Authorization: Bearer $NTFY_TOKEN")
  python3 -c 'import json,sys;print(json.dumps({"topic":sys.argv[1],"title":sys.argv[2],"message":sys.argv[3],"priority":5,"tags":["rotating_light"],"click":sys.argv[4]}))' "$NTFY_TOPIC" "$title" "$message" "$link" > /tmp/ntfy.json
  curl -fsS https://ntfy.sh/ "${auth[@]}" -H 'content-type: application/json' -d @/tmp/ntfy.json > /dev/null
fi
