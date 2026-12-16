#!/usr/bin/env bash
# Launches a single starter-kit through moonlite_app_runner.
#
#   ./tools/run_kit.sh fps                       # interactive run (needs an SDL/WebGPU runner build)
#   ./tools/run_kit.sh fps --dev-flag autoplay=1 --frames 1800
#   ./tools/run_kit.sh fps --sdl --frames 0      # native SDL window (if built with MOONLITE_ENABLE_SDL3=ON)
#
# The runner path defaults to ../game-samples/build-native/moonlite_app_runner and can be
# overridden with MOONLITE_APP_RUNNER.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUNNER="${MOONLITE_APP_RUNNER:-$ROOT/../game-samples/build-native/moonlite_app_runner}"

if (( $# < 1 )); then
    echo "Usage: $0 <kit> [moonlite_app_runner flags...]" >&2
    echo "Kits: action platformer fps tps fighting rpg arpg puzzle visual_novel" >&2
    echo "      rts tbs moba sim ccg metroidvania roguelike soulslike sandbox battle_royale" >&2
    exit 1
fi

KIT="$1"
shift

exec "$RUNNER" "$ROOT" --dev-flag "kit=$KIT" "$@"
