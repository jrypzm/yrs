#!/usr/bin/env bash
# Runs inside the CI emulator: installs the APK, sets the screen to a Galaxy S24 Ultra's default
# (1080x2340 at 450 dpi, i.e. 384 dp wide), opens each screen through the app's demo hook and takes a
# screenshot, then records memory and frame timing while scrolling the grid.
set -u
APK="$1"; OUT="$2"
PKG=com.yrs.pins
ACT=$PKG/app.yrs.pins.MainActivity
mkdir -p "$OUT"

adb wait-for-device
adb shell wm size 1080x2340
adb shell wm density 450
adb shell settings put system screen_off_timeout 1800000
# skip Android's one-time "Viewing full screen" tip, which would cover the picture viewer
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r "$APK"
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true

# warm up once so the WebView user agent and caches exist
adb shell am start -W -n $ACT >/dev/null; sleep 8

shot() {   # name, demo ("" for none), seconds to wait
  adb shell am force-stop $PKG
  # quoted inside the device shell too, or a query with spaces arrives as its first word only
  if [ -n "$2" ]; then adb shell "am start -W -n $ACT --es demo '$2'" >/dev/null
  else adb shell am start -W -n $ACT >/dev/null; fi
  sleep "$3"
  adb exec-out screencap -p > "$OUT/$1.png"
  echo "shot $1 ($(stat -c %s "$OUT/$1.png") bytes)"
}

shot 01-welcome ""              5
shot 02-search  "search:cozy living room" 14
shot 03-boards  "boards:cozy living room" 12
shot 04-people  "people:interior design" 12
shot 05-videos  "videos:recipes"  14
shot 06-pin     "pin:cozy living room"    16
shot 07-viewer  "viewer:cozy living room" 18
shot 08-select  "select:cozy living room" 16
shot 09-video   "play:easy dinner recipes" 22
shot 10-diag    "diag:"                    12

# frame timing and memory while scrolling a grid of pins
adb shell am force-stop $PKG
adb shell "am start -W -n $ACT --es demo 'search:cozy living room'" >/dev/null
sleep 14
adb shell dumpsys gfxinfo $PKG reset >/dev/null
for i in 1 2 3 4 5 6 7 8; do adb shell input swipe 540 1900 540 500 220; sleep 1; done
for i in 1 2 3 4; do adb shell input swipe 540 600 540 1900 220; sleep 1; done
adb exec-out screencap -p > "$OUT/09-scrolled.png"
{
  echo "== yrs. pins on an emulated S24 Ultra screen (1080x2340, 450 dpi). Software GPU: frame times are only a rough guide."
  adb shell dumpsys gfxinfo $PKG | sed -n '/Total frames rendered/,/Number Frame deadline missed/p'
  echo
  adb shell dumpsys meminfo $PKG | sed -n '/App Summary/,/TOTAL SWAP/p'
} > "$OUT/usage.txt"
cat "$OUT/usage.txt"
