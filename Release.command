#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:---unsigned}"
case "$mode" in --unsigned|--notarize) ;; *) echo "Usage: bash Release.command [--unsigned|--notarize]"; exit 2;; esac
[[ $# -le 1 ]] || exit 2
[[ "$(uname -s)" == Darwin ]] || { echo "Run on macOS with Xcode or Command Line Tools."; exit 1; }
sdk="$(xcrun --sdk macosx --show-sdk-path)"
version="$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Unexpected version: $version"; exit 1; }
notary_args=()
if [[ "$mode" == --notarize ]]; then
  : "${FRAGMENTS_SIGN_IDENTITY:?Developer ID Application identity required}"
  [[ "$FRAGMENTS_SIGN_IDENTITY" == "Developer ID Application:"* ]] || { echo "Use a Developer ID Application certificate."; exit 1; }
  if [[ -n "${FRAGMENTS_NOTARY_PROFILE:-}" ]]; then
    notary_args=(--keychain-profile "$FRAGMENTS_NOTARY_PROFILE")
  else
    : "${FRAGMENTS_NOTARY_KEY:?Path to App Store Connect team API key required}"
    : "${FRAGMENTS_NOTARY_KEY_ID:?Key ID required}"
    : "${FRAGMENTS_NOTARY_ISSUER_ID:?Issuer ID required}"
    [[ -f "$FRAGMENTS_NOTARY_KEY" ]] || exit 1
    notary_args=(--key "$FRAGMENTS_NOTARY_KEY" --key-id "$FRAGMENTS_NOTARY_KEY_ID" --issuer "$FRAGMENTS_NOTARY_ISSUER_ID")
  fi
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/fragments-release.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/Fragments.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for arch in arm64 x86_64; do
  target="$arch-apple-macosx14.0"
  mkdir -p "$work/$arch"
  echo "Compiling $target"
  for file in Geometry Metrics; do
    xcrun --sdk macosx clang -target "$target" -isysroot "$sdk" -O2 -I Sources/DeskCore/include -c "Sources/DeskCore/$file.c" -o "$work/$arch/$file.o"
  done
  xcrun --sdk macosx swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -O -target "$target" \
    -I Sources/DeskCore/include Sources/Fragments/*.swift "$work/$arch/Geometry.o" "$work/$arch/Metrics.o" \
    -framework IOKit -framework EventKit -framework AVFoundation -lsqlite3 -o "$work/$arch/Fragments"
done
binary="$app/Contents/MacOS/Fragments"
xcrun lipo -create "$work/arm64/Fragments" "$work/x86_64/Fragments" -output "$binary"
chmod +x "$binary"
archs="$(xcrun lipo -archs "$binary")"
echo "Architectures: $archs"
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || exit 1
xcrun lipo -info "$binary"
cp Info.plist "$app/Contents/Info.plist"
cp Sources/Fragments/Resources/Scenes.png "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
suffix="-unnotarized"
if [[ "$mode" == --notarize ]]; then
  codesign --force --options runtime --timestamp --entitlements Release.entitlements.plist --sign "$FRAGMENTS_SIGN_IDENTITY" "$app"
  codesign --verify --deep --strict "$app"
  ditto -c -k --keepParent "$app" "$work/submission.zip"
  xcrun notarytool submit "$work/submission.zip" "${notary_args[@]}" --wait --output-format json > "$work/notary.json"
  status="$(plutil -extract status raw -o - "$work/notary.json")"
  if [[ "$status" != Accepted ]]; then
    cat "$work/notary.json"
    echo "Notarization was not accepted; no new release generated."
    exit 1
  fi
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  spctl --assess --type execute --verbose "$app"
  suffix=""
else
  codesign --force --sign - "$app"
fi
codesign --verify --deep --strict "$app"
if [[ "${FRAGMENTS_RELEASE_SELF_TEST:-0}" == 1 ]]; then
  "$binary" --self-test
fi
name="Fragments-$version-universal${suffix}.zip"
ditto -c -k --keepParent "$app" "$work/$name"
(cd "$work"; shasum -a 256 "$name" > "$name.sha256"; shasum -a 256 -c "$name.sha256")
mkdir -p dist/release
mv "$work/$name" "$work/$name.sha256" dist/release/
echo "Release: dist/release/$name"\n