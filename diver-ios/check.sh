#!/bin/sh
# Puts the test copy on a simulated iPhone and lets it use itself. OLD=yes: iOS 15.5, what an iPhone 6s runs.
set -u
cd "$(dirname "$0")"
if [ "${OLD:-}" = yes ]; then (cd ../music-ios && mkdir -p build && sh old.sh > ../diver-ios/build/old.log 2>&1); RT=$(cat ../music-ios/build/old-runtime); D=$(xcrun simctl create diver "iPhone 6s" "$RT" || xcrun simctl create diver "iPhone SE (2nd generation)" "$RT")
else RT=$(xcrun simctl list runtimes | grep -E "^iOS" | tail -1 | grep -oE "com.apple[^ ]*"); D=$(xcrun simctl create diver "iPhone SE (3rd generation)" "$RT"); fi
echo "on $RT"; xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" -b > /dev/null; sleep 20
xcrun simctl install "$D" build/sim/Diver.app; C=$(xcrun simctl get_app_container "$D" com.yrs.diver data)
wait_() { for i in $(seq 1 "$2"); do grep -q "$3" "$C/tmp/$1.txt" 2>/dev/null && return; sleep 1; done; }
xcrun simctl launch "$D" com.yrs.diver; wait_ first 330 END; xcrun simctl io "$D" screenshot build/screen.png
xcrun simctl terminate "$D" com.yrs.diver; sleep 2
xcrun simctl launch "$D" com.yrs.diver -many; wait_ many 40 GO; sleep 0.4; xcrun simctl launch "$D" com.apple.Preferences; sleep 25
echo "songs on the phone after 25 s with Diver closed: $(ls "$C"/Documents/*.m4a | wc -l)" | tee build/closed.txt
xcrun simctl terminate "$D" com.yrs.diver; sleep 1; xcrun simctl launch "$D" com.yrs.diver -again; wait_ again 40 END
n0=$(ls "$C"/Documents/*.m4a | wc -l); xcrun simctl terminate "$D" com.yrs.diver; xcrun simctl openurl "$D" "diver://get?v=dQw4w9WgXcQ"; sleep 12; xcrun simctl io "$D" screenshot build/given.png
echo "songs before and after a link from another app: $n0 $(ls "$C"/Documents/*.m4a | wc -l)" | tee build/given.txt; xcrun simctl spawn "$D" pluginkit -m -v 2>/dev/null | grep -i diver | tee -a build/given.txt
xcrun simctl terminate "$D" com.yrs.diver; xcrun simctl spawn "$D" launchctl list > /dev/null 2>&1; xcrun simctl io "$D" screenshot build/icon.png
for n in first many again; do echo "== $n"; cat "$C/tmp/$n.txt"; done | tee build/tests.txt
cp "$C"/tmp/*.png build/; mkdir -p build/songs; cp "$C/Documents/Rick Astley - Song 0.m4a" build/songs/; cp ~/Library/Logs/DiagnosticReports/Diver* build/ 2>/dev/null
! grep -q WRONG build/tests.txt
