# 《六界问道》Blender 3D 美术资产管线

本目录包含项目全部 17 套三渲二（风格化仙侠）3D 资产的 Blender 程序化建模脚本、源文件（`.blend`）及预览图渲染脚本。

## 目录结构

- `blender/lib_mesh.py` — BMesh 几何工具库（放样 loft、扫掠 sweep、屋檐曲面、色板材质、自动分面平滑与硬边标记）
- `blender/gen_assets.py` — 全部 17 套模型生成脚本，同时保存 `.blend` 源文件与导出 `.glb`
- `blender/render_previews.py` — 重新导入 `.glb` 并用 Workbench 引擎渲染多视角预览图
- `blender/blend/*.blend` — 可直接在 Blender 中打开微调或重做的源文件
- `previews/*.png` — 资产多视角预览图
- `build_assets.sh` — 一键重建脚本

## 资产清单（17 套）

| 资产名 | 类别 | 说明 |
|---|---|---|
| `cultivator_sword` | 角色 | 青衫正道剑修（层级节点：`Root > Hips > Torso/Robe/LegL/LegR`, `Torso > Head > Hair`, `ArmL > HandL`, `ArmR > HandR`） |
| `demon_cultivator` | 角色 | 玄红魔修（同层级骨架节点，高领魔袍、角冠发饰） |
| `flying_sword` | 武器 | 青玉灵纹飞剑（刃沿 +Y 方向导出为 Godot -Z） |
| `demon_blade` | 武器 | 血煞长刀 |
| `pine_tree` | 植被 | 迎客古松 |
| `tree_round` | 植被 | 圆冠灵树 |
| `rock_a` / `rock_b` | 山石 | 风格化阶梯岩 / 锋石 |
| `grass_tuft` | 植被 | 草丛 |
| `pavilion` | 建筑 | 翘角飞檐观景亭 |
| `paifang_gate` | 建筑 | 宗门山门牌坊 |
| `stone_lantern` | 道具 | 发光灵石灯柱 |
| `karst_peak` | 远景 | 喀斯特峻峰 |
| `floating_island` | 云海 | 悬空仙岛（含亭阁与孤松） |
| `cloud_puff` | 云海 | 体积云团 |
| `soul_wisp` | 特效 | 灵魄/魂火 |
| `altar_breakthrough` | 场景 | 八卦突破法台（含发光灵柱与蒲团） |

## 坐标与材质约定（跨引擎兼容）

- **朝向**：Blender `-Y` 为正面、`+Z` 向上 → glTF 导出后自动转为 Godot `+Z` 正面、`+Y` 向上（同样可直接导入 Unity / Unreal）。
- **材质命名**：`glow_*` 前缀材质在游戏内会被 `Toon.apply()` 自动识别为自发光材质（灯芯、法阵、剑芒、灵魄）；其余材质转为三阶卡通光照（Toon Shader）并附加反面描边（Outline Shader）。
- **层级枢纽**：角色采用独立部件节点与准确关节原点，支持程序化骨骼动作与挂点（`HandR` 持剑/刀）。

## 重新生成资产

```bash
# 全部重建
./art/build_assets.sh

# 仅重建单个资产
./art/build_assets.sh --only cultivator_sword,flying_sword

# 重建并渲染预览图
RENDER_PREVIEWS=1 ./art/build_assets.sh
```
