class_name PotgOverlay
extends CanvasLayer
## Full-screen "PLAY OF THE GAME" recap shown at the end of a round or game.
## A SubViewport plays the auto-generated highlight (10-30 s) over the result
## screen, with the title, the star's name and the reason. The replay's Phantom
## Camera cinematic direction is enabled for the recap so the camera cuts
## between tweened wide, close, action and dolly PhantomCamera3D shots around
## the highlight's star. A / Enter / click / B / Esc / Start skips it; when the
## clip ends it closes by itself and emits finished(skipped).

signal finished(skipped: bool)

const PERFECT_LOOP_HOLD := 0.55
const SKIP_GRACE := 0.12

var _replay: ReplayData
var _info: Dictionary = {}
var _playback: ReplayPlayback
var _viewport: SubViewport
var _clip_start := 0.0
var _clip_end := 0.0
var _hold := 0.0
var _done := false
var _elapsed := 0.0
var _title_label: Label
var _name_label: Label
var _reason_label: Label
var _timer_label: Label
var _skip_hint: Label
var _skip_button: Button
var _built := false
var _root: Control


func _ready() -> void:
	layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	if _root != null:
		UiScale.wrap_layer(self, _root)


func _build() -> void:
	if _built:
		return
	_built = true
	var root := Control.new()
	root.name = "PotgRoot"
	_root = root
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP

	# The replay picture.
	var container := SubViewportContainer.new()
	container.name = "Stage"
	root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.name = "ReplayViewport"
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_viewport)
	_playback = ReplayPlayback.new()
	_playback.name = "Playback"
	add_child(_playback)
	_playback.get_parent().remove_child(_playback)
	_viewport.add_child(_playback)

	# Cinematic bars and text.
	var top_bar := ColorRect.new()
	top_bar.color = Color(0.03, 0.06, 0.15, 0.78)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 196.0

	var bottom_bar := ColorRect.new()
	bottom_bar.color = Color(0.03, 0.06, 0.15, 0.78)
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_bar)
	bottom_bar.anchor_top = 1.0
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_top = -58.0

	_title_label = MenuStyle.label("PLAY OF THE GAME", 58, MenuStyle.SUNNY, MenuStyle.NAVY, 12, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_title_label)
	_title_label.anchor_right = 1.0
	_title_label.offset_top = 32.0
	_title_label.offset_bottom = 104.0
	_title_label.add_theme_constant_override("outline_size", 14)

	_name_label = MenuStyle.label("", 34, MenuStyle.WHITE, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_name_label)
	_name_label.anchor_right = 1.0
	_name_label.offset_top = 106.0
	_name_label.offset_bottom = 148.0

	_reason_label = MenuStyle.label("", 20, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_reason_label)
	_reason_label.anchor_right = 1.0
	_reason_label.offset_top = 152.0
	_reason_label.offset_bottom = 180.0

	_timer_label = MenuStyle.label("", 20, MenuStyle.WHITE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_LEFT)
	root.add_child(_timer_label)
	_timer_label.anchor_top = 1.0
	_timer_label.anchor_bottom = 1.0
	_timer_label.offset_left = 28.0
	_timer_label.offset_right = 620.0
	_timer_label.offset_top = -44.0
	_timer_label.offset_bottom = -12.0

	_skip_hint = MenuStyle.label("A / ENTER / CLICK: SKIP", 19, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_RIGHT)
	root.add_child(_skip_hint)
	_skip_hint.anchor_left = 1.0
	_skip_hint.anchor_top = 1.0
	_skip_hint.anchor_right = 1.0
	_skip_hint.anchor_bottom = 1.0
	_skip_hint.offset_left = -480.0
	_skip_hint.offset_right = -28.0
	_skip_hint.offset_top = -44.0
	_skip_hint.offset_bottom = -12.0

	# Full-screen invisible button: catches clicks, focuses for A / Enter and
	# keeps controller focus inside the recap.
	_skip_button = Button.new()
	_skip_button.name = "SkipButton"
	_skip_button.flat = true
	_skip_button.focus_mode = Control.FOCUS_ALL
	_skip_button.text = ""
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxEmpty.new()
		_skip_button.add_theme_stylebox_override(state, sb)
	_skip_button.pressed.connect(_skip)
	root.add_child(_skip_button)
	_skip_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Start the recap. info: {start, end, focus_peer, title, reason}.
func start(replay: ReplayData, info: Dictionary) -> void:
	if replay == null:
		_finish(true)
		return
	_replay = replay
	_info = info
	_done = false
	_hold = 0.0
	_elapsed = 0.0
	var duration := maxf(replay.duration, 0.0)
	var start_t := clampf(float(info.get("start", 0.0)), 0.0, duration)
	var end_t := clampf(float(info.get("end", minf(duration, start_t + 12.0))), start_t, minf(duration, start_t + 30.0))
	if end_t <= start_t:
		end_t = minf(duration, start_t + 10.0)
	_clip_start = start_t
	_clip_end = end_t
	var peer := int(info.get("focus_peer", replay.local_peer()))
	if replay.player_index(peer) < 0:
		peer = replay.local_peer()
	_playback.load_replay(replay)
	_playback.set_focus_peer(peer, false)
	_playback.set_camera_mode(ReplayPlayback.CamMode.PLAYER, false)
	# Directed Phantom Camera shots (orbit / close / action / dolly) with
	# PhantomCameraTween cuts for the Play of the Game.
	_playback.set_cinematic_enabled(true, true)
	_playback.speed = 1.0
	_playback.seek(_clip_start)
	_playback.playing = true
	var title := str(info.get("title", "PLAY OF THE GAME"))
	if title == "":
		title = "PLAY OF THE GAME"
	_title_label.text = title.to_upper()
	_name_label.text = "BY  " + replay.player_name(peer).to_upper()
	_reason_label.text = str(info.get("reason", "")).to_upper()
	if _root != null:
		UiModal.push(_root)
	if _skip_button != null:
		_skip_button.grab_focus.call_deferred()


func _process(delta: float) -> void:
	if _done or _playback == null or _replay == null:
		return
	_elapsed += delta
	if _elapsed > SKIP_GRACE:
		_skip_hint.modulate.a = 0.68 + 0.32 * sin(_elapsed * 5.0)
	if _hold <= 0.0 and _playback.time < _clip_end - 0.0001:
		var remaining := _clip_end - _playback.time
		_playback.playing = true
		_playback.advance(minf(delta, remaining))
		_playback.update_camera(delta, false)
		if _playback.time >= _clip_end - 0.0001:
			_playback.time = _clip_end
			_playback.playing = false
	else:
		_hold += delta
		_playback.update_camera(delta, false)
		if _hold >= PERFECT_LOOP_HOLD:
			_finish(false)
			return
	if _timer_label != null:
		_timer_label.text = "%s  •  %s / %s" % [_title_label.text, _fmt(_playback.time - _clip_start), _fmt(_clip_end - _clip_start)]


func _fmt(seconds: float) -> String:
	var tenths := int(round(maxf(0.0, seconds) * 10.0))
	return "%d:%02d.%d" % [int(tenths / 600), int(tenths / 10) % 60, tenths % 10]


func _unhandled_input(event: InputEvent) -> void:
	if not UiModal.is_top(_root):
		return
	if _done or _elapsed < SKIP_GRACE:
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_skip()


func _skip() -> void:
	if _done or _elapsed < SKIP_GRACE:
		return
	_finish(true)


## Public for tests: finish the recap now.
func skip_now() -> void:
	_finish(true)


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _playback != null:
		_playback.playing = false
	if _root != null:
		UiModal.pop(_root)
	finished.emit(skipped)
	queue_free()


func playback() -> ReplayPlayback:
	return _playback


func clip_end() -> float:
	return _clip_end


func clip_start() -> float:
	return _clip_start


func title_text() -> String:
	return _title_label.text if _title_label != null else ""


func is_done() -> bool:
	return _done


func _exit_tree() -> void:
	if _root != null:
		UiModal.pop(_root)
