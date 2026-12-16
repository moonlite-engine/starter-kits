# STARFORGE PROTOCOL · 星炉协议

[English](README.md) | 简体中文

> First-Person Shooter（第一人称射击）starter-kit 的浏览器精修版：纯 Luau 第一人称射击 + 程序化环星熔炉场景 + WebGPU WASM 一键打包。

![Title](screenshots/title.png)
![Gameplay](screenshots/gameplay.png)
![Combat](screenshots/combat.png)
![Wave 2](screenshots/wave2.png)
![Wave 3](screenshots/wave3.png)
![Boss](screenshots/boss.png)
![Victory](screenshots/victory.png)

## 1. 成品位置

- **可直接游玩的 WASM 包**：`web/fps/dist/`
  - `index.html`：中英双语科幻标题页、四波任务简报、加载页、WebGPU 回退页、锁定鼠标提示，以及暂停/静音/语言/全屏工具条
  - `forge_audio.js`：零素材 Web Audio 生成式合成器/工业风配乐（112 BPM，D 小调；低音 + 底鼓/军鼓/踩镲 + 琶音 + Boss 强力和弦 + 反应堆低频）+ 脉冲步枪/散射炮/换弹/命中/击破/冲刺/聚焦/过载/Boss 技能等 SFX
  - `moonlite_starforge.js` / `moonlite_starforge.wasm`：内嵌 Luau 脚本（`scripts/common` + `scripts/kits/fps`）的 MoonLite WebGPU 运行时（约 2.9MB wasm（含内嵌约 1.5MB 中英文字体））
- **源码**：
  - `../../scripts/kits/fps/main.luau`：玩法状态机、第一人称相机与枪械 view-model、射线射击、敌人 AI、双阶段 Boss、波次、HUD、自动驾驶与 Web 钩子
  - `../../scripts/kits/fps/fx.luau`：池化特效（射线弹道、枪口/命中闪光、冲击/传送八角环），走共享批量 Transform 提交
  - `../../scripts/kits/fps/locales.luau`：zh-CN / en-US 文案表（武器、波次、横幅、HUD、暂停/结算面板），通过 `common/i18n.luau` 注册进引擎
  - `main.cpp` / `CMakeLists.txt`：浏览器运行器（导出 `forge_start` / `forge_restart` / `forge_toggle_pause` / `forge_toggle_mute` / `forge_set_locale` 给 HTML）
  - `index.html` / `forge_audio.js`：浏览器外壳与生成式音频
  - `build_wasm.sh`：一键 WASM 构建脚本
  - `smoke_probe.cjs`：Playwright + Chromium(WebGPU/Vulkan) 自动冒烟脚本（截图落在 `screenshots/`）

## 2. 直接游玩

```bash
# WebGPU 需要安全上下文；WebGL2 回退在 http://127.0.0.1 或 https 下均可
python3 -m http.server 8795 --directory web/fps/dist
# 浏览器打开 http://127.0.0.1:8795/index.html（任意支持 WebGL2 的浏览器也可）
```

- 优先使用 **WebGPU**（Chrome / Edge 113+；本地 Chromium 可用 `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan` 启动），WebGPU 不可用时自动回退到 **WebGL2**（引擎 lite 渲染档）。
- 两者都不可用时页面会显示友好提示（`#fatal`）。
- 点击 **DEPLOY TO THE FORGE** 后，再点击一次画面即可锁定鼠标指针（释放后再点一次重新锁定）；按 `Esc` 会释放指针并暂停游戏。
- 无头逻辑检查：`node web/fps/dist/moonlite_starforge.js`（运行内嵌 Luau autoplay 并输出 `[selftest] PASS fps ...`）。
- 自动演示/截图：在 URL 后加 `?autoplay=1`（`http://127.0.0.1:8795/index.html?autoplay=1`），自动驾驶会打完四波含 Boss。
- 语言切换：点击标题页右上角按钮、游戏内工具条的 **中文 / EN** 按钮或按 `L` 键即可即时切换简体中文 / English；选择会存入 `localStorage` 并通过 `forge_set_locale` 通知引擎，HTML 外壳、锁定提示与 Luau 画布 HUD（武器、波次、横幅、暂停/结算面板）同步刷新。URL 加 `?lang=zh-CN` 或 `?lang=en-US` 可指定启动语言。

## 3. 操作与玩法

| 操作 | 键位 |
| --- | --- |
| 移动 | `W` / `A` / `S` / `D` |
| 视角 / 射击 | 鼠标（指针锁定）/ `LMB`（按住连射） |
| 聚焦慢镜 | 按住 `RMB` —— 敌方 AI、弹幕、Boss 时间流速降至 36%，准星收拢，消耗 FOCUS 能量槽 |
| 冲刺闪避 | `Space` 或 `Shift` —— 短距无敌冲刺，冷却 0.82s |
| 换弹 | `E`（弹匣打空会自动换弹） |
| 切换武器 | `1` 脉冲步枪 / `2` 散射炮 |
| 过载爆发 | `B`（OVERDRIVE 槽满时）—— 8 秒内伤害 +50%、射速 1.72 倍、移速提升 |
| 暂停 / 静音 | `Tab` 或 `Esc` / `M` |
| 切换语言（中文 / EN） | `L`、标题页右上角或工具条 **中文 / EN** 按钮 |
| 结算后重开 | `R`、`Space` 或点击 |

核心机制：

- **脉冲步枪 PULSE RIFLE**：32 发全自动射线步枪（单发 15 伤害、0.095s 间隔），青色弹道与较小散布。
- **散射炮 SCATTER CANNON**：6 发 9 弹丸霰弹（每弹丸 11 伤害、大扩散），近距对付猎犬/重装哨兵，橙色弹道。
- **聚焦慢镜 FOCUS**：每秒消耗 34、恢复 15；开启时准星四角出现青色括号并叠加色散，而玩家射速与移动不减速，形成“子弹时间”。
- **冲刺与过载**：冲刺有无敌帧和冲刺光环；命中/击杀为 OVERDRIVE 充能，满槽触发横幅与金色边框。
- **维修球**：敌人被击破有概率掉落绿色修复球（拾取 +18 生命，血量低时概率更高）；每清一波也会回复 +18。
- **四波敌人**：`WAVE 01 // MOTES`（4 浮游哨兵）、`WAVE 02 // PACK HUNTERS`（3 浮游哨兵 + 2 猎犬）、`WAVE 03 // SENTINEL`（重装哨兵 + 2 猎犬 + 2 浮游哨兵）、`WAVE 04 // WARDEN-OS`（Boss 与召唤物）。
- **敌人设计**：
  - **Mote 浮游哨兵**：带旋转翼环的浮空核心，保持中距环绕；蓄力后发射慢速品红能量弹。
  - **Stalker 猎犬**：贴地追击，蓄力后扑击；可用冲刺穿过或用散射炮迎脸轰击。
  - **Sentinel 重装哨兵**：重型步战单位，发射三连扇形橙色弹幕；半血后加速。
  - **WARDEN-OS 零号守卫**：双阶段悬浮核心 Boss：环形弹幕、瞄准三连、召唤增援；50% 血量进入 `PHASE II` 展开装甲，增加螺旋弹幕与可被掩体柱遮挡的旋转扫射激光。
- **评级**：由得分、命中率奖励、时间奖励与受击奖励综合计算 `S / A / B / C`，结算卡展示用时、击杀、命中率、最高连杀、承受伤害与总分。
- **程序化环星熔炉**：八角掩体柱与顶部波次灯、四座熔炉角塔、发光护栏与能量条、带旋转辐条的反应堆地面徽记、分层带环气态巨行星、星空与远处飞行塔，搭配 Bloom/色散/冲击波后处理以及随波次切换的强调色（青 → 琥珀 → 品红 → 血红）。
- **生成式音频**：`forge_audio.js` 实时合成 112 BPM D 小调配乐，按 title/combat/boss/victory 切换强度与配器，并解析 Luau 的 `[sfx]` 日志播放全部音效。

## 4. 构建 WASM

```bash
# 需要 Emscripten SDK 与 emdawnwebgpu（与 game-samples 的 WASM 构建相同环境）
bash web/fps/build_wasm.sh
```

脚本会：

1. 用 `emcmake cmake` 配置 `web/fps/build-wasm`（WebGPU ON、单线程、关闭 Jolt、启用 Luau 编译器），并在目录迁移后自动清理过期缓存；
2. 复用 `../moonlite-engine/build-studio-wasm/_deps` 的 Luau/Zstd/Opus/STB 源码缓存（若存在）；
3. 通过 `--embed-file` 把 `scripts/common` 与 `scripts/kits/fps` 嵌入 wasm，并用 CMake stamp + `LINK_DEPENDS` 跟踪脚本变化（修改 Luau 后自动重新嵌入并链接）；
4. 把 `moonlite_starforge.js/.wasm`、`index.html`、`forge_audio.js` 同步到 `web/fps/dist/`。

常用环境变量：`MOONLITE_ENGINE_DIR`（引擎源目录）、`MOONLITE_FORGE_BUILD_DIR`、`MOONLITE_FORGE_LTO=ON`（Release 体积优化，构建更慢）。`main.cpp` 把 Luau 单次调用 CPU 预算设为 12ms，确保 WASM 下首次构建程序化场景不会触发 deadline。

## 5. 自动冒烟（浏览器 + WebGPU）

```bash
(cd web/fps/dist && python3 -m http.server 8795 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/fps/smoke_probe.cjs
```

脚本会：

- 校验加载页→标题页就绪、无 console/page/网络错误；
- 点击 **DEPLOY TO THE FORGE**，确认生成式 `AudioContext` 处于 `running`，并模拟步枪连射、切散射炮、冲刺、换弹与按住聚焦；
- 通过工具条按钮验证暂停/恢复与静音；
- 在交互页测量 rAF 帧率；
- 打开 `?autoplay=1` 截取第 1/2/3 波、Boss 战与通关卡片，并等待 `[selftest] PASS fps`；
- 输出截图到 `web/fps/screenshots/`（`title.png` / `gameplay.png` / `combat.png` / `scatter.png` / `focus.png` / `pause.png` / `wave1.png` / `wave2.png` / `wave3.png` / `boss.png` / `victory.png`）。最近一次本机实测（Chromium + NVIDIA Lovelace Vulkan WebGPU，1280×720）：`60 FPS`、`audio.state = running`、`autoPass = rank=S score=5643 kills=15 acc=72% time=23.9s dmg=0`、0 错误。

## 6. 扩展建议

- **数值调参**：数值表都在 `main.luau` 顶部 —— `WEAPON_DEFS`、`ENEMY_DEFS`、`WAVES`、`BOSS_HP` 以及移动/冲刺/聚焦/过载常量。
- **新增武器**：在 `WEAPON_DEFS` 增加一项（间隔/弹匣/弹丸数/伤害/扩散/颜色），并在 `init_weapons()` 添加 view-model 部件；HUD 与切枪逻辑会自动接入。
- **新增敌人或 Boss 招式**：在 `init_enemy_pools()` 添加池子并写一个 `update_*` 函数；Boss 招式是 `update_boss()` 里的 `b.state` 分支。
- **视觉升级**：可在 `build_world()` 替换单位立方体为自定义 Mesh 或调整场景配色；波次换色由 `ACCENT_SPEC` 与 `update_scene_anim()` 控制。
- **音频**：`forge_audio.js` 的和弦进行与 `sfx()` 分支可直接改造曲风；Luau 侧通过 `[sfx]` 日志事件驱动，由外壳解析播放。
- **操控**：指针锁定视角由 `moonlite.set_mouse_capture` + `inp.look_dx/look_dy` 驱动；同一套输入绑定让 `autopilot_controls` 与手动操作解耦。
