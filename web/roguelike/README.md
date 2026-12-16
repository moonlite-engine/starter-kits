# EMBERDEEP · 烬渊

English | [简体中文](README.zh-CN.md)

> The browser-ready showcase build of the Roguelike starter-kit: a pure-Luau top-down twin-stick descent through a procedurally generated crystal vault, plus one-command WebGPU-first WASM packaging with automatic WebGL2 fallback.

![Title](screenshots/title.png)
![Start room](screenshots/start-room.png)
![Combat](screenshots/auto-combat-1.png)
![Depth II](screenshots/auto-combat-2.png)
![Boss](screenshots/auto-boss-3.png)
![Result](screenshots/auto-result.png)

## 1. Deliverables

- **Ready-to-play WASM bundle**: `web/roguelike/dist/`
  - `index.html`: bilingual ember/crystal title screen, three-depth descent briefing, loading screen, WebGPU/WebGL2 fallback page and the in-game pause / mute / language / fullscreen utility bar (no pointer lock — the mouse aims on the floor plane)
  - `ember_audio.js`: asset-free Web Audio soundtrack (100 BPM, D phrygian `Dm - Bb - Eb - A`, heartbeat kick, crystal-bell arpeggios, boss stabs, breathing sub drone, per-depth transposition) plus SFX for shoot, crit, hit, kill, dash, nova, cataclysm, hurt, ward, boon, coin, heal, door, descend, boss attacks and more
  - `moonlite_emberdeep.js` / `moonlite_emberdeep.wasm`: MoonLite runtime (WebGPU-first, automatic WebGL2 fallback) with embedded Luau scripts (`scripts/common` + `scripts/kits/roguelike`), roughly 3.0 MB wasm (includes the embedded CJK UI font); the active backend is exposed to the shell as `window.__emberBackend` (`webgpu` / `webgl2`)
- **Source files**:
  - `../../scripts/kits/roguelike/main.luau`: gameplay state machine, top-down camera, player/dash/nova/cataclysm, enemy AI, three bosses, room flow, boons, shop, HUD, minimap, autopilot and web hooks
  - `../../scripts/kits/roguelike/data.luau`: pure data tables — 18 boons, 6 enemies, 3 bosses, 3 depth themes, room types, wave recipes, pillar patterns
  - `../../scripts/kits/roguelike/map.luau`: procedural depth generator (5×4 grid, spanning-tree doors, main path + side rooms)
  - `../../scripts/kits/roguelike/fx.luau`: pooled VFX (telegraph discs/lines, rings, zaps, ghosts, damage popups) moved through the shared batched transform commit
  - `../../scripts/kits/roguelike/locales.luau`: zh-CN / en-US string catalogs registered through `common/i18n.luau`
  - `main.cpp` / `CMakeLists.txt`: browser runner (exports `ember_start` / `ember_restart` / `ember_toggle_pause` / `ember_toggle_mute` / `ember_set_locale` to the HTML shell)
  - `index.html` / `ember_audio.js`: browser shell and generative audio
  - `build_wasm.sh`: one-command WASM build script
  - `smoke_probe.cjs`: Playwright + Chromium (WebGPU/Vulkan + WebGL2 fallback) smoke test that saves screenshots into `screenshots/`

## 2. Play It

```bash
# Secure context recommended (http://127.0.0.1 or https)
python3 -m http.server 8796 --directory web/roguelike/dist
# open http://127.0.0.1:8796/index.html in a WebGPU browser (or any WebGL2 browser)
```

- Prefers **WebGPU** (Chrome / Edge 113+; local Chromium with `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan`) and automatically falls back to **WebGL2** when WebGPU is unavailable (`navigator.gpu` missing, no adapter/device). The WebGL2 tier uses the engine's lite lighting pipeline (lower fidelity, same gameplay).
- Without WebGPU or WebGL2 the page shows a friendly fallback (`#fatal`).
- Click **DESCEND INTO THE EMBERDEEP**; the cursor stays free and aims on the floor plane (no pointer lock).
- Headless logic check: `node web/roguelike/dist/moonlite_emberdeep.js` (runs the embedded Luau autoplay for 9000 fixed-step frames and prints `[selftest] PASS roguelike ...`).
- Auto demo / screenshots: append `?autoplay=1` (`http://127.0.0.1:8796/index.html?autoplay=1`) — the autopilot clears all three depths including the bosses (~115 s of game time).
- Language: switch 简体中文 / English with the title-screen chip (top-right), the in-game utility-bar **中文 / EN** button, or the `L` key. The choice is stored in `localStorage` and sent to the engine via `ember_set_locale`, so the HTML shell and the Luau canvas HUD (boons, banners, shop, pause/result cards) switch live. Append `?lang=zh-CN` or `?lang=en-US` to choose at boot.

## 3. Controls & Gameplay

| Action | Input |
| --- | --- |
| Move | `W` / `A` / `S` / `D` |
| Aim / Fire | Mouse (floor-plane aim) / `LMB` (hold for automatic fire) |
| Nova | `RMB` (or `F` / `Q`) — radial blast on a 5 s cooldown |
| Dash (i-frames) | `Space` — invulnerable burst, 0.85 s cooldown |
| Cataclysm | `B` when the EMBER gauge is full — 5 s Overdrive + room-wide blast |
| Pause / Mute | `Tab` or `Esc` / `M` |
| Switch language (中文 / EN) | `L`, title-screen chip or top-right **中文 / EN** button |
| Pick a boon / buy | Click a card or press `1` / `2` / `3`; `E` leaves the shop |
| Restart after result | `R`, `Space` or click |

Core mechanics:

- **Procedural descent**: every depth rolls a fresh 5×4 room graph — a main path of `start → combat → combat → boss` plus side rooms (`treasure`, `rest`, `shop`, `elite`). Doors follow the spanning tree, so the boss is always a real trek away.
- **Room loop**: entering a combat room seals the gates, spawns 1–3 waves (with telegraphed spawn portals), then opens a reward altar. Touch it to pick **1 of 3 boons**.
- **18 stackable boons** (common / rare / epic): Prism Split (multishot), Piercing Core, Ricochet, Arc Conduit (chain lightning), Cinder Brand (burn), Rime Lens (chill), Orbiting Wisps, Dash Nova, Volatile Husks, Ashen Thirst (lifesteal), Glass Edge, Windstep, Twin Nova, Keen Edge (crit), Gilded Lens (gold + magnet), Aegis Lattice (ward), Kindled Core (fire rate), Deep Might.
- **Enemies**: Cinder Mite (swarm), Prism Spitter (ranged orbs), Magma Charger (telegraphed lane dash), Volatile Bomber (fuse + blast), Vault Warden (heavy slam), Hollow Shade (blink + fan) — plus elite variants from depth II, and **ember vents** that erupt on a cycle from depth II.
- **Three bosses, two phases each**: Cinder Warden (slam / charge / ring / summon), Rime Matriarch (spiral / lance / blink / summon), The Hollow Regent (beams / nova / charge / ring / summon). At 50 % health the core is exposed and patterns speed up.
- **Ember & Cataclysm**: hits and kills fill the EMBER gauge; spending it triggers Overdrive (faster fire, invulnerable start) and a shockwave that clears orbs.
- **Economy & recovery**: gold drops from kills, the shop sells heal / max vital / a random boon, the rest lantern heals, and the boss room grants a guaranteed rare-or-epic boon before the descent sigil appears.
- **Legacy**: every cleared depth leaves a permanent mark (+4 % damage, +3 vital) that carries into the next run — death ends the run and reshuffles the vault.
- **Ranking**: depth reached, rooms, kills, time, gold and boons produce `S / A / B / C` on the result card.
- **Generative audio**: `ember_audio.js` synthesises an original D-phrygian score that switches phase for title / calm / combat / boss / victory, transposes down on deeper floors, and routes all Luau `[sfx]` events to WebAudio.

## 4. Build WASM

```bash
# Needs the Emscripten SDK + emdawnwebgpu (same environment as the game-samples WASM builds)
bash web/roguelike/build_wasm.sh
```

The script:

1. Configures with `emcmake cmake` into `web/roguelike/build-wasm` (WebGPU ON, WebGL2 fallback ON, single-threaded, Jolt OFF, Luau compiler ON) and clears stale caches automatically;
2. Reuses the LUAU/ZSTD/OPUS/STB sources from `../moonlite-engine/build-studio-wasm/_deps` when present;
3. Embeds `scripts/common` + `scripts/kits/roguelike` into the wasm via `--embed-file`, tracked with a CMake stamp + `LINK_DEPENDS` so Luau edits re-stage and re-link;
4. Copies `moonlite_emberdeep.js/.wasm`, `index.html` and `ember_audio.js` into `web/roguelike/dist/`.

Environment variables: `MOONLITE_ENGINE_DIR`, `MOONLITE_EMBER_BUILD_DIR`, `MOONLITE_EMBER_LTO=ON` (size optimisation, slower build). `main.cpp` sets the Luau per-call CPU budget to 24 ms so pooled scene construction and room rebuilds stay inside the deadline on WASM.

## 5. Automated Smoke Test (Browser + WebGPU + WebGL2)

```bash
(cd web/roguelike/dist && python3 -m http.server 8796 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/roguelike/smoke_probe.cjs
# skip the ~3 minute full descent with EMBER_FULL_RUN=0
# skip the WebGL2 fallback pass with EMBER_WEBGL2=0
```

The probe:

- Verifies loading → title readiness, zero console/page/network errors and `window.__emberBackend === 'webgpu'`;
- Clicks **DESCEND INTO THE EMBERDEEP**, confirms the generative `AudioContext` is `running`, walks, fires, casts nova and dashes;
- Tests pause/resume, language switching and mute through the utility buttons;
- Measures rAF frame pacing on the interactive page;
- Opens a **WebGL2 fallback session** with `navigator.gpu` hidden, asserts `window.__emberBackend === 'webgl2'`, starts a run (title → playing → audio running) with no errors and captures `webgl2-title.png` / `webgl2-combat.png`;
- Opens `?autoplay=1`, captures depth I combat, the depth I boss, depth II combat, the depth III boss and the result card, and waits for `[selftest] PASS roguelike`;
- Saves screenshots to `web/roguelike/screenshots/`. Latest local run (Chromium + Vulkan WebGPU; WebGL2 fallback session also run, 1280×720): `backend = webgpu`, `60 FPS`, `audio.state = running`, `autoPass = depth=3/3 rooms=9 kills=57 boons=9 gold=161 time=115.4s rank=S`; WebGL2 session `backend = webgl2`, title/start/combat OK, `gl2Errors = []`, 0 errors.

## 6. Extension Ideas

- **Tuning**: every number lives in `data.luau` (boon tables, enemy stats, boss HP/patterns, wave recipes, themes); player constants are at the top of `main.luau`.
- **New boons**: add an entry to `D.BOONS` (id / rarity / max / color / icon) plus a `recompute_stats()` line and the two locale strings; the choice UI and shop pick it up automatically.
- **New enemies or boss patterns**: add a `D.ENEMIES` entry with a pool size in `D.ENEMY_POOL`, an `ai_<kind>` function and a `pat_<name>` boss pattern.
- **New depths**: append a `D.THEMES` palette, raise `D.DEPTH_COUNT` and add a boss to `D.BOSSES`.
- **Map shape**: `map.luau` builds the graph; change grid size, side-room weights or door rules without touching gameplay.
- **Audio**: edit the chord/progression tables and the `sfx()` switch in `ember_audio.js`; Luau emits `[sfx]` log events consumed by the shell.
- **Controls**: the top-down aim is a camera ray → floor intersection (`screen_to_ground`); the autopilot is decoupled in `autopilot()`.
