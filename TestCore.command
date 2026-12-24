#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="$(mktemp -d)"
trap 'rm -f "$out/verify"; rmdir "$out"' EXIT
cc -std=c11 -Wall -Wextra -Werror -I Sources/DeskCore/include Sources/DeskCore/Geometry.c Tests/DeskCore/Verify.c -lm -o "$out/verify"
"$out/verify"
