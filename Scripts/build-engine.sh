#!/usr/bin/env bash
# Builds the KeyKey Rust engine (Vendor/KeyKeyMac/EngineRust, compiled unmodified
# through the Engine/ shim crate) into
#   Packages/KeyKeyCore/Artifacts/KeyKeyEngineFFI.xcframework
# with slices for iOS devices, the iOS simulator and macOS (the macOS slice lets
# `swift test` run the wrapper's tests on the host).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="$ROOT/Vendor/KeyKeyMac"
OUT="$ROOT/Packages/KeyKeyCore/Artifacts"
BUILD="$ROOT/Engine/target"
export PATH="$HOME/.cargo/bin:$PATH"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-16.0}"
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-13.0}"

if [[ ! -f "$UPSTREAM/EngineRust/src/engine.rs" ]]; then
  echo "error: Vendor/KeyKeyMac is missing. Run: git submodule update --init" >&2
  exit 1
fi
if ! command -v cargo >/dev/null || ! command -v rustup >/dev/null; then
  echo "error: Rust (rustup + cargo) is required: https://rustup.rs" >&2
  exit 1
fi

installed="$(rustup target list --installed)"
need() { grep -qx "$1" <<<"$installed" || rustup target add "$1"; }
have() { grep -qx "$1" <<<"$installed"; }

need aarch64-apple-ios
need aarch64-apple-ios-sim
need aarch64-apple-darwin

# Intel slices are optional: built only when the targets are already installed,
# or when KEYKEY_UNIVERSAL=1 asks for them.
if [[ "${KEYKEY_UNIVERSAL:-0}" == "1" ]]; then
  need x86_64-apple-ios
  need x86_64-apple-darwin
  installed="$(rustup target list --installed)"
fi

build() {
  echo "==> cargo build --release --target $1"
  cargo build --quiet --release --lib --manifest-path "$ROOT/Engine/Cargo.toml" --target "$1"
}

lib() { echo "$BUILD/$1/release/libkeykey_engine.a"; }

# Joins one or two architectures of the same platform into a single archive.
slice() { # slice <name> <target>...
  local name="$1"; shift
  local inputs=()
  for target in "$@"; do build "$target"; inputs+=("$(lib "$target")"); done
  mkdir -p "$BUILD/slices/$name"
  if (( ${#inputs[@]} == 1 )); then
    cp "${inputs[0]}" "$BUILD/slices/$name/libkeykey_engine.a"
  else
    lipo -create "${inputs[@]}" -output "$BUILD/slices/$name/libkeykey_engine.a"
  fi
}

sim_targets=(aarch64-apple-ios-sim); mac_targets=(aarch64-apple-darwin)
have x86_64-apple-ios && sim_targets+=(x86_64-apple-ios)
have x86_64-apple-darwin && mac_targets+=(x86_64-apple-darwin)

slice ios aarch64-apple-ios
slice ios-simulator "${sim_targets[@]}"
slice macos "${mac_targets[@]}"

# The C header and module map come straight from upstream.
HEADERS="$BUILD/headers/KeyKeyEngineFFI"
rm -rf "$BUILD/headers"; mkdir -p "$HEADERS"
cp "$UPSTREAM/include/keykey_engine_ffi.h" "$UPSTREAM/include/module.modulemap" "$HEADERS/"

rm -rf "$OUT/KeyKeyEngineFFI.xcframework"; mkdir -p "$OUT"
xcodebuild -create-xcframework \
  -library "$BUILD/slices/ios/libkeykey_engine.a" -headers "$BUILD/headers" \
  -library "$BUILD/slices/ios-simulator/libkeykey_engine.a" -headers "$BUILD/headers" \
  -library "$BUILD/slices/macos/libkeykey_engine.a" -headers "$BUILD/headers" \
  -output "$OUT/KeyKeyEngineFFI.xcframework" >/dev/null

git -C "$UPSTREAM" rev-parse HEAD > "$OUT/UPSTREAM_COMMIT"
echo "==> $OUT/KeyKeyEngineFFI.xcframework (upstream $(cut -c1-12 "$OUT/UPSTREAM_COMMIT"))"
