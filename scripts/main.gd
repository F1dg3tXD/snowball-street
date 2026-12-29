extends Node3D
## Snowball Street - main game controller.
##
## Solo Infinite Run: endless streamed street survival. Waves scale with
## distance, enemies spawn near cover and throw snowballs, score = distance +
## 100 per KO. Rival kids can drop health hearts (res://ent/heart.tscn).
##
## Solo Arena Survival: waves of rival kids over a finite arena scene from
## res://maps. The wave grows with time, score = 100 per KO + seconds alive.
##
## Solo Tutorial: guided steps in the Training Yard map (TutorialDirector):
## move, jump, cover, throw, aim, homing shot and lob against a training dummy
## that takes any hit and never goes down.
## Replays and the Play of the Game recap exist for multiplayer matches only;
## a solo game over just shows the result screen, where Start plays again.
##
## Multiplayer (Game.mode == MULTIPLAYER): top-down player-vs-player snowball
## match on a finite arena scene. Modes (GameModes): ffa, tdm, koth, ctf.
## Each peer simulates its own kid, broadcasts its state at 20 Hz through
## MatchSync and spawns every throw locally. Select toggles the scoreboard;
## Start opens the pause menu without pausing the match. When a mode target is
## reached, the match ends with the result overlay.

enum GameState { PLAYING, GAME_OVER }

const ENEMY_CAP := 10
const START_Z := 4.0
const MP_RESPAWN_TIME := 2.6
const MP_STATE_INTERVAL := 0.05
const MP_READY_TIMEOUT := 3.0
const MP_SCOREBOARD_INTERVAL := 0.25
## Replay / Play of the Game flow.
const POTG_DELAY := 1.8
const POTG_HOST_WAIT := 1.4
const POTG_RETURN_DELAY := 1.6
const POTG_RETURN_SKIP_DELAY := 0.9
## Rival kids arrive in waves. The next wave begins only after every enemy of
## the current wave is gone (knocked out, or left behind in the streamed lane).
const ARENA_ENEMY_CAP := 12
const INFINITE_WAVE_BREAK := 1.2
const ARENA_WAVE_BREAK := 2.0
const HEART_SCENE := "res://ent/heart.tscn"
const HEART_DROP_CHANCE := 0.45
const HEART_DROP_EVERY := 3
const TEAM_RED := GameModes.TEAM_RED
const TEAM_BLUE := GameModes.TEAM_BLUE

var state: GameState = GameState.PLAYING
var state_time := 0.0
var mode: int = 0
var map_id := "street"
## Mode id from GameModes: infinite, arena, tutorial, koth, ctf, tdm, ffa.
var game_mode := GameModes.INFINITE
var is_multiplayer := false
## True in solo Arena Survival and in the Tutorial (arena scene, no stream).
var is_arena := false
## True in the solo Tutorial mode (Training Yard).
var is_tutorial := false
## True in team modes (TDM and CTF).
var is_team_mode := false
var my_peer_id := 1
var my_team := GameModes.TEAM_NONE
var player: Player
var world: StreetWorld = null
var arena: Node3D = null
var audio: GameAudio
var camera: FollowCamera
var hud: GameHUD
var pause_menu: PauseMenu
var match_sync: MatchSync
var snow_emitter: CPUParticles3D

var enemies: Array[Enemy] = []
var snowballs: Array[Snowball] = []
var mp_players: Dictionary = {}

var distance := 0.0
## Seconds survived in solo Arena Survival.
var run_time := 0.0
var kos := 0
var score := 0
var wave := 1
var muted := false
var help_visible := false
var downed := false
var scoreboard_visible := false
## Multiplayer: true once a mode target is reached (result overlay is shown).
var match_over := false
## Multiplayer: the local kid is standing inside the hill zone.
var on_hill := false
var hill_points := 0.0
## Multiplayer CTF: team of the flag the local kid carries (-1 = none).
var carrying := -1

var _spawn_timer := 1.6
## Rival kids of the current wave that have already spawned.
var _wave_spawned := 0
## Seconds left of the short break between two cleared waves (0 = no break).
var _wave_break := 0.0
var _enemy_counter := 0
var _rng := RandomNumberGenerator.new()
var _quitting := false
var _respawn_timer := 0.0
var _mp_send_timer := 0.0
var _mp_ready_timer := 0.0
var _mp_sync_enabled := false
var _mp_scoreboard_timer := 0.0
var _match_over_sent := false
var _env_config: Dictionary = {}
var _arena_spawn_timer := 1.4
var _kos_since_heart := 0
var _team_captures: Dictionary = {TEAM_RED: 0, TEAM_BLUE: 0}

## Map entities found in the arena scene.
var _ffa_spawns: Array[Vector3] = []
var _team_spawns: Dictionary = {TEAM_RED: [], TEAM_BLUE: []}
var _flags: Dictionary = {TEAM_RED: null, TEAM_BLUE: null}
var _hill: HillZone = null

## Replay recording for the current match and the Play of the Game recap.
var _replay_recorder: ReplayRecorder = null
var _replay_data: ReplayData = null
var _replay_saved := false
var _replay_saved_path := ""
var _potg_overlay: PotgOverlay = null
var _potg_flow_active := false
var _potg_info_ready := false
var _potg_elapsed := 0.0
var _potg_wait_host := 0.0
var _potg_start_delay := 0.0
var _potg_info: Dictionary = {}
var _return_timer := -1.0
var _lobby_returning := false
var _mobile_controls: MobileControls = null
var _tutorial: TutorialDirector = null

@onready var _camera_node: FollowCamera = $MainCamera
@onready var _world_root: Node3D = $World
@onready var _actors_root: Node3D = $Actors
@onready var _hud_node: GameHUD = $HUD


func _ready() -> void:
	# Main, HUD and the pause menu keep running while the tree is paused so
	# Start and Select keep working. World/Actors/Camera pause in solo.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_camera_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	_world_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	_actors_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	_hud_node.process_mode = Node.PROCESS_MODE_ALWAYS
	camera = _camera_node
	hud = _hud_node
	_rng.randomize()

	# Session settings come from the Game autoload (set by the menus).
	mode = 0
	map_id = "street"
	var game := _session()
	if game != null:
		mode = int(game.get("mode"))
		map_id = GameMaps.normalize(str(game.get("map_id")))
	is_multiplayer = mode == 1
	if is_multiplayer and multiplayer.has_multiplayer_peer():
		my_peer_id = multiplayer.get_unique_id()
	else:
		my_peer_id = 1
	_resolve_mode(game)
	is_tutorial = not is_multiplayer and game_mode == GameModes.TUTORIAL
	is_arena = not is_multiplayer and (game_mode == GameModes.ARENA or is_tutorial)
	is_team_mode = GameModes.is_team_mode(game_mode)

	_setup_environment()
	_create_snow_emitter()

	audio = GameAudio.new()
	audio.name = "GameAudio"
	add_child(audio)

	# Pause menu (Start).
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.closed.connect(_on_pause_closed)
	pause_menu.restart_requested.connect(_on_pause_restart)
	pause_menu.main_menu_requested.connect(_on_pause_main_menu)
	pause_menu.quit_requested.connect(_quit_gracefully)

	if _uses_arena_scene():
		_load_arena_scene()
	else:
		world = StreetWorld.new()
		world.name = "Street"
		world.configure(map_id)
		_world_root.add_child(world)
		world.cover_destroyed.connect(_on_cover_destroyed)
		world.reset_stream()

	player = Player.new()
	player.name = "Player"
	_actors_root.add_child(player)
	player.reset_state()
	player.lane_bounds = not _uses_arena_scene()
	# Solo and multiplayer both use the over-the-shoulder aim camera.
	player.aim_camera = camera
	# Solo: hits grant brief invulnerability. Multiplayer: only respawn
	# (spawn protection) is invulnerable.
	player.hit_grants_invuln = not is_multiplayer
	player.set_active(true)
	player.throw_requested.connect(_on_player_throw)
	player.aiming_changed.connect(_on_player_aiming_changed)
	player.homing_denied.connect(_on_player_homing_denied)
	player.jumped.connect(_on_player_jumped)
	player.crouched_changed.connect(_on_player_crouched)
	player.hit_taken.connect(_on_player_hit)
	player.cover_changed.connect(_on_player_cover_changed)

	camera.target = player
	camera.set_aiming(false, player.facing)
	if is_arena:
		_place_player_in_arena()
	else:
		camera.snap_to(player.global_position)

	get_tree().auto_accept_quit = false
	get_tree().paused = false
	state = GameState.PLAYING
	state_time = 0.0
	var mode_title := "ARENA SURVIVAL" if is_arena else "SOLO RUN"
	if is_tutorial:
		mode_title = "TUTORIAL"
	if is_multiplayer:
		mode_title = GameModes.short_name(game_mode)
	hud.set_mode(is_multiplayer, GameMaps.display_name(map_id), 1, mode_title)
	hud.set_hearts(Player.MAX_HEARTS)
	hud.set_wave(1)
	hud.set_score(0, 0, 0)
	hud.set_cover(false)
	muted = AudioServer.is_bus_mute(0)
	hud.set_muted(muted)
	hud.set_homing(0.0, Player.HOMING_COOLDOWN, true)
	hud.show_playing()
	_reset_run_values()
	audio.play("start")
	if is_multiplayer:
		_setup_multiplayer()
	else:
		if is_arena:
			hud.set_score(0, 0, 0.0, _arena_info())
		if is_tutorial:
			_begin_tutorial()
		else:
			hud.show_wave_banner(1)
	# Touch controls only on mobile / touchscreen web builds, only while playing.
	if MobileControls.is_mobile_device():
		_mobile_controls = MobileControls.new()
		_mobile_controls.name = "MobileControls"
		add_child(_mobile_controls)
		_mobile_controls.set_active(false)
	_begin_replay_recording()


## Pick the requested mode from the session, valid for this map and mode kind.
func _resolve_mode(game: Node) -> void:
	var requested := ""
	if game != null:
		requested = str(game.get("game_mode"))
	if is_multiplayer:
		game_mode = GameModes.normalize(requested, true)
		if not GameMaps.supports_mode(map_id, game_mode):
			game_mode = GameModes.FFA
			for candidate: String in GameModes.MULTIPLAYER_MODES:
				if GameMaps.supports_mode(map_id, candidate):
					game_mode = candidate
					break
	else:
		game_mode = GameModes.normalize(requested, false)
		if not GameMaps.supports_mode(map_id, game_mode):
			game_mode = GameModes.ARENA
			for candidate: String in [GameModes.INFINITE, GameModes.ARENA, GameModes.TUTORIAL]:
				if GameMaps.supports_mode(map_id, candidate):
					game_mode = candidate
					break


## Multiplayer, solo Arena Survival and the Tutorial play on the map's arena
## scene. Only solo Infinite Run uses the streamed street.
func _uses_arena_scene() -> bool:
	return is_multiplayer or game_mode == GameModes.ARENA or game_mode == GameModes.TUTORIAL


func _session() -> Node:
	return get_node_or_null("/root/Game")


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_gracefully()


func _quit_gracefully() -> void:
	if _quitting:
		return
	_quitting = true
	var net := _net()
	if net != null and is_multiplayer:
		net.call("leave_game")
	audio.stop_all()
	# Give the audio server a moment to release stopped voices before exit.
	await get_tree().create_timer(0.12, true, false, true).timeout
	get_tree().quit()


func _reset_run_values() -> void:
	distance = 0.0
	run_time = 0.0
	kos = 0
	score = 0
	wave = 1
	_spawn_timer = 1.6
	_arena_spawn_timer = 1.4
	_wave_spawned = 0
	_wave_break = 0.0
	_enemy_counter = 0
	_kos_since_heart = 0
	downed = false
	_respawn_timer = 0.0
	match_over = false
	on_hill = false
	hill_points = 0.0
	carrying = -1
	_team_captures = {TEAM_RED: 0, TEAM_BLUE: 0}


func _setup_environment() -> void:
	_env_config = GameMaps.get_map(map_id)
	var cfg := _env_config
	var env_node := WorldEnvironment.new()
	env_node.name = "Environment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = GameMaps.color_of(cfg, "sky_top", Color("5aa9ff"))
	sky_mat.sky_horizon_color = GameMaps.color_of(cfg, "sky_horizon", Color("d7edff"))
	sky_mat.ground_horizon_color = GameMaps.color_of(cfg, "ground_horizon", Color("eef6ff"))
	sky_mat.ground_bottom_color = GameMaps.color_of(cfg, "ground_bottom", Color("dbe9fb"))
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = GameMaps.color_of(cfg, "ambient", Color(0.78, 0.87, 1.0))
	env.ambient_light_energy = GameMaps.float_of(cfg, "ambient_energy", 0.72)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = GameMaps.color_of(cfg, "fog", Color(0.84, 0.93, 1.0))
	env.fog_density = GameMaps.float_of(cfg, "fog_density", 0.006)
	env.fog_sky_affect = 0.2
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_saturation = 1.1
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-58.0, -35.0, 0.0)
	sun.light_color = GameMaps.color_of(cfg, "sun_color", Color(1.0, 0.96, 0.88))
	sun.light_energy = GameMaps.float_of(cfg, "sun_energy", 1.25)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.3
	sun.light_angular_distance = 1.6
	add_child(sun)


func _create_snow_emitter() -> void:
	snow_emitter = CPUParticles3D.new()
	snow_emitter.name = "FallingSnow"
	snow_emitter.amount = 280
	snow_emitter.lifetime = 6.5
	snow_emitter.preprocess = 6.5
	snow_emitter.emitting = true
	snow_emitter.local_coords = false
	snow_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow_emitter.emission_box_extents = Vector3(20.0, 0.5, 14.0)
	snow_emitter.direction = Vector3(0.0, -1.0, 0.0)
	snow_emitter.spread = 22.0
	snow_emitter.gravity = Vector3(0.5, -0.9, 0.0)
	snow_emitter.initial_velocity_min = 1.1
	snow_emitter.initial_velocity_max = 2.2
	snow_emitter.scale_amount_min = 0.10
	snow_emitter.scale_amount_max = 0.20
	snow_emitter.color = GameMaps.color_of(_env_config, "snow_tint", Color(1.0, 1.0, 1.0, 0.95))
	var flake := SphereMesh.new()
	flake.radius = 0.5
	flake.height = 1.0
	flake.radial_segments = 6
	flake.rings = 3
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 1.0, 1.0, 0.92)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = fm
	snow_emitter.mesh = flake
	snow_emitter.position = Vector3(0.0, 10.5, 0.0)
	_world_root.add_child(snow_emitter)


func _process(delta: float) -> void:
	state_time += delta
	_update_snow_position()

	if Input.is_action_just_pressed("select"):
		_on_select_pressed()

	if state == GameState.PLAYING and not pause_menu.is_open():
		if is_multiplayer:
			_update_multiplayer(delta)
		else:
			_update_playing(delta)

	if state == GameState.PLAYING and player != null:
		hud.set_homing(player.homing_cooldown, Player.HOMING_COOLDOWN, player.homing_cooldown <= 0.0)

	_update_replay_recording(delta)
	_update_potg_flow(delta)
	if _mobile_controls != null:
		# On a result screen without a recap (all solo game overs, the tutorial
		# complete screen and the end of a multiplayer match) the touch controls
		# switch to result mode, which draws only START so the player can never
		# get stuck without buttons.
		var paused := pause_menu.is_open()
		var pad_live := state == GameState.PLAYING and not match_over and not paused and _potg_overlay == null
		var on_result := (state == GameState.GAME_OVER or (is_multiplayer and match_over)) and not paused and _potg_overlay == null
		_mobile_controls.set_active(pad_live or on_result, on_result and not pad_live)


func _update_snow_position() -> void:
	if snow_emitter == null or player == null:
		return
	if _uses_arena_scene():
		snow_emitter.global_position = Vector3(player.global_position.x, 12.0, player.global_position.z)
		return
	snow_emitter.global_position = Vector3(player.global_position.x * 0.4, 10.5, player.global_position.z - 4.0)


# -- Arena scene loading -------------------------------------------------------

## Instantiate the map's arena scene (res://maps/<id>.tscn or a mod scene),
## collect its gameplay entities and listen for cover breakage.
func _load_arena_scene() -> void:
	if arena != null and is_instance_valid(arena):
		_world_root.remove_child(arena)
		arena.queue_free()
	arena = null
	_ffa_spawns.clear()
	(_team_spawns[TEAM_RED] as Array).clear()
	(_team_spawns[TEAM_BLUE] as Array).clear()
	_flags = {TEAM_RED: null, TEAM_BLUE: null}
	_hill = null
	var path := GameMaps.scene_path(map_id)
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Main: arena scene missing for map %s (%s)" % [map_id, path])
		return
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Main: arena scene is not a scene: %s" % path)
		return
	arena = packed.instantiate() as Node3D
	if arena == null:
		push_warning("Main: arena scene root is not a Node3D: %s" % path)
		return
	arena.name = "Arena"
	_world_root.add_child(arena)
	_collect_map_entities()
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and cover.is_inside_tree() and not cover.destroyed.is_connected(_on_cover_destroyed):
			cover.destroyed.connect(_on_cover_destroyed)


func _collect_map_entities() -> void:
	if arena == null:
		return
	for node: Node in arena.find_children("*", "", true, false):
		if node is FfaSpawn:
			_ffa_spawns.append((node as Node3D).global_position)
		elif node is TeamSpawn:
			var team := (node as TeamSpawn).team
			if team != TEAM_BLUE:
				team = TEAM_RED
			(_team_spawns[team] as Array).append((node as Node3D).global_position)
		elif node is FlagPoint:
			var flag := node as FlagPoint
			_flags[flag.team if flag.team == TEAM_BLUE else TEAM_RED] = flag
		elif node is HillZone:
			_hill = node as HillZone
	# Fallback spawn ring if a mod map has no spawn entities for a mode. One
	# spot per possible player (up to GameModes.MAX_PLAYERS).
	if _ffa_spawns.is_empty():
		for i in GameModes.MAX_PLAYERS:
			var angle := TAU * float(i) / float(GameModes.MAX_PLAYERS)
			_ffa_spawns.append(Vector3(cos(angle) * 8.0, 0.0, sin(angle) * 8.0))
	# The entity pads, flags, hill ring and labels are editor-only debug shapes:
	# each entity hides them in its own _ready(), so nothing else to do here.


func _look_for(pos: Vector3) -> Vector3:
	var dir := Vector3(-pos.x, 0.0, -pos.z)
	if dir.length() < 0.5:
		return Vector3(0.0, 0.0, -1.0)
	return dir.normalized()


func _place_player_in_arena() -> void:
	var pos := Vector3(0.0, 0.0, 6.0)
	if not _ffa_spawns.is_empty():
		pos = _ffa_spawns[0]
	player.lane_bounds = false
	player.set_spawn(pos, _look_for(pos))
	camera.set_aiming(false, player.facing)
	camera.snap_to(player.global_position)


# -- Start / Select -----------------------------------------------------------

## Start is read as an input event instead of polled, so a focused button in
## the pause menu keeps ownership of Enter (ui_accept) and closing the menu
## with gamepad Start cannot reopen it in the same frame.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if not event.is_action_pressed("start"):
		return
	if pause_menu.is_open():
		# While the pause menu is open its focused buttons consume Enter, Space
		# and pad A (ui_accept) themselves, and PauseMenu closes on Escape or
		# gamepad Start. Main must not also react to Enter here.
		return
	_on_start_pressed()
	get_viewport().set_input_as_handled()


func _on_start_pressed() -> void:
	if state == GameState.GAME_OVER:
		_start_new_game()
		return
	if state == GameState.PLAYING:
		_open_pause_menu()


func _open_pause_menu() -> void:
	if is_multiplayer:
		# The match keeps running for everyone; the local kid just stops and
		# gives up the hill and any carried flag, so a paused kid cannot block
		# the other players.
		if not downed and not match_over:
			player.set_active(false)
			on_hill = false
			carrying = -1
			_set_carried_local_rec()
			_refresh_flag_looks()
			_send_mp_state()
		_set_scoreboard(false)
		pause_menu.open(true)
	else:
		player.on_game_paused()
		get_tree().paused = true
		pause_menu.open(false)


func _on_pause_closed() -> void:
	if is_multiplayer:
		if not downed and not match_over and state == GameState.PLAYING:
			player.set_active(true)
	else:
		if state != GameState.GAME_OVER:
			get_tree().paused = false
		hud.set_cover(player.is_protected())


func _on_pause_restart() -> void:
	if is_multiplayer:
		return
	_force_close_pause()
	_start_new_game()


func _on_pause_main_menu() -> void:
	_force_close_pause()
	if is_multiplayer:
		var net := _net()
		if net != null:
			net.call("leave_game")
	var game := _session()
	if game != null:
		game.call("goto_menu")
	else:
		get_tree().paused = false
		get_tree().reload_current_scene()


func _force_close_pause() -> void:
	if pause_menu.is_open():
		pause_menu.close()


func _on_select_pressed() -> void:
	if state != GameState.PLAYING or pause_menu.is_open():
		return
	if is_multiplayer:
		_set_scoreboard(not scoreboard_visible)
		return
	# Solo: Select toggles mute and the help overlay together.
	muted = audio.toggle_mute()
	hud.set_muted(muted)
	help_visible = hud.toggle_help()


func _set_scoreboard(shown: bool) -> void:
	scoreboard_visible = shown and is_multiplayer
	hud.set_scoreboard_visible(scoreboard_visible)
	if scoreboard_visible:
		_mp_scoreboard_timer = MP_SCOREBOARD_INTERVAL
		hud.set_scoreboard_rows(_build_scoreboard_rows())


func _start_new_game() -> void:
	if is_multiplayer:
		return
	get_tree().paused = false
	_cancel_potg_flow()
	if pause_menu.is_open():
		pause_menu.close()
	_clear_transient_actors()
	enemies.clear()
	snowballs.clear()
	player.reset_state()
	if _uses_arena_scene():
		_load_arena_scene()
		_place_player_in_arena()
	else:
		world.reset_stream()
		camera.set_aiming(false, player.facing)
		camera.snap_to(player.global_position)
	player.set_active(true)
	_reset_run_values()

	state = GameState.PLAYING
	state_time = 0.0
	muted = AudioServer.is_bus_mute(0)
	hud.show_playing()
	hud.set_muted(muted)
	hud.set_hearts(player.hearts)
	hud.set_wave(wave)
	if is_arena:
		hud.set_score(0, 0, 0.0, _arena_info())
	else:
		hud.set_score(0, 0, 0)
	hud.set_cover(false)
	hud.set_homing(0.0, Player.HOMING_COOLDOWN, true)
	audio.play("start")
	if is_tutorial:
		_begin_tutorial()
	else:
		hud.show_wave_banner(1)
	_begin_replay_recording()


## Freeze a solo run on its result screen. Returns false when the run already
## ended. Shared by the solo game over and the tutorial complete screen.
func _freeze_solo_run() -> bool:
	if state == GameState.GAME_OVER:
		return false
	state = GameState.GAME_OVER
	state_time = 0.0
	player.set_active(false)
	for enemy in enemies:
		if is_instance_valid(enemy):
			enemy.active = false
	get_tree().paused = true
	hud.set_cover(false)
	return true


func _trigger_game_over() -> void:
	if not _freeze_solo_run():
		return
	var details := ""
	if is_arena:
		details = "TIME %d s  •  KNOCKOUTS %d  •  WAVE %d" % [int(run_time), kos, wave]
	audio.play("game_over")
	# Solo runs never record a replay and have no Play of the Game recap: the
	# result screen is the end state, and Start plays again right away.
	hud.show_game_over(score, kos, int(distance), details)


## Tutorial finished: same result screen as a solo game over so Start plays the
## tutorial again.
func _trigger_tutorial_complete() -> void:
	if not _freeze_solo_run():
		return
	audio.play("win")
	# The tutorial is not scored (the training dummy never goes down), so the
	# result screen hides the FINAL SCORE row.
	hud.show_match_over("TUTORIAL COMPLETE!", "MOVE  •  JUMP  •  COVER  •  THROW  •  AIM  •  HOMING  •  LOB", 0, true, "You are ready for Snowball Street!", false)
	hud.set_result_prompt("PRESS START TO PLAY AGAIN")

func _clear_transient_actors() -> void:
	for child in _actors_root.get_children():
		if child == player:
			continue
		if child is Enemy:
			(child as Enemy).despawn()
		elif child is Snowball:
			(child as Snowball).despawn()
		else:
			child.queue_free()


# -- Solo playing loop --------------------------------------------------------

func _update_playing(delta: float) -> void:
	if not player.active:
		return
	if is_tutorial:
		_update_tutorial(delta)
		return
	if is_arena:
		_update_arena(delta)
		return

	distance = maxf(distance, START_Z - player.global_position.z)
	score = int(distance) + kos * 100
	world.update_stream(player.global_position.z)
	hud.set_score(score, kos, int(distance))

	_cleanup_actors()
	_update_solo_wave(delta, false)


## Solo Arena Survival: fight waves over the whole arena map.
func _update_arena(delta: float) -> void:
	run_time += delta
	score = kos * 100 + int(run_time)
	hud.set_score(score, kos, 0.0, _arena_info())

	_cleanup_actors()
	_update_solo_wave(delta, true)


## Number of rival kids in one wave.
func _wave_size(wave_number: int) -> int:
	if is_arena:
		return mini(ARENA_ENEMY_CAP, 3 + wave_number * 2)
	return mini(ENEMY_CAP, 3 + wave_number)


func _wave_spawn_interval(wave_number: int) -> float:
	if is_arena:
		return maxf(0.6, 2.0 - 0.16 * float(wave_number - 1))
	return maxf(0.7, 2.25 - 0.12 * float(wave_number - 1))


## Wave flow for both solo modes: spawn the current wave's rival kids, wait
## until every one of them is gone, then take a short break and start the next
## wave. The next wave never arrives while an earlier rival kid is still up.
func _update_solo_wave(delta: float, arena: bool) -> void:
	if _wave_break > 0.0:
		_wave_break = maxf(0.0, _wave_break - delta)
		if _wave_break <= 0.0:
			_begin_wave(wave + 1)
		return
	var size := _wave_size(wave)
	if _wave_spawned >= size and enemies.is_empty():
		_wave_break = ARENA_WAVE_BREAK if arena else INFINITE_WAVE_BREAK
		hud.show_toast("WAVE %d CLEARED!" % wave, 1.5)
		return
	if _wave_spawned >= size:
		return
	if arena:
		_arena_spawn_timer -= delta
		if _arena_spawn_timer > 0.0:
			return
		if _spawn_arena_enemy():
			_wave_spawned += 1
			_arena_spawn_timer = _wave_spawn_interval(wave) * _rng.randf_range(0.85, 1.15)
		else:
			_arena_spawn_timer = 0.2
	else:
		_spawn_timer -= delta
		if _spawn_timer > 0.0:
			return
		_spawn_enemy()
		_wave_spawned += 1
		_spawn_timer = _wave_spawn_interval(wave) * _rng.randf_range(0.85, 1.15)


func _begin_wave(wave_number: int) -> void:
	wave = wave_number
	_wave_spawned = 0
	_wave_break = 0.0
	_spawn_timer = 0.6
	_arena_spawn_timer = 0.6
	hud.set_wave(wave)
	if is_arena:
		hud.set_score(score, kos, 0.0, _arena_info())
	hud.show_wave_banner(wave)
	audio.play("wave")


func _arena_info() -> String:
	if is_tutorial:
		return "TUTORIAL"
	return "WAVE %d  •  %d s" % [wave, int(run_time)]


## Solo Tutorial: guided steps in the Training Yard. No waves, no timer.
func _update_tutorial(delta: float) -> void:
	score = kos * 100
	hud.set_score(score, kos, 0.0, _arena_info())
	_cleanup_actors()
	if _tutorial != null:
		_tutorial.update(delta)


func _begin_tutorial() -> void:
	if _tutorial == null:
		_tutorial = TutorialDirector.new()
		_tutorial.name = "TutorialDirector"
		add_child(_tutorial)
		_tutorial.finished.connect(_on_tutorial_finished)
	_tutorial.begin(self, player, hud)


func _on_tutorial_finished() -> void:
	if state == GameState.PLAYING:
		_trigger_tutorial_complete()


## Create the tutorial training dummy. It has no health and never goes down,
## so the throwing lessons can hit it as often as they like.
func _tutorial_spawn_dummy(pos: Vector3) -> TrainingDummy:
	var dummy := TrainingDummy.new()
	dummy.name = "TrainingDummy"
	dummy.position = pos
	_actors_root.add_child(dummy)
	return dummy


## Pick a clear spot for the training dummy `distance` metres in front of the
## kid, turning away from snowbanks or other cover in the line of throw.
func tutorial_target_spot(distance: float) -> Vector3:
	var base := player.global_position
	var facing := Vector3(player.facing.x, 0.0, player.facing.z)
	if facing.length() < 0.05:
		facing = Vector3(0.0, 0.0, -1.0)
	facing = facing.normalized()
	for offset: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, PI]:
		var pos := base + facing.rotated(Vector3.UP, offset) * distance
		pos.x = clampf(pos.x, -15.5, 15.5)
		pos.z = clampf(pos.z, -15.5, 15.5)
		pos.y = 0.0
		if Vector2(pos.x - base.x, pos.z - base.z).length() < 2.5:
			continue
		if not _enemy_spot_free(pos):
			continue
		if _tutorial_line_clear(base + Vector3(0.0, 1.0, 0.0), pos + Vector3(0.0, 1.0, 0.0)):
			return pos
	var fallback := base + facing * distance
	fallback.y = 0.0
	return Vector3(clampf(fallback.x, -15.5, 15.5), 0.0, clampf(fallback.z, -15.5, 15.5))


func _tutorial_line_clear(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return space.intersect_ray(query).is_empty()


func _spawn_enemy() -> void:
	var near_z := player.global_position.z - 14.0
	var far_z := player.global_position.z - 30.0
	var anchor := world.pick_enemy_anchor(_rng, near_z, far_z)
	for attempt in 5:
		var crowded := false
		for other in enemies:
			if is_instance_valid(other) and Vector2(other.global_position.x - anchor.x, other.global_position.z - anchor.z).length() < 1.8:
				crowded = true
				break
		if not crowded:
			break
		anchor = world.pick_enemy_anchor(_rng, near_z + 2.0, far_z - 2.0)
	anchor.z = minf(anchor.z, player.global_position.z - 11.0)

	_add_enemy(anchor, true)


## Arena survival: pick a free spawn point from the map entities, away from the
## player, and let the rival kid hold that spot and throw lobs. Returns false
## when no free spot was found so the wave can retry shortly.
func _spawn_arena_enemy() -> bool:
	var candidates: Array[Vector3] = []
	candidates.append_array(_ffa_spawns)
	candidates.append_array(_team_spawns[TEAM_RED] as Array)
	candidates.append_array(_team_spawns[TEAM_BLUE] as Array)
	var best := Vector3.INF
	var best_dist := -1.0
	for i in 18:
		var pos: Vector3
		if not candidates.is_empty() and i < 10:
			pos = candidates[_rng.randi() % candidates.size()]
		else:
			var angle := _rng.randf_range(0.0, TAU)
			var radius := _rng.randf_range(7.0, 17.5)
			pos = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var dist := Vector2(pos.x - player.global_position.x, pos.z - player.global_position.z).length()
		if dist < 8.0 or dist > 26.0:
			continue
		if not _enemy_spot_free(pos):
			continue
		if dist > best_dist:
			best_dist = dist
			best = pos
			if dist > 13.0 and _rng.randf() < 0.5:
				break
	if best == Vector3.INF:
		return false
	_add_enemy(best, false)
	return true


func _add_enemy(pos: Vector3, use_lane_bounds: bool) -> void:
	var enemy := Enemy.new()
	enemy.name = "Enemy_%02d" % _enemy_counter
	_enemy_counter += 1
	enemy.setup(wave, _rng.randi() % 4, player, pos, _rng.randi())
	enemy.lane_bounds = use_lane_bounds
	_actors_root.add_child(enemy)
	enemy.throw_requested.connect(_on_enemy_throw)
	enemy.defeated.connect(_on_enemy_defeated)
	enemies.append(enemy)


func _enemy_spot_free(pos: Vector3) -> bool:
	for other in enemies:
		if is_instance_valid(other) and Vector2(other.global_position.x - pos.x, other.global_position.z - pos.z).length() < 2.4:
			return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var shape := SphereShape3D.new()
	shape.radius = 0.55
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.75, 0.0))
	query.collision_mask = 1
	return space.intersect_shape(query, 1).is_empty()


func _cleanup_actors() -> void:
	for i in range(snowballs.size() - 1, -1, -1):
		var ball := snowballs[i]
		if not is_instance_valid(ball) or not ball.active:
			snowballs.remove_at(i)

	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		if not is_instance_valid(enemy) or enemy.is_knocked_out():
			enemies.remove_at(i)
			continue
		if not is_arena and world != null and enemy.global_position.z > player.global_position.z + 28.0:
			enemy.despawn()
			enemies.remove_at(i)


# -- Snowballs ----------------------------------------------------------------

func _on_player_throw(direction: Vector3, mode_name: String, origin: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	if is_multiplayer:
		if match_sync == null or not _mp_sync_enabled:
			return
		# The throw goes through MatchSync so every peer spawns the same ball.
		if multiplayer.has_multiplayer_peer():
			match_sync.broadcast_throw(mode_name, origin, direction)
		else:
			_on_mp_throw(my_peer_id, mode_name, origin, direction)
		return
	_spawn_snowball("player", mode_name, origin, direction, 14.0)
	_play_throw_sound(mode_name)
	if _tutorial != null:
		# strafe_holding is still set while B is released: "aimed" + strafe = lob.
		_tutorial.notify_throw(mode_name, player.strafe_holding)
	_replay_add_event("throw", {"peer": my_peer_id, "v": origin, "v2": direction.normalized(), "mode": mode_name, "speed": _replay_throw_speed(mode_name)})


func _on_player_homing_denied() -> void:
	hud.flash_homing()
	audio.play("deny", 0.95)


func _play_throw_sound(mode_name: String) -> void:
	match mode_name:
		"homing":
			audio.play("homing")
		"aimed":
			audio.play("throw", 1.05)
		_:
			audio.play("throw")


## Enemy throws arrive from the rival kid's hand. Turn them into a lob arc so
## the snowball clears the kid's own cover and comes down on the player.
func _on_enemy_throw(origin: Vector3, target_pos: Vector3, speed: float) -> void:
	if state != GameState.PLAYING or is_multiplayer:
		return
	var to := target_pos - origin
	var flat := Vector2(to.x, to.z)
	if flat.length() < 0.01:
		return
	var flight := clampf(flat.length() / maxf(speed, 1.0), 0.55, 1.15)
	var target_y := 0.95
	var vy := (target_y - origin.y + 0.5 * Snowball.GRAVITY * flight * flight) / flight
	var vel := Vector3(flat.x / flight, vy, flat.y / flight)
	_spawn_snowball("enemy", "lob", origin, vel.normalized(), vel.length())
	audio.play("throw", 0.82)
	_replay_add_event("throw", {"peer": 0, "v": origin, "v2": vel.normalized(), "mode": "lob", "speed": vel.length()})


func _spawn_snowball(team: String, mode_name: String, origin: Vector3, dir: Vector3, speed: float, owner_peer: int = 0, mp: bool = false) -> Snowball:
	var ball := Snowball.new()
	ball.name = "Snowball"
	ball.team = team
	ball.owner_peer = owner_peer
	ball.is_multiplayer = mp
	match mode_name:
		"homing":
			ball.mode = Snowball.Mode.HOMING
			ball.radius = 0.21
			ball.speed = 14.5
			ball.life = 3.6
		"aimed":
			# Aimed throws fly in an arc: up/down pitch plus gravity.
			ball.mode = Snowball.Mode.AIMED
			ball.radius = 0.18
			ball.speed = Player.AIMED_THROW_SPEED
			ball.life = 3.4
			ball.arc_gravity = Snowball.GRAVITY
		"lob":
			# Enemy lob: gravity arc from the rival kid's hand.
			ball.mode = Snowball.Mode.NORMAL
			ball.radius = 0.2
			ball.speed = speed
			ball.life = 2.6
			ball.arc_gravity = Snowball.GRAVITY
		_:
			ball.mode = Snowball.Mode.NORMAL
			ball.radius = 0.2
			ball.speed = speed
			ball.life = 2.6
	ball.direction = dir.normalized()
	ball.target_player = player
	ball.position = origin
	_actors_root.add_child(ball)
	ball.splatted.connect(_on_snowball_splatted)
	if mp:
		ball.struck_local.connect(_on_ball_struck_local)
	snowballs.append(ball)
	return ball


func _on_snowball_splatted(_pos: Vector3, blocked: bool) -> void:
	if blocked:
		audio.play("block", 1.15)


# -- Hearts (solo) -------------------------------------------------------------

## Rival kids in solo modes can drop a health heart: 45% chance per KO, and
## always on the third KO in a row without a drop.
func _maybe_drop_heart(pos: Vector3) -> void:
	_kos_since_heart += 1
	if _kos_since_heart >= HEART_DROP_EVERY or _rng.randf() < HEART_DROP_CHANCE:
		_kos_since_heart = 0
		_spawn_heart(pos)


func _spawn_heart(pos: Vector3) -> HeartPickup:
	if not ResourceLoader.exists(HEART_SCENE):
		return null
	var packed := load(HEART_SCENE) as PackedScene
	if packed == null:
		return null
	var heart := packed.instantiate() as HeartPickup
	if heart == null:
		return null
	heart.name = "HealthHeart"
	heart.position = Vector3(pos.x, 0.0, pos.z)
	_actors_root.add_child(heart)
	heart.collected.connect(_on_heart_collected)
	_replay_add_event("heart", {"peer": my_peer_id, "v": Vector3(pos.x, 0.0, pos.z)})
	return heart


func _on_heart_collected(heal_amount: int) -> void:
	if is_multiplayer or state != GameState.PLAYING:
		return
	var gained := player.heal(heal_amount)
	if gained > 0:
		hud.set_hearts(player.hearts)
		audio.play("heart")
		hud.show_toast("HEART  +%d" % gained, 1.3)


# -- Player / enemy / cover events -------------------------------------------

func _on_player_aiming_changed(aiming: bool) -> void:
	if state != GameState.PLAYING:
		camera.set_aiming(false, player.facing)
		return
	# Holding B swings the camera over the shoulder in solo and multiplayer.
	camera.set_aiming(aiming, player.facing)


func _on_player_jumped() -> void:
	if state == GameState.PLAYING:
		audio.play("jump")
	if _tutorial != null and state == GameState.PLAYING:
		_tutorial.notify_jump()


func _on_player_crouched(crouched: bool) -> void:
	if state == GameState.PLAYING:
		audio.play("crouch", 0.9 if crouched else 1.35)
	if not crouched:
		hud.set_cover(false)


func _on_player_cover_changed(in_cover: bool) -> void:
	hud.set_cover(in_cover and state == GameState.PLAYING)


func _on_player_hit(hearts_left: int) -> void:
	hud.set_hearts(hearts_left)
	camera.add_shake(0.8)
	audio.play("hit")
	if is_multiplayer:
		if hearts_left <= 0:
			_on_local_down()
		return
	if hearts_left <= 0:
		_trigger_game_over()


func _on_enemy_defeated(_enemy: Enemy, pos: Vector3) -> void:
	if is_multiplayer or state != GameState.PLAYING:
		return
	kos += 1
	if is_tutorial:
		score = kos * 100
		hud.set_score(score, kos, 0.0, _arena_info())
	elif is_arena:
		score = kos * 100 + int(run_time)
		hud.set_score(score, kos, 0.0, _arena_info())
	else:
		score = int(distance) + kos * 100
		hud.set_score(score, kos, int(distance))
	audio.play("ko")
	_replay_add_event("hit", {"peer": my_peer_id, "victim": 0, "v": pos + Vector3(0.0, 0.8, 0.0), "value": 2})
	if not is_tutorial:
		_maybe_drop_heart(pos)


func _on_cover_destroyed(_cover: Cover, pos: Vector3) -> void:
	audio.play("crash", 0.9)
	# Only clear the badge if this was the cover protecting the player; Player's
	# cover_changed signal finishes the sync if protection is lost this frame.
	hud.set_cover(player.is_protected() and state == GameState.PLAYING)
	_spawn_puff(pos + Vector3(0.0, 0.55, 0.0))


func _spawn_puff(pos: Vector3, color: Color = Color("f6faff")) -> void:
	var burst := CPUParticles3D.new()
	burst.name = "CoverPuff"
	burst.amount = 22
	burst.lifetime = 0.55
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.randomness = 0.5
	burst.local_coords = false
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.gravity = Vector3(0.0, -6.0, 0.0)
	burst.initial_velocity_min = 1.8
	burst.initial_velocity_max = 4.5
	burst.scale_amount_min = 0.7
	burst.scale_amount_max = 1.6
	var puff := SphereMesh.new()
	puff.radius = 0.11
	puff.height = 0.22
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = GameVisuals.mat(color, 0.7)
	burst.mesh = puff
	burst.position = pos
	_actors_root.add_child(burst)
	burst.emitting = true
	# Capture only the instance id: the puff may be cleared by a restart first.
	var burst_id := burst.get_instance_id()
	var tree := get_tree()
	if tree != null:
		var timer := tree.create_timer(1.0, false)
		timer.timeout.connect(func() -> void:
			if is_instance_id_valid(burst_id):
				var node: Variant = instance_from_id(burst_id)
				if node is Node:
					(node as Node).queue_free()
		)


# -- Multiplayer --------------------------------------------------------------

func _setup_multiplayer() -> void:
	match_sync = MatchSync.new()
	match_sync.name = "MatchSync"
	add_child(match_sync)
	match_sync.state_received.connect(_on_mp_state)
	match_sync.throw_received.connect(_on_mp_throw)
	match_sync.hit_received.connect(_on_mp_hit)
	match_sync.event_received.connect(_on_mp_event)
	match_sync.data_received.connect(_on_mp_data)

	var net := _net()
	var entries: Array[Dictionary] = []
	var local_label := Game.username if _session() != null else "Player"
	var have_local := false
	if net != null:
		for entry_variant: Variant in net.call("get_player_list"):
			var entry: Dictionary = entry_variant
			var entry_id := int(entry.get("id", 0))
			var entry_name := str(entry.get("name", "Player"))
			entries.append({"id": entry_id, "name": entry_name})
			if entry_id == my_peer_id:
				local_label = entry_name
				have_local = true
	if not have_local:
		entries.append({"id": my_peer_id, "name": local_label})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))

	# First pass: one record per player, so team lookup sees every peer.
	for entry: Dictionary in entries:
		mp_players[int(entry["id"])] = _new_mp_record(str(entry["name"]), null)

	my_team = GameModes.TEAM_NONE
	for entry: Dictionary in entries:
		var id := int(entry["id"])
		var team := _team_of(id)
		var spawn_pos := _spawn_for_peer(id)
		# Unique colour per player. The index is the sorted peer index, so
		# every peer picks the same colour for the same player.
		var color_i := _color_index_of(id)
		var rec: Dictionary = mp_players[id]
		rec["team"] = team
		rec["color"] = color_i
		rec["pos"] = spawn_pos
		if id == my_peer_id:
			my_team = team
			player.apply_player_color(color_i)
			player.set_spawn(spawn_pos, _look_for(spawn_pos))
			if team >= 0:
				player.apply_team_color(team)
			continue
		var remote := RemotePlayer.new()
		remote.setup(id, str(entry["name"]), color_i)
		remote.target_pos = spawn_pos
		_actors_root.add_child(remote)
		remote.global_position = spawn_pos
		if team >= 0:
			remote.apply_team(team)
		rec["node"] = remote

	camera.set_aiming(false, player.facing)
	camera.snap_to(player.global_position)
	if net != null:
		net.connect("peer_left", _on_mp_peer_left)
		net.connect("connection_lost", _on_mp_connection_lost)
		net.connect("all_players_ready", _enable_mp_sync)
		net.connect("returned_to_lobby", _on_net_returned_to_lobby)
		net.call("mark_match_ready")
	_mp_ready_timer = MP_READY_TIMEOUT
	hud.set_mode(true, GameMaps.display_name(map_id), mp_players.size(), GameModes.short_name(game_mode))
	hud.set_score(0, 0, 0.0, _mode_info())


func _new_mp_record(player_name_text: String, node: RemotePlayer) -> Dictionary:
	return {
		"name": player_name_text,
		"node": node,
		"pos": Vector3(0.0, 0.0, START_Z),
		"yaw": 0.0,
		"crouched": false,
		"aiming": false,
		"jumping": false,
		"jump_t": 0.0,
		"hearts": Player.MAX_HEARTS,
		"score": 0,
		"kos": 0,
		"downs": 0,
		"distance": 0.0,
		"downed": false,
		"invuln": false,
		"color": 0,
		"team": GameModes.TEAM_NONE,
		"carrying": -1,
		"on_hill": false,
		"hill_points": 0.0,
	}


## Sorted peer ids of everyone in the match (team order = this order).
func _sorted_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: Variant in mp_players.keys():
		ids.append(int(key))
	ids.sort()
	return ids


## Colour palette index of a peer: its place in the sorted peer id list.
## Every peer sorts the same lobby roster, so all screens agree on the colour.
func _color_index_of(peer_id: int) -> int:
	var idx := _sorted_peer_ids().find(peer_id)
	if idx < 0:
		idx = 0
	return posmod(idx, GameModes.PLAYER_PALETTES.size())


## Team of a peer. Assigned once from the sorted peer ids (even = Red,
## odd = Blue) and then stored on the player's record, so teams stay the same
## when another player leaves the match.
func _team_of(peer_id: int) -> int:
	if not is_team_mode:
		return GameModes.TEAM_NONE
	if mp_players.has(peer_id):
		var rec: Dictionary = mp_players[peer_id]
		if int(rec.get("team", GameModes.TEAM_NONE)) >= 0:
			return int(rec["team"])
	var ids := _sorted_peer_ids()
	var idx := ids.find(peer_id)
	if idx < 0:
		return GameModes.TEAM_NONE
	return GameModes.team_for_index(idx)


## Spawn point for a peer: team spawns in TDM/CTF, free-for-all spawns otherwise.
func _spawn_for_peer(peer_id: int) -> Vector3:
	var ids := _sorted_peer_ids()
	var idx := maxi(0, ids.find(peer_id))
	if is_team_mode:
		var team := _team_of(peer_id)
		if team == GameModes.TEAM_NONE:
			team = GameModes.team_for_index(idx)
		var team_index := 0
		for i in idx:
			if _team_of(ids[i]) == team:
				team_index += 1
		var points: Array = _team_spawns.get(team, [])
		if not points.is_empty():
			return points[team_index % points.size()] as Vector3
		var side := -15.0 if team == TEAM_RED else 15.0
		return Vector3(side, 0.0, 3.6 * float((team_index % 3) - 1))
	if not _ffa_spawns.is_empty():
		return _ffa_spawns[idx % _ffa_spawns.size()]
	return Vector3(0.0, 0.0, 6.0)


func _local_rec() -> Dictionary:
	if mp_players.has(my_peer_id):
		return mp_players[my_peer_id]
	return {}


func _can_act() -> bool:
	return state == GameState.PLAYING and not downed and not match_over and player != null and player.active


func _enable_mp_sync() -> void:
	if _mp_sync_enabled:
		return
	_mp_sync_enabled = true
	if match_sync != null:
		match_sync.active = true
	hud.show_toast("Snowball fight!  Select: scoreboard", 3.0)


func _update_multiplayer(delta: float) -> void:
	if match_over:
		return
	if not downed and player.active:
		score = kos * 100

	if downed:
		_respawn_timer = maxf(0.0, _respawn_timer - delta)
		hud.set_down(true, _respawn_timer)
		if _respawn_timer <= 0.0:
			_respawn_local_player()

	if not _mp_sync_enabled:
		_mp_ready_timer -= delta
		if _mp_ready_timer <= 0.0:
			_enable_mp_sync()
		hud.set_score(score, kos, 0.0, _mode_info())
		return

	match game_mode:
		GameModes.KOTH:
			_update_koth(delta)
		GameModes.CTF:
			_update_ctf(delta)
	if match_over:
		return
	_refresh_flag_looks()
	_evaluate_match_end()
	if match_over:
		return
	hud.set_score(score, kos, 0.0, _mode_info())

	_mp_send_timer -= delta
	if _mp_send_timer <= 0.0:
		_mp_send_timer = MP_STATE_INTERVAL
		_send_mp_state()

	_mp_scoreboard_timer -= delta
	if scoreboard_visible and _mp_scoreboard_timer <= 0.0:
		_mp_scoreboard_timer = MP_SCOREBOARD_INTERVAL
		hud.set_scoreboard_rows(_build_scoreboard_rows())

	_cleanup_actors()


func _respawn_local_player() -> void:
	downed = false
	var spawn_pos := _spawn_for_peer(my_peer_id)
	player.set_spawn(spawn_pos, _look_for(spawn_pos))
	player.revive()
	player.set_active(true)
	camera.snap_to(player.global_position)
	hud.set_down(false)
	hud.set_hearts(player.hearts)
	hud.show_toast("Back in the fight!", 1.6)
	audio.play("respawn")
	_send_mp_state()


# -- KOTH ----------------------------------------------------------------------

func _update_koth(delta: float) -> void:
	var standing := _can_act() and _hill != null and _hill.contains_point(player.global_position)
	on_hill = standing
	if standing:
		var contested := false
		for id_variant: Variant in mp_players.keys():
			var id := int(id_variant)
			if id == my_peer_id:
				continue
			var rec: Dictionary = mp_players[id]
			if bool(rec.get("on_hill", false)) and not bool(rec.get("downed", false)):
				contested = true
				break
		if not contested:
			hill_points = minf(GameModes.KOTH_TARGET, hill_points + delta)
	var rec := _local_rec()
	if not rec.is_empty():
		rec["on_hill"] = on_hill
		rec["hill_points"] = hill_points


# -- CTF -----------------------------------------------------------------------

func _flag_for(team: int) -> FlagPoint:
	return _flags.get(team, null) as FlagPoint


## True while a flag is off its base (carried by the local kid or a remote one).
func _flag_taken(team: int) -> bool:
	if carrying == team:
		return true
	for id_variant: Variant in mp_players.keys():
		var id := int(id_variant)
		if id == my_peer_id:
			continue
		var rec: Dictionary = mp_players[id]
		if int(rec.get("carrying", -1)) == team:
			return true
	return false


func _refresh_flag_looks() -> void:
	for team: int in [TEAM_RED, TEAM_BLUE]:
		var flag := _flag_for(team)
		if flag != null and is_instance_valid(flag):
			flag.set_carried(_flag_taken(team))


func _update_ctf(_delta: float) -> void:
	if my_team == GameModes.TEAM_NONE or not _can_act():
		return
	if carrying < 0:
		# Take the enemy flag by stepping into its base while it is home.
		var enemy_team := TEAM_BLUE if my_team == TEAM_RED else TEAM_RED
		var enemy_flag := _flag_for(enemy_team)
		if enemy_flag != null and is_instance_valid(enemy_flag) and not _flag_taken(enemy_team) and enemy_flag.contains_point(player.global_position):
			carrying = enemy_team
			audio.play("flag")
			hud.show_toast("You took the %s flag!  Bring it home!" % GameModes.team_name(enemy_team), 2.2)
			_send_mp_state()
	else:
		# Score by carrying it to your own flag base while your flag is home.
		var own_flag := _flag_for(my_team)
		if own_flag != null and is_instance_valid(own_flag) and own_flag.contains_point(player.global_position) and not _flag_taken(my_team):
			var enemy_team := carrying
			carrying = -1
			_set_carried_local_rec()
			audio.play("capture")
			_spawn_puff(own_flag.global_position + Vector3(0.0, 0.8, 0.0), GameModes.team_color(my_team))
			hud.show_toast("CAPTURE!  %s flag taken home" % GameModes.team_name(enemy_team).capitalize(), 2.4)
			if match_sync != null:
				match_sync.broadcast_event("capture", my_team)
			_send_mp_state()


func _set_carried_local_rec() -> void:
	var rec := _local_rec()
	if not rec.is_empty():
		rec["carrying"] = carrying


func _on_mp_event(_sender: int, kind: String, team: int, value: int = 0) -> void:
	if not is_multiplayer or match_over:
		return
	if kind == "capture":
		if team != TEAM_RED and team != TEAM_BLUE:
			return
		_team_captures[team] = int(_team_captures.get(team, 0)) + 1
		if _sender != my_peer_id:
			hud.show_toast("%s TEAM CAPTURED THE FLAG!" % GameModes.team_name(team), 2.0)
		_replay_add_event("capture", {"peer": _sender, "victim": -1, "v": player.global_position, "value": team})
		_evaluate_match_end()
	elif kind == "match_over":
		# The winner's peer sends the final result reliably, so every peer ends
		# the match even if the last state packets were lost (for example a KOTH
		# kid reaching 20 s and stopping state updates at once).
		_on_remote_match_over(team, value)


## Winner of the current match, worked out from the local records.
func _match_winner() -> Dictionary:
	match game_mode:
		GameModes.FFA:
			var best_id := -1
			var best_kos := 0
			for id_variant: Variant in mp_players.keys():
				var id := int(id_variant)
				var rec: Dictionary = mp_players[id]
				if int(rec.get("kos", 0)) > best_kos:
					best_kos = int(rec.get("kos", 0))
					best_id = id
			return {"team": GameModes.TEAM_NONE, "id": best_id}
		GameModes.KOTH:
			var best_id := -1
			var best_points := 0.0
			for id_variant: Variant in mp_players.keys():
				var id := int(id_variant)
				var rec: Dictionary = mp_players[id]
				if float(rec.get("hill_points", 0.0)) > best_points:
					best_points = float(rec.get("hill_points", 0.0))
					best_id = id
			return {"team": GameModes.TEAM_NONE, "id": best_id}
		GameModes.TDM:
			var red := _team_kos(TEAM_RED)
			var blue := _team_kos(TEAM_BLUE)
			var winner := TEAM_RED if (red >= GameModes.TDM_KO_TARGET and (blue < GameModes.TDM_KO_TARGET or red >= blue)) else TEAM_BLUE
			return {"team": winner, "id": -1}
		GameModes.CTF:
			var red_caps := int(_team_captures.get(TEAM_RED, 0))
			var blue_caps := int(_team_captures.get(TEAM_BLUE, 0))
			var winner := TEAM_RED if (red_caps >= GameModes.CTF_CAPTURE_TARGET and (blue_caps < GameModes.CTF_CAPTURE_TARGET or red_caps >= blue_caps)) else TEAM_BLUE
			return {"team": winner, "id": -1}
	return {"team": GameModes.TEAM_NONE, "id": -1}


## The winner's peer told us the match is over: show the same kind of result
## overlay here (YOU WIN / <NAME> WINS / TEAM WINS with VICTORY or DEFEAT).
func _on_remote_match_over(winner_team: int, winner_id: int) -> void:
	if match_over or not is_multiplayer:
		return
	match game_mode:
		GameModes.FFA:
			if not mp_players.has(winner_id):
				return
			if winner_id == my_peer_id:
				_finish_match("YOU WIN!", "First to %d knockouts  •  %d KOs" % [GameModes.FFA_KO_TARGET, int((mp_players[my_peer_id] as Dictionary).get("kos", 0))], true, false)
			else:
				_finish_match("%s WINS" % str((mp_players[winner_id] as Dictionary).get("name", "Player")).to_upper(), "First to %d knockouts" % GameModes.FFA_KO_TARGET, false, false)
		GameModes.KOTH:
			if winner_id < 0 or not mp_players.has(winner_id):
				return
			if winner_id == my_peer_id:
				_finish_match("YOU WIN!", "Held the hill for %d s" % int(GameModes.KOTH_TARGET), true, false)
			else:
				_finish_match("%s WINS" % str((mp_players[winner_id] as Dictionary).get("name", "Player")).to_upper(), "Held the hill for %d s" % int(GameModes.KOTH_TARGET), false, false)
		GameModes.TDM:
			if winner_team != TEAM_RED and winner_team != TEAM_BLUE:
				return
			var red := _team_kos(TEAM_RED)
			var blue := _team_kos(TEAM_BLUE)
			var verdict := "VICTORY" if winner_team == my_team else "DEFEAT"
			_finish_match("%s TEAM WINS!" % GameModes.team_name(winner_team), "%s  •  %d — %d knockouts" % [verdict, red, blue], winner_team == my_team, false)
		GameModes.CTF:
			if winner_team != TEAM_RED and winner_team != TEAM_BLUE:
				return
			var red_caps := int(_team_captures.get(TEAM_RED, 0))
			var blue_caps := int(_team_captures.get(TEAM_BLUE, 0))
			var verdict := "VICTORY" if winner_team == my_team else "DEFEAT"
			_finish_match("%s TEAM WINS!" % GameModes.team_name(winner_team), "%s  •  %d — %d captures" % [verdict, red_caps, blue_caps], winner_team == my_team, false)


# -- Match state / results -----------------------------------------------------

func _team_kos(team: int) -> int:
	var total := 0
	for id_variant: Variant in mp_players.keys():
		var id := int(id_variant)
		if _team_of(id) == team:
			var rec: Dictionary = mp_players[id]
			total += int(rec.get("kos", 0))
	return total


func _mode_info() -> String:
	match game_mode:
		GameModes.FFA:
			return "FIRST TO %d KOs" % GameModes.FFA_KO_TARGET
		GameModes.TDM:
			return "TEAM KOs  RED %d — %d BLUE  •  TO %d" % [_team_kos(TEAM_RED), _team_kos(TEAM_BLUE), GameModes.TDM_KO_TARGET]
		GameModes.KOTH:
			var suffix := "  •  ON HILL" if on_hill else ""
			return "HILL %.1f s / %d s%s" % [hill_points, int(GameModes.KOTH_TARGET), suffix]
		GameModes.CTF:
			return "CAPTURES  RED %d — %d BLUE  •  TO %d" % [int(_team_captures.get(TEAM_RED, 0)), int(_team_captures.get(TEAM_BLUE, 0)), GameModes.CTF_CAPTURE_TARGET]
	return ""


## Check every win condition. The first player/team that reached the target
## ends the match on this peer with the result overlay.
func _evaluate_match_end() -> void:
	if match_over or not is_multiplayer:
		return
	match game_mode:
		GameModes.FFA:
			var best_id := -1
			var best_kos := 0
			for id_variant: Variant in mp_players.keys():
				var id := int(id_variant)
				var rec: Dictionary = mp_players[id]
				if int(rec.get("kos", 0)) > best_kos:
					best_kos = int(rec.get("kos", 0))
					best_id = id
			if best_id >= 0 and best_kos >= GameModes.FFA_KO_TARGET:
				if best_id == my_peer_id:
					_finish_match("YOU WIN!", "First to %d knockouts  •  %d KOs" % [GameModes.FFA_KO_TARGET, best_kos], true)
				else:
					_finish_match("%s WINS" % str(mp_players[best_id].get("name", "Player")).to_upper(), "First to %d knockouts" % GameModes.FFA_KO_TARGET, false)
		GameModes.TDM:
			var red := _team_kos(TEAM_RED)
			var blue := _team_kos(TEAM_BLUE)
			if red >= GameModes.TDM_KO_TARGET or blue >= GameModes.TDM_KO_TARGET:
				var winner := TEAM_RED if (red >= GameModes.TDM_KO_TARGET and (blue < GameModes.TDM_KO_TARGET or red >= blue)) else TEAM_BLUE
				var verdict := "VICTORY" if winner == my_team else "DEFEAT"
				_finish_match("%s TEAM WINS!" % GameModes.team_name(winner), "%s  •  %d — %d knockouts" % [verdict, red, blue], winner == my_team)
		GameModes.KOTH:
			var best_id := -1
			var best_points := 0.0
			for id_variant: Variant in mp_players.keys():
				var id := int(id_variant)
				var rec: Dictionary = mp_players[id]
				if float(rec.get("hill_points", 0.0)) > best_points:
					best_points = float(rec.get("hill_points", 0.0))
					best_id = id
			if best_id >= 0 and best_points >= GameModes.KOTH_TARGET - 0.001:
				if best_id == my_peer_id:
					_finish_match("YOU WIN!", "Held the hill for %d s" % int(GameModes.KOTH_TARGET), true)
				else:
					_finish_match("%s WINS" % str(mp_players[best_id].get("name", "Player")).to_upper(), "Held the hill for %d s" % int(GameModes.KOTH_TARGET), false)
		GameModes.CTF:
			var red_caps := int(_team_captures.get(TEAM_RED, 0))
			var blue_caps := int(_team_captures.get(TEAM_BLUE, 0))
			if red_caps >= GameModes.CTF_CAPTURE_TARGET or blue_caps >= GameModes.CTF_CAPTURE_TARGET:
				var winner := TEAM_RED if (red_caps >= GameModes.CTF_CAPTURE_TARGET and (blue_caps < GameModes.CTF_CAPTURE_TARGET or red_caps >= blue_caps)) else TEAM_BLUE
				var verdict := "VICTORY" if winner == my_team else "DEFEAT"
				_finish_match("%s TEAM WINS!" % GameModes.team_name(winner), "%s  •  %d — %d captures" % [verdict, red_caps, blue_caps], winner == my_team)


func _finish_match(title: String, detail: String, win: bool, announce: bool = true) -> void:
	if match_over:
		return
	match_over = true
	player.set_active(false)
	_set_scoreboard(false)
	hud.set_cover(false)
	hud.set_down(false)
	audio.play("win" if win else "game_over")
	_finalize_replay({"result_title": title, "result_detail": detail, "win": win, "winner_peer": _potg_winner_peer(), "score": score, "kos": kos, "distance": distance})
	var note := "Replay saved  •  Play of the Game coming up..." if _replay_saved else "Play of the Game coming up..."
	hud.show_match_over(title, detail, score, win, note)
	if announce and not _match_over_sent and match_sync != null:
		_match_over_sent = true
		var winner := _match_winner()
		match_sync.broadcast_event("match_over", int(winner.get("team", GameModes.TEAM_NONE)), int(winner.get("id", -1)))
	_begin_potg_flow()


# -- Replays and Play of the Game ---------------------------------------------

func _replay_players_meta() -> Array:
	# Only called for multiplayer matches: solo runs record no replay.
	var out: Array = []
	var ids := _sorted_peer_ids()
	for id: int in ids:
		var rec: Dictionary = mp_players.get(id, {})
		out.append({
			"peer": id,
			"name": str(rec.get("name", "Player")),
			"color": int(rec.get("color", 0)),
			"team": int(rec.get("team", GameModes.TEAM_NONE)),
			"is_local": id == my_peer_id,
		})
	return out


func _begin_replay_recording() -> void:
	_replay_recorder = null
	_replay_data = null
	_replay_saved = false
	_replay_saved_path = ""
	# Replays, highlights and the Play of the Game recap are multiplayer only.
	# Solo games never record, so there is no recap to get stuck in.
	if not is_multiplayer:
		return
	_replay_recorder = ReplayRecorder.new()
	var now := int(Time.get_unix_time_from_system())
	_replay_recorder.begin({
		"created_unix": now,
		"replay_id": ReplayStore.replay_id_for(now),
		"players": _replay_players_meta(),
	})


func _local_input_mask() -> int:
	var mask := 0
	if Input.is_action_pressed("dpad_up"):
		mask |= ReplayData.INPUT_UP
	if Input.is_action_pressed("dpad_down"):
		mask |= ReplayData.INPUT_DOWN
	if Input.is_action_pressed("dpad_left"):
		mask |= ReplayData.INPUT_LEFT
	if Input.is_action_pressed("dpad_right"):
		mask |= ReplayData.INPUT_RIGHT
	if Input.is_action_pressed("button_a"):
		mask |= ReplayData.INPUT_A
	if Input.is_action_pressed("button_b"):
		mask |= ReplayData.INPUT_B
	if player != null and player.aiming:
		mask |= ReplayData.INPUT_AIM
	return mask


func _local_replay_state() -> Dictionary:
	var flags := 0
	if player.crouched:
		flags |= 1
	if player.aiming:
		flags |= 2
	if player.jumping:
		flags |= 4
	if downed:
		flags |= 8
	var yaw := atan2(-player.facing.x, -player.facing.z)
	return {
		"pos": player.global_position,
		"yaw": yaw,
		"jump_t": player.jump_t,
		"input": _local_input_mask(),
		"hearts": player.hearts,
		"flags": flags,
		"score": kos * 100,
	}


func _flags_from_rec(rec: Dictionary) -> int:
	var flags := 0
	if bool(rec.get("crouched", false)):
		flags |= 1
	if bool(rec.get("aiming", false)):
		flags |= 2
	if bool(rec.get("jumping", false)):
		flags |= 4
	if bool(rec.get("downed", false)):
		flags |= 8
	return flags


func _replay_players_states() -> Array:
	# Multiplayer only (solo runs have no recorder). Enemy snapshots stay empty:
	# the arena enemies are not part of multiplayer replays.
	var out: Array = []
	if _replay_recorder == null:
		return out
	for entry_variant: Variant in _replay_recorder.players:
		var entry: Dictionary = entry_variant
		var peer := int(entry.get("peer", 1))
		if peer == my_peer_id:
			out.append(_local_replay_state())
			continue
		var rec: Dictionary = mp_players.get(peer, {})
		out.append({
			"pos": rec.get("pos", Vector3.ZERO),
			"yaw": float(rec.get("yaw", 0.0)),
			"jump_t": float(rec.get("jump_t", 0.0)),
			"input": int(rec.get("input", 0)),
			"hearts": int(rec.get("hearts", 0)),
			"flags": _flags_from_rec(rec),
			"score": int(rec.get("score", 0)),
		})
	return out


func _update_replay_recording(delta: float) -> void:
	if _replay_recorder == null or not _replay_recorder.active:
		return
	if state != GameState.PLAYING or match_over:
		return
	_replay_recorder.tick(delta, _replay_players_states(), [])


func _replay_add_event(kind: String, fields: Dictionary = {}) -> void:
	if _replay_recorder != null and _replay_recorder.active:
		_replay_recorder.add_event(kind, fields)


func _replay_throw_speed(mode_name: String) -> float:
	match mode_name:
		"aimed":
			return Player.AIMED_THROW_SPEED
		"homing":
			return 14.5
		"lob":
			return 7.5
	return 14.0


func _finalize_replay(result: Dictionary) -> void:
	# Solo runs never create a recorder, so this only runs for multiplayer.
	if _replay_recorder == null or not _replay_recorder.active:
		return
	_replay_recorder.snapshot_now(_replay_players_states(), [])
	var net := _net()
	var map_title_text := ""
	if net != null:
		map_title_text = str(net.call("map_title"))
	else:
		map_title_text = GameMaps.display_name(map_id)
	_replay_data = _replay_recorder.finalize({
		"map_id": map_id,
		"map_name": map_title_text,
		"game_mode": game_mode,
		"is_multiplayer": is_multiplayer,
		"score": score,
		"kos": kos,
		"distance": distance,
		"result_title": str(result.get("result_title", "")),
		"result_detail": str(result.get("result_detail", "")),
		"winner_peer": int(result.get("winner_peer", -1)),
		"win": bool(result.get("win", false)),
	})
	_replay_data.format_version = ReplayData.FORMAT_VERSION
	var save := ReplayStore.save_replay(_replay_data)
	if bool(save.get("ok", false)):
		_replay_saved = true
		_replay_saved_path = str(save.get("path", ""))
	else:
		_replay_saved = false
		_replay_saved_path = ""
		push_warning("Snowball Street: replay not saved: " + str(save.get("error", "")))


func _potg_winner_peer() -> int:
	if not is_multiplayer:
		return -1
	var winner := _match_winner()
	return int(winner.get("id", -1))


func _local_potg_info() -> Dictionary:
	var highlights: Array = []
	if _replay_data != null:
		highlights = _replay_data.highlights
		if highlights.is_empty():
			highlights = ReplayHighlights.compute(_replay_data)
	var fallback_end := minf(10.0, _replay_data.duration if _replay_data != null else 0.0)
	var local_peer := _replay_data.local_peer() if _replay_data != null else my_peer_id
	if highlights.is_empty():
		return {"start": 0.0, "end": fallback_end, "focus_peer": local_peer, "title": "PLAY OF THE GAME", "reason": "Best moment of the match"}
	var index := clampi(_replay_data.potg_index, 0, highlights.size() - 1)
	var h: Dictionary = highlights[index]
	return {
		"start": float(h.get("start", 0.0)),
		"end": float(h.get("end", fallback_end)),
		"focus_peer": int(h.get("focus_peer", local_peer)),
		"title": str(h.get("title", "PLAY OF THE GAME")),
		"reason": str(h.get("reason", "")),
	}


## Host: show everyone the same Play of the Game recap. The clip is sent as
## seconds from the end of the replay (tail + length), so every peer maps it
## onto its own recording of the same round.
func _begin_potg_flow() -> void:
	if not is_multiplayer:
		return
	if _replay_data == null or _replay_data.duration <= 0.01:
		return
	_potg_flow_active = true
	_potg_info_ready = false
	_potg_elapsed = 0.0
	_potg_start_delay = 0.0
	_potg_wait_host = POTG_HOST_WAIT
	_return_timer = -1.0
	_potg_info = _local_potg_info()
	var net := _net()
	var real_net_match := is_multiplayer and net != null and bool(net.get("in_match"))
	if real_net_match:
		if bool(net.get("is_host")):
			_potg_info_ready = true
			_potg_start_delay = POTG_DELAY
			_broadcast_potg()
		else:
			# Clients wait briefly for the host's Play of the Game choice, then
			# fall back to their own copy of the recording.
			_potg_wait_host = POTG_HOST_WAIT
	else:
		_potg_info_ready = true
		_potg_start_delay = POTG_DELAY


func _broadcast_potg() -> void:
	if match_sync == null or not is_multiplayer or _replay_data == null:
		return
	var info := _potg_info
	var dur := _replay_data.duration
	var start_t := clampf(float(info.get("start", 0.0)), 0.0, dur)
	var end_t := clampf(float(info.get("end", dur)), start_t, dur)
	match_sync.broadcast_data("potg", {
		"tail": maxf(0.0, dur - end_t),
		"length": end_t - start_t,
		"focus_peer": int(info.get("focus_peer", 1)),
		"title": str(info.get("title", "PLAY OF THE GAME")),
		"reason": str(info.get("reason", "")),
	})


func _on_mp_data(sender: int, kind: String, data: Dictionary) -> void:
	if kind != "potg" or not is_multiplayer or _replay_data == null:
		return
	var net := _net()
	if net != null and bool(net.get("is_host")):
		return
	# Only the host (peer 1) chooses the recap. Client messages are relayed
	# by the host with the client's id as sender, so they are ignored here.
	if sender != 1:
		return
	var dur := _replay_data.duration
	var length := clampf(float(data.get("length", 10.0)), 0.5, 30.0)
	var end_t := clampf(dur - maxf(0.0, float(data.get("tail", 0.0))), 0.0, dur)
	var start_t := clampf(end_t - length, 0.0, end_t)
	if end_t - start_t <= 0.01:
		return
	_potg_info = {
		"start": start_t,
		"end": end_t,
		"focus_peer": int(data.get("focus_peer", 1)),
		"title": str(data.get("title", "PLAY OF THE GAME")),
		"reason": str(data.get("reason", "")),
	}
	if not _potg_flow_active:
		_potg_flow_active = true
		_potg_elapsed = 0.0
	_potg_info_ready = true
	_potg_start_delay = maxf(0.15, POTG_DELAY - _potg_elapsed)


func _update_potg_flow(delta: float) -> void:
	if _return_timer >= 0.0 and not _lobby_returning:
		if not pause_menu.is_open():
			_return_timer -= delta
			if _return_timer <= 0.0:
				_return_timer = -1.0
				_request_return_to_lobby()
	if not _potg_flow_active:
		return
	if pause_menu.is_open():
		return
	_potg_elapsed += delta
	if not _potg_info_ready:
		_potg_wait_host -= delta
		if _potg_wait_host <= 0.0:
			_potg_info = _local_potg_info()
			_potg_info_ready = true
			_potg_start_delay = 0.2
	if _potg_info_ready:
		_potg_start_delay -= delta
		if _potg_start_delay <= 0.0:
			_open_potg_overlay()


func _open_potg_overlay() -> void:
	if _potg_overlay != null and is_instance_valid(_potg_overlay):
		return
	if _replay_data == null:
		_potg_flow_active = false
		return
	_potg_flow_active = false
	_potg_overlay = PotgOverlay.new()
	_potg_overlay.name = "PotgOverlay"
	add_child(_potg_overlay)
	_potg_overlay.finished.connect(_on_potg_finished)
	_potg_overlay.start(_replay_data, _potg_info)


func _on_potg_finished(skipped: bool) -> void:
	_potg_overlay = null
	var net := _net()
	var real_net_match := is_multiplayer and net != null and bool(net.get("in_match"))
	if real_net_match:
		if bool(net.get("is_host")):
			_return_timer = POTG_RETURN_SKIP_DELAY if skipped else POTG_RETURN_DELAY
			hud.set_result_prompt("RETURNING TO LOBBY...")
			hud.set_result_note("Next round starts from the same lobby — pick a map or mode and go again!")
		else:
			hud.set_result_prompt("WAITING FOR HOST...")
			hud.set_result_note("You will go back to the lobby with everyone after the recap.")
		return
	hud.set_result_prompt("PRESS START TO PLAY AGAIN" if not is_multiplayer else "PRESS START FOR OPTIONS")
	if _replay_saved:
		hud.set_result_note("Replay saved to your replays folder. Watch it or render highlights from Replays on the main menu.")
	elif _replay_data != null:
		hud.set_result_note("Replay recorded for this session (could not be saved to disk on this platform).")


func _request_return_to_lobby() -> void:
	if _lobby_returning:
		return
	var net := _net()
	if net != null and is_multiplayer and bool(net.get("in_match")):
		net.call("return_to_lobby")


func _on_net_returned_to_lobby() -> void:
	_go_to_lobby_scene()


## Everyone goes back to the multiplayer lobby (same session, same roster)
## instead of the main menu, so the next round can start right away.
func _go_to_lobby_scene() -> void:
	if _lobby_returning:
		return
	_lobby_returning = true
	_cancel_potg_flow()
	if pause_menu.is_open():
		pause_menu.close()
	if _replay_recorder != null:
		_replay_recorder.active = false
	get_tree().paused = false
	var game := _session()
	if game != null:
		game.call("goto_multiplayer_menu")
	else:
		get_tree().reload_current_scene()


func _cancel_potg_flow() -> void:
	_potg_flow_active = false
	_return_timer = -1.0
	if _potg_overlay != null and is_instance_valid(_potg_overlay):
		if _potg_overlay.finished.is_connected(_on_potg_finished):
			_potg_overlay.finished.disconnect(_on_potg_finished)
		_potg_overlay.queue_free()
	_potg_overlay = null


func _send_mp_state() -> void:
	if match_sync == null or not _mp_sync_enabled:
		return
	var yaw := atan2(-player.facing.x, -player.facing.z)
	var state_data := {
		"pos": player.global_position,
		"yaw": yaw,
		"crouched": player.crouched,
		"aiming": player.aiming,
		"jumping": player.jumping,
		"jump_t": player.jump_t,
		"hearts": player.hearts,
		"downed": downed,
		"invuln": player.invuln_time > 0.0,
		"color": player.color_index,
		"score": score,
		"kos": kos,
		"distance": distance,
		"carrying": carrying,
		"on_hill": on_hill,
		"hill_points": hill_points,
		"input": _local_input_mask(),
	}
	match_sync.broadcast_state(state_data)
	var rec := _local_rec()
	if not rec.is_empty():
		rec["name"] = str(rec.get("name", "Player"))
		rec["pos"] = player.global_position
		rec["yaw"] = yaw
		rec["hearts"] = player.hearts
		rec["downed"] = downed
		rec["score"] = score
		rec["kos"] = kos
		rec["distance"] = distance
		rec["crouched"] = player.crouched
		rec["aiming"] = player.aiming
		rec["jumping"] = player.jumping
		rec["jump_t"] = player.jump_t
		rec["invuln"] = player.invuln_time > 0.0
		rec["color"] = player.color_index
		rec["carrying"] = carrying
		rec["on_hill"] = on_hill
		rec["hill_points"] = hill_points


func _on_mp_state(peer_id: int, state: Dictionary) -> void:
	if peer_id == my_peer_id or not mp_players.has(peer_id):
		return
	var rec: Dictionary = mp_players[peer_id]
	var remote := rec.get("node") as RemotePlayer
	if remote == null or not is_instance_valid(remote):
		return
	remote.apply_state(state)
	var new_color := int(state.get("color", rec.get("color", remote.color_index)))
	if new_color != remote.color_index:
		# Keep remote colours synced if a peer reports a different index.
		rec["color"] = new_color
		remote.apply_palette(new_color)
	rec["pos"] = remote.target_pos
	rec["yaw"] = remote.target_yaw
	rec["crouched"] = remote.crouched
	rec["aiming"] = remote.aiming
	rec["jumping"] = remote.jumping
	rec["jump_t"] = remote.jump_t
	rec["hearts"] = int(state.get("hearts", rec.get("hearts", Player.MAX_HEARTS)))
	rec["downed"] = remote.downed
	rec["invuln"] = remote.invuln
	rec["score"] = int(state.get("score", rec.get("score", 0)))
	rec["kos"] = int(state.get("kos", rec.get("kos", 0)))
	rec["distance"] = float(state.get("distance", rec.get("distance", 0.0)))
	rec["carrying"] = int(state.get("carrying", -1))
	rec["on_hill"] = bool(state.get("on_hill", false))
	rec["hill_points"] = float(state.get("hill_points", 0.0))
	rec["input"] = int(state.get("input", 0))


func _on_mp_throw(peer_id: int, mode_name: String, origin: Vector3, dir: Vector3) -> void:
	if state != GameState.PLAYING or match_over or not _mp_sync_enabled:
		return
	var ball := _spawn_snowball("p%d" % peer_id, mode_name, origin, dir, 14.0, peer_id, true)
	if ball == null:
		return
	_replay_add_event("throw", {"peer": peer_id, "v": origin, "v2": dir.normalized(), "mode": mode_name, "speed": _replay_throw_speed(mode_name)})
	if ball.mode == Snowball.Mode.HOMING:
		# Every peer picks the nearest kid to the throw that is not the thrower
		# (the local kid is a candidate when the throw comes from another peer).
		ball.target_node = _nearest_homing_target(peer_id, origin)
	if peer_id == my_peer_id:
		_play_throw_sound(mode_name)
		return
	if mp_players.has(peer_id):
		var rec: Dictionary = mp_players[peer_id]
		var remote := rec.get("node") as RemotePlayer
		if remote != null and is_instance_valid(remote):
			remote.play_throw()
	if mode_name == "homing":
		audio.play("homing", 0.8)
	else:
		audio.play("throw", 0.84)


func _nearest_homing_target(owner_peer: int, from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_dist := 1.0e9
	if owner_peer != my_peer_id and not downed:
		best = player
		best_dist = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	for node: Node in get_tree().get_nodes_in_group("remote_players"):
		var candidate := node as RemotePlayer
		if candidate == null or not is_instance_valid(candidate) or candidate.downed:
			continue
		if candidate.peer_id == owner_peer:
			continue
		var dist := Vector2(candidate.target_pos.x - from.x, candidate.target_pos.z - from.z).length()
		if dist < best_dist:
			best_dist = dist
			best = candidate
	return best


## Snowball reached our local kid (multiplayer). Report the confirmed hit so the
## attacker gets credit and every peer can clean up the ball.
func _on_ball_struck_local(ball: Snowball, dealt: bool) -> void:
	if not is_multiplayer or not dealt:
		return
	var ko := player.hearts <= 0
	if match_sync != null and _mp_sync_enabled:
		match_sync.broadcast_hit(ball.owner_peer, my_peer_id, ball.global_position, ko)


func _on_local_down() -> void:
	downed = true
	_respawn_timer = MP_RESPAWN_TIME
	player.set_active(false)
	hud.set_cover(false)
	hud.set_down(true, _respawn_timer)
	hud.show_toast("You were snowed in!  Respawning...", 2.0)
	if carrying >= 0:
		# A downed flag carrier drops the flag back at its base.
		carrying = -1
		_set_carried_local_rec()
	on_hill = false
	_send_mp_state()


func _on_mp_hit(attacker: int, victim: int, pos: Vector3, ko: bool) -> void:
	_replay_add_event("hit", {"peer": attacker, "victim": victim, "v": pos, "value": 2 if ko else 1})
	# Remove the attacker's balls near the impact so every screen agrees.
	for i in range(snowballs.size() - 1, -1, -1):
		var ball := snowballs[i]
		if is_instance_valid(ball) and ball.is_multiplayer and ball.owner_peer == attacker:
			if Vector2(ball.global_position.x - pos.x, ball.global_position.z - pos.z).length() < 1.5:
				ball.despawn()
	_spawn_puff(pos + Vector3(0.0, 0.6, 0.0))
	audio.play("block", 1.05)

	var attacker_rec: Dictionary = mp_players.get(attacker, {})
	var victim_rec: Dictionary = mp_players.get(victim, {})
	var attacker_name := str(attacker_rec.get("name", "Someone"))
	var victim_name := str(victim_rec.get("name", "Someone"))

	if ko:
		if victim_rec.has("downs"):
			victim_rec["downs"] = int(victim_rec.get("downs", 0)) + 1
		if attacker == my_peer_id:
			kos += 1
			score = kos * 100
			hud.set_score(score, kos, 0.0, _mode_info())
			audio.play("ko")
			hud.show_toast("You KO'd %s!  +100" % victim_name, 2.4)
			_send_mp_state()
			_evaluate_match_end()
		elif victim != my_peer_id:
			hud.show_toast("%s KO'd %s!  +100" % [attacker_name, victim_name], 2.2)
	else:
		if attacker == my_peer_id:
			hud.show_toast("Direct hit on %s!" % victim_name, 1.5)
	if scoreboard_visible and not match_over:
		hud.set_scoreboard_rows(_build_scoreboard_rows())


func _on_mp_peer_left(peer_id: int, player_name_text: String) -> void:
	if mp_players.has(peer_id):
		var rec: Dictionary = mp_players[peer_id]
		var node := rec.get("node") as RemotePlayer
		if node != null and is_instance_valid(node):
			node.queue_free()
		mp_players.erase(peer_id)
	hud.set_player_count(mp_players.size())
	hud.show_toast("%s left the match." % player_name_text, 2.0)
	_refresh_flag_looks()
	if scoreboard_visible and not match_over:
		hud.set_scoreboard_rows(_build_scoreboard_rows())


func _on_mp_connection_lost(reason: String) -> void:
	if not is_multiplayer:
		return
	_force_close_pause()
	var net := _net()
	if net != null:
		net.call("leave_game")
	hud.show_toast(reason + "  Returning to the menu...", 2.0)
	var game := _session()
	if game != null:
		game.call("goto_menu")


func _build_scoreboard_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id_variant: Variant in mp_players.keys():
		var id := int(id_variant)
		var rec: Dictionary = mp_players[id]
		var rec_kos := int(rec.get("kos", 0))
		var team := int(rec.get("team", GameModes.TEAM_NONE))
		rows.append({
			"id": id,
			"name": str(rec.get("name", "Player")),
			"team": GameModes.team_name(team) if team >= 0 else "—",
			"team_id": team,
			"kos": rec_kos,
			"downs": int(rec.get("downs", 0)),
			"hearts": int(rec.get("hearts", 0)),
			"distance": float(rec.get("distance", 0.0)),
			"hill_points": float(rec.get("hill_points", 0.0)),
			"score": rec_kos * 100,
			"is_me": id == my_peer_id,
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if int(a["kos"]) != int(b["kos"]):
			return int(a["kos"]) > int(b["kos"])
		return float(a["hill_points"]) > float(b["hill_points"])
	)
	return rows
