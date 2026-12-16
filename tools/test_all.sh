#!/usr/bin/env bash
# Runs every starter-kit in headless autoplay mode and checks for its [selftest] PASS marker.
#
#   MOONLITE_APP_RUNNER=/path/to/moonlite_app_runner ./tools/test_all.sh
#
# MOONLITE_TEST_FRAMES overrides the per-kit frame budget (default 9000 = 150 s of game time;
# the roguelike showcase needs ~115 s to clear all three depths).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUNNER="${MOONLITE_APP_RUNNER:-$ROOT/../game-samples/build-native/moonlite_app_runner}"
FRAMES="${MOONLITE_TEST_FRAMES:-9000}"

if [[ ! -x "$RUNNER" ]]; then
    echo "moonlite_app_runner not found at: $RUNNER" >&2
    echo "Build it from game-samples (or set MOONLITE_APP_RUNNER):" >&2
    echo "  cmake -S game-samples -B game-samples/build-native -G Ninja -DMOONLITE_ENABLE_WEBGPU=OFF -DMOONLITE_ENABLE_SDL3=OFF" >&2
    echo "  cmake --build game-samples/build-native --target moonlite_app_runner -j" >&2
    exit 2
fi

KITS=(
    action platformer fps tps fighting
    rpg arpg puzzle visual_novel
    rts tbs moba sim ccg
    metroidvania roguelike soulslike sandbox battle_royale
)

pass=0
fail=0
failed_kits=()

for kit in "${KITS[@]}"; do
    out="$(timeout 45 "$RUNNER" "$ROOT" --dev-flag "kit=$kit" --dev-flag autoplay=1 --frames "$FRAMES" 2>&1)"
    if grep -q "\[selftest\] PASS $kit" <<<"$out"; then
        line="$(grep -m1 "\[selftest\] PASS $kit" <<<"$out" | sed 's/.*\[selftest\]/[selftest]/')"
        printf '  PASS  %-14s %s\n' "$kit" "$line"
        pass=$((pass + 1))
    else
        printf '  FAIL  %-14s\n' "$kit"
        grep -E '\[ERROR\]|\[selftest\]|Runner finished' <<<"$out" | tail -n 6 | sed 's/^/        /'
        fail=$((fail + 1))
        failed_kits+=("$kit")
    fi
done

echo "--------------------------------------------"
echo "starter-kits: $pass passed, $fail failed"
if (( fail > 0 )); then
    printf 'failed: %s\n' "${failed_kits[*]}"
    exit 1
fi
