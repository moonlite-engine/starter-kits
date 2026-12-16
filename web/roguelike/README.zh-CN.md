# EMBERDEEP · 烬渊

[English](README.md) | 简体中文

> 肉鸽（Roguelike）starter-kit 的浏览器精修版：纯 Luau 实现的俯视角双摇杆下潜，程序化生成的晶窟地牢，以及一条命令完成的 WebGPU 优先 / WebGL2 自动回退 WASM 打包。

![标题](screenshots/title.png)
![起点房间](screenshots/start-room.png)
![战斗](screenshots/auto-combat-1.png)
![第二层](screenshots/auto-combat-2.png)
![首领](screenshots/auto-boss-3.png)
![结算](screenshots/auto-result.png)

## 1. 交付内容

- **可直接游玩的 WASM 包**：`web/roguelike/dist/`
  - `index.html`：中英双语余烬/晶窟主题标题页、三层下潜简报、加载页、WebGPU/WebGL2 回退页，以及游戏内暂停 / 静音 / 语言 / 全屏工具栏（无需指针锁定——鼠标在地面平面上瞄准）
  - `ember_audio.js`：零素材 Web Audio 生成式配乐（100 BPM，D 弗里吉亚 `Dm - Bb - Eb - A`，心跳式底鼓、水晶钟琶音、首领重音、呼吸感低频铺底，并随层数降调）以及射击、暴击、命中、击杀、冲刺、新星、灾变、受伤、护盾、赐福、金币、治疗、开门、下潜、首领招式等音效
  - `moonlite_emberdeep.js` / `moonlite_emberdeep.wasm`：内嵌 Luau 脚本（`scripts/common` + `scripts/kits/roguelike`）的 MoonLite 运行时（WebGPU 优先，自动回退 WebGL2），wasm 约 3.0 MB（含内嵌 CJK UI 字体）；当前后端通过 `window.__emberBackend`（`webgpu` / `webgl2`）暴露给外壳
- **源码文件**：
  - `../../scripts/kits/roguelike/main.luau`：玩法状态机、俯视相机、玩家/冲刺/新星/灾变、敌人 AI、三位首领、房间流程、赐福、商店、HUD、小地图、autopilot 与 web 钩子
  - `../../scripts/kits/roguelike/data.luau`：纯数据表——18 种赐福、6 种敌人、3 位首领、3 套层主题、房间类型、波次配方、柱阵图案
  - `../../scripts/kits/roguelike/map.luau`：程序化层生成（5×4 网格、生成树门、主路 + 侧室）
  - `../../scripts/kits/roguelike/fx.luau`：池化特效（预警圈/预警线、环形冲击、电弧、残影、伤害飘字），走共享的批量 transform 提交
  - `../../scripts/kits/roguelike/locales.luau`：通过 `common/i18n.luau` 注册的 zh-CN / en-US 字符串目录
  - `main.cpp` / `CMakeLists.txt`：浏览器运行器（向 HTML 外壳导出 `ember_start` / `ember_restart` / `ember_toggle_pause` / `ember_toggle_mute` / `ember_set_locale`）
  - `index.html` / `ember_audio.js`：浏览器外壳与生成式音频
  - `build_wasm.sh`：一条命令的 WASM 构建脚本
  - `smoke_probe.cjs`：Playwright + Chromium（WebGPU/Vulkan + WebGL2 回退）冒烟测试，截图保存到 `screenshots/`

## 2. 如何游玩

```bash
# 推荐使用安全上下文（http://127.0.0.1 或 https）
python3 -m http.server 8796 --directory web/roguelike/dist
# 用支持 WebGPU 的浏览器打开 http://127.0.0.1:8796/index.html（任意支持 WebGL2 的浏览器也可）
```

- 优先使用 **WebGPU**（Chrome / Edge 113+；本地 Chromium 可加 `--enable-unsafe-webgpu --ignore-gpu-blocklist --enable-features=Vulkan`），当 WebGPU 不可用（缺少 `navigator.gpu`、无适配器/设备）时自动回退到 **WebGL2**。WebGL2 档走引擎的 lite 光照管线（画质降级，玩法一致）。
- 两者都不可用时页面会显示友好的回退页（`#fatal`）。
- 点击 **开始下潜** 即可；光标保持自由，在地面平面上瞄准（不需要指针锁定）。
- 无头逻辑自检：`node web/roguelike/dist/moonlite_emberdeep.js`（以固定步长跑 9000 帧内嵌 Luau autoplay，并打印 `[selftest] PASS roguelike ...`）。
- 自动演示 / 截图：追加 `?autoplay=1`（`http://127.0.0.1:8796/index.html?autoplay=1`）——autopilot 会打通三层含首领（约 115 秒游戏时间）。
- 语言：通过标题页右上角语言按钮、游戏内工具栏 **中文 / EN** 按钮或 `L` 键切换简体中文 / English。选择会保存到 `localStorage` 并通过 `ember_set_locale` 传给引擎，HTML 外壳与 Luau 画布 HUD（赐福、横幅、商店、暂停/结算卡片）即时切换。启动时可用 `?lang=zh-CN` 或 `?lang=en-US` 指定。

## 3. 操作与玩法

| 动作 | 输入 |
| --- | --- |
| 移动 | `W` / `A` / `S` / `D` |
| 瞄准 / 射击 | 鼠标（地面平面瞄准）/ `LMB`（按住连发） |
| 新星 | `RMB`（或 `F` / `Q`）——范围爆发，5 秒冷却 |
| 冲刺（无敌帧） | `Space`——无敌位移，0.85 秒冷却 |
| 灾变 | 余烬槽满时按 `B`——5 秒过载 + 全场冲击波 |
| 暂停 / 静音 | `Tab` 或 `Esc` / `M` |
| 切换语言（中文 / EN） | `L`、标题页语言按钮或右上角 **中文 / EN** 按钮 |
| 选择赐福 / 购买 | 点击卡片或按 `1` / `2` / `3`；`E` 离开商店 |
| 结算后重开 | `R`、`Space` 或点击 |

核心机制：

- **程序化下潜**：每一层都会重新生成 5×4 房间图——主路 `起点 → 战斗 → 战斗 → 首领`，外加侧室（宝库 / 休整 / 商店 / 精英）。门按生成树建立，首领必定要走一段真正的路程。
- **房间循环**：进入战斗房即封锁闸门，刷出 1–3 波敌人（带预警出生法阵），清空后出现奖励祭坛，触碰即可 **三选一赐福**。
- **18 种可叠层赐福**（普通 / 稀有 / 史诗）：棱镜分裂、贯穿晶核、折光、电弧导管、灼痕、霜晶透镜、环绕灵刃、冲刺新星、爆裂残躯、灰烬渴求、琉璃之刃、疾风步、双重新星、锋锐（暴击）、镀金透镜（金币 + 吸附）、神盾晶格（护盾）、燃核（射速）、深渊之力。
- **敌人**：烬螨（成群）、晶吐者（远程弹）、熔角冲锋者（预警线冲刺）、爆燃体（引信 + 爆炸）、典狱重卫（重砸）、虚影（闪现 + 扇形弹）——第二层起出现精英变体，并加入周期性喷发的 **余烬喷口**。
- **三位首领，各两阶段**：熔炉典狱官（砸地 / 冲锋 / 环弹 / 召唤）、霜冠主母（螺旋 / 枪列 / 闪现 / 召唤）、空冕君王（光束 / 新星 / 冲锋 / 环弹 / 召唤）。半血暴露核心并加速出招。
- **余烬与灾变**：命中与击杀积累余烬槽，释放后进入过载（射速提升、开场无敌）并清空全场弹幕。
- **经济与续航**：击杀掉落金币；商店出售治疗 / 最大生命 / 随机赐福；休整灯可回血；首领房在出现下潜法阵前必定给一个稀有或史诗赐福。
- **Legacy**：每通过一层留下永久印记（+4% 伤害、+3 生命），带入下一轮——死亡即结束本轮并重排地窟。
- **评级**：到达层数、房间数、击杀、用时、金币与赐福数量共同决定结算卡片的 `S / A / B / C`。
- **生成式音频**：`ember_audio.js` 合成原创 D 弗里吉亚配乐，随 标题 / 平静 / 战斗 / 首领 / 胜利 切换相位，越深越低沉，并把所有 Luau `[sfx]` 事件路由到 WebAudio。

## 4. 构建 WASM

```bash
# 需要 Emscripten SDK + emdawnwebgpu（与 game-samples 的 WASM 构建环境一致）
bash web/roguelike/build_wasm.sh
```

脚本流程：

1. 用 `emcmake cmake` 配置到 `web/roguelike/build-wasm`（WebGPU ON、WebGL2 回退 ON、单线程、Jolt OFF、Luau 编译器 ON），并自动清理过期缓存；
2. 存在时复用 `../moonlite-engine/build-studio-wasm/_deps` 中的 LUAU/ZSTD/OPUS/STB 源码；
3. 通过 `--embed-file` 把 `scripts/common` + `scripts/kits/roguelike` 内嵌进 wasm，并用 CMake stamp + `LINK_DEPENDS` 跟踪，改 Luau 会自动重新暂存与链接；
4. 把 `moonlite_emberdeep.js/.wasm`、`index.html` 与 `ember_audio.js` 复制到 `web/roguelike/dist/`。

环境变量：`MOONLITE_ENGINE_DIR`、`MOONLITE_EMBER_BUILD_DIR`、`MOONLITE_EMBER_LTO=ON`（体积优化，构建更慢）。`main.cpp` 将 Luau 单次调用 CPU 预算设为 24 ms，保证池化场景构建与房间重建在 WASM 上不超预算。

## 5. 自动化冒烟测试（浏览器 + WebGPU + WebGL2）

```bash
(cd web/roguelike/dist && python3 -m http.server 8796 &)
PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/roguelike/smoke_probe.cjs
# 用 EMBER_FULL_RUN=0 跳过约 3 分钟的完整下潜
# 用 EMBER_WEBGL2=0 跳过 WebGL2 回退验证
```

探针会：

- 校验加载 → 标题就绪、零 console / page / network 错误，且 `window.__emberBackend === 'webgpu'`；
- 点击 **开始下潜**，确认生成式 `AudioContext` 为 `running`，并执行移动、射击、新星与冲刺；
- 通过工具栏按钮测试暂停/继续、语言切换与静音；
- 在交互页面上测量 rAF 帧率；
- 开启 **WebGL2 回退会话**（隐藏 `navigator.gpu`），断言 `window.__emberBackend === 'webgl2'`，完成标题 → 开始 → 音频运行且无错误，并截取 `webgl2-title.png` / `webgl2-combat.png`；
- 打开 `?autoplay=1`，截取第一层战斗、第一层首领、第二层战斗、第三层首领与结算卡片，并等待 `[selftest] PASS roguelike`；
- 截图保存到 `web/roguelike/screenshots/`。最近一次本地运行（Chromium + Vulkan WebGPU，并跑过 WebGL2 回退会话，1280×720）：`backend = webgpu`、`60 FPS`、`audio.state = running`、`autoPass = depth=3/3 rooms=9 kills=57 boons=9 gold=161 time=115.4s rank=S`；WebGL2 会话 `backend = webgl2`，标题/开始/战斗正常，`gl2Errors = []`，0 错误。

## 6. 扩展方向

- **数值调优**：所有数值都在 `data.luau`（赐福表、敌人属性、首领血量/招式、波次配方、主题），玩家常量在 `main.luau` 顶部。
- **新增赐福**：在 `D.BOONS` 加一条（id / rarity / max / color / icon），补一行 `recompute_stats()` 与两条语言字符串，选择界面与商店会自动识别。
- **新增敌人或首领招式**：在 `D.ENEMIES` 加条目并在 `D.ENEMY_POOL` 配池大小，写一个 `ai_<kind>` 函数与一个 `pat_<name>` 首领招式。
- **新增层**：追加一套 `D.THEMES` 配色，调高 `D.DEPTH_COUNT`，并在 `D.BOSSES` 加一位首领。
- **地图形态**：`map.luau` 负责建图，可改网格尺寸、侧室权重或开门规则而不动玩法代码。
- **音频**：修改 `ember_audio.js` 的和弦/进行表与 `sfx()` 分支；Luau 通过 `[sfx]` 日志事件通知外壳。
- **操作**：俯视瞄准是相机射线与地面的求交（`screen_to_ground`）；autopilot 在 `autopilot()` 中独立实现。
