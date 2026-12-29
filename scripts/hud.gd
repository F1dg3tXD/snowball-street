class_name GameHUD
extends CanvasLayer
## All 2D interface: hearts / wave / score, map chip, IN COVER badge, homing
## shot gauge, wave banner, toasts, multiplayer scoreboard, down banner, help
## overlay, mute indicator and the game-over screen. Built from code with
## Labels, Panels, the custom-drawn HeartBar and HomingGauge.

const NAVY := Color("0b1730")
const NAVY_PANEL := Color(0.06, 0.12, 0.27, 0.93)
const ICE_BLUE := Color("9fd8ff")
const SUNNY := Color("ffd166")
const WHITE := Color("f8fbff")
const VIOLET := Color("c4b5fd")

const ICON_ARROWS := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/keyboard_arrows.svg"
const ICON_A := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/keyboard_x.svg"
const ICON_B := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/keyboard_z.svg"
const ICON_ENTER := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/keyboard_enter.svg"
const ICON_SHIFT := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/keyboard_shift.svg"

var _root: Control
var _status_panel: PanelContainer
var _heart_bar: HeartBar
var _wave_label: Label
var _score_label: Label
var _ko_label: Label
var _sound_label: Label
var _map_chip: PanelContainer
var _map_label: Label
var _wave_banner: Label
var _cover_panel: PanelContainer
var _cover_label: Label
var _homing_panel: PanelContainer
var _homing_gauge: HomingGauge
var _homing_state: Label
var _toast_label: Label
var _down_label: Label
var _tutorial_panel: PanelContainer
var _tutorial_step_label: Label
var _tutorial_title_label: Label
var _tutorial_text_label: Label
var _tutorial_tween: Tween
var _help_panel: PanelContainer
var _scoreboard_overlay: Control
var _scoreboard_grid: GridContainer
var _gameover_overlay: Control
var _gameover_title: Label
var _final_score_caption: Label
var _final_score: Label
var _final_details: Label
var _gameover_prompt: Label
var _result_note: Label
var _gameover_tip: Label
var _banner_tween: Tween
var _toast_tween: Tween
var _t := 0.0
var _muted := false
var _multiplayer := false
var _map_title := "Snowball Street"
var _player_count := 1
var _mode_title := "SOLO RUN"
var _wave := 1
var _homing_flash := 0.0
var _homing_ready := true


func _ready() -> void:
	_root = Control.new()
	_root.name = "Root"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_map_chip()
	_build_status_panel()
	_build_sound_label()
	_build_wave_banner()
	_build_tutorial_panel()
	_build_homing_panel()
	_build_cover_badge()
	_build_toast()
	_build_down_label()
	_build_gameover_overlay()
	_build_scoreboard()
	_build_help_panel()


# -- construction helpers -----------------------------------------------------

func _label(text: String, font_size: int, color: Color, outline_color: Color = NAVY, outline: int = 5, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline_color)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_style(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.03, 0.1, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0.0, 5.0)
	return sb


func _margin(child: Control, px: int, py: int = -1) -> MarginContainer:
	var v := py if py >= 0 else px
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", px)
	m.add_theme_constant_override("margin_right", px)
	m.add_theme_constant_override("margin_top", v)
	m.add_theme_constant_override("margin_bottom", v)
	m.add_child(child)
	return m


func _full_rect_control() -> Control:
	var c := Control.new()
	_root.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_map_chip() -> void:
	_map_chip = PanelContainer.new()
	_map_chip.name = "MapChip"
	_map_chip.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.12, 0.27, 0.86), Color(0.65, 0.82, 1.0, 0.4), 3, 18))
	_root.add_child(_map_chip)
	_map_chip.anchor_left = 0.5
	_map_chip.anchor_right = 0.5
	_map_chip.anchor_top = 0.0
	_map_chip.anchor_bottom = 0.0
	_map_chip.offset_left = -290.0
	_map_chip.offset_right = 290.0
	_map_chip.offset_top = 18.0
	_map_chip.offset_bottom = 62.0
	_map_label = _label("SNOWBALL STREET  •  SOLO RUN", 22, Color("eaf4ff"), NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_map_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_map_chip.add_child(_map_label)


func _build_status_panel() -> void:
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.position = Vector2(24.0, 78.0)
	_status_panel.custom_minimum_size = Vector2(348.0, 196.0)
	_status_panel.size = Vector2(348.0, 196.0)
	_status_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.12, 0.27, 0.84), Color(0.65, 0.82, 1.0, 0.35), 3, 20))
	_root.add_child(_status_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_heart_bar = HeartBar.new()
	vbox.add_child(_heart_bar)
	_wave_label = _label("WAVE 1", 26, SUNNY, NAVY, 5)
	vbox.add_child(_wave_label)
	_score_label = _label("SCORE 00000", 34, WHITE, NAVY, 6)
	vbox.add_child(_score_label)
	_ko_label = _label("KOs 0  •  0 m", 18, Color("cfe3ff"), NAVY, 4)
	vbox.add_child(_ko_label)
	_status_panel.add_child(_margin(vbox, 18, 14))


func _build_sound_label() -> void:
	_sound_label = _label("SOUND ON  •  SELECT: HELP", 19, Color("eaf4ff"), NAVY, 4, HORIZONTAL_ALIGNMENT_RIGHT)
	_root.add_child(_sound_label)
	_sound_label.anchor_left = 1.0
	_sound_label.anchor_right = 1.0
	_sound_label.anchor_top = 0.0
	_sound_label.anchor_bottom = 0.0
	_sound_label.offset_left = -460.0
	_sound_label.offset_right = -20.0
	_sound_label.offset_top = 64.0
	_sound_label.offset_bottom = 92.0


func _build_wave_banner() -> void:
	_wave_banner = _label("WAVE 1", 78, SUNNY, NAVY, 16, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_wave_banner)
	_wave_banner.anchor_left = 0.0
	_wave_banner.anchor_right = 1.0
	_wave_banner.anchor_top = 0.0
	_wave_banner.anchor_bottom = 0.0
	_wave_banner.offset_top = 104.0
	_wave_banner.offset_bottom = 208.0
	_wave_banner.visible = false


func _build_tutorial_panel() -> void:
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_theme_stylebox_override("panel", _panel_style(NAVY_PANEL, ICE_BLUE, 2, 16))
	_root.add_child(_tutorial_panel)
	_tutorial_panel.anchor_left = 0.5
	_tutorial_panel.anchor_right = 0.5
	_tutorial_panel.anchor_top = 0.0
	_tutorial_panel.anchor_bottom = 0.0
	_tutorial_panel.offset_left = -340.0
	_tutorial_panel.offset_right = 340.0
	_tutorial_panel.offset_top = 16.0
	_tutorial_panel.grow_vertical = Control.GROW_DIRECTION_END
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_child(_margin(col, 18, 10))
	_tutorial_step_label = _label("", 16, ICE_BLUE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_tutorial_step_label)
	_tutorial_title_label = _label("", 28, SUNNY, NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_tutorial_title_label)
	_tutorial_text_label = _label("", 19, WHITE, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_tutorial_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_tutorial_text_label)
	_tutorial_panel.visible = false


func _build_homing_panel() -> void:
	_homing_panel = PanelContainer.new()
	_homing_panel.name = "HomingPanel"
	_homing_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.09, 0.24, 0.90), Color(0.62, 0.50, 1.0, 0.55), 3, 20))
	_root.add_child(_homing_panel)
	_homing_panel.anchor_left = 1.0
	_homing_panel.anchor_right = 1.0
	_homing_panel.anchor_top = 1.0
	_homing_panel.anchor_bottom = 1.0
	_homing_panel.offset_left = -376.0
	_homing_panel.offset_right = -24.0
	_homing_panel.offset_top = -128.0
	_homing_panel.offset_bottom = -26.0

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_homing_panel.add_child(_margin(row, 14, 10))
	_homing_gauge = HomingGauge.new()
	_homing_gauge.name = "HomingGauge"
	row.add_child(_homing_gauge)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(texts)
	texts.add_child(_label("HOMING SHOT", 23, VIOLET, NAVY, 6))
	_homing_state = _label("READY — double-tap B", 17, SUNNY, NAVY, 4)
	texts.add_child(_homing_state)
	texts.add_child(_label("Double-tap B", 15, Color("cfe3ff"), NAVY, 4))


func _build_cover_badge() -> void:
	_cover_panel = PanelContainer.new()
	_cover_panel.name = "CoverBadge"
	_cover_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.56, 0.33, 0.94), Color(0.78, 1.0, 0.86, 0.9), 4, 20))
	_root.add_child(_cover_panel)
	_cover_panel.anchor_left = 0.5
	_cover_panel.anchor_right = 0.5
	_cover_panel.anchor_top = 1.0
	_cover_panel.anchor_bottom = 1.0
	_cover_panel.offset_left = -128.0
	_cover_panel.offset_right = 128.0
	_cover_panel.offset_top = -112.0
	_cover_panel.offset_bottom = -48.0
	_cover_label = _label("IN COVER", 32, WHITE, Color("0d3b24"), 6, HORIZONTAL_ALIGNMENT_CENTER)
	_cover_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover_panel.add_child(_cover_label)
	_cover_panel.visible = false


func _build_toast() -> void:
	_toast_label = _label("", 26, WHITE, NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_toast_label)
	_toast_label.anchor_left = 0.0
	_toast_label.anchor_right = 1.0
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_top = 70.0
	_toast_label.offset_bottom = 112.0
	_toast_label.modulate.a = 0.0


func _build_down_label() -> void:
	_down_label = _label("DOWN!", 64, Color("ff8fa3"), Color("3a0d1f"), 14, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_down_label)
	_down_label.anchor_left = 0.0
	_down_label.anchor_right = 1.0
	_down_label.anchor_top = 0.5
	_down_label.anchor_bottom = 0.5
	_down_label.offset_top = -150.0
	_down_label.offset_bottom = -70.0
	_down_label.visible = false


func _build_gameover_overlay() -> void:
	_gameover_overlay = _full_rect_control()
	_gameover_overlay.name = "GameOverOverlay"

	var dim := ColorRect.new()
	dim.color = Color(0.09, 0.04, 0.16, 0.68)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameover_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_gameover_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.07, 0.22, 0.94), Color(1.0, 0.58, 0.66, 0.75), 4, 30))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(_margin(vbox, 48, 26))
	_gameover_title = _label("GAME OVER", 64, Color("ff8fa3"), Color("3a0d1f"), 14, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_gameover_title)
	_final_score_caption = _label("FINAL SCORE", 20, ICE_BLUE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_final_score_caption)
	_final_score = _label("0", 62, SUNNY, NAVY, 10, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_final_score)
	_final_details = _label("DISTANCE 0 m  •  KNOCKOUTS 0", 24, WHITE, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_final_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_final_details.custom_minimum_size = Vector2(760.0, 0.0)
	vbox.add_child(_final_details)
	_gameover_prompt = _label("PRESS START TO PLAY AGAIN", 30, SUNNY, NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_gameover_prompt)
	_result_note = _label("", 19, ICE_BLUE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_result_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_note.custom_minimum_size = Vector2(760.0, 0.0)
	_result_note.visible = false
	vbox.add_child(_result_note)
	_gameover_tip = _label("Tip: crouch beside cover to block snowballs, and jump over the ones you see coming.", 17, Color("cfe3ff"), NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_gameover_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gameover_tip.custom_minimum_size = Vector2(760.0, 0.0)
	vbox.add_child(_gameover_tip)
	_gameover_overlay.visible = false


func _build_scoreboard() -> void:
	_scoreboard_overlay = _full_rect_control()
	_scoreboard_overlay.name = "ScoreboardOverlay"
	_scoreboard_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.06, 0.16, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_scoreboard_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 26))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(_margin(vbox, 40, 28))
	vbox.add_child(_label("SCOREBOARD", 54, WHITE, Color("1d4fae"), 12, HORIZONTAL_ALIGNMENT_CENTER))
	_scoreboard_grid = GridContainer.new()
	_scoreboard_grid.columns = 6
	_scoreboard_grid.add_theme_constant_override("h_separation", 34)
	_scoreboard_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(_scoreboard_grid)
	vbox.add_child(_label("Players are sorted by score.  SELECT: close", 18, ICE_BLUE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
	_scoreboard_overlay.visible = false


func _build_help_panel() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.13, 0.28, 0.95), Color(0.62, 0.85, 1.0, 0.65), 3, 18))
	_root.add_child(_help_panel)
	_help_panel.anchor_left = 1.0
	_help_panel.anchor_right = 1.0
	_help_panel.anchor_top = 0.0
	_help_panel.anchor_bottom = 0.0
	_help_panel.offset_left = -536.0
	_help_panel.offset_right = -20.0
	_help_panel.offset_top = 100.0
	_help_panel.offset_bottom = 560.0

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_help_panel.add_child(_margin(vbox, 18, 12))
	vbox.add_child(_label("HELP", 28, SUNNY, NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER))
	_add_help_row(vbox, ICON_ARROWS, "D-pad / WASD: move in 8 directions")
	_add_help_row(vbox, ICON_A, "A / X: tap crouch, double-tap jump, hold run")
	_add_help_row(vbox, ICON_B, "B / Z: tap throw, double-tap homing shot, hold to aim and release to throw")
	_add_help_row(vbox, ICON_ENTER, "Start / Enter: pause menu and resume")
	_add_help_row(vbox, ICON_SHIFT, "Select / Shift: mute sound and toggle this help")
	var tip := _label("Hold B to aim: D-pad left/right looks and up/down tilts the throw. Hold A too to sidestep left/right while D-pad up/down changes the arc distance of the lobbed throw (watch the aim dots). Crouch by a snowbank, car or bin for IN COVER. Jumping lets snowballs pass under you. Solo knockouts can drop health hearts.", 15, Color("cfe6ff"), NAVY, 4)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(450.0, 0.0)
	vbox.add_child(tip)
	_help_panel.visible = false


func _add_help_row(parent: VBoxContainer, icon_path: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(34.0, 34.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	row.add_child(icon)
	var l := _label(text, 16, WHITE, NAVY, 4)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(410.0, 0.0)
	row.add_child(l)


# -- public API ---------------------------------------------------------------

## mode_title: chip/label text such as "SOLO RUN", "ARENA SURVIVAL", "FFA",
## "TDM", "KOTH" or "CTF".
func set_mode(is_multiplayer: bool, map_title: String, player_count: int = 1, mode_title: String = "") -> void:
	_multiplayer = is_multiplayer
	_map_title = map_title
	_player_count = player_count
	if mode_title != "":
		_mode_title = mode_title
	elif _mode_title == "":
		_mode_title = "MULTIPLAYER" if is_multiplayer else "SOLO RUN"
	_refresh_map_label()
	_refresh_wave_label()
	_update_sound_label()


func set_player_count(count: int) -> void:
	_player_count = count
	if _multiplayer:
		_refresh_map_label()


func _refresh_map_label() -> void:
	if _multiplayer:
		_map_label.text = "%s  •  %s  •  %d PLAYERS" % [_map_title.to_upper(), _mode_title, _player_count]
	else:
		_map_label.text = "%s  •  %s" % [_map_title.to_upper(), _mode_title]


func set_hearts(value: int) -> void:
	_heart_bar.set_hearts(value, Player.MAX_HEARTS)


func set_wave(value: int) -> void:
	_wave = value
	_refresh_wave_label()


func _refresh_wave_label() -> void:
	if _multiplayer:
		_wave_label.text = _mode_title
	else:
		_wave_label.text = "WAVE %d" % _wave


## info: optional extra line (mode target, hill timer, arena time...). When
## empty the solo line "KOs n  •  d m" is shown.
func set_score(value: int, kos: int, distance: float, info: String = "") -> void:
	_score_label.text = "SCORE %05d" % value
	if info != "":
		_ko_label.text = info
	else:
		_ko_label.text = "KOs %d  •  %d m" % [kos, int(distance)]


func set_cover(active: bool) -> void:
	_cover_panel.visible = active


func set_muted(value: bool) -> void:
	_muted = value
	_update_sound_label()


func _update_sound_label() -> void:
	if _multiplayer:
		_sound_label.text = "SELECT: SCOREBOARD"
	else:
		_sound_label.text = "%s  •  SELECT: HELP" % ("SOUND OFF" if _muted else "SOUND ON")


func set_homing(cooldown: float, total: float, ready: bool) -> void:
	_homing_ready = ready
	_homing_gauge.set_cooldown(cooldown, total)
	if _homing_flash <= 0.0:
		if ready:
			_homing_state.text = "READY — double-tap B"
			_homing_state.add_theme_color_override("font_color", SUNNY)
		else:
			_homing_state.text = "CHARGING  %.1fs" % cooldown
			_homing_state.add_theme_color_override("font_color", ICE_BLUE)
	if _homing_flash > 0.0:
		_homing_state.text = "NOT READY  %.1fs" % maxf(0.0, cooldown)
		_homing_state.add_theme_color_override("font_color", Color("ff8fa3"))


func flash_homing() -> void:
	_homing_flash = 0.45
	_homing_gauge.flash_denied()
	_homing_state.text = "NOT READY"
	_homing_state.add_theme_color_override("font_color", Color("ff8fa3"))


func show_toast(text: String, duration: float = 2.2) -> void:
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.45)


func set_down(active: bool, seconds_left: float = 0.0) -> void:
	_down_label.visible = active
	if active:
		_down_label.text = "DOWN!  Respawning in %.1fs" % maxf(0.0, seconds_left)


func set_scoreboard_visible(value: bool) -> void:
	_scoreboard_overlay.visible = value


func is_scoreboard_visible() -> bool:
	return _scoreboard_overlay.visible


func set_scoreboard_rows(rows: Array[Dictionary]) -> void:
	for child: Node in _scoreboard_grid.get_children():
		child.queue_free()
	var headers: Array[String] = ["PLAYER", "TEAM", "KOs", "DOWNS", "HEARTS", "SCORE"]
	for header: String in headers:
		_scoreboard_grid.add_child(_label(header, 18, SUNNY, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
	for row: Dictionary in rows:
		var is_me := bool(row.get("is_me", false))
		var color := SUNNY if is_me else WHITE
		var row_name := str(row.get("name", "Player"))
		if is_me:
			row_name += "  (YOU)"
		var team_id := int(row.get("team_id", -1))
		var team_color := GameModes.team_color(team_id).lightened(0.25) if team_id >= 0 else color
		_scoreboard_grid.add_child(_label(row_name, 24, color, NAVY, 5))
		_scoreboard_grid.add_child(_label(str(row.get("team", "—")), 24, team_color, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label(str(int(row.get("kos", 0))), 24, color, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label(str(int(row.get("downs", 0))), 24, color, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label("%d/%d" % [int(row.get("hearts", 0)), Player.MAX_HEARTS], 24, color, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label("%05d" % int(row.get("score", 0)), 24, color, NAVY, 5, HORIZONTAL_ALIGNMENT_RIGHT))


## Tutorial mode: show the current step at the top centre of the screen.
func set_tutorial_step(step_number: int, total: int, title: String, text: String) -> void:
	_tutorial_step_label.text = "TUTORIAL  •  STEP %d / %d" % [step_number, total]
	_tutorial_title_label.text = title
	_tutorial_text_label.text = text
	# The tutorial has no waves or score, so the map chip and the status panel
	# stay out of the step prompt's way at the top of the screen.
	_map_chip.visible = false
	_status_panel.visible = false
	_wave_banner.visible = false
	_tutorial_panel.visible = true
	_tutorial_panel.modulate.a = 0.0
	if _tutorial_tween != null and _tutorial_tween.is_valid():
		_tutorial_tween.kill()
	_tutorial_tween = create_tween()
	_tutorial_tween.tween_property(_tutorial_panel, "modulate:a", 1.0, 0.22)


## Hide the tutorial step prompt (non-tutorial modes and the result screen).
func clear_tutorial_step() -> void:
	if _tutorial_tween != null and _tutorial_tween.is_valid():
		_tutorial_tween.kill()
	_tutorial_panel.modulate.a = 1.0
	_tutorial_panel.visible = false


func show_playing() -> void:
	_gameover_overlay.visible = false
	clear_tutorial_step()
	_status_panel.visible = true
	_homing_panel.visible = true
	_map_chip.visible = true
	_sound_label.visible = true
	_scoreboard_overlay.visible = false
	_down_label.visible = false
	_gameover_title.text = "GAME OVER"
	_gameover_title.add_theme_color_override("font_color", Color("ff8fa3"))
	_gameover_title.add_theme_color_override("font_outline_color", Color("3a0d1f"))
	_gameover_prompt.text = "PRESS START TO PLAY AGAIN"
	_result_note.text = ""
	_result_note.visible = false
	_update_sound_label()


## Change the pulsing line on the result overlay (for example
## "RETURNING TO LOBBY...").
func set_result_prompt(text: String) -> void:
	_gameover_prompt.text = text


## Extra line under the prompt on the result overlay (replay / PotG notes).
func set_result_note(text: String) -> void:
	_result_note.text = text
	_result_note.visible = text != ""


## details_override replaces the "DISTANCE x m  •  KNOCKOUTS n" line (arena).
func show_game_over(score: int, kos: int, distance: float, details_override: String = "", note: String = "") -> void:
	_gameover_overlay.visible = true
	clear_tutorial_step()
	_status_panel.visible = false
	_homing_panel.visible = false
	_map_chip.visible = false
	_sound_label.visible = false
	_cover_panel.visible = false
	_scoreboard_overlay.visible = false
	_down_label.visible = false
	_help_panel.visible = false
	_wave_banner.visible = false
	_gameover_title.text = "GAME OVER"
	_gameover_title.add_theme_color_override("font_color", Color("ff8fa3"))
	_gameover_title.add_theme_color_override("font_outline_color", Color("3a0d1f"))
	_gameover_prompt.text = "PRESS START TO PLAY AGAIN"
	_result_note.text = note
	_result_note.visible = note != ""
	_final_score_caption.visible = true
	_final_score.visible = true
	_final_score.text = "%05d" % score
	_final_details.text = details_override if details_override != "" else "DISTANCE %d m  •  KNOCKOUTS %d" % [int(distance), kos]


## Multiplayer match result overlay (same panel as game over, new text).
## `show_score` is false for the unscored Tutorial result: it hides the
## FINAL SCORE caption and number.
func show_match_over(title: String, detail: String, score_value: int = -1, win: bool = false, note: String = "", show_score: bool = true) -> void:
	_gameover_overlay.visible = true
	clear_tutorial_step()
	_status_panel.visible = false
	_homing_panel.visible = false
	_map_chip.visible = false
	_sound_label.visible = false
	_cover_panel.visible = false
	_scoreboard_overlay.visible = false
	_down_label.visible = false
	_help_panel.visible = false
	_wave_banner.visible = false
	_gameover_title.text = title
	_gameover_title.add_theme_color_override("font_color", SUNNY if win else Color("ff8fa3"))
	_gameover_title.add_theme_color_override("font_outline_color", Color("3a2a05") if win else Color("3a0d1f"))
	_final_score_caption.visible = show_score
	_final_score.visible = show_score
	if score_value >= 0:
		_final_score.text = "%05d" % score_value
	_final_details.text = detail
	_gameover_prompt.text = "PRESS START FOR OPTIONS"
	_result_note.text = note
	_result_note.visible = note != ""


func show_wave_banner(wave: int) -> void:
	if _multiplayer:
		return
	_wave_banner.text = "WAVE %d" % wave
	_wave_banner.visible = true
	_wave_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_interval(0.75)
	_banner_tween.tween_property(_wave_banner, "modulate:a", 0.0, 0.55)
	_banner_tween.tween_callback(func() -> void: _wave_banner.visible = false)


func toggle_help() -> bool:
	_help_panel.visible = not _help_panel.visible
	return _help_panel.visible


func _process(delta: float) -> void:
	_t += delta
	if _homing_flash > 0.0:
		_homing_flash = maxf(0.0, _homing_flash - delta)
		if _homing_flash <= 0.0 and _homing_panel.visible:
			_homing_state.text = "READY — double-tap B" if _homing_ready else "CHARGING"
			_homing_state.add_theme_color_override("font_color", SUNNY if _homing_ready else ICE_BLUE)
	if _gameover_overlay.visible:
		_gameover_prompt.modulate.a = 0.65 + 0.35 * sin(_t * 4.5)
	if _cover_panel.visible:
		_cover_label.modulate.a = 0.86 + 0.14 * sin(_t * 7.0)
	if _down_label.visible:
		_down_label.modulate.a = 0.70 + 0.30 * sin(_t * 6.0)
