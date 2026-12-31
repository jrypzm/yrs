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
    cp Icons/*.png Pictures/*.png Fonts/*.ttf NOTICE "$a/"
    printf 'APPL????' > "$a/PkgInfo"
}
widget() {   # sdk target dir rights : the widgets, inside the app, and the little door to them
    sdk="$1"; target="$2"; rights="$4"; a="$3/Pearl.app"; x="$a/PlugIns/PearlWidget.appex"; ents=""
    mkdir -p "$x" "$a/Frameworks"
    # the simulator reads its rights from inside the program, not from the signature
    [ "$sdk" = iphonesimulator ] && ents="-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker $rights"
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$target" -Osize -wmo -parse-as-library -application-extension -module-name PearlWidget -DWIDGET ${mix:-} $ents -Xlinker -e -Xlinker _NSExtensionMain \
        Widget/Card.swift Widget/Widgets.swift Sources/Core/Show.swift Sources/System/Shelf.swift -o "$x/PearlWidget"
    xcrun -sdk "$sdk" swiftc -swift-version 5 -target "$target" -Osize -wmo -parse-as-library -module-name Reach ${mix:-} -emit-library Reach/Reach.swift -Xlinker -install_name -Xlinker @rpath/Reach.dylib -o "$a/Frameworks/Reach.dylib"
    xcrun strip -x "$x/PearlWidget" "$a/Frameworks/Reach.dylib" 2>/dev/null || true
    cp Widget/Info.plist "$x/Info.plist"
    v=$(xcrun -sdk "$sdk" --show-sdk-version)
    plutil -insert DTPlatformName -string "$sdk" "$x/Info.plist"; plutil -insert DTSDKName -string "$sdk$v" "$x/Info.plist"; plutil -insert DTPlatformVersion -string "$v" "$x/Info.plist"
    plutil -convert binary1 "$x/Info.plist"
    cp Widget/*.jpg Fonts/inter_medium.ttf Fonts/interdisplay_bold.ttf "$x/"
}
sign() {   # app rights widget-rights : from the inside out
    codesign -f -s - --timestamp=none "$1/Frameworks/Reach.dylib"
    codesign -f -s - --timestamp=none --entitlements "$3" "$1/PlugIns/PearlWidget.appex"
    codesign -f -s - --timestamp=none --entitlements "$2" "$1"
}
all="Sources/App.swift Sources/Core/*.swift Sources/System/*.swift Sources/UI/*.swift"

app iphoneos arm64-apple-ios15.0 build/Payload Pearl com.yrs.music "" $all
widget iphoneos arm64-apple-ios15.0 build/Payload Widget/Widget.entitlements
sign build/Payload/Pearl.app Widget/Widget.entitlements Widget/Widget.entitlements
(cd build && zip -qry Pearl-plain.ipa Payload)
sign build/Payload/Pearl.app Folders.entitlements Widget/Troll.entitlements
(cd build && zip -qry Pearl.ipa Payload)
codesign -d --entitlements - build/Payload/Pearl.app 2>&1 | tail -24
codesign -d --entitlements - build/Payload/Pearl.app/PlugIns/PearlWidget.appex 2>&1 | tail -12
codesign --verify --deep --strict build/Payload/Pearl.app && echo "signature holds"
echo "Pearl.ipa: $(du -k build/Pearl.ipa | cut -f1) KB, program $(du -k build/Payload/Pearl.app/Pearl | cut -f1) KB"

if [ "${1:-}" = "--simulator" ]; then
    t="$(uname -m)-apple-ios15.0-simulator"
    app iphonesimulator "$t" build/sim Pearl com.yrs.music "-DDEMO -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker Widget/Widget.entitlements" $all Widget/Card.swift Tests/Demo.swift Tests/Battery.swift
    mix="-DTRACE"
    widget iphonesimulator "$t" build/sim Widget/Widget.entitlements
    sign build/sim/Pearl.app Widget/Widget.entitlements Widget/Widget.entitlements
    # TrollStore, as it is: iOS takes the app for another one ("GTA Tracker") and keeps it from the shared folder
    app iphonesimulator "$t" build/sim-app Pearl com.yrs.music "-DDEMO -DTRACE" $all Widget/Card.swift Tests/Demo.swift Tests/Battery.swift
    cp -R build/sim/Pearl.app/PlugIns build/sim/Pearl.app/Frameworks build/sim-app/Pearl.app/
    codesign -f -s - --timestamp=none -i com.icraze.gtatracker build/sim-app/Pearl.app
    # and as it was before 2.0.10: the widget too
    mkdir -p build/sim-both; cp -R build/sim-app/Pearl.app build/sim-both/
    widget iphonesimulator "$t" build/sim-both Widget/None.entitlements
    codesign -f -s - --timestamp=none -i com.icraze.gtatracker build/sim-both/Pearl.app/PlugIns/PearlWidget.appex
    codesign -f -s - --timestamp=none -i com.icraze.gtatracker build/sim-both/Pearl.app
    # an empty app, to measure what iOS itself costs every app with a screen
    app iphonesimulator "$t" build/sim empty com.yrs.empty "" Baseline/Empty.swift
    plutil -replace CFBundleDisplayName -string empty build/sim/empty.app/Info.plist
    codesign -f -s - --timestamp=none build/sim/empty.app
fi
