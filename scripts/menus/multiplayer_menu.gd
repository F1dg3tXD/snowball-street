extends Control
## Multiplayer menu + lobby for Snowball Street (WebRTC through the Tube addon).
## Setup view: username, create a session or join one with a 5-character
## session ID. Lobby view: session ID + Copy button, roster (scrolling list for
## up to 8 players, each with their synced colour dot), host-only map and mode
## pickers (ffa, tdm, koth, ctf; only modes the map supports), Start Match
## (host) / waiting note. In team modes the roster shows each player's team.
## The layout fits a 720 px tall canvas (the smallest canvas the stretch mode
## gives) with margins on every side.
## On Net.match_started every peer runs Game.begin_multiplayer_match(map_id,
## mode_id), which loads main.tscn through the custom loading screen.

const NAVY_PANEL := MenuStyle.NAVY_PANEL
const CARD_BG := Color(0.08, 0.16, 0.34, 0.82)
const BUTTON_ICE_BG := Color(0.10, 0.20, 0.40, 0.95)
const BUTTON_PRIMARY_BG := Color(0.15, 0.36, 0.74, 0.96)
const BUTTON_JOIN_BG := Color(0.08, 0.42, 0.40, 0.96)
const BUTTON_LEAVE_BG := Color(0.24, 0.11, 0.19, 0.95)

var _setup_view: VBoxContainer
var _lobby_view: VBoxContainer
var _username_edit: LineEdit
var _join_session_edit: LineEdit
var _name_type_button: Button
var _join_type_button: Button
var _nav: MenuInput = null
var _notice := ""
var _host_hint_label: Label
var _turn_toggle: CheckButton
var _status_label: Label
var _host_button: Button
var _join_button: Button
var _count_label: Label
var _session_label: Label
var _copy_button: Button
var _copy_hint: Label
var _map_label: Label
var _map_hint_label: Label
var _map_controls: HBoxContainer
var _prev_map_button: Button
var _next_map_button: Button
var _mode_label: Label
var _mode_desc_label: Label
var _mode_controls: HBoxContainer
var _prev_mode_button: Button
var _next_mode_button: Button
var _seed_row: HBoxContainer
var _seed_edit: LineEdit
var _seed_type_button: Button
var _seed_random_button: Button
var _seed_hint: Label
var _players_box: VBoxContainer
var _players_scroll: ScrollContainer
var _start_button: Button
var _wait_label: Label
var _lobby_hint: Label
var _back_button: Button
var _leave_button: Button
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().auto_accept_quit = true
	Game.mode = Game.Mode.MULTIPLAYER

	MenuBackdrop.create(self, 2 if OS.has_feature("mobile") else 1)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.03, 0.07, 0.17, 0.66)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	move_child(dim, 1)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build()
	_start_music()

	Net.roster_changed.connect(_on_roster_changed)
	Net.lobby_joined.connect(_on_lobby_joined)
	Net.join_failed.connect(_on_join_failed)
	Net.lobby_left.connect(_on_lobby_left)
	Net.match_started.connect(_on_match_started)
	Net.connection_lost.connect(_on_connection_lost)
	Net.turn_ready.connect(_on_turn_ready)
	Net.start_failed.connect(_on_start_failed)
	Net.start_progress_changed.connect(_on_start_progress_changed)

	_nav = MenuInput.new()
	_nav.name = "LobbyNav"
	add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.on_back = Callable(self, "_on_nav_back")

	if Net.in_lobby:
		if Net.just_returned:
			Net.just_returned = false
			_notice = "Back in the lobby! Pick a map or mode, then start the next round."
		_show_lobby()
	else:
		_show_setup()
	UiScale.scale_screen_root(self)


# -- Construction -------------------------------------------------------------

func _build() -> void:
	var root_margin := MarginContainer.new()
	add_child(root_margin)
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 44)
	root_margin.add_theme_constant_override("margin_right", 44)
	root_margin.add_theme_constant_override("margin_top", 12)
	root_margin.add_theme_constant_override("margin_bottom", 10)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	root_margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title := MenuStyle.label("MULTIPLAYER", 42, MenuStyle.WHITE, Color("1d4fae"), 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	_back_button = MenuStyle.button("Back to Menu", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(200.0, 42.0), 19)
	_back_button.name = "BackToMenuButton"
	_back_button.pressed.connect(_on_back_pressed)
	header.add_child(_back_button)

	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(center)

	var panel := MenuStyle.panel(NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 28)
	panel.custom_minimum_size = Vector2(1040.0, 0.0)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	panel.add_child(MenuStyle.margin(content, 28, 14))

	_setup_view = _build_setup_view()
	content.add_child(_setup_view)
	_lobby_view = _build_lobby_view()
	content.add_child(_lobby_view)

	page.add_child(MenuStyle.label("D-pad: move    •    A / Enter: confirm    •    B / Esc: back", 15, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))


func _build_setup_view() -> VBoxContainer:
	var view := VBoxContainer.new()
	view.name = "SetupView"
	view.add_theme_constant_override("separation", 10)
	view.add_child(MenuStyle.label("Set your name, then create a session or join one with a friend's session ID.", 20, MenuStyle.ICE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))

	var name_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 18, 0)
	view.add_child(name_panel)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 14)
	name_panel.add_child(MenuStyle.margin(name_row, 20, 10))
	var name_caption := MenuStyle.label("YOUR NAME", 21, MenuStyle.SUNNY, MenuStyle.NAVY, 5)
	name_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(name_caption)
	_username_edit = LineEdit.new()
	_username_edit.name = "UsernameEdit"
	_username_edit.max_length = 16
	_username_edit.placeholder_text = Game.DEFAULT_USERNAME
	_username_edit.text = Game.username
	_username_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wire_line_edit(_username_edit, Callable(self, "_open_name_keyboard"))
	MenuStyle.style_line_edit(_username_edit, 320.0)
	name_row.add_child(_username_edit)
	_name_type_button = MenuStyle.button("Type", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(84.0, 42.0), 18)
	_name_type_button.name = "NameTypeButton"
	_name_type_button.focus_mode = Control.FOCUS_ALL
	_name_type_button.tooltip_text = "Open the on-screen keyboard for your name (controller friendly)."
	_name_type_button.pressed.connect(_open_name_keyboard)
	name_row.add_child(_name_type_button)
	var name_note := MenuStyle.label("Shown in the lobby and on the scoreboard.", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	name_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(name_note)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(columns)
	columns.add_child(_build_host_card())
	columns.add_child(_build_join_card())

	_status_label = MenuStyle.label("", 18, MenuStyle.SUNNY, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_status_label.name = "StatusLabel"
	_status_label.custom_minimum_size = Vector2(0.0, 26.0)
	view.add_child(_status_label)
	return view


func _build_host_card() -> PanelContainer:
	var card := MenuStyle.panel(CARD_BG, Color(0.62, 0.85, 1.0, 0.28), 2, 18, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	card.add_child(MenuStyle.margin(col, 22, 14))
	col.add_child(MenuStyle.label("CREATE A SESSION", 28, MenuStyle.SUNNY, MenuStyle.NAVY, 6))
	var desc := MenuStyle.label("Open a session on this PC. Friends join with the 5-character session ID. Up to 8 snowball fighters. Pick the map and mode in the lobby.", 16, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0.0, 48.0)
	col.add_child(desc)

	_host_hint_label = MenuStyle.label("The session ID and a Copy button appear in the lobby.", 17, MenuStyle.ICE, MenuStyle.NAVY, 4)
	_host_hint_label.name = "HostHintLabel"
	_host_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_hint_label.custom_minimum_size = Vector2(0.0, 48.0)
	col.add_child(_host_hint_label)

	_turn_toggle = CheckButton.new()
	_turn_toggle.name = "TurnToggle"
	_turn_toggle.text = "Use relay (TURN) for strict networks"
	_turn_toggle.button_pressed = Net.turn_enabled
	_turn_toggle.add_theme_font_size_override("font_size", 17)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_turn_toggle.add_theme_color_override(color_name, MenuStyle.ICE)
	_turn_toggle.add_theme_color_override("font_outline_color", MenuStyle.NAVY)
	_turn_toggle.add_theme_constant_override("outline_size", 4)
	_turn_toggle.toggled.connect(_on_turn_toggled)
	col.add_child(_turn_toggle)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	_host_button = MenuStyle.button("Create Session", MenuStyle.SUNNY, BUTTON_PRIMARY_BG, Vector2(0.0, 46.0), 22)
	_host_button.name = "HostButton"
	_host_button.pressed.connect(_on_host_pressed)
	col.add_child(_host_button)
	return card


func _build_join_card() -> PanelContainer:
	var card := MenuStyle.panel(CARD_BG, Color(0.62, 0.85, 1.0, 0.28), 2, 18, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	card.add_child(MenuStyle.margin(col, 22, 14))
	col.add_child(MenuStyle.label("JOIN A SESSION", 28, MenuStyle.SUNNY, MenuStyle.NAVY, 6))
	var desc := MenuStyle.label("Type the 5-character session ID from the host. Letters and numbers only.", 17, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0.0, 48.0)
	col.add_child(desc)

	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 10)
	id_row.custom_minimum_size = Vector2(0.0, 48.0)
	col.add_child(id_row)
	var id_caption := MenuStyle.label("Session ID", 19, MenuStyle.WHITE, MenuStyle.NAVY, 4)
	id_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_row.add_child(id_caption)
	_join_session_edit = LineEdit.new()
	_join_session_edit.name = "JoinSessionEdit"
	_join_session_edit.text = ""
	_join_session_edit.placeholder_text = "ABCDE"
	_join_session_edit.max_length = 5
	_join_session_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wire_line_edit(_join_session_edit, Callable(self, "_open_join_keyboard"))
	MenuStyle.style_line_edit(_join_session_edit, 220.0)
	_join_session_edit.custom_minimum_size = Vector2(220.0, 46.0)
	_join_session_edit.text_changed.connect(_on_join_text_changed)
	id_row.add_child(_join_session_edit)
	_join_type_button = MenuStyle.button("Type", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(84.0, 42.0), 18)
	_join_type_button.name = "JoinTypeButton"
	_join_type_button.focus_mode = Control.FOCUS_ALL
	_join_type_button.tooltip_text = "Open the on-screen keyboard for the session ID (controller friendly)."
	_join_type_button.pressed.connect(_open_join_keyboard)
	id_row.add_child(_join_type_button)

	var id_note := MenuStyle.label("Ask the host for the ID shown in their lobby.", 17, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	id_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	id_note.custom_minimum_size = Vector2(0.0, 48.0)
	col.add_child(id_note)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	_join_button = MenuStyle.button("Join Session", Color("2ec4b6"), BUTTON_JOIN_BG, Vector2(0.0, 46.0), 22)
	_join_button.name = "JoinButton"
	_join_button.disabled = true
	_join_button.pressed.connect(_on_join_pressed)
	col.add_child(_join_button)
	return card


func _build_lobby_view() -> VBoxContainer:
	var view := VBoxContainer.new()
	view.name = "LobbyView"
	view.add_theme_constant_override("separation", 6)

	var top := HBoxContainer.new()
	view.add_child(top)
	_count_label = MenuStyle.label("1 / %d PLAYERS" % Net.MAX_PLAYERS, 17, MenuStyle.ICE, MenuStyle.NAVY, 4)
	_count_label.name = "CountLabel"
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count_label)
	_lobby_hint = MenuStyle.label("", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_lobby_hint.name = "LobbyHint"
	top.add_child(_lobby_hint)

	var session_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 16, 0)
	view.add_child(session_panel)
	var session_row := HBoxContainer.new()
	session_row.add_theme_constant_override("separation", 12)
	session_panel.add_child(MenuStyle.margin(session_row, 18, 5))
	var session_caption := MenuStyle.label("SESSION ID", 18, MenuStyle.SUNNY, MenuStyle.NAVY, 5)
	session_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	session_row.add_child(session_caption)
	_session_label = MenuStyle.label("-----", 24, MenuStyle.WHITE, MenuStyle.NAVY, 6)
	_session_label.name = "SessionIdLabel"
	_session_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	session_row.add_child(_session_label)
	_copy_button = MenuStyle.button("Copy", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(100.0, 34.0), 17)
	_copy_button.name = "CopySessionButton"
	_copy_button.pressed.connect(_on_copy_pressed)
	session_row.add_child(_copy_button)
	_copy_hint = MenuStyle.label("Share this ID with your friends.", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_copy_hint.name = "SessionHintLabel"
	_copy_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_copy_hint.clip_text = true
	session_row.add_child(_copy_hint)

	var map_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 16, 0)
	view.add_child(map_panel)
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 10)
	map_panel.add_child(MenuStyle.margin(map_row, 18, 6))
	_map_label = MenuStyle.label("MAP:  SNOWBALL STREET", 22, MenuStyle.WHITE, MenuStyle.NAVY, 6)
	_map_label.name = "LobbyMapLabel"
	_map_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_map_label.clip_text = true
	_map_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_row.add_child(_map_label)
	_map_controls = HBoxContainer.new()
	_map_controls.add_theme_constant_override("separation", 8)
	map_row.add_child(_map_controls)
	_prev_map_button = MenuStyle.button("Prev Map", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(116.0, 34.0), 17)
	_prev_map_button.name = "PrevMapButton"
	_prev_map_button.pressed.connect(_on_map_step.bind(-1))
	_map_controls.add_child(_prev_map_button)
	_next_map_button = MenuStyle.button("Next Map", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(116.0, 34.0), 17)
	_next_map_button.name = "NextMapButton"
	_next_map_button.pressed.connect(_on_map_step.bind(1))
	_map_controls.add_child(_next_map_button)
	_map_hint_label = MenuStyle.label("The host picks the map.", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_map_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_row.add_child(_map_hint_label)

	# Mode row: Free For All, Team Deathmatch, King of the Hill, Capture the Flag.
	var mode_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 16, 0)
	view.add_child(mode_panel)
	var mode_col := VBoxContainer.new()
	mode_col.add_theme_constant_override("separation", 0)
	mode_panel.add_child(MenuStyle.margin(mode_col, 18, 6))
	var mode_heading_row := HBoxContainer.new()
	mode_heading_row.add_theme_constant_override("separation", 10)
	mode_col.add_child(mode_heading_row)
	_mode_label = MenuStyle.label("MODE:  FREE FOR ALL", 22, MenuStyle.WHITE, MenuStyle.NAVY, 6)
	_mode_label.name = "LobbyModeLabel"
	_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_heading_row.add_child(_mode_label)
	_mode_controls = HBoxContainer.new()
	_mode_controls.add_theme_constant_override("separation", 8)
	mode_heading_row.add_child(_mode_controls)
	_prev_mode_button = MenuStyle.button("Prev Mode", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(116.0, 34.0), 17)
	_prev_mode_button.name = "PrevModeButton"
	_prev_mode_button.pressed.connect(_on_mode_step.bind(-1))
	_mode_controls.add_child(_prev_mode_button)
	_next_mode_button = MenuStyle.button("Next Mode", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(116.0, 34.0), 17)
	_next_mode_button.name = "NextModeButton"
	_next_mode_button.pressed.connect(_on_mode_step.bind(1))
	_mode_controls.add_child(_next_mode_button)
	_mode_desc_label = MenuStyle.label("", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_mode_desc_label.name = "LobbyModeDescription"
	_mode_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_col.add_child(_mode_desc_label)
	# Custom map seed for co-op Santa Hunt (procedural neighborhood). The host
	# types it; clients see the host's seed. Empty = random seed.
	_seed_row = HBoxContainer.new()
	_seed_row.name = "LobbySeedRow"
	_seed_row.add_theme_constant_override("separation", 8)
	mode_col.add_child(_seed_row)
	var seed_caption := MenuStyle.label("MAP SEED", 16, MenuStyle.SUNNY, MenuStyle.NAVY, 4)
	seed_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_row.add_child(seed_caption)
	_seed_edit = LineEdit.new()
	_seed_edit.name = "LobbySeedEdit"
	_seed_edit.placeholder_text = "RANDOM"
	_seed_edit.max_length = 9
	_seed_edit.custom_minimum_size = Vector2(120.0, 30.0)
	_seed_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_edit.add_theme_font_size_override("font_size", 16)
	_seed_edit.text_changed.connect(_on_seed_text_changed)
	_seed_row.add_child(_seed_edit)
	_wire_line_edit(_seed_edit, Callable(self, "_open_seed_keyboard"))
	_seed_type_button = MenuStyle.button("Type", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(68.0, 30.0), 15)
	_seed_type_button.name = "LobbySeedTypeButton"
	_seed_type_button.pressed.connect(_open_seed_keyboard)
	_seed_row.add_child(_seed_type_button)
	_seed_random_button = MenuStyle.button("Random", MenuStyle.ICE, BUTTON_ICE_BG, Vector2(92.0, 30.0), 15)
	_seed_random_button.name = "LobbySeedRandomButton"
	_seed_random_button.pressed.connect(_on_seed_random_pressed)
	_seed_row.add_child(_seed_random_button)
	_seed_hint = MenuStyle.label("", 14, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_seed_hint.name = "LobbySeedHint"
	_seed_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_row.add_child(_seed_hint)

	# Roster: scrolls when all 8 players are in, so the buttons below stay on screen.
	var players_panel := MenuStyle.panel(Color(0.07, 0.14, 0.31, 0.82), Color(0.62, 0.85, 1.0, 0.25), 2, 16, 0)
	players_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	players_panel.custom_minimum_size = Vector2(0.0, 140.0)
	var players_pad := MenuStyle.margin(players_panel, 2, 2)
	players_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(players_pad)
	players_pad.add_theme_constant_override("margin_left", 16)
	players_pad.add_theme_constant_override("margin_right", 8)
	_players_scroll = ScrollContainer.new()
	_players_scroll.name = "PlayersScroll"
	_players_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_players_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_players_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	players_pad.add_child(_players_scroll)
	_players_box = VBoxContainer.new()
	_players_box.name = "PlayersBox"
	_players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_box.add_theme_constant_override("separation", 2)
	_players_scroll.add_child(_players_box)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	view.add_child(actions)
	_leave_button = MenuStyle.button("Leave Lobby", MenuStyle.ROSE, BUTTON_LEAVE_BG, Vector2(190.0, 42.0), 20)
	_leave_button.name = "LeaveLobbyButton"
	_leave_button.pressed.connect(_on_leave_lobby_pressed)
	actions.add_child(_leave_button)
	_start_button = MenuStyle.button("Start Match", MenuStyle.SUNNY, BUTTON_PRIMARY_BG, Vector2(230.0, 42.0), 21)
	_start_button.name = "StartMatchButton"
	_start_button.pressed.connect(_on_start_pressed)
	actions.add_child(_start_button)
	_wait_label = MenuStyle.label("Waiting for the host to start the match...", 16, MenuStyle.ICE, MenuStyle.NAVY, 4)
	_wait_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(_wait_label)
	return view


func _start_music() -> void:
	var player := AudioStreamPlayer.new()
	player.name = "MenuMusic"
	player.bus = "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"
	player.stream = GameAudio.make_menu_music()
	player.volume_db = -9.0
	add_child(player)
	player.play()


# -- View switching -----------------------------------------------------------

func _show_setup() -> void:
	_setup_view.visible = true
	_lobby_view.visible = false
	if not _busy:
		_username_edit.text = Game.username
	_refresh_join_button()
	if is_inside_tree():
		_name_type_button.grab_focus.call_deferred()


func _show_lobby() -> void:
	_setup_view.visible = false
	_lobby_view.visible = true
	_refresh_lobby()
	if not is_inside_tree():
		return
	if Net.is_host:
		if Net.is_start_busy():
			_back_button.grab_focus.call_deferred()
		elif _start_button.disabled:
			_next_map_button.grab_focus.call_deferred()
		else:
			_start_button.grab_focus.call_deferred()
	else:
		_leave_button.grab_focus.call_deferred()


func _set_busy(value: bool) -> void:
	_busy = value
	_host_button.disabled = value
	_username_edit.editable = not value
	_turn_toggle.disabled = value
	_refresh_join_button()
	if value and is_inside_tree() and _back_button != null:
		# Keep B / Esc working while a request runs: a focused LineEdit would
		# keep those keys for text editing.
		_back_button.grab_focus.call_deferred()


func _refresh_join_button() -> void:
	if _join_button == null or _join_session_edit == null:
		return
	_join_button.disabled = _busy or _join_session_edit.text.strip_edges() == ""


func _set_status(text: String, is_error: bool) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", MenuStyle.ROSE if is_error else MenuStyle.SUNNY)


func _copy_session_id() -> bool:
	if Net.session_id == "":
		return false
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return false
	DisplayServer.clipboard_set(Net.session_id)
	return true


func _refresh_lobby() -> void:
	if not Net.in_lobby:
		return
	_refresh_seed_row(Net.is_start_busy())
	_session_label.text = Net.session_id if Net.session_id != "" else "-----"
	var list: Array[Dictionary] = Net.get_player_list()
	_count_label.text = "%d / %d PLAYERS" % [list.size(), Net.MAX_PLAYERS]
	var busy := Net.is_start_busy()
	_map_label.text = "MAP:  " + Net.map_title().to_upper()
	_map_controls.visible = Net.is_host
	var map_is_mod := GameMaps.is_mod(Net.map_id) or not GameMaps.has_map(Net.map_id)
	var web_players := Net.has_web_players()
	var map_hint_text := ""
	if Net.is_host:
		if map_is_mod:
			map_hint_text = "Host mod map — sent to everyone when you start."
			if web_players:
				map_hint_text += "  Web players cannot join mod maps."
	elif map_is_mod:
		if Net.map_needs_download():
			map_hint_text = "Host mod map — downloads when the match starts."
		else:
			map_hint_text = "Host mod map"
	if not Net.is_host and Net.map_id.begins_with("mod:"):
		map_hint_text = "Custom map — downloads when the match starts."
	_map_hint_label.text = map_hint_text
	_map_hint_label.visible = map_hint_text != ""
	var modes := _modes_for_current_map()
	var mode_index := modes.find(Net.mode_id)
	_mode_label.text = "MODE:  " + GameModes.display_name(Net.mode_id).to_upper()
	_mode_controls.visible = Net.is_host
	if Net.is_host and modes.size() > 1:
		_mode_desc_label.text = "%s  (Mode %d of %d)" % [GameModes.description(Net.mode_id), maxi(0, mode_index) + 1, modes.size()]
	else:
		_mode_desc_label.text = GameModes.description(Net.mode_id)
	_prev_map_button.disabled = busy
	_next_map_button.disabled = busy
	_prev_mode_button.disabled = busy
	_next_mode_button.disabled = busy
	_wait_label.visible = (not Net.is_host) or busy
	_start_button.visible = Net.is_host
	_start_button.disabled = list.size() < 2 or busy or (map_is_mod and web_players)
	if busy:
		_wait_label.text = Net.start_progress_text()
	_start_button.text = "Sending Map..." if busy and map_is_mod else "Start Match"
	if Net.is_host:
		if busy:
			_lobby_hint.text = "Preparing the match..."
		elif map_is_mod and web_players:
			_lobby_hint.text = "A web player is in the lobby: pick a built-in map or ask them to leave."
		elif list.size() < 2:
			_lobby_hint.text = "Waiting for at least one more player..."
		else:
			_lobby_hint.text = "Everyone in? Start the match!"
	else:
		_lobby_hint.text = "Waiting for the host"
	if _notice != "":
		_lobby_hint.text = _notice
	_lobby_hint.add_theme_color_override("font_color", MenuStyle.SUNNY if _notice != "" else MenuStyle.SOFT)
	for child: Node in _players_box.get_children():
		# Remove old rows at once so the new PlayerRow<id> nodes keep their
		# names when a roster refresh happens in the same frame.
		_players_box.remove_child(child)
		child.queue_free()
	var index := 0
	for entry: Dictionary in list:
		var team := GameModes.team_for_index(index) if GameModes.is_team_mode(Net.mode_id) else GameModes.TEAM_NONE
		# Colour dot uses the same 8-colour palette the match uses, picked from
		# the player's place in the roster (sorted peer ids).
		_players_box.add_child(_make_player_row(entry, GameModes.player_color(index), team))
		index += 1
	_players_scroll.scroll_vertical = 0


func _make_player_row(entry: Dictionary, color: Color, team: int = GameModes.TEAM_NONE) -> HBoxContainer:
	var id := int(entry.get("id", 0))
	var row := HBoxContainer.new()
	row.name = "PlayerRow%d" % id
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0.0, 26.0)
	var dot := Panel.new()
	dot.name = "ColorDot"
	dot.custom_minimum_size = Vector2(13.0, 13.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = color
	dot_style.set_corner_radius_all(7)
	dot.add_theme_stylebox_override("panel", dot_style)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var host_player := id == 1
	var text := str(entry.get("name", "Player"))
	if host_player:
		text += "   (Host)"
	var name_label := MenuStyle.label(text, 19, MenuStyle.SUNNY if host_player else MenuStyle.WHITE, MenuStyle.NAVY, 5)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	if team >= 0:
		row.add_child(MenuStyle.label("TEAM " + GameModes.team_name(team), 15, GameModes.team_color(team).lightened(0.35), MenuStyle.NAVY, 4))
	if id == Net.my_id():
		row.add_child(MenuStyle.label("YOU", 15, MenuStyle.ICE, MenuStyle.NAVY, 4))
	return row


# -- Net signals --------------------------------------------------------------

func _on_roster_changed() -> void:
	if Net.in_lobby:
		if not _lobby_view.visible:
			_show_lobby()
		_refresh_lobby()


func _on_lobby_joined() -> void:
	_set_busy(false)
	_set_status("", false)
	if Net.is_host:
		var copied := _copy_session_id()
		_copy_hint.text = "Session ID copied. Share it with your friends." if copied else "Share this ID with your friends."
	else:
		_copy_hint.text = "Share this ID with your friends."
	_show_lobby()


func _on_join_failed(reason: String) -> void:
	_set_busy(false)
	_show_setup()
	_set_status(reason, true)


func _on_lobby_left() -> void:
	if is_inside_tree() and _setup_view != null and _lobby_view.visible:
		_set_busy(false)
		_show_setup()


func _on_match_started(map_id: String, mode_id: String, _by_host: bool) -> void:
	Game.begin_multiplayer_match(map_id, mode_id, Net.match_seed)


func _on_connection_lost(_reason: String) -> void:
	# Match losses are handled by the game scene itself.
	if not Net.in_match:
		_set_busy(false)
		_show_setup()


func _on_turn_ready(ok: bool) -> void:
	if not Net.turn_enabled:
		return
	if ok:
		_set_status("Relay server ready. You can create the session now.", false)
	else:
		_set_status("No relay server available. You can still create a session.", true)


# -- Button handlers ----------------------------------------------------------

func _apply_username() -> void:
	Game.set_username(_username_edit.text)
	_username_edit.text = Game.username


func _on_join_text_changed(new_text: String) -> void:
	# Same as the tutorial: session IDs are typed in upper case.
	var upper := new_text.to_upper()
	if _join_session_edit.text != upper:
		var caret := _join_session_edit.caret_column
		_join_session_edit.text = upper
		_join_session_edit.caret_column = caret
	_refresh_join_button()


func _on_turn_toggled(pressed: bool) -> void:
	Net.set_turn_enabled(pressed)
	if pressed:
		_set_status("Fetching relay server...", false)
	else:
		_set_status("", false)


func _on_host_pressed() -> void:
	if _busy:
		return
	_apply_username()
	_set_busy(true)
	_set_status("Creating session...", false)
	var err := Net.host_game(Game.username)
	if err != "":
		_set_busy(false)
		_set_status(err, true)


func _on_join_pressed() -> void:
	if _busy:
		return
	_apply_username()
	var raw := _join_session_edit.text.strip_edges().to_upper()
	if raw.is_empty():
		_set_status("Enter the session ID from the host.", true)
		return
	if raw.length() != 5:
		_set_status("Session IDs have 5 characters (A-Z and 1-9).", true)
		return
	if not Net.is_session_id_format_valid(raw):
		_set_status("Session IDs use only A-Z and 1-9 (no 0 or O).", true)
		return
	_set_busy(true)
	_set_status("Joining session %s..." % raw, false)
	var err := Net.join_game(raw, Game.username)
	if err != "":
		_set_busy(false)
		_set_status(err, true)


func _on_copy_pressed() -> void:
	if _copy_session_id():
		_copy_hint.text = "Copied!"
	else:
		_copy_hint.text = "Copy is not available on this display."


## Multiplayer modes this map can play (built-in arena maps support all four).
func _modes_for_current_map() -> Array[String]:
	var out: Array[String] = []
	for candidate: String in GameModes.MULTIPLAYER_MODES:
		if GameMaps.supports_mode(Net.map_id, candidate):
			out.append(candidate)
	if out.is_empty():
		out.assign(GameModes.MULTIPLAYER_MODES)
	return out


func _on_map_step(step: int) -> void:
	if not Net.is_host or Net.is_start_busy():
		return
	_notice = ""
	# Step through the maps that can play the current mode.
	var order := GameMaps.maps_for_mode(Net.mode_id)
	if order.is_empty():
		order = GameMaps.ids()
	if order.is_empty():
		return
	var idx := order.find(GameMaps.normalize(Net.map_id))
	idx = (idx + step + order.size()) % order.size()
	Net.set_map(order[idx])


func _on_mode_step(step: int) -> void:
	if not Net.is_host or Net.is_start_busy():
		return
	_notice = ""
	var modes := _modes_for_current_map()
	if modes.size() < 2:
		return
	var idx := maxi(0, modes.find(Net.mode_id))
	idx = (idx + step + modes.size()) % modes.size()
	Net.set_mode(modes[idx])


func _on_start_pressed() -> void:
	if not Net.is_host or not Net.in_lobby or Net.is_start_busy():
		return
	if Net.get_player_list().size() < 2:
		return
	_notice = ""
	if GameModes.uses_map_seed(Net.mode_id):
		Net.set_match_seed(_seed_to_int())
	Net.start_match()
	if is_inside_tree() and _lobby_view != null and _lobby_view.visible:
		_refresh_lobby()
		if Net.is_start_busy():
			_back_button.grab_focus.call_deferred()


func _on_leave_lobby_pressed() -> void:
	if Net.in_lobby:
		Net.leave_game()
	_notice = ""
	_set_busy(false)
	_set_status("", false)
	_show_setup()


func _on_back_pressed() -> void:
	if Net.in_lobby or _busy:
		Net.leave_game()
	_set_busy(false)
	Game.goto_menu()


func _on_start_failed(reason: String) -> void:
	_notice = reason
	if is_inside_tree() and _lobby_view != null and _lobby_view.visible:
		_refresh_lobby()
	elif is_inside_tree() and _status_label != null:
		_set_status(reason, true)


func _on_start_progress_changed() -> void:
	if is_inside_tree() and _lobby_view != null and _lobby_view.visible:
		_refresh_lobby()


# -- Controller navigation ----------------------------------------------------

## Controller ring for the current view (hidden/disabled buttons are skipped
## by MenuInput). The name and session fields are in the ring, so a keyboard
## player can reach them with Tab or the D-pad and type normally; pad A on a
## field opens its on-screen keyboard, and the Type buttons do the same.
func _nav_ring() -> Array:
	if _lobby_view != null and _lobby_view.visible:
		var out: Array = [_copy_button]
		if Net.is_host:
			out.append_array([_prev_map_button, _next_map_button, _prev_mode_button, _next_mode_button])
			if _seed_row != null and _seed_row.visible:
				out.append_array([_seed_edit, _seed_type_button, _seed_random_button])
			out.append_array([_leave_button, _start_button])
		else:
			out.append(_leave_button)
		out.append(_back_button)
		return out
	return [_username_edit, _name_type_button, _turn_toggle, _host_button, _join_session_edit, _join_type_button, _join_button, _back_button]


## Make a LineEdit work with the controller ring and the keyboard:
##   - reachable with the D-pad ring / Tab, and typing starts when focus lands
##     on it (Godot 4.7 LineEdit only accepts typing while it is "editing";
##     focusing it from the ring does not start editing by itself);
##   - pad A opens its on-screen keyboard (MenuInput consumes the D-pad/stick,
##     so a controller never gets stuck inside the field);
##   - Esc steps back out to its Type button.
func _wire_line_edit(edit: LineEdit, opener: Callable) -> void:
	edit.focus_mode = Control.FOCUS_ALL
	edit.focus_entered.connect(func() -> void:
		if edit.has_method("edit"):
			edit.call("edit")
	)
	edit.gui_input.connect(func(event: InputEvent) -> void:
		if _is_escape_key(event):
			get_viewport().set_input_as_handled()
			_blur_field(edit)
			return
		if _is_controller_confirm(event):
			get_viewport().set_input_as_handled()
			if opener.is_valid():
				opener.call()
	)


func _is_escape_key(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key := event as InputEventKey
	return key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE)


func _is_controller_confirm(event: InputEvent) -> bool:
	if event is InputEventAction:
		var action_ev := event as InputEventAction
		return action_ev.pressed and action_ev.action == "ui_accept"
	if event is InputEventJoypadButton:
		var button_ev := event as InputEventJoypadButton
		return button_ev.pressed and not button_ev.is_echo() and button_ev.is_action("button_a")
	return false


func _blur_field(edit: LineEdit) -> void:
	edit.release_focus()
	if edit == _username_edit:
		_name_type_button.grab_focus.call_deferred()
	elif edit == _join_session_edit:
		_join_type_button.grab_focus.call_deferred()
	elif edit == _seed_edit and _seed_type_button != null:
		_seed_type_button.grab_focus.call_deferred()


func _on_nav_back() -> void:
	var focus_now := get_viewport().gui_get_focus_owner()
	if focus_now is LineEdit:
		# B in a focused field steps back out to its Type button.
		_blur_field(focus_now as LineEdit)
		return
	if _lobby_view != null and _lobby_view.visible:
		if Net.is_start_busy():
			return
		_on_leave_lobby_pressed()
	else:
		_on_back_pressed()


func _open_name_keyboard() -> void:
	_open_keyboard(_username_edit, "YOUR NAME", "name", _username_edit.max_length, _name_type_button)


func _open_join_keyboard() -> void:
	_open_keyboard(_join_session_edit, "SESSION ID", "session", _join_session_edit.max_length, _join_type_button)


func _open_seed_keyboard() -> void:
	if not Net.is_host:
		return
	_open_keyboard(_seed_edit, "MAP SEED", "seed", 9, _seed_type_button)


func _seed_to_int() -> int:
	var txt := _seed_edit.text.strip_edges() if _seed_edit != null else ""
	if txt.is_empty():
		return 0
	return clampi(int(txt), 0, 999999999)


func _on_seed_text_changed(new_text: String) -> void:
	if _seed_edit == null:
		return
	var digits := ""
	for i in new_text.length():
		var c := new_text[i]
		if c >= "0" and c <= "9":
			digits += c
		if digits.length() >= _seed_edit.max_length:
			break
	if _seed_edit.text != digits:
		var caret := _seed_edit.caret_column
		_seed_edit.text = digits
		_seed_edit.caret_column = mini(caret, digits.length())
	if Net.is_host:
		Net.set_match_seed(_seed_to_int())


func _on_seed_random_pressed() -> void:
	if not Net.is_host:
		return
	if _seed_edit != null:
		_seed_edit.text = ""
	Net.set_match_seed(0)


## Show the seed row only for procedural modes (co-op Santa Hunt). Hosts can
## type a seed, clients only see the host's seed.
func _refresh_seed_row(busy: bool) -> void:
	if _seed_row == null or not is_instance_valid(_seed_row):
		return
	var relevant := GameModes.uses_map_seed(Net.mode_id)
	_seed_row.visible = relevant
	if not relevant:
		return
	var host := Net.is_host
	_seed_edit.editable = host and not busy
	_seed_type_button.visible = host
	_seed_random_button.visible = host
	_seed_type_button.disabled = busy
	_seed_random_button.disabled = busy
	if host:
		_seed_hint.visible = false
		if not _seed_edit.has_focus():
			var wanted := str(Net.match_seed) if Net.match_seed > 0 else ""
			if _seed_edit.text != wanted:
				_seed_edit.text = wanted
	else:
		_seed_hint.visible = true
		_seed_hint.text = "Host seed: %s" % (str(Net.match_seed) if Net.match_seed > 0 else "RANDOM")
		if _seed_edit.text != (str(Net.match_seed) if Net.match_seed > 0 else ""):
			_seed_edit.text = str(Net.match_seed) if Net.match_seed > 0 else ""


func _open_keyboard(edit: LineEdit, title: String, mode: String, max_len: int, focus_button: Control) -> void:
	if _nav != null:
		_nav.set_enabled(false)
	var keyboard := OnscreenKeyboard.new()
	keyboard.name = "OnscreenKeyboard"
	add_child(keyboard)
	keyboard.closed.connect(func() -> void:
		if _nav != null and is_instance_valid(_nav):
			_nav.set_enabled(true)
		if focus_button != null and is_instance_valid(focus_button) and is_inside_tree():
			focus_button.grab_focus.call_deferred()
	)
	keyboard.open_for(edit, title, mode, max_len)


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b")):
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		# Keys in a focused field belong to the text field (Z, J, X, K and the
		# movement letters are also game action keys). Esc is handled by the
		# field's gui_input; pad B on a focused field by _on_nav_back.
		return
	get_viewport().set_input_as_handled()
	if _lobby_view != null and _lobby_view.visible:
		_on_leave_lobby_pressed()
	else:
		_on_back_pressed()
