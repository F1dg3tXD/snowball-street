class_name GameHUD
extends CanvasLayer
## All 2D interface: hearts / wave / score, map chip, IN COVER badge, homing
## shot gauge, wave banner, toasts, multiplayer scoreboard, down banner, help
## overlay, mute indicator and the result screen with PLAY AGAIN and MAIN MENU
## buttons. Built from code with Labels, Panels, Buttons, the custom-drawn
## HeartBar and HomingGauge.

## Result screen buttons. Main decides what each one does: solo PLAY AGAIN
## restarts the run, multiplayer PLAY AGAIN returns to the lobby, MAIN MENU
## leaves to the main menu.
signal play_again_requested
signal menu_requested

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
var _money_label: Label
var _shield_label: Label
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
var _pickup_panel: PanelContainer
var _pickup_kicker: Label
var _pickup_title: Label
var _pickup_desc: Label
var _pickup_tween: Tween
var _world_prompt_label: Label
var _world_prompt_text := ""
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
var _play_again_button: Button
var _menu_button: Button
var _result_nav: MenuInput
var _result_note: Label
var _gameover_tip: Label
var _minimap: Minimap
## Last mall floor-plan update while the mini-map was hidden; applied as soon
## as the mini-map is shown again.
var _mall_minimap_pending := false
var _mall_minimap_layout: Dictionary = {}
var _mall_minimap_player := Vector2.ZERO
var _mall_minimap_yaw := 0.0
var _leaderboard_box: VBoxContainer
var _leaderboard_title: Label
var _leaderboard_rows: VBoxContainer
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
	# Game UI band (16..199) used by XMBSave: save thumbnails hide every
	# CanvasLayer on this band so the preview shows only the game world.
	layer = 16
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
	_build_pickup_card()
	_build_world_prompt()
	_build_down_label()
	_build_gameover_overlay()
	_build_scoreboard()
	_build_help_panel()
	_build_minimap()
	_shield_label = _label("", 12, ICE_BLUE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_shield_label)
	_shield_label.anchor_left = 0.5
	_shield_label.anchor_right = 0.5
	_shield_label.anchor_top = 1.0
	_shield_label.anchor_bottom = 1.0
	_shield_label.offset_left = -170.0
	_shield_label.offset_right = 170.0
	_shield_label.offset_top = -66.0
	_shield_label.offset_bottom = -44.0
	_shield_label.visible = false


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


## Compact button for the result screen (same look as the pause menu buttons,
## smaller so the result panel stays tidy at 1280x720).
func _result_button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(190.0, 46.0)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 19)
	var base_bg := Color(0.13, 0.25, 0.48, 0.96) if primary else Color(0.10, 0.18, 0.36, 0.96)
	var accent := SUNNY if primary else ICE_BLUE
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 16.0
		sb.content_margin_right = 16.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		sb.bg_color = base_bg
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
		sb.set_border_width_all(2)
		if state == "hover":
			sb.bg_color = base_bg.lightened(0.12)
			sb.border_color = accent
		elif state == "pressed":
			sb.bg_color = base_bg.darkened(0.15)
			sb.border_color = accent
		elif state == "focus":
			sb.bg_color = base_bg.lightened(0.16)
			sb.border_color = SUNNY
			sb.set_border_width_all(4)
		elif state == "disabled":
			sb.bg_color = Color(base_bg.r, base_bg.g, base_bg.b, 0.45)
			sb.border_color = Color(0.6, 0.7, 0.85, 0.25)
		b.add_theme_stylebox_override(state, sb)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(color_name, WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.7, 0.78, 0.9, 0.5))
	return b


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
	_map_chip.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.12, 0.27, 0.82), Color(0.65, 0.82, 1.0, 0.35), 2, 10))
	_root.add_child(_map_chip)
	_map_chip.anchor_left = 0.5
	_map_chip.anchor_right = 0.5
	_map_chip.anchor_top = 1.0
	_map_chip.anchor_bottom = 1.0
	_map_chip.offset_left = -180.0
	_map_chip.offset_right = 180.0
	_map_chip.offset_top = -38.0
	_map_chip.offset_bottom = -10.0
	_map_chip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_map_chip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_map_label = _label("SNOWBALL STREET  •  SOLO RUN", 12, Color("eaf4ff"), NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_map_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_map_chip.add_child(_margin(_map_label, 10, 2))


func _build_status_panel() -> void:
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.12, 0.27, 0.84), Color(0.65, 0.82, 1.0, 0.35), 2, 12))
	_root.add_child(_status_panel)
	_status_panel.anchor_left = 0.0
	_status_panel.anchor_right = 0.0
	_status_panel.anchor_top = 1.0
	_status_panel.anchor_bottom = 1.0
	_status_panel.offset_left = 12.0
	_status_panel.offset_right = 292.0
	_status_panel.offset_top = -78.0
	_status_panel.offset_bottom = -10.0
	_status_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_status_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_heart_bar = HeartBar.new()
	top_row.add_child(_heart_bar)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)
	_money_label = _label("$0", 11, Color("ffd166"), NAVY, 3, HORIZONTAL_ALIGNMENT_RIGHT)
	_money_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_money_label)
	_wave_label = _label("WAVE 1", 11, SUNNY, NAVY, 3, HORIZONTAL_ALIGNMENT_RIGHT)
	_wave_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_wave_label)
	vbox.add_child(top_row)
	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 8)
	_score_label = _label("SCORE 00000", 16, WHITE, NAVY, 4)
	info_row.add_child(_score_label)
	# The info line wraps inside the fixed panel width, so long mode or hunt
	# text grows upward instead of reaching across to the map chip.
	_ko_label = _label("KOs 0  •  0 m", 10, Color("cfe3ff"), NAVY, 3, HORIZONTAL_ALIGNMENT_RIGHT)
	_ko_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ko_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ko_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_row.add_child(_ko_label)
	vbox.add_child(info_row)
	_status_panel.add_child(_margin(vbox, 10, 5))


func _build_sound_label() -> void:
	_sound_label = _label("SOUND ON  •  SELECT: HELP", 11, Color("eaf4ff"), NAVY, 3, HORIZONTAL_ALIGNMENT_RIGHT)
	_root.add_child(_sound_label)
	_sound_label.anchor_left = 1.0
	_sound_label.anchor_right = 1.0
	_sound_label.anchor_top = 1.0
	_sound_label.anchor_bottom = 1.0
	_sound_label.offset_left = -312.0
	_sound_label.offset_right = -12.0
	_sound_label.offset_top = -92.0
	_sound_label.offset_bottom = -70.0


func _build_wave_banner() -> void:
	_wave_banner = _label("WAVE 1", 42, SUNNY, NAVY, 10, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_wave_banner)
	_wave_banner.anchor_left = 0.5
	_wave_banner.anchor_right = 0.5
	_wave_banner.anchor_top = 1.0
	_wave_banner.anchor_bottom = 1.0
	_wave_banner.offset_left = -260.0
	_wave_banner.offset_right = 260.0
	_wave_banner.offset_top = -290.0
	_wave_banner.offset_bottom = -206.0
	_wave_banner.visible = false


func _build_tutorial_panel() -> void:
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_theme_stylebox_override("panel", _panel_style(NAVY_PANEL, ICE_BLUE, 2, 12))
	_root.add_child(_tutorial_panel)
	_tutorial_panel.anchor_left = 0.0
	_tutorial_panel.anchor_right = 0.0
	_tutorial_panel.anchor_top = 1.0
	_tutorial_panel.anchor_bottom = 1.0
	_tutorial_panel.offset_left = 12.0
	_tutorial_panel.offset_right = 452.0
	_tutorial_panel.offset_top = -96.0
	_tutorial_panel.offset_bottom = -10.0
	_tutorial_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_tutorial_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_child(_margin(col, 12, 7))
	_tutorial_step_label = _label("", 11, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_tutorial_step_label)
	_tutorial_title_label = _label("", 18, SUNNY, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_tutorial_title_label)
	_tutorial_text_label = _label("", 13, WHITE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_tutorial_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_tutorial_text_label)
	_tutorial_panel.visible = false


func _build_homing_panel() -> void:
	_homing_panel = PanelContainer.new()
	_homing_panel.name = "HomingPanel"
	_homing_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.09, 0.24, 0.90), Color(0.62, 0.50, 1.0, 0.55), 2, 12))
	_root.add_child(_homing_panel)
	_homing_panel.anchor_left = 1.0
	_homing_panel.anchor_right = 1.0
	_homing_panel.anchor_top = 1.0
	_homing_panel.anchor_bottom = 1.0
	_homing_panel.offset_left = -224.0
	_homing_panel.offset_right = -12.0
	_homing_panel.offset_top = -64.0
	_homing_panel.offset_bottom = -10.0
	_homing_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_homing_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_homing_panel.add_child(_margin(row, 8, 5))
	_homing_gauge = HomingGauge.new()
	_homing_gauge.name = "HomingGauge"
	_homing_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_homing_gauge)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(texts)
	texts.add_child(_label("HOMING SHOT", 12, VIOLET, NAVY, 3))
	_homing_state = _label("READY — double-tap B", 10, SUNNY, NAVY, 3)
	texts.add_child(_homing_state)


func _build_cover_badge() -> void:
	_cover_panel = PanelContainer.new()
	_cover_panel.name = "CoverBadge"
	_cover_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.56, 0.33, 0.94), Color(0.78, 1.0, 0.86, 0.9), 2, 12))
	_root.add_child(_cover_panel)
	_cover_panel.anchor_left = 0.5
	_cover_panel.anchor_right = 0.5
	_cover_panel.anchor_top = 1.0
	_cover_panel.anchor_bottom = 1.0
	_cover_panel.offset_left = -54.0
	_cover_panel.offset_right = 54.0
	_cover_panel.offset_top = -72.0
	_cover_panel.offset_bottom = -44.0
	_cover_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cover_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cover_label = _label("IN COVER", 14, WHITE, Color("0d3b24"), 4, HORIZONTAL_ALIGNMENT_CENTER)
	_cover_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover_panel.add_child(_cover_label)
	_cover_panel.visible = false


func _build_toast() -> void:
	_toast_label = _label("", 15, WHITE, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_left = -360.0
	_toast_label.offset_right = 360.0
	_toast_label.offset_top = -126.0
	_toast_label.offset_bottom = -94.0
	_toast_label.modulate.a = 0.0


## Top-centre card banner shown when a hidden shop pickup is collected: tells
## the player exactly which upgrade card (or heart) they picked up and what it
## does. Replaced cleanly by another pickup card and fades after 2.6 s.
func _build_pickup_card() -> void:
	_pickup_panel = PanelContainer.new()
	_pickup_panel.name = "PickupCard"
	_pickup_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_pickup_panel)
	_pickup_panel.anchor_left = 0.5
	_pickup_panel.anchor_right = 0.5
	_pickup_panel.anchor_top = 0.0
	_pickup_panel.anchor_bottom = 0.0
	_pickup_panel.offset_left = -300.0
	_pickup_panel.offset_right = 300.0
	_pickup_panel.offset_top = 78.0
	_pickup_panel.offset_bottom = 78.0
	_pickup_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pickup_panel.grow_vertical = Control.GROW_DIRECTION_END
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_panel.add_child(_margin(col, 18, 10))
	_pickup_kicker = _label("", 12, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_pickup_kicker)
	_pickup_title = _label("", 24, SUNNY, NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_pickup_title)
	_pickup_desc = _label("", 13, WHITE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_pickup_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pickup_desc.custom_minimum_size = Vector2(520.0, 0.0)
	col.add_child(_pickup_desc)
	_pickup_panel.visible = false
	_pickup_panel.modulate.a = 0.0


## Bottom-strip interaction prompt (gate, mall sliding doors, liftable prop).
## This replaces the old floating 2D labels in the 3D world.
func _build_world_prompt() -> void:
	_world_prompt_label = _label("", 18, SUNNY, NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
	_world_prompt_label.name = "WorldPrompt"
	_root.add_child(_world_prompt_label)
	_world_prompt_label.anchor_left = 0.5
	_world_prompt_label.anchor_right = 0.5
	_world_prompt_label.anchor_top = 1.0
	_world_prompt_label.anchor_bottom = 1.0
	_world_prompt_label.offset_left = -420.0
	_world_prompt_label.offset_right = 420.0
	_world_prompt_label.offset_top = -166.0
	_world_prompt_label.offset_bottom = -132.0
	_world_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_world_prompt_label.visible = false


func _build_down_label() -> void:
	_down_label = _label("DOWN!", 28, Color("ff8fa3"), Color("3a0d1f"), 8, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_down_label)
	_down_label.anchor_left = 0.5
	_down_label.anchor_right = 0.5
	_down_label.anchor_top = 1.0
	_down_label.anchor_bottom = 1.0
	_down_label.offset_left = -380.0
	_down_label.offset_right = 380.0
	_down_label.offset_top = -190.0
	_down_label.offset_bottom = -134.0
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
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(_margin(vbox, 30, 18))
	_gameover_title = _label("GAME OVER", 44, Color("ff8fa3"), Color("3a0d1f"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_gameover_title)
	_final_score_caption = _label("FINAL SCORE", 14, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_final_score_caption)
	_final_score = _label("0", 44, SUNNY, NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_final_score)
	_final_details = _label("DISTANCE 0 m  •  KNOCKOUTS 0", 17, WHITE, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_final_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_final_details.custom_minimum_size = Vector2(560.0, 0.0)
	vbox.add_child(_final_details)
	_leaderboard_box = VBoxContainer.new()
	_leaderboard_box.name = "LeaderboardBox"
	_leaderboard_box.add_theme_constant_override("separation", 1)
	_leaderboard_box.visible = false
	vbox.add_child(_leaderboard_box)
	_leaderboard_title = _label("HIGH SCORES", 14, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_leaderboard_box.add_child(_leaderboard_title)
	_leaderboard_rows = VBoxContainer.new()
	_leaderboard_rows.name = "LeaderboardRows"
	_leaderboard_rows.add_theme_constant_override("separation", 0)
	_leaderboard_box.add_child(_leaderboard_rows)
	_gameover_prompt = _label("PRESS START TO PLAY AGAIN", 21, SUNNY, NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_gameover_prompt)
	# Result buttons: shown on every end state (game over, tutorial complete,
	# story ending, solo Santa Hunt win and the multiplayer match result).
	var buttons := HBoxContainer.new()
	buttons.name = "ResultButtons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_play_again_button = _result_button("PLAY AGAIN", true)
	_play_again_button.name = "PlayAgainButton"
	_play_again_button.pressed.connect(func() -> void: play_again_requested.emit())
	buttons.add_child(_play_again_button)
	_menu_button = _result_button("MAIN MENU", false)
	_menu_button.name = "MainMenuButton"
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	buttons.add_child(_menu_button)
	vbox.add_child(buttons)
	_result_note = _label("", 14, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_result_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_note.custom_minimum_size = Vector2(560.0, 0.0)
	_result_note.visible = false
	vbox.add_child(_result_note)
	_gameover_tip = _label("Tip: crouch beside cover to block snowballs, and jump over the ones you see coming.", 12, Color("cfe3ff"), NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_gameover_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gameover_tip.custom_minimum_size = Vector2(560.0, 0.0)
	vbox.add_child(_gameover_tip)
	_gameover_overlay.visible = false
	# Controller / keyboard focus ring for the two result buttons. Silent while
	# the overlay is hidden; modal screens on top (victory ceremony, Play of
	# the Game, pause menu) block it through UiModal.
	_result_nav = MenuInput.new()
	_result_nav.name = "ResultNav"
	_gameover_overlay.add_child(_result_nav)
	_result_nav.get_ring = Callable(self, "_result_ring")


## Mini-map widget (top-right). Main shows it for the generated neighborhood
## modes (Santa Hunt and Infinite Dungeon) and feeds it cell states.
func _build_minimap() -> void:
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_root.add_child(_minimap)
	_minimap.anchor_left = 1.0
	_minimap.anchor_top = 0.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_bottom = 0.0
	_minimap.offset_left = -206.0
	_minimap.offset_right = -16.0
	_minimap.offset_top = 14.0
	_minimap.offset_bottom = 202.0
	_minimap.visible = false


func set_minimap_visible(value: bool) -> void:
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.visible = value
		if value:
			if _mall_minimap_pending:
				_mall_minimap_pending = false
				_minimap.set_mall_state(_mall_minimap_layout, _mall_minimap_player, _mall_minimap_yaw)
		else:
			_mall_minimap_pending = false
			_minimap.clear()


func minimap_node() -> Minimap:
	return _minimap


## Feed the neighborhood mini-map (13 x 13 grid). Leaves mall floor mode.
func update_minimap(revealed: Dictionary, completed: Dictionary, danger: Dictionary, player_cell: Vector2i, player_yaw: float = 0.0, labels: Dictionary = {}) -> void:
	_mall_minimap_pending = false
	if _minimap != null and is_instance_valid(_minimap) and _minimap.visible:
		_minimap.set_state(revealed, completed, danger, player_cell, player_yaw, labels)


## Feed the mall floor plan for the floor the kid is on. While the mini-map is
## hidden the last layout is remembered and applied when it is shown.
func update_mall_minimap(layout: Dictionary, player_local: Vector2, player_yaw_local: float = 0.0) -> void:
	_mall_minimap_layout = layout.duplicate(true)
	_mall_minimap_player = player_local
	_mall_minimap_yaw = player_yaw_local
	if _minimap != null and is_instance_valid(_minimap) and _minimap.visible:
		_mall_minimap_pending = false
		_minimap.set_mall_state(_mall_minimap_layout, _mall_minimap_player, _mall_minimap_yaw)
	else:
		_mall_minimap_pending = true


## Leave mall floor mode without hiding the mini-map (the next update_minimap
## call redraws the neighborhood grid).
func clear_mall_minimap() -> void:
	_mall_minimap_pending = false
	_mall_minimap_layout = {}
	_mall_minimap_player = Vector2.ZERO
	_mall_minimap_yaw = 0.0
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.clear_mall_state()


func has_pending_mall_minimap() -> bool:
	return _mall_minimap_pending


## Hide the leaderboard table on the result screen (non-dungeon modes).
func set_leaderboard_visible(value: bool) -> void:
	if _leaderboard_box != null and is_instance_valid(_leaderboard_box):
		_leaderboard_box.visible = value


## Fill the result-screen leaderboard with saved entries (best first) and
## highlight the run that just finished (rank 0 is the best score).
func show_leaderboard(entries: Array[Dictionary], highlight_rank: int = -1) -> void:
	if _leaderboard_box == null or not is_instance_valid(_leaderboard_box) or _leaderboard_rows == null:
		return
	for child: Node in _leaderboard_rows.get_children():
		_leaderboard_rows.remove_child(child)
		child.queue_free()
	if highlight_rank == 0:
		_leaderboard_title.text = "NEW HIGH SCORE!"
		_leaderboard_title.add_theme_color_override("font_color", SUNNY)
	else:
		_leaderboard_title.text = "HIGH SCORES"
		_leaderboard_title.add_theme_color_override("font_color", ICE_BLUE)
	var shown := mini(5, entries.size())
	for i in shown:
		var e: Dictionary = entries[i]
		var color := SUNNY if i == highlight_rank else WHITE
		var row := _label("#%d  %-10s  %05d  WAVE %d" % [i + 1, str(e.get("name", "Snow Kid")).to_upper(), int(e.get("score", 0)), int(e.get("wave", 1))], 15, color, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
		_leaderboard_rows.add_child(row)
	if highlight_rank >= shown:
		var mine: Dictionary = entries[highlight_rank] if highlight_rank < entries.size() else {}
		_leaderboard_rows.add_child(_label("YOUR RUN: #%d  %05d  WAVE %d" % [highlight_rank + 1, int(mine.get("score", 0)), int(mine.get("wave", 1))], 15, SUNNY, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))
	elif highlight_rank < 0 and entries.is_empty():
		_leaderboard_rows.add_child(_label("NO SCORES YET  •  BE THE FIRST", 15, Color("b9d7f5"), NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))
	_leaderboard_box.visible = true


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
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(_margin(vbox, 26, 18))
	vbox.add_child(_label("SCOREBOARD", 36, WHITE, Color("1d4fae"), 8, HORIZONTAL_ALIGNMENT_CENTER))
	_scoreboard_grid = GridContainer.new()
	_scoreboard_grid.columns = 6
	_scoreboard_grid.add_theme_constant_override("h_separation", 22)
	_scoreboard_grid.add_theme_constant_override("v_separation", 5)
	vbox.add_child(_scoreboard_grid)
	vbox.add_child(_label("Players are sorted by score.  SELECT: close", 12, ICE_BLUE, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))
	_scoreboard_overlay.visible = false


func _build_help_panel() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.13, 0.28, 0.95), Color(0.62, 0.85, 1.0, 0.65), 2, 12))
	_root.add_child(_help_panel)
	_help_panel.anchor_left = 1.0
	_help_panel.anchor_right = 1.0
	_help_panel.anchor_top = 1.0
	_help_panel.anchor_bottom = 1.0
	_help_panel.offset_left = -412.0
	_help_panel.offset_right = -12.0
	_help_panel.offset_top = -458.0
	_help_panel.offset_bottom = -98.0
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_help_panel.add_child(_margin(vbox, 12, 8))
	vbox.add_child(_label("HELP", 18, SUNNY, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
	_add_help_row(vbox, ICON_ARROWS, "D-pad: move in 8 directions (arrows / WASD)")
	_add_help_row(vbox, ICON_A, "A: tap crouch, double-tap jump, hold run (X / K)")
	_add_help_row(vbox, ICON_B, "B: tap throw, double-tap homing shot, hold to aim and release to throw (Z / J)")
	_add_help_row(vbox, ICON_ENTER, "Start: pause menu and resume (Enter)")
	_add_help_row(vbox, ICON_SHIFT, "Select: mute sound and toggle this help (Shift)")
	var tip := _label("Hold B to aim: D-pad left/right looks and up/down tilts the throw. Hold A too to sidestep left/right while D-pad up/down changes the arc distance of the lobbed throw (watch the aim dots). Crouch by a snowbank, car or bin for IN COVER. Jumping lets snowballs pass under you. Solo knockouts can drop health hearts.", 11, Color("cfe6ff"), NAVY, 3)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(300.0, 0.0)
	vbox.add_child(tip)
	_help_panel.visible = false


func _add_help_row(parent: VBoxContainer, icon_path: String, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(24.0, 24.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	row.add_child(icon)
	var l := _label(text, 11, WHITE, NAVY, 3)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(290.0, 0.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)


# -- public API ---------------------------------------------------------------

func _result_ring() -> Array:
	return [_play_again_button, _menu_button]


## Give keyboard / controller focus to PLAY AGAIN. Called when the result
## screen opens and when a recap or the pause menu closes on top of it.
func focus_result_default() -> void:
	if _play_again_button != null and _play_again_button.is_visible_in_tree():
		_play_again_button.grab_focus()


func is_result_visible() -> bool:
	return _gameover_overlay.visible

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


func set_hearts(value: int, maximum: int = Player.MAX_HEARTS) -> void:
	_heart_bar.set_hearts(value, maximum)


func set_money(value: int) -> void:
	_money_label.text = "$%d" % maxi(0, value)


func set_shield(kind: String, hp: int, max_hp: int, wetness: float = 0.0) -> void:
	if kind == "" or hp <= 0:
		_shield_label.visible = false
		return
	_shield_label.visible = true
	var name_text := "TRASHCAN SHIELD" if kind == "trashcan" else "BOX SHIELD"
	var wet_text := ""
	if kind == "box":
		wet_text = "  •  WET %d%%" % int(round(clampf(wetness, 0.0, 1.0) * 100.0))
	_shield_label.text = "%s  %d/%d%s" % [name_text, hp, max_hp, wet_text]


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


## One-line interaction prompt above the toast. Empty text hides it.
func set_world_prompt(text: String) -> void:
	var cleaned := text.strip_edges()
	if cleaned == _world_prompt_text:
		return
	_world_prompt_text = cleaned
	if _world_prompt_label != null:
		_world_prompt_label.text = cleaned
		_world_prompt_label.visible = cleaned != ""


func world_prompt_text() -> String:
	return _world_prompt_text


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
	# A new toast replaces a visible pickup card cleanly (no stacked popups).
	if _pickup_panel != null and _pickup_panel.visible:
		clear_pickup_card()
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.45)


## Show a clear card banner naming the hidden pickup the player just collected.
## kind is "card" (id = upgrade card id) or "heart".
func show_pickup_card(kind: String, id: String) -> void:
	if _pickup_panel == null:
		return
	var title := ""
	var desc := ""
	var color := ICE_BLUE
	var kicker := "UPGRADE CARD PICKED UP"
	if kind == "heart":
		kicker = "PICKUP COLLECTED"
		title = "+1 HEART"
		desc = "Restores one heart."
		color = Color("ff8fa3")
	else:
		title = Upgrades.card_name(id)
		desc = Upgrades.card_desc(id)
		color = Upgrades.card_color(id)
	_pickup_kicker.text = kicker
	_pickup_kicker.add_theme_color_override("font_color", color.lerp(WHITE, 0.45))
	_pickup_title.text = title
	_pickup_title.add_theme_color_override("font_color", color.lerp(Color("fff7ed"), 0.25))
	_pickup_desc.text = desc
	_pickup_desc.visible = desc != ""
	_pickup_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.06, 0.21, 0.95), Color(color.r, color.g, color.b, 0.9), 3, 16))
	# The pickup card supersedes a small bottom toast so the two never compete.
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if _toast_label != null:
		_toast_label.modulate.a = 0.0
	_pickup_panel.visible = true
	_pickup_panel.modulate.a = 1.0
	if _pickup_tween != null and _pickup_tween.is_valid():
		_pickup_tween.kill()
	_pickup_tween = create_tween()
	_pickup_tween.tween_interval(2.6)
	_pickup_tween.tween_property(_pickup_panel, "modulate:a", 0.0, 0.4)
	_pickup_tween.tween_callback(_hide_pickup_card)


func _hide_pickup_card() -> void:
	if _pickup_panel != null:
		_pickup_panel.visible = false
		_pickup_panel.modulate.a = 0.0


## Remove the pickup card at once (new run, result screen).
func clear_pickup_card() -> void:
	if _pickup_tween != null and _pickup_tween.is_valid():
		_pickup_tween.kill()
	_hide_pickup_card()


func pickup_card_visible() -> bool:
	return _pickup_panel != null and _pickup_panel.visible


func pickup_card_title() -> String:
	return _pickup_title.text if _pickup_title != null else ""


func set_down(active: bool, seconds_left: float = 0.0, skippable: bool = false) -> void:
	_down_label.visible = active
	if active:
		if skippable:
			_down_label.text = "DOWN!  Respawning in %.1fs  •  A / ENTER: SKIP" % maxf(0.0, seconds_left)
		else:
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
		_scoreboard_grid.add_child(_label(header, 13, SUNNY, NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))
	for row: Dictionary in rows:
		var is_me := bool(row.get("is_me", false))
		var color := SUNNY if is_me else WHITE
		var row_name := str(row.get("name", "Player"))
		if is_me:
			row_name += "  (YOU)"
		var team_id := int(row.get("team_id", -1))
		var team_color := GameModes.team_color(team_id).lightened(0.25) if team_id >= 0 else color
		_scoreboard_grid.add_child(_label(row_name, 16, color, NAVY, 4))
		_scoreboard_grid.add_child(_label(str(row.get("team", "—")), 16, team_color, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label(str(int(row.get("kos", 0))), 16, color, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label(str(int(row.get("downs", 0))), 16, color, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label("%d/%d" % [int(row.get("hearts", 0)), int(row.get("max_hearts", Player.MAX_HEARTS))], 16, color, NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
		_scoreboard_grid.add_child(_label("%05d" % int(row.get("score", 0)), 16, color, NAVY, 4, HORIZONTAL_ALIGNMENT_RIGHT))


## Tutorial mode: show the current step at the bottom-left of the screen.
func set_tutorial_step(step_number: int, total: int, title: String, text: String) -> void:
	_tutorial_step_label.text = "TUTORIAL  •  STEP %d / %d" % [step_number, total]
	_tutorial_title_label.text = title
	_tutorial_text_label.text = text
	# The coach character speaks the lesson in a speech bubble; the HUD text
	# row only shows when a caller passes plain text.
	_tutorial_text_label.visible = text != ""
	# The tutorial has no waves or score, so the map chip and the status panel
	# hide and leave the bottom-left corner to the step prompt.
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
	set_leaderboard_visible(false)
	clear_tutorial_step()
	_help_panel.visible = false
	_status_panel.visible = true
	_homing_panel.visible = true
	_map_chip.visible = true
	_sound_label.visible = true
	_scoreboard_overlay.visible = false
	_down_label.visible = false
	clear_pickup_card()
	set_world_prompt("")
	_gameover_title.text = "GAME OVER"
	_gameover_title.add_theme_color_override("font_color", Color("ff8fa3"))
	_gameover_title.add_theme_color_override("font_outline_color", Color("3a0d1f"))
	_gameover_prompt.text = "PRESS START TO PLAY AGAIN"
	_result_note.text = ""
	_result_note.visible = false
	if _play_again_button != null:
		_play_again_button.release_focus()
	if _menu_button != null:
		_menu_button.release_focus()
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
	set_leaderboard_visible(false)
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
	clear_pickup_card()
	set_world_prompt("")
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
	focus_result_default()


## Multiplayer match result overlay (same panel as game over, new text).
## `show_score` is false for the unscored Tutorial result: it hides the
## FINAL SCORE caption and number.
func show_match_over(title: String, detail: String, score_value: int = -1, win: bool = false, note: String = "", show_score: bool = true) -> void:
	_gameover_overlay.visible = true
	set_leaderboard_visible(false)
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
	clear_pickup_card()
	set_world_prompt("")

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
	focus_result_default()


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
