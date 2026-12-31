#!/bin/sh
# What Pearl costs, on a simulated iPhone with the screen of a 6s. Prints a table.
set -eu
cd "$(dirname "$0")/build"
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(r[-1]['identifier'])")
for DT in $(xcrun simctl list devicetypes -j | python3 -c "import json,sys; i=[x['identifier'] for x in json.load(sys.stdin)['devicetypes']]; print(' '.join([x for x in reversed(i) if 'iPhone-SE' in x]+[x for x in reversed(i) if '.iPhone-' in x]))"); do UDID=$(xcrun simctl create battery "$DT" "$RT" 2>/dev/null) && break; done
echo "$DT $RT"
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" sim/Pearl.app; D=$(xcrun simctl get_app_container "$UDID" com.yrs.music data)
python3 ../Tests/songs.py "$D/Documents" ../../music/app/src/test/resources/covers
sleep 60                                                # a new phone is busy with itself at first
xcrun simctl launch "$UDID" com.yrs.music -battery >/dev/null
S="$D/tmp/shots"; till() { for i in $(seq 1 600); do [ -f "$S/$1" ] && return 0; sleep 0.5; done; echo "never came to $1"; cat "$S/so-far.txt"; exit 1; }
till leave.txt; xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null
till back.txt; for i in 1 2 3 4 5; do xcrun simctl launch "$UDID" com.yrs.music >/dev/null; sleep 5; xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null; sleep 4; done
till done.txt; cat "$S/done.txt" | tee battery.txt


