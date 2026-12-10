# 《六界问道》 v0.5.0 骨骼动画与超大自由六界版

> 三渲二 · **Blender 21 骨骼真实蒙皮与 21 组烘焙动画** · **1200m × 1200m 超大七大独立异域地貌（面积 3.4 倍扩容）** · **界内自由御剑飞行 / 任意 NPC 切磋赠礼劫杀 / 随身炼丹** · **六界破界结界与多途径跨界限制** · 凡人开局非线性奇遇 · 心法主动运功 · 七品阶功法宝器 · 国风玄玉描金 UI

## 📱 安卓手机直接安装游玩（无需 Godot）

- **原生安卓 APK（已签名，推荐直接安装）**：[点击下载 `liujie-wendao-v0.5.0-android.apk`](https://github.com/DOUQIFENG/liujie-wendao/raw/gh-pages/liujie-wendao-v0.5.0-android.apk)（备用：[`douqifeng.github.io`](https://douqifeng.github.io/liujie-wendao/liujie-wendao-v0.5.0-android.apk)）
- 安装后即开即玩，内置完整国风移动端横屏触控（罗盘摇杆 + 右屏滑屏视角 + 攻/闪/挡/跳/锁 + 直点功法卡 + 快捷「运功 / **御飞** / 藏经 / 丹药 / 云海 / 菜单」+ 界内御剑自动弹出「升 / 降」钮），原生流畅光影与离线闭关存档。

## v0.5.0 核心重磅升级一览

| 模块 | 内容 |
| --- | --- |
| **真实 21 骨骼绑定与 21 组平滑蒙皮动画** | 在 Blender 5.2 中为正/魔双主角重构 **21 骨骼人形骨架**（`Root/Hips/Spine/Chest/Neck/Head` + 双肩/大臂/小臂/手掌 + 双大腿/小腿/双脚 + 衣摆骨），平滑权重蒙皮并烘焙 **21 组完整动作**（待机、疾跑、跳跃/下落、三段轻击连招、收势、格挡/弹反、闪避、剑气斩、御剑突刺、万剑归宗、盘坐运功、**踏剑御飞**、受击、倒地、胜利、摄魂）。Godot 端由 `Skeleton3D + AnimationPlayer` 混合过渡驱动，兵器通过 `BoneAttachment3D` 实绑 `HandR` 手骨，挥剑与弹反精准随手运动！ |
| **1200m × 1200m 超大七大独立异域地貌** | 地形尺度由 640m 全面扩容至 **1200m × 1200m**（有效探索半径 580m，面积 **3.4 倍** 扩张，同时保持 `161×161` 网格移动端流畅帧率；相机视距 `far=2600m`，浑天雷达探测半径扩展至 **420m**）。7 大区域依然保持**完全不同的独立地貌**（全游戏仍仅冥界保留忘川江+奈何桥），外环新增大量地标、高台、浮岛、秘窟与游荡修士，每界野外奇遇遗迹由 10 处扩至 **16 处（六界共 112 处）**！ |
| **超高自由度沙盒玩法（御剑 / 炼丹 / 劫杀）** | • **界内自由御剑飞行 (`V` / HUD「御剑」/ 触控「御飞」)**：习得任意心法后，可在 1200m 任意界域随时召唤飞剑踏空驰骋、自由升降（`Space/Ctrl` 或触控「升/降」），俯瞰群峰峡谷与云海浮岛。<br>• **全体具名 NPC 自由交互**：所有 29 位具名 NPC 均支持 **【⚔ 切磋论道】**（即时实战切磋）、**【🎁 赠礼结缘 (20灵石)】**（累积好感度，好感 ≥ 30 可获赠高阶秘宝或**破界令牌**）与 **【🗡 暗中劫杀 (业力+65)】**（立刻翻脸开战，击杀夺宝摄魂；安全区行凶将惊动巡山护卫）。<br>• **随身炼丹**：藏经面板新增炼丹入口，随时消耗灵草/灵石/魂元炼制 `回元丹`、`聚气丹`、`固魂丹`、`噬魂血丹`。 |
| **六界跨界限制与多途径破界机制** | 不再能无门槛随意穿梭高阶界域！<br>• **登临云海门槛**：纯凡人未习得心法时无法御剑登天，需先在人界寻缘入门。<br>• **分界边界与结界球**：云海浮岛对未解锁界域呈现旋转发光的 **【护界大阵结界球】**、`🔒` 解锁条件浮标与物理弹回阻挡，【六界导引】面板亦同步标示门槛。<br>• **多元破界途径（不逼单一路径）**：达到对应境界（妖界·炼气后期 / 冥界·筑基初期 / 魔界·筑基后期 / 仙界·金丹初期 / 神界·元婴初期），**或**通过 Boss 掉落、坊市/黑市/渡魂舟购买、NPC 结缘赠礼、野外 112 处奇遇搜得对应 **【破界令牌】**（青丘妖符 / 幽冥渡牒 / 九幽魔令 / 升仙玉牒 / 太初神印），甚至魔修凭业力/血魂亦可提前踏入魔界或冥界！ |
| **凡人开局 + 主动心法运功 + 七品阶体系** | 保留并深化凡人 4 大出身非线性开局、29 位特色 NPC、**取消自动挂机修炼**（需觅得心法后按 `Z` 主动运功）、7 大品阶（凡→神）15 心法 / 13 功法 / 15 宝器（魔界强化 +5）、动态 7 天象 / 4 时辰光影与国风玄玉描金 UI。 |

## 实机截图（v0.5.0 21 骨骼动画 + 1200m 自由御剑 + 六界结界）

| 标题界面（v0.5 骨骼自由版 + 云海六界浮岛） | 开局非线性互动剧情（红尘初启 · 凡人问仙） |
| --- | --- |
| ![](docs/screenshots/01_title.png) | ![](docs/screenshots/14_opening_story.png) |
| **界内自由御剑飞行（`V` 键踏剑凌空俯瞰 1200m 山门）** | **真实骨骼持剑实战切磋（`BoneAttachment3D` 弹反交锋）** |
| ![](docs/screenshots/16_sword_flight.png) | ![](docs/screenshots/03_spar_combat.png) |
| **六界云海（护界大阵结界球 + `🔒` 跨界门槛导引）** | **藏经与宝器面板（破界令牌一览 + 随身炼丹）** |
| ![](docs/screenshots/04_cloud_sea.png) | ![](docs/screenshots/15_codex_panel.png) |
| **青云山门（1200m 山村坊市木棚 + 登仙青石长阶）** | **落霞大峡谷（1200m 丹霞一线天 + 凌空巨石拱门）** |
| ![](docs/screenshots/02_qingyun_gate.png) | ![](docs/screenshots/05_luoxia_sunset.png) |
| **万妖青丘（1200m 参天古木巨林 + 荧光蘑菇 + 古树根拱）** | **幽冥渡口（唯一江桥地貌：忘川大江 + 奈何石桥）** |
| ![](docs/screenshots/07_yaojie_forest.png) | ![](docs/screenshots/08_mingjie_styx.png) |
| **九幽魔域（1200m 黑曜魔城城墙烽火 + 地表熔岩火缝）** | **上清仙宫（九重云海浮岛 + 青玉台白玉天梯）** |
| ![](docs/screenshots/09_mojie_lava.png) | ![](docs/screenshots/10_xianjie_palace.png) |
| **太初神墟（深空苍穹旋转星环 + 满天反重力浮石）** | **魔修实战摄魂（骨骼屈膝战败 + 紫金魔印噬魂）** |
| ![](docs/screenshots/11_shenjie_ruins.png) | ![](docs/screenshots/06_demon_combat.png) |
| **夜雨雷电（动态昼夜光影 + 暴雨 + 暖光坊市）** | **手机触控模式（国风罗盘摇杆 + 运功/御飞/藏经快捷栏）** |
| ![](docs/screenshots/13_qingyun_night_storm.png) | ![](docs/screenshots/12_mobile_touch.png) |

## 目录结构

```
liujie-wendao/
├── art/                     # 美术源文件（Blender 5.2，共 30 套资产 + 21 骨骼绑定管线）
│   ├── blender/rig_character.py     # 21 骨骼人形骨架绑定、平滑权重蒙皮与 21 组动作烘焙
│   ├── blender/gen_assets.py        # 17 套通用核心资产脚本（含正/魔带骨骼主角）
│   ├── blender/gen_realm_assets.py  # 13 套六界专属建筑/植被/遗迹脚本
│   ├── blender/lib_mesh.py          # BMesh 放样/扫掠/飞檐工具库
│   ├── blender/blend/*.blend        # 生成的 30 套 .blend 源文件
│   ├── previews/*.png               # 资产多视角预览渲染
│   └── build_assets.sh              # 一键重新生成全部 30 套模型
├── game/                    # Godot 4.7 工程
│   ├── project.godot                # 含移动端横屏、ETC2/ASTC、Mobile 渲染配置（v0.5.0）
│   ├── export_presets.cfg           # Android / Web / Windows / Linux 导出预设
│   ├── assets/models/*.glb          # Blender 导出的 30 套模型（含骨骼与 21 组动画）
│   ├── assets/fonts/                # 思源黑体 SC、马善政楷书（OFL 授权）
│   ├── shaders/                     # toon / outline / water / cloud_sea
│   ├── scenes/                      # title / region / cloud_sea
│   ├── scripts/
│   │   ├── autoload/                # GameState（破界令牌/好感度/随身炼丹/六界门槛）、Router、Debug
│   │   ├── core/                    # RealmData、CodexData（7品阶心法/功法/宝器）、EncounterGen（非线性奇遇+令牌）、Toon、ModelLib
│   │   ├── combat/                  # Fighter（BoneAttachment3D+界内御剑）、ProcAnim（Skeleton3D+AnimationPlayer）、SkillBook、AIBrain、PlayerBrain、CameraRig、Projectile
│   │   ├── world/                   # Region、RegionDefs（1200m 六界7区 + 29 NPC + 112 奇遇）、TerrainGen（7大异域地貌）、NpcDialogs（切磋/赠礼/劫杀）、WeatherSystem、LightingSystem、CloudSea、SkyWorld（护界结界球）
│   │   ├── ui/                      # UiKit（国风玄玉描金组件库）、Hud（420m 浑天雷达/御剑钮/炼丹/令牌）、TouchControls（御飞与升降钮）、Title
│   │   └── fx/                      # 战斗与天雷特效
│   └── tests/                       # 自动化测试（322 项单测 + 15 项全场景冒烟）
├── docs/                    # 策划文档与实机截图
└── tools/                   # 自动化测试与截图脚本
```

## 运行与操作说明

### 1. 安卓手机
直接下载顶部 `liujie-wendao-v0.5.0-android.apk` 安装即可；如需自行构建，可用 Godot 4.7 打开 `game/project.godot` → `项目 → 导出 → Android`。

### 2. PC 运行
安装 [Godot 4.7](https://godotengine.org/download) 标准版，打开 `game/project.godot` 按 `F5` 运行。右上角或 `Esc` 菜单可随时切换**天象（7 种天气）**、**时辰（晨曦/烈日/落霞/幽夜）**与**手机触控模式**。

| 功能 | PC 按键 | 手机触控 / HUD 快捷钮 |
| --- | --- | --- |
| 移动 / 视角 | `WASD` / 鼠标（滚轮缩放） | 左下罗盘摇杆 / 右侧滑屏旋转视角 |
| 普攻 / 格挡弹反 | 左键(`J`) / 右键(`K`) | 右下「攻」/ 按住「挡」 |
| 闪避 / 跳跃 / 锁定 | `Shift` / `Space` / `Tab` | 右下「闪」/「跳」/「锁定」 |
| 三个功法技能 / 回元丹 | `Q` / `E` / `R` / `H` | 直接点击右下功法卡片与回元丹槽 |
| **主动运功修炼心法** | **`Z`** | 点击右上「运功(Z)」或左上触控「运功」 |
| **界内自由御剑飞行** | **`V`**（空中 `Space`/`Ctrl` 升降，`Shift` 疾飞） | 点击右上「御剑(V)」/ 左上触控「御飞」+ 自动弹出「升/降」钮 |
| 交互 / 切磋赠礼劫杀 / 奇遇 / 摄魂 | `F` | 靠近时点击底部浮现的金色交互按钮 |
| 藏经与随身炼丹 / 登临云海 / 菜单 | `C` / `T` / `Esc` | 左上或右上快捷按钮「藏经 / 云海 / 天象 / 时辰 / 菜单」 |
| 六界云海飞渡 | 飞行 + 点击右上【六界导引】（需达境界或持破界令牌） | 摇杆 +「升/降/疾飞」或直接点右上【六界导引】一键飞往 |

## 美术管线与测试

```bash
./art/build_assets.sh         # Blender 5.2 一键重建全部 30 套 .blend 与 .glb 模型（含 21 骨骼动画）
./tools/run_tests.sh          # 322 项单元/骨骼/御剑/破界/地形/天气光影测试 + 15 项全场景冒烟
./tools/screenshots.sh        # 无头渲染全部 16 张实机截图到 docs/screenshots/
```

## 引擎说明

最初讨论使用 Unity 6。由于 Unity 需要账号许可证激活，无法在云端环境中完成自动化编译、测试与实机渲染截图，经确认改用开源 **Godot 4.7**（支持 PC / Android / iOS / Web 跨平台导出，原生 glTF，三渲二着色器可移植）。核心数值与配置（`RealmData`、`CodexData`、`SkillBook`、`RegionDefs`）与 Blender 资产（`.blend` / `.glb`）均保持跨引擎可复用。
