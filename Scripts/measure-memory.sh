#!/usr/bin/env bash
# Prints the engine's peak memory footprint for each input method, measured in
# isolation on this Mac. "Footprint" is the figure iOS counts against a keyboard
# extension's memory limit (memory-mapped lexicon pages are not included).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.cargo/bin:$PATH"
cd "$ROOT/Engine"

HOST="$(rustc -vV | sed -n 's/^host: //p')"
cargo test --quiet --release --target "$HOST" --test smoke --no-run 2>/dev/null
BIN="$(find "target/$HOST/release" -name 'smoke-*' -type f -perm +111 -print0 | xargs -0 ls -t | head -1)"

printf '%-28s %s\n' "Input method" "Peak footprint"
for im in SmartCantonese Generic-NewYale-cin Generic-Relaxhk-cin Generic-simplex-cin Generic-cj-cin \
          Generic-simplex5-hk-cin Generic-cj5-hk-cin Generic-stroke5-cin HanyuPinyin SmartMandarin \
          TraditionalMandarin BlendedMixed; do
  bytes="$(KK_PROBE_IM="$im" KK_PROBE_KEYS="${KK_PROBE_KEYS:-hoa}" /usr/bin/time -l "$BIN" probe_single_im \
            --ignored --test-threads=1 2>&1 | awk '/peak memory footprint/ {print $1}')"
  printf '%-28s %5.1f MB\n' "$im" "$(echo "$bytes / 1048576" | bc -l)"
done
