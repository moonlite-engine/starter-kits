# MoonLite Engine Starter Kits

English | [简体中文](README.zh-CN.md)

**19 pure-Luau gameplay starter kits** built for MoonLite Engine, following the game-type table in [`design/game-types.md`](../design/game-types.md).
Each kit is a runnable, readable, hackable mini-game: all gameplay logic lives in pure Luau under `scripts/kits/<kit>/` (entry `main.luau`, plus optional helper modules such as `fx.luau` / `levels.luau`), with zero gameplay C/C++ code; all 3D visuals are procedurally generated through the engine's generic `moonlite.*` bindings (unit cubes + PBR materials + UI + particles/lights/procedural SFX), with no external art or audio assets. The polished browser builds in `web/<kit>/` only add a thin WASM runner and HTML/WebAudio shell.

The four polished browser showcases below (and the engine localization subsystem) are fully **bilingual (简体中文 / English)**: switch at runtime with the title-screen chip, the in-game utility-bar language button or the `L` key; each showcase keeps its strings in `scripts/kits/<kit>/locales.luau` and draws Chinese/English canvas text with the engine UI font.

Every kit provides:
- A clear core gameplay loop with interactive controls;
- `--dev-flag autoplay=1` headless auto-completion (for regression testing, printing `[selftest] PASS <kit> ...`);
- A 3D scene, HUD, hit/pickup feedback, and procedural sound effects;
- Plenty of extension points (data-table driven: waves, cards, rooms, recipes, enemy stats, etc.).

---

## Showcases · WebGPU / WebGL2 / WASM

Four starter-kits have been polished into full browser-playable showcases. Each lives in its own folder under [`web/`](web/README.md) (with a thin runner, HTML/WebAudio shell, WASM build script, committed `dist/` bundle, Playwright smoke test and screenshots); see the [web showcase index](web/README.md) ([简体中文](web/README.zh-CN.md)).

All four builds prefer **WebGPU** and automatically fall back to **WebGL2** (the engine's lite render tier) when WebGPU is unavailable.

All four showcase builds support live **中文 / English** switching (title-screen chip, utility-bar language button, or `L`); append `?lang=zh-CN` or `?lang=en-US` to force the boot language.

### BLADE ECHO · Action starter-kit

A neon-shrine arena brawler with a 3-hit iai chain, cyclone heavy attack, dash i-frames + **Perfect Dodge** slow-motion, an **Echo Storm** ultimate gauge, 5 enemy types and a two-phase **Eclipse Shogun** boss, 60 FPS camera/post-FX juice, procedural WebAudio soundtrack and a polished HTML title/HUD shell. Ready-to-serve bundle: [`web/action/dist/`](web/action/dist/); rebuild with `bash web/action/build_wasm.sh`; details in [`web/action/README.md`](web/action/README.md) ([简体中文](web/action/README.zh-CN.md)).

```bash
python3 -m http.server 8792 --directory web/action/dist
# open http://127.0.0.1:8792/index.html in a WebGPU browser (or any WebGL2 browser)
```

### LANTERN SKYWAY · Platformer starter-kit

A twilight precision platformer: guide Lumi the lantern fox across three handcrafted floating skyways with coyote time, jump buffering, double jump, paper-kite glide, air dash + **wisp banishing**, bounce petals, moving ferries and lifts, lantern checkpoints, 24 starlight shards, `S/A/B/C` ranks and a moon-gate finale — with a 44-band gradient sky, crescent moon, themed pagodas / lantern trees / crystal spires, 60 FPS camera, bloom/chromatic feedback and a generative pentatonic WebAudio score. Ready-to-serve bundle: [`web/platformer/dist/`](web/platformer/dist/); rebuild with `bash web/platformer/build_wasm.sh`; details in [`web/platformer/README.md`](web/platformer/README.md) ([简体中文](web/platformer/README.zh-CN.md)).

```bash
python3 -m http.server 8793 --directory web/platformer/dist
# open http://127.0.0.1:8793/index.html in a WebGPU browser (or any WebGL2 browser)
```

### STARFORGE PROTOCOL · FPS starter-kit

A first-person wave arena shooter on an orbital forge platform above a ringed gas giant: pointer-lock mouse look, Pulse Rifle + Scatter Cannon with hitscan tracers, **Focus** bullet-time, dash i-frames, an **Overdrive** ultimate, heal orbs, four escalating waves (Motes, Stalkers, Sentinels) and a two-phase **WARDEN-OS** boss with ring bursts, spiral curtains and a sweeping cover-blocked laser, S/A/B/C ranking, procedural forge arena with per-wave accent tinting, Bloom/chromatic/shockwave post-FX and a generative 112 BPM synth soundtrack. Ready-to-serve bundle: [`web/fps/dist/`](web/fps/dist/); rebuild with `bash web/fps/build_wasm.sh`; details in [`web/fps/README.md`](web/fps/README.md) ([简体中文](web/fps/README.zh-CN.md)).

```bash
python3 -m http.server 8795 --directory web/fps/dist
# open http://127.0.0.1:8795/index.html in a WebGPU browser (or any WebGL2 browser)
```

### EMBERDEEP · Roguelike starter-kit

A top-down twin-stick roguelike descent through a procedurally generated crystal vault: every depth rolls a fresh 5×4 room graph (main path plus treasure / rest / shop / elite side rooms), sealed combat rooms open onto a 1-of-3 boon altar, 18 stackable boons build the run, six enemy types (plus elites and erupting ember vents from depth II) guard three two-phase bosses, and a full EMBER gauge unleashes Cataclysm Overdrive. Death reshuffles the vault while each cleared depth leaves a permanent Legacy mark, with S/A/B/C ranking, a minimap, a D-phrygian generative score that transposes down per depth and a polished bilingual HTML shell. Ready-to-serve bundle: [`web/roguelike/dist/`](web/roguelike/dist/); rebuild with `bash web/roguelike/build_wasm.sh`; details in [`web/roguelike/README.md`](web/roguelike/README.md) ([简体中文](web/roguelike/README.zh-CN.md)).

```bash
python3 -m http.server 8796 --directory web/roguelike/dist
# open http://127.0.0.1:8796/index.html in a WebGPU browser (or any WebGL2 browser)
```

## 1. Directory Structure

```
starter-kits/
├── README.md                     # English README (default)
├── README.zh-CN.md               # Chinese README
├── web/                          # Browser showcases, one self-contained folder per polished kit
│   ├── README.md / README.zh-CN.md   # Web showcase index
│   ├── action/                   # BLADE ECHO (ACT): runner, shell, audio, dist, screenshots, README
│   ├── platformer/               # LANTERN SKYWAY (Platformer): runner, shell, audio, dist, screenshots, README
│   ├── fps/                      # STARFORGE PROTOCOL (FPS): runner, shell, audio, dist, screenshots, README
│   └── roguelike/                # EMBERDEEP (Roguelike): runner, shell, audio, dist, screenshots, README
├── scripts/
│   ├── main.luau                 # Dispatch entry: --dev-flag kit=<name>
│   ├── common/                   # Tiny shared framework for all 19 kits
│   │   ├── input.luau            # Unified input semantics (buttons/pointer/number keys/autoplay)
│   │   ├── mathx.luau            # clamp/lerp/damp/2D-3D distance/facing quaternion/shuffle
│   │   ├── gfx.luau              # Cube entities, deferred scaling, batched per-frame Transform submit, lights/particles/camera
│   │   ├── ui.luau               # Immediate-mode UI: panels/centered text/progress bars/buttons/word wrap/history panel
│   │   ├── i18n.luau              # Engine-backed localization helpers (tr/format/toggle/pause button)
│   │   └── test.luau             # Headless selftest logging and watchdog
│   └── kits/
│       ├── action/                   # ACT — BLADE ECHO (main.luau + fx.luau + locales.luau)
│       ├── platformer/               # Platformer — LANTERN SKYWAY (main.luau + fx.luau + levels.luau + locales.luau)
│       ├── fps/                      # FPS — STARFORGE PROTOCOL (main.luau + fx.luau + locales.luau)
│       ├── roguelike/                # Roguelike — EMBERDEEP (main.luau + data.luau + map.luau + fx.luau + locales.luau)
│       └── <15 single-file kits>/    # tps fighting rpg arpg puzzle visual_novel rts tbs moba sim ccg metroidvania soulslike sandbox battle_royale
└── tools/
    ├── run_kit.sh                # Launch a single kit through moonlite_app_runner
    └── test_all.sh               # Headlessly run all 19 kits and verify PASS
```

This directory itself is a `moonlite_app_runner` project: `scripts/` is the Luau module root, `--entry` defaults to `main`, and `scripts/main.luau` loads the selected kit from `--dev-flag kit=<name>`; you can also use `--entry kits/<name>/main` directly.

---

## 2. Quick Start

### 2.1 Build the Runner

`starter-kits` launches through the generic `moonlite_app_runner` (located at `../game-samples/app_runner` in the workspace).

```bash
# From the moonlite-engine workspace root
cmake -S game-samples -B game-samples/build-native -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DMOONLITE_ENABLE_WEBGPU=OFF \
  -DMOONLITE_ENABLE_SDL3=OFF
cmake --build game-samples/build-native --target moonlite_app_runner -j
```

> For **interactive windowed play**, use a build with SDL3 (plus the WebGPU/wgpu backend when rendering is needed) and pass `--sdl`:
> ```bash
> cmake -S game-samples -B game-samples/build-sdl -G Ninja \
>   -DCMAKE_BUILD_TYPE=Release -DMOONLITE_ENABLE_SDL3=ON
> cmake --build game-samples/build-sdl --target moonlite_app_runner -j
> ./starter-kits/tools/run_kit.sh platformer --sdl
> ```
> In headless/no-GPU environments (such as CI), use `--dev-flag autoplay=1 --frames N` for logic selftests.

### 2.2 Launch a Kit

```bash
# From the starter-kits directory (defaults to ../game-samples/build-native/moonlite_app_runner)
./tools/run_kit.sh fps --dev-flag autoplay=1 --frames 1200
./tools/run_kit.sh platformer --sdl        # requires an SDL-enabled runner
./tools/run_kit.sh fighting --sdl --frames 0

# Or invoke the runner directly (any runner path works)
moonlite_app_runner starter-kits --dev-flag kit=ccg --dev-flag autoplay=1 --frames 1800

# You can also use a kit module as the entry directly
moonlite_app_runner starter-kits --entry kits/puzzle/main --dev-flag autoplay=1 --frames 1200
```

The `MOONLITE_APP_RUNNER` environment variable overrides the default runner path used by `tools/*.sh`.

### 2.3 Verify All Starter Kits

```bash
./tools/test_all.sh
```

The script runs `moonlite_app_runner starter-kits --dev-flag kit=<kit> --dev-flag autoplay=1 --frames 9000` for each of the 19 kits and checks for the `[selftest] PASS <kit>` marker (override the frame budget with `MOONLITE_TEST_FRAMES`). Current result:

```
  PASS  action         [selftest] PASS action rank=S score=9343 kills=19 max_combo=26 hp=111 time=34.8s
  PASS  platformer     [selftest] PASS platformer rank=A score=4200 shards=19/24 time=30.5s deaths=0
  PASS  fps            [selftest] PASS fps rank=S score=5643 kills=15 acc=72% time=23.9s dmg=0
  PASS  tps            [selftest] PASS tps waves=2 kills=9 hp=96 deaths=0 time=6.3s
  PASS  fighting       [selftest] PASS fighting rounds=2-0 time=26.9s
  PASS  rpg            [selftest] PASS rpg battles=2 potions=2 aria_lv=2 lyra_lv=2
  PASS  arpg           [selftest] PASS arpg level=3 kills=5 loot=5 atk=23 hp=96 time=4.7s
  PASS  puzzle         [selftest] PASS puzzle rooms=3 moves=6 time=5.0s
  PASS  visual_novel   [selftest] PASS visual_novel ending=answered choices=2 time=4.0s
  PASS  rts            [selftest] PASS rts time=9.5s marines=6 workers=4 core_hp=260
  PASS  tbs            [selftest] PASS tbs rounds=4 survivors=3 time=3.4s
  PASS  moba           [selftest] PASS moba time=8.9s level=1 crystals=18 blue_core=240
  PASS  sim            [selftest] PASS sim credits=64 buildings=7 time=12.0s
  PASS  ccg            [selftest] PASS ccg deck=10 hp=3 turns=10 time=4.7s
  PASS  metroidvania   [selftest] PASS metroidvania rooms=4 dash=true deaths=0 time=11.0s
  PASS  roguelike      [selftest] PASS roguelike depth=3/3 rooms=9 kills=58 boons=9 gold=161 time=113.4s rank=S
  PASS  soulslike      [selftest] PASS soulslike deaths=0 flasks=3 souls=231 time=14.4s
  PASS  sandbox        [selftest] PASS sandbox time=30.0s harvested=36 wood=2 stone=5 food=7 deaths=0
  PASS  battle_royale  [selftest] PASS battle_royale kills=7 hp=185 time=4.8s
starter-kits: 19 passed, 0 failed
```

(Kits that use `math.random`, such as `fighting` / `ccg` / `soulslike`, may show slightly different times/HP, but all of them still finish within the watchdog time.)

---

## 3. Unified Control Conventions

Both the Web and SDL3 hosts map the same key set to `moonlite.input()`, and all starter kits share the following semantics (see `scripts/common/input.luau`):

| Input | Engine field / bit | Semantic constant | Typical use |
| --- | --- | --- | --- |
| WASD / arrow keys | `move_x`, `move_y` (`W` is +Y) | — | Movement / cursor / selection |
| Mouse position | `mouse_x`, `mouse_y` (normalized [0,1]) | — | Click selection, aiming, buttons |
| Mouse motion | `look_dx`, `look_dy` (requires `moonlite.set_mouse_capture(true)`) | — | FPS/TPS camera rotation |
| Left button / Fire | `buttons/pressed` bit 0 | `input.PRIMARY` | Attack, confirm, click, harvest |
| Right button / Shockwave | bit 1 | `input.SECONDARY` | Heavy attack, block, cancel, attack-move |
| Space / Dash | bit 2 | `input.JUMP` | Jump, dodge, dash, end turn |
| F / Q / Shift / Flare | bit 3 | `input.ABILITY` | Skills, heavy attack, air dash |
| E / SwitchWeapon | bit 4 | `input.INTERACT` | Interact, drink potion, auto mode, eat |
| Tab / F1 | bit 5 | `input.UI` | Open backlog, reset, toggle mouse capture |
| B / Berserk | bit 6 | `input.ULT` | Ultimate skill (full meter / super) |
| Number keys 1..6 | `state.viz` (0..5, pressed this frame) | `input.number(inp)` | Menus / cards / recipes / options |

> Note: `moonlite.input()` returns a fresh state table each frame; `pressed` is edge-triggered (true only on the frame the key goes down).

---

## 4. Type → Starter-Kit Mapping

| game-types.md category | Starter-kit | Directory | Core gameplay loop | Controls |
| --- | --- | --- | --- | --- |
| Action ACT | **Blade Echo** | `action` | Read enemy wind-ups → 3-hit light combo / heavy spin / dodge with i-frames → clear 3 enemy waves, combo & style score | WASD move, mouse aim, LMB light, RMB heavy, SPACE dodge |
| Platformer | **Lantern Skyway** | `platformer` | 3 twilight stages: run, double jump, paper-kite glide, air dash + wisp banishing, bounce petals, ferries/lifts, lantern checkpoints, 24 shards, moon gate, S/A/B/C rank | A/D, SPACE/W jump x2 (hold glide), SHIFT/F dash, R lantern |
| First-Person Shooter FPS | **Starforge Protocol** | `fps` | First-person pointer-lock look, Pulse Rifle / Scatter Cannon hitscan combat, Focus bullet-time, dash i-frames, Overdrive ultimate, 4 waves and a two-phase WARDEN-OS boss with S/A/B/C rank | WASD, mouse look + LMB fire, RMB focus, SPACE/SHIFT dash, E reload, 1/2 weapons, B overdrive, TAB pause |
| Third-Person Shooter TPS | **Cover Shift** | `tps` | Over-the-shoulder camera, cover damage reduction (E enter/exit cover), peek & burst fire, roll i-frames, 2 waves of turret drones | WASD, mouse, LMB fire, E cover, SPACE roll, TAB release mouse |
| Fighting FTG | **Rift Duel** | `fighting` | Frame data (startup/active/recovery), hit/block/hitstun/knockback, super meter, best-of-three vs AI | A/D move, LMB light, F heavy, hold RMB block, SPACE dash, B super |
| Role-Playing RPG | **Emberkeep Chronicle** | `rpg` | Opening two-choice story branch → two turn-based party battles (speed-ordered turn queue, attack/skill/defend/potion, level-ups) | Click buttons with mouse or 1..4 to pick commands; Space confirm story/continue |
| Action RPG ARPG | **Hollow Vow** | `arpg` | Explore the minimap → clear camps → pick up random drops with affixes (weapon/armor/move speed) → level up and grow stronger → defeat the Boss | WASD, LMB slash, F/Q whirlwind, SPACE dodge; drops auto-magnetize |
| Adventure / Puzzle AVG / Puzzle | **Prism Vault** | `puzzle` | Rotate `/` and `\` mirrors on a 6×6 board to steer the emitter beam into the prism; three progressively harder rooms | Click a mirror with mouse (camera ray → ground intersection) or WASD cursor + E rotate, TAB reset |
| Visual Novel VN | **Last Signal** | `visual_novel` | Typewriter text, branching choices, persistent flags, history backlog, three endings; scene color palette changes per node | LMB/SPACE advance, 1/2 choose, TAB backlog, E auto mode |
| Real-Time Strategy RTS | **Tidebound Command** | `rts` | Workers auto-mine and return to base → spend crystals to train workers / marines (1/2) → select units and right-click to attack-move → destroy the enemy core; enemies keep spawning raiders | LMB select, SPACE select all marines, RMB attack-move, 1 worker, 2 marine |
| Turn-Based Strategy TBS / 4X | **Iron Tactics** | `tbs` | 7×5 tactics grid: each unit gets one move + one attack per turn; cover damage reduction, blocking obstacles; wipe out all enemies | LMB select/move/attack, SPACE end turn, TAB restart |
| MOBA | **Aegis Lane** | `moba` | Single-lane tower push: minion waves auto-fight, last-hit to level up, Q/W/R skill cooldowns & mana costs, towers/core, enemy hero AI & respawn | WASD, LMB basic attack, F/Q Q cleave, E W heal, B R nova |
| Simulation SIM | **Lunar Outpost** | `sim` | 5×5 tile production chain: solar power → miner drills ore → hydroponics grows food → fabricator converts ore+food into launch quota; brownout/missing-input feedback | 1..4 select building, LMB place on an empty tile, RMB cancel |
| Card Game CCG / DBG | **Starlit Deck** | `ccg` | 3 energy and draw 5 cards per turn; read enemy intents to attack/defend/heal; after each victory pick 1 of 3 card rewards to add to the deck, clear two battles | 1..5 or click cards to play, SPACE/button end turn, 1..3 pick reward |
| Metroidvania | **Vesper Hollow** | `metroidvania` | Four-room hub: climb platforms in the Atrium to get Aether Dash, unlock the barrier, air-dash across the Gallery abyss to reach the Sanctum altar; HUD shows exploration/ability locks | A/D, SPACE jump, F/Q air dash |
| Roguelike / Roguelite | **Emberdeep** | `roguelike` | Procedural 3-depth vault (spanning-tree room graph): sealed combat rooms, 1-of-3 stackable boons (18 kinds), shop/rest/treasure/elite rooms, 6 enemy types, 3 two-phase bosses, dash i-frames, Cataclysm ultimate, permanent Legacy marks | WASD move, mouse aim, LMB fire, RMB nova, SPACE dash, B cataclysm, 1..3 pick boon |
| Soulslike | **Ashen Vigil** | `soulslike` | Stamina management: light/heavy attacks drain stamina, roll with i-frames, 3 flasks, Boss red-circle/dash telegraphs with phase-2 speed-up; death resets the Boss at the bonfire | WASD, LMB light, F/Q heavy, SPACE roll, E flask |
| Sandbox / Survival | **Driftwood Atoll** | `sandbox` | Gather trees/stone/bushes (nodes respawn) → craft stone axe/campfire/shelter → eat berries to hold off hunger, stay near fire at night against cold → survive two nights | WASD, LMB gather, E eat berry, 1 axe, 2 campfire, 3 shelter |
| Battle Royale | **Last Beacon** | `battle_royale` | 7 AIs brawl with you + a shrinking energy ring; pick up weapons/armor/medkits to power up, take damage outside the ring; be the last one standing | WASD, LMB auto-aim fire at nearest enemy, SPACE dash, walk over supply crates to auto-pick up |

---

## 5. Shared Framework (`scripts/common/`)

### `input.luau`
- Semantic button-bit constants (`PRIMARY`/`SECONDARY`/`JUMP`/`ABILITY`/`INTERACT`/`UI`/`ULT`).
- `poll()` wraps `moonlite.input()`, exposing `down/pressed/bit`, `axis_x/axis_y`, `number(inp)`, `pointer`, `autoplay()`, `flag()`.

### `mathx.luau`
- `clamp/lerp/damp/sign/approach`, 2D/3D length & distance, `norm2/norm3`, `yaw_to`, `yaw_quat`, `circle_overlap`, easing, and `shuffle`.

### `gfx.luau`
- `setup(opts)`: unified clear color, main directional light, PostFX (exposure/Bloom/SSR/IBL).
- `box(x,y,z,sx,sy,sz,r,g,b,opts)`: spawns a cube entity (Transform + MeshRenderer + PBR RenderMaterial, optionally with light/transparency/emissive/initial yaw).
- **Deferred scale queue**: the engine's `set_scale` requires the entity's Transform to exist already (the command queue commits next frame), so `gfx.update()` retries `pcall(moonlite.set_scale, ...)` at the start of every frame until it succeeds; all kits use it to avoid losing first-frame scales.
- `move / move_q / park / begin / commit`: collect dynamic entities each frame into a buffer with a 16-byte header + 48-byte quaternion packets and call `moonlite.commit_transforms` once (the same zero-copy path as the engine's bundled Luau samples).
- `set_color/set_emissive/set_alpha`, `light/emit/shock/tone`, `cam_topdown/cam_side/cam_behind`.

### `ui.luau`
- `begin(inp)` reads viewport pixels and normalized mouse/click edges; `rect/panel/text/text_shadow/text_width/text_center/text_right/paragraph/wrap/bar/button/header/hint/center_panel`.
- Canvas text uses the engine UI font: native builds pick a system CJK font when present and WASM builds load the embedded multilingual Noto Sans CJK SC subset (`/moonlite/ui_font.ttf`); `ui.text_width` delegates to `moonlite.measure_text` for accurate UTF-8/CJK centering. The four showcase kits use `common/i18n.luau` + `locales.luau` for live 中文/EN switching; the other 15 kits keep English HUD strings.

### `test.luau`
- `init(name)`, `log`, `pass/fail/check`, `watchdog(seconds)`. The success marker format is `[selftest] PASS <kit> <details>`, aggregated by `tools/test_all.sh`.

---

## 6. Engine-side Companion Enhancements & Fixes

While building the starter kits, the following enhancements were made to `moonlite-engine` to fill real gameplay gaps (so that types such as FPS/TPS could be implemented):

1. **Relative mouse look (mouse capture)**
   - Added the `PlatformHost::set_mouse_capture(bool)` virtual interface; `HeadlessPlatformHost` is a no-op.
   - Web host (`platform_host.cpp`): `EM_JS` maintains a `capture` flag; when enabled it requests Pointer Lock on `#canvas` (falling back to plain mousemove without a user gesture), listens to `mousemove` `movementX/Y`, and scales them into `look_dx/look_dy`; when disabled it exits Pointer Lock and restores the cursor.
   - SDL3 host (`sdl_platform_host.cpp`): uses `SDL_SetWindowRelativeMouseMode` + `SDL_GetRelativeMouseState` to fill `look_dx/look_dy`.
   - New script binding `moonlite.set_mouse_capture(enabled: boolean)` (`luau_vm.hpp/.cpp`, `engine.cpp` ScriptBridge, API registry, automatically emitted into the `.d.luau` type declarations by `generate_d_luau()`).
   - Consumers: `fps` / `tps` starter kits (TAB toggles capture).
2. **Camera aspect ratio fix**
   - The PreRender phase of `MoonLiteEngine::tick` now updates `camera_.aspect = width / height` from the host viewport. Previously `camera_.aspect` was fixed at 16:9, stretching non-16:9 windows/canvases horizontally.
3. **Note on scaling deferred-created entities**
   - `moonlite.set_scale` still requires the entity to already have a Transform; the starter-kit shared layer's `gfx.update()` retries with `pcall` to handle deferred Transforms (no changes to the ECS command model needed).
4. **Multilingual localization subsystem + CJK WASM font**
   - Added `engine/localization` (`Localization`: BCP-47 normalization, locale registry, per-locale string catalogs, base-language/fallback resolution, revision counter) and wired it into `MoonLiteEngine` (`EngineConfig::default_locale`, overridable via `--dev-flag locale=<tag>` / `lang=<tag>`).
   - New Luau bindings: `moonlite.register_locale`, `moonlite.load_catalog`, `moonlite.set_locale`, `moonlite.get_locale`, `moonlite.locales`, `moonlite.tr`, plus `moonlite.measure_text` (real-font UTF-8/CJK-aware text width, now used by `ui.text_width`).
   - WASM builds embed a ~1.5 MB Noto Sans CJK SC Medium subset (`engine/render/assets/ui_font.ttf`: ASCII + full GB2312 Hanzi + kit glyphs) at `/moonlite/ui_font.ttf` with dynamic glyph rasterization into a 1024×1024 atlas. Web mouse/touch input now ignores events originating outside `#canvas`, so HTML buttons (language/pause/mute) never leak into gameplay input.
   - The four showcases share `scripts/common/i18n.luau` + `kits/<kit>/locales.luau` and switch languages live via `L`, the title-screen chip, the utility-bar button or `?lang=`, updating both the HTML shell and Luau canvas HUD.

---

## 7. How to Add a Starter Kit

1. Create a module at `scripts/kits/<name>/main.luau` returning `{ on_init, on_update }`.
2. Require `common/gfx`, `common/input`, `common/ui`, `common/mathx`, `common/test`, and in `on_init()`:
   - `test.init("<name>")`, `state.autoplay = input.autoplay()`;
   - `gfx.setup({...})` to set the mood;
   - use `gfx.box(...)` to spawn the scene/entities; pool dynamic entities and in `on_update` do `gfx.begin() ... gfx.move/park ... gfx.commit()`.
3. In `on_update(dt)` update game logic and HUD (draw after `ui.begin(inp)`), and call `test.watchdog(seconds)`.
4. Write a `state.autoplay` auto-completion path that calls `test.pass("...")` (or `test.fail`) when complete.
5. Add the kit name to the `KITS` array in `tools/test_all.sh` and the `scripts/main.luau` comments, then run `./tools/test_all.sh` to verify.

---

## 8. Suggested Extension Directions

- **Data-driven**: `WAVES` / `CARDS` / `ROOMS` / `RECIPES` / `BUILD_ORDER` / `LOOT_TABLE` etc. are all grouped at the top of each kit; tweak numbers before expanding systems.
- **Art upgrade**: everything is currently procedural cubes + emissive materials; replace `gfx.box` with custom meshes or scenes/prefabs (`moonlite.load_scene` / `moonlite.instantiate_prefab`).
- **UI / Localization**: `ui.luau` is a replaceable immediate-mode layer; follow the showcase kits (`scripts/common/i18n.luau` + `locales.luau` + `moonlite.load_catalog` / `moonlite.set_locale`) to add instant bilingual HUD text to any other kit.
- **Networking**: `relay_arena_luau` / the engine's `moonlite.net_*` bindings can combine with `moba`, `battle_royale`, `fighting`, etc. for state sync.
- **Physics**: collisions are currently mostly analytic Luau geometry (AABB/circle/ray intersection), which suits starter-kit readability; when real rigid bodies are needed, wire in `moonlite.add_rigidbody`, `poll_collisions`, `raycast_batch`.
