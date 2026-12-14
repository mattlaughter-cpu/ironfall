#!/usr/bin/env bash
# usage: nettest.sh <seconds> [extra host args]   (host + razor + longbow friends, headless)
cd "$(dirname "$0")/.."
S=${1:-60}; shift
OUT=${OUT:-/tmp/ironfall-nettest}; mkdir -p "$OUT"
(timeout $((S+60)) godot --headless --path . -- --host --expect=2 "$@" --hero=deadeye --botplayer --timescale=1 --simtest=$S --reportevery=20 > $OUT/net_host.log 2>&1 &)
sleep 5
(timeout $((S+40)) godot --headless --path . -- --join=127.0.0.1 --hero=razor --timescale=1 --simtest=$((S-10)) --reportevery=20 > $OUT/net_c1.log 2>&1 &)
sleep 2
timeout $((S+40)) godot --headless --path . -- --join=127.0.0.1 --hero=longbow --timescale=1 --simtest=$((S-30)) --reportevery=20 > $OUT/net_c2.log 2>&1
sleep 40
for f in host c1 c2; do echo "== $f"; grep -aE 'SCRIPT ERROR|Parse|CLIENT VIEW|^\[t=|FAILED|LOST|MTU' $OUT/net_$f.log | sed -E 's/\| B.*//' | cut -c1-170; done
