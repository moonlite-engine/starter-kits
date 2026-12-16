# LANTERN SKYWAY

English | [简体中文](README.zh-CN.md)

> The browser-ready showcase build of the Platformer starter-kit: pure Luau precision platforming + a procedural twilight 3D diorama + one-command WebGPU/WASM packaging.

![Title](screenshots/title.png)
![Stage 1](screenshots/stage1.png)
![Glide](screenshots/glide.png)
![Stage 2](screenshots/stage2.png)
![Stage 3](screenshots/stage3.png)
![Moon Gate](screenshots/goal.png)
![Stage Clear](screenshots/clear.png)
![Victory](screenshots/victory.png)

## 1. Deliverables

- **Ready-to-play WASM bundle**: `web/platformer/dist/`
  - `index.html`: bilingual animated paper-lantern title screen, three-stage route briefing, loading screen, WebGPU fallback page, in-game pause / mute / language / fullscreen utility bar
  - `sky_audio.js`: asset-free Web Audio generative soundtrack (84 BPM pentatonic pads, guzheng-style plucks, bamboo flute answers, frame drums, wind bed and lantern chimes) plus SFX for jump, double jump, dash, bounce pad, shards, checkpoints, wisp banish, hurt, respawn, stage clear and victory
  - `moonlite_lantern_skyway.js` / `moonlite_lantern_skyway.wasm`: MoonLite WebGPU runtime with embedded Luau scripts (`scripts/common` + `scripts/kits/platformer`), roughly 2.9 MB wasm (includes the embedded ~1.5 MB CJK UI font)
- **Source files**:
  - `../../scripts/kits/platformer/main.luau`: movement/physics, camera, rendering, HUD, overlays, autopilot and web hooks
  - `../../scripts/kits/platformer/fx.luau`: pooled side-view VFX (sparks, expanding rings, dash afterimages, floating popups)
  - `../../scripts/kits/platformer/levels.luau`: data-driven definitions for all three stages (platforms, movers, pads, spikes, shards, wisps, checkpoints, goals, themes)
  - `../../scripts/kits/platformer/locales.luau`: zh-CN / en-US string catalogs (HUD, stage titles, pause/clear/victory cards) registered through `common/i18n.luau`
  - `main.cpp` / `CMakeLists.txt`: browser runner (exports `sky_start` / `sky_restart` / `sky_toggle_pause` / `sky_toggle_mute` / `sky_set_locale` to the HTML shell)
  - `index.html` / `sky_audio.js`: browser shell and generative audio
  - `build_wasm.sh`: WASM build script
  - `smoke_probe.cjs`: Playwright + Chromium (WebGPU/Vulkan) automated smoke test (writes screenshots to `screenshots/`)

## 2. Play It

```bash
# WebGPU requires a secure context; WebGL2 fallback works on http://127.0.0.1 or https
python3 -m http.server 8793 --directory web/platformer/dist
# Open http://127.0.0.1:8793/index.html in a WebGPU-capable browser (or any WebGL2 browser)
```

- Prefers **WebGPU** (Chrome / Edge 113+; local Chromium can use `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan`) and automatically falls back to **WebGL2** (engine lite render tier) when WebGPU is unavailable.
- Without WebGPU or WebGL2 the page shows a friendly fallback message (`#fatal`).
- Headless logic check: `node web/platformer/dist/moonlite_lantern_skyway.js` runs the embedded Luau autoplay and prints `[selftest] PASS platformer ...`.
- Debug / auto-demo mode: append `?autoplay=1` to the URL (e.g. `http://127.0.0.1:8793/index.html?autoplay=1`); the autopilot plays through all three stages and is used for screenshots and smoke tests.
- Language: switch 简体中文 / English with the title-screen chip (top-right), the in-game utility-bar **中文 / EN** button, or the `L` key. The choice is stored in `localStorage` and sent to the engine via `sky_set_locale`, so the HTML shell and Luau canvas HUD (stage titles, popups, pause/clear/victory cards) switch live. Append `?lang=zh-CN` or `?lang=en-US` to choose at boot.

## 3. Controls & Gameplay

| Action | Input |
| --- | --- |
| Move | `A` / `D` or `←` / `→` |
| Jump / Double Jump | `Space`, `W` or `↑` (coyote time + jump buffer; hold for a higher jump; press again in mid-air to double jump) |
| Paper-Kite Glide | Hold jump while falling after the double jump |
| Dash | `Shift`, `F`, `Q` or right/left click (i-frames, one air dash that refills on landing, banishes shadow wisps) |
| Return to last lantern | `R` |
| Pause / Mute / Fullscreen | `Esc` or `P` / `M` / top-right buttons |
| Switch language (中文 / EN) | `L`, title-screen chip or top-right **中文 / EN** button |
| Confirm clear / victory | `Space` or click |

Core mechanics:

- **Lumi the lantern fox**: a compact character with run cycle, coyote time (`0.11 s`), jump buffering (`0.13 s`), variable jump height, squash/stretch, trailing scarf, glowing lantern point light and a paper kite that unfolds when gliding.
- **Three handcrafted stages**: *Twilight Causeway* (dusk pagodas and warm lantern ferries), *Lantern Canopy* (jade garden, giant lantern trees and golden bounce petals), *Moonfall Spire* (high crystal spires, lifts and a rooftop moon gate).
- **Air dash & wisp banishing**: dashing grants brief invulnerability and bursts into afterimages; dash through a shadow wisp to banish it for `+250` and a short slow-motion beat.
- **Bounce pads, ferries and lifts**: stepping on a golden petal launches Lumi skyward and refreshes the double jump and air dash; horizontal ferries and vertical lifts carry the player along their route.
- **24 starlight shards**: 8 golden diamonds with cyan cores per stage. Collecting all 8 grants the `SKY SIGIL` bonus (`+800`).
- **Lantern checkpoints**: touching a lantern post lights it, restores `+100`, updates the respawn point and plays a warm chord. The stage progress rail shows lit lanterns, the player and the moon gate.
- **Three lantern hearts, no game over**: spikes and wisps cost one heart and knock Lumi back; falling into the cloud sea or losing all hearts rewinds to the last lit lantern. Deaths are counted in scoring only.
- **Ranking**: time, shards, falls and banished wisps determine `S / A / B / C` stage ranks and the final `SKYWAY LEGEND` / `LANTERN MASTER` rank.
- **Procedural twilight art**: 44-band interpolated sky gradient, crescent moon with rotating orbit ring, layered mountain/pagoda silhouettes styled per stage, floating islands, drifting clouds, sky lanterns with caps, petals and fireflies, glowing platform lips, animated moon-gate portal, bloom + chromatic + shockwave feedback and camera shake/look-ahead.

## 4. Build WASM

```bash
# Requires the Emscripten SDK and emdawnwebgpu (same setup as the game-samples WASM builds)
bash web/platformer/build_wasm.sh
```

The script will:

1. Configure `web/platformer/build-wasm` with `emcmake cmake` (WebGPU ON, single-threaded, Jolt disabled, Luau compiler enabled) and clean stale caches from moved directories;
2. Reuse the Luau/Zstd/Opus/STB source cache from `../moonlite-engine/build-studio-wasm/_deps` when present;
3. Embed `scripts/common` and `scripts/kits/platformer` as `--embed-file` content tracked through CMake `LINK_DEPENDS` (editing Luau re-stages and re-links automatically);
4. Copy `moonlite_lantern_skyway.js/.wasm`, `index.html` and `sky_audio.js` into `web/platformer/dist/`.

Common environment variables: `MOONLITE_ENGINE_DIR` (engine source directory), `MOONLITE_SKY_BUILD_DIR`, `MOONLITE_SKY_LTO=ON` (smaller release build, slower compile). `main.cpp` raises the Luau per-call CPU deadline to 12 ms so building ~800 procedural entities during a stage swap stays inside budget on WASM.

## 5. Automated Smoke Test (Browser + WebGPU)

```bash
(cd web/platformer/dist && python3 -m http.server 8793 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/platformer/smoke_probe.cjs
```

The script will:

- Verify loading screen → ready title screen with no console/page/network errors;
- Click "BEGIN THE ASCENT" and confirm the generative soundtrack `AudioContext` is `running`;
- Simulate running, double jump, paper-kite glide, dash, pause/resume and mute;
- Measure rAF frame pacing on the interactive page;
- Open `?autoplay=1`, play all 3 stages, capture the goal gate, clear card and victory screen, and wait for `[selftest] PASS platformer`;
- Write screenshots to `web/platformer/screenshots/` (`title.png`, `stage1.png`, `glide.png`, `stage2.png`, `stage3.png`, `goal.png`, `clear.png`, `victory.png`, `pause.png`, etc.).

Latest local run (Chromium + NVIDIA Lovelace Vulkan WebGPU, 1280×720): `60 FPS`, `audio.state = running`, `autoPass = rank=A score=4200 shards=19/24 time=30.5s deaths=0`, 0 errors.

## 6. Extension Ideas

- **New stages / remixes**: add an entry to `levels.luau` (platforms, movers, spikes, pads, shards, wisps, checkpoints, goal, theme, moon); `L.COUNT` updates automatically and no engine code is needed.
- **New hazards / pickups**: wisp patrol logic lives in `update_wisp_kinematics` / `update_interactions`; extra mechanics can reuse the pooled `fx` helpers.
- **Visual upgrades**: swap unit cubes for custom meshes via `moonlite.create_mesh`, or add new theme decor styles in `build_midground`; sky bands are generated from the 14-stop `theme.sky` palette.
- **Audio**: edit the chords, arpeggio patterns and flute phrase tables in `sky_audio.js`; the Luau side emits named events through `[sfx]` log lines parsed by the shell.
- **Gameplay tuning**: movement constants (jump, double jump, glide fall speed, dash length/cooldown) sit at the top of `main.luau`; autopilot heuristics are isolated in `autopilot_controls`.
