# 《六界问道》 v0.6.0 万象大成版

> 三渲二 · **2400m × 2400m 超大七大异域（面积较 v0.5 再翻 4 倍！）与 35 座实景 3D 地标聚落** · **7 套差异化骨骼角色与四足妖兽（21 组动作）** · **六界悬赏榜 / 224 处奇遇 / 灵矿宝箱古碑 / 巡游生灵 / 动态江湖遭遇战** · **国风微笔触着色 + 3D 剑光拖尾 + 本命法宝灵环** · **古风五声音阶配乐与 16 种实战音效** · **仙山洞府灵田 & 九霄实景天雷渡劫**

## 📱 安卓手机直接安装游玩（无需 Godot）

- **原生安卓 APK（已签名，推荐直接安装）**：[点击下载 `liujie-wendao-v0.6.0-android.apk`](https://github.com/DOUQIFENG/liujie-wendao/raw/gh-pages/liujie-wendao-v0.6.0-android.apk)（备用：[`douqifeng.github.io`](https://douqifeng.github.io/liujie-wendao/liujie-wendao-v0.6.0-android.apk)）
- 安装后即开即玩，内置完整国风移动端横屏触控（罗盘摇杆 + 右屏滑屏视角 + 攻/闪/挡/跳/锁 + 直点功法卡 + 快捷「运功 / 御飞 / **舆图** / **洞府** / 藏经 / 云海 / 菜单」+ 点右上小雷达直开 2400m 交互大地图 + `Esc` 菜单可调 3 档画质/帧率与配乐/音效音量）。

## v0.6.0 六大核心重磅升级一览

| 升级维度 | 内容 |
| --- | --- |
| **一、2400m × 2400m 超大六界与 35 座实景 3D 地标聚落（告别地图小与空洞！）** | • **面积再翻 4 倍**：7 大独立异域全面扩容至 **2400m × 2400m**（有效探索半径 1120m，视距达 **4200m**，仙界与神界外环新增多座悬浮仙岛/神殿浮陆，御剑巡航提速至 `76~84 m/s`）。<br>• **35 座实景 3D 子区域聚落（每界 5 座）**：告别只有单一据点与空旷荒地！青云山门新增 **西岭·万剑古冢（16 柄斜插巨剑环阵）**、**东谷·百草丹墟（丹亭大鼎药圃）**、**南荒·散修黑市集（牌坊布棚篝火）**、**北巅·太虚观星台**；落霞、青丘、幽冥、魔域、仙宫、神墟各拥 5 座专属风貌聚落、驻守 NPC 与守护妖兽/首领！初探地标自动弹出水墨横幅、记录界域探索度并奖励灵石与修为。 |
| **二、六界悬赏榜 + 灵矿宝箱古碑 + 巡游生灵 + 动态江湖事件** | • **六界悬赏榜**：每界入口立有发光 3D 悬赏告示牌，随时揭榜 5 类循环委托（**剿兽令 / 除魔令 / 采宝令 / 探秘令 / 镇界令**），左上问道卡实时追踪并在完成后支持**一键领奖**！<br>• **224 处野外奇遇 + 98 处 3D 灵物**：每界野外奇遇翻倍至 **32 处（七界 224 处）**，另散布 **14 处可交互 3D 灵物**（发光**灵石晶脉**、**上古玄金宝箱**、**太古悟道残碑**）与 **72 株灵草**、**42 只野外四足妖兽**。<br>• **活的世界生态**：新增沿道路真实漫步巡逻的 **巡游弟子/采药仙子/云游老道/妖姬游商**（骨骼行走动画 + 闲聊气泡），以及探索中随机触发的 **突发江湖事件**（**正魔截杀**可出手救人或渔利、**天降异宝**斩兽夺匣、**游方秘商**半价淘宝），带 95m 冲天霞光信号与雷达标记！ |
| **三、7 套差异化骨骼群像与四足妖兽 + 画面质感升级** | • **全新 5 套独立骨骼模型 + 主角五官雕刻**：在 Blender 5.2 中新建 **白须老者** (`elder_sage`)、**云髻仙子** (`fairy_maiden`，配敦煌披帛)、**三尾狐妖** (`fox_demon`)、**巨铠镇界首领** (`boss_warlord`，1.28 倍魁梧身形+血红战披) 与 **四足角狼麒麟妖兽** (`spirit_beast`，独立 17 骨四足骨架)，并升级正/魔主角精细五官；全部 7 套模型均完整烘焙 `21` 组骨骼动作。<br>• **国风微笔触三渲二着色 + 剑光拖尾 + 本命法宝光环**：`toon.gdshader` 升级三段赛璐璐色阶与程序化水墨微笔触（零 `instance uniform`，手机 100% 兼容）；新增 3D 实时 `WeaponTrail` 剑光拖尾，以及佩戴玄阶+/祭炼法宝后浮现的旋转 **本命法宝灵环 (`TreasureHalo`)**。 |
| **四、战斗打击感与古风音画配乐管线** | • 新增受击顿帧 (`hitstop`)、阻尼震屏 (`camera_shake` + `fov_punch`)、弹反星爆火花 (`parry_spark`)、雷劫地面红圈预警 (`warning_circle`)。<br>• 纯 Python 合成器 (`art/audio/gen_audio.py`) 打造 **3 首无缝循环古风五声音阶 BGM**（安宁山门/荒野险境/激昂斗法，共 2.82 MB）与 **16 种战斗/渡劫/炼丹/摄魂/UI 音效**，由全局单例 `AudioMgr` 驱动双轨淡入淡出与 8 声道并发池。 |
| **五、仙山洞府 + 灵田 + 妖丹祭炼 + 九霄实景天雷渡劫** | • **专属仙山洞府 (`B`)**：5 阶洞府开辟、**聚灵大阵**（最高 +125% 心法效率）、**四方灵田**（外出与离线自动生长，打坐 1.5 倍催熟）、**紫金丹炉**（最高 +60% 双倍成丹暴击，可炼 **渡劫护心丹**）与 **妖丹祭炼本命法宝 (+5)**。<br>• **法台九霄实景天雷渡劫**：真实扛过 3~9 道九霄天雷——预警红圈时 `Shift` 闪避完美躲雷、右键/`K` 格挡抗雷减伤 58%、顶部渡劫栏随时一键服 **渡劫护心丹** 减伤 55%；并支持向青云长老发起 **宗门职位晋升大比**！ |
| **六、2400m 交互大地图 + 手机端体验与画质设置** | • 按 `M` / 点小雷达 / 触控「舆图」打开 **2400m 交互式水墨大地图**，一目了然查看 5 大子区域、探索度、悬赏榜、秘境、突发江湖事件与妖兽，点击任意位置插设 140m 冲天信标或 **【⚡ 一键自动御剑飞往】**！<br>• 触控快捷栏升级为 `运功 / 御飞 / 舆图 / 洞府 / 藏经 / 云海 / 菜单`；`Esc` 菜单支持 **3 档画质/帧率（30/60/无锁帧）** 与 **配乐/音效音量档**，存档升级至 v6 兼容旧档。 |

## 实机截图（v0.6.0 2400m 超大六界 + 35 座地标聚落 + 悬赏/洞府/实景渡劫/四足妖兽）

| 2400m 交互式水墨大地图（五大子区域 + 自动御剑） | 2400m 外环地标实景：西岭·万剑古冢（16 巨剑环阵） |
| --- | --- |
| ![](docs/screenshots/17_world_map.png) | ![](docs/screenshots/21_sword_tomb_poi.png) |
| **六界悬赏榜（5 类循环委托 + 一键追踪领赏）** | **仙山洞府（聚灵阵 / 四方灵田 / 丹炉 / 妖丹祭炼）** |
| ![](docs/screenshots/22_bounty_board.png) | ![](docs/screenshots/18_cave_panel.png) |
| **法台九霄实景天雷渡劫（红圈预警 + 天雷轰顶 + 护心丹）** | **野外四足妖兽 `spirit_beast` + 本命法宝灵环激战** |
| ![](docs/screenshots/19_tribulation.png) | ![](docs/screenshots/20_beast_and_halo.png) |
| **标题界面（v0.6 万象大成版 + 云海六界浮岛）** | **开局非线性互动剧情（红尘初启 · 凡人问仙）** |
| ![](docs/screenshots/01_title.png) | ![](docs/screenshots/14_opening_story.png) |
| **界内自由御剑飞行（踏剑凌空 + 本命法宝灵环）** | **真实骨骼持剑实战切磋（3D 剑光拖尾 + 弹反火花）** |
| ![](docs/screenshots/16_sword_flight.png) | ![](docs/screenshots/03_spar_combat.png) |
| **青云山门（悬赏告示牌 + 白须老者 + 问道指引卡）** | **落霞大峡谷（2400m 丹霞一线天 + 凌空巨石拱门）** |
| ![](docs/screenshots/02_qingyun_gate.png) | ![](docs/screenshots/05_luoxia_sunset.png) |
| **万妖青丘（三尾狐妖 / 云髻仙子 / 荧光古木巨林）** | **幽冥渡口（忘川大江 + 奈何石桥 + 摆渡老者）** |
| ![](docs/screenshots/07_yaojie_forest.png) | ![](docs/screenshots/08_mingjie_styx.png) |
| **九幽魔域（黑曜魔城烽火 + 地表熔岩火缝）** | **上清仙宫（九重云海浮岛 + 瑶池仙子 + 白玉天梯）** |
| ![](docs/screenshots/09_mojie_lava.png) | ![](docs/screenshots/10_xianjie_palace.png) |
| **太初神墟（深空星海 + 外环神殿群岛 + 旋转星环）** | **魔修实战摄魂（骨骼屈膝战败 + 紫金魔印噬魂）** |
| ![](docs/screenshots/11_shenjie_ruins.png) | ![](docs/screenshots/06_demon_combat.png) |
| **夜雨雷电（动态昼夜光影 + 暴雨 + 暖光坊市）** | **手机触控模式（舆图/洞府快捷栏 + 零遮挡问道卡）** |
| ![](docs/screenshots/13_qingyun_night_storm.png) | ![](docs/screenshots/12_mobile_touch.png) |
| **六界云海（护界大阵结界球 + `🔒` 跨界门槛导引）** | **藏经与宝器面板（破界令牌一览 + 随身炼丹）** |
| ![](docs/screenshots/04_cloud_sea.png) | ![](docs/screenshots/15_codex_panel.png) |

## 目录结构

```
liujie-wendao/
├── art/                     # 美术与音频管线（Blender 5.2 共 35 套 3D 资产 + Python 古风音频合成）
│   ├── audio/gen_audio.py           # 纯 Python 合成 3 首古风五声音阶循环 BGM + 16 种实战音效
│   ├── blender/rig_character.py     # 21 骨骼人形骨架绑定、披风/胡须/狐尾/披帛平滑蒙皮与 21 组动作烘焙
│   ├── blender/gen_assets.py        # 17 套通用核心资产脚本（含精细五官正/魔主角）
│   ├── blender/gen_extra_chars.py   # 5 套差异化角色与四足妖兽脚本（老者/仙子/狐妖/巨铠首领/四足角狼麒麟）
│   ├── blender/gen_realm_assets.py  # 13 套六界专属建筑/植被/遗迹脚本
│   ├── blender/lib_mesh.py          # BMesh 放样/扫掠/飞檐工具库与国风色板
│   ├── blender/blend/*.blend        # 生成的 35 套 .blend 源文件
│   └── build_assets.sh              # 一键重新生成全部 35 套模型
├── game/                    # Godot 4.7 工程（v0.6.0）
│   ├── project.godot                # 含 AudioMgr、移动端横屏、ETC2/ASTC、Mobile 渲染配置
│   ├── export_presets.cfg           # Android (versionCode=7) / Web / Windows / Linux 导出预设
│   ├── assets/models/*.glb          # Blender 导出的 35 套模型（含 7 套骨骼角色/妖兽）
│   ├── assets/audio/*.wav           # 19 支古风配乐与战斗/渡劫/炼丹/UI 音效（共 2.82 MB）
│   ├── assets/fonts/                # 思源黑体 SC、马善政楷书（OFL 授权）
│   ├── shaders/                     # toon（三段色阶+水墨微笔触）/ outline / water / cloud_sea
│   ├── scenes/                      # title / region / cloud_sea
│   ├── scripts/
│   │   ├── autoload/                # GameState（2400m探索/悬赏/洞府灵田/妖丹/宗门/画质音量/v6存档）、AudioMgr、Router、Debug
│   │   ├── core/                    # RealmData、CodexData（7品阶心法/功法/宝器）、EncounterGen、Toon、ModelLib
│   │   ├── combat/                  # Fighter（法宝光环/自动御剑/实景雷劫/顿帧）、ProcAnim、SkillBook、AIBrain、PlayerBrain、CameraRig（震屏/4200m视距）
│   │   ├── world/                   # Region、WorldContent（35座3D地标聚落/悬赏榜/灵矿宝箱古碑/巡游生灵/动态江湖事件）、RegionDefs、TerrainGen（2400m七异域）、NpcDialogs、WeatherSystem、LightingSystem、CloudSea、SkyWorld
│   │   ├── ui/                      # UiKit、Hud（问道悬赏卡/渡劫栏/680m可点雷达/设置菜单）、WorldMapPanel（2400m大地图）、CavePanel（洞府灵田）、TouchControls、Title
│   │   └── fx/                      # Fx（预警光圈/弹反火花/顿帧/震屏）、WeaponTrail（3D 剑光拖尾）
│   └── tests/                       # 自动化测试（615+ 项全量单测 + 21 项全场景冒烟）
├── docs/                    # 策划文档与 22 张实机截图
└── tools/                   # 自动化测试与截图脚本
```

## 运行与操作说明

### 1. 安卓手机
直接下载顶部 `liujie-wendao-v0.6.0-android.apk` 安装即可；如需自行构建，可用 Godot 4.7 打开 `game/project.godot` → `项目 → 导出 → Android`。

### 2. PC 运行
安装 [Godot 4.7](https://godotengine.org/download) 标准版，打开 `game/project.godot` 按 `F5` 运行。右上角或 `Esc` 菜单可随时切换**天象（7 种天气）**、**时辰（晨曦/烈日/落霞/幽夜）**、**画质帧率档位**、**配乐/音效音量**与**手机触控模式**。

| 功能 | PC 按键 | 手机触控 / HUD 快捷钮 |
| --- | --- | --- |
| 移动 / 视角 | `WASD` / 鼠标（滚轮缩放） | 左下罗盘摇杆 / 右侧滑屏旋转视角 |
| 普攻 / 格挡弹反（抗雷） | 左键(`J`) / 右键(`K`) | 右下「攻」/ 按住「挡」 |
| 闪避（躲雷）/ 跳跃 / 锁定 | `Shift` / `Space` / `Tab` | 右下「闪」/「跳」/「锁定」 |
| 三个功法技能 / 回元丹 | `Q` / `E` / `R` / `H` | 直接点击右下功法卡片与回元丹槽 |
| **主动运功修炼心法** | **`Z`** | 点击右上「运功(Z)」或左上触控「运功」 |
| **界内自由御剑飞行** | **`V`**（空中 `Space`/`Ctrl` 升降，`Shift` 疾飞） | 点击右上「御剑(V)」/ 左上触控「御飞」+ 自动弹出「升/降」钮 |
| **2400m 交互大地图 & 自动御剑** | **`M`** | 点击右上「舆图(M)」/ 点击小雷达 / 左上触控「舆图」 |
| **仙山洞府（灵田/炼丹/祭炼）** | **`B`** | 点击右上「洞府(B)」/ 左上触控「洞府」 |
| 交互 / 悬赏榜 / 灵矿宝箱 / 切磋劫杀 | `F` | 靠近时点击底部浮现的金色交互按钮 |
| 藏经与炼丹 / 登临云海 / 菜单设置 | `C` / `T` / `Esc` | 左上或右上快捷按钮「藏经 / 云海 / 天象 / 时辰 / 菜单」 |

## 美术、音频管线与测试

```bash
./art/build_assets.sh            # Blender 5.2 一键重建全部 35 套 .blend 与 .glb 模型（含 7 套骨骼角色与妖兽）
python3 art/audio/gen_audio.py   # 纯 Python 一键重生成 3 首古风五声音阶 BGM 与 16 种战斗/渡劫音效
./tools/run_tests.sh             # 615+ 项单元/骨骼/音频/2400m聚落/悬赏/洞府/雷劫测试 + 21 项全场景冒烟
./tools/screenshots.sh           # 无头渲染全部 22 张实机截图到 docs/screenshots/
```

## 引擎说明

最初讨论使用 Unity 6。由于 Unity 需要账号许可证激活，无法在云端环境中完成自动化编译、测试与实机渲染截图，经确认改用开源 **Godot 4.7**（支持 PC / Android / iOS / Web 跨平台导出，原生 glTF，三渲二着色器可移植）。核心数值与配置（`RealmData`、`CodexData`、`SkillBook`、`RegionDefs`）与 Blender 资产（`.blend` / `.glb`）均保持跨引擎可复用。
