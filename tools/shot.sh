#!/usr/bin/env bash
# Render a screenshot of the game offscreen (gamescope headless backend) so nothing pops up on the
# user's desktop. usage: tools/shot.sh <scene> <out.png> [extra user args...]
set -u
SCENE=${1:-res://tools/shot.tscn}
OUT=${2:-/home/matt/.hermes/cache/scratch/shot.png}
shift 2 || true
PROJ=/home/matt/Projects/moba
GODOT=/home/matt/Applications/Godot_v4.8-stable_linux.x86_64
LOG=${SHOT_LOG:-/home/matt/.hermes/cache/scratch/godot-shot.log}
rm -f "$OUT"
timeout 150 gamescope --backend headless -W 1920 -H 1080 -w 1920 -h 1080 -- \
  "$GODOT" --path "$PROJ" --resolution 1920x1080 "$SCENE" -- --out="$OUT" "$@" > "$LOG" 2>&1
grep -E "ERROR|SCRIPT|Parse|built|saved|WARNING|error" "$LOG" | grep -vE "radv is not|wlr|gamescope|xwm|vblank|pipewire|Xwayland|xkbcomp|steam" | head -40
ls -la "$OUT" 2>/dev/null || { echo "NO SCREENSHOT"; tail -30 "$LOG"; }
