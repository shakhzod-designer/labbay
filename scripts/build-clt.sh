#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds Labbay.app with Apple's Command Line Tools and Rust alone, without Xcode.
# Signed ad-hoc: macOS forgets the app's permissions whenever a new build replaces it.
#
# Usage: scripts/build-clt.sh [output folder, default: dist]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/dist}"
mkdir -p "$OUT"
APP="$(cd "$OUT" && pwd)/Labbay.app"
STRINGS="$ROOT/build/Build/Intermediates.noindex/Labbay.build/Release/Labbay.build/Objects-normal/arm64"
[[ ! -e "$APP" ]] || { echo "error: $APP already exists" >&2; exit 1; }
cd "$ROOT"
scripts/build-tinyasr.sh
rm -rf "$STRINGS"
mkdir -p "$STRINGS" "$APP/Contents/MacOS" "$APP/Contents/Resources"

find Labbay -name '*.swift' -print0 | xargs -0 swiftc -O -whole-module-optimization -swift-version 6 \
  -module-name Labbay -parse-as-library -target arm64-apple-macos14.0 \
  -I Vendor/tinyasr-build/include -L Vendor/tinyasr-build -lz -Xlinker -dead_strip \
  -emit-localized-strings -emit-localized-strings-path "$STRINGS" \
  -o "$APP/Contents/MacOS/Labbay"

# iconutil wants a folder with this extension.
ICONS="$(mktemp -d "${TMPDIR:-/tmp}/labbay.XXXXXX")"
trap 'rm -rf "$ICONS"' EXIT
mkdir "$ICONS/AppIcon.iconset"
cp Labbay/Resources/Assets.xcassets/AppIcon.appiconset/*.png "$ICONS/AppIcon.iconset/"
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$ICONS/AppIcon.iconset"

# What Xcode would do with Info.plist and the string catalogs.
python3 - "$APP/Contents" <<'PY'
import json, os, plistlib, re, sys
contents = sys.argv[1]
project = open("project.yml", encoding="utf-8").read()
setting = lambda name: re.search(name + r': "?([^"\n]+)"?', project).group(1)
values = {
    "DEVELOPMENT_LANGUAGE": "uz", "EXECUTABLE_NAME": "Labbay", "PRODUCT_NAME": "Labbay",
    "PRODUCT_BUNDLE_IDENTIFIER": setting("PRODUCT_BUNDLE_IDENTIFIER"),
    "MARKETING_VERSION": setting("MARKETING_VERSION"),
    "CURRENT_PROJECT_VERSION": setting("CURRENT_PROJECT_VERSION"),
    "MACOSX_DEPLOYMENT_TARGET": setting("macOS"),
}
text = open("Labbay/Resources/Info.plist", encoding="utf-8").read()
info = plistlib.loads(re.sub(r"\$\((\w+)\)", lambda m: values[m[1]], text).encode())
info["CFBundleIconFile"] = "AppIcon"
plistlib.dump(info, open(f"{contents}/Info.plist", "wb"))
for catalog in ("Localizable", "InfoPlist"):
    strings = json.load(open(f"Labbay/Resources/{catalog}.xcstrings", encoding="utf-8"))["strings"]
    for language in ("uz", "en"):
        table = {}
        for key, entry in strings.items():
            unit = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
            if unit.get("state") == "translated":
                table[key] = unit["value"]
        os.makedirs(f"{contents}/Resources/{language}.lproj", exist_ok=True)
        if table:
            plistlib.dump(table, open(f"{contents}/Resources/{language}.lproj/{catalog}.strings", "wb"),
                          fmt=plistlib.FMT_BINARY)
PY
codesign --force --options runtime --entitlements Labbay/Resources/Labbay.entitlements -s - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
