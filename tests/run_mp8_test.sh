#!/usr/bin/env bash
# Eight-instance WebRTC (Tube) multiplayer test for Snowball Street.
# 1 host + 7 clients join one lobby; the host drives every lobby mode,
# FFA / TDM / KOTH / CTF best-of-3 matches, co-op Santa Hunt (seed, waves,
# host death + respawn, freed rival view regression, Mall Santa boss + win),
# late-join rejection (lobby full and match running), a mid-match client
# leave and the host leaving to the main menu. All logs are scanned for
# SCRIPT ERROR / Parse Error / FAIL.
# Usage: tests/run_mp8_test.sh
set -u
GODOT="${GODOT:-/home/f1dg3t/.apps/Godot/Godot_v4.8-stable_linux.x86_64}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="${TMPDIR:-/tmp}"
DATA="$TMP/sb_mp8_data_$$"
LOG_DIR="$DATA/logs"
ACK_DIR="$DATA/acks"
FLAGS_DIR="$DATA/flags"
SESSION_FILE="$DATA/session.txt"
SCENE="res://tests/mp8_test.tscn"
cd "$ROOT" || exit 1
rm -rf "$DATA"
mkdir -p "$LOG_DIR" "$ACK_DIR" "$FLAGS_DIR"

HOST_PID=""
CLIENT_PIDS=()
cleanup() {
	rm -f "$SESSION_FILE"
}
trap cleanup EXIT

stdbuf -oL -eL timeout 420 "$GODOT" --headless --path . "$SCENE" -- \
	--role=host --session-file="$SESSION_FILE" --ack-dir="$ACK_DIR" --flags-dir="$FLAGS_DIR" \
	> "$LOG_DIR/host.log" 2>&1 &
HOST_PID=$!
sleep 2.0

for i in $(seq 1 7); do
	stdbuf -oL -eL timeout 400 "$GODOT" --headless --path . "$SCENE" -- \
		--role=client --index="$i" --session-file="$SESSION_FILE" --ack-dir="$ACK_DIR" --flags-dir="$FLAGS_DIR" \
		> "$LOG_DIR/client$i.log" 2>&1 &
	CLIENT_PIDS+=("$!")
	sleep 0.25
done

# Wait for the host to report the full 8-player lobby, then run the 9th
# player probe expecting the "lobby is full" rejection.
LATE_FULL_RC=1
for _ in $(seq 1 240); do
	[ -f "$FLAGS_DIR/late_full.flag" ] && break
	if [ -n "$HOST_PID" ] && ! kill -0 "$HOST_PID" 2>/dev/null; then break; fi
	sleep 0.25
done
if [ -f "$FLAGS_DIR/late_full.flag" ]; then
	stdbuf -oL -eL timeout 45 "$GODOT" --headless --path . "$SCENE" -- \
		--role=late --expect=full --session-file="$SESSION_FILE" \
		> "$LOG_DIR/late_full.log" 2>&1
	LATE_FULL_RC=$?
fi
echo "1" > "$ACK_DIR/late_full_done"

# Wait until the host's first match is live, then run the 9th player probe
# expecting the "already in a match" rejection.
LATE_MATCH_RC=1
for _ in $(seq 1 480); do
	[ -f "$FLAGS_DIR/late_match.flag" ] && break
	if [ -n "$HOST_PID" ] && ! kill -0 "$HOST_PID" 2>/dev/null; then break; fi
	sleep 0.25
done
if [ -f "$FLAGS_DIR/late_match.flag" ]; then
	stdbuf -oL -eL timeout 45 "$GODOT" --headless --path . "$SCENE" -- \
		--role=late --expect=match --session-file="$SESSION_FILE" \
		> "$LOG_DIR/late_match.log" 2>&1
	LATE_MATCH_RC=$?
fi
echo "1" > "$ACK_DIR/late_match_done"

wait "$HOST_PID"
HOST_RC=$?

# Give clients time to finish after the host exits; stop any stragglers so a
# failed run does not hang for minutes.
CLIENT_RCS=()
for idx in "${!CLIENT_PIDS[@]}"; do
	pid="${CLIENT_PIDS[$idx]}"
	waited=0
	while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt 120 ]; do
		sleep 0.5
		waited=$((waited + 1))
	done
	if kill -0 "$pid" 2>/dev/null; then
		kill "$pid" 2>/dev/null || true
		wait "$pid" 2>/dev/null
		CLIENT_RCS+=("124")
	else
		wait "$pid"
		CLIENT_RCS+=("$?")
	fi
done

echo "=== mp8 test logs ==="
for f in "$LOG_DIR"/*.log; do
	[ -f "$f" ] || continue
	echo "--- $(basename "$f") ---"
	grep -E "^(FAIL|==|MP8TEST)|SCRIPT ERROR|Parse Error|Trying to cast" "$f" | tail -n 60
done

SCAN_FAIL=0
for f in "$LOG_DIR"/*.log; do
	[ -f "$f" ] || continue
	if grep -qE "SCRIPT ERROR|Parse Error|^FAIL" "$f"; then
		echo "LOG FAILURE in $(basename "$f")"
		SCAN_FAIL=1
	fi
done
if [ ! -f "$LOG_DIR/late_full.log" ] || [ ! -f "$LOG_DIR/late_match.log" ]; then
	echo "missing late-join probe log"
	SCAN_FAIL=1
fi

ALL_RC_OK=0
[ "$HOST_RC" -eq 0 ] || ALL_RC_OK=1
for rc in "${CLIENT_RCS[@]}"; do
	[ "$rc" -eq 0 ] || ALL_RC_OK=1
done
[ "$LATE_FULL_RC" -eq 0 ] || ALL_RC_OK=1
[ "$LATE_MATCH_RC" -eq 0 ] || ALL_RC_OK=1

echo "host_exit=$HOST_RC client_exits=${CLIENT_RCS[*]} late_full_exit=$LATE_FULL_RC late_match_exit=$LATE_MATCH_RC scan_fail=$SCAN_FAIL"
if [ "$ALL_RC_OK" -eq 0 ] && [ "$SCAN_FAIL" -eq 0 ]; then
	echo "MP8 TEST PASSED"
	exit 0
fi
echo "MP8 TEST FAILED"
exit 1
