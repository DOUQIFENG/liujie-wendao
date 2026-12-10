#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BLENDER="${BLENDER:-$(command -v blender || echo "$HOME/tools/blender-5.2.5-linux-x64/blender")}"

if [ ! -x "$BLENDER" ]; then
  echo "ERROR: Blender executable not found at $BLENDER (set BLENDER=/path/to/blender)" >&2
  exit 1
fi

echo "==> Generating 3D assets (.blend + .glb) with $BLENDER"
"$BLENDER" -b --factory-startup -P "$ROOT/art/blender/gen_assets.py" -- "$@"
"$BLENDER" -b --factory-startup -P "$ROOT/art/blender/gen_extra_chars.py" -- "$@"
"$BLENDER" -b --factory-startup -P "$ROOT/art/blender/gen_realm_assets.py" -- "$@"
"$BLENDER" -b --factory-startup -P "$ROOT/art/blender/gen_scene_props.py" -- "$@"

if [ "${RENDER_PREVIEWS:-0}" = "1" ]; then
  echo "==> Rendering Workbench previews"
  if command -v xvfb-run >/dev/null 2>&1 && [ -z "${DISPLAY:-}" ]; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$BLENDER" -b --factory-startup -P "$ROOT/art/blender/render_previews.py" -- --views 3q,front --size 640x480
  else
    "$BLENDER" -b --factory-startup -P "$ROOT/art/blender/render_previews.py" -- --views 3q,front --size 640x480
  fi
fi

echo "==> Done. Exported .glb files to $ROOT/game/assets/models/"
