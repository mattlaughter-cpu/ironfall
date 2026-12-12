#!/usr/bin/env bash
# Run the game offscreen with its audio routed into a private null sink (nothing plays on the
# speakers) and record what it outputs. usage: tools/record_audio.sh <out.wav> [shot.sh user args...]
set -u
OUT=${1:-/home/matt/.hermes/cache/scratch/rec.wav}
shift || true
S=/home/matt/.hermes/cache/scratch
MOD=$(pactl load-module module-null-sink sink_name=ironfall_test)
parec -d ironfall_test.monitor --format=s16le --rate=44100 --channels=2 > "$S/rec.raw" &
RP=$!
PULSE_SINK=ironfall_test /home/matt/Projects/moba/tools/shot.sh res://scenes/main.tscn "$S/rec_shot.png" "$@" | tail -1
kill "$RP" 2>/dev/null
wait "$RP" 2>/dev/null
pactl unload-module "$MOD"
ffmpeg -v error -y -f s16le -ar 44100 -ac 2 -i "$S/rec.raw" "$OUT"
rm -f "$S/rec.raw"
echo "recorded $(ffprobe -v quiet -show_entries format=duration -of csv=p=0 "$OUT") s -> $OUT"
