# Web Showcases — WebGPU / WebGL2 / WASM

English | [简体中文](README.zh-CN.md)

Ready-to-play browser builds of polished MoonLite starter-kits. Each showcase keeps its gameplay in pure Luau under `scripts/kits/<kit>/`, while the thin C++ runner, HTML shell, generative WebAudio soundtrack, WASM build script, Playwright smoke probe, committed `dist/` bundle and screenshots live in their own `web/<kit>/` folder.

All four builds prefer **WebGPU** and automatically fall back to **WebGL2** (the engine's lite render tier) when WebGPU is unavailable.

All four showcases are **bilingual (简体中文 / English)**. Switch languages with the title-screen **中文 / EN** chip, the in-game utility-bar language button, or the **`L`** key; the choice is saved in `localStorage` and sent to the engine so both the DOM shell and Luau canvas UI switch live. Append `?lang=zh-CN` or `?lang=en-US` to choose at boot.

## Showcases

| Kit | Game | Play | Docs |
| --- | --- | --- | --- |
| `action` | **BLADE ECHO** · 刃影回响 — neon-shrine arena brawler with 3-hit iai chain, Perfect Dodge slow-mo, Echo Storm and a two-phase boss | `python3 -m http.server 8792 --directory web/action/dist` → `http://127.0.0.1:8792/index.html` | [English](action/README.md) · [简体中文](action/README.zh-CN.md) |
| `platformer` | **LANTERN SKYWAY** · 灯月天阶 — twilight precision platformer with double jump, paper-kite glide, air dash + wisp banishing, 3 handcrafted stages and 24 shards | `python3 -m http.server 8793 --directory web/platformer/dist` → `http://127.0.0.1:8793/index.html` | [English](platformer/README.md) · [简体中文](platformer/README.zh-CN.md) |
| `fps` | **STARFORGE PROTOCOL** · 星炉协议 — first-person orbital-forge wave shooter with Pulse Rifle / Scatter Cannon, Focus bullet-time, dash i-frames, Overdrive, 4 waves and the two-phase WARDEN-OS boss | `python3 -m http.server 8795 --directory web/fps/dist` → `http://127.0.0.1:8795/index.html` | [English](fps/README.md) · [简体中文](fps/README.zh-CN.md) |
| `roguelike` | **EMBERDEEP** · 烬渊 — top-down twin-stick roguelike with procedural three-depth vaults, 18 stackable boons, 6 enemy types, 3 two-phase bosses, dash i-frames and a Cataclysm ultimate | `python3 -m http.server 8796 --directory web/roguelike/dist` → `http://127.0.0.1:8796/index.html` | [English](roguelike/README.md) · [简体中文](roguelike/README.zh-CN.md) |

All four builds require a browser with WebGPU (Chrome / Edge 113+ preferred) or WebGL2: WebGPU is used when available and WebGL2 is the automatic fallback (the roguelike smoke probe explicitly verifies the WebGL2 fallback session). Append `?autoplay=1` for the automated demo/test run, `?lang=zh-CN` / `?lang=en-US` to force a language, or run the embedded headless check with `node web/<kit>/dist/<bundle>.js`.

## Localization Support

- **Engine registry**: `engine/localization` stores per-locale string catalogs (`zh-CN` / `en-US`), resolves BCP-47 tags with base-language fallback, and is exposed to Luau as `moonlite.register_locale`, `moonlite.load_catalog`, `moonlite.set_locale`, `moonlite.get_locale`, `moonlite.locales`, `moonlite.tr`, plus `moonlite.measure_text` for UTF-8/CJK-aware layout.
- **WASM font**: browser builds embed a Noto Sans CJK SC Medium subset at `/moonlite/ui_font.ttf` (ASCII + GB2312 Hanzi + kit glyphs) and rasterize missing glyphs on demand into a 1024×1024 atlas.
- **Gameplay**: each kit owns `scripts/kits/<kit>/locales.luau` and uses `scripts/common/i18n.luau` (`tr` / `format` / `toggle` / pause-overlay toggle button for native builds). The web runner exports `<kit>_set_locale` and boots with `window.__mlLocale`.
- **Shell**: `index.html` localizes DOM text through `data-en` / `data-zh` (plus `-html` / `-title` / `-aria` variants) and a small `I18N` table for dynamic status strings.

## Directory Layout

```
web/
├── README.md / README.zh-CN.md   # this index
├── action/                       # BLADE ECHO (Action starter-kit)
│   ├── main.cpp / CMakeLists.txt # WASM runner + embedded Luau staging
│   ├── build_wasm.sh             # oneshot build into dist/
│   ├── index.html / blade_audio.js
│   ├── dist/                     # committed playable bundle
│   ├── screenshots/              # smoke-probe screenshots
│   ├── smoke_probe.cjs           # Playwright + Chromium WebGPU/WebGL2 E2E
│   └── README.md / README.zh-CN.md
├── platformer/                   # LANTERN SKYWAY (Platformer starter-kit)
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / sky_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
├── fps/                          # STARFORGE PROTOCOL (FPS starter-kit)
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / forge_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
└── roguelike/                    # EMBERDEEP (Roguelike starter-kit)
    ├── main.cpp / CMakeLists.txt
    ├── build_wasm.sh
    ├── index.html / ember_audio.js
    ├── dist/
    ├── screenshots/
    ├── smoke_probe.cjs
    └── README.md / README.zh-CN.md
```

## Adding Another Polished Kit

1. Keep gameplay modules in `scripts/kits/<kit>/` (for example `main.luau` plus optional `fx.luau` / `levels.luau`).
2. Create `web/<kit>/` with its own `main.cpp`, `CMakeLists.txt`, `build_wasm.sh`, `index.html`, audio script, `smoke_probe.cjs` and READMEs. Add `scripts/kits/<kit>/locales.luau`, bilingual `data-en`/`data-zh` shell text and a `<kit>_set_locale` export following an existing showcase as a template.
3. Stage only `scripts/common` and `scripts/kits/<kit>` into the embed directory, track the script folder with a CMake stamp + `LINK_DEPENDS`, and link with `-fwasm-exceptions` when the Luau compiler is enabled.
4. Build into `web/<kit>/dist/` and keep `web/<kit>/build-wasm/` untracked (already covered by `.gitignore`).
5. Add the new kit to the table above and to the root starter-kits READMEs.
