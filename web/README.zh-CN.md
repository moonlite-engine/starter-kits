# Web 展示版 — WebGPU / WebGL2 / WASM

[English](README.md) | 简体中文

MoonLite 精修 starter-kit 的浏览器可玩版本。每个展示版的玩法都保持在 `scripts/kits/<kit>/` 的纯 Luau 脚本中；而轻量 C++ 运行器、HTML 外壳、生成式 WebAudio 配乐、WASM 构建脚本、Playwright 冒烟脚本、已产出的 `dist/` 包与截图，都收在各自独立的 `web/<kit>/` 目录下。

四个构建都优先使用 **WebGPU**，在 WebGPU 不可用时自动回退到 **WebGL2**（引擎 lite 渲染档）。

四个展示版均支持**中英文即时切换**：点击标题页右上角的 **中文 / EN** 按钮、游戏内工具条的语言按钮，或按 **`L`** 键即可切换；语言选择会存入 `localStorage` 并通知引擎，HTML 外壳与 Luau 画布 HUD 同步刷新。URL 加 `?lang=zh-CN` 或 `?lang=en-US` 可指定启动语言。

## 展示列表

| Kit | 游戏 | 直接游玩 | 文档 |
| --- | --- | --- | --- |
| `action` | **BLADE ECHO · 刃影回响** — 霓虹刃之神社动作场：三段居合连斩、完美闪避慢镜、回响风暴、双阶段 Boss | `python3 -m http.server 8792 --directory web/action/dist` → `http://127.0.0.1:8792/index.html` | [English](action/README.md) · [简体中文](action/README.zh-CN.md) |
| `platformer` | **LANTERN SKYWAY · 灯月天阶** — 暮色精准平台跳跃：二段跳、纸鸢滑翔、空中冲刺净化幽影、三重手作关卡与 24 枚碎片 | `python3 -m http.server 8793 --directory web/platformer/dist` → `http://127.0.0.1:8793/index.html` | [English](platformer/README.md) · [简体中文](platformer/README.zh-CN.md) |
| `fps` | **STARFORGE PROTOCOL · 星炉协议** — 第一人称环星熔炉波次射击：脉冲步枪/散射炮、Focus 聚焦慢镜、冲刺无敌帧、过载爆发、四波敌人与双阶段 WARDEN-OS Boss | `python3 -m http.server 8795 --directory web/fps/dist` → `http://127.0.0.1:8795/index.html` | [English](fps/README.md) · [简体中文](fps/README.zh-CN.md) |
| `roguelike` | **EMBERDEEP · 烬渊** — 俯视角双摇杆肉鸽：程序化三层地窟、18 种可叠层赐福、6 种敌人、3 位双阶段首领、冲刺无敌帧与灾变大招 | `python3 -m http.server 8796 --directory web/roguelike/dist` → `http://127.0.0.1:8796/index.html` | [English](roguelike/README.md) · [简体中文](roguelike/README.zh-CN.md) |

四个版本都需要支持 WebGPU（推荐 Chrome / Edge 113+）或 WebGL2 的浏览器：有 WebGPU 时优先使用，不可用时自动回退到 WebGL2（roguelike 冒烟脚本会显式验证 WebGL2 回退会话）。URL 后加 `?autoplay=1` 可自动演示/测试，`?lang=zh-CN` / `?lang=en-US` 可指定语言；无头逻辑检查可用 `node web/<kit>/dist/<bundle>.js`。

## 多语言支持

- **引擎注册表**：`engine/localization` 维护按语言分组的字符串目录（`zh-CN` / `en-US`），支持 BCP-47 规范化、基础语言回退与修订号；向 Luau 暴露 `moonlite.register_locale`、`moonlite.load_catalog`、`moonlite.set_locale`、`moonlite.get_locale`、`moonlite.locales`、`moonlite.tr`，以及按真实字体做 UTF-8/CJK 感知排版测量的 `moonlite.measure_text`。
- **WASM 字体**：浏览器构建在 `/moonlite/ui_font.ttf` 内置 Noto Sans CJK SC Medium 子集（ASCII + GB2312 汉字 + 各 kit 用字），缺字按需栅格化进 1024×1024 图集。
- **玩法层**：每个 kit 有 `scripts/kits/<kit>/locales.luau`，通过 `scripts/common/i18n.luau`（`tr` / `format` / `toggle`，以及 native 暂停界面的切换按钮）查表；Web 运行器导出 `<kit>_set_locale` 并按 `window.__mlLocale` 启动。
- **HTML 外壳**：`index.html` 用 `data-en` / `data-zh`（以及 `-html` / `-title` / `-aria` 变体）和一小张 `I18N` 表处理动态状态文案。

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
│   ├── smoke_probe.cjs           # Playwright + Chromium WebGPU/WebGL2 冒烟
│   └── README.md / README.zh-CN.md
├── platformer/                   # LANTERN SKYWAY（Platformer starter-kit）
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / sky_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
├── fps/                          # STARFORGE PROTOCOL（FPS starter-kit）
│   ├── main.cpp / CMakeLists.txt
│   ├── build_wasm.sh
│   ├── index.html / forge_audio.js
│   ├── dist/
│   ├── screenshots/
│   ├── smoke_probe.cjs
│   └── README.md / README.zh-CN.md
└── roguelike/                    # EMBERDEEP（Roguelike starter-kit）
    ├── main.cpp / CMakeLists.txt
    ├── build_wasm.sh
    ├── index.html / ember_audio.js
    ├── dist/
    ├── screenshots/
    ├── smoke_probe.cjs
    └── README.md / README.zh-CN.md
```

## 后续新增精修 kit 的约定

1. 玩法模块留在 `scripts/kits/<kit>/`（`main.luau`，可按需加 `fx.luau` / `levels.luau` 等同目录模块）。
2. 新建 `web/<kit>/`，包含各自的 `main.cpp`、`CMakeLists.txt`、`build_wasm.sh`、`index.html`、音频脚本、`smoke_probe.cjs` 与双语 README；按现有展示版补充 `scripts/kits/<kit>/locales.luau`、`data-en`/`data-zh` 外壳文本与 `<kit>_set_locale` 导出。
3. 仅把 `scripts/common` 和 `scripts/kits/<kit>` 拷贝进嵌入目录，用 CMake stamp + `LINK_DEPENDS` 跟踪脚本变更；启用 Luau 编译器时链接 `-fwasm-exceptions`。
4. 构建产物输出到 `web/<kit>/dist/`；构建树 `web/<kit>/build-wasm/` 已被 `.gitignore` 忽略。
5. 在上表与根目录 README 中登记新展示版。
