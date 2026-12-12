#!/bin/sh
# Runs the simulator build on a simulated iPhone SE (the iPhone 6s screen):
#   1. a correctness gate — the app runs the perft move-generation suite and must report ALL PASS,
#      or this script exits non-zero and the whole build fails;
#   2. screenshots of the menu and a game, with memory/CPU measured next to an empty app.
set -eu
cd "$(dirname "$0")/build"
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(r[-1]['identifier'])")
UDID=""
for DT in $(xcrun simctl list devicetypes -j | python3 -c "
import json,sys
ids=[x['identifier'] for x in json.load(sys.stdin)['devicetypes'] if '.iPhone-' in x['identifier']]
se=[i for i in ids if 'iPhone-SE' in i]
print(' '.join(list(reversed(se)) + [i for i in reversed(ids) if i not in se]))"); do
    if UDID=$(xcrun simctl create yrs "$DT" "$RT" 2>/dev/null); then echo "runtime $RT, device $DT"; break; fi
done
[ -n "$UDID" ] || { echo "no simulator device fits $RT"; exit 1; }
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" sim/yrschess.app
xcrun simctl install "$UDID" sim/empty.app

# --- correctness gate: perft -------------------------------------------------
echo "=== perft move-generation gate ==="
DATA=$(xcrun simctl get_app_container "$UDID" com.yrs.chess data)
rm -f "$DATA/Documents/perft.txt" 2>/dev/null || true
xcrun simctl launch "$UDID" com.yrs.chess -demo perft >/dev/null
PERFT=""
for _ in $(seq 1 60); do
    sleep 2
    if [ -f "$DATA/Documents/perft.txt" ] && grep -q "PERFT:" "$DATA/Documents/perft.txt" 2>/dev/null; then
        PERFT=$(cat "$DATA/Documents/perft.txt"); break
    fi
done
xcrun simctl terminate "$UDID" com.yrs.chess 2>/dev/null || true
echo "${PERFT:-<no perft output produced>}"
case "$PERFT" in
    *"ALL PASS"*) echo "perft gate: PASS" ;;
    *) echo "perft gate: FAIL — move generation is wrong, failing the build"; xcrun simctl shutdown "$UDID" 2>/dev/null || true; exit 1 ;;
esac

# The coach's fact engine: ~20 known positions must produce the expected facts (forks, pins, threats…).
rm -f "$DATA/Documents/coachtest.txt" 2>/dev/null || true
xcrun simctl launch "$UDID" com.yrs.chess -demo coachtest >/dev/null
CT=""
for _ in $(seq 1 30); do
    sleep 2
    if [ -f "$DATA/Documents/coachtest.txt" ] && grep -q "COACHTEST:" "$DATA/Documents/coachtest.txt" 2>/dev/null; then
        CT=$(cat "$DATA/Documents/coachtest.txt"); break
    fi
done
xcrun simctl terminate "$UDID" com.yrs.chess 2>/dev/null || true
echo "${CT:-<no coachtest output produced>}"
case "$CT" in
    *"ALL PASS"*) echo "coachtest gate: PASS" ;;
    *) echo "coachtest gate: FAIL — the coach's facts are wrong, failing the build"; xcrun simctl shutdown "$UDID" 2>/dev/null || true; exit 1 ;;
esac

xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState discharging --batteryLevel 64 || true

pid_of() { pgrep -f "$1.app/$1" | head -n 1; }
secs() { ps -o time= -p "$1" | awk -F: '{ if (NF==3) print $1*3600+$2*60+$3; else print $1*60+$2 }'; }
measure() {   # label program
    sleep 7
    PID=$(pid_of "$2")
    printf '%-40s' "$1"
    footprint "$PID" 2>/dev/null | awk '/phys_footprint:/ {printf "memory %s %s", $2, $3}'
    a=$(secs "$PID"); sleep 10; b=$(secs "$PID")
    echo "   CPU $(echo "scale=2; ($b - $a) * 10" | bc)% of one core over 10 s"
}
{
    echo "yrs. chess on a simulated iPhone ($DT, $RT)"
    echo "app size: $(du -k yrs-chess.ipa | cut -f1) KB .ipa, $(du -k Payload/yrschess.app/yrschess | cut -f1) KB program"
    echo
    xcrun simctl launch "$UDID" com.yrs.empty >/dev/null
    measure "an empty app (the floor iOS sets):" empty
    xcrun simctl terminate "$UDID" com.yrs.empty
    for st in "menu|" "game|game" "mid|mid" "clock|clock" "narrow|narrow" "setup|setup" "learn|learn" "lesson|lesson" "puzzles|puzzles" "puzzle|puzzle" "me|me" "settings|settings" "coach|coach" "review|review" "reviewkey|reviewkey" "explore|explore" "rush|rush" "chess960|chess960" "opening|opening" "vision|vision"; do
        name=${st%%|*}; demo=${st#*|}
        if [ -n "$demo" ]; then xcrun simctl launch "$UDID" com.yrs.chess -demo "$demo" >/dev/null; else xcrun simctl launch "$UDID" com.yrs.chess >/dev/null; fi
        case "$name" in review) sleep 14 ;; reviewkey|explore) sleep 9 ;; *) sleep 6 ;; esac   # let the review finish analysing
        xcrun simctl io "$UDID" screenshot "$name.png" >/dev/null
        # A frame with nothing but the status bar compresses to under ~40 KB: the app hadn't drawn yet.
        # Record it (so it's visible in usage.txt) and give the app more time before the real screenshot.
        for retry in 1 2 3; do
            [ "$(wc -c < "$name.png")" -gt 40000 ] && break
            echo "  ($name: blank frame, retry $retry)"
            sleep 4
            xcrun simctl io "$UDID" screenshot "$name.png" >/dev/null
        done
        cat "$DATA/Documents/firstframe.txt" 2>/dev/null | sed 's/^/  /' || true
        rm -f "$DATA/Documents/firstframe.txt" 2>/dev/null || true
        measure "$name:" yrschess
        xcrun simctl terminate "$UDID" com.yrs.chess
    done
} | tee usage.txt
xcrun simctl shutdown "$UDID" || true
