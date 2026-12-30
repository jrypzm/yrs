#!/bin/sh
# Runs Pearl on a simulated iPhone SE (the iPhone 6s screen) with the test songs: checks the engine,
# photographs every screen, and measures memory and CPU. Everything lands in build/.
set -eu
cd "$(dirname "$0")/build"
trap 'mkdir -p crashes; cp ~/Library/Logs/DiagnosticReports/Pearl* crashes/ 2>/dev/null || true' EXIT
[ -f old-runtime ] && RT=$(cat old-runtime) || RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(r[-1]['identifier'])")
UDID=""
for DT in $(xcrun simctl list devicetypes -j | python3 -c "
import json,sys
ids=[x['identifier'] for x in json.load(sys.stdin)['devicetypes'] if '.iPhone-' in x['identifier']]
se=[i for i in ids if 'iPhone-SE' in i or i.endswith('iPhone-6s')]
se.sort(key=lambda i: i.endswith('iPhone-6s') and '$RT'.endswith('iOS-15-5'))
print(' '.join(list(reversed(se)) + [i for i in reversed(ids) if i not in se]))"); do
    if UDID=$(xcrun simctl create pearl "$DT" "$RT" 2>/dev/null); then echo "runtime $RT, device $DT"; break; fi
done
[ -n "$UDID" ] || { echo "no simulator device fits $RT"; exit 1; }
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" sim/Pearl.app
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null || true
data() { xcrun simctl get_app_container "$UDID" com.yrs.music data; }
D=$(data)
python3 ../Tests/songs.py "$D/Documents" ../../music/app/src/test/resources/covers

film() { rm -f "$1.mov"; xcrun simctl io "$UDID" recordVideo --codec h264 --force "$1.mov" >/dev/null 2>&1 & V=$!; sleep 2; }
cut_() { sleep 1; kill -INT $V 2>/dev/null; wait $V 2>/dev/null || true; }
light() {
D=$(data)                 # iOS gives the app's folder a new name with every install
# a drum every second, over a quiet high tone
mkdir -p "$D/Documents/Drum"; cp ../../music/app/src/test/resources/covers/bloom.jpg "$D/Documents/Drum/cover.jpg"
python3 - "$D/Documents/Drum/drum.wav" <<'PY'
import math, struct, sys, wave
w = wave.open(sys.argv[1], "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b"".join(struct.pack("<h", int(30000 * (0.7 * math.sin(6.283 * 70 * t) * math.exp(-9 * (t % 1)) + 0.03 * math.sin(6.283 * 880 * t)))) for t in (i / 22050 for i in range(22050 * 60)))); w.close()
PY
film light
xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true; xcrun simctl launch "$UDID" com.yrs.music -player -drum >/dev/null; sleep 12
cut_
cp "$D/tmp/loud.txt" . 2>/dev/null || true
}
if [ "${ONLY:-}" = light ]; then light; exit 0; fi

run() {   # flag folder
    rm -rf "$D/tmp/shots"
    xcrun simctl launch "$UDID" com.yrs.music "$1" >/dev/null
    for i in $(seq 1 90); do [ -f "$D/tmp/shots/done.txt" ] && break; sleep 1; done
    mkdir -p "$2"; cp "$D"/tmp/shots/* "$2"/ 2>/dev/null || true
    echo "== $1"; cat "$D/tmp/shots/done.txt" || { cat "$D/tmp/shots/so-far.txt"; echo "did not finish"; }
    xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
}
{ run -checks checks
  python3 ../Tests/songs.py "$D/Documents" ../../music/app/src/test/resources/covers
  run -shots shots
  # another app with music, a folder in Files, and Apple Music's own fifty folders
  xcrun simctl install "$UDID" sim/empty.app
  xcrun simctl launch "$UDID" com.yrs.empty >/dev/null; sleep 2; xcrun simctl terminate "$UDID" com.yrs.empty || true
  E=$(xcrun simctl get_app_container "$UDID" com.yrs.empty data); R="${D%/Containers/*}"
  mkdir -p "$E/Documents/LocalSend" "$R/Media/iTunes_Control/Music/F00" "$R/Media/iTunes_Control/Music/F07"
  cp "$D/Documents/Bloom/"[12]*.flac "$E/Documents/LocalSend/"; head -c 300000 /dev/zero > "$E/Documents/LocalSend/x.opus"
  afconvert -f m4af -d alac "$D/Documents/Embers/1 Kindling.flac" "$R/Media/iTunes_Control/Music/F00/ABCD.m4a"
  cp "$D/Documents/Dunes/1 Heat Lines.flac" "$R/Media/iTunes_Control/Music/F07/EFGH.flac"; cp "$D/Documents/Dunes/2 Mirage.flac" "$R/Media/iTunes_Control/Music/F07/IJKL.flac"
  for G in "$R"/Containers/Shared/AppGroup/*; do
    if [ "$(plutil -extract MCMMetadataIdentifier raw "$G/.com.apple.mobile_container_manager.metadata.plist" 2>/dev/null)" = group.com.apple.FileProvider.LocalStorage ]; then mkdir -p "$G/File Provider Storage/Tunes"; cp "$D/Documents/Haze/1 Haze.flac" "$G/File Provider Storage/Tunes/"; fi
  done
  # real songs are not this small, and the search passes over tiny sounds
  python3 - "$E/Documents/LocalSend" "$R/Media/iTunes_Control/Music" "$R/Containers/Shared/AppGroup" <<'PY'
import os, struct, sys
for r in sys.argv[1:]:
    for d, _, fs in os.walk(r):
        for f in fs:
            if f.endswith((".flac", ".m4a")): open(os.path.join(d, f), "ab").write(struct.pack(">I", 250008) + b"free" + bytes(250000))
PY
  run -wide wide
  run -widgets widgets; } | tee tests.txt

# the widgets on a real home screen: written into the simulator's own layout, then photographed while a song plays
SB="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/SpringBoard"
xcrun simctl spawn "$UDID" pluginkit -m -v -i com.yrs.music.widget > widget.txt 2>&1 || true
ls "$SB" >> widget.txt 2>&1 || true
for f in IconState.plist DesiredIconState.plist; do [ -f "$SB/$f" ] && { echo "== $f"; plutil -p "$SB/$f"; } >> widget.txt; done || true
xcrun simctl launch "$UDID" com.yrs.music -play >/dev/null; sleep 6
home() {   # name sizes : these widgets on the first page, and photos of it
    n="$1"; shift
    python3 ../Tests/home.py "$SB" "$@" >> widget.txt 2>&1 || true
    xcrun simctl spawn "$UDID" launchctl kickstart -k user/foreground/com.apple.SpringBoard >> widget.txt 2>&1 || xcrun simctl spawn "$UDID" launchctl stop com.apple.SpringBoard >> widget.txt 2>&1 || true
    sleep 12; xcrun simctl launch "$UDID" com.yrs.music -play >> widget.txt 2>&1 || true; sleep 5
    xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null; sleep 1; xcrun simctl terminate "$UDID" com.apple.Preferences || true
    for i in 1 2 3; do sleep 8; xcrun simctl io "$UDID" screenshot home-$n$i.png 2>/dev/null || true; done
}
home large large
{ echo "== the widget's program"; W=$(pgrep -f PearlWidget.appex/PearlWidget | head -n 1); [ -n "$W" ] && footprint "$W" 2>/dev/null | grep phys_footprint; } >> widget.txt 2>&1 || true
G=$(xcrun simctl get_app_container "$UDID" com.yrs.music group.com.yrs.music 2>/dev/null || true); [ -n "$G" ] && { echo "== shared: $G"; ls -la "$G/front"; } >> widget.txt 2>&1 || true
xcrun simctl spawn "$UDID" log show --last 3m --style compact --predicate 'process CONTAINS "PearlWidget" OR (process == "chronod" AND eventMessage CONTAINS "com.yrs.music")' 2>/dev/null | grep -v taskservice | tail -120 >> widget.txt || true
# what iOS made of it: how heavy the drawn widgets are (it refuses more than 10 MB), and what the widget says about itself
{ echo "== drawn"; find "${D%/Data/Application/*}" -path "*com.apple.chrono*" -name "*timeline*" -path "*pearl*" -exec ls -l {} + 2>/dev/null | awk '{print $5, $9}' | sed 's#/Users.*PluginKitPlugin/##'; find "${D%/Containers/*}/Containers" -name ran -path "*/front/*" -exec sh -c 'cat "$1"; echo' _ {} \; ; } >> widget.txt 2>&1 || true
home small medium small
{ echo "== drawn"; find "${D%/Data/Application/*}" -path "*com.apple.chrono*" -name "*timeline*" -path "*pearl*" -exec ls -l {} + 2>/dev/null | awk '{print $5, $9}' | sed 's#/Users.*PluginKitPlugin/##'; } >> widget.txt 2>&1 || true
# the same with TrollStore's mix-ups
for v in app both; do
    xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
    # no song from before: what is shown must have come this way
    find "${D%/Containers/*}/Containers" -path "*/front/*" -type f -delete 2>/dev/null || true
    xcrun simctl install "$UDID" sim-$v/Pearl.app; sleep 3
    home $v medium small
    { echo "== $v: every place"; find "${D%/Data/Application/*}" "${D%/Containers/*}/Documents" -path "*/front/*" -exec ls -ld {} + 2>/dev/null; } >> widget.txt 2>&1 || true
    { echo "== $v: log"; xcrun simctl spawn "$UDID" log show --last 2m --style compact --predicate 'eventMessage CONTAINS "pearl places"' 2>/dev/null | cut -c1-420 | tail -12; xcrun simctl spawn "$UDID" log show --last 2m --style compact --predicate '(process == "chronod" AND (eventMessage CONTAINS "gtatracker" OR eventMessage CONTAINS "reloadAll" OR eventMessage CONTAINS "com.yrs.music"))' 2>/dev/null | cut -c1-420 | grep -i "reload\|gtatracker" | tail -30; } >> widget.txt || true
done
xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
xcrun simctl install "$UDID" sim/Pearl.app; sleep 3
xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true

# a real start and a real player, with the status bar
# filmed, because what counts here is what happens between two photos: the opening, coming back, and the light while a song plays
film opening
xcrun simctl launch "$UDID" com.yrs.music >/dev/null; sleep 5
xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null; sleep 4; xcrun simctl launch "$UDID" com.yrs.music >/dev/null; sleep 5
cut_
light
xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true; rm -rf "$D/Documents/Drum"
xcrun simctl launch "$UDID" com.yrs.music >/dev/null
sleep 3; xcrun simctl io "$UDID" screenshot real-list.png; xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
xcrun simctl launch "$UDID" com.yrs.music -player >/dev/null; sleep 6
xcrun simctl io "$UDID" screenshot real-player.png; xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true

# "phys_footprint" is how iOS counts an app's memory (what it judges when memory runs short).
xcrun simctl install "$UDID" sim/empty.app
secs() { ps -o time= -p "$1" | awk -F: '{ if (NF==3) print $1*3600+$2*60+$3; else print $1*60+$2 }'; }
measure() {   # label program
    sleep 12
    PID=$(pgrep -f "$2.app/$2" | head -n 1)
    printf '%-44s' "$1"
    footprint "$PID" 2>/dev/null | awk '/phys_footprint:/ {printf "memory %s %s", $2, $3}'
    a=$(secs "$PID"); sleep 20; b=$(secs "$PID")
    echo "   CPU $(echo "scale=2; ($b - $a) * 5" | bc)% of one core over 20 s"
    { echo "===== $1"; footprint "$PID" 2>/dev/null; } >> usage-detail.txt
}
go() { xcrun simctl launch "$UDID" "$@" >/dev/null; }
: > usage-detail.txt
{
    echo "Pearl on a simulated iPhone ($DT, $RT)"
    echo "size: $(du -k Pearl.ipa | cut -f1) KB .ipa, $(du -k Payload/Pearl.app/Pearl | cut -f1) KB program"
    go com.yrs.empty; measure "an empty app:" empty; xcrun simctl terminate "$UDID" com.yrs.empty
    go com.yrs.music; measure "the list, nothing playing:" Pearl; xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
    go com.yrs.music -play; measure "playing, list on screen:" Pearl; xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
    go com.yrs.music -focus; measure "playing, focus mode:" Pearl; xcrun simctl terminate "$UDID" com.yrs.music 2>/dev/null || true
    go com.yrs.music -player; measure "playing, player open:" Pearl
    go com.apple.Preferences; measure "playing in the background:" Pearl
} | tee usage.txt
xcrun simctl shutdown "$UDID" 2>/dev/null || true
grep -q "wrong" tests.txt && ! grep -qE "[1-9][0-9]* wrong|did not finish" tests.txt
