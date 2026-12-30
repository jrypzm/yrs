#!/bin/sh
# Builds build/Diver.ipa for iPhone (iOS 15 and later). Needs a Mac with Xcode. With --simulator also a copy that tests itself.
set -eu
cd "$(dirname "$0")"; rm -rf build; mkdir -p build
app() {   # sdk target dir flags sources...
    sdk="$1"; a="$3/Diver.app"; t="$2"; f="$4"; shift 4; mkdir -p "$a"
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$t" -O -wmo -parse-as-library $f "$@" -o "$a/Diver"
    xcrun strip -x "$a/Diver" 2>/dev/null || true
    cp Info.plist "$a/Info.plist"; v=$(xcrun -sdk "$sdk" --show-sdk-version)
    plutil -insert DTPlatformName -string "$sdk" "$a/Info.plist"; plutil -insert DTSDKName -string "$sdk$v" "$a/Info.plist"; plutil -insert DTPlatformVersion -string "$v" "$a/Info.plist"
    plutil -convert binary1 "$a/Info.plist"; cp Icons/*.png Pictures/*.jpg Fonts/*.ttf NOTICE "$a/"; printf 'APPL????' > "$a/PkgInfo"
    codesign -f -s - --timestamp=none "$a"
}
app iphoneos arm64-apple-ios15.0 build/Payload "" Sources/*.swift
(cd build && zip -qry Diver.ipa Payload); echo "Diver.ipa: $(du -k build/Diver.ipa | cut -f1) KB"
[ "${1:-}" = "--simulator" ] && app iphonesimulator "$(uname -m)-apple-ios15.0-simulator" build/sim "-DDEMO" Sources/*.swift Tests/Demo.swift
exit 0
