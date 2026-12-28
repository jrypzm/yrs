#!/bin/sh
# Puts Apple's iOS 15.5 simulator on this Mac (5 GB, from Apple's own server), to test on what an iPhone 6s really runs.
set -eux
cd "$(dirname "$0")/build"
df -h / | tail -1
W=$(mktemp -d); R="/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 15.5.simruntime"
curl -fsSL --retry 3 -o "$W/r.dmg" "https://devimages-cdn.apple.com/downloads/xcode/simulators/com.apple.pkg.iPhoneSimulatorSDK15_5-15.5.1.1653527639.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$W/m" "$W/r.dmg"
ls "$W/m"
pkgutil --expand "$W"/m/*.pkg "$W/x"
hdiutil detach -quiet "$W/m"; rm "$W/r.dmg"
sed -i '' "s#<pkg-info#<pkg-info install-location=\"$R\"#; s#install-location=\"/\"##" "$W/x/PackageInfo"
head -c 600 "$W/x/PackageInfo"
pkgutil --flatten "$W/x" "$W/r.pkg"; rm -rf "$W/x"
sudo installer -pkg "$W/r.pkg" -target /
rm -rf "$W"
sudo killall -9 com.apple.CoreSimulator.CoreSimulatorService 2>/dev/null || true
sleep 5; xcrun simctl list runtimes
xcrun simctl list runtimes -j | python3 -c "import json,sys; print([x['identifier'] for x in json.load(sys.stdin)['runtimes'] if x['version'].startswith('15.5')][0])" > old-runtime
cat old-runtime
