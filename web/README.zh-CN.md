# Web 展示版 — WebGPU / WASM

[English](README.md) | 简体中文

MoonLite 精修 starter-kit 的浏览器可玩版本。每个展示版的玩法都保持在 `scripts/kits/<kit>/` 的纯 Luau 脚本中；而轻量 C++ 运行器、HTML 外壳、生成式 WebAudio 配乐、WASM 构建脚本、Playwright 冒烟脚本、已产出的 `dist/` 包与截图，都收在各自独立的 `web/<kit>/` 目录下。

## 展示列表

| Kit | 游戏 | 直接游玩 | 文档 |
| --- | --- | --- | --- |
| `action` | **BLADE ECHO · 刃影回响** — 霓虹刃之神社动作场：三段居合连斩、完美闪避慢镜、回响风暴、双阶段 Boss | `python3 -m http.server 8792 --directory web/action/dist` → `http://127.0.0.1:8792/index.html` | [English](action/README.md) · [简体中文](action/README.zh-CN.md) |
| `platformer` | **LANTERN SKYWAY · 灯月天阶** — 暮色精准平台跳跃：二段跳、纸鸢滑翔、空中冲刺净化幽影、三重手作关卡与 24 枚碎片 | `python3 -m http.server 8793 --directory web/platformer/dist` → `http://127.0.0.1:8793/index.html` | [English](platformer/README.md) · [简体中文](platformer/README.zh-CN.md) |
| `fps` | **STARFORGE PROTOCOL · 星炉协议** — 第一人称环星熔炉波次射击：脉冲步枪/散射炮、Focus 聚焦慢镜、冲刺无敌帧、过载爆发、四波敌人与双阶段 WARDEN-OS Boss | `python3 -m http.server 8795 --directory web/fps/dist` → `http://127.0.0.1:8795/index.html` | [English](fps/README.md) · [简体中文](fps/README.zh-CN.md) |

三个版本都需要支持 WebGPU 的桌面浏览器（Chrome / Edge 113+）。URL 后加 `?autoplay=1` 可自动演示/测试；无头逻辑检查可用 `node web/<kit>/dist/<bundle>.js`。

## 目录结构

```
web/
├── README.md / README.zh-CN.md   # 本索引
├── action/                       # BLADE ECHO（Action starter-kit）
│   ├── main.cpp / CMakeLists.txt # WASM 运行器与 Luau 嵌入
│   ├── build_wasm.sh             # 一键输出到 dist/
│   ├── index.html / blade_audio.js
│   ├── dist/                     # 已提交的可玩包
│   ├── screenshots/              # 冒烟截图
│   ├── smoke_probe.cjs           # Playwright + Chromium WebGPU 冒烟
│   └── README.md / README.zh-CN.md
├── platformer/                   # LANTERN SKYWAY（Platformer starter-kit）
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / sky_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
└── fps/                          # STARFORGE PROTOCOL（FPS starter-kit）
    ├── main.cpp / CMakeLists.txt
    ├── build_wasm.sh
    ├── index.html / forge_audio.js
    ├── dist/
    ├── screenshots/
    ├── smoke_probe.cjs
    └── README.md / README.zh-CN.md
```

## 后续新增精修 kit 的约定

1. 玩法模块留在 `scripts/kits/<kit>/`（`main.luau`，可按需加 `fx.luau` / `levels.luau` 等同目录模块）。
2. 新建 `web/<kit>/`，包含各自的 `main.cpp`、`CMakeLists.txt`、`build_wasm.sh`、`index.html`、音频脚本、`smoke_probe.cjs` 与双语 README，可直接参考现有展示版。
3. 仅把 `scripts/common` 和 `scripts/kits/<kit>` 拷贝进嵌入目录，用 CMake stamp + `LINK_DEPENDS` 跟踪脚本变更；启用 Luau 编译器时链接 `-fwasm-exceptions`。
4. 构建产物输出到 `web/<kit>/dist/`；构建树 `web/<kit>/build-wasm/` 已被 `.gitignore` 忽略。
5. 在上表与根目录 README 中登记新展示版。
