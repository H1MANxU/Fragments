#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "Build on a Mac with macOS 14 or later."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Install Apple's developer tools with xcode-select --install and run this again."
  exit 1
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
target="$(uname -m)-apple-macosx14.0"
app="dist/Fragments.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build
echo "Compiling Fragments for $target"
for file in Geometry Metrics; do
  xcrun --sdk macosx clang -target "$target" -isysroot "$sdk" -O2 -I Sources/DeskCore/include \
    -c "Sources/DeskCore/$file.c" -o "build/$file.o"
done
xcrun --sdk macosx swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -O -target "$target" \
  -I Sources/DeskCore/include Sources/Fragments/*.swift build/Geometry.o build/Metrics.o \
  -framework IOKit -framework EventKit -framework AVFoundation -lsqlite3 -o "$app/Contents/MacOS/Fragments"
cp Info.plist "$app/Contents/Info.plist"
if [[ -f "$app/Contents/Resources/Ye.gif" ]]; then rm -f "$app/Contents/Resources/Ye.gif"; fi
cp Sources/Fragments/Resources/Scenes.png "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ "${1:-}" != --build-only ]]; then open "$app"; fi
