#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "Install on a Mac with macOS 14 or later."; exit 1; fi
if pgrep -x -u "$(id -u)" Fragments >/dev/null; then
  echo "Quit the running Fragments app with F → Quit Fragments, then run this installer again."
  exit 1
fi
bash TestCore.command
bash Build.command --build-only
target="$HOME/Applications/Fragments.app"
mkdir -p "$HOME/Applications"
stage="$(mktemp -d "$HOME/Applications/.Fragments.XXXXXX")"
ditto "$PWD/dist/Fragments.app" "$stage/Fragments.app"
codesign --verify --deep --strict "$stage/Fragments.app"
backup=""
if [[ -e "$target" ]]; then
  if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist" 2>/dev/null || true)" != "local.fragments.desktop" ]]; then
    echo "An unrelated app already uses this name. Opening the local build instead."
    open "$stage/Fragments.app"
    exit 0
  fi
  backup="$HOME/Applications/Fragments-backup-$(date +%Y%m%d-%H%M%S)-$$.app"
  mv "$target" "$backup"
fi
if ! mv "$stage/Fragments.app" "$target"; then
  if [[ -n "$backup" ]]; then mv "$backup" "$target"; fi
  exit 1
fi
rmdir "$stage"
echo "Installed in $target"
open "$target"
