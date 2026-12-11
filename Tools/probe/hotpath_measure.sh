#!/bin/zsh
# Đo đường nóng của bản dev vkey (GĐ3, 12/2026) — xem Tools/probe/README.md, mục "GĐ3".
# Dùng: Tools/probe/hotpath_measure.sh <nhãn> <đường dẫn bản dev .app> [all|on|nss|off|offnss|web]
# Cần: /tmp/keyprobe (swiftc -O Tools/probe/keyprobe.swift -o /tmp/keyprobe), node, Chrome.
# Trước khi chạy: thoát vkey đang cài (hai tap cùng gõ sẽ biến đổi chữ hai lần).
# Script ghi khoá debug-hot-path-meter, last-user-enabled, smart-switch-enabled vào miền
# dev.longht.vkey.dev; xoá / đặt lại sau khi đo. Kết quả ở ${OUT_ROOT:-/tmp/vkey-hotpath}/<nhãn>/.
set -u
LABEL=$1; APP=$2
REPO=$(cd "$(dirname "$0")/../.." && pwd)
OUT=${OUT_ROOT:-/tmp/vkey-hotpath}/$LABEL
mkdir -p $OUT
BID=dev.longht.vkey.dev
KP=/tmp/keyprobe
TEXT='toio lmaf vieecj ddi hocj sibh mayy bay xa nguwowif vieetj nam '
EXPECT='tôi làm việc đi học sinh máy bay xa người việt nam '
REPS=${REPS:-8}
DELAY=${DELAY:-50}

quit_dev() { osascript -e "tell application id \"$BID\" to quit" >/dev/null 2>&1; for i in {1..30}; do pgrep -f "$APP/Contents/MacOS/vkey" >/dev/null || return 0; sleep 0.3; done; pkill -f "$APP/Contents/MacOS/vkey"; sleep 1; }
launch_dev() { # $1 enabled(1/0) $2 smartswitch(1/0)
  quit_dev
  defaults write $BID debug-hot-path-meter -bool true
  defaults write $BID last-user-enabled -bool $([ $1 = 1 ] && echo true || echo false)
  defaults write $BID smart-switch-enabled -bool $([ $2 = 1 ] && echo true || echo false)
  open -n "$APP"; sleep 4
  pgrep -f "$APP/Contents/MacOS/vkey" >/dev/null || { echo "dev không chạy"; exit 1; }
}
reset_meter() { notifyutil -p dev.longht.vkey.hotpath.reset; sleep 0.3; }
dump_meter() { rm -f /tmp/vkey-hotpath.txt; notifyutil -p dev.longht.vkey.hotpath.dump; for i in {1..20}; do [ -s /tmp/vkey-hotpath.txt ] && break; sleep 0.2; done; cp /tmp/vkey-hotpath.txt "$OUT/$1.txt"; }

textedit_pid() {
  osascript -e 'tell application "TextEdit" to activate' -e 'tell application "TextEdit" to make new document' >/dev/null
  sleep 1; pgrep -x TextEdit | head -1
}
chrome_probe_pid() {
  if ! pgrep -f "user-data-dir=/tmp/vkey-probe-profile" >/dev/null; then
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --remote-debugging-port=9222 \
      --user-data-dir=/tmp/vkey-probe-profile --no-first-run --new-window "file://$REPO/Tools/probe/probe.html" >/dev/null 2>&1 &
    sleep 5
  fi
  curl -s http://127.0.0.1:9222/json/list | grep -q '"url": "file://.*probe.html' || { curl -s -X PUT "http://127.0.0.1:9222/json/new?file://$REPO/Tools/probe/probe.html" >/dev/null; sleep 2; }
  pgrep -f "user-data-dir=/tmp/vkey-probe-profile" | while read p; do ps -o args= -p $p | grep -q -- "--type=" || { echo $p; break; }; done
}

scenario() { # $1 name, $2 pid, rest: extra args
  local name=$1 pid=$2; shift 2
  reset_meter
  $KP order --text "$TEXT" --reps $REPS --delay $DELAY --wait 0 --pid $pid "$@" > "$OUT/$name.order.txt" 2>&1
  dump_meter $name
  echo "== $name"; grep -E "lệch [0-9]+/|lượt đầu" "$OUT/$name.order.txt"; sed -n 3,9p "$OUT/$name.txt"
}

MODE=${3:-all}
if [[ $MODE == all || $MODE == on ]]; then
  launch_dev 1 1
  TE=$(textedit_pid); scenario textedit-on-ss $TE
  CP=$(chrome_probe_pid); scenario chrome-web-on-ss $CP --expect "$EXPECT" --cdp $REPO/Tools/probe/cdp.mjs --field f1
  osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $CP) to true" -e 'delay 0.5' -e 'tell application "System Events" to keystroke "t" using command down' >/dev/null; sleep 1
  scenario chrome-omnibox-on-ss $CP
  osascript -e 'tell application "System Events" to key code 53' -e 'delay 0.3' -e 'tell application "System Events" to keystroke "w" using command down' >/dev/null; sleep 0.5
fi
if [[ $MODE == web ]]; then
  launch_dev 1 1
  CP=$(chrome_probe_pid); scenario chrome-web-on-ss $CP --expect "$EXPECT" --cdp $REPO/Tools/probe/cdp.mjs --field f1
  launch_dev 1 0
  CP=$(chrome_probe_pid); scenario chrome-web-on-noss $CP --expect "$EXPECT" --cdp $REPO/Tools/probe/cdp.mjs --field f1
fi
if [[ $MODE == all || $MODE == nss ]]; then
  launch_dev 1 0
  TE=$(textedit_pid); scenario textedit-on-noss $TE
  CP=$(chrome_probe_pid); scenario chrome-web-on-noss $CP --expect "$EXPECT" --cdp $REPO/Tools/probe/cdp.mjs --field f1
fi
if [[ $MODE == all || $MODE == off ]]; then
  launch_dev 0 1
  TE=$(textedit_pid); scenario textedit-off-ss $TE
fi
if [[ $MODE == all || $MODE == offnss ]]; then
  launch_dev 0 0
  TE=$(textedit_pid); scenario textedit-off-noss $TE
fi
quit_dev
