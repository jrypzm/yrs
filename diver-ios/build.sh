#!/bin/sh
# Builds build/Diver.ipa for iPhone (iOS 15 and later). Needs a Mac with Xcode. With --simulator also a copy that tests itself.
set -eu
cd "$(dirname "$0")"; rm -rf build; mkdir -p build
stamp() { v=$(xcrun -sdk "$2" --show-sdk-version); plutil -insert DTPlatformName -string "$2" "$1"; plutil -insert DTSDKName -string "$2$v" "$1"; plutil -insert DTPlatformVersion -string "$v" "$1"; plutil -convert binary1 "$1"; }
app() {   # sdk target dir flags sources...
    sdk="$1"; a="$3/Diver.app"; x="$a/PlugIns/DiverShare.appex"; t="$2"; f="$4"; shift 4; mkdir -p "$x"
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$t" -O -wmo -parse-as-library $f "$@" -o "$a/Diver"
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$t" -O -wmo -parse-as-library -application-extension -module-name DiverShare -Xlinker -e -Xlinker _NSExtensionMain Share/Share.swift Sources/Tube.swift Sources/Wire.swift Sources/Box.swift Sources/Bring.swift -o "$x/DiverShare"
    xcrun strip -x "$a/Diver" "$x/DiverShare" 2>/dev/null || true
    cp Info.plist "$a/Info.plist"; cp Share/Info.plist "$x/Info.plist"; stamp "$a/Info.plist" "$sdk"; stamp "$x/Info.plist" "$sdk"
    cp Icons/*.png Pictures/*.jpg Fonts/*.ttf NOTICE "$a/"; cp Icons/*.png Fonts/inter_regular.ttf Fonts/inter_medium.ttf "$x/"; printf 'APPL????' > "$a/PkgInfo"
    codesign -f -s - --timestamp=none --entitlements Share/Share.entitlements "$x"; codesign -f -s - --timestamp=none "$a"
}
app iphoneos arm64-apple-ios15.0 build/Payload "" Sources/*.swift
codesign -d --entitlements - build/Payload/Diver.app/PlugIns/DiverShare.appex 2>&1 | tail -14
(cd build && zip -qry Diver.ipa Payload); echo "Diver.ipa: $(du -k build/Diver.ipa | cut -f1) KB"
[ "${1:-}" = "--simulator" ] && app iphonesimulator "$(uname -m)-apple-ios15.0-simulator" build/sim "-DDEMO" Sources/*.swift Tests/Demo.swift Share/Share.swift
exit 0
