#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds tinyasr (Rust) as a static C library for Apple Silicon and stages it so
# Swift can `import TinyASR`.
#
#   Vendor/tinyasr-build/
#     libtinyasr.a
#     include/tinyasr.h
#     include/module.modulemap
#
# Usage: scripts/build-tinyasr.sh [--clean]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/Vendor/tinyasr"
OUT="$ROOT/Vendor/tinyasr-build"
# tinyasr and tinylid (language identification) in one archive.
CRATE="$ROOT/Vendor/speech"
LID="$ROOT/Vendor/tinylid"
TARGET="aarch64-apple-darwin"

# Keep in sync with deploymentTarget in project.yml, otherwise the linker warns
# that the archive was built for a newer macOS than the app.
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"

if [[ ! -f "$SRC/Cargo.toml" ]]; then
  # The submodule with its models and history is over 2 GB. Building needs only the code of the
  # pinned commit, a few megabytes; the app downloads the models it uses by itself.
  echo "==> Fetching the tinyasr source"
  COMMIT="$(git -C "$ROOT" rev-parse HEAD:Vendor/tinyasr)"
  mkdir -p "$SRC"
  [[ -e "$SRC/.git" ]] || git -C "$SRC" init -q
  git -C "$SRC" remote add origin "$(git config -f "$ROOT/.gitmodules" submodule.Vendor/tinyasr.url)" 2>/dev/null || true
  git -C "$SRC" sparse-checkout set --no-cone '/*' '!/models/'
  git -C "$SRC" fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
  git -C "$SRC" -c advice.detachedHead=false checkout -q "$COMMIT"
fi

# Xcode build phases run with a minimal PATH; cargo usually lives in ~/.cargo/bin.
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found. Install Rust from https://rustup.rs" >&2
  exit 1
fi

if command -v rustup >/dev/null 2>&1; then
  if ! rustup target list --installed | grep -qx "$TARGET"; then
    echo "==> Installing Rust target $TARGET"
    rustup target add "$TARGET"
  fi
fi

if [[ "${1:-}" == "--clean" ]]; then
  echo "==> Cleaning"
  (cd "$CRATE" && cargo clean)
  rm -rf "$OUT"
fi

echo "==> Building tinyasr ($TARGET, macOS $MACOSX_DEPLOYMENT_TARGET+)"
(cd "$CRATE" && cargo build --release --target "$TARGET")

LIB="$CRATE/target/$TARGET/release/libspeech.a"
HEADER="$SRC/include/tinyasr.h"
[[ -f "$LIB" ]] || { echo "error: $LIB was not produced" >&2; exit 1; }
[[ -f "$HEADER" ]] || { echo "error: $HEADER is missing" >&2; exit 1; }

mkdir -p "$OUT/include"
# Only touch the outputs when they changed, so Xcode does not relink for nothing.
cmp -s "$LIB" "$OUT/libtinyasr.a" || cp "$LIB" "$OUT/libtinyasr.a"
cmp -s "$HEADER" "$OUT/include/tinyasr.h" || cp "$HEADER" "$OUT/include/tinyasr.h"
cmp -s "$LID/include/tinylid.h" "$OUT/include/tinylid.h" || cp "$LID/include/tinylid.h" "$OUT/include/tinylid.h"

MODULEMAP="$OUT/include/module.modulemap"
MODULEMAP_CONTENT='module TinyASR {
    header "tinyasr.h"
    header "tinylid.h"
    link "tinyasr"
    export *
}'
if [[ ! -f "$MODULEMAP" ]] || [[ "$(cat "$MODULEMAP")" != "$MODULEMAP_CONTENT" ]]; then
  printf '%s\n' "$MODULEMAP_CONTENT" > "$MODULEMAP"
fi

# Recorded so the app can show which tinyasr it was built against (About window).
(cd "$SRC" && git rev-parse HEAD 2>/dev/null || echo unknown) > "$OUT/REVISION"

echo "==> Done"
echo "    $OUT/libtinyasr.a ($(du -h "$OUT/libtinyasr.a" | cut -f1 | tr -d ' '))"
echo "    $OUT/include/tinyasr.h"
echo "    $OUT/include/module.modulemap"
