# 《六界问道》 M1 核心原型

> 三渲二 · 六界修仙 · 实时切磋 · 正魔抉择 —— 一念成仙，一念成魔

本仓库是《六界问道》策划方案（见 `docs/六界问道_游戏策划方案_v0.1.docx`）的 **M1 核心原型**：

| 模块 | 内容 | 对应策划案 |
| --- | --- | --- |
| 美术管线 | Blender 5.2 Python 脚本程序化建模 → glTF → Godot，统一三渲二卡通着色 + 反向外壳描边 | 第八章 |
| 放置修炼 | 修为自动增长、离线收益（上限 12 小时，效率 60%）、灵根、打坐 ×3、法台 ×1.5、小境界突破（有失败率） | 第四章 |
| 大境界突破 | 需灵草（魔修可用魂晶），并在法台接受**心境试炼**：与使用你全部功法的“心魔镜像”实战 | 4.3 |
| 实时战斗 | 气血 / 真元 / 身法 / 护体灵光四资源；三段连招、闪避无敌帧、格挡、**精准格挡弹反**、护体破防、锁定 | 第五章 |
| 功法 | 正道剑修：剑气斩 / 御剑突刺 / 万剑归宗；魔修噬魂流：血煞斩 / 摄魂爪 / 噬魂域 | 5.2 |
| 切磋 | 林师兄【论道切磋】公平模式（属性拉平，点到为止）——玩家与 AI 使用同一套战斗实现，不是“大头比数值” | 5.3 |
| 魔修系统 | 筑基后可修魔功：修炼 ×1.5、击败敌人后 5 秒魂离窗口内**摄魂**（可被打断）、魂晶、业力与通缉、心魔与走火入魔、坊市拒绝交易/涨价、安全区执法弟子、**敛息伪装与神识识破**、散功回头是岸 | 第六章 |
| 防破坏体验 | 境界差 ≥2 摄魂无收益且业力 ×5；被摄魂只造成可治愈的【魂伤】（修炼 -30%） | 6.6 |
| 半开放世界 | 两块箱庭区域（青云山门·安全区 / 落霞谷·争斗区），盆地地形自然围合；**T 御剑升空 → 云海沙盘自由飞行 → F 俯冲降落**，云雾遮罩掩盖加载 | 第七章 |

## 实机截图

| 标题界面（云海仙宫） | 青云山门（安全区） |
| --- | --- |
| ![](docs/screenshots/01_title.png) | ![](docs/screenshots/02_qingyun_gate.png) |
| **论道切磋（实时对战）** | **云海沙盘（御剑飞行）** |
| ![](docs/screenshots/03_spar_combat.png) | ![](docs/screenshots/04_cloud_sea.png) |
| **落霞谷（黄昏争斗区）** | **魔修实战（血煞噬魂）** |
| ![](docs/screenshots/05_luoxia_sunset.png) | ![](docs/screenshots/06_demon_combat.png) |

## 目录结构

```
liujie-wendao/
├── art/                     # 美术源文件（Blender）
│   ├── blender/gen_assets.py    # 程序化建模脚本（每个资产一个函数）
│   ├── blender/blend/*.blend    # 生成的 .blend 源文件
│   ├── previews/*.png           # 资产预览渲染
│   └── build_assets.sh          # 一键重新生成所有模型
├── game/                    # Godot 4.7 工程
│   ├── project.godot
│   ├── assets/models/*.glb      # Blender 导出的模型
│   ├── assets/fonts/            # 思源黑体 SC、马善政楷书（OFL 授权）
│   ├── shaders/                 # toon / outline / water / cloud_sea
│   ├── scenes/                  # title / region / cloud_sea
│   ├── scripts/
│   │   ├── autoload/            # GameState（修炼/正魔/存档）、Router（转场）、Debug（自动化）
│   │   ├── core/                # RealmData（数值表）、Toon（材质）、ModelLib（模型加载）
│   │   ├── combat/              # Fighter、ProcAnim、SkillBook、AIBrain、PlayerBrain、CameraRig、Projectile
│   │   ├── world/               # Region、RegionDefs、TerrainGen、CloudSea、SkyWorld
│   │   ├── ui/                  # Hud、UiKit、Title
│   │   └── fx/                  # 战斗特效
│   └── tests/                   # 自动化测试
├── docs/                    # 策划文档
└── tools/                   # 测试 / 截图 / 导出脚本
```

## 运行

1. 安装 [Godot 4.7](https://godotengine.org/download)（标准版即可，无需 .NET）。
2. 用 Godot 打开 `game/project.godot`，首次打开会自动导入模型与字体。
3. 按 F5 运行。

### 操作

| 按键 | 功能 |
| --- | --- |
| WASD / 鼠标 | 移动 / 视角（滚轮缩放） |
| 左键 / J | 普攻（三段连招，出招中再按可衔接） |
| 右键 / K | 格挡；在对方出手瞬间按下触发**弹反** |
| Shift | 闪避（有无敌帧，消耗身法） |
| Space | 跳跃（云海中为上升，Ctrl 下降） |
| Q / E / R | 三个功法技能 |
| Tab / 中键 | 锁定目标 |
| F | 交互：对话、采集、法台、摄魂 / 超度、降落 |
| H | 服用回元丹 |
| C | 修炼面板（打坐、突破、丹药、修习魔功 / 敛息 / 散功） |
| T | 御剑升空进入云海 |
| Esc | 菜单 |

### 建议体验路线

1. 青云山门：找传功长老领资粮 → 与林师兄论道切磋，练习闪避与弹反。
2. 按 C 打坐挂机，修为满后突破小境界；在炼气圆满时收集 3 株灵草，前往北侧法台接受心境试炼，晋升筑基。
3. 按 T 御剑升空，在云海中飞往【落霞谷】，击败血煞殿魔修（正道可超度亡魂、获得功德）。
4. 筑基后在修炼面板中【修习魔功】：体验修炼 ×1.5、摄魂、业力通缉；回到青云山门试试敛息伪装会不会被执法弟子识破。

## 美术管线（Blender → Godot）

```bash
cd art && ./build_assets.sh   # 需要 Blender 5.2+；输出到 game/assets/models/
```

角色不做蒙皮，而是按部件（Hips / Torso / Head / ArmL / ArmR / LegL / LegR / Robe）拆分并把原点放在关节处，
Godot 端由 `ProcAnim` 程序化驱动动作。材质只需在 Blender 中设置 Base Color，导入后由 `Toon.apply()` 统一替换为卡通材质；
材质名以 `glow_` 开头会自动发光。详见 `art/README.md`。

## 测试

```bash
./tools/run_tests.sh          # 单元 + 集成测试（修炼、魔修、存档、阵营、战斗机制、全部技能、地形）+ 各场景冒烟测试
./tools/screenshots.sh        # 在虚拟显示器中渲染各场景截图到 docs/screenshots/
```

`Debug` 自动化参数示例（玩家由 AI 托管）：

```bash
godot --path game -- --scene=region --region=luoxia --newgame --scenario=fight --quit-after=40
```

## 引擎说明

最初讨论使用 Unity 6。由于 Unity 需要账号许可证激活，无法在云端开发环境中编译和自动化测试，
经确认改用 **Godot 4.7**（开源、可无界面运行测试与截图，原生支持 glTF，三渲二着色器可移植）。
核心玩法代码与数据表（`RealmData`、`SkillBook`、`RegionDefs`）均为引擎无关的数据驱动设计，若后续迁回 Unity，
可按相同结构改写为 C#，Blender 资产（glTF/.blend）可直接复用。

## 下一步（M2 垂直切片）

- 联网：1v1 实时切磋（服务器权威状态同步 + 客户端预测）、道影离线镜像挑战
- 渡劫：九道天雷弹幕躲避关卡
- 更多流派（体修 / 法修 / 符阵 / 御兽）与骨骼动画替换程序化动画
- 妖界 / 魔界首个箱庭区域、宗门系统、移动端虚拟摇杆
