#!/bin/sh
# Builds app/build/Glancelet-<version>.dmg for Apple silicon and Intel.
#
# With a "Developer ID Application" certificate in the keychain the result is signed and
# notarized. Store the notary login once under the name "glancelet":
#     xcrun notarytool store-credentials glancelet
#
# --unsigned skips both, to try the packaging. Other Macs will refuse to open that DMG
# until the user allows it in System Settings > Privacy & Security.
set -eu
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
dmg=build/Glancelet-$version.dmg

if [ "${1:-}" = --unsigned ]; then
    identity=
else
    identity=${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Developer ID Application/ { print $2; exit }')}
    [ -n "$identity" ] || { echo "No Developer ID Application certificate. Use --unsigned to try the packaging." >&2; exit 1; }
fi

CODESIGN_IDENTITY=$identity scripts/build-app.sh --universal
codesign --verify --strict --deep build/Glancelet.app

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -n "$identity" ]; then
    # The app gets its own ticket so that it opens offline after being copied out.
    ditto -c -k --keepParent build/Glancelet.app "$work/app.zip"
    xcrun notarytool submit "$work/app.zip" --keychain-profile glancelet --wait
    xcrun stapler staple build/Glancelet.app
fi

mkdir "$work/disk"
cp -R build/Glancelet.app "$work/disk/"
ln -s /Applications "$work/disk/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname Glancelet -srcfolder "$work/disk" -fs HFS+ -format UDZO "$dmg"

if [ -n "$identity" ]; then
    codesign --timestamp --sign "$identity" "$dmg"
    xcrun notarytool submit "$dmg" --keychain-profile glancelet --wait
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature "$dmg"
fi
shasum -a 256 "$dmg"
