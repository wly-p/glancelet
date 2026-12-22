#!/bin/sh
# Builds app/build/Glancelet.app. Set CODESIGN_IDENTITY to sign with a certificate.
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Glancelet
app=build/Glancelet.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Glancelet "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/AppIcon.icns Resources/*.lproj Resources/Fonts "$app/Contents/Resources/"
plutil -lint -s "$app/Contents/Info.plist" "$app"/Contents/Resources/*.lproj/Localizable.strings
codesign --force --options runtime --sign "${CODESIGN_IDENTITY:--}" "$app"
echo "$PWD/$app"
