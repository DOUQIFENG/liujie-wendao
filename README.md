# 《六界问道》 v0.7.0 山河画境 · 高清万象版

> 三渲二高清国风 · **47 套 Blender 5.2 精雕国风建筑/植被/骨骼模型（v0.7 新增 12 套高精建筑、丹炉、巨剑碑、翠竹垂柳、太湖奇石与白玉莲池）** · **高清程序化地砖/三平面峭壁岩层/ACES 电影级色调映射与灵气微尘** · **2400m × 2400m 满密大世界（35 座高精地标聚落 + 168 处野外微景观聚点 + 42 片竹海林海群落 + 196 处宝箱/矿脉/古碑 + 224 处奇遇）** · **7 套骨骼群像与四足妖兽** · **古风五声音阶配乐与 16 种实战音效** · **仙山洞府灵田 & 九霄实景天雷渡劫**

## 📱 全平台下载与直接游玩（无需安装 Godot）

| 平台 | 安装包 / 入口 | 说明 |
| --- | --- | --- |
| **🍎 苹果 iPhone / iPad（iOS 14+）** | [下载 `liujie-wendao-v0.7.0-ios-unsigned.ipa`](https://github.com/DOUQIFENG/liujie-wendao/releases/download/v0.7.0/liujie-wendao-v0.7.0-ios-unsigned.ipa)（55.7 MB） | 原生 Xcode 编译 `arm64` 包（Metal 渲染 + 完整触控）。未签名原包需通过 **AltStore / SideStore / Sideloadly / 爱思助手 / 巨魔 TrollStore** 自签安装；不想折腾自签也可用 Safari 直接点下方网页版开玩。 |
| **💻 苹果 Mac（M1–M4 / Intel 通用）** | [下载 `liujie-wendao-v0.7.0-macos.dmg`](https://github.com/DOUQIFENG/liujie-wendao/releases/download/v0.7.0/liujie-wendao-v0.7.0-macos.dmg)（91.9 MB） | 已本地自签（ad-hoc），双击打开拖入「应用程序」；首次打开若提示未验证开发者，右键→打开，或终端执行 `xattr -cr /Applications/六界问道.app`。 |
| **🤖 安卓手机（APK 已签名）** | [下载 `liujie-wendao-v0.7.0-android.apk`](https://github.com/DOUQIFENG/liujie-wendao/raw/gh-pages/liujie-wendao-v0.7.0-android.apk)（53 MB） | v2/v3 签名直装（备用：[`douqifeng.github.io`](https://douqifeng.github.io/liujie-wendao/liujie-wendao-v0.7.0-android.apk)）。 |
| **🌐 网页直玩（免安装）** | [立即打开在线游玩](https://douqifeng.github.io/liujie-wendao/?v=0.7.0) | 电脑浏览器 / iPhone Safari / 安卓浏览器打开即玩（WebGL2）。 |

- 移动端内置完整国风横屏触控（支持左右双向横屏旋转、罗盘摇杆 + 右屏滑屏视角 + 攻/闪/挡/跳/锁 + 直点功法卡 + 快捷「运功 / 御飞 / **舆图** / **洞府** / 藏经 / 云海 / 菜单」+ 点右上小雷达直开 2400m 交互大地图 + `Esc` 菜单可调 3 档画质/帧率与配乐/音效音量）。

## v0.7.0 高清画质与大世界满密场景升级一览

| 升级维度 | 内容 |
| --- | --- |
| **一、12 套全新 Blender 5.2 高精国风建筑/植被/器物资产（总计 47 套）** | • 新建 12 套精细雕塑模型：`hall_grand`（16m 重檐主殿）、`courtyard_house`（青瓦飞檐民居客栈，含暖光花格窗与红灯笼）、`stone_wall_arch`（雕花照壁石墙）、`ancient_statue`（莲台仙尊巨像）、`market_cart`（商旅货车酒坛）、`weapons_rack`（演武兵器战旗架）、`alchemy_furnace_prop`（青铜八卦丹炉+灵火）、`giant_sword_monument`（符文巨剑碑+悬浮光环）、`bamboo_cluster`（七竿曲折翠竹林）、`willow_blossom`（古树垂柳繁花）、`cliff_arch_rock`（太湖奇峰盆景松石）、`lotus_pond_prop`（汉白玉八角发光灵莲池）。 |
| **二、高清三渲二画质管线（地砖/岩层/ACES 电影光影/灵气微尘）** | • **高清国风地形着色器 (`terrain_hd.gdshader`)**：通过顶点色 Alpha 通道区分地貌——铺装广场/大道自动绘制**交错青石/汉白玉嵌金/黑曜/星石地砖与苔痕砖缝**；峭壁悬崖呈现**三平面地质岩层与风蚀裂隙**；野外地表呈现多尺度水墨草甸/苔藓/沙纹笔触；熔岩火缝与太初星脉实时脉动自发光（严格零 `instance uniform`，手机 60fps 零黑屏）。<br>• **ACES 电影级色调映射 + 柔光泛光 + 4 级联阴影 + 浮游灵气微尘**：升级 `toon.gdshader` 暖阳冷靛三段赛璐璐、顶光渐变与琉璃/金玉/瓦片高光；七大界域新增环绕玩家的 3D 浮游灵气萤火/金瓣/魔烬/星屑微尘；`MultiMesh` 自动空间分块与视距剔除，高密场景下手机依然流畅。 |
| **三、2400m 大世界彻底告别空旷（35 座高精聚落 + 168 处野外微景 + 42 片群落）** | • **七大界域手摆级核心街景与 4 大活态设施**：每界起点由空旷圆坪全面升级为繁华院落/重檐主殿/翠竹垂柳/莲池/商车画卷，并在广场新增 **演武练剑木桩**（真实试招测伤害得剑意）、**清风茶肆桌**（品茗满血满蓝）、**灵泉莲池**（汲露回元采灵草）、**青铜八卦丹炉**（当场开炉炼丹）。<br>• **2400m 黄金螺旋 168 处野外微景观（每界 24 处）**：无论徒步还是御剑飞往地图任意角落，每隔 200 余米皆有真实 3D 实景（歇脚凉亭、荒野剑冢、散修村舍、灵泉丹台、古像遗迹、外环妖兽/劫修营寨），配全路径 38m 夹道造景、42 片竹海/林海/奇石群落与每界 **28 处宝箱/灵石矿脉/悟道残碑**（大地图与小雷达实时标出并支持点击吸附导航）。 |
| **四、35 座高精地标子区域 + 悬赏榜 + 巡游生灵 + 动态江湖事件** | • 全部 35 座子区域聚落全面换装 12 套新雕塑资产（如西岭·万剑古冢 10 柄符文巨剑碑+古剑尊像、丹墟青瓦药庐+青铜大鼎+莲池、仙宫凌霄宝殿等）。<br>• 六界悬赏榜 5 类循环委托、224 处野外奇遇、42+ 野外四足妖兽、巡游漫步生灵与 95m 霞光突发江湖事件（正魔截杀/天降异宝/游方秘商）无缝联动。 |
| **五、7 套骨骼群像与四足妖兽 + 古风配乐音效 + 洞府灵田 + 实景天雷渡劫** | • 7 套 Blender 骨骼角色/妖兽全烘焙 `21` 组动画 + 3D 剑光拖尾 + 本命法宝灵环 + 顿帧震屏弹反火花。<br>• 纯 Python 合成 3 首古风五声音阶循环 BGM + 16 种实战音效（`AudioMgr` 动态切换）。<br>• 5 阶仙山洞府 (`B`)、聚灵阵、四方灵田、紫金丹炉、妖丹祭炼法宝 (+5) 与法台九霄实景天雷渡劫（躲雷/格挡/渡劫护心丹）。 |

## 实机截图（v0.7.0 山河画境高清版 · 47 套模型 · 高清地砖岩层与满密 2400m 六界）

| 青云山门（青瓦院落 / 翠竹垂柳 / 灵泉莲池 / 高清石砖） | 2400m 外环地标：西岭·万剑古冢（符文巨剑碑与古剑尊像） |
| --- | --- |
| ![](docs/screenshots/02_qingyun_gate.png) | ![](docs/screenshots/21_sword_tomb_poi.png) |
| **万妖青丘（繁茂垂柳竹海 / 荧光灵池 / 狐族林市）** | **上清仙宫（双白玉莲池 / 金身仙尊像 / 凌霄宝殿）** |
| ![](docs/screenshots/07_yaojie_forest.png) | ![](docs/screenshots/10_xianjie_palace.png) |
| **落霞大峡谷（丹霞层状红岩绝壁 / 边塞驿栈 / 古剑碑）** | **幽冥渡口（忘川鬼市茶楼 / 判官巨像 / 彼岸花海）** |
| ![](docs/screenshots/05_luoxia_sunset.png) | ![](docs/screenshots/08_mingjie_styx.png) |
| **九幽魔域（黑曜魔城主殿 / 诛仙魔剑 / 脉动熔岩火缝）** | **太初神墟（太初巨神剑 / 星髓灵池 / 苍穹星环）** |
| ![](docs/screenshots/09_mojie_lava.png) | ![](docs/screenshots/11_shenjie_ruins.png) |
| **2400m 交互式水墨大地图（五大聚落 + 24 处野外微景）** | **手机触控模式（高清山河场景 + 零遮挡问道卡）** |
| ![](docs/screenshots/17_world_map.png) | ![](docs/screenshots/12_mobile_touch.png) |
| **标题界面（v0.7 山河画境高清版 + 凌霄主殿云海）** | **六界云海（护界大阵结界球 + `🔒` 跨界门槛导引）** |
| ![](docs/screenshots/01_title.png) | ![](docs/screenshots/04_cloud_sea.png) |
| **法台九霄实景天雷渡劫（红圈预警 + 天雷轰顶 + 护心丹）** | **野外四足妖兽 `spirit_beast` + 本命法宝灵环激战** |
| ![](docs/screenshots/19_tribulation.png) | ![](docs/screenshots/20_beast_and_halo.png) |
| **六界悬赏榜（5 类循环委托 + 一键追踪领赏）** | **仙山洞府（聚灵阵 / 四方灵田 / 丹炉 / 妖丹祭炼）** |
| ![](docs/screenshots/22_bounty_board.png) | ![](docs/screenshots/18_cave_panel.png) |
| **界内自由御剑飞行（踏剑凌空俯瞰满密山河）** | **真实骨骼持剑实战切磋（3D 剑光拖尾 + 弹反火花）** |
| ![](docs/screenshots/16_sword_flight.png) | ![](docs/screenshots/03_spar_combat.png) |
| **夜雨雷电（动态昼夜光影 + 暖光院落灯火）** | **魔修实战摄魂（骨骼屈膝战败 + 紫金魔印噬魂）** |
| ![](docs/screenshots/13_qingyun_night_storm.png) | ![](docs/screenshots/06_demon_combat.png) |
| **开局非线性互动剧情（红尘初启 · 凡人问仙）** | **藏经与宝器面板（破界令牌一览 + 随身炼丹）** |
| ![](docs/screenshots/14_opening_story.png) | ![](docs/screenshots/15_codex_panel.png) |

## 目录结构

```
liujie-wendao/
├── art/                     # 美术与音频管线（Blender 5.2 共 47 套 3D 资产 + Python 古风音频合成）
│   ├── audio/gen_audio.py           # 纯 Python 合成 3 首古风五声音阶循环 BGM + 16 种实战音效
│   ├── blender/rig_character.py     # 21 骨骼人形骨架绑定、披风/胡须/狐尾/披帛平滑蒙皮与 21 组动作烘焙
│   ├── blender/gen_assets.py        # 17 套通用核心资产脚本（含精细五官正/魔主角）
│   ├── blender/gen_extra_chars.py   # 5 套差异化角色与四足妖兽脚本（老者/仙子/狐妖/巨铠首领/四足角狼麒麟）
│   ├── blender/gen_realm_assets.py  # 13 套六界专属建筑/植被/遗迹脚本
│   ├── blender/gen_scene_props.py   # v0.7 新增 12 套高精国风建筑/植被/器物脚本（主殿/院落/照壁/古像/货车/兵器架/丹炉/巨剑碑/翠竹/垂柳/奇岩/莲池）
│   ├── blender/lib_mesh.py          # BMesh 放样/扫掠/飞檐工具库与国风色板
│   ├── blender/blend/*.blend        # 生成的 47 套 .blend 源文件
│   └── build_assets.sh              # 一键重新生成全部 47 套模型
├── game/                    # Godot 4.7 工程（v0.7.0）
│   ├── project.godot                # 含 AudioMgr、移动端横屏、ETC2/ASTC、Mobile 渲染配置
│   ├── export_presets.cfg           # Android / iOS / macOS / Web / Windows / Linux 全平台导出预设
│   ├── assets/models/*.glb          # Blender 导出的 47 套模型（含 7 套骨骼角色/妖兽）
│   ├── assets/audio/*.wav           # 19 支古风配乐与战斗/渡劫/炼丹/UI 音效（共 2.82 MB）
│   ├── assets/fonts/                # 思源黑体 SC、马善政楷书（OFL 授权）
│   ├── shaders/                     # terrain_hd（地砖/三平面岩层/草甸/岩浆星脉）/ toon（v0.7高清三渲二）/ outline / water / cloud_sea
│   ├── scenes/                      # title / region / cloud_sea
│   ├── scripts/
│   │   ├── autoload/                # GameState（2400m探索/悬赏/洞府灵田/妖丹/宗门/画质音量/v6存档）、AudioMgr、Router、Debug
│   │   ├── core/                    # RealmData、CodexData（7品阶心法/功法/宝器）、EncounterGen、Toon、ModelLib
│   │   ├── combat/                  # Fighter（法宝光环/自动御剑/实景雷劫/顿帧）、ProcAnim、SkillBook、AIBrain、PlayerBrain、CameraRig（震屏/4200m视距）
│   │   ├── world/                   # Region（ACES光影/浮游灵气微尘/空间分块MultiMesh）、SceneDresser（七界造景/活态交互/168野外微景/42群落）、WorldContent（35座高精聚落/悬赏榜/28处灵物/巡游生灵/动态事件）、RegionDefs、TerrainGen、NpcDialogs、WeatherSystem、LightingSystem、CloudSea、SkyWorld
│   │   ├── ui/                      # UiKit、Hud（问道悬赏卡/渡劫栏/680m微景雷达/设置菜单）、WorldMapPanel（2400m大地图+微景吸附导航）、CavePanel、TouchControls、Title
│   │   └── fx/                      # Fx（预警光圈/弹反火花/顿帧/震屏）、WeaponTrail（3D 剑光拖尾）
│   └── tests/                       # 自动化测试（650+ 项全量单测 + 21 项全场景冒烟）
├── .github/workflows/build-apple.yml # GitHub Actions macOS Xcode 自动编译 iOS IPA & macOS DMG
├── docs/                    # 策划文档与 22 张实机截图
└── tools/                   # 自动化测试与截图脚本
```

## 运行与操作说明

### 1. 苹果 iPhone / iPad（`.ipa` 安装）
1. 下载顶部 `liujie-wendao-v0.7.0-ios-unsigned.ipa`（iOS 14+ / A12 芯片及以上机型原生 `arm64` 包）。
2. 由于苹果系统限制，非 App Store 未签名 `.ipa` 无法在 Safari 直接点击安装，请任选其一：
   - **电脑辅助自签（推荐，免费 Apple ID 即可）**：电脑安装 **Sideloadly** 或 **爱思助手**，数据线连接 iPhone，导入 `.ipa` 使用免费 Apple ID 签名安装；首次打开前在手机「设置 → 通用 → VPN 与设备管理」信任证书。
   - **手机端续签 / 免签**：已装 **AltStore / SideStore** 或 **巨魔（TrollStore）** 的设备可直接用文件导入安装（TrollStore 永久免签）。
   - **零折腾直玩**：不想自签也可以直接用 iPhone Safari 打开顶部网页直玩链接。

### 2. 苹果 Mac（`.dmg` 安装）
下载顶部 `liujie-wendao-v0.7.0-macos.dmg`，双击挂载后将「六界问道.app」拖入「应用程序」。首次启动如遇「无法验证开发者」提示，右键点击图标选「打开」，或在终端执行 `xattr -cr /Applications/六界问道.app`。

### 3. 安卓手机
直接下载顶部 `liujie-wendao-v0.7.0-android.apk` 安装即可；如需自行构建，可用 Godot 4.7 打开 `game/project.godot` → `项目 → 导出 → Android`。

### 4. PC 运行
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
| 交互 / 练剑木桩 / 莲池 / 丹炉 / 悬赏榜 / 切磋劫杀 | `F` | 靠近时点击底部浮现的金色交互按钮 |
| 藏经与炼丹 / 登临云海 / 菜单设置 | `C` / `T` / `Esc` | 左上或右上快捷按钮「藏经 / 云海 / 天象 / 时辰 / 菜单」 |

## 美术、音频管线与测试

```bash
./art/build_assets.sh            # Blender 5.2 一键重建全部 47 套 .blend 与 .glb 模型（含 12 套高清场景资产与 7 套骨骼角色妖兽）
python3 art/audio/gen_audio.py   # 纯 Python 一键重生成 3 首古风五声音阶 BGM 与 16 种战斗/渡劫音效
./tools/run_tests.sh             # 650+ 项单元/骨骼/高清着色器/音频/2400m聚落/悬赏/洞府/雷劫测试 + 21 项全场景冒烟
./tools/screenshots.sh           # 无头渲染全部 22 张实机截图到 docs/screenshots/
```

## 引擎说明

最初讨论使用 Unity 6。由于 Unity 需要账号许可证激活，无法在云端环境中完成自动化编译、测试与实机渲染截图，经确认改用开源 **Godot 4.7**（支持 PC / Android / iOS / Web 跨平台导出，原生 glTF，三渲二着色器可移植）。核心数值与配置（`RealmData`、`CodexData`、`SkillBook`、`RegionDefs`）与 Blender 资产（`.blend` / `.glb`）均保持跨引擎可复用。
