class_name HighlightRenderer
extends Node
## Renders a short highlight clip from a ReplayData into an AVI (MJPEG) video.
##
## Rules (see the round 6 request):
##   - Only highlights can be rendered: a clip is at most 30 seconds long.
##     A full replay longer than 30 s is rejected before any frame is drawn.
##   - Up to 1080p (1920x1080) at up to 60 fps.
##   - Not available on the web version (validate_clip explains why).
## Frames are drawn by the same ReplayPlayback used by the in-game viewer in a
## private SubViewport, grabbed with get_image() and JPEG-encoded into an
## AviWriter file under user://highlights (or a chosen path).

signal progress(frame: int, total: int)
signal finished(result: Dictionary)

const MAX_SECONDS := 30.0
const MAX_WIDTH := 1920
const MAX_HEIGHT := 1080
const MAX_FPS := 60
const MIN_SECONDS := 0.4
## Preset sizes offered by the viewer (720p / 1080p, 30 / 60 fps).
const PRESETS: Array[Array] = [
	["720p 30 fps", 1280, 720, 30],
	["720p 60 fps", 1280, 720, 60],
	["1080p 30 fps", 1920, 1080, 30],
	["1080p 60 fps", 1920, 1080, 60],
]

var cancel_requested := false
var rendering := false


func is_web() -> bool:
	return OS.has_feature("web")


## Returns "" when the clip settings are allowed, otherwise the reason.
func validate_clip(start: float, end: float, width: int, height: int, fps: int, is_web: bool = false) -> String:
	if is_web:
		return "Video rendering is not available in the web version. Use Save Replay to download the replay file instead."
	var length := end - start
	if length < MIN_SECONDS - 0.001:
		return "The clip is too short. Mark In and Mark Out at least 0.4 s apart."
	if length > MAX_SECONDS + 0.001:
		return "Only highlights up to %d seconds can be rendered. Shorten the clip with Mark In / Mark Out (a full replay cannot be rendered)." % int(MAX_SECONDS)
	if fps <= 0 or fps > MAX_FPS:
		return "Clips can be rendered at up to %d fps." % MAX_FPS
	if width <= 0 or height <= 0:
		return "Invalid video size."
	if width > MAX_WIDTH or height > MAX_HEIGHT:
		return "Clips can be rendered at up to 1080p (%dx%d)." % [MAX_WIDTH, MAX_HEIGHT]
	if width % 2 != 0 or height % 2 != 0:
		return "Video width and height must be even numbers."
	return ""


func default_output_path(replay_id: String, height: int, fps: int) -> String:
	var dir_path := ReplayStore.highlights_dir()
	ReplayStore.ensure_dir(dir_path)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_").replace(" ", "_")
	var safe_id := replay_id if replay_id != "" else "replay"
	return dir_path.path_join("highlight_%s_%s_%dp%d.avi" % [safe_id, stamp, height, fps])


## Render the clip [start, end] of `replay` to an AVI file. Await the returned
## Dictionary: {ok, path, frames, error, cancelled}. `focus_peer` picks the
## player the camera follows (-1 = replay's local player).
func render(replay: ReplayData, start: float, end: float, width: int, height: int, fps: int, focus_peer: int = -1, out_path: String = "") -> Dictionary:
	if rendering:
		return {"ok": false, "path": "", "frames": 0, "error": "A clip is already rendering.", "cancelled": false}
	var reason := validate_clip(start, end, width, height, fps, is_web())
	if reason != "":
		return {"ok": false, "path": "", "frames": 0, "error": reason, "cancelled": false}
	if replay == null or replay.duration <= 0.0:
		return {"ok": false, "path": "", "frames": 0, "error": "No replay loaded.", "cancelled": false}
	rendering = true
	cancel_requested = false
	var length := clampf(end, 0.0, replay.duration) - clampf(start, 0.0, replay.duration)
	if length < MIN_SECONDS:
		rendering = false
		return {"ok": false, "path": "", "frames": 0, "error": "The clip is outside the replay.", "cancelled": false}
	var clip_start := clampf(start, 0.0, replay.duration)
	var total_frames := maxi(1, int(round(length * float(fps))))
	var target := out_path
	if target == "":
		target = default_output_path(replay.replay_id, height, fps)
		if target == "":
			rendering = false
			return {"ok": false, "path": "", "frames": 0, "error": "Could not create the highlights folder.", "cancelled": false}
		ReplayStore.ensure_dir(target.get_base_dir())
	var avi := AviWriter.new()
	if not avi.open(target, width, height, fps):
		rendering = false
		return {"ok": false, "path": "", "frames": 0, "error": avi.error, "cancelled": false}

	var vp := SubViewport.new()
	vp.name = "RenderViewport"
	vp.size = Vector2i(width, height)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(vp)
	var playback := ReplayPlayback.new()
	playback.name = "RenderPlayback"
	playback.process_mode = Node.PROCESS_MODE_ALWAYS
	vp.add_child(playback)
	playback.load_replay(replay)
	var peer := focus_peer
	if peer < 0 or replay.player_index(peer) < 0:
		peer = replay.local_peer()
	playback.set_focus_peer(peer, false)
	playback.set_camera_mode(ReplayPlayback.CamMode.PLAYER, false)
	# Highlight clips render with the directed Phantom Camera shots, picked
	# deterministically from the clip's replay time.
	playback.set_cinematic_enabled(true, true)
	playback.seek(clip_start)
	playback.playing = false

	var result := {"ok": true, "path": target, "frames": 0, "error": "", "cancelled": false}
	var fixed_dt := 1.0 / float(fps)
	for i in total_frames:
		if cancel_requested:
			result = {"ok": false, "path": "", "frames": i, "error": "Rendering cancelled.", "cancelled": true}
			break
		playback.update_camera(0.0, true)
		# Let the viewport render this frame, then grab it.
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image() if vp.get_texture() != null else null
		if img == null or img.is_empty():
			result = {"ok": false, "path": "", "frames": i, "error": "The video renderer could not read a frame (is a display available?).", "cancelled": false}
			break
		if img.get_width() != width or img.get_height() != height:
			img.resize(width, height, Image.INTERPOLATE_BILINEAR)
		if img.get_format() != Image.FORMAT_RGB8:
			img.convert(Image.FORMAT_RGB8)
		var jpeg := img.save_jpg_to_buffer(0.86)
		if jpeg.is_empty() or not avi.add_frame(jpeg):
			result = {"ok": false, "path": "", "frames": i, "error": "Could not encode a video frame.", "cancelled": false}
			break
		progress.emit(i + 1, total_frames)
		if i < total_frames - 1:
			playback.step_fixed(fixed_dt)
		await get_tree().process_frame
	avi.close()
	if vp != null and is_instance_valid(vp):
		vp.queue_free()
	if not bool(result.get("ok", false)):
		# Do not leave a broken partial clip behind.
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
	result["frames"] = mini(int(result.get("frames", 0)), total_frames)
	if bool(result.get("ok", false)):
		result["frames"] = total_frames
	rendering = false
	finished.emit(result)
	return result
