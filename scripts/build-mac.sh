#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build dist
stage=$(mktemp -d "${TMPDIR:-/tmp}/windowweather.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Window Weather.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
chmod 755 "$stage"
for arch in x86_64 arm64; do
  min=10.13; [ "$arch" = arm64 ] && min=11.0
  xcrun clang -arch "$arch" -mmacosx-version-min="$min" -fobjc-arc -O2 -Wall -Werror -Wno-deprecated-declarations mac/main.m -framework Cocoa -o "build/mac-$arch"
done
lipo -create build/mac-x86_64 build/mac-arm64 -output "$app/MacOS/WindowWeather"
cp mac/Info.plist "$app/Info.plist"
cp docs/index.html "$app/Resources/Browser.html"
if [ -f mac/Weather.icns ]; then cp mac/Weather.icns "$app/Resources/"; fi
xattr -cr "$stage/Window Weather.app"
identity=${DEVELOPER_ID_APPLICATION:-}
profile=${NOTARY_PROFILE:-}
if [[ -n "$identity" || -n "$profile" ]]; then
  : "${DEVELOPER_ID_APPLICATION:?Set the Developer ID Application signing identity}"
  : "${NOTARY_PROFILE:?Set the notarytool keychain profile}"
  codesign --force --options runtime --timestamp --sign "$identity" "$stage/Window Weather.app"
else
  codesign --force --sign - "$stage/Window Weather.app"
fi
codesign --verify --deep --strict "$stage/Window Weather.app"
cp docs/index.html "$stage/Window Weather Browser.html"
cp mac/Install.txt "$stage/Start Here.txt"
ln -s /Applications "$stage/Applications"
image="dist/WindowWeather-1.0.1-Mac-Universal.dmg"
hdiutil create -quiet -ov -fs HFS+ -volname 'Window Weather' -srcfolder "$stage" -format UDZO "$image"
if [[ -n "$identity" ]]; then
  codesign --timestamp --sign "$identity" "$image"
  xcrun notarytool submit "$image" --keychain-profile "$profile" --wait
  xcrun stapler staple "$image"
  xcrun stapler validate "$image"
  spctl --assess --type open --context context:primary-signature "$image"
fi
