#!/bin/sh
# Builds build/Pearl.ipa for iPhone (iOS 15 and later, so the iPhone 6s too). Needs a Mac with Xcode.
#   sh build.sh               Pearl.ipa (for TrollStore, may read every folder) and Pearl-plain.ipa (no special rights)
#   sh build.sh --simulator   also a copy for the simulator with the tests inside
set -eu
cd "$(dirname "$0")"
rm -rf build
mkdir -p build

app() {   # sdk target dir name id flags sources...
    sdk="$1"; target="$2"; a="$3/$4.app"; name="$4"; id="$5"; flags="$6"; shift 6
    mkdir -p "$a"
    # -Osize: the smallest code; no libraries, so the app is just this
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$target" -Osize -wmo -parse-as-library $flags "$@" -o "$a/$name"
    xcrun strip -x "$a/$name" 2>/dev/null || true
    cp Info.plist "$a/Info.plist"
    v=$(xcrun -sdk "$sdk" --show-sdk-version)
    plutil -replace CFBundleExecutable -string "$name" "$a/Info.plist"
    plutil -replace CFBundleIdentifier -string "$id" "$a/Info.plist"
    plutil -insert DTPlatformName -string "$sdk" "$a/Info.plist"
    plutil -insert DTSDKName -string "$sdk$v" "$a/Info.plist"
    plutil -insert DTPlatformVersion -string "$v" "$a/Info.plist"
    plutil -convert binary1 "$a/Info.plist"
    cp Icons/*.png Pictures/*.png Fonts/*.ttf "$a/"
    printf 'APPL????' > "$a/PkgInfo"
}
all="Sources/App.swift Sources/Core/*.swift Sources/System/*.swift Sources/UI/*.swift"

app iphoneos arm64-apple-ios15.0 build/Payload Pearl com.yrs.music "" $all
codesign -f -s - --timestamp=none build/Payload/Pearl.app
(cd build && zip -qry Pearl-plain.ipa Payload)
codesign -f -s - --timestamp=none --entitlements Folders.entitlements build/Payload/Pearl.app
(cd build && zip -qry Pearl.ipa Payload)
codesign -d --entitlements - build/Payload/Pearl.app 2>&1 | tail -20
echo "Pearl.ipa: $(du -k build/Pearl.ipa | cut -f1) KB, program $(du -k build/Payload/Pearl.app/Pearl | cut -f1) KB"

if [ "${1:-}" = "--simulator" ]; then
    t="$(uname -m)-apple-ios15.0-simulator"
    app iphonesimulator "$t" build/sim Pearl com.yrs.music "-DDEMO" $all Tests/Demo.swift
    codesign -f -s - --timestamp=none build/sim/Pearl.app
    # an empty app, to measure what iOS itself costs every app with a screen
    app iphonesimulator "$t" build/sim empty com.yrs.empty "" Baseline/Empty.swift
    plutil -replace CFBundleDisplayName -string empty build/sim/empty.app/Info.plist
    codesign -f -s - --timestamp=none build/sim/empty.app
fi
