#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build dist
for pair in 'i686 x86' 'x86_64 x64' 'aarch64 arm64'; do
  read -r target name <<< "$pair"
  "$target-w64-mingw32-windres" -I windows windows/app.rc "build/$name.res.o"
  "$target-w64-mingw32-gcc" -std=c11 -Os -Wall -Wextra -Werror -municode -mwindows -static windows/main.c "build/$name.res.o" -lgdi32 -ladvapi32 -o "build/$name.exe"
done
makensis -V2 windows/setup.nsi
