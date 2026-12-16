# LANTERN SKYWAY · 灯月天阶

[English](README.md) | 简体中文

> Platformer（平台跳跃）starter-kit 的浏览器精修版：纯 Luau 精准平台跳跃 + 程序化暮色 3D 箱庭场景 + WebGPU WASM 一键打包。

![Title](screenshots/title.png)
![Stage 1](screenshots/stage1.png)
![Glide](screenshots/glide.png)
![Stage 2](screenshots/stage2.png)
![Stage 3](screenshots/stage3.png)
![Moon Gate](screenshots/goal.png)
![Stage Clear](screenshots/clear.png)
![Victory](screenshots/victory.png)

## 1. 成品位置

- **可直接游玩的 WASM 包**：`web/platformer/dist/`
  - `index.html`：中英双语纸灯动画标题页、三重天阶路线简报、加载页、WebGPU 回退页，以及暂停/静音/语言/全屏工具条
  - `sky_audio.js`：零素材 Web Audio 生成式配乐（84 BPM 五声音阶铺底、古筝风拨弦、竹笛应答、框鼓、风声与灯笼风铃）+ 跳跃/二段跳/冲刺/弹跳花台/碎片/存档点/净化幽影/受伤/重生/过关/通关 SFX
  - `moonlite_lantern_skyway.js` / `moonlite_lantern_skyway.wasm`：内嵌 Luau 脚本（`scripts/common` + `scripts/kits/platformer`）的 MoonLite WebGPU 运行时（约 2.9MB wasm（含内嵌约 1.5MB 中英文字体））
- **源码**：
  - `../../scripts/kits/platformer/main.luau`：移动/物理、镜头、渲染、HUD、结算、自动驾驶与 Web 钩子
  - `../../scripts/kits/platformer/locales.luau`：zh-CN / en-US 文案表（HUD、关卡标题、暂停/过关/通关面板），通过 `common/i18n.luau` 注册进引擎
  - `../../scripts/kits/platformer/fx.luau`：池化侧视 VFX（火花、扩散环、冲刺残影、飘字）
  - `../../scripts/kits/platformer/levels.luau`：三关全部数据（平台、移动台、弹跳花台、尖刺、星辉碎片、幽影、灯笼存档点、月门、主题配色）
  - `main.cpp` / `CMakeLists.txt`：浏览器运行器（导出 `sky_start` / `sky_restart` / `sky_toggle_pause` / `sky_toggle_mute` / `sky_set_locale` 给 HTML）
  - `index.html` / `sky_audio.js`：浏览器外壳与生成式音频
  - `build_wasm.sh`：WASM 构建脚本
  - `smoke_probe.cjs`：Playwright + Chromium(WebGPU/Vulkan) 自动冒烟脚本（截图落在 `screenshots/`）

## 2. 直接游玩

```bash
# WebGPU 需要安全上下文；WebGL2 回退在 http://127.0.0.1 或 https 下均可
python3 -m http.server 8793 --directory web/platformer/dist
# 浏览器打开 http://127.0.0.1:8793/index.html（任意支持 WebGL2 的浏览器也可）
```

- 优先使用 **WebGPU**（Chrome / Edge 113+；本地 Chromium 可用 `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan` 启动），WebGPU 不可用时自动回退到 **WebGL2**（引擎 lite 渲染档）。
- 两者都不可用时页面会显示友好提示（`#fatal`）。
- 想在无头环境直接验证逻辑：`node web/platformer/dist/moonlite_lantern_skyway.js`（会运行内嵌 Luau autoplay，输出 `[selftest] PASS platformer ...`）。
- 调试/自动演示：在 URL 后加 `?autoplay=1`（如 `http://127.0.0.1:8793/index.html?autoplay=1`），游戏会自动通关三关并用于截图/冒烟。
- 语言切换：点击标题页右上角按钮、游戏内工具条的 **中文 / EN** 按钮或按 `L` 键即可即时切换简体中文 / English；选择会存入 `localStorage` 并通过 `sky_set_locale` 通知引擎，HTML 外壳与 Luau 画布 HUD（关卡标题、飘字、暂停/过关/通关面板）同步刷新。URL 加 `?lang=zh-CN` 或 `?lang=en-US` 可指定启动语言。

## 3. 操作与玩法

| 操作 | 键位 |
| --- | --- |
| 移动 | `A` / `D` 或 `←` / `→` |
| 跳跃 / 二段跳 | `Space`、`W` 或 `↑`（含土狼时间 + 跳跃缓冲；按住跳得更高；空中再按二段跳） |
| 纸鸢滑翔 | 二段跳后下落时按住跳跃 |
| 冲刺 | `Shift`、`F`、`Q` 或鼠标左/右键（有无敌帧、空中可用一次并在落地刷新、可净化幽影） |
| 回到最近灯笼 | `R` |
| 暂停 / 静音 / 全屏 | `Esc` 或 `P` / `M` / 右上角按钮 |
| 切换语言（中文 / EN） | `L`、标题页右上角或工具条 **中文 / EN** 按钮 |
| 过关/通关确认 | `Space` 或点击 |

核心机制：

- **提灯狐影 Lumi**：完整跑步循环、土狼时间（0.11s）、跳跃缓冲（0.13s）、可变跳跃高度、落地压缩/起跳拉伸、飘动围巾、发光提灯点光源，以及滑翔时展开的纸鸢。
- **三重手作天阶**：暮色长堤（夕照塔影与灯笼渡台）、灯林树冠（青玉庭院、灯树与金色花瓣弹跳台）、坠月尖塔（高处水晶尖塔、升降台与屋顶月门）。
- **空中冲刺与净化幽影**：冲刺短暂无敌并留下残影；冲刺穿过暗影幽影可将其净化，获得 `+250` 与短暂慢镜。
- **弹跳花台、渡台与升降台**：踩上金色花瓣弹台会高高弹起并刷新二段跳/空中冲刺；横向渡台与纵向升降台会带着角色移动。
- **24 枚星辉碎片**：每关 8 枚金边青芯菱形；集齐 8 枚触发 `SKY SIGIL` 奖励（`+800`）。
- **灯笼存档点**：碰到灯柱即点亮、回复并 `+100`，更新重生点并奏出温暖和弦；顶部进度轨会显示已点亮灯笼、玩家位置与月门。
- **三颗灯火之心、无 Game Over**：尖刺与幽影扣一颗心并击退；坠入云海或三心耗尽回到最近点亮的灯笼；失误只计入评分用时/跌落数。
- **评级**：根据用时、碎片、跌落与净化数计算每关 `S / A / B / C` 评级，以及最终 `SKYWAY LEGEND` / `LANTERN MASTER` 评级。
- **程序化暮色画面**：44 段插值天空渐变、带旋转星环的弯月、按关卡风格分层的远山/塔影/灯树/水晶尖塔、浮岛、流云、带盖天灯、花瓣与萤火、发光平台边缘、旋转月门传送环、Bloom/色散/冲击波后处理与镜头前瞻/震屏。

## 4. 构建 WASM

```bash
# 需要 Emscripten SDK 与 emdawnwebgpu（与 game-samples 的 WASM 构建相同环境）
bash web/platformer/build_wasm.sh
```

脚本会：

1. 用 `emcmake cmake` 配置 `web/platformer/build-wasm`（WebGPU ON、单线程、关闭 Jolt、启用 Luau 编译器），并在目录迁移后自动清理过期缓存；
2. 复用 `../moonlite-engine/build-studio-wasm/_deps` 的 Luau/Zstd/Opus/STB 源码缓存（若存在）；
3. 通过 CMake `LINK_DEPENDS` 把 `scripts/common` 与 `scripts/kits/platformer` 作为 `--embed-file` 嵌入 Wasm（修改 Luau 后自动重新嵌入并链接）；
4. 把 `moonlite_lantern_skyway.js/.wasm`、`index.html`、`sky_audio.js` 同步到 `web/platformer/dist/`。常用环境变量：`MOONLITE_ENGINE_DIR`（引擎源目录）、`MOONLITE_SKY_BUILD_DIR`、`MOONLITE_SKY_LTO=ON`（Release 体积优化，构建更慢）。`main.cpp` 把 Luau 单次调用 CPU 预算设为 12ms，确保 WASM 下切换关卡时一次性构建约 800 个程序化实体不会触发 deadline。

## 5. 自动冒烟（浏览器 + WebGPU）

```bash
(cd web/platformer/dist && python3 -m http.server 8793 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/platformer/smoke_probe.cjs
```

脚本会：

- 校验加载页→标题页就绪、无 console/page/network 错误；
- 点击「BEGIN THE ASCENT」，验证生成式配乐 `AudioContext` 处于 `running` 状态；
- 模拟奔跑、二段跳、纸鸢滑翔、冲刺、暂停/恢复与静音；
- 在交互页测量 rAF 帧率；
- 打开 `?autoplay=1` 跑完三关，截取月门、过关卡片与通关画面，并等待 `[selftest] PASS platformer`；
- 输出截图到 `web/platformer/screenshots/`（`title.png` / `stage1.png` / `glide.png` / `stage2.png` / `stage3.png` / `goal.png` / `clear.png` / `victory.png` / `pause.png` 等）。最近一次本机实测（Chromium + NVIDIA Lovelace Vulkan WebGPU，1280×720）：`60 FPS`、`audio.state = running`、`autoPass = rank=A score=4200 shards=19/24 time=30.5s deaths=0`、0 错误。

## 6. 扩展建议

- **新增关卡/改版**：在 `levels.luau` 里追加一关数据（平台、移动台、尖刺、弹台、碎片、幽影、存档点、月门、主题、月亮）并增加 `L.stages` 条目即可，无需改引擎。
- **新增机关/收集物**：幽影巡逻在 `update_wisp_kinematics` / `update_interactions`；新特效可直接复用池化的 `fx` 辅助函数。
- **视觉升级**：可用 `moonlite.create_mesh` 替换单位立方体，或在 `build_midground` 添加新的主题装饰风格；天空渐变由 14 个 `theme.sky` 色标插值生成。
- **音频**：`sky_audio.js` 的和弦、拨弦型与笛句表可直接改曲风；Luau 侧通过 `[sfx]` 日志事件驱动，由外壳解析播放。
- **手感调参**：跳跃、二段跳、滑翔下落速度、冲刺时长/冷却等常量在 `main.luau` 顶部；自动驾驶逻辑独立在 `autopilot_controls`。
