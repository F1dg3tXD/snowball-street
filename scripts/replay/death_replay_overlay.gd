class_name DeathReplayOverlay
extends CanvasLayer
## "HOW YOU DIED" recap shown when a multiplayer player goes down. A short
## clip of the last seconds before the knockout (ReplayRecorder.build_clip)
## plays in a SubViewport from the player's chest camera while the 10 s respawn
## timer runs.
##
## The replay can always be skipped (A / Enter / click). The respawn timer is
## only skippable in a 1v1 / two-player match (respawn_skippable): skipping
## then respawns at once. With more than two players the skip only closes the
## replay and the respawn timer keeps running (DOWN banner counts it down).

signal finished(skipped: bool, respawn_now: bool)

const END_HOLD := 0.75
const SKIP_GRACE := 0.12

var _replay: ReplayData
var _info: Dictionary = {}
var _playback: ReplayPlayback
var _viewport: SubViewport
var _clip_end := 0.0
var _hold := 0.0
var _done := false
var _elapsed := 0.0
var _respawn_skippable := false
var _respawn_left := 0.0
var _title_label: Label
var _respawn_label: Label
var _skip_hint: Label
var _skip_button: Button
var _root: Control
var _built := false


func _ready() -> void:
	layer = 39
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	if _root != null:
		UiScale.wrap_layer(self, _root)


func _build() -> void:
	if _built:
		return
	_built = true
	_root = Control.new()
	_root.name = "DeathReplayRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var container := SubViewportContainer.new()
	container.name = "Stage"
	_root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.name = "DeathReplayViewport"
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

	var top_bar := ColorRect.new()
	top_bar.color = Color(0.17, 0.03, 0.08, 0.82)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top_bar)
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 128.0

	var bottom_bar := ColorRect.new()
	bottom_bar.color = Color(0.03, 0.06, 0.15, 0.84)
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom_bar)
	bottom_bar.anchor_top = 1.0
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_top = -62.0

	_title_label = MenuStyle.label("HOW YOU DIED", 56, Color("ff8fa3"), MenuStyle.NAVY, 12, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_title_label)
	_title_label.anchor_right = 1.0
	_title_label.offset_top = 26.0
	_title_label.offset_bottom = 92.0

	_respawn_label = MenuStyle.label("RESPAWNING...", 28, MenuStyle.SUNNY, MenuStyle.NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_respawn_label)
	_respawn_label.anchor_right = 1.0
	_respawn_label.offset_top = 88.0
	_respawn_label.offset_bottom = 124.0

	_skip_hint = MenuStyle.label("A / ENTER / CLICK: SKIP REPLAY", 20, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_skip_hint)
	_skip_hint.anchor_top = 1.0
	_skip_hint.anchor_right = 1.0
	_skip_hint.anchor_bottom = 1.0
	_skip_hint.offset_top = -48.0
	_skip_hint.offset_bottom = -14.0

	_skip_button = Button.new()
	_skip_button.name = "SkipButton"
	_skip_button.flat = true
	_skip_button.focus_mode = Control.FOCUS_ALL
	_skip_button.text = ""
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		_skip_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_skip_button.pressed.connect(_skip)
	_root.add_child(_skip_button)
	_skip_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Start the recap. info: {peer, respawn_skippable, respawn_left}.
func start(replay: ReplayData, info: Dictionary = {}) -> void:
	_build()
	_replay = replay
	_info = info
	_respawn_skippable = bool(info.get("respawn_skippable", false))
	_respawn_left = maxf(0.0, float(info.get("respawn_left", 0.0)))
	_done = false
	_hold = 0.0
	_elapsed = 0.0
	_clip_end = 0.0
	_skip_hint.text = "A / ENTER / CLICK / B: SKIP & RESPAWN NOW" if _respawn_skippable else "A / ENTER / CLICK: SKIP REPLAY  •  RESPAWN TIMER KEEPS RUNNING"
	_refresh_respawn_label()
	UiModal.push(_root)
	if _skip_button != null:
		_skip_button.grab_focus.call_deferred()
	if replay != null and _playback != null:
		_playback.load_replay(replay)
		var peer := int(info.get("peer", replay.local_peer()))
		if replay.player_index(peer) < 0:
			peer = replay.local_peer()
		_playback.set_focus_peer(peer, false)
		_playback.set_camera_mode(ReplayPlayback.CamMode.PLAYER, false)
		_playback.speed = 1.0
		_clip_end = maxf(0.1, replay.duration)
		_playback.seek(0.0)
		_playback.playing = true
		_playback.update_camera(0.0, true)


## Main calls this every frame while the respawn timer runs.
func set_respawn(seconds_left: float) -> void:
	_respawn_left = maxf(0.0, seconds_left)
	_refresh_respawn_label()


func _refresh_respawn_label() -> void:
	if _respawn_label == null:
		return
	if _respawn_skippable:
		_respawn_label.text = "RESPAWNING IN %.1fs  •  B / ESC: RESPAWN NOW" % _respawn_left
	else:
		_respawn_label.text = "RESPAWNING IN %.1fs" % _respawn_left


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > SKIP_GRACE:
		_skip_hint.modulate.a = 0.68 + 0.32 * sin(_elapsed * 5.0)
	if _playback != null and _replay != null and _hold <= 0.0 and _playback.time < _clip_end - 0.0001:
		var remaining := _clip_end - _playback.time
		_playback.playing = true
		_playback.advance(minf(delta, remaining))
		_playback.update_camera(delta, false)
		if _playback.time >= _clip_end - 0.0001:
			_playback.time = _clip_end
			_playback.playing = false
	else:
		_hold += delta
		if _playback != null:
			_playback.update_camera(delta, false)
		if _hold >= END_HOLD:
			# Reaching the end of the clip only closes the recap: the respawn
			# timer keeps running unless the player skips it.
			_finish(false, false)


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
	_finish(true, _respawn_skippable)


## Public for tests: close the replay now. respawn_now is honored only when
## the match allows skipping the respawn timer (1v1 / two players).
func skip_now(respawn_now: bool = false) -> void:
	_finish(true, respawn_now and _respawn_skippable)


func _finish(skipped: bool, respawn_now: bool) -> void:
	if _done:
		return
	_done = true
	if _playback != null:
		_playback.playing = false
	UiModal.pop(_root)
	finished.emit(skipped, respawn_now)
	queue_free()


func playback() -> ReplayPlayback:
	return _playback


func clip_duration() -> float:
	return _clip_end


func respawn_skippable() -> bool:
	return _respawn_skippable


func title_text() -> String:
	return _title_label.text if _title_label != null else ""


func is_done() -> bool:
	return _done
