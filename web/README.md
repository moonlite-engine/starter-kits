# Web Showcases — WebGPU / WASM

English | [简体中文](README.zh-CN.md)

Ready-to-play browser builds of polished MoonLite starter-kits. Each showcase keeps its gameplay in pure Luau under `scripts/kits/<kit>/`, while the thin C++ runner, HTML shell, generative WebAudio soundtrack, WASM build script, Playwright smoke probe, committed `dist/` bundle and screenshots live in their own `web/<kit>/` folder.

## Showcases

| Kit | Game | Play | Docs |
| --- | --- | --- | --- |
| `action` | **BLADE ECHO** · 刃影回响 — neon-shrine arena brawler with 3-hit iai chain, Perfect Dodge slow-mo, Echo Storm and a two-phase boss | `python3 -m http.server 8792 --directory web/action/dist` → `http://127.0.0.1:8792/index.html` | [English](action/README.md) · [简体中文](action/README.zh-CN.md) |
| `platformer` | **LANTERN SKYWAY** · 灯月天阶 — twilight precision platformer with double jump, paper-kite glide, air dash + wisp banishing, 3 handcrafted stages and 24 shards | `python3 -m http.server 8793 --directory web/platformer/dist` → `http://127.0.0.1:8793/index.html` | [English](platformer/README.md) · [简体中文](platformer/README.zh-CN.md) |
| `fps` | **STARFORGE PROTOCOL** · 星炉协议 — first-person orbital-forge wave shooter with Pulse Rifle / Scatter Cannon, Focus bullet-time, dash i-frames, Overdrive, 4 waves and the two-phase WARDEN-OS boss | `python3 -m http.server 8795 --directory web/fps/dist` → `http://127.0.0.1:8795/index.html` | [English](fps/README.md) · [简体中文](fps/README.zh-CN.md) |

All three builds require a WebGPU-capable desktop browser (Chrome / Edge 113+). Append `?autoplay=1` for the automated demo/test run, or run the embedded headless check with `node web/<kit>/dist/<bundle>.js`.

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
│   ├── smoke_probe.cjs           # Playwright + Chromium WebGPU E2E
│   └── README.md / README.zh-CN.md
├── platformer/                   # LANTERN SKYWAY (Platformer starter-kit)
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / sky_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
└── fps/                          # STARFORGE PROTOCOL (FPS starter-kit)
    ├── main.cpp / CMakeLists.txt
    ├── build_wasm.sh
    ├── index.html / forge_audio.js
    ├── dist/
    ├── screenshots/
    ├── smoke_probe.cjs
    └── README.md / README.zh-CN.md
```

## Adding Another Polished Kit

1. Keep gameplay modules in `scripts/kits/<kit>/` (for example `main.luau` plus optional `fx.luau` / `levels.luau`).
2. Create `web/<kit>/` with its own `main.cpp`, `CMakeLists.txt`, `build_wasm.sh`, `index.html`, audio script, `smoke_probe.cjs` and READMEs. Follow an existing showcase as a template.
3. Stage only `scripts/common` and `scripts/kits/<kit>` into the embed directory, track the script folder with a CMake stamp + `LINK_DEPENDS`, and link with `-fwasm-exceptions` when the Luau compiler is enabled.
4. Build into `web/<kit>/dist/` and keep `web/<kit>/build-wasm/` untracked (already covered by `.gitignore`).
5. Add the new kit to the table above and to the root starter-kits READMEs.
