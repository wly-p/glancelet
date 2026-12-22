#!/bin/sh
# Builds app/build/Glancelet.app for this Mac, or for Apple silicon and Intel with --universal.
# Set CODESIGN_IDENTITY to sign with a certificate.
set -eu
cd "$(dirname "$0")/.."
app=build/Glancelet.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [ "${1:-}" = --universal ]; then
    # One build per processor: building both at once needs Xcode's build system.
    for arch in arm64 x86_64; do
        swift build -c release --product Glancelet --triple "$arch-apple-macosx14.0"
    done
    lipo -create -output "$app/Contents/MacOS/Glancelet" \
        .build/arm64-apple-macosx/release/Glancelet .build/x86_64-apple-macosx/release/Glancelet
else
    swift build -c release --product Glancelet
    cp .build/release/Glancelet "$app/Contents/MacOS/"
fi
strip -S "$app/Contents/MacOS/Glancelet"  # debug symbols hold paths of the Mac that built it
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/AppIcon.icns Resources/*.lproj Resources/Fonts Resources/Firmware "$app/Contents/Resources/"
plutil -lint -s "$app/Contents/Info.plist" "$app"/Contents/Resources/*.lproj/Localizable.strings
# Notarization needs a secure timestamp, which only a real certificate can get.
if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$app"
else
    codesign --force --options runtime --sign - "$app"
fi
echo "$PWD/$app"
