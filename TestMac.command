#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Native tests require macOS 14+ with Apple developer tools."
  exit 1
fi
app="$PWD/dist/Fragments.app"
echo "1/3  Running core checks"
bash TestCore.command
echo "2/3  Building and verifying the app with Command Line Tools"
bash Build.command --build-only
for asset in Scenes.png; do
  if [[ ! -s "$app/Contents/Resources/$asset" ]]; then
    echo "FAIL  Missing $asset in the app bundle"
    exit 1
  fi
done
echo "3/3  Checking the built app with temporary storage and offscreen windows"
status=0
"$app/Contents/MacOS/Fragments" --self-test || status=$?
if [[ "$status" == 0 ]]; then
  echo "PASS  All checks completed. App built at $app"
else
  echo "Native tests stopped with exit code $status. The build completed, but testing did not pass."
fi
if [[ "${1:-}" == "--open" ]]; then bash Launch.command; fi
exit "$status"
