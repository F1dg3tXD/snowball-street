#!/usr/bin/env bash
# Two-process WebRTC (Tube addon) multiplayer test for Snowball Street, plus a
# late-join probe. The host writes its 5-character session ID to a temp file;
# the client and the late joiner read that ID and join with it.
# Usage: tests/run_mp_test.sh [shots_dir]
#   shots_dir  optional folder; when set, the client runs windowed (DISPLAY)
#              and saves screenshots of the multiplayer match there.
set -u
GODOT="${GODOT:-/home/f1dg3t/.apps/Godot/Godot_v4.7.2-stable_linux.x86_64}"
SHOTS="${1:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="${TMPDIR:-/tmp}"
HOST_LOG="$TMP/sb_mp_host.log"
CLIENT_LOG="$TMP/sb_mp_client.log"
LATE_LOG="$TMP/sb_mp_late.log"
FLAG="$TMP/sb_mp_ready_$$.flag"
SESSION_FILE="$TMP/sb_mp_session_$$.txt"
DATA="$TMP/sb_mp_data_$$"
HOST_REPLAYS="$DATA/host_replays"
HOST_MODS="$DATA/host_mods"
CLIENT_MODS="$DATA/client_mods"
LATE_MODS="$DATA/late_mods"
cd "$ROOT" || exit 1
rm -f "$FLAG" "$SESSION_FILE"
rm -rf "$DATA"
mkdir -p "$HOST_REPLAYS" "$HOST_MODS/mp_fort" "$HOST_MODS/mp_fort_bad" "$CLIENT_MODS/mp_fort_bad" "$LATE_MODS"
# Host-only mod map: a copy of the example arena under a fresh folder name.
cp mods/example_arena/map.gd mods/example_arena/arena.tscn mods/example_arena/preview.png "$HOST_MODS/mp_fort/"
sed -i 's/const MapName = "Snow Fort Arena"/const MapName = "MP Fort"/' "$HOST_MODS/mp_fort/map.gd"
# Same-id mismatch test: host and client both have mp_fort_bad, with different map.gd files.
cp mods/example_arena/map.gd mods/example_arena/arena.tscn mods/example_arena/preview.png "$HOST_MODS/mp_fort_bad/"
sed -i 's/const MapName = "Snow Fort Arena"/const MapName = "MP Fort Host"/' "$HOST_MODS/mp_fort_bad/map.gd"
cp mods/example_arena/map.gd mods/example_arena/arena.tscn mods/example_arena/preview.png "$CLIENT_MODS/mp_fort_bad/"
sed -i 's/const MapName = "Snow Fort Arena"/const MapName = "MP Fort Old"/' "$CLIENT_MODS/mp_fort_bad/map.gd"
MP_ARGS="--replays-dir=$DATA/replays --highlights-dir=$DATA/highlights"

stdbuf -oL -eL timeout 200 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=host --session-file="$SESSION_FILE" --ready-flag="$FLAG" --mods-dir="$HOST_MODS" --replays-dir="$HOST_REPLAYS" --highlights-dir="$DATA/host_highlights" > "$HOST_LOG" 2>&1 &
HOST_PID=$!
sleep 2.5
if [ -n "$SHOTS" ]; then
	mkdir -p "$SHOTS"
	DISPLAY="${DISPLAY:-:0}" stdbuf -oL -eL timeout 200 "$GODOT" --path . res://tests/mp_test.tscn -- --role=client --session-file="$SESSION_FILE" --shots="$SHOTS" --mods-dir="$CLIENT_MODS" --replays-dir="$DATA/client_replays" --highlights-dir="$DATA/client_highlights" > "$CLIENT_LOG" 2>&1 &
else
	stdbuf -oL -eL timeout 200 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=client --session-file="$SESSION_FILE" --mods-dir="$CLIENT_MODS" --replays-dir="$DATA/client_replays" --highlights-dir="$DATA/client_highlights" > "$CLIENT_LOG" 2>&1 &
fi
CLIENT_PID=$!

# Wait until the host reports that the match is live, then start a late joiner.
for _ in $(seq 1 200); do
	[ -f "$FLAG" ] && break
	sleep 0.25
done
rm -f "$FLAG"
stdbuf -oL -eL timeout 60 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=late --session-file="$SESSION_FILE" --mods-dir="$LATE_MODS" --replays-dir="$DATA/late_replays" --highlights-dir="$DATA/late_highlights" > "$LATE_LOG" 2>&1 &
LATE_PID=$!

wait "$HOST_PID"; HOST_RC=$?
wait "$CLIENT_PID"; CLIENT_RC=$?
wait "$LATE_PID"; LATE_RC=$?
rm -f "$SESSION_FILE"

echo "--- host ($HOST_LOG) ---"
grep -E "^(FAIL|==|MPTEST|SCRIPT ERROR)|Parse Error" "$HOST_LOG"
echo "--- client ($CLIENT_LOG) ---"
grep -E "^(FAIL|==|MPTEST|SCRIPT ERROR)|Parse Error" "$CLIENT_LOG"
echo "--- late ($LATE_LOG) ---"
grep -E "^(FAIL|==|MPTEST|SCRIPT ERROR)|Parse Error" "$LATE_LOG"
echo "host_exit=$HOST_RC client_exit=$CLIENT_RC late_exit=$LATE_RC"
if [ "$HOST_RC" -eq 0 ] && [ "$CLIENT_RC" -eq 0 ] && [ "$LATE_RC" -eq 0 ]; then
	echo "MP TEST PASSED"
	exit 0
fi
echo "MP TEST FAILED"
exit 1
