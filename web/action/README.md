# BLADE ECHO

English | [简体中文](README.zh-CN.md)

> The browser-ready showcase build of the Action (ACT) starter-kit: pure Luau gameplay + a procedural 3D neon-shrine arena + one-command WebGPU/WASM packaging.

![Title](screenshots/title.png)
![Combat](screenshots/combat.png)
![Boss](screenshots/boss.png)
![Victory](screenshots/victory.png)

## 1. Deliverables

- **Ready-to-play WASM bundle**: `web/action/dist/`
  - `index.html`: bilingual title screen, combat briefing, HUD frame, pause/mute/language/fullscreen buttons, loading screen and WebGPU fallback page
  - `blade_audio.js`: asset-free Web Audio generative soundtrack (taiko + bass + koto-style plucks + pads) plus SFX for slash, heavy, dash, perfect dodge, Echo Storm and more
  - `moonlite_blade_echo.js` / `moonlite_blade_echo.wasm`: MoonLite WebGPU runtime with embedded Luau scripts (`scripts/common` + `scripts/kits/action`), roughly 2.9 MB wasm (includes the embedded ~1.5 MB CJK UI font)
- **Source files**:
  - `../scripts/kits/action/main.luau`: gameplay, 4 waves, two-phase boss, HUD, camera and post-processing
  - `../scripts/kits/action/fx.luau`: pooled VFX (slash arcs, shock rings, thrust lines, dash afterimages, warning borders, floating damage popups)
  - `../scripts/kits/action/locales.luau`: zh-CN / en-US string catalogs registered in the engine through `common/i18n.luau`
  - `main.cpp` / `CMakeLists.txt`: browser runner (exports C hooks such as `blade_start` / `blade_toggle_pause` / `blade_toggle_mute` / `blade_set_locale` to the HTML shell)
  - `index.html` / `blade_audio.js`: browser shell and generative audio
  - `build_wasm.sh`: WASM build script
  - `smoke_probe.cjs`: Playwright + Chromium (WebGPU/Vulkan) automated smoke test (writes screenshots to `screenshots/`)

## 2. Play It

```bash
# WebGPU requires a secure context; WebGL2 fallback works on http://127.0.0.1 or https
python3 -m http.server 8792 --directory web/action/dist
# Open http://127.0.0.1:8792/index.html in a WebGPU-capable browser (or any WebGL2 browser)
```

- Prefers **WebGPU** (Chrome / Edge 113+; local Chromium can use `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan`) and automatically falls back to **WebGL2** (engine lite render tier) when WebGPU is unavailable.
- Without WebGPU or WebGL2 the page shows a friendly fallback message (`#fatal`).
- Headless logic check: `node web/action/dist/moonlite_blade_echo.js` runs the embedded Luau autoplay and prints `[selftest] PASS action ...`.
- Debug / auto-demo mode: append `?autoplay=1` to the URL (e.g. `http://127.0.0.1:8792/index.html?autoplay=1`); the autopilot plays through the full run and is used for screenshots and smoke tests.
- Language: switch 简体中文 / English with the title-screen chip (top-right), the in-game utility-bar **中文 / EN** button, or the `L` key. The choice is stored in `localStorage` and sent to the engine via `blade_set_locale`, so the HTML shell and Luau canvas HUD (waves, banners, pause/result cards) switch live. Append `?lang=zh-CN` or `?lang=en-US` to choose at boot.

## 3. Controls & Gameplay

| Action | Input |
| --- | --- |
| Move | `W A S D` / Arrow keys |
| Aim | Mouse (3D ground reticle using exact ray projection) |
| Iai 3-hit chain | Left mouse button (hold to auto-chain; the 3rd finisher has wide reach and knockback) |
| Cyclone heavy attack | Right mouse button / `F` |
| Dash (i-frames) | `Space` |
| Echo Storm | `B` (when the Echo gauge is full at 100; three full-screen moon rings) |
| Pause / Mute / Fullscreen | `ESC` or `P` / `M` / top-right buttons |
| Switch language (中文 / EN) | `L`, title-screen chip or top-right **中文 / EN** button |

Core mechanics:

- **3-hit Iai chain**: each hit has its own range, lunge and timing; the 3rd hit adds a gold secondary arc, strong knockback and higher Echo gain.
- **Perfect Dodge**: being inside dash i-frames at the exact moment an enemy strike or projectile would hit triggers slow motion (`0.24×` time scale), grants +25 Echo, bonus score and an immediate dash refresh.
- **Echo gauge & Echo Storm**: hits build Echo; at full gauge press `B` to unleash three full-screen moon rings with invulnerability, zoom pulse and screen post-FX (chromatic aberration + shockwave).
- **Enemy roster**: Ashen Ronin (telegraphed melee arc), Cinder Skitter (fast weaving lunge), Iron Brute (large slam), Prism Orbiter (keeps distance and fires projectiles).
- **Four waves**: three normal waves (wave 2 introduces projectiles, wave 3 mixes brutes and orbiters) leading to the final boss, the **Eclipse Shogun**. At half health the boss enters phase two: faster movement, a new attack cycle, two summoned skitters and a phase-transition cutscene effect.
- **Sustain**: kills drop magnetized emerald life motes (+7 HP / +4 Echo); clearing a wave restores a little health and refreshes dash.
- **Ranking**: score, max chain, time and damage taken determine the `S / A / B / C` style rank; the result panel supports click or `SPACE` to restart.
- **Camera & game feel**: follow camera with aim bias, shake and hit-stop on hits/kills/heavy attacks, directional chromatic aberration and radial shockwave, dynamic point lights, blade/foxfire/afterimage/ground rune rings/floating lanterns and other animated scene details.

## 4. Build WASM

```bash
# Requires the Emscripten SDK and emdawnwebgpu (same setup as the game-samples WASM builds)
bash web/action/build_wasm.sh
```

The script will:

1. Configure `web/build-wasm` with `emcmake cmake` (WebGPU ON, single-threaded, Jolt disabled, Luau compiler enabled);
2. Reuse the Luau/Zstd/Opus/STB source cache from `../moonlite-engine/build-studio-wasm/_deps` when present;
3. Embed `scripts/common` and `scripts/kits/action` as `--embed-file` content tracked through CMake `LINK_DEPENDS` (editing Luau re-stages and re-links automatically);
4. Copy `moonlite_blade_echo.js/.wasm`, `index.html` and `blade_audio.js` into `web/action/dist/`.

Common environment variables: `MOONLITE_ENGINE_DIR` (engine source directory), `MOONLITE_BLADE_BUILD_DIR`, `MOONLITE_BLADE_LTO=ON` (smaller release build, slower compile).

## 5. Automated Smoke Test (Browser + WebGPU)

```bash
(cd web/action/dist && python3 -m http.server 8792 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/action/smoke_probe.cjs
```

The script will:

- Verify loading screen → ready title screen with no console/page/network errors;
- Click "ENTER THE SHRINE" and confirm the generative soundtrack `AudioContext` is `running`;
- Simulate movement, chained slashes, dash, cyclone and the pause/mute buttons;
- Open `?autoplay=1`, play all 4 waves + the boss and wait for `[selftest] PASS action`;
- Write screenshots to `web/action/screenshots/` (`title.png` / `gameplay.png` / `combat.png` / `boss.png` / `victory.png` etc.).

Latest local run (Chromium + NVIDIA Lovelace Vulkan WebGPU, 1280×720): `60 FPS` on the standalone interactive page, `audio.state = running`, `autoPass = rank=S score=9343 kills=19 max_combo=26 hp=111 time=34.8s`, 0 errors.

## 6. Extension Ideas

- **New enemies**: add data to `ENEMY_DEFS` + `POOL_COUNTS`, and add silhouette pieces to `extra` in `update_enemy_visuals` when needed;
- **New waves / skills**: tweak `WAVES` / `LIGHT_CHAIN` / `ULT_DEF` to retune combat feel;
- **Visual upgrades**: everything currently uses the engine's unit cube + procedural materials; `build_world()` can be extended with custom meshes, scenes or `set_hdr_background_callback` skies;
- **Audio**: the chord, drum and scale tables in `blade_audio.js` are easy to re-style; the Luau side layers spatial hit tones via `moonlite.play_tone`.
