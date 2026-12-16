# STARFORGE PROTOCOL

English | [简体中文](README.zh-CN.md)

> The browser-ready showcase build of the First-Person Shooter (FPS) starter-kit: pure Luau first-person combat + a procedural orbital-forge arena + one-command WebGPU/WASM packaging.

![Title](screenshots/title.png)
![Gameplay](screenshots/gameplay.png)
![Combat](screenshots/combat.png)
![Wave 2](screenshots/wave2.png)
![Wave 3](screenshots/wave3.png)
![Boss](screenshots/boss.png)
![Victory](screenshots/victory.png)

## 1. Deliverables

- **Ready-to-play WASM bundle**: `web/fps/dist/`
  - `index.html`: bilingual sci-fi title screen, four-wave mission briefing, loading screen, WebGPU fallback page, pointer-lock hint and the in-game pause / mute / language / fullscreen utility bar
  - `forge_audio.js`: asset-free Web Audio generative synth/industrial soundtrack (112 BPM, D minor, bass + kick/snare/hats + arp + boss stabs + reactor hum) plus SFX for rifle, scatter, reload, hit, kill, dash, focus, overdrive, boss attacks and more
  - `moonlite_starforge.js` / `moonlite_starforge.wasm`: MoonLite WebGPU runtime with embedded Luau scripts (`scripts/common` + `scripts/kits/fps`), roughly 2.9 MB wasm (includes the embedded ~1.5 MB CJK UI font)
- **Source files**:
  - `../../scripts/kits/fps/main.luau`: gameplay state machine, first-person camera + view-model, hitscan combat, enemy AI, two-phase boss, waves, HUD, autopilot and web hooks
  - `../../scripts/kits/fps/fx.luau`: pooled VFX (hitscan tracers, muzzle/impact flashes, shock/spawn rings) moved through the shared batched transform commit
  - `../../scripts/kits/fps/locales.luau`: zh-CN / en-US string catalogs (weapons, waves, banners, HUD, pause/result cards) registered through `common/i18n.luau`
  - `main.cpp` / `CMakeLists.txt`: browser runner (exports `forge_start` / `forge_restart` / `forge_toggle_pause` / `forge_toggle_mute` / `forge_set_locale` to the HTML shell)
  - `index.html` / `forge_audio.js`: browser shell and generative audio
  - `build_wasm.sh`: one-command WASM build script
  - `smoke_probe.cjs`: Playwright + Chromium (WebGPU/Vulkan) smoke test that saves screenshots into `screenshots/`

## 2. Play It

```bash
# WebGPU requires a secure context; WebGL2 fallback works on http://127.0.0.1 or https
python3 -m http.server 8795 --directory web/fps/dist
# open http://127.0.0.1:8795/index.html in a WebGPU browser (or any WebGL2 browser)
```

- Prefers **WebGPU** (Chrome / Edge 113+; local Chromium with `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan`) and automatically falls back to **WebGL2** (engine lite render tier) when WebGPU is unavailable.
- Without WebGPU or WebGL2 the page shows a friendly fallback (`#fatal`).
- After clicking **DEPLOY TO THE FORGE**, click once on the canvas to lock the mouse pointer (click again if you released it). Pressing `Esc` releases the pointer and pauses the run.
- Headless logic check: `node web/fps/dist/moonlite_starforge.js` (runs the embedded Luau autoplay and prints `[selftest] PASS fps ...`).
- Auto demo / screenshots: append `?autoplay=1` (`http://127.0.0.1:8795/index.html?autoplay=1`) — the autopilot clears all four waves including the boss.
- Language: switch 简体中文 / English with the title-screen chip (top-right), the in-game utility-bar **中文 / EN** button, or the `L` key. The choice is stored in `localStorage` and sent to the engine via `forge_set_locale`, so the HTML shell, pointer hint and Luau canvas HUD (weapons, waves, banners, pause/result cards) switch live. Append `?lang=zh-CN` or `?lang=en-US` to choose at boot.

## 3. Controls & Gameplay

| Action | Input |
| --- | --- |
| Move | `W` / `A` / `S` / `D` |
| Look / Fire | Mouse (pointer lock) / `LMB` (hold for automatic fire) |
| Focus bullet-time | Hold `RMB` — slows hostiles and projectiles to 36%, tightens spread, drains the FOCUS gauge |
| Dash (i-frames) | `Space` or `Shift` — short invulnerable burst, 0.82s cooldown |
| Reload | `E` (auto-reloads when the magazine runs dry) |
| Switch weapon | `1` Pulse Rifle / `2` Scatter Cannon |
| Overdrive ultimate | `B` when the OVERDRIVE gauge is full — 8s of +50% damage, 1.72x fire rate, faster movement |
| Pause / Mute | `Tab` or `Esc` / `M` |
| Switch language (中文 / EN) | `L`, title-screen chip or top-right **中文 / EN** button |
| Restart after result | `R`, `Space` or click |

Core mechanics:

- **Pulse Rifle**: 32-round automatic hitscan rifle (15 dmg, 0.095s interval) with a cyan tracer and tight spread.
- **Scatter Cannon**: 6-round 9-pellet shotgun (11 dmg per pellet, wide cone) for close-range burst on Stalkers and Sentinels; orange tracers.
- **Focus bullet-time**: drains 34/s and regenerates 15/s; frames the crosshair in cyan brackets and adds chromatic aberration while enemy AI, bullets and the boss run on the slowed clock.
- **Dash & Overdrive**: dash grants invulnerability frames plus a shock ring; Overdrive is charged by hits/kills (100% full) and announced with a banner.
- **Heal orbs**: destroyed enemies occasionally drop green repair orbs (+18 integrity when collected, higher chance when hurt). Clearing a wave also restores +18.
- **Four waves**: `WAVE 01 // MOTES` (4 Motes), `WAVE 02 // PACK HUNTERS` (3 Motes + 2 Stalkers), `WAVE 03 // SENTINEL` (Sentinel + 2 Stalkers + 2 Motes), `WAVE 04 // WARDEN-OS` (boss + summons).
- **Enemies**:
  - **Mote** — floating orb with spinning wing rings; orbits at mid range and fires slow magenta bolts after a visible charge.
  - **Stalker** — ground hunter that chases, winds up, then lunges; evades with dash or kills with the scatter cannon.
  - **Sentinel** — heavy walker that fires three-shot orange fans and enrages below 50% HP.
  - **WARDEN-OS** — two-phase floating core boss: ring bursts, aimed volleys, summons; at 50% HP armour deploys (PHASE II) adding spiral bullet curtains and a rotating sweep laser that can be blocked by cover pillars.
- **Ranking**: score, accuracy bonus, time bonus and damage bonus produce `S / A / B / C` with full stats on the result card.
- **Procedural orbital forge**: octagonal cover pillars with accent lamps, four forge towers, perimeter guard rail with energy strips, reactor floor emblem with rotating spokes, layered ringed gas giant, star field and distant pylons, plus Bloom/chromatic aberration/shockwave post-processing and a dynamically tinted wave accent (cyan → amber → magenta → red).
- **Generative audio**: `forge_audio.js` synthesises an original 112 BPM D-minor score that switches intensity/phases for title, combat, boss and victory, and routes all Luau `[sfx]` events to WebAudio.

## 4. Build WASM

```bash
# Needs the Emscripten SDK + emdawnwebgpu (same environment as the game-samples WASM builds)
bash web/fps/build_wasm.sh
```

The script:

1. Configures with `emcmake cmake` into `web/fps/build-wasm` (WebGPU ON, single-threaded, Jolt OFF, Luau compiler ON) and clears stale caches automatically;
2. Reuses the LUAU/ZSTD/OPUS/STB sources from `../moonlite-engine/build-studio-wasm/_deps` when present;
3. Embeds `scripts/common` + `scripts/kits/fps` into the wasm via `--embed-file`, tracked with a CMake stamp + `LINK_DEPENDS` so Luau edits re-stage and re-link;
4. Copies `moonlite_starforge.js/.wasm`, `index.html` and `forge_audio.js` into `web/fps/dist/`.

Environment variables: `MOONLITE_ENGINE_DIR`, `MOONLITE_FORGE_BUILD_DIR`, `MOONLITE_FORGE_LTO=ON` (size optimisation, slower build). `main.cpp` sets the Luau per-call CPU budget to 12 ms so building the procedural arena on WASM stays inside the deadline.

## 5. Automated Smoke Test (Browser + WebGPU)

```bash
(cd web/fps/dist && python3 -m http.server 8795 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/fps/smoke_probe.cjs
```

The probe:

- Verifies loading → title readiness and zero console/page/network errors;
- Clicks **DEPLOY TO THE FORGE**, confirms the generative `AudioContext` is `running`, fires the rifle, switches to the scatter cannon, dashes, reloads and holds focus;
- Tests pause/resume and mute through the utility buttons;
- Measures rAF frame pacing on the interactive page;
- Opens `?autoplay=1`, captures wave 1/2/3, the boss and the victory card, and waits for `[selftest] PASS fps`;
- Saves screenshots to `web/fps/screenshots/` (`title.png`, `gameplay.png`, `combat.png`, `scatter.png`, `focus.png`, `pause.png`, `wave1.png`, `wave2.png`, `wave3.png`, `boss.png`, `victory.png`). Latest local run (Chromium + NVIDIA Lovelace Vulkan WebGPU, 1280×720): `60 FPS`, `audio.state = running`, `autoPass = rank=S score=5643 kills=15 acc=72% time=23.9s dmg=0`, 0 errors.

## 6. Extension Ideas

- **Tuning**: all numbers live at the top of `main.luau` — `WEAPON_DEFS`, `ENEMY_DEFS`, `WAVES`, `BOSS_HP` and the movement/dash/focus/overdrive constants.
- **New weapons**: add an entry to `WEAPON_DEFS` (interval/mag/pellets/damage/spread/color) and a model in `init_weapons()`; the HUD and switching logic pick it up.
- **New enemies or boss patterns**: add a pool in `init_enemy_pools()` plus an `update_*` function; boss attacks are the `b.state` branches in `update_boss()`.
- **Visual upgrades**: replace unit cubes with custom meshes or change the arena palette in `build_world()`; the accent tint table (`ACCENT_SPEC`) and `update_scene_anim()` control the per-wave colour shift.
- **Audio**: edit the chord/progression tables and `sfx()` switch in `forge_audio.js`; Luau emits `[sfx]` log events consumed by the shell.
- **Controls**: pointer-lock look is driven by `moonlite.set_mouse_capture` + `inp.look_dx/look_dy`; the same bindings keep the autopilot decoupled in `autopilot_controls`.
