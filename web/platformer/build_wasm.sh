#!/usr/bin/env bash
# Builds the LANTERN SKYWAY Platformer starter-kit into a browser-playable WebGPU WASM bundle:
#   web/platformer/dist/index.html, sky_audio.js, moonlite_lantern_skyway.js, moonlite_lantern_skyway.wasm
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ENGINE_DIR="${MOONLITE_ENGINE_DIR:-$ROOT/../../../moonlite-engine}"
if [ ! -f "$ENGINE_DIR/CMakeLists.txt" ]; then
  echo "MoonLite engine not found at $ENGINE_DIR (set MOONLITE_ENGINE_DIR)" >&2
  exit 1
fi
ENGINE_DIR="$(cd "$ENGINE_DIR" && pwd)"

source "${EMSDK:-$HOME/.local/emsdk}/emsdk_env.sh" >/dev/null 2>&1

DEPS="$ENGINE_DIR/build-studio-wasm/_deps"
DEPS_ARGS=()
add_dep_source() {
  local name="$1" dir="$2"
  if [ -d "$dir" ]; then
    DEPS_ARGS+=("-DFETCHCONTENT_SOURCE_DIR_${name}=${dir}")
  fi
}
if [ -d "$DEPS" ]; then
  add_dep_source LUAU "$DEPS/luau-src"
  add_dep_source ZSTD "$DEPS/zstd-src"
  add_dep_source OPUS "$DEPS/opus-src"
  add_dep_source STB "$DEPS/stb-src"
fi

BUILD_DIR="${MOONLITE_SKY_BUILD_DIR:-$ROOT/build-wasm}"
if [ -f "$BUILD_DIR/CMakeCache.txt" ] && ! grep -Fq "CMAKE_HOME_DIRECTORY:INTERNAL=$ROOT" "$BUILD_DIR/CMakeCache.txt"; then
  echo "Stale build cache at $BUILD_DIR; reconfiguring from scratch..."
  rm -rf "$BUILD_DIR"
fi

emcmake cmake -S "$ROOT" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DMOONLITE_ENGINE_DIR="$ENGINE_DIR" \
  -DMOONLITE_BUILD_TOOLS=OFF \
  -DMOONLITE_BUILD_TESTS=OFF \
  -DMOONLITE_ENABLE_LUAU_COMPILER=ON \
  -DMOONLITE_ENABLE_WEBGPU=ON \
  -DMOONLITE_ENABLE_JOLT=OFF \
  -DMOONLITE_SINGLE_THREADED=ON \
  -DMOONLITE_ENABLE_LTO="${MOONLITE_SKY_LTO:-OFF}" \
  "${DEPS_ARGS[@]}"

cmake --build "$BUILD_DIR" --target moonlite_lantern_skyway -j 4

mkdir -p "$ROOT/dist"
cp -f "$BUILD_DIR/moonlite_lantern_skyway.js" "$BUILD_DIR/moonlite_lantern_skyway.wasm" "$ROOT/dist/"
cp -f "$ROOT/index.html" "$ROOT/sky_audio.js" "$ROOT/dist/"
echo "LANTERN SKYWAY web bundle ready: $ROOT/dist"
ls -lh "$ROOT/dist"
