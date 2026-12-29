#!/usr/bin/env bash
# Build the itch.io media for Snowball Street by running the real game.
#
#   bash tools/make_itch_media.sh
#
# Requirements: Godot 4.7.2, ffmpeg + ffprobe, python3 with Pillow (PIL), and
# ideally gamescope (Linux). gamescope gives the game a clean 1920x1080 display
# with no window manager, so desktop tiling rules cannot resize the window.
# Without gamescope the game runs on the current display and must be able to
# hold a 1920x1080 fullscreen window.
#
# Environment variables:
#   GODOT_BIN   Godot 4 binary (default: $GODOT, then "godot")
#   ITCH_WORK   working folder for logs and the raw recording
#               (default: /tmp/snowball_itch_media)
#   ITCH_OUT    output folder (default: <repo>/itch)
#
# Steps:
#   1. tools/itch_media.tscn --mode=shots   -> 1920x1080 PNGs (incl. a real
#      two-player WebRTC lobby; the driver starts tools/itch_guest.tscn)
#   2. tools/itch_media.tscn --mode=trailer with --write-movie (60 fps MJPEG)
#   3. tools/itch_post.py cuts the trailer at the log markers, upscales it to
#      1920x1080 60 fps H.264/AAC, makes the GIF and the cover, and copies the
#      curated screenshots into itch/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT_BIN="${GODOT_BIN:-${GODOT:-godot}}"
WORK="${ITCH_WORK:-/tmp/snowball_itch_media}"
OUT="${ITCH_OUT:-$ROOT/itch}"
SHOTS="$WORK/shots"
CFG="$WORK/cfg_home"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	echo "error: Godot binary not found: $GODOT_BIN (set GODOT_BIN)" >&2
	exit 1
fi
for tool in ffmpeg ffprobe python3; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		echo "error: missing tool: $tool" >&2
		exit 1
	fi
done

USE_GAMESCOPE=0
if [ "$(uname -s)" = "Linux" ] && command -v gamescope >/dev/null 2>&1; then
	USE_GAMESCOPE=1
fi

# Run the game with a throwaway user folder so the player's own settings,
# replays and mods are never touched. Uses timeout to cap each run when the
# timeout tool is installed (it is optional).
run_game() {
	local secs="$1"
	shift
	local cmd=()
	if command -v timeout >/dev/null 2>&1; then
		cmd=(timeout "$secs")
	fi
	if [ "$USE_GAMESCOPE" = "1" ]; then
		XDG_DATA_HOME="$CFG" ${cmd[@]+"${cmd[@]}"} gamescope -W 1920 -H 1080 -w 1920 -h 1080 -r 60 -- "$GODOT_BIN" "$@"
	else
		XDG_DATA_HOME="$CFG" ${cmd[@]+"${cmd[@]}"} "$GODOT_BIN" "$@"
	fi
}

echo "== work folder: $WORK"
rm -rf "$SHOTS" "$WORK/replays" "$WORK/highlights" "$CFG" "$WORK/trailer_raw.avi" "$WORK/trailer.log" "$WORK/shots.log" "$WORK/session.txt"
mkdir -p "$SHOTS" "$WORK/replays" "$WORK/highlights" "$OUT"

echo "== 1/3 screenshots (1920x1080)"
run_game 300 --path "$ROOT" res://tools/itch_media.tscn -- \
	--mode=shots --out="$SHOTS" --replays-dir="$WORK/replays" \
	--highlights-dir="$WORK/highlights" --session-file="$WORK/session.txt" \
	> "$WORK/shots.log" 2>&1 || true
if ! grep -q "ITCH MEDIA done fails=0" "$WORK/shots.log"; then
	echo "error: screenshot run failed; see $WORK/shots.log" >&2
	grep -E "ITCH MEDIA (FAIL|finished|done)" "$WORK/shots.log" >&2 || true
	exit 1
fi
grep -E "ITCH MEDIA (shot|done)" "$WORK/shots.log" | tail -n 20

echo "== 2/3 trailer recording (1280x720 60 fps Movie Maker, about 2 minutes)"
rm -rf "$WORK/replays" "$WORK/highlights" "$WORK/session.txt"
mkdir -p "$WORK/replays" "$WORK/highlights"
run_game 900 --path "$ROOT" --write-movie "$WORK/trailer_raw.avi" --fixed-fps 60 \
	res://tools/itch_media.tscn -- \
	--mode=trailer --replays-dir="$WORK/replays" \
	--highlights-dir="$WORK/highlights" --session-file="$WORK/session.txt" \
	> "$WORK/trailer.log" 2>&1 || true
if ! grep -q "ITCH MEDIA done fails=0" "$WORK/trailer.log"; then
	echo "error: trailer run failed; see $WORK/trailer.log" >&2
	grep -E "ITCH MEDIA (FAIL|finished|done)" "$WORK/trailer.log" >&2 || true
	exit 1
fi
grep -E "ITCH MEDIA (MARK|done)" "$WORK/trailer.log" | tail -n 8

echo "== 3/3 post-processing (trailer.mp4, gameplay.gif, cover.png, screenshots/)"
python3 "$ROOT/tools/itch_post.py" --work "$WORK" --shots "$SHOTS" --out "$OUT"

echo "== done: $OUT"
ls -la "$OUT"
