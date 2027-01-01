extends Node
## Autoload "Game": session state shared by menus and the match (mode, map,
## username), audio bus setup, saved options and scene changes that go through
## the custom loading screen.

enum Mode { SOLO, MULTIPLAYER }

const MENU_SCENE := "res://scenes/menus/main_menu.tscn"
const MULTIPLAYER_MENU_SCENE := "res://scenes/menus/multiplayer_menu.tscn"
const GAME_SCENE := "res://main.tscn"
const LOADING_SCENE := "res://scenes/loading_screen.tscn"
const REPLAY_VIEWER_SCENE := "res://scenes/replay_viewer.tscn"
const DEFAULT_USERNAME := "Snow Kid"
const LOADING_MIN_TIME := 1.0

var mode: int = Mode.SOLO
var map_id := "street"
## Mode id from GameModes (infinite, arena, koth, ctf, tdm, ffa).
var game_mode := "infinite"
## Custom map seed chosen for a procedural mode (0 = random).
var map_seed := 0
var username := DEFAULT_USERNAME
## Replay file the ReplayViewer should open (set by goto_replay_viewer).
var replay_path := ""

var _loading_screen: CanvasLayer = null
var _loading_busy := false
var _controller_poll := 0.0
var _ui_audio: GameAudio = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_apply_saved_settings()
	ControllerLayout.apply()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _process(delta: float) -> void:
	# Keep the Xbox / Nintendo A-B swap in step with pads plugged in later or
	# bindings changed in Options > Controls.
	_controller_poll += delta
	if _controller_poll >= 0.4:
		_controller_poll = 0.0
		ControllerLayout.apply()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	ControllerLayout.apply()


## Short UI feedback sound for menu navigation and dialog back actions
## (works in every menu and while the tree is paused).
func play_ui(sound: String, pitch: float = 1.0) -> void:
	if _ui_audio == null or not is_instance_valid(_ui_audio):
		_ui_audio = GameAudio.new()
		_ui_audio.name = "UiAudio"
		add_child(_ui_audio)
	_ui_audio.play(sound, pitch)


func _ensure_audio_buses() -> void:
	for bus_name: String in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _apply_saved_settings() -> void:
	var saved_name: Variant = PlayerConfig.get_config(AppSettings.CUSTOM_SECTION, "Username", DEFAULT_USERNAME)
	if saved_name is String:
		username = clean_username(saved_name as String)
	var saved_map: Variant = PlayerConfig.get_config(AppSettings.CUSTOM_SECTION, "LastMap", map_id)
	if saved_map is String:
		map_id = GameMaps.normalize(saved_map as String)
	# Apply saved input bindings, bus volumes and video options.
	AppSettings.set_from_config_and_window(get_window())
	ControllerLayout.apply()


static func clean_username(raw: String) -> String:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		return DEFAULT_USERNAME
	if trimmed.length() > 16:
		trimmed = trimmed.substr(0, 16)
	return trimmed


func set_username(value: String) -> void:
	username = clean_username(value)
	PlayerConfig.set_config(AppSettings.CUSTOM_SECTION, "Username", username)


func set_last_map(id: String) -> void:
	map_id = GameMaps.normalize(id)
	PlayerConfig.set_config(AppSettings.CUSTOM_SECTION, "LastMap", map_id)


func map_name() -> String:
	return GameMaps.display_name(map_id)


## Start a single-player run on the chosen map and solo mode (infinite or
## arena) through the loading screen.
func start_solo(id: String = "", mode_id: String = "infinite", map_seed_value: int = 0) -> void:
	mode = Mode.SOLO
	if id != "":
		set_last_map(id)
	var solo_map := id if id != "" else map_id
	game_mode = GameModes.normalize(mode_id, false)
	if not GameMaps.supports_mode(solo_map, game_mode):
		# Never start a map in a mode it cannot host (the Training Yard only
		# runs the Tutorial: no rival waves, no street neighborhood).
		game_mode = GameModes.TUTORIAL if GameMaps.supports_mode(solo_map, GameModes.TUTORIAL) else GameModes.INFINITE
	map_seed = clampi(map_seed_value, 0, 999999999) if GameModes.uses_map_seed(game_mode) else 0
	Net.leave_game()
	goto_scene(GAME_SCENE, "Loading %s  •  %s" % [map_name(), GameModes.display_name(game_mode)], LOADING_MIN_TIME)


## Called on every peer when the host starts a multiplayer match.
func begin_multiplayer_match(id: String, mode_id: String = "ffa", map_seed_value: int = 0) -> void:
	mode = Mode.MULTIPLAYER
	set_last_map(id)
	game_mode = GameModes.normalize(mode_id, true)
	map_seed = clampi(map_seed_value, 0, 999999999) if GameModes.uses_map_seed(game_mode) else 0
	goto_scene(GAME_SCENE, "Loading %s  •  %s" % [map_name(), GameModes.display_name(game_mode)], LOADING_MIN_TIME)


func goto_scene(path: String, subtitle: String = "", min_time: float = 0.8) -> void:
	if _loading_busy:
		return
	_loading_busy = true
	get_tree().paused = false
	var packed_screen: PackedScene = load(LOADING_SCENE) as PackedScene
	_loading_screen = packed_screen.instantiate() as CanvasLayer
	_loading_screen.name = "LoadingScreen"
	get_tree().root.add_child(_loading_screen)
	await _loading_screen.load_scene(path, subtitle, min_time)
	_loading_busy = false
	_loading_screen = null


func goto_menu() -> void:
	_clear_loading()
	get_tree().paused = false
	get_tree().auto_accept_quit = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(MENU_SCENE)


func goto_multiplayer_menu() -> void:
	_clear_loading()
	get_tree().paused = false
	get_tree().auto_accept_quit = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(MULTIPLAYER_MENU_SCENE)


## Open the replay viewer on a replay file (empty path = newest replay).
func goto_replay_viewer(path: String = "") -> void:
	replay_path = path
	_clear_loading()
	get_tree().paused = false
	get_tree().auto_accept_quit = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(REPLAY_VIEWER_SCENE)


func _clear_loading() -> void:
	_loading_busy = false
	if _loading_screen != null and is_instance_valid(_loading_screen):
		_loading_screen.queue_free()
	_loading_screen = null
