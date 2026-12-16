# MoonLite Engine Starter Kits

[English](README.md) | 简体中文

按照 [`design/game-types.md`](../design/game-types.md) 中的游戏类型表，为 MoonLite Engine 制作的 **19 个纯 Luau gameplay starter-kit**。每个 kit 都是一个可直接运行、可读、可改的迷你游戏：玩法逻辑全部由 `scripts/kits/<kit>/` 下的纯 Luau 实现（入口 `main.luau`，可按需加同目录辅助模块如 `fx.luau` / `levels.luau`），不含任何玩法 C/C++ 代码；3D 画面全部由引擎的通用 `moonlite.*` 绑定程序化生成（单位立方体 + PBR 材质 + UI + 粒子/灯光/程序化音效），不依赖外部美术或音频资产。`web/<kit>/` 下的浏览器精修版只额外添加轻量 WASM 运行器与 HTML/WebAudio 外壳。

下方四个精修浏览器展示版（以及引擎本地化子系统）均支持**中英文即时切换**：用标题页右上角按钮、游戏内工具条语言按钮或 `L` 键即可切换；每个展示版在 `scripts/kits/<kit>/locales.luau` 维护中英文案，并用引擎 UI 字体渲染中文/英文画布文本。所有 kit 都提供：
- 清晰的核心玩法循环（Core Loop）与可交互操作；
- `--dev-flag autoplay=1` 无头自动通关（用于回归测试，输出 `[selftest] PASS <kit> ...`）；
- 3D 场景、HUD、受击/拾取反馈与程序化音效；
- 大量可扩展点（数据表驱动：波次、卡牌、房间、配方、敌人属性等）。

---

## 精修展示 · WebGPU / WebGL2 / WASM

已有四个 starter-kit 精修为完整浏览器展示版，各自收入 [`web/`](web/README.zh-CN.md) 下独立目录（含轻量运行器、HTML/WebAudio 外壳、WASM 构建脚本、已提交的 `dist/` 包、Playwright 冒烟与截图）；总览见 [Web 展示索引](web/README.zh-CN.md)（[English](web/README.md)）。

四个展示版均支持运行时**中英文即时切换**（标题页按钮、工具条语言按钮或 `L` 键）；URL 加 `?lang=zh-CN` 或 `?lang=en-US` 可指定启动语言。四个构建都优先使用 **WebGPU**，在 WebGPU 不可用时自动回退到 **WebGL2**（引擎 lite 渲染档）。

### BLADE ECHO · 刃影回响（Action starter-kit）

霓虹刃之神社动作场 —— 三段居合连斩、旋风重击、带无敌帧的闪避与「完美闪避」慢镜、回响槽满释放「回响风暴」、5 种敌人与双阶段 Boss「蚀月将军」；搭配 60 FPS 跟随镜头、冻帧/色散/冲击波后处理、程序化 WebAudio 配乐与音效，以及精致的 HTML 标题页/HUD 外框。成品 WASM 包：[`web/action/dist/`](web/action/dist/)；重建：`bash web/action/build_wasm.sh`；细节见 [`web/action/README.zh-CN.md`](web/action/README.zh-CN.md)（[English](web/action/README.md)）。

```bash
python3 -m http.server 8792 --directory web/action/dist
# 用支持 WebGPU 的浏览器打开 http://127.0.0.1:8792/index.html（任意支持 WebGL2 的浏览器也可）
```

### LANTERN SKYWAY · 灯月天阶（Platformer starter-kit）

暮色精准平台跳跃 —— 提灯狐影 Lumi 穿越三重手作浮空天阶：土狼时间、跳跃缓冲、二段跳、纸鸢滑翔、空中冲刺与**净化幽影**、花瓣弹台、移动渡台/升降台、灯笼存档点、24 枚星辉碎片、`S/A/B/C` 评级与月门终章；配 44 段插值渐变天空、弯月星环、按主题变化的塔影/灯树/水晶尖塔、60 FPS 镜头、Bloom/色散反馈与五声音阶生成式 WebAudio 配乐。成品 WASM 包：[`web/platformer/dist/`](web/platformer/dist/)；重建：`bash web/platformer/build_wasm.sh`；细节见 [`web/platformer/README.zh-CN.md`](web/platformer/README.zh-CN.md)（[English](web/platformer/README.md)）。

```bash
python3 -m http.server 8793 --directory web/platformer/dist
# 用支持 WebGPU 的浏览器打开 http://127.0.0.1:8793/index.html（任意支持 WebGL2 的浏览器也可）
```

### STARFORGE PROTOCOL · 星炉协议（FPS starter-kit）

环星熔炉平台上的第一人称波次射击 —— 指针锁定鼠标视角、脉冲步枪与散射炮双武器射线战斗、右键 **Focus 聚焦慢镜**、带无敌帧的冲刺、**Overdrive 过载爆发**、维修球掉落，以及四波递增敌人（Mote 浮游哨兵、Stalker 猎犬、Sentinel 重装哨兵）与双阶段 **WARDEN-OS 零号守卫**（环形弹幕、螺旋齐射、可被掩体遮挡的旋转扫射激光）；`S/A/B/C` 评级、可随波次换色的程序化熔炉场景、Bloom/色散/冲击波后处理与 112 BPM 生成式合成器配乐。成品 WASM 包：[`web/fps/dist/`](web/fps/dist/)；重建：`bash web/fps/build_wasm.sh`；细节见 [`web/fps/README.zh-CN.md`](web/fps/README.zh-CN.md)（[English](web/fps/README.md)）。

```bash
python3 -m http.server 8795 --directory web/fps/dist
# 用支持 WebGPU 的浏览器打开 http://127.0.0.1:8795/index.html（任意支持 WebGL2 的浏览器也可）
```

### EMBERDEEP · 烬渊（Roguelike starter-kit）

俯视角双摇杆肉鸽下潜 —— 每层重新生成 5×4 房间图（主路 + 宝库 / 休整 / 商店 / 精英侧室），封锁战斗房清空后开启三选一赐福祭坛，18 种可叠层赐福构成本轮 build，6 种敌人（第二层起加入精英与周期喷发的余烬喷口）拱卫 3 位双阶段首领，余烬槽满可释放「灾变」过载；死亡会重排地窟，而每通过一层留下的 Legacy 印记永久生效；配 `S/A/B/C` 评级、小地图、随层数降调的 D 弗里吉亚生成式配乐与中英双语 HTML 外壳。成品 WASM 包：[`web/roguelike/dist/`](web/roguelike/dist/)；重建：`bash web/roguelike/build_wasm.sh`；细节见 [`web/roguelike/README.zh-CN.md`](web/roguelike/README.zh-CN.md)（[English](web/roguelike/README.md)）。

```bash
python3 -m http.server 8796 --directory web/roguelike/dist
# 用支持 WebGPU 的浏览器打开 http://127.0.0.1:8796/index.html（任意支持 WebGL2 的浏览器也可）
```

## 1. 目录结构

```
starter-kits/
├── README.md                     # 英文说明（默认）
├── README.zh-CN.md               # 中文说明（本文件）
├── web/                          # 浏览器展示版：每个精修 kit 一个独立目录
│   ├── README.md / README.zh-CN.md   # Web 展示索引
│   ├── action/                   # BLADE ECHO（ACT）：运行器、外壳、音频、dist、截图、README
│   ├── platformer/               # LANTERN SKYWAY（Platformer）：运行器、外壳、音频、dist、截图、README
│   ├── fps/                      # STARFORGE PROTOCOL（FPS）：运行器、外壳、音 频、dist、截图、README
│   └── roguelike/                # EMBERDEEP（Roguelike）：运行器、外壳、音频、dist、截图、README
├── scripts/
│   ├── main.luau                 # 调度入口：--dev-flag kit=<name>
│   ├── common/                   # 19 个 kit 共用的迷你框架
│   │   ├── input.luau            # 统一输入语义层（按键位/指针/数字键/autoplay）
│   │   ├── mathx.luau            # clamp/lerp/damp/2D-3D 距离/朝向四元数/洗牌
│   │   ├── gfx.luau              # 立方体实体、延迟缩放、每帧批量 Transform 提交、灯光/粒子/相机
│   │   ├── ui.luau               # 即时模式 UI：面板/文字居中/进度条/按钮/自动换行/历史面板
│   │   ├── i18n.luau              # 引擎本地化封装（tr/format/toggle/暂停界面切换按钮）
│   │   └── test.luau             # 无头自测日志与 watchdog
│   └── kits/
│       ├── action/                   # ACT — BLADE ECHO（main.luau + fx.luau + locales.luau）
│       ├── platformer/               # Platformer — LANTERN SKYWAY（main.luau + fx.luau + levels.luau + locales.luau）
│       ├── fps/                      # FPS — STARFORGE PROTOCOL（main.luau + fx.luau + locales.luau）
│       ├── roguelike/                # Roguelike — EMBERDEEP（main.luau + data.luau + map.luau + fx.luau + locales.luau）
│       └── <其余 15 个单文件 kit>/   # tps fighting rpg arpg puzzle visual_novel rts tbs moba sim ccg metroidvania soulslike sandbox battle_royale
└── tools/
    ├── run_kit.sh                # 通过 moonlite_app_runner 启动单个 kit
    └── test_all.sh               # 无头自动跑完 19 个 kit 并校验 PASS
```

这个目录本身就是一个 `moonlite_app_runner` 项目：`scripts/` 是 Luau 模块根目录，`--entry` 默认 `main`，由 `scripts/main.luau` 根据 `--dev-flag kit=<name>` 载入对应 kit；也可以直接 `--entry kits/<name>/main`。

---

## 2. 快速开始

### 2.1 准备运行器

`starter-kits` 通过通用的 `moonlite_app_runner` 启动（仓库中位于 `../game-samples/app_runner`）。

```bash
# 在 moonlite-engine 工作区根目录下
cmake -S game-samples -B game-samples/build-native -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DMOONLITE_ENABLE_WEBGPU=OFF \
  -DMOONLITE_ENABLE_SDL3=OFF
cmake --build game-samples/build-native --target moonlite_app_runner -j
```

> 若要 **窗口交互游玩**，请使用带 SDL3（以及需要画面时的 WebGPU/wgpu 后端）的构建，并加 `--sdl`：
> ```bash
> cmake -S game-samples -B game-samples/build-sdl -G Ninja \
>   -DCMAKE_BUILD_TYPE=Release -DMOONLITE_ENABLE_SDL3=ON
> cmake --build game-samples/build-sdl --target moonlite_app_runner -j
> ./starter-kits/tools/run_kit.sh platformer --sdl
> ```
> 无窗口/无 GPU 环境（如 CI）可用 `--dev-flag autoplay=1 --frames N` 运行逻辑自测。

### 2.2 启动一个 kit

```bash
# 从 starter-kits 目录（默认查找 ../game-samples/build-native/moonlite_app_runner）
./tools/run_kit.sh fps --dev-flag autoplay=1 --frames 1200
./tools/run_kit.sh platformer --sdl        # 需要 SDL 构建的 runner
./tools/run_kit.sh fighting --sdl --frames 0

# 或直接调用 runner（可指定任意 runner 路径）
moonlite_app_runner starter-kits --dev-flag kit=ccg --dev-flag autoplay=1 --frames 1800

# 也可以直接以 kit 模块为入口
moonlite_app_runner starter-kits --entry kits/puzzle/main --dev-flag autoplay=1 --frames 1200
```

`MOONLITE_APP_RUNNER` 环境变量可以覆盖 `tools/*.sh` 默认的 runner 路径。

### 2.3 验证全部 starter-kit

```bash
./tools/test_all.sh
```

该脚本对 19 个 kit 依次执行 `moonlite_app_runner starter-kits --dev-flag kit=<kit> --dev-flag autoplay=1 --frames 9000`（可用 `MOONLITE_TEST_FRAMES` 覆盖帧数预算），检查每个 kit 的 `[selftest] PASS <kit>` 标记。当前结果：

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

（`fighting` / `ccg` / `soulslike` 等含 `math.random` 的 kit，耗时/血量可能略有浮动，但都能在 watchdog 时间内通关。）

---

## 3. 统一控制约定

Web 与 SDL3 宿主都把同一套按键映射到 `moonlite.input()`，所有 starter-kit 共用以下语义（见 `scripts/common/input.luau`）：

| 输入 | 引擎字段 / 位 | 语义常量 | 常见用途 |
| --- | --- | --- | --- |
| WASD / 方向键 | `move_x`, `move_y`（`W` 为 +Y） | — | 移动 / 光标 / 选择 |
| 鼠标位置 | `mouse_x`, `mouse_y`（归一化 [0,1]） | — | 点击选择、瞄准、按钮 |
| 鼠标移动 | `look_dx`, `look_dy`（需 `moonlite.set_mouse_capture(true)`） | — | FPS/TPS 视角旋转 |
| 左键 / Fire | `buttons/pressed` bit 0 | `input.PRIMARY` | 攻击、确认、点击、采集 |
| 右键 / Shockwave | bit 1 | `input.SECONDARY` | 重击、格挡、取消、攻击移动 |
| 空格 / Dash | bit 2 | `input.JUMP` | 跳跃、闪避、冲刺、结束回合 |
| F / Q / Shift / Flare | bit 3 | `input.ABILITY` | 技能、重击、空中冲刺 |
| E / SwitchWeapon | bit 4 | `input.INTERACT` | 交互、喝药、自动模式、进食 |
| Tab / F1 | bit 5 | `input.UI` | 打开 backlog / 重置 / 开关鼠标捕获 |
| B / Berserk | bit 6 | `input.ULT` | 终极技能（满能量/大招） |
| 数字键 1..6 | `state.viz`（0..5，当帧按下） | `input.number(inp)` | 菜单/卡牌/配方/选项 |

> 注意：`moonlite.input()` 每帧返回新的状态表；`pressed` 是边沿触发（按下当帧为真）。

---

## 4. 类型 → Starter-Kit 对照表

| game-types.md 类别 | Starter-kit | 目录 | 核心玩法循环 | 交互方式 |
| --- | --- | --- | --- | --- |
| 动作 ACT | **Blade Echo** | `action` | 读敌人前摇 → 3 段轻击连招/重击旋风/带无敌帧的闪避 → 清 3 波敌人，连击与风格分 | WASD 移动、鼠标朝向、LMB 轻击、RMB 重击、SPACE 闪避 |
| 平台跳跃 Platformer | **Lantern Skyway** | `platformer` | 三重暮色天阶：奔跑、二段跳、纸鸢滑翔、空中冲刺净化幽影、花瓣弹台、渡台/升降台、灯笼存档点、24 枚碎片、月门终章与 S/A/B/C 评级 | A/D，SPACE/W 二段跳（按住滑翔），SHIFT/F 冲刺，R 回灯 |
| 第一人称射击 FPS | **Starforge Protocol** | `fps` | 第一人称指针锁定视角、脉冲步枪/散射炮射线战斗、右键聚焦慢镜、冲刺无敌帧、过载爆发、四波敌人与双阶段 WARDEN-OS Boss、S/A/B/C 评级 | WASD、鼠标视角 + LMB 射击、RMB 聚焦、SPACE/SHIFT 冲刺、E 换弹、1/2 切枪、B 过载、TAB 暂停 |
| 第三人称射击 TPS | **Cover Shift** | `tps` | 越肩镜头、掩体减伤（E 进/出掩体）、探头点射、翻滚无敌帧、2 波炮塔无人机 | WASD、鼠标、LMB 射击、E 掩体、SPACE 翻滚、TAB 释放鼠标 |
| 格斗 FTG | **Rift Duel** | `fighting` | 帧数据（startup/active/recovery）、命中/被格挡/硬直/击退、超必杀槽、三局两胜对战 AI | A/D 移动、LMB 轻击、F 重击、按住 RMB 格挡、SPACE 冲刺、B 超杀 |
| 角色扮演 RPG | **Emberkeep Chronicle** | `rpg` | 开场二选一剧情分支 → 两场回合制队伍战（速度序回合队列、攻击/技能/防御/药水、升级） | 鼠标点击按钮或 1..4 选择指令；Space 确认剧情/继续 |
| 动作角色扮演 ARPG | **Hollow Vow** | `arpg` | 探索小地图 → 清营地 → 拾取带词缀的随机掉落（武器/护甲/移速）→ 升级变强 → 击败 Boss | WASD、LMB 斩击、F/Q 旋风斩、SPACE 闪避；掉落自动吸附 |
| 冒险解谜 AVG / Puzzle | **Prism Vault** | `puzzle` | 6×6 棋盘旋转 `/` 与 `\` 反射镜，让发射器光束射中棱镜；三间逐步进阶的关卡 | 鼠标点击镜面（相机射线→地面求交）或 WASD 光标 + E 旋转、TAB 重置 |
| 视觉小说 VN | **Last Signal** | `visual_novel` | 打字机文本、分支选项、标记持久化、历史 backlog、三种结局；场景配色随节点变化 | LMB/SPACE 推进、1/2 选项、TAB backlog、E 自动模式 |
| 即时战略 RTS | **Tidebound Command** | `rts` | 工人自动采矿回城 → 花水晶训练工人/陆战队（1/2）→ 选中单位右键攻击移动 → 推掉敌方核心；敌方持续刷劫掠者 | LMB 选中、SPACE 全选陆战队、RMB 攻击移动、1 工人、2 陆战队 |
| 回合制策略 TBS / 4X | **Iron Tactics** | `tbs` | 7×5 战棋：每单位每回合一次移动 + 一次攻击；掩体减伤、障碍阻挡；清光敌人 | LMB 选/移动/攻击、SPACE 结束回合、TAB 重开 |
| MOBA | **Aegis Lane** | `moba` | 单线推塔：兵线自动交战、补刀升级、Q/W/R 技能冷却与蓝耗、防御塔/核心、敌方英雄 AI 与重生 | WASD、LMB 普攻、F/Q Q 顺劈、E W 治疗、B R 新星 |
| 模拟经营 SIM | **Lunar Outpost** | `sim` | 5×5 地块生产链：太阳能供电 → 矿机采矿 → 水培产粮 → 制造机把矿+粮转为发射配额；有断电/缺料反馈 | 1..4 选建筑、LMB 在空地放置、RMB 取消 |
| 卡牌构筑 CCG / DBG | **Starlit Deck** | `ccg` | 每回合 3 能量抽 5 牌；看敌方意图决定攻/防/回复；击败敌人后三选一卡牌奖励加入卡组，两场战斗通关 | 1..5 或点击卡牌出牌、SPACE/按钮结束回合、1..3 选奖励 |
| 类银河恶魔城 Metroidvania | **Vesper Hollow** | `metroidvania` | 四个房间的箱庭：在 Atrium 攀爬平台取得 Aether Dash，解锁屏障，空中冲刺越过 Gallery 深渊，到达 Sanctum 祭坛；HUD 显示探索度/能力锁 | A/D、SPACE 跳跃、F/Q 空中冲刺 |
| 肉鸽 Roguelike / Roguelite | **Emberdeep 烬渊** | `roguelike` | 程序化三层晶窟（生成树房间图）：封锁战斗房、三选一可叠层赐福（18 种）、商店/休整/宝库/精英房、6 种敌人、3 位双阶段首领、冲刺无敌帧、灾变大招、永久 Legacy 印记 | WASD 移动、鼠标瞄准、左键射击、右键新星、空格冲刺、B 灾变、1..3 选赐福 |
| 魂类 Soulslike | **Ashen Vigil** | `soulslike` | 体力条管理：轻/重攻击耗体力、翻滚带无敌帧、3 瓶药、Boss 红圈/突进预警与二阶段加速；死亡回篝火重置 Boss | WASD、LMB 轻击、F/Q 重击、SPACE 翻滚、E 药瓶 |
| 沙盒生存 Sandbox / Survival | **Driftwood Atoll** | `sandbox` | 采集树/石/灌木（节点会重生）→ 制作石斧/篝火/庇护所 → 吃浆果维持饥饿、夜晚靠近火源防寒 → 撑过两夜 | WASD、LMB 采集、E 吃浆果、1 斧、2 篝火、3 庇护所 |
| 大逃杀 Battle Royale | **Last Beacon** | `battle_royale` | 7 个 AI 同场混战 + 不断缩小的能量圈；拾取武器/护甲/医疗箱强化，在圈外持续掉血；存活到最后 | WASD、LMB 自动瞄准最近敌人开火、SPACE 冲刺、走过补给箱自动拾取 |

---

## 5. 共享框架（`scripts/common/`）

### `input.luau`
- 语义按键位常量（`PRIMARY`/`SECONDARY`/`JUMP`/`ABILITY`/`INTERACT`/`UI`/`ULT`）。
- `poll()` 包装 `moonlite.input()`，`down/pressed/bit`、`axis_x/axis_y`、`number(inp)`、`pointer`、`autoplay()`、`flag()`。

### `mathx.luau`
- `clamp/lerp/damp/sign/approach`、2D/3D 长度与距离、`norm2/norm3`、`yaw_to`、`yaw_quat`、`circle_overlap`、缓动与 `shuffle`。

### `gfx.luau`
- `setup(opts)`：统一设置清屏色、主方向光、PostFX（曝光/Bloom/SSR/IBL）。
- `box(x,y,z,sx,sy,sz,r,g,b,opts)`：生成一个立方体实体（Transform + MeshRenderer + PBR RenderMaterial，可带灯/透明/自发光/初始 yaw）。
- **延迟缩放队列**：引擎的 `set_scale` 需要实体 Transform 已存在（命令队列下一帧才提交），`gfx.update()` 会在每帧开头重试 `pcall(moonlite.set_scale, ...)`，直到成功；所有 kit 都通过它避免首帧缩放丢失。
- `move / move_q / park / begin / commit`：每帧收集动态实体，写入 16 字节头 + 48 字节四元数包的 buffer，调用一次 `moonlite.commit_transforms`（与引擎自带 Luau 样例一致的零拷贝路径）。
- `set_color/set_emissive/set_alpha`、`light/emit/shock/tone`、`cam_topdown/cam_side/cam_behind`。

### `ui.luau`
- `begin(inp)` 读取 viewport 像素与归一化鼠标/点击边沿；`rect/panel/text/text_shadow/text_width/text_center/text_right/paragraph/wrap/bar/button/header/hint/center_panel`。
- 画布文字使用引擎 UI 字体：native 构建优先加载系统中文字体，WASM 构建加载内嵌的 Noto Sans CJK SC 多语言子集（`/moonlite/ui_font.ttf`）；`ui.text_width` 委托 `moonlite.measure_text`，按真实字体宽度正确居中中英文。四个展示版通过 `common/i18n.luau` + `locales.luau` 支持中英文即时切换，其余 15 个 kit 保持英文 HUD。

### `test.luau`
- `init(name)`、`log`、`pass/fail/check`、`watchdog(seconds)`。成功标记格式为 `[selftest] PASS <kit> <详情>`，供 `tools/test_all.sh` 汇总。

---

## 6. 引擎侧配套增强与修复在制作 starter-kit 过程中，针对实际玩法缺口对 `moonlite-engine` 做了以下增强（确保 FPS/TPS 等类型可以实现）：

1. **相对鼠标视角（鼠标捕获）**
   - 新增 `PlatformHost::set_mouse_capture(bool)` 虚接口；`HeadlessPlatformHost` 无操作。
   - Web 宿主 (`platform_host.cpp`)：`EM_JS` 中维护 `capture` 标志；开启时在 `#canvas` 上请求 Pointer Lock（无手势时回退为普通 mousemove），监听 `mousemove` 的 `movementX/Y`，按缩放累加到 `look_dx/look_dy`；关闭时退出 Pointer Lock 并恢复光标。
   - SDL3 宿主 (`sdl_platform_host.cpp`)：使用 `SDL_SetWindowRelativeMouseMode` + `SDL_GetRelativeMouseState` 填充 `look_dx/look_dy`。
   - 脚本绑定新增 `moonlite.set_mouse_capture(enabled: boolean)`（`luau_vm.hpp/.cpp`、`engine.cpp` ScriptBridge、API 注册表，自动进入 `generate_d_luau()` 的 `.d.luau` 类型声明）。
   - 使用方：`fps` / `tps` starter-kit（TAB 可切换捕获状态）。
2. **相机宽高比修复**
   - `MoonLiteEngine::tick` 的 PreRender 阶段现在根据宿主 viewport 更新 `camera_.aspect = width / height`。此前 `camera_.aspect` 固定为 16:9，非 16:9 窗口/画布会横向拉伸。
3. **关于延迟创建实体缩放的说明**
   - `moonlite.set_scale` 仍要求实体已有 Transform；starter-kit 共享层 `gfx.update()` 用 `pcall` 重试来处理 deferred Transform（无需改动 ECS 命令模型）。
4. **多语言本地化子系统 + WASM 中文字体**
   - 新增 `engine/localization`（`Localization`：BCP-47 规范化、语言注册表、按语言分组的字符串目录、基础语言/回退解析与修订号），接入 `MoonLiteEngine`（`EngineConfig::default_locale`，可用 `--dev-flag locale=<tag>` / `lang=<tag>` 覆盖）。
   - 新增 Luau 绑定：`moonlite.register_locale`、`moonlite.load_catalog`、`moonlite.set_locale`、`moonlite.get_locale`、`moonlite.locales`、`moonlite.tr`，以及按真实字体做 UTF-8/CJK 感知测量的 `moonlite.measure_text`（`ui.text_width` 已改用它）。
   - WASM 构建通过 `/moonlite/ui_font.ttf` 内置约 1.5MB 的 Noto Sans CJK SC Medium 子集（`engine/render/assets/ui_font.ttf`：ASCII + 完整 GB2312 汉字 + 各 kit 用字），缺字按需栅格化进 1024×1024 图集。Web 鼠标/触摸输入会忽略 `#canvas` 之外的事件，HTML 语言/暂停/静音等按钮不再误触游戏操作。
   - 四个展示版共享 `scripts/common/i18n.luau` + `kits/<kit>/locales.luau`，支持 `L` 键、标题页按钮、工具条按钮或 `?lang=` 即时切换，HTML 外壳与 Luau 画布 HUD 同步刷新。

---

## 7. 如何新增一个 Starter-Kit

1. 在 `scripts/kits/<name>/main.luau` 创建模块，返回 `{ on_init, on_update }`。
2. 引入 `common/gfx`、`common/input`、`common/ui`、`common/mathx`、`common/test`，在 `on_init()` 中：
   - `test.init("<name>")`，`state.autoplay = input.autoplay()`；
   - `gfx.setup({...})` 搭建氛围；
   - 用 `gfx.box(...)` 生成场景/实体；动态实体池化并在 `on_update` 中 `gfx.begin() ... gfx.move/park ... gfx.commit()`。
3. 在 `on_update(dt)` 中更新游戏逻辑、HUD（`ui.begin(inp)` 后绘制），调用 `test.watchdog(seconds)`。
4. 写一个 `state.autoplay` 自动通关路径，在完成时调用 `test.pass("...")`（或 `test.fail`）。
5. 将 kit 名称加入 `tools/test_all.sh` 的 `KITS` 数组和 `scripts/main.luau` 注释，运行 `./tools/test_all.sh` 验证。

---

## 8. 扩展方向建议

- **数据驱动**：`WAVES` / `CARDS` / `ROOMS` / `RECIPES` / `BUILD_ORDER` / `LOOT_TABLE` 等均集中在各 kit 顶部，先改数值再扩系统。
- **美术升级**：当前全部为程序化立方体 + 发光材质；可把 `gfx.box` 替换为自定义 mesh 或场景/预制体（`moonlite.load_scene` / `moonlite.instantiate_prefab`）。
- **UI / 本地化**：`ui.luau` 是可替换的即时模式层；可按精修展示版的写法（`scripts/common/i18n.luau` + `locales.luau` + `moonlite.load_catalog` / `moonlite.set_locale`）为其余 kit 加上即时中英文 HUD。
- **联机**：`relay_arena_luau`/引擎的 `moonlite.net_*` 绑定可与 `moba`、`battle_royale`、`fighting` 等结合做状态同步。
- **物理**：目前碰撞主要是 Luau 解析几何（AABB/圆/射线求交），适合 starter-kit 的可读性；需要真实刚体时可接入 `moonlite.add_rigidbody`、`poll_collisions`、`raycast_batch`。
