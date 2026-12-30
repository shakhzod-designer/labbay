#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds Gapir.app with Apple's Command Line Tools alone, without Xcode.
#
# The icon, asset catalog and Info.plist come from an existing Gapir.app (compiling them needs
# Xcode); the program and the English strings are built from this checkout. Signed ad-hoc.
#
# Usage: scripts/build-clt.sh <existing Gapir.app> <output Gapir.app>
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="$1"; OUT="$2"
STRINGS="$ROOT/build/Build/Intermediates.noindex/Gapir.build/Release/Gapir.build/Objects-normal/arm64"
[[ ! -e "$OUT" ]] || { echo "error: $OUT already exists" >&2; exit 1; }
"$ROOT/scripts/build-tinyasr.sh" >/dev/null
mkdir -p "$STRINGS"
ditto "$BASE" "$OUT"
cd "$ROOT"
find Gapir -name '*.swift' -print0 | xargs -0 swiftc -O -whole-module-optimization -swift-version 6 \
  -module-name Gapir -parse-as-library -target arm64-apple-macos14.0 \
  -I Vendor/tinyasr-build/include -L Vendor/tinyasr-build -lz -Xlinker -dead_strip \
  -emit-localized-strings -emit-localized-strings-path "$STRINGS" \
  -o "$OUT/Contents/MacOS/Gapir"
python3 - "$ROOT/Gapir/Resources/Localizable.xcstrings" "$OUT/Contents/Resources/en.lproj/Localizable.strings" <<'PY'
import json, plistlib, sys
strings = json.load(open(sys.argv[1], encoding="utf-8"))["strings"]
table = {k: v["localizations"]["en"]["stringUnit"]["value"] for k, v in strings.items()
         if "en" in v.get("localizations", {})}
plistlib.dump(table, open(sys.argv[2], "wb"), fmt=plistlib.FMT_BINARY)
PY
codesign --force --options runtime --entitlements Gapir/Resources/Gapir.entitlements -s - "$OUT"
codesign --verify --deep --strict "$OUT"
echo "Built $OUT"
