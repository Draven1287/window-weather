#!/bin/bash
# Test Finder's actual LaunchServices reopen route using a uniquely identified app.
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d "${TMPDIR:-/tmp}/weather-reopen.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Weather Reopen Test.app"
mkdir -p "$app/Contents/MacOS"
/usr/bin/clang -fobjc-arc -O2 -Wall -Werror -Wno-deprecated-declarations \
  mac/main.m -framework Cocoa -o "$app/Contents/MacOS/WindowWeather"
cp mac/Info.plist "$app/Contents/Info.plist"
test_id="io.github.draven1287.weather-reopen-test.$(uuidgen)"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $test_id" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
/usr/bin/open -n -W --env WEATHER_TEST_FINDER_REOPEN=1 \
  --stdout "$stage/stdout" --stderr "$stage/stderr" "$app" --args --self-test
cat "$stage/stderr" >&2
cat "$stage/stdout"
grep -q 'close/reopen, minimize/reopen' "$stage/stdout"
