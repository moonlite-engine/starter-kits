# BLADE ECHO · 刃影回响

[English](README.md) | 简体中文

> Action（ACT）starter-kit 的浏览器精修版：纯 Luau gameplay + 程序化 3D 霓虹神社场景 + WebGPU WASM 一键打包。

![Title](screenshots/title.png)
![Combat](screenshots/combat.png)
![Boss](screenshots/boss.png)
![Victory](screenshots/victory.png)

## 1. 成品位置

- **可直接游玩的 WASM 包**：`web/action/dist/`
  - `index.html`：中英双语标题页、操作说明、HUD 外框、暂停/静音/语言/全屏按钮、加载与 WebGPU 回退页
  - `blade_audio.js`：零素材 Web Audio 生成式配乐（太鼓 + 低音 + 筝风拨弦 + 铺底）+ 斩击/重击/闪避/完美闪避/回响风暴等 SFX
  - `moonlite_blade_echo.js` / `moonlite_blade_echo.wasm`：内嵌 Luau 脚本（`scripts/common` + `scripts/kits/action`）的 MoonLite WebGPU 运行时（约 2.9MB wasm（含内嵌约 1.5MB 中英文字体））
- **源码**：
  - `../scripts/kits/action/main.luau`：玩法、4 波敌人、2 阶段 Boss、HUD、镜头/后处理
  - `../scripts/kits/action/fx.luau`：池化 VFX（刀光弧、冲击环、突刺光带、冲刺残影、预警边框、伤害飘字）
  - `../scripts/kits/action/locales.luau`：zh-CN / en-US 文案表，通过 `common/i18n.luau` 注册进引擎
  - `main.cpp` / `CMakeLists.txt`：浏览器运行器（导出 `blade_start` / `blade_toggle_pause` / `blade_toggle_mute` / `blade_set_locale` 等 C 钩子给 HTML）
  - `index.html` / `blade_audio.js`：浏览器外壳与生成式音频
  - `build_wasm.sh`：WASM 构建脚本
  - `smoke_probe.cjs`：Playwright + Chromium(WebGPU/Vulkan) 自动冒烟脚本（截图落在 `screenshots/`）

## 2. 直接游玩

```bash
# WebGPU 需要安全上下文；WebGL2 回退在 http://127.0.0.1 或 https 下均可
python3 -m http.server 8792 --directory web/action/dist
# 浏览器打开 http://127.0.0.1:8792/index.html（任意支持 WebGL2 的浏览器也可）
```

- 优先使用 **WebGPU**（Chrome / Edge 113+；本地 Chromium 可用 `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan` 启动），WebGPU 不可用时自动回退到 **WebGL2**（引擎 lite 渲染档）。
- 两者都不可用时页面会显示友好提示（`#fatal`）。
- 想在无头环境直接验证逻辑：`node web/action/dist/moonlite_blade_echo.js`（会运行内嵌 Luau autoplay，输出 `[selftest] PASS action ...`）。
- 调试/自动演示：在 URL 后加 `?autoplay=1`（如 `http://127.0.0.1:8792/index.html?autoplay=1`），游戏会自动用 autopilot 通关并用于截图/冒烟。
- 语言切换：点击标题页右上角按钮、游戏内工具条的 **中文 / EN** 按钮或按 `L` 键即可即时切换简体中文 / English；选择会存入 `localStorage` 并通过 `blade_set_locale` 通知引擎，HTML 外壳与 Luau 画布 HUD（波次、横幅、暂停/结算面板）同步刷新。URL 加 `?lang=zh-CN` 或 `?lang=en-US` 可指定启动语言。

## 3. 操作与玩法

| 操作 | 键位 |
| --- | --- |
| 移动 | `W A S D` / 方向键 |
| 瞄准 | 鼠标（3D 地面准星，精确射线投影） |
| 居合三连 | 鼠标左键（按住自动衔接三段；第三段大范围击退） |
| 旋风重击 | 鼠标右键 / `F` |
| 闪避（无敌帧） | `Space` |
| 回响风暴 | `B`（回响槽满 100 时；三段全屏月环） |
| 暂停 / 静音 / 全屏 | `ESC` 或 `P` / `M` / 右上角按钮 |
| 切换语言（中文 / EN） | `L`、标题页右上角或工具条 **中文 / EN** 按钮 |

核心机制：

- **三段居合连击**：每段不同的范围、前冲与动作时长；第三段带金色副弧、强击退和更高回响收益。
- **完美闪避**：在敌人出刀/弹幕命中的瞬间处于闪避无敌帧，触发慢镜（0.24× 时间缩放）、回响 +25、分数奖励并立刻刷新闪避冷却。
- **回响槽与回响风暴**：命中积攒回响，满槽后按 `B` 释放三段全屏月环，期间无敌、减速镜头脉冲与屏幕后处理（chromatic + shockwave）。
- **敌人种类**：赤刃浪人（近战预警弧斩）、余烬掠行者（高速蛇形突进）、铁卫重甲（大范围砸地）、棱镜悬浮者（保持距离发射光弹）。
- **四波流程**：三波普通敌人（含第 2 波弹幕、第 3 波重甲+悬浮者混编）→ 最终 Boss「蚀月将军」；Boss 半血进入二阶段：提速、更换攻击循环、召唤 2 名掠行者并触发转阶段演出。
- **生命补给**：击杀掉落磁吸翠绿生命微粒（+7 生命/+4 回响）；波次间自动回复少量生命并刷新闪避。
- **评级**：根据分数、最大连击、用时和承伤计算 `S / A / B / C` 评级；通关面板可点击或 `SPACE` 重开。
- **镜头与打击感**：跟随+瞄准偏移镜头、命中/击杀/重击镜头震动与冻帧、方向性色散与径向冲击波、动态点光源、剑刃/狐火/残影/月面符文环/浮空灯笼等场景动态。

## 4. 构建 WASM

```bash
# 需要 Emscripten SDK 与 emdawnwebgpu（与 game-samples 的 WASM 构建相同环境）
bash web/action/build_wasm.sh
```

脚本会：

1. 用 `emcmake cmake` 配置 `web/build-wasm`（WebGPU ON、单线程、关闭 Jolt、启用 Luau 编译器）；
2. 复用 `../moonlite-engine/build-studio-wasm/_deps` 的 Luau/Zstd/Opus/STB 源码缓存（若存在）；
3. 通过 CMake `LINK_DEPENDS` 把 `scripts/common` 与 `scripts/kits/action` 作为 `--embed-file` 嵌入 Wasm（修改 Luau 后自动重新嵌入并链接）；
4. 把 `moonlite_blade_echo.js/.wasm`、`index.html`、`blade_audio.js` 同步到 `web/action/dist/`。常用环境变量：`MOONLITE_ENGINE_DIR`（引擎源目录）、`MOONLITE_BLADE_BUILD_DIR`、`MOONLITE_BLADE_LTO=ON`（Release 体积优化，构建更慢）。

## 5. 自动冒烟（浏览器 + WebGPU）

```bash
(cd web/action/dist && python3 -m http.server 8792 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/action/smoke_probe.cjs
```

脚本会：

- 校验加载页→标题页就绪、无 console/page/network 错误；
- 点击「进入刃之神社」，验证生成式配乐 `AudioContext` 处于 `running` 状态；
- 模拟移动、连斩、闪避、旋风与暂停/静音按钮；
- 打开 `?autoplay=1` 跑完整 4 波 + Boss 并等待 `[selftest] PASS action`；
- 输出截图到 `web/action/screenshots/`（`title.png` / `gameplay.png` / `combat.png` / `boss.png` / `victory.png` 等）。最近一次本机实测（Chromium + NVIDIA Lovelace Vulkan WebGPU，1280×720）：`60 FPS`、`audio.state = running`、`autoPass = rank=S score=9343 kills=19 max_combo=26 hp=111 time=34.8s`、0 错误。

## 6. 扩展建议

- **新增敌人**：往 `ENEMY_DEFS` + `POOL_COUNTS` 加数据，必要时在 `update_enemy_visuals` 给 `extra` 增加造型件；
- **新增波次/技能**：修改 `WAVES` / `LIGHT_CHAIN` / `ULT_DEF` 即可重调手感；
- **视觉升级**：当前全部使用引擎单位立方体 + 程序化材质；可在 `build_world()` 接入自定义 Mesh、场景或 `set_hdr_background_callback` 天空；
- **音频**：`blade_audio.js` 的和弦/鼓组/音阶表可直接改曲风；Luau 侧仍通过 `moonlite.play_tone` 叠加空间命中音。
