#!/bin/bash
# 《六界问道》自动化测试：脚本加载检查 + 单元/集成测试 + 各场景冒烟测试（AI 托管玩家）
# 用法：GODOT=/path/to/godot ./tools/run_tests.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/tools/godot}"
cd "$ROOT/game"
FAIL=0

echo "== 导入资源"
timeout 300 "$GODOT" --headless --path . --import >/dev/null 2>&1

check_log() { # $1 = name, $2 = log
  local name="$1"; local log="$2"
  if echo "$log" | grep -q "SCRIPT ERROR"; then
    echo "  ✗ $name"; echo "$log" | grep -A3 "SCRIPT ERROR" | head -20; FAIL=1
  else
    echo "  ✓ $name"
  fi
  echo "$log" | grep -E "^T=|SCENARIO|TESTS|CHECKED" | tail -${TAIL:-2} | sed 's/^/    /'
}

echo "== 脚本加载检查"
OUT=$(timeout 60 "$GODOT" --headless --path . res://tests/check_scripts.tscn 2>&1)
check_log "check_scripts" "$OUT"

echo "== 单元 / 集成测试"
OUT=$(timeout 300 "$GODOT" --headless --path . res://tests/test_runner.tscn 2>&1)
check_log "test_runner" "$OUT"
echo "$OUT" | grep -q "TESTS PASSED" || FAIL=1

echo "== 场景冒烟测试"
smoke() { local name=$1; shift; local log; log=$(timeout 120 "$GODOT" --headless --path . -- "$@" 2>&1); check_log "$name" "$log"; }
smoke "标题" --scene=title --quit-after=3
smoke "云海" --scene=cloud --quit-after=4
smoke "青云山门(人界)" --scene=region --region=qingyun --newgame --quit-after=4
smoke "万妖青丘(妖界)" --scene=region --region=yaojie --newgame --quit-after=4
smoke "幽冥渡口(冥界)" --scene=region --region=mingjie --newgame --quit-after=4
smoke "九幽魔域(魔界)" --scene=region --region=mojie --newgame --quit-after=4
smoke "上清仙宫(仙界)" --scene=region --region=xianjie --newgame --quit-after=4
smoke "太初神墟(神界)" --scene=region --region=shenjie --newgame --quit-after=4
smoke "手机触控模式" --scene=region --region=qingyun --newgame --touch=1 --quit-after=4
smoke "夜雨雷电光影" --scene=region --region=qingyun --newgame --time=night --weather=storm --quit-after=4
smoke "界内自由御剑飞行" --scene=region --region=qingyun --newgame --scenario=fly --quit-after=4
smoke "论道切磋" --scene=region --region=qingyun --newgame --scenario=spar --quit-after=26
smoke "心境试炼(天雷渡劫)" --scene=region --region=qingyun --newgame --scenario=trial --quit-after=30
smoke "落霞谷战斗(正道)" --scene=region --region=luoxia --newgame --scenario=fight --quit-after=36
smoke "落霞谷战斗(魔修摄魂)" --scene=region --region=luoxia --newgame --scenario=demon --quit-after=36
smoke "交互大地图(2400m)" --scene=region --region=qingyun --newgame --scenario=world_map --quit-after=4
smoke "专属洞府灵田" --scene=region --region=qingyun --newgame --scenario=cave --quit-after=4
smoke "九霄天雷实景渡劫" --scene=region --region=qingyun --newgame --scenario=tribulation --quit-after=6
smoke "野外妖兽与本命法宝光环" --scene=region --region=yaojie --newgame --scenario=beast --quit-after=6
smoke "2400m外环万剑古冢聚落" --scene=region --region=qingyun --newgame --scenario=sword_tomb --quit-after=5
smoke "六界悬赏榜委托" --scene=region --region=qingyun --newgame --scenario=bounty --quit-after=4

if [ $FAIL -eq 0 ]; then echo "ALL GREEN"; else echo "SOME CHECKS FAILED"; fi
exit $FAIL
