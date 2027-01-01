class_name ReplayViewer
extends Control
## Overwatch-style replay editor / spectator viewer.
##
## Plays a ReplayData in a SubViewport with the recorded map, player and enemy
## pawns and gameplay effects. The player can:
##   - scrub the timeline (mouse slider), play/pause, change speed
##     (0.25x - 4x), jump 5 s, step frames
##   - follow any recorded player (the view shows their recorded inputs),
##     switch cameras between Player (chest cam), Follow (snowball cam) and
##     Fly (free camera on D-pad + A/B + Start/Select: D-pad moves, hold B +
##     D-pad looks, Select rises, A falls, Start cycles speed, tap B exits;
##     right stick / right mouse / wheel also work)
##   - jump between the auto-generated highlights (Play of the Game first) and
##     watch a clip
##   - mark any 10-30 second clip with Mark In / Mark Out
##   - render that clip to an AVI video up to 1080p 60 fps (disabled on web)
##   - Save Replay: copies the replay file into Documents/SnowballStreet/
##     Replays on desktop (no folder picker needed, so it does not expire
##     after 30 days); downloads it on web.
## Traversable with D-pad + A/B + Select (MenuInput); Select also switches
## the focused player outside the fly camera.

const SPEED_VALUES: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0]
const CAM_LABELS: Array[String] = ["Player", "Follow", "Fly"]
const CAM_MODES: Array[int] = [ReplayPlayback.CamMode.PLAYER, ReplayPlayback.CamMode.FOLLOW, ReplayPlayback.CamMode.FLY]
const FRAME_STEP := 1.0 / 30.0
const FLY_SPEEDS: Array[float] = [6.0, 14.0, 28.0, 48.0]

var _replay: ReplayData
var _source_path := ""
var _stage: SubViewportContainer
var _viewport: SubViewport
var _playback: ReplayPlayback
var _renderer: HighlightRenderer
var _highlights: Array = []
var _highlight_index := 0
var _cam_index := 0
var _speed_index := 2
var _clip_start := 0.0
var _clip_end := 0.0
var _clip_playing := false
## True while B was held together with the D-pad in the fly camera (a look,
## not a tap-to-exit).
var _fly_b_looked := false
var _updating_slider := false
var _rendering := false
var _toast_time := 0.0
var _last_clip_path := ""
var _last_copy_path := ""
var _ui_root: Control
var _nav: MenuInput
var _modal_nav: MenuInput

var _back_button: Button
var _title_label: Label
var _subtitle_label: Label
var _input_label: Label
var _hint_label: Label
var _empty_label: Label
var _toast_label: Label

var _play_button: Button
var _back_5_button: Button
var _fwd_5_button: Button
var _speed_button: Button
var _slider: HSlider
var _time_label: Label
var _cam_button: Button
var _prev_player_button: Button
var _next_player_button: Button
var _focus_label: Label
var _prev_hl_button: Button
var _play_hl_button: Button
var _next_hl_button: Button
var _highlight_label: Label
var _mark_in_button: Button
var _mark_out_button: Button
var _clip_label: Label
var _render_button: Button
var _save_button: Button
var _ring_list: Array[Button] = []

var _modal: Control
var _render_info_label: Label
var _modal_buttons: Array[Button] = []
var _preset_buttons: Array[Button] = []
var _modal_cancel_button: Button
var _progress_overlay: Control
var _progress_title: Label
var _progress_label: Label
var _progress_bar: ProgressBar


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().auto_accept_quit = true
	_renderer = HighlightRenderer.new()
	_renderer.name = "HighlightRenderer"
	add_child(_renderer)
	_renderer.progress.connect(_on_render_progress)
	_build_stage()
	_build_ui()
	if _ui_root != null and _ui_root.get_parent() is CanvasLayer:
		UiScale.wrap_layer(_ui_root.get_parent() as CanvasLayer, _ui_root)
	_nav = MenuInput.new()
	_nav.name = "ViewerNav"
	add_child(_nav)
	_nav.get_ring = func() -> Array: return _ring_list
	_nav.on_back = Callable(self, "_on_viewer_b_to_back")
	_playback.playback_finished.connect(_on_playback_finished)

	var path := ""
	var game := get_node_or_null("/root/Game")
	if game != null:
		path = str(game.get("replay_path"))
	if path == "":
		var files := ReplayStore.list_replays()
		if not files.is_empty():
			path = str(files[0].get("path", ""))
	var data := ReplayStore.load_replay(path) if path != "" else null
	if data != null:
		_set_replay(data, path)
	else:
		_show_empty("NO REPLAY LOADED\nRecord a match to make a replay, then open it from the Replays menu.")
		_set_has_replay(false)


# -- Construction --------------------------------------------------------------

func _build_stage() -> void:
	_stage = SubViewportContainer.new()
	_stage.name = "Stage"
	add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.stretch = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.name = "ReplayViewport"
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage.add_child(_viewport)
	_playback = ReplayPlayback.new()
	_playback.name = "Playback"
	_viewport.add_child(_playback)


func _small_button(text: String, accent: Color, bg: Color, min_w: float = 0.0, font_size: int = 17) -> Button:
	var b := MenuStyle.button(text, accent, bg, Vector2(min_w, 36.0), font_size)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UiLayer"
	layer.layer = 2
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.name = "UiRoot"
	layer.add_child(_ui_root)
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_empty_label = MenuStyle.label("", 26, MenuStyle.WHITE, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
	_ui_root.add_child(_empty_label)
	_empty_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.visible = false

	# Top bar: back + title + focused player's inputs.
	var top_panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.6), 3, 18, 0)
	top_panel.name = "TopBar"
	_ui_root.add_child(top_panel)
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 12.0
	top_panel.offset_right = -12.0
	top_panel.offset_top = 10.0
	top_panel.offset_bottom = 70.0
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_panel.add_child(MenuStyle.margin(top_row, 12, 6))
	_back_button = _small_button("‹ Back", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 96.0, 19)
	_back_button.name = "BackButton"
	_back_button.pressed.connect(_on_back_pressed)
	top_row.add_child(_back_button)
	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", -2)
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(title_col)
	_title_label = MenuStyle.label("REPLAY VIEWER", 25, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	title_col.add_child(_title_label)
	_subtitle_label = MenuStyle.label("", 14, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	# Let the full "map • mode • kind • date • duration" line size the title
	# column instead of clipping it at the title width.
	title_col.add_child(_subtitle_label)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)
	_input_label = MenuStyle.label("", 17, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_RIGHT)
	_input_label.name = "InputLabel"
	_input_label.custom_minimum_size = Vector2(330.0, 0.0)
	_input_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_input_label.clip_text = true
	top_row.add_child(_input_label)

	_hint_label = MenuStyle.label("Pad: D-pad move • A pick • B back • Select switch player    |    Keys: P play/pause • [ ] seek 5 s • , . step frame • Tab/F camera/player • M mark in • O mark out • H play clip", 14, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_label.name = "HintLabel"
	_ui_root.add_child(_hint_label)
	_hint_label.anchor_right = 1.0
	_hint_label.offset_left = 24.0
	_hint_label.offset_right = -24.0
	_hint_label.offset_top = 98.0
	_hint_label.offset_bottom = 120.0
	_hint_label.clip_text = true

	# Bottom panel: timeline, camera/players, highlights, clip tools.
	var bottom_panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.6), 3, 18, 0)
	_ui_root.add_child(bottom_panel)
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 12.0
	bottom_panel.offset_right = -12.0
	bottom_panel.offset_top = -166.0
	bottom_panel.offset_bottom = -10.0
	var bottom_col := VBoxContainer.new()
	bottom_col.add_theme_constant_override("separation", 6)
	bottom_panel.add_child(MenuStyle.margin(bottom_col, 14, 8))

	# Row 1: transport.
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	bottom_col.add_child(row1)
	_play_button = _small_button("Play", MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), 88.0, 18)
	_play_button.name = "PlayButton"
	_play_button.pressed.connect(_on_play_pressed)
	row1.add_child(_play_button)
	_back_5_button = _small_button("-5s", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 62.0)
	_back_5_button.pressed.connect(_step_seconds.bind(-5.0))
	row1.add_child(_back_5_button)
	_fwd_5_button = _small_button("+5s", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 62.0)
	_fwd_5_button.pressed.connect(_step_seconds.bind(5.0))
	row1.add_child(_fwd_5_button)
	_speed_button = _small_button("1x", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 66.0)
	_speed_button.name = "SpeedButton"
	_speed_button.tooltip_text = "Playback speed (0.25x - 4x)"
	_speed_button.pressed.connect(_on_speed_pressed)
	row1.add_child(_speed_button)
	_slider = HSlider.new()
	_slider.name = "TimelineSlider"
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.01
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.custom_minimum_size = Vector2(200.0, 26.0)
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(_on_slider_value_changed)
	row1.add_child(_slider)
	_time_label = MenuStyle.label("0:00 / 0:00", 18, MenuStyle.WHITE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_RIGHT)
	_time_label.custom_minimum_size = Vector2(136.0, 0.0)
	_time_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row1.add_child(_time_label)

	# Row 2: camera, focused player, highlights.
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	bottom_col.add_child(row2)
	row2.add_child(_row_caption("CAMERA"))
	_cam_button = _small_button("Player", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 92.0)
	_cam_button.name = "CameraButton"
	_cam_button.tooltip_text = "Camera: Player (chest cam), Follow (snowball cam) or Fly (free camera)"
	_cam_button.pressed.connect(_on_cam_pressed)
	row2.add_child(_cam_button)
	_prev_player_button = _small_button("‹ Kid", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 76.0)
	_prev_player_button.pressed.connect(_change_player.bind(-1))
	row2.add_child(_prev_player_button)
	_next_player_button = _small_button("Kid ›", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 76.0)
	_next_player_button.pressed.connect(_change_player.bind(1))
	row2.add_child(_next_player_button)
	_focus_label = MenuStyle.label("KID: —", 17, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	_focus_label.custom_minimum_size = Vector2(170.0, 0.0)
	_focus_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_focus_label.clip_text = true
	row2.add_child(_focus_label)
	row2.add_child(_row_caption("CLIPS"))
	_prev_hl_button = _small_button("‹ Clip", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 78.0)
	_prev_hl_button.pressed.connect(_on_prev_highlight_pressed)
	row2.add_child(_prev_hl_button)
	_play_hl_button = _small_button("Play Clip", MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), 96.0)
	_play_hl_button.pressed.connect(_on_play_highlight_pressed)
	row2.add_child(_play_hl_button)
	_next_hl_button = _small_button("Clip ›", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 78.0)
	_next_hl_button.pressed.connect(_on_next_highlight_pressed)
	row2.add_child(_next_hl_button)
	_highlight_label = MenuStyle.label("", 15, MenuStyle.ICE, MenuStyle.NAVY, 4)
	_highlight_label.name = "HighlightLabel"
	_highlight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_highlight_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_highlight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_highlight_label.clip_text = true
	_highlight_label.custom_minimum_size = Vector2(240.0, 0.0)
	row2.add_child(_highlight_label)

	# Row 3: clip tools, render, save.
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	bottom_col.add_child(row3)
	_mark_in_button = _small_button("Mark In", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 92.0)
	_mark_in_button.name = "MarkInButton"
	_mark_in_button.pressed.connect(_on_mark_in_pressed)
	row3.add_child(_mark_in_button)
	_mark_out_button = _small_button("Mark Out", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 98.0)
	_mark_out_button.name = "MarkOutButton"
	_mark_out_button.pressed.connect(_on_mark_out_pressed)
	row3.add_child(_mark_out_button)
	_clip_label = MenuStyle.label("CLIP 0:00 – 0:00  (0.0 s)", 16, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	_clip_label.name = "ClipLabel"
	_clip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clip_label.clip_text = true
	row3.add_child(_clip_label)
	_render_button = _small_button("Render Clip", MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), 124.0)
	_render_button.name = "RenderButton"
	_render_button.pressed.connect(_open_render_modal)
	row3.add_child(_render_button)
	_save_button = _small_button("Save Replay", Color("2ec4b6"), Color(0.08, 0.42, 0.40, 0.96), 130.0)
	_save_button.name = "SaveReplayButton"
	_save_button.tooltip_text = "Copy this replay file to a folder you choose (it will not expire). On the web this downloads the replay file."
	_save_button.pressed.connect(_on_save_pressed)
	row3.add_child(_save_button)

	_ring_list = [
		_back_button,
		_play_button, _back_5_button, _fwd_5_button, _speed_button,
		_cam_button, _prev_player_button, _next_player_button,
		_prev_hl_button, _play_hl_button, _next_hl_button,
		_mark_in_button, _mark_out_button, _render_button, _save_button,
	]

	_build_modal()
	_build_progress()
	_toast_label = MenuStyle.label("", 20, MenuStyle.SUNNY, MenuStyle.NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
	_ui_root.add_child(_toast_label)
	_toast_label.anchor_right = 1.0
	_toast_label.offset_left = 70.0
	_toast_label.offset_right = -70.0
	_toast_label.offset_top = 104.0
	_toast_label.offset_bottom = 136.0
	_toast_label.clip_text = true
	_toast_label.modulate.a = 0.0


func _row_caption(text: String) -> Label:
	var l := MenuStyle.label(text, 14, MenuStyle.SUNNY, MenuStyle.NAVY, 4)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _build_modal() -> void:
	_modal = Control.new()
	_modal.name = "RenderModal"
	_ui_root.add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.14, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 24)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(MenuStyle.margin(col, 34, 24))
	col.add_child(MenuStyle.label("RENDER HIGHLIGHT CLIP", 34, MenuStyle.SUNNY, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER))
	_render_info_label = MenuStyle.label("", 19, MenuStyle.WHITE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_render_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_render_info_label.custom_minimum_size = Vector2(680.0, 0.0)
	col.add_child(_render_info_label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	for i in HighlightRenderer.PRESETS.size():
		var preset: Array = HighlightRenderer.PRESETS[i]
		var b := _small_button(str(preset[0]), MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), 250.0, 21)
		b.custom_minimum_size = Vector2(250.0, 50.0)
		b.pressed.connect(_on_preset_pressed.bind(i))
		grid.add_child(b)
		_preset_buttons.append(b)
		_modal_buttons.append(b)
	_modal_cancel_button = _small_button("Cancel", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 250.0, 21)
	_modal_cancel_button.custom_minimum_size = Vector2(250.0, 46.0)
	_modal_cancel_button.pressed.connect(_close_render_modal)
	col.add_child(_modal_cancel_button)
	_modal_buttons.append(_modal_cancel_button)
	var note := MenuStyle.label("Only the marked clip (0.4 - 30 seconds) is rendered. A full replay longer than 30 seconds cannot be rendered. The clip is saved in your highlights folder.", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(680.0, 0.0)
	col.add_child(note)
	_modal_nav = MenuInput.new()
	_modal_nav.name = "RenderModalNav"
	_modal.add_child(_modal_nav)
	_modal_nav.get_ring = func() -> Array: return _modal_buttons
	_modal_nav.on_back = Callable(self, "_close_render_modal")
	_modal_nav.enabled = false


func _build_progress() -> void:
	_progress_overlay = Control.new()
	_progress_overlay.name = "ProgressOverlay"
	_ui_root.add_child(_progress_overlay)
	_progress_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_progress_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_progress_overlay.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.14, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_progress_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_progress_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 24)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(MenuStyle.margin(col, 40, 26))
	_progress_title = MenuStyle.label("RENDERING CLIP", 30, MenuStyle.SUNNY, MenuStyle.NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_progress_title)
	_progress_label = MenuStyle.label("Preparing scene...", 20, MenuStyle.WHITE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_progress_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(560.0, 28.0)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	col.add_child(_progress_bar)
	col.add_child(MenuStyle.label("B / Esc: cancel rendering", 16, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))


# -- Loading -------------------------------------------------------------------

func _show_empty(message: String) -> void:
	_empty_label.text = message
	_empty_label.visible = true
	_title_label.text = "REPLAY VIEWER"
	_subtitle_label.text = "No replay selected"
	_input_label.text = ""
	_back_button.grab_focus.call_deferred()


func _set_has_replay(value: bool) -> void:
	for b: Button in _ring_list:
		if b == _back_button:
			continue
		b.disabled = not value
	if value:
		_fix_web_buttons()


func _fix_web_buttons() -> void:
	if OS.has_feature("web"):
		_render_button.disabled = true
		_render_button.tooltip_text = "Video rendering is not available in the web version. Use Save Replay to download the replay file instead."


func _set_replay(data: ReplayData, path: String) -> void:
	_replay = data
	_source_path = path
	_empty_label.visible = false
	_playback.load_replay(data)
	_highlights = data.highlights.duplicate(true)
	if _highlights.is_empty():
		_highlights = ReplayHighlights.compute(data).duplicate(true)
	_highlight_index = 0
	_cam_index = 0
	_speed_index = 2
	_playback.speed = SPEED_VALUES[_speed_index]
	_playback.set_camera_mode(CAM_MODES[0], false)
	_speed_button.text = _speed_text(SPEED_VALUES[_speed_index])
	_cam_button.text = CAM_LABELS[0]
	_set_has_replay(true)
	var mode_title := GameModes.display_name(data.game_mode).to_upper()
	var kind := "MULTIPLAYER" if data.is_multiplayer else "SOLO"
	var date := Time.get_datetime_string_from_unix_time(data.created_unix, true) if data.created_unix > 0 else ""
	var map_title := data.map_name if data.map_name != "" else GameMaps.display_name(data.map_id)
	var seed_text := ("  •  SEED %d" % data.map_seed) if data.map_seed > 0 else ""
	_subtitle_label.text = "%s  •  %s  •  %s  •  %s  •  %.1f s%s" % [map_title.to_upper(), mode_title, kind, date, data.duration, seed_text]
	_title_label.text = "REPLAY VIEWER"
	_slider.max_value = maxf(0.01, data.duration)
	if _highlights.is_empty():
		_clip_start = 0.0
		_clip_end = minf(data.duration, 10.0)
		_playback.seek(0.0)
		_set_playing(false)
	else:
		_apply_highlight(0, false)
	_slider.editable = true
	_prev_hl_button.disabled = _highlights.size() < 2
	_next_hl_button.disabled = _highlights.size() < 2
	_refresh_time_ui()
	_play_button.grab_focus.call_deferred()


func _speed_text(v: float) -> String:
	if absf(v - round(v)) < 0.001:
		return "%dx" % int(round(v))
	return "%sx" % str(v)


# -- Per-frame -----------------------------------------------------------------

func _process(delta: float) -> void:
	_tick_toast(delta)
	if _rendering or _replay == null or _playback == null:
		return
	if _playback.camera_mode == ReplayPlayback.CamMode.FLY:
		_update_fly(delta)
	if _playback.playing:
		_playback.advance(minf(delta, 0.1))
		# Playing a highlight clip stops at the clip's end, not at the end of
		# the whole replay.
		if _clip_playing and _playback.time >= _clip_end - 0.0005:
			_playback.seek(_clip_end)
			_playback.playing = false
			_clip_playing = false
			_stop_cinematic(false)
			_show_toast("Clip finished", 1.2)
	_playback.update_camera(delta, false)
	_refresh_time_ui()


## Leave the directed Phantom Camera cinematic shots (highlight playback) and
## return to the manual replay camera mode.
func _stop_cinematic(snap: bool = true) -> void:
	if _playback != null and _playback.is_cinematic_enabled():
		_playback.set_cinematic_enabled(false, snap)


## Current directed Phantom Camera shot name while a highlight clip plays.
func cinematic_shot_name() -> String:
	return _playback.current_shot_name() if _playback != null else ""


func _update_fly(delta: float) -> void:
	var dpad := Input.get_vector("dpad_left", "dpad_right", "dpad_up", "dpad_down")
	var vertical := 0.0
	# Gameboy/NES controls: Select rises, A falls while the fly camera is on
	# (menu navigation is disabled in fly mode, so A is free to move).
	if Input.is_action_pressed("select"):
		vertical += 1.0
	if Input.is_action_pressed("button_a"):
		vertical -= 1.0
	# Hold B + D-pad looks around. A tap of B (no look) leaves the fly camera
	# in _unhandled_input.
	var mv := dpad
	var look := Vector2.ZERO
	if Input.is_action_pressed("button_b"):
		mv = Vector2.ZERO
		look = dpad
		if dpad.length() > 0.1:
			_fly_b_looked = true
	if not Input.get_connected_joypads().is_empty():
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) < 0.2:
			rx = 0.0
		if absf(ry) < 0.2:
			ry = 0.0
		look += Vector2(rx, ry)
	_playback.fly_move(Vector3(mv.x, vertical, -mv.y), look, delta)


## Start in the fly camera cycles through the fly speeds.
func _cycle_fly_speed() -> void:
	if _playback == null:
		return
	var next: float = FLY_SPEEDS[0]
	for i in FLY_SPEEDS.size():
		if _playback.fly_speed < FLY_SPEEDS[i] - 0.01:
			next = FLY_SPEEDS[i]
			break
		if i == FLY_SPEEDS.size() - 1:
			next = FLY_SPEEDS[0]
	_playback.fly_speed = next
	_show_toast("Fly speed %.0f" % _playback.fly_speed, 1.4)


func _refresh_time_ui() -> void:
	if _replay == null or _playback == null:
		return
	var duration := _playback.duration()
	_updating_slider = true
	_slider.max_value = maxf(0.01, duration)
	_slider.value = clampf(_playback.time, 0.0, duration)
	_updating_slider = false
	_time_label.text = "%s / %s" % [_fmt_time(_playback.time), _fmt_time(duration)]
	var clip_len := _clip_end - _clip_start
	_clip_label.text = "CLIP  %s – %s  (%.1f s%s)" % [_fmt_time(_clip_start), _fmt_time(_clip_end), clip_len, "  •  MAX 30 s" if clip_len >= 29.95 else ""]
	_focus_label.text = "KID: " + _replay.player_name(_playback.focus_peer).to_upper()
	if _highlights.is_empty():
		_highlight_label.text = "NO HIGHLIGHTS"
	else:
		var h: Dictionary = _highlights[clampi(_highlight_index, 0, _highlights.size() - 1)]
		_highlight_label.text = "%s  •  %s  •  %s – %s  (%d/%d)" % [str(h.get("title", "HIGHLIGHT")), str(h.get("focus_name", "")), _fmt_time(float(h.get("start", 0.0))), _fmt_time(float(h.get("end", 0.0))), _highlight_index + 1, _highlights.size()]
	_input_label.text = "%s'S INPUT:  %s" % [_replay.player_name(_playback.focus_peer).to_upper(), _input_text(_replay.input_at(_playback.focus_peer, _playback.time))]
	_play_button.text = "Pause" if _playback.playing else "Play"
	_speed_button.text = _speed_text(_playback.speed)
	_cam_button.text = CAM_LABELS[_cam_index]


func _input_text(mask: int) -> String:
	var parts: Array[String] = []
	if (mask & ReplayData.INPUT_UP) != 0:
		parts.append("UP")
	if (mask & ReplayData.INPUT_DOWN) != 0:
		parts.append("DOWN")
	if (mask & ReplayData.INPUT_LEFT) != 0:
		parts.append("LEFT")
	if (mask & ReplayData.INPUT_RIGHT) != 0:
		parts.append("RIGHT")
	if (mask & ReplayData.INPUT_A) != 0:
		parts.append("A")
	if (mask & ReplayData.INPUT_B) != 0:
		parts.append("B")
	if (mask & ReplayData.INPUT_AIM) != 0:
		parts.append("AIM")
	if parts.is_empty():
		return "—"
	return " ".join(PackedStringArray(parts))


func _fmt_time(seconds: float) -> String:
	var whole := maxi(0, int(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]


func _tick_toast(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time = maxf(0.0, _toast_time - delta)
		_toast_label.modulate.a = clampf(_toast_time / 0.35, 0.0, 1.0)


func _show_toast(text: String, seconds: float = 3.0) -> void:
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_time = seconds


# -- Transport handlers --------------------------------------------------------

func _set_playing(value: bool) -> void:
	if _playback == null or _replay == null:
		return
	# Manual transport always plays the whole replay, not just the clip.
	_clip_playing = false
	_stop_cinematic(true)
	if value and _playback.time >= _playback.duration() - 0.02:
		_playback.seek(0.0)
	_playback.playing = value
	_refresh_time_ui()


func _on_playback_finished() -> void:
	_playback.playing = false
	_clip_playing = false
	if _play_button != null:
		_play_button.text = "Play"


func _on_play_pressed() -> void:
	if _replay == null:
		return
	_set_playing(not _playback.playing)


func _seek(t: float) -> void:
	if _replay == null:
		return
	_clip_playing = false
	_stop_cinematic(true)
	_playback.seek(clampf(t, 0.0, _playback.duration()))
	_refresh_time_ui()


func _on_slider_value_changed(value: float) -> void:
	if _updating_slider or _replay == null:
		return
	_seek(value)


func _step_seconds(delta_seconds: float) -> void:
	if _replay == null:
		return
	_seek(_playback.time + delta_seconds)


func _step_frames(direction: int) -> void:
	if _replay == null:
		return
	_set_playing(false)
	_seek(_playback.time + float(direction) * FRAME_STEP)


func _on_speed_pressed() -> void:
	if _replay == null:
		return
	_speed_index = posmod(_speed_index + 1, SPEED_VALUES.size())
	_playback.speed = SPEED_VALUES[_speed_index]
	_speed_button.text = _speed_text(_playback.speed)
	_show_toast("Playback speed: %s" % _speed_text(_playback.speed), 1.2)


# -- Camera / players ----------------------------------------------------------

func _on_cam_pressed() -> void:
	if _replay == null:
		return
	_set_cam_mode(posmod(_cam_index + 1, CAM_MODES.size()), true)
	_show_toast("Camera: %s" % CAM_LABELS[_cam_index], 1.4)


func _set_cam_mode(index: int, grab_focus: bool) -> void:
	_cam_index = posmod(index, CAM_MODES.size())
	_cam_button.text = CAM_LABELS[_cam_index]
	# Manual camera selection leaves highlight cinematic shots.
	_stop_cinematic(true)
	var mode := CAM_MODES[_cam_index]
	if mode == ReplayPlayback.CamMode.FLY:
		_playback.set_camera_mode(mode, false)
		_nav.set_enabled(false)
		get_viewport().gui_release_focus()
		_fly_b_looked = false
		_show_toast("FLY CAMERA — D-pad: move  •  Hold B + D-pad: look  •  Select: rise  •  A: fall  •  Start: speed  •  Tap B: exit", 6.0)
	else:
		_playback.set_camera_mode(mode, true)
		if not _rendering:
			_nav.set_enabled(true)
			if grab_focus and _cam_button != null and is_inside_tree():
				_cam_button.grab_focus.call_deferred()


func _change_player(step: int) -> void:
	if _replay == null:
		return
	_playback.cycle_focus(step, true)
	_refresh_time_ui()
	_show_toast("Following %s" % _replay.player_name(_playback.focus_peer), 1.4)


func _select_player_index(index: int) -> void:
	if _replay == null:
		return
	var peers := _playback.player_peers()
	if index < 0 or index >= peers.size():
		return
	_playback.set_focus_peer(peers[index], true)
	_refresh_time_ui()
	_show_toast("Following %s" % _replay.player_name(_playback.focus_peer), 1.4)


# -- Highlights and clip markers -----------------------------------------------

func _apply_highlight(index: int, play_clip: bool) -> void:
	if _highlights.is_empty():
		return
	_highlight_index = posmod(index, _highlights.size())
	var h: Dictionary = _highlights[_highlight_index]
	var duration := _playback.duration()
	_clip_start = clampf(float(h.get("start", 0.0)), 0.0, duration)
	_clip_end = clampf(float(h.get("end", _clip_start + 10.0)), _clip_start, minf(duration, _clip_start + 30.0))
	var peer := int(h.get("focus_peer", _replay.local_peer()))
	if _replay.player_index(peer) >= 0:
		_playback.set_focus_peer(peer, false)
	_stop_cinematic(true)
	if play_clip:
		# Highlights play with the directed Phantom Camera shots.
		_playback.set_cinematic_enabled(true, true)
	_playback.seek(_clip_start)
	_playback.playing = false
	_clip_playing = play_clip
	if play_clip:
		_playback.playing = true
	_refresh_time_ui()


func _on_prev_highlight_pressed() -> void:
	if _highlights.is_empty():
		return
	_apply_highlight(_highlight_index - 1, false)


func _on_next_highlight_pressed() -> void:
	if _highlights.is_empty():
		return
	_apply_highlight(_highlight_index + 1, false)


func _on_play_highlight_pressed() -> void:
	if _highlights.is_empty() or _replay == null:
		return
	var at_clip_start := _playback.time < _clip_start - 0.05 or _playback.time >= _clip_end - 0.05
	if at_clip_start:
		_playback.seek(_clip_start)
	# Play the highlight with the directed Phantom Camera shots.
	_playback.set_cinematic_enabled(true, at_clip_start)
	_clip_playing = true
	_playback.playing = true
	_refresh_time_ui()


func _on_mark_in_pressed() -> void:
	if _replay == null:
		return
	_set_playing(false)
	var duration := _playback.duration()
	_clip_start = clampf(_playback.time, 0.0, duration)
	if _clip_end <= _clip_start + 0.4:
		_clip_end = minf(duration, _clip_start + 10.0)
	if _clip_end - _clip_start > 30.0:
		_clip_end = _clip_start + 30.0
	_clip_end = clampf(_clip_end, _clip_start, duration)
	_refresh_time_ui()
	_show_toast("Clip start marked at %s" % _fmt_time(_clip_start), 1.6)


func _on_mark_out_pressed() -> void:
	if _replay == null:
		return
	_set_playing(false)
	var duration := _playback.duration()
	var t := clampf(_playback.time, 0.0, duration)
	if t - _clip_start < 0.4:
		_show_toast("Move the timeline past Mark In before setting Mark Out.", 2.6)
		return
	if t - _clip_start > 30.0:
		_clip_end = _clip_start + 30.0
		_show_toast("Highlights can be at most 30 seconds. Clip end capped at %s." % _fmt_time(_clip_end), 2.8)
	else:
		_clip_end = t
	_refresh_time_ui()
	_show_toast("Clip end marked at %s  (%.1f s)" % [_fmt_time(_clip_end), _clip_end - _clip_start], 1.8)


# -- Render clip ---------------------------------------------------------------

func _open_render_modal() -> void:
	if _replay == null or _rendering:
		return
	if OS.has_feature("web"):
		_show_toast("Video rendering is not available in the web version. Use Save Replay to download the replay file.", 4.0)
		return
	var reason := _renderer.validate_clip(_clip_start, _clip_end, 1280, 720, 30, false)
	if reason != "":
		_show_toast(reason, 4.0)
		return
	_render_info_label.text = "Clip:  %s - %s  (%.1f s)   •   Following %s\nPick a quality preset. The clip renders from the marked range only (up to 30 s, 1080p, 60 fps)." % [_fmt_time(_clip_start), _fmt_time(_clip_end), _clip_end - _clip_start, _replay.player_name(_playback.focus_peer)]
	_modal.visible = true
	_nav.set_enabled(false)
	_modal_nav.set_enabled(true)
	if not _preset_buttons.is_empty():
		_preset_buttons[0].grab_focus.call_deferred()


func _close_render_modal() -> void:
	if not _modal.visible:
		return
	_modal.visible = false
	_modal_nav.set_enabled(false)
	if not _rendering and _replay != null:
		_nav.set_enabled(true)
		if _render_button != null and is_inside_tree():
			_render_button.grab_focus.call_deferred()


func _on_preset_pressed(index: int) -> void:
	_close_render_modal()
	_start_render(index)


func _start_render(index: int) -> void:
	if _replay == null or _rendering:
		return
	var preset: Array = HighlightRenderer.PRESETS[clampi(index, 0, HighlightRenderer.PRESETS.size() - 1)]
	var w := int(preset[1])
	var h := int(preset[2])
	var fps := int(preset[3])
	var reason := _renderer.validate_clip(_clip_start, _clip_end, w, h, fps, OS.has_feature("web"))
	if reason != "":
		_show_toast(reason, 4.0)
		return
	_set_playing(false)
	_rendering = true
	_nav.set_enabled(false)
	_progress_overlay.visible = true
	_progress_title.text = "RENDERING HIGHLIGHT  •  %s" % str(preset[0]).to_upper()
	_progress_label.text = "Preparing scene..."
	_progress_bar.value = 0.0
	var result: Dictionary = await _renderer.render(_replay, _clip_start, _clip_end, w, h, fps, _playback.focus_peer)
	_rendering = false
	_progress_overlay.visible = false
	_nav.set_enabled(true)
	if bool(result.get("ok", false)):
		_last_clip_path = str(result.get("path", ""))
		_show_toast("Clip saved: %s" % _display_path(_last_clip_path), 6.0)
	else:
		if bool(result.get("cancelled", false)):
			_show_toast("Rendering cancelled.", 2.5)
		else:
			_show_toast("Render failed: %s" % str(result.get("error", "")), 5.0)
	if _render_button != null and is_inside_tree():
		_render_button.grab_focus.call_deferred()


func _on_render_progress(frame: int, total: int) -> void:
	if _progress_bar == null:
		return
	var safe_total := maxi(1, total)
	_progress_bar.value = 100.0 * float(frame) / float(safe_total)
	_progress_label.text = "Frame %d / %d   (%d%%)" % [frame, total, int(100.0 * float(frame) / float(safe_total))]


func _display_path(path: String) -> String:
	if path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


# -- Save replay ---------------------------------------------------------------

func _on_save_pressed() -> void:
	if _replay == null or _source_path == "":
		return
	if OS.has_feature("web"):
		# Web build: download the replay file to the player's computer.
		var bytes := ReplayStore.export_bytes_to_path(_source_path)
		if bytes.is_empty():
			_show_toast("Could not read the replay file.", 3.0)
			return
		var fname := ReplayStore.default_export_name(_replay, "")
		JavaScriptBridge.download_buffer(bytes, fname, "application/octet-stream")
		_show_toast("Downloading %s..." % fname, 3.0)
		return
	# Desktop: copy straight into the fixed exports folder (no file dialog, the
	# viewer stays usable with D-pad + A/B + Start/Select).
	var result := ReplayStore.save_copy_export(_source_path, _replay)
	if not bool(result.get("ok", false)):
		_show_toast("Save failed: %s" % str(result.get("error", "Unknown error")), 4.0)
	else:
		_last_copy_path = str(result.get("path", ""))
		_show_toast("Saved a copy to %s  (this copy will not expire)" % _last_copy_path, 5.5)
	if _save_button != null and is_inside_tree():
		_save_button.grab_focus.call_deferred()


## Tests / scripts: save a copy to an explicit path.
func _on_save_path_chosen(path: String) -> void:
	_nav.set_enabled(true)
	if _replay == null:
		return
	var result := ReplayStore.copy_replay(_source_path, path)
	if not bool(result.get("ok", false)):
		_show_toast("Save failed: %s" % str(result.get("error", "Unknown error")), 4.0)
	else:
		_last_copy_path = str(result.get("path", path))
		_show_toast("Saved a copy to %s  (this copy will not expire)" % _last_copy_path, 5.5)
	if _save_button != null and is_inside_tree():
		_save_button.grab_focus.call_deferred()


# -- Input and navigation ------------------------------------------------------

func _on_viewer_b_to_back() -> void:
	if _rendering or _modal.visible:
		return
	if _playback != null and _playback.camera_mode == ReplayPlayback.CamMode.FLY:
		_set_cam_mode(0, true)
		return
	_on_back_pressed()


func _on_back_pressed() -> void:
	if _rendering:
		return
	_nav.set_enabled(false)
	_queue_leave()


func _queue_leave() -> void:
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.call("goto_menu")
	else:
		get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if _rendering:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
			get_viewport().set_input_as_handled()
			if _renderer != null:
				_renderer.cancel_requested = true
		return
	if _modal.visible:
		if event is InputEventKey and event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_render_modal()
		return
	if event is InputEventMouseMotion and _playback != null and _playback.camera_mode == ReplayPlayback.CamMode.FLY:
		if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_playback.fly_look((event as InputEventMouseMotion).relative)
		return
	if event is InputEventMouseButton and _playback != null and _playback.camera_mode == ReplayPlayback.CamMode.FLY:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_playback.change_fly_speed(1.15)
			_show_toast("Fly speed %.0f" % _playback.fly_speed, 1.2)
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_playback.change_fly_speed(0.87)
			_show_toast("Fly speed %.0f" % _playback.fly_speed, 1.2)
			return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	# Fly camera on D-pad + A/B + Start/Select: Start cycles fly speed, hold B +
	# D-pad looks (in _update_fly), tap B or Esc leaves the fly camera.
	if _playback != null and _playback.camera_mode == ReplayPlayback.CamMode.FLY:
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START and (event as InputEventJoypadButton).pressed:
			get_viewport().set_input_as_handled()
			_cycle_fly_speed()
			return
		if event is InputEventKey and (event as InputEventKey).pressed and ((event as InputEventKey).keycode == KEY_ENTER or (event as InputEventKey).keycode == KEY_KP_ENTER):
			get_viewport().set_input_as_handled()
			_cycle_fly_speed()
			return
		if event.is_action_pressed("button_b"):
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released("button_b"):
			get_viewport().set_input_as_handled()
			if not _fly_b_looked:
				_set_cam_mode(0, true)
			_fly_b_looked = false
			return
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_set_cam_mode(0, true)
			return
	# Esc / Start / B: go back to the menu.
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()
		return
	if _replay == null:
		return
	# Select switches the focused player (outside the fly camera, where Select
	# rises and A falls).
	if _playback.camera_mode != ReplayPlayback.CamMode.FLY:
		if event.is_action_pressed("select"):
			get_viewport().set_input_as_handled()
			_change_player(1)
			return
	if event is InputEventKey:
		var key := event as InputEventKey
		var focus_owner := get_viewport().gui_get_focus_owner()
		var button_focused := focus_owner is BaseButton
		match key.keycode:
			KEY_P:
				get_viewport().set_input_as_handled()
				_on_play_pressed()
			KEY_COMMA:
				get_viewport().set_input_as_handled()
				_step_frames(-1)
			KEY_PERIOD:
				get_viewport().set_input_as_handled()
				_step_frames(1)
			KEY_BRACKETLEFT:
				get_viewport().set_input_as_handled()
				_step_seconds(-5.0)
			KEY_BRACKETRIGHT:
				get_viewport().set_input_as_handled()
				_step_seconds(5.0)
			KEY_M:
				get_viewport().set_input_as_handled()
				_on_mark_in_pressed()
			KEY_O:
				get_viewport().set_input_as_handled()
				_on_mark_out_pressed()
			KEY_H:
				get_viewport().set_input_as_handled()
				_on_play_highlight_pressed()
			KEY_F:
				get_viewport().set_input_as_handled()
				_on_cam_pressed()
			KEY_TAB:
				get_viewport().set_input_as_handled()
				_change_player(1)
			KEY_SPACE:
				if not button_focused:
					get_viewport().set_input_as_handled()
					_on_play_pressed()
			KEY_LEFT:
				if not button_focused:
					get_viewport().set_input_as_handled()
					_step_seconds(-2.0)
			KEY_RIGHT:
				if not button_focused:
					get_viewport().set_input_as_handled()
					_step_seconds(2.0)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				get_viewport().set_input_as_handled()
				_select_player_index(int(key.keycode) - int(KEY_1))


# -- Tests / helpers -----------------------------------------------------------

func replay() -> ReplayData:
	return _replay


func playback() -> ReplayPlayback:
	return _playback


func renderer() -> HighlightRenderer:
	return _renderer


func highlights() -> Array:
	return _highlights


func clip_range() -> Vector2:
	return Vector2(_clip_start, _clip_end)


func last_clip_path() -> String:
	return _last_clip_path


func last_copy_path() -> String:
	return _last_copy_path


func slider_control() -> HSlider:
	return _slider


func set_clip_range(start_t: float, end_t: float) -> void:
	_clip_start = clampf(start_t, 0.0, _playback.duration())
	_clip_end = clampf(end_t, _clip_start, minf(_playback.duration(), _clip_start + 30.0))
	_refresh_time_ui()


func start_render_for_test(preset_index: int) -> void:
	await _start_render(preset_index)
