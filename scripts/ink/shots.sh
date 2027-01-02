#!/bin/bash
# Pictures of every screen of the new design, in German.
#   scripts/ink/shots.sh <App> <folder> <simulator UDID> <light|dark> [large] [only, a part of the names]
# One simulator per call; several calls with different simulators can run side by side.
# `large` sets the largest text size of iOS.
APP=$1; OUT=$2; SIM=$3; LOOK=$4; shift 4
SIZE=large; if [ "$1" = large ]; then SIZE=accessibility-extra-extra-extra-large; shift; fi
ONLY=$1
# Small simulators and the first picture of a rug need longer in a debug build: WAIT=10 scripts/ink/shots.sh …
WAIT=${WAIT:-6}
BID=app.khutbalive.ios
mkdir -p "$OUT"
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl status_bar "$SIM" override --time "9:41" --batteryState charged --batteryLevel 100
xcrun simctl ui "$SIM" appearance "$LOOK"; xcrun simctl ui "$SIM" content_size "$SIZE"
xcrun simctl uninstall "$SIM" "$BID"; xcrun simctl install "$SIM" "$APP"
DE=(-AppleLanguages "(de)" -AppleLocale de_DE)
shoot () { # name, launch args...
  local name=$1; shift
  [ -n "$ONLY" ] && [[ "$name" != *$ONLY* ]] && return
  xcrun simctl terminate "$SIM" "$BID" 2>/dev/null
  xcrun simctl launch "$SIM" "$BID" "$@" >/dev/null || echo "NOT STARTED $name"
  sleep $WAIT
  xcrun simctl io "$SIM" screenshot "$OUT/$name.png" >/dev/null 2>&1
  xcrun simctl spawn "$SIM" launchctl list 2>/dev/null | grep -q "$BID" || echo "CRASHED $name"
}
shoot 01-standort "${DE[@]}"
L=(-skipOnboarding -statsAsked YES "${DE[@]}")
shoot 02-standort-aus "${L[@]}" -fakeLocationOff YES
xcrun simctl location "$SIM" set 52.5208,13.4095; xcrun simctl privacy "$SIM" grant location "$BID"
R=("${L[@]}" -speechState ready)
shoot 10-start "${R[@]}"
# The same page a little later: the tree must have moved.
if [ -f "$OUT/10-start.png" ] && { [ -z "$ONLY" ] || [[ 10-start == *$ONLY* ]]; }; then sleep 2; xcrun simctl io "$SIM" screenshot "$OUT/10-start-spaeter.png" >/dev/null 2>&1; fi
for S in running interrupted paused removed finished unsure; do shoot "11-start-$S" "${R[@]}" -showState $S; done
shoot 12-start-zu "${R[@]}" -closedDay YES
shoot 13-zaehlen "${R[@]}" -statsAsked NO -showStatsQuestion YES
shoot 14-sprache "${L[@]}" -askLanguage YES
shoot 15-laden-frage "${L[@]}" -askDownload YES
shoot 16-mitteilungen "${L[@]}" -askNotices YES
shoot 17-zustimmung "${R[@]}" -showConsent YES
shoot 18-mikro-aus "${R[@]}" -showState mic
for S in off loading wifi checking ready nospace failed old; do shoot "19-laden-$S" "${L[@]}" -showDownload YES -speechState $S; done
shoot 20-code "${R[@]}" -showCode YES
shoot 30-warten "${R[@]}" -showState waiting
shoot 31-live "${R[@]}" -showState reading
shoot 32-live-bloecke "${R[@]}" -showState blocks
shoot 33-nicht-stoeren "${R[@]}" -showState quiet
shoot 34-beenden "${R[@]}" -showState reading -showEnd YES
shoot 35-gebet "${R[@]}" -showState ending
shoot 36-schrift "${R[@]}" -showState reading -showTextSize YES
for S in unclear sound offline offlineWriting call hot slow failing sending; do shoot "37-hinweis-$S" "${R[@]}" -showState $S; done
shoot 38-beispiel "${R[@]}" -demoMode YES
shoot 39-melden "${R[@]}" -showState running -showReport YES
for S in saved savedWriting savedOffline savedShort savedWaiting; do shoot "40-$S" "${R[@]}" -showState $S; done
xcrun simctl uninstall "$SIM" "$BID"; xcrun simctl install "$SIM" "$APP"
xcrun simctl privacy "$SIM" grant location "$BID"
WAIT=$((WAIT + 10))   # the rugs are drawn first
shoot 50-archiv-leer "${R[@]}" -initialTab library
shoot 51-archiv-1 "${R[@]}" -initialTab library -showState archive -archiveCount 1
shoot 52-archiv-4 "${R[@]}" -initialTab library -showState archive -archiveCount 4
shoot 53-archiv-20 "${R[@]}" -initialTab library -showState archive -archiveCount 20
shoot 54-khutba "${R[@]}" -initialTab library -openFirstManuscript YES
shoot 55-khutba-ende "${R[@]}" -initialTab library -openFirstManuscript YES -showEndOfPage YES
WAIT=$((WAIT - 10))
shoot 60-einstellungen "${R[@]}" -showSettings YES
shoot 61-einstellungen-ende "${R[@]}" -showSettings YES -showEndOfPage YES
shoot 62-quellen "${R[@]}" -showSettings YES -showSources YES
shoot 63-fernseher "${R[@]}" -showTV YES
shoot 70-update "${R[@]}" -showUpdate must
shoot 80-arabisch -skipOnboarding -statsAsked YES -speechState ready -AppleLanguages "(ar)" -targetLang ar
shoot 81-arabisch-live -skipOnboarding -statsAsked YES -speechState ready -showState reading -AppleLanguages "(ar)" -targetLang ar
shoot 82-tuerkisch -skipOnboarding -statsAsked YES -speechState ready -AppleLanguages "(tr)" -AppleLocale tr_TR
xcrun simctl terminate "$SIM" "$BID" 2>/dev/null
echo "$(ls "$OUT"/*.png | wc -l) pictures in $OUT"
