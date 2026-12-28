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
cd "$ROOT" || exit 1
rm -f "$FLAG" "$SESSION_FILE"

stdbuf -oL -eL timeout 150 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=host --session-file="$SESSION_FILE" --ready-flag="$FLAG" > "$HOST_LOG" 2>&1 &
HOST_PID=$!
sleep 2.5
if [ -n "$SHOTS" ]; then
	mkdir -p "$SHOTS"
	DISPLAY="${DISPLAY:-:0}" stdbuf -oL -eL timeout 150 "$GODOT" --path . res://tests/mp_test.tscn -- --role=client --session-file="$SESSION_FILE" --shots="$SHOTS" > "$CLIENT_LOG" 2>&1 &
else
	stdbuf -oL -eL timeout 150 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=client --session-file="$SESSION_FILE" > "$CLIENT_LOG" 2>&1 &
fi
CLIENT_PID=$!

# Wait until the host reports that the match is live, then start a late joiner.
for _ in $(seq 1 100); do
	[ -f "$FLAG" ] && break
	sleep 0.25
done
rm -f "$FLAG"
stdbuf -oL -eL timeout 60 "$GODOT" --headless --path . res://tests/mp_test.tscn -- --role=late --session-file="$SESSION_FILE" > "$LATE_LOG" 2>&1 &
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
