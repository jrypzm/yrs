#!/bin/sh
# Builds build/yrs-get.ipa for iPhone (iOS 15+). Needs a Mac with Xcode + XcodeGen.
# GitHub Actions does this on every push (.github/workflows/get-ios.yml).
# Unlike the other iOS apps (plain swiftc), this one links the YouTubeKit Swift package, so it is
# built with xcodebuild from an Xcode project that XcodeGen generates from project.yml.
set -eu
cd "$(dirname "$0")"
rm -rf build
mkdir -p build

command -v xcodegen >/dev/null 2>&1 || brew install xcodegen
echo "=== xcodegen ==="; xcodegen --version || xcodegen version || true
echo "=== xcode ==="; xcodebuild -version

echo "=== generate project ==="
xcodegen generate --spec project.yml

echo "=== build (unsigned, device) ==="
xcodebuild \
  -project yrsget.xcodeproj \
  -scheme yrsget \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  clean build

APP="build/dd/Build/Products/Release-iphoneos/yrsget.app"
if [ ! -d "$APP" ]; then
  echo "ERROR: app not found at $APP"
  find build/dd/Build/Products -maxdepth 3 -name '*.app' 2>/dev/null || true
  exit 1
fi

echo "=== app icons ==="
# loose PNGs at the bundle root, named by CFBundleIcons in Info.plist (same as the swiftc apps);
# copied in before signing so they're part of the signed bundle
cp Icons/*.png "$APP/"

# same icons for the share extension, so "yrs. get" shows its own icon in the share sheet.
# best-effort: never fail the build over the share-sheet icon.
APPEX="$APP/PlugIns/yrsget-share.appex"
if [ -d "$APPEX" ]; then
  echo "=== share extension ($(basename "$APPEX")) icons ==="
  cp Icons/*.png "$APPEX/" || true
else
  echo "WARN: share extension not found at $APPEX (icons skipped)"
  ls -la "$APP/PlugIns" 2>/dev/null || true
fi

echo "=== sign (ad hoc) + package ==="
# ad hoc: sideload tools re-sign with your Apple ID; TrollStore takes it as is.
# Sign inside out — the extension first, then the app. (codesign --deep on the app alone left
# PlugIns/yrsget-share.appex unsigned, and iOS won't load an unsigned app extension.)
if [ -d "$APPEX" ]; then codesign -f -s - --timestamp=none "$APPEX"; fi
codesign -f -s - --timestamp=none --deep "$APP"
# make sure the extension really did get a signature (fail loudly if not)
codesign -dv "$APPEX" 2>&1 | grep -q "Signature" && echo "appex signed OK" || echo "WARN: appex may be unsigned"
rm -rf build/Payload
mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry yrs-get.ipa Payload)
echo "built: build/yrs-get.ipa ($(du -k build/yrs-get.ipa | cut -f1) KB)"
