extends "res://menuExamples/scenes/menus/main_menu/main_menu_with_animations.gd"
## Snowball Street main menu. Built on Maaack's animated main menu:
## - the template's BackgroundTextureRect is hidden and replaced by a live 3D
##   AI-vs-AI snowball fight (MenuBackdrop + MenuBattle) drawn behind the menu
## - the menu is laid out on the left over a soft gradient scrim
## - "Play Solo" opens the map picker; "Multiplayer" opens the WebRTC lobby menu;
##   "Mods" opens the mods menu (list mods, play a mod map, export a mod .pck)
## - Options (input, audio, video) and Credits reuse the template windows.

const MAP_PICKER_SCENE := "res://scenes/menus/map_picker.tscn"
const MODS_MENU_SCENE := "res://scenes/menus/mods_menu.tscn"
const OPTIONS_SCENE := "res://menuExamples/scenes/windows/main_menu_options_window.tscn"
const CREDITS_SCENE := "res://menuExamples/scenes/windows/main_menu_credits_window.tscn"
const HINT_TEXT := "D-pad / Arrows: select    •    A / Enter: confirm    •    B / Esc: back"

var _backdrop: SubViewportContainer
var _battle: Node = null
var _picker: Control = null
var _mods_menu: Control = null
var _multiplayer_button: Button
var _mods_button: Button
var _title_label: Label
var _subtitle_label: Label
var _hint_label: Label
var _live_label: Label
var _shown_red := -1
var _shown_blue := -1


func _ready() -> void:
	options_packed_scene = load(OPTIONS_SCENE) as PackedScene
	credits_packed_scene = load(CREDITS_SCENE) as PackedScene
	super._ready()
	_build_backdrop()
	_layout_menu()
	_style_buttons()
	_add_footer_labels()
	_start_menu_music()
	# Make sure a previous match (graceful-quit flag, hidden cursor) is reset.
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().auto_accept_quit = true
	Game.mode = Game.Mode.SOLO


func _build_backdrop() -> void:
	var bg := get_node_or_null("BackgroundTextureRect") as TextureRect
	if bg != null:
		bg.visible = false
		bg.texture = null
	_backdrop = MenuBackdrop.create(self, 2)
	_battle = _backdrop.get_node_or_null("BattleViewport/MenuBattle")
	MenuBackdrop.add_left_scrim(self, 0.5, 0.88)


func _layout_menu() -> void:
	_title_label = find_child("TitleLabel", true, false) as Label
	_subtitle_label = find_child("SubTitleLabel", true, false) as Label
	var title_margin := get_node_or_null("MenuContainer/TitleMargin") as MarginContainer
	var title_container := get_node_or_null("MenuContainer/TitleMargin/TitleContainer") as Control
	var subtitle_margin := get_node_or_null("MenuContainer/SubTitleMargin") as MarginContainer
	var buttons_margin := get_node_or_null("MenuContainer/MenuButtonsMargin") as MarginContainer

	# Template structure: MenuContainer is a MarginContainer, so TitleMargin,
	# SubTitleMargin and MenuButtonsMargin overlap and fill the screen. Place
	# each layer with its own top margin instead of stacking them.
	if title_margin != null:
		title_margin.add_theme_constant_override("margin_top", 28)
	if title_container != null:
		title_container.custom_minimum_size = Vector2(0.0, 0.0)
	if _title_label != null:
		_title_label.text = "SNOWBALL\nSTREET"
		_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_title_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_title_label.anchor_left = 0.0
		_title_label.anchor_top = 0.0
		_title_label.anchor_right = 1.0
		_title_label.anchor_bottom = 0.0
		_title_label.offset_left = 68.0
		_title_label.offset_top = 0.0
		_title_label.offset_right = -20.0
		_title_label.offset_bottom = 176.0
		_title_label.add_theme_font_size_override("font_size", 78)
		_title_label.add_theme_color_override("font_color", Color("f8fbff"))
		_title_label.add_theme_color_override("font_outline_color", Color("122a5c"))
		_title_label.add_theme_constant_override("outline_size", 16)
		_title_label.add_theme_constant_override("line_spacing", -22)

	if subtitle_margin != null:
		subtitle_margin.add_theme_constant_override("margin_top", 208)
	if _subtitle_label != null:
		_subtitle_label.text = "The Sloppiest of the Slop"
		_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_subtitle_label.anchor_left = 0.0
		_subtitle_label.anchor_top = 0.0
		_subtitle_label.anchor_right = 1.0
		_subtitle_label.anchor_bottom = 0.0
		_subtitle_label.offset_left = 72.0
		_subtitle_label.offset_top = 0.0
		_subtitle_label.offset_right = -20.0
		_subtitle_label.offset_bottom = 38.0
		_subtitle_label.add_theme_font_size_override("font_size", 26)
		_subtitle_label.add_theme_color_override("font_color", Color("ffd166"))
		_subtitle_label.add_theme_color_override("font_outline_color", Color("122a5c"))
		_subtitle_label.add_theme_constant_override("outline_size", 8)

	if buttons_margin != null:
		buttons_margin.add_theme_constant_override("margin_top", 252)
		buttons_margin.add_theme_constant_override("margin_bottom", 0)
	var box := menu_buttons_box_container as BoxContainer
	box.anchor_left = 0.0
	box.anchor_top = 0.0
	box.anchor_right = 0.0
	box.anchor_bottom = 0.0
	box.offset_left = 68.0
	box.offset_top = 0.0
	box.offset_right = 448.0
	box.offset_bottom = 360.0
	box.grow_horizontal = Control.GROW_DIRECTION_END
	box.grow_vertical = Control.GROW_DIRECTION_END
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	# Six buttons (Play Solo, Multiplayer, Mods, Options, Credits, Exit) share
	# 338 px so they always stay on screen, with room for the footer hint.
	box.add_theme_constant_override("separation", 10)


func _style_buttons() -> void:
	var button_h := 48.0
	new_game_button.text = "Play Solo"
	new_game_button.custom_minimum_size = Vector2(0.0, button_h)
	new_game_button.tooltip_text = "Pick a map and start a solo snowball run (enemies, waves, score)."
	MenuStyle.style_button(new_game_button, MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), 23)

	_multiplayer_button = Button.new()
	_multiplayer_button.name = "MultiplayerButton"
	_multiplayer_button.text = "Multiplayer"
	_multiplayer_button.custom_minimum_size = Vector2(0.0, button_h)
	_multiplayer_button.tooltip_text = "Host or join a player-vs-player snowball fight over WebRTC with a session ID. Up to 8 players."
	MenuStyle.style_button(_multiplayer_button, Color("2ec4b6"), Color(0.08, 0.22, 0.42, 0.95), 23)
	_multiplayer_button.pressed.connect(_on_multiplayer_button_pressed)
	menu_buttons_box_container.add_child(_multiplayer_button)
	menu_buttons_box_container.move_child(_multiplayer_button, 1)

	_mods_button = Button.new()
	_mods_button.name = "ModsButton"
	_mods_button.text = "Mods"
	_mods_button.custom_minimum_size = Vector2(0.0, button_h)
	_mods_button.tooltip_text = "See your mod maps, play them, and export a mod as a .pck file to share."
	MenuStyle.style_button(_mods_button, Color("c4b5fd"), Color(0.17, 0.12, 0.36, 0.95), 23)
	_mods_button.pressed.connect(_on_mods_button_pressed)
	menu_buttons_box_container.add_child(_mods_button)
	menu_buttons_box_container.move_child(_mods_button, 2)

	options_button.custom_minimum_size = Vector2(0.0, button_h)
	MenuStyle.style_button(options_button, MenuStyle.ICE, Color(0.09, 0.20, 0.42, 0.95), 23)
	credits_button.custom_minimum_size = Vector2(0.0, button_h)
	MenuStyle.style_button(credits_button, MenuStyle.ICE, Color(0.09, 0.20, 0.42, 0.95), 23)
	exit_button.custom_minimum_size = Vector2(0.0, button_h)
	MenuStyle.style_button(exit_button, MenuStyle.ROSE, Color(0.24, 0.11, 0.19, 0.95), 23)


func _add_footer_labels() -> void:
	_hint_label = MenuStyle.label(HINT_TEXT, 16, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_LEFT)
	add_child(_hint_label)
	_hint_label.anchor_left = 0.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_right = 0.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = 72.0
	_hint_label.offset_right = 620.0
	_hint_label.offset_top = -42.0
	_hint_label.offset_bottom = -14.0

	_live_label = MenuStyle.label("LIVE AI SNOWBALL FIGHT", 16, MenuStyle.WHITE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_live_label)
	_live_label.anchor_left = 1.0
	_live_label.anchor_top = 1.0
	_live_label.anchor_right = 1.0
	_live_label.anchor_bottom = 1.0
	_live_label.offset_left = -460.0
	_live_label.offset_right = -26.0
	_live_label.offset_top = -68.0
	_live_label.offset_bottom = -38.0


func _start_menu_music() -> void:
	var player := get_node_or_null("BackgroundMusicPlayer") as AudioStreamPlayer
	if player == null:
		return
	if player.stream == null:
		player.stream = GameAudio.make_menu_music()
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus != -1:
		player.bus = "Music"
	player.volume_db = -9.0
	if not player.playing:
		player.play()


func _process(_delta: float) -> void:
	if _battle == null or not is_instance_valid(_battle) or _live_label == null:
		return
	var red := int(_battle.get("red_score"))
	var blue := int(_battle.get("blue_score"))
	if red != _shown_red or blue != _shown_blue:
		_shown_red = red
		_shown_blue = blue
		_live_label.text = "LIVE AI SNOWBALL FIGHT   •   RED %d  —  %d BLUE" % [red, blue]


# -- Button actions -----------------------------------------------------------

## "Play Solo" opens the map picker instead of loading the game directly.
func new_game() -> void:
	_open_map_picker()


func _open_map_picker() -> void:
	if _picker != null and is_instance_valid(_picker):
		return
	# A click during the fade-in intro skips the rest of it so the sub-menu
	# transition always starts from the OpenMainMenu state.
	if _is_in_intro():
		intro_done()
	var packed := load(MAP_PICKER_SCENE) as PackedScene
	if packed == null:
		return
	_picker = _open_sub_menu(packed) as Control
	if _picker == null:
		return
	_picker.connect("map_chosen", _on_map_chosen)
	if _picker.has_method("setup"):
		_picker.call("setup", Game.map_id)


func _on_map_chosen(map_id: String, mode_id: String = "infinite") -> void:
	_start_solo.call_deferred(map_id, mode_id)


func _on_mods_button_pressed() -> void:
	_open_mods_menu()


func _open_mods_menu() -> void:
	if _mods_menu != null and is_instance_valid(_mods_menu):
		return
	if _is_in_intro():
		intro_done()
	var packed := load(MODS_MENU_SCENE) as PackedScene
	if packed == null:
		return
	_mods_menu = _open_sub_menu(packed) as Control
	if _mods_menu == null:
		return
	_mods_menu.connect("play_requested", _on_mod_play_requested)


func _on_mod_play_requested(map_id: String, mode_id: String) -> void:
	_start_solo.call_deferred(map_id, mode_id)


func _start_solo(map_id: String, mode_id: String = "infinite") -> void:
	_picker = null
	_mods_menu = null
	_close_sub_menu()
	Game.start_solo(map_id, mode_id)


func _on_multiplayer_button_pressed() -> void:
	Game.goto_multiplayer_menu()
