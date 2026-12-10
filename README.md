# 《六界问道》 v0.2 六界全开 · 手机触控版

> 三渲二 · 六界修仙 · 实时切磋 · 正魔抉择 · 手机/PC 双端操作 —— 一念成仙，一念成魔

## 📱 手机直接玩（无需安装 Godot）

- **安卓手机直接安装 APK（48 MB，已签名）**：[点击下载 `liujie-wendao-v0.2-android.apk`](https://github.com/DOUQIFENG/liujie-wendao/raw/gh-pages/liujie-wendao-v0.2-android.apk)（备用：[`douqifeng.github.io`](https://douqifeng.github.io/liujie-wendao/liujie-wendao-v0.2-android.apk)）
- **安卓 / iPhone 免安装网页直玩**：[打开《六界问道》网页版](https://douqifeng.github.io/liujie-wendao/)（建议 Wi-Fi 横屏打开）

本仓库是《六界问道》策划方案（见 `docs/六界问道_游戏策划方案_v0.1.docx`）的 **v0.2 完整原型**（已完成六界 7 大箱庭区域扩容与移动端触控适配）：

| 模块 | 内容 | 对应策划案 |
| --- | --- | --- |
| 美术管线 | Blender 5.2 Python 脚本程序化建模 → 17 套 `.blend` / `.glb` → Godot 4.7 三渲二卡通着色 + 反向外壳描边 | 第八章 |
| 六界全开放 | **人界**（青云山门·安全区 / 落霞谷·争斗区）、**妖界**（万妖青丘）、**冥界**（幽冥渡口）、**魔界**（九幽魔域）、**仙界**（上清仙宫）、**神界**（太初神墟），每区扩展至 360m × 360m 盆地箱庭；按 `T` 御剑升空在六界云海自由飞渡或点击右侧【六界导引】一键飞往 | 第二章 / 第七章 |
| 手机端触控 | 完整移动端触控层（虚拟摇杆 + 右屏滑屏旋转视角 + 攻/闪/挡/跳/锁/交互浮钮 + 点击 Q/E/R 技能卡 + 云海升降疾飞）；触屏自动开启，PC 可在 Esc 菜单手动切换；内置 Android / Web (HTML5 PWA) / Windows / Linux 导出预设 | 全平台适配 |
| 放置修炼与渡劫 | 修为自动增长、离线收益（12 小时 60%）、灵根、打坐 ×3、法台 ×1.5、境界贯通至真仙/太乙；大境界法台**心魔镜像实战 + 天道雷劫落雷**（魔修天雷更频更烈） | 第四章 |
| 实时战斗与流派 | 气血 / 真元 / 身法 / 护体四资源；三段连招、闪避无敌帧、**精准格挡弹反**、破防硬直、目标锁定；三套可切换功法：**正道剑修**（剑气斩/御剑突刺/万剑归宗）、**法修·天雷诀**（落雷术/护身雷盾/九天雷狱）、**魔修噬魂流**（血煞斩/摄魂爪/噬魂域） | 第五章 |
| 真实切磋 | 青云山门林师兄 & 仙界太白剑仙【论道切磋】公平模式（属性拉平，点到为止）——与 AI 同套动作判定，不拼大头数值 | 5.3 |
| 魔修生态与六界 NPC | 筑基入魔（修炼 ×1.5、5 秒魂离摄魂、魂晶、业力通缉、心魔反噬、正道坊市拒售、执法弟子与敛息识破）；**魔界九幽黑市**（不拒魔修、魂晶直兑、魔界修炼 ×1.3）、**冥界忘川摆渡人**（治魂伤、洗业力、冥界摄魂/超度 ×1.5）、**妖界青丘百草商** | 第六章 |

## 实机截图

| 标题界面（云海仙宫） | 青云山门（人界·安全区） |
| --- | --- |
| ![](docs/screenshots/01_title.png) | ![](docs/screenshots/02_qingyun_gate.png) |
| **论道切磋（实时对战·万剑归宗）** | **六界云海（御剑飞行 + 六界导引）** |
| ![](docs/screenshots/03_spar_combat.png) | ![](docs/screenshots/04_cloud_sea.png) |
| **落霞谷（人界·黄昏争斗区）** | **魔修实战（血煞噬魂流）** |
| ![](docs/screenshots/05_luoxia_sunset.png) | ![](docs/screenshots/06_demon_combat.png) |
| **万妖青丘（妖界·古林灵潭）** | **幽冥渡口（冥界·忘川摆渡）** |
| ![](docs/screenshots/07_yaojie_forest.png) | ![](docs/screenshots/08_mingjie_styx.png) |
| **九幽魔域（魔界·熔岩黑市）** | **上清仙宫（仙界·琉璃瑶池）** |
| ![](docs/screenshots/09_mojie_lava.png) | ![](docs/screenshots/10_xianjie_palace.png) |
| **太初神墟（神界·星辉古殿）** | **手机触控模式（虚拟摇杆 + 滑屏视角）** |
| ![](docs/screenshots/11_shenjie_ruins.png) | ![](docs/screenshots/12_mobile_touch.png) |

## 目录结构

```
liujie-wendao/
├── art/                     # 美术源文件（Blender 5.2）
│   ├── blender/gen_assets.py    # 程序化建模脚本（17 套模型）
│   ├── blender/lib_mesh.py      # BMesh 放样/扫掠/飞檐工具库
│   ├── blender/blend/*.blend    # 生成的 .blend 源文件
│   ├── previews/*.png           # 资产多视角预览渲染
│   └── build_assets.sh          # 一键重新生成所有模型
├── game/                    # Godot 4.7 工程
│   ├── project.godot            # 含移动端横屏、ETC2/ASTC、Mobile/Web 渲染配置
│   ├── export_presets.cfg       # Android / Web (HTML5) / Windows / Linux 导出预设
│   ├── assets/models/*.glb      # Blender 导出的模型
│   ├── assets/fonts/            # 思源黑体 SC、马善政楷书（OFL 授权）
│   ├── shaders/                 # toon / outline / water / cloud_sea
│   ├── scenes/                  # title / region / cloud_sea
│   ├── scripts/
│   │   ├── autoload/            # GameState、Router、Debug
│   │   ├── core/                # RealmData（炼气→太乙）、Toon、ModelLib
│   │   ├── combat/              # Fighter、ProcAnim、SkillBook、AIBrain、PlayerBrain、CameraRig、Projectile
│   │   ├── world/               # Region、RegionDefs（六界7区）、TerrainGen、CloudSea、SkyWorld
│   │   ├── ui/                  # Hud（含小地图雷达）、TouchControls（手机触控）、UiKit、Title
│   │   └── fx/                  # 战斗与天雷特效
│   └── tests/                   # 自动化测试（172 项单测 + 全场景冒烟）
├── docs/                    # 策划文档与实机截图
└── tools/                   # 自动化测试与截图脚本
```

## 运行与手机游玩指南

### 1. PC 运行
1. 安装 [Godot 4.7](https://godotengine.org/download)（标准版即可，无需 .NET）。
2. 用 Godot 打开 `game/project.godot`，按 `F5` 运行（Esc 菜单内可随时开关「手机触控模式」预览手感）。

### 2. 手机游玩（已内置虚拟摇杆与触控界面）
游戏已针对移动端完成横屏适配、虚拟摇杆、右屏滑屏视角、技能直点与导出预设配置（`game/export_presets.cfg`）：

- **安卓手机（APK 安装包）**：在 Godot 4.7 中选择 `项目 → 导出 → Android`，安装官方 Export Templates 与 Android SDK（JDK 17 + Android Studio SDK）后点击导出，生成 `liujie-wendao.apk` 传至手机安装即可（支持真机离线畅玩）。
- **安卓 / 苹果通用（HTML5 网页直玩）**：选择 `项目 → 导出 → Web (HTML5)` 导出静态网页，部署到 GitHub Pages 或任意支持 HTTPS 的静态空间，手机浏览器打开即玩（已开启 PWA 横屏全屏模式）。

### 操作说明（PC / 手机通用）

| 功能 | PC 按键 | 手机触控 |
| --- | --- | --- |
| 移动 / 视角 | `WASD` / 鼠标（滚轮缩放） | 左下虚拟摇杆 / 右侧滑屏旋转视角 |
| 普攻 / 格挡弹反 | 左键(`J`) / 右键(`K`) | 右下「攻」/ 按住「挡」 |
| 闪避 / 跳跃 / 锁定 | `Shift` / `Space` / `Tab` | 右下「闪」/「跳」/「锁定」 |
| 三个功法技能 | `Q` / `E` / `R` | 直接点击右下三个功法卡片 |
| 交互 / 摄魂 / 超度 / 降落 | `F` | 靠近时点击底部浮现的金色交互按钮 |
| 修炼 / 丹药 / 御剑升空 / 菜单 | `C` / `H` / `T` / `Esc` | 左上快捷按钮「修炼 / 丹药 / 御剑 / 菜单」 |
| 六界云海飞渡 | 飞行 + 点击右上【六界导引】 | 摇杆 +「升/降/疾飞」或直接点右上【六界导引】一键飞往 |

## 美术管线与测试

```bash
./art/build_assets.sh         # Blender 5.2 一键重建 17 套 .blend 与 .glb 模型
./tools/run_tests.sh          # 172 项单元/集成/模型测试 + 六界与触控全场景冒烟测试
./tools/screenshots.sh        # 无头渲染全部 12 张实机截图到 docs/screenshots/
```

## 引擎说明

最初讨论使用 Unity 6。由于 Unity 需要账号许可证激活，无法在云端环境中完成自动化编译、测试与实机渲染截图，经确认改用开源 **Godot 4.7**（支持 PC / Android / iOS / Web 跨平台导出，原生 glTF，三渲二着色器可移植）。核心数值与配置（`RealmData`、`SkillBook`、`RegionDefs`）与 Blender 资产（`.blend` / `.glb`）均保持跨引擎可复用。
