#!/usr/bin/env bash
# 《六界问道》自动化渲染截图脚本（支持无头 Linux via xvfb-run + Mesa OpenGL3/Vulkan）
# 用法：GODOT=/path/to/godot ./tools/screenshots.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/tools/godot}"
OUT="$ROOT/docs/screenshots"
DRIVER="${RENDER_DRIVER:-opengl3}"
mkdir -p "$OUT"

run_shot() {
  local name="$1"; shift
  local target="$OUT/$name.png"
  echo "==> Capturing $name -> $target"
  rm -f "$target"
  if command -v xvfb-run >/dev/null 2>&1 && [ -z "${DISPLAY:-}" ]; then
    timeout 180 xvfb-run -a -s "-screen 0 1600x900x24" \
      "$GODOT" --audio-driver Dummy --rendering-driver "$DRIVER" --path "$ROOT/game" -- "$@" --shot="$target" 2>&1 | grep -E "SHOT_SAVED|SCRIPT ERROR|ERROR:" || true
  else
    timeout 180 "$GODOT" --audio-driver Dummy --rendering-driver "$DRIVER" --path "$ROOT/game" -- "$@" --shot="$target" 2>&1 | grep -E "SHOT_SAVED|SCRIPT ERROR|ERROR:" || true
  fi
  if [ ! -f "$target" ]; then
    echo "  ✗ Failed to save $target" >&2
    return 1
  fi
  echo "  ✓ Saved $target ($(du -h "$target" | cut -f1))"
}

run_shot "01_title"               --scene=title --shot-delay=2.5
run_shot "02_qingyun_gate"        --scene=region --region=qingyun --newgame --shot-delay=2.5
run_shot "03_spar_combat"         --scene=region --region=qingyun --newgame --scenario=spar --shot-delay=5.0
run_shot "04_cloud_sea"           --scene=cloud --region=qingyun --newgame --xinfa=qingyun_yinqi --shot-delay=2.5
run_shot "05_luoxia_sunset"       --scene=region --region=luoxia --newgame --shot-delay=2.5
run_shot "06_demon_combat"        --scene=region --region=luoxia --newgame --scenario=demon --shot-delay=5.5
run_shot "07_yaojie_forest"       --scene=region --region=yaojie --newgame --shot-delay=2.5
run_shot "08_mingjie_styx"        --scene=region --region=mingjie --newgame --shot-delay=2.5
run_shot "09_mojie_lava"          --scene=region --region=mojie --newgame --shot-delay=2.5
run_shot "10_xianjie_palace"      --scene=region --region=xianjie --newgame --shot-delay=2.5
run_shot "11_shenjie_ruins"       --scene=region --region=shenjie --newgame --shot-delay=2.5
run_shot "12_mobile_touch"        --scene=region --region=qingyun --newgame --touch=1 --shot-delay=2.5
run_shot "13_qingyun_night_storm" --scene=region --region=qingyun --newgame --time=night --weather=storm --shot-delay=2.8
run_shot "14_opening_story"       --scene=region --region=qingyun --newgame --story=1 --shot-delay=2.5
run_shot "15_codex_panel"         --scene=region --region=qingyun --newgame --panel=1 --shot-delay=2.5
run_shot "16_sword_flight"        --scene=region --region=qingyun --newgame --scenario=fly --treasure=taibai_sword --refine=4 --shot-delay=2.5
run_shot "17_world_map"           --scene=region --region=qingyun --newgame --scenario=world_map --shot-delay=2.5
run_shot "18_cave_panel"          --scene=region --region=qingyun --newgame --scenario=cave --shot-delay=2.5
run_shot "19_tribulation"         --scene=region --region=qingyun --newgame --scenario=tribulation --shot-delay=3.2
run_shot "20_beast_and_halo"      --scene=region --region=yaojie --newgame --scenario=beast --treasure=taibai_sword --refine=5 --shot-delay=3.8
run_shot "21_sword_tomb_poi"      --scene=region --region=qingyun --newgame --scenario=sword_tomb --shot-delay=2.5
run_shot "22_bounty_board"        --scene=region --region=qingyun --newgame --scenario=bounty --shot-delay=2.5

echo "==> All screenshots saved in $OUT"
