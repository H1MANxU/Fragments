#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "Run this on your Mac."; exit 1; fi
app="$PWD/dist/Fragments.app"
if [[ ! -x "$app/Contents/MacOS/Fragments" ]]; then
  bash Build.command --build-only
fi
codesign --verify --deep --strict "$app"
if pgrep -x -u "$(id -u)" Fragments >/dev/null; then
  open "$app"
  echo "Fragments is already running. Choose F → Open Fragments in the menu bar."
  exit 0
fi
ticket="$(uuidgen | tr a-f A-F)"
statusFile="${TMPDIR:-/tmp}/Fragments-$ticket"
echo "Opening Fragments Studio…"
if ! open "$app" --args --launch-check "$ticket"; then
  echo "macOS could not open the app. Check the message above."
  exit 1
fi
phase="Waiting for the app to start"
for ((i=0; i<80; i++)); do
  if [[ -s "$statusFile" ]]; then
    phase="$(cat "$statusFile" 2>/dev/null || true)"
    if [[ "$phase" == "Studio visible" ]]; then
      echo "Fragments confirmed the Studio window is visible."
      rm -f "$statusFile" || true
      exit 0
    fi
  fi
  sleep 0.25
done
echo "Studio did not confirm opening within 20 seconds. Last stage: $phase."
if pgrep -x -u "$(id -u)" Fragments >/dev/null; then
  echo "The process is running. Check for a dialog or choose F → Open Fragments."
else
  echo "Fragments is not running. Check the most recent Fragments entry in Console → Crash Reports."
fi
exit 1
