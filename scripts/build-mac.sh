#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build dist
stage=$(mktemp -d "${TMPDIR:-/tmp}/windowweather.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Window Weather.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
for arch in x86_64 arm64; do
  min=10.13; [ "$arch" = arm64 ] && min=11.0
  xcrun clang -arch "$arch" -mmacosx-version-min="$min" -fobjc-arc -O2 -Wall -Werror -Wno-deprecated-declarations mac/main.m -framework Cocoa -o "build/mac-$arch"
done
lipo -create build/mac-x86_64 build/mac-arm64 -output "$app/MacOS/WindowWeather"
cp mac/Info.plist "$app/Info.plist"
cp docs/index.html "$app/Resources/Browser.html"
if [ -f mac/Weather.icns ]; then cp mac/Weather.icns "$app/Resources/"; fi
xattr -cr "$stage/Window Weather.app"
codesign --force --sign - "$stage/Window Weather.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -fs HFS+ -volname 'Window Weather' -srcfolder "$stage" -format UDZO dist/WindowWeather-1.0.0-Mac-Universal.dmg
