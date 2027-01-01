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
## that takes any hit and never goes down. Coach Frost teaches each step with
## a speech bubble that shows the button icons for that step.
##
## Solo Santa Hunt: the merged roguelike run + story on a generated
## neighborhood, played alone. Each run rolls a random local seed and locks
## Santa's hideout to Snowball Mall. "The Stolen Charity Fund" runs on top of
## the gated run: neighbors give clues through Dialogue Manager balloons with
## speech bubbles, then the kid confronts and fights the Mall Santa at his
## mall grotto (StoryDirector) for the charity fund ending. Online co-op uses
## the same gated run without the story director.
## Replays and the Play of the Game recap exist for multiplayer matches only;
## a solo game over just shows the result screen, where Start or the PLAY
## AGAIN button plays again and MAIN MENU goes back to the main menu. Every
## end state (game over, tutorial complete, story ending, Santa Hunt win and
## the multiplayer result) shows those two buttons.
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
const MP_RESPAWN_TIME := 10.0
const MP_STATE_INTERVAL := 0.05
const MP_READY_TIMEOUT := 3.0
const MP_SCOREBOARD_INTERVAL := 0.25
## Replay / Play of the Game flow.
const POTG_DELAY := 1.8
const POTG_HOST_WAIT := 1.4
## After the Play of the Game the host waits this long on the result screen
## (with a countdown) for PLAY AGAIN or MAIN MENU before returning everyone
## to the lobby automatically.
const RESULT_LOBBY_RETURN_DELAY := 20.0
## Versus rounds: first to this many round wins takes the match. The round
## losers pick a modifier card after each round; the winners get nothing.
const ROUNDS_TO_WIN := GameModes.ROUNDS_TO_WIN
const ROUND_TARGET_FFA := 3
const ROUND_TARGET_TDM := 8
const ROUND_TARGET_KOTH := 10
const ROUND_TARGET_CTF := 1
## Co-op Santa Hunt.
const COOP_WAVES := 3
const COOP_SNAP_INTERVAL := 0.085
const COOP_WIN_DELAY := 2.6
## Rival kids arrive in waves. The next wave begins only after every enemy of
## the current wave is gone (knocked out, or left behind in the streamed lane).
const ARENA_ENEMY_CAP := 12
const INFINITE_WAVE_BREAK := 1.2
const ARENA_WAVE_BREAK := 2.0
## Infinite Dungeon loops the 29 x 29 neighborhood patch (464 m period, 5x the
## area of the old 13 x 13 patch) like a tiled arena: passing one grid edge
## wraps the kid to the opposite edge at the same relative position. Fenced
## neighborhoods (districts a0..a5, the 48 x 48 m blocks between the streets)
## far behind are refreshed and can host a fresh wave when entered again.
const DUNGEON_LOOP_PERIOD := 464.0
const DUNGEON_LOOP_EDGE := 232.0
const DUNGEON_REFRESH_DISTANCE := 72.0
const DUNGEON_REFRESH_INTERVAL := 1.0
const SAVE_SCENE_PATH := "res://main.tscn"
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
## Santa Hunt mode (multiplayer co-op or solo), generated neighborhood, mall Santa.
var is_coop := false
## True in solo Santa Hunt (Santa Hunt without multiplayer): the run also runs
## the full StoryDirector story (optional clues, confrontation, ending).
var is_story := false
## True in the solo Infinite Dungeon mode: one life, endless waves on the
## generated Santa Hunt neighborhood, high score leaderboard.
var is_dungeon := false
var neighborhood: Neighborhood = null
var santa: SantaBoss = null
var upgrade_overlay: UpgradeOverlay = null
var shop_overlay: ShopOverlay = null
var _death_overlay: DeathReplayOverlay = null
var _victory_cinematic: VictoryCinematic = null
var my_peer_id := 1
var my_team := GameModes.TEAM_NONE
var player: Player
var world: StreetWorld = null
var arena: Node3D = null
var audio: GameAudio
var music: DynamicMusic = null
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
var _mp_physics_timer := 0.0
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
var _story: StoryDirector = null

# Roguelike upgrades (solo / co-op).
var _upgrade_pick_pending := false
var _wave_cleared_offered := false
# Versus rounds + modifier cards.
var _round_number := 1
var _round_active := true
var _round_wins: Dictionary = {}
var _team_round_wins: Dictionary = {TEAM_RED: 0, TEAM_BLUE: 0}
var _round_waiting_cards := false
var _round_losers: Array[int] = []
var _round_picks: Dictionary = {}
var _round_pick_timeout := 0.0
# Co-op state.
var _coop_phase := "wave"
var _coop_seed := 0
var _coop_seed_ready := false
## Custom seed chosen in the menus for a procedural mode (0 = random).
var _run_seed_override := 0
var _coop_enemy_next_id := 1
var _coop_wave_spawned := 0
## True after a plot wave begins but before any player enters the active
## district / mall cell: rival spawning waits for that entry.
var _hunt_wave_pending := false
## Plot wave progress: which rival wave of the active district plot runs now
## and how many waves the plot has in total (clearing it drops that many keys).
var _coop_district_wave := 1
var _coop_district_wave_total := 1
var _coop_views: Dictionary = {}
var _coop_santa_view: SantaBoss = null
## World-XZ bounds (x, z, width, depth) derived from the arena map's old border
## walls before they are removed; the arena wraps across these edges.
var _arena_bounds := Rect2()
var _coop_snap_timer := 0.0
var _coop_waiting_picks := false
var _coop_picks_done: Dictionary = {}
var _coop_pick_timeout := 0.0
var _coop_santa_hits := 0
var _coop_win_pending := false
var _coop_win_timer := 0.0
var _coop_win_scores: Dictionary = {}
var _coop_mvp := -1
var _coop_win_sent := false
var _coop_ended := false
## Multiplayer physics sync: consumed prop keys (key -> "held"|"broken"),
## destroyed cover keys, collected hidden mall pickups (keyed by rounded
## position) and client prop shoves waiting for the next throttle tick.
var _coop_props_removed: Dictionary = {}
var _coop_covers_removed: Dictionary = {}
var _coop_shop_pickups_taken: Dictionary = {}
var _pending_prop_push: Dictionary = {}
var _prop_push_last_msec: Dictionary = {}

# Gated roguelike neighborhood run (Santa Hunt solo/co-op and Story Mode).
var _keys := 0
var _district_state: Dictionary = {}
var _active_district := "a0"
var _hideout_id := "mall"
var _hideout_revealed := false
var _key_pickups: Array[KeyPickup] = []
var _cops: Array[MallCop] = []
var _cops_active := false
var _checkpoint_house := -1
var _mall_doors: MallDoors = null
var _money := 0
var _money_pickups: Array[MoneyPickup] = []
var _shop_offers: Array[String] = []
var _shop_prices: Array[int] = []
var _shop_sold: Array[bool] = []
var _shop_rerolls := 0
var _day_night: DayNightSky = null
## True while the A press that skipped the solo respawn countdown is held, so
## it cannot also open a gate or start a story talk on respawn.
var _a_swallowed_until_release := false
# Global wave counter for Santa Hunt and Infinite Dungeon: it counts every
# wave in the run, not a per-district wave number.
var _hunt_global_wave := 0
# Infinite Dungeon wave pacing.
var _dungeon_break := 0.0
var _dungeon_wave_spawned := 0
var _dungeon_wave_active := false
var _dungeon_started := false
var _dungeon_leaderboard_rank := -1
## Fenced neighborhoods (district ids a0..a5) whose wave set was triggered in
## this dungeon run. Entering an unvisited neighborhood (or a refreshed one,
## erased from this set) spawns its wave set.
var _dungeon_visited: Dictionary = {}
## Fenced neighborhood that owns the live wave set, or "" when none stands.
var _dungeon_wave_district := ""
var _dungeon_triggered_count := 0
var _dungeon_loops := 0
var _dungeon_refresh_timer := DUNGEON_REFRESH_INTERVAL
var _dungeon_save_house := -1
var _dungeon_save_menu_open := false
var _pending_dungeon_state: Dictionary = {}
# Mini-map state (13 x 13 cells): revealed = visited, completed = cleared
# cells (green), danger = cell where the kid died with rivals still standing.
var _minimap_revealed: Dictionary = {}
var _minimap_completed: Dictionary = {}
var _minimap_danger: Dictionary = {}
var _minimap_timer := 0.0
var _minimap_last_district := ""
# Last dynamic music state sent to DynamicMusic.
var _music_state := ""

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
	# An XMB save load starts Infinite Dungeon with the saved world seed.
	_pending_dungeon_state = _pending_dungeon_load()
	if not _pending_dungeon_state.is_empty():
		mode = 0
		map_id = "street"
		is_multiplayer = false
		my_peer_id = 1
		game_mode = GameModes.DUNGEON
		_coop_seed = maxi(1, int(_pending_dungeon_state.get("world_seed", 0)))
		_coop_seed_ready = true
	else:
		is_multiplayer = mode == 1
		if is_multiplayer and multiplayer.has_multiplayer_peer():
			my_peer_id = multiplayer.get_unique_id()
		else:
			my_peer_id = 1
		_resolve_mode(game)
	_run_seed_override = maxi(0, int(game.get("map_seed"))) if game != null else 0
	is_tutorial = not is_multiplayer and game_mode == GameModes.TUTORIAL
	# Arena scene solo runs: the tutorial and the mods-menu mod map sandbox.
	is_arena = not is_multiplayer and (game_mode == GameModes.ARENA or is_tutorial)
	is_team_mode = GameModes.is_team_mode(game_mode)
	is_coop = game_mode == GameModes.COOP
	is_story = is_coop and not is_multiplayer
	is_dungeon = not is_multiplayer and game_mode == GameModes.DUNGEON

	_setup_environment()
	_create_snow_emitter()

	audio = GameAudio.new()
	audio.name = "GameAudio"
	add_child(audio)
	# Dynamic music: an AudioStreamInteractive swaps between explore, combat
	# and boss clips as the fight starts and ends.
	music = DynamicMusic.new()
	music.name = "DynamicMusic"
	add_child(music)

	# Pause menu (Start).
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.closed.connect(_on_pause_closed)
	pause_menu.restart_requested.connect(_on_pause_restart)
	pause_menu.main_menu_requested.connect(_leave_to_main_menu)
	pause_menu.quit_requested.connect(_quit_gracefully)
	# Result screen buttons: PLAY AGAIN restarts solo / returns a multiplayer
	# match to the lobby; MAIN MENU leaves to the main menu (leaving any
	# multiplayer session first, like the pause menu's Leave Match button).
	hud.play_again_requested.connect(_on_result_play_again)
	hud.menu_requested.connect(_leave_to_main_menu)

	if _uses_arena_scene():
		_load_arena_scene()
	elif is_coop or is_dungeon:
		# The host's seed makes every peer build the same neighborhood. Clients
		# start on a placeholder and rebuild as soon as the seed arrives. Solo
		# Santa Hunt and Infinite Dungeon roll a fresh local seed for every run.
		if my_peer_id == 1:
			if _pending_dungeon_state.is_empty():
				_coop_seed = _run_seed_override if _run_seed_override > 0 else absi(_rng.randi()) % 900000 + 1
			_coop_seed_ready = true
		_setup_neighborhood(_coop_seed)
	else:
		world = StreetWorld.new()
		world.name = "Street"
		world.configure(map_id)
		world.set_seed(_run_seed_override)
		_world_root.add_child(world)
		world.cover_destroyed.connect(_on_cover_destroyed)
		world.reset_stream()

	upgrade_overlay = UpgradeOverlay.new()
	upgrade_overlay.name = "UpgradeOverlay"
	add_child(upgrade_overlay)
	upgrade_overlay.card_chosen.connect(_on_upgrade_chosen)

	shop_overlay = ShopOverlay.new()
	shop_overlay.name = "ShopOverlay"
	add_child(shop_overlay)
	shop_overlay.buy_requested.connect(_on_shop_buy)
	shop_overlay.reroll_requested.connect(_on_shop_reroll)
	shop_overlay.closed.connect(_on_shop_closed)

	player = Player.new()
	player.name = "Player"
	_actors_root.add_child(player)
	player.reset_state()
	player.lane_bounds = not _uses_arena_scene() and not is_coop
	# The neighborhood was built before the player existed in _ready(), so wire
	# the floor provider here too: without it the kid cannot stand on mall
	# floors, stairs or the escalator on the first run.
	if (is_coop or is_dungeon) and neighborhood != null and is_instance_valid(neighborhood):
		player.surface_provider = Callable(neighborhood, "surface_height_at")
	# Solo and multiplayer both use the over-the-shoulder aim camera.
	player.aim_camera = camera
	# Solo Infinite/Arena/Tutorial: hits grant brief invulnerability.
	# Multiplayer and Santa Hunt (solo or co-op): only respawn (spawn
	# protection) is invulnerable.
	player.hit_grants_invuln = not is_multiplayer and not is_coop and not is_dungeon
	player.set_active(true)
	player.throw_requested.connect(_on_player_throw)
	player.aiming_changed.connect(_on_player_aiming_changed)
	player.homing_denied.connect(_on_player_homing_denied)
	player.jumped.connect(_on_player_jumped)
	player.crouched_changed.connect(_on_player_crouched)
	player.hit_taken.connect(_on_player_hit)
	player.cover_changed.connect(_on_player_cover_changed)
	player.dashed.connect(_on_player_dashed)
	player.shield_changed.connect(_on_player_shield_changed)
	player.shield_broken.connect(_on_player_shield_broken)
	player.prop_pushed.connect(_on_player_prop_pushed)

	camera.target = player
	camera.set_aiming(false, player.facing)
	if is_arena:
		_place_player_in_arena()
	elif (is_coop or is_dungeon) and not is_multiplayer:
		_setup_solo_coop_record()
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
	if is_coop:
		mode_title = "CO-OP SANTA HUNT" if is_multiplayer else "SANTA HUNT"
	if is_dungeon:
		mode_title = "INFINITE DUNGEON"
	hud.set_mode(is_multiplayer, _match_map_label(), 1, mode_title)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_wave(1)
	hud.set_score(0, 0, 0)
	hud.set_cover(false)
	hud.set_money(0)
	hud.set_shield("", 0, 0, 0.0)
	muted = AudioServer.is_bus_mute(0)
	hud.set_muted(muted)
	hud.set_homing(0.0, player.homing_cooldown_total(), true)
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
		elif is_coop:
			_setup_solo_coop()
		elif is_dungeon:
			_setup_dungeon()
			if not _pending_dungeon_state.is_empty():
				_place_player_from_state(_pending_dungeon_state)
		else:
			hud.show_wave_banner(1)
	# Touch controls only on mobile / touchscreen web builds, only while playing.
	if MobileControls.is_mobile_device():
		_mobile_controls = MobileControls.new()
		_mobile_controls.name = "MobileControls"
		add_child(_mobile_controls)
		_mobile_controls.set_active(false)
	_xmb_setup()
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
			game_mode = GameModes.DUNGEON
			for candidate: String in [GameModes.TUTORIAL, GameModes.DUNGEON, GameModes.INFINITE, GameModes.COOP, GameModes.ARENA]:
				if GameMaps.supports_mode(map_id, candidate):
					game_mode = candidate
					break


## Multiplayer, solo Arena Survival and the Tutorial play on the map's arena
## scene. Only solo Infinite Run uses the streamed street.
func _uses_arena_scene() -> bool:
	if game_mode == GameModes.COOP or game_mode == GameModes.DUNGEON:
		return false
	return is_multiplayer or game_mode == GameModes.ARENA or game_mode == GameModes.TUTORIAL


## Name shown on the HUD map chip. Co-op has no map scene: it builds its own
## neighborhood, so it always plays on Snowball Street.
func _match_map_label() -> String:
	if is_coop or is_dungeon:
		return "Snowball Street"
	return GameMaps.display_name(map_id)


func _session() -> Node:
	return get_node_or_null("/root/Game")


func _net() -> Node:
	return get_node_or_null("/root/Net")


func _exit_tree() -> void:
	var xmb := _xmb()
	if xmb != null:
		xmb.call("unregister_save_adapter", self)
	if _dungeon_save_menu_open:
		_dungeon_save_menu_open = false
		get_tree().paused = false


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
	_upgrade_pick_pending = false
	_wave_cleared_offered = false
	_round_number = 1
	_round_active = true
	_round_wins = {}
	_team_round_wins = {TEAM_RED: 0, TEAM_BLUE: 0}
	_round_waiting_cards = false
	_round_losers.clear()
	_round_picks.clear()
	_round_pick_timeout = 0.0
	_coop_phase = "wave"
	_coop_enemy_next_id = 1
	_coop_wave_spawned = 0
	_hunt_wave_pending = false
	_coop_district_wave = 1
	_coop_district_wave_total = 1
	_coop_views.clear()
	_coop_santa_view = null
	_coop_snap_timer = 0.0
	_coop_waiting_picks = false
	_coop_picks_done.clear()
	_coop_pick_timeout = 0.0
	_coop_santa_hits = 0
	_coop_win_pending = false
	_coop_win_timer = 0.0
	_coop_win_scores.clear()
	_coop_mvp = -1
	_coop_win_sent = false
	_coop_ended = false
	_coop_props_removed.clear()
	_coop_covers_removed.clear()
	_coop_shop_pickups_taken.clear()
	_pending_prop_push.clear()
	_prop_push_last_msec.clear()
	_keys = 0
	_hunt_global_wave = 0
	_dungeon_break = 0.0
	_dungeon_wave_spawned = 0
	_dungeon_wave_active = false
	_dungeon_started = false
	_dungeon_leaderboard_rank = -1
	_dungeon_visited.clear()
	_dungeon_wave_district = ""
	_dungeon_triggered_count = 0
	_dungeon_loops = 0
	_dungeon_refresh_timer = DUNGEON_REFRESH_INTERVAL
	_dungeon_save_house = -1
	_shop_rerolls = 0
	_minimap_revealed.clear()
	_minimap_completed.clear()
	_minimap_danger.clear()
	_minimap_timer = 0.0
	_minimap_last_district = ""
	_music_state = ""
	_district_state.clear()
	_active_district = "a0"
	_hideout_revealed = false
	_key_pickups.clear()
	_cops.clear()
	_cops_active = false
	_checkpoint_house = -1
	_mall_doors = null
	_money = 0
	_money_pickups.clear()
	_shop_offers.clear()
	_shop_prices.clear()
	_shop_sold.clear()
	if shop_overlay != null and shop_overlay.is_open():
		shop_overlay.close()


func _setup_environment() -> void:
	_env_config = GameMaps.get_map(map_id)
	# GunSword's day/night shader sky replaces the flat ProceduralSky: sun,
	# moon, stars, clouds, ambient light and fog all follow one 4-minute day.
	_day_night = DayNightSky.new()
	_day_night.name = "DayNightSky"
	# Build with the map config before _ready runs; setup() skips a rebuild.
	_day_night.setup(_env_config)
	_day_night.night_changed.connect(_on_night_changed)
	add_child(_day_night)
	_apply_low_end_defaults()


## Day/night crossed the line: switch the neighborhood street lamps on or off.
func _on_night_changed(night: bool) -> void:
	if neighborhood != null and is_instance_valid(neighborhood):
		neighborhood.set_night(night)


## Low-end target (Android emulation on a Chromebook, Raspberry Pi 400): the
## project switches mobile devices to the Compatibility renderer; here we also
## drop MSAA on phones. Snow particle counts and shadow ranges are lowered too.
func _apply_low_end_defaults() -> void:
	if not OS.has_feature("mobile"):
		return
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED


func _create_snow_emitter() -> void:
	snow_emitter = CPUParticles3D.new()
	snow_emitter.name = "FallingSnow"
	snow_emitter.amount = 150 if OS.has_feature("mobile") else 280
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
	_flush_prop_pushes()
	_update_snow_position()
	if _dungeon_save_menu_open and not _xmb_menu_open():
		_on_dungeon_save_menu_closed()

	if Input.is_action_just_pressed("select") and not _xmb_menu_open() and not _dungeon_save_menu_open:
		_on_select_pressed()

	if state == GameState.PLAYING and not pause_menu.is_open():
		if _arena_bounds.size.x > 0.0 and arena != null and is_instance_valid(arena):
			_update_arena_wrap()
		if is_multiplayer:
			_update_multiplayer(delta)
		else:
			_update_playing(delta)
		if is_coop and player != null and not downed and not get_tree().paused:
			_update_save_checkpoint()
		elif is_dungeon and player != null and not downed and not get_tree().paused:
			_update_dungeon_save_house()
		if (is_coop or is_dungeon) and player != null:
			_update_roof_reveal()

	if state == GameState.PLAYING and player != null:
		hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
	_update_world_prompt()
	if is_coop or is_dungeon:
		_minimap_timer -= delta
		if _minimap_timer <= 0.0:
			_minimap_timer = 0.08
			_update_minimap()
	_update_music()

	_update_replay_recording(delta)
	_update_potg_flow(delta)
	if _mobile_controls != null:
		# On a result screen without a recap (all solo game overs, the tutorial
		# complete screen and the end of a multiplayer match) the touch controls
		# switch to result mode, which draws only START so the player can never
		# get stuck without buttons.
		var paused := pause_menu.is_open()
		var cinema_open := _victory_cinematic != null
		var credits_open := _story != null and is_instance_valid(_story) and _story.credits_rolling()
		var pad_live := state == GameState.PLAYING and not match_over and not paused and _potg_overlay == null and not cinema_open and not credits_open
		var on_result := (state == GameState.GAME_OVER or match_over) and not paused and _potg_overlay == null and not cinema_open
		_mobile_controls.set_active(pad_live or on_result, on_result and not pad_live)


func _update_snow_position() -> void:
	if snow_emitter == null or player == null:
		return
	if _uses_arena_scene() or is_coop or is_dungeon:
		snow_emitter.global_position = Vector3(player.global_position.x, 12.0, player.global_position.z)
		return
	snow_emitter.global_position = Vector3(player.global_position.x * 0.4, 10.5, player.global_position.z - 4.0)


## Wrap one world point across the arena's loop bounds (tiled edges).
func _wrap_arena_point(pos: Vector3) -> Vector3:
	if _arena_bounds.size.x <= 0.0 or _arena_bounds.size.y <= 0.0:
		return pos
	var out := pos
	var x0 := _arena_bounds.position.x
	var x1 := _arena_bounds.end.x
	var z0 := _arena_bounds.position.y
	var z1 := _arena_bounds.end.y
	if out.x > x1:
		out.x -= _arena_bounds.size.x
	elif out.x < x0:
		out.x += _arena_bounds.size.x
	if out.z > z1:
		out.z -= _arena_bounds.size.y
	elif out.z < z0:
		out.z += _arena_bounds.size.y
	return out


## Arena scene loop: the kid, rival kids, thrown snowballs and pickups wrap
## across the edge to the same relative position on the opposite side.
func _update_arena_wrap() -> void:
	if player == null or not is_instance_valid(player):
		return
	if not downed and player.active:
		var p0 := player.global_position
		var p1 := _wrap_arena_point(p0)
		if p1 != p0:
			player.global_position = p1
			player.velocity = Vector3.ZERO
			player.current_velocity = Vector3.ZERO
			camera.snap_to(p1)
	for enemy: Enemy in enemies:
		if enemy != null and is_instance_valid(enemy) and not enemy.is_knocked_out():
			var e0 := enemy.global_position
			var e1 := _wrap_arena_point(e0)
			if e1 != e0:
				enemy.anchor += e1 - e0
				enemy.global_position = e1
	for ball: Snowball in snowballs:
		if ball != null and is_instance_valid(ball) and ball.active:
			var b0 := ball.global_position
			var b1 := _wrap_arena_point(b0)
			if b1 != b0:
				ball.global_position = b1
	for node: Node in get_tree().get_nodes_in_group("heart_pickups"):
		var hp := node as Node3D
		if hp != null and is_instance_valid(hp):
			var h0 := hp.global_position
			var h1 := _wrap_arena_point(h0)
			if h1 != h0:
				hp.global_position = h1
	for pickup: MoneyPickup in _money_pickups:
		if pickup != null and is_instance_valid(pickup):
			var m0 := pickup.global_position
			var m1 := _wrap_arena_point(m0)
			if m1 != m0:
				pickup.global_position = m1
	for pickup2: KeyPickup in _key_pickups:
		if pickup2 != null and is_instance_valid(pickup2):
			var k0 := pickup2.global_position
			var k1 := _wrap_arena_point(k0)
			if k1 != k0:
				pickup2.global_position = k1
	for node2: Node in get_tree().get_nodes_in_group("remote_players"):
		var rp := node2 as RemotePlayer
		if rp == null or not is_instance_valid(rp):
			continue
		var t0: Vector3 = rp.target_pos
		var t1 := _wrap_arena_point(t0)
		if t1 != t0:
			rp.target_pos = t1
			rp.global_position = _wrap_arena_point(rp.global_position)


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
	# World border walls are removed from every map: the arena wraps across the
	# lines of its old walls like a tiled Starfox-style battle arena.
	_arena_bounds = Rect2()
	var boundary := arena.get_node_or_null("Boundary") as Node3D
	if boundary != null:
		var min_x := INF
		var max_x := -INF
		var min_z := INF
		var max_z := -INF
		var found_shape := false
		for child: Node in boundary.get_children():
			var cs := child as CollisionShape3D
			if cs == null:
				continue
			var cp := cs.global_position
			min_x = minf(min_x, cp.x)
			max_x = maxf(max_x, cp.x)
			min_z = minf(min_z, cp.z)
			max_z = maxf(max_z, cp.z)
			found_shape = true
		if found_shape and max_x > min_x and max_z > min_z:
			_arena_bounds = Rect2(min_x, min_z, max_x - min_x, max_z - min_z)
	var border_nodes: Array[Node] = []
	if boundary != null:
		border_nodes.append(boundary)
	for child2: Node in arena.get_children():
		if child2 == boundary:
			continue
		if str(child2.name).begins_with("SnowWall"):
			border_nodes.append(child2)
	for border: Node in border_nodes:
		if border.get_parent() != null:
			border.get_parent().remove_child(border)
		border.queue_free()
	# Houses saved in map scenes get a box occluder too (occlusion culling).
	for house_node: Node in arena.find_children("House*", "Node3D", true, false):
		MapProps.add_house_occluder(house_node as Node3D)
	_collect_map_entities()
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and cover.is_inside_tree() and not cover.destroyed.is_connected(_on_cover_destroyed):
			cover.destroyed.connect(_on_cover_destroyed)
		var prop := node as PhysicsProp
		if prop != null and prop.is_inside_tree() and not prop.broken.is_connected(_on_prop_broken):
			prop.broken.connect(_on_prop_broken)
		if prop != null and prop.is_inside_tree() and not prop.taken.is_connected(_on_prop_taken):
			prop.taken.connect(_on_prop_taken)
	_build_arena_lived_in_decor()


## Static-map dressing: non-colliding benches, snowmen, planters and lamp
## posts in the four corners so street, park and plaza maps feel lived-in.
func _build_arena_lived_in_decor() -> void:
	if arena == null or not is_instance_valid(arena) or is_tutorial:
		return
	if arena.get_node_or_null("LivedInDecor") != null:
		return
	var decor := Node3D.new()
	decor.name = "LivedInDecor"
	arena.add_child(decor)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := Vector3(sx * 17.2, 0.0, sz * 17.2)
			var yaw := atan2(-sx, -sz)
			var bench := Node3D.new()
			bench.name = "DecorBench"
			bench.position = corner
			bench.rotation.y = yaw + PI
			decor.add_child(bench)
			GameVisuals.box(bench, Vector3(2.2, 0.12, 0.55), Vector3(0.0, 0.46, 0.0), Color("8c6a4f"), Vector3.ZERO, "BenchSeat")
			GameVisuals.box(bench, Vector3(2.2, 0.5, 0.1), Vector3(0.0, 0.78, 0.3), Color("8c6a4f"), Vector3.ZERO, "BenchBack")
			GameVisuals.box(bench, Vector3(0.12, 0.46, 0.5), Vector3(-0.9, 0.23, 0.0), Color("4a3728"), Vector3.ZERO, "BenchLeg")
			GameVisuals.box(bench, Vector3(0.12, 0.46, 0.5), Vector3(0.9, 0.23, 0.0), Color("4a3728"), Vector3.ZERO, "BenchLeg")
			var snow_center := corner + Vector3(-sx * 2.4, 0.0, -sz * 1.2)
			GameVisuals.sphere(decor, 0.55, snow_center + Vector3(0.0, 0.55, 0.0), Color("f8fafc"), Vector3.ONE, "DecorSnowman")
			GameVisuals.sphere(decor, 0.38, snow_center + Vector3(0.0, 1.25, 0.0), Color("f8fafc"), Vector3.ONE, "DecorSnowman")
			GameVisuals.sphere(decor, 0.22, snow_center + Vector3(0.0, 1.78, 0.0), Color("fff7ed"), Vector3.ONE, "DecorSnowman")
			GameVisuals.box(decor, Vector3(0.18, 0.08, 0.3), snow_center + Vector3(0.0, 1.72, 0.24), Color("f97316"), Vector3.ZERO, "SnowmanNose")
			var planter := corner + Vector3(-sx * 1.4, 0.0, sz * 0.9)
			GameVisuals.box(decor, Vector3(1.2, 0.5, 1.2), planter + Vector3(0.0, 0.25, 0.0), Color("5b4636"), Vector3.ZERO, "DecorPlanter")
			GameVisuals.sphere(decor, 0.45, planter + Vector3(0.0, 0.82, 0.0), Color("166534"), Vector3.ONE, "DecorPlanterBush")
			GameVisuals.box(decor, Vector3(0.12, 3.4, 0.12), corner + Vector3(sx * -0.6, 1.7, -sz * 1.6), Color("1f2937"), Vector3.ZERO, "DecorLampPost")
			var lamp := OmniLight3D.new()
			lamp.name = "DecorLampGlow"
			lamp.light_color = Color("ffd166")
			lamp.light_energy = 1.4
			lamp.omni_range = 7.0
			lamp.position = corner + Vector3(sx * -0.6, 3.4, -sz * 1.6)
			decor.add_child(lamp)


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
	# Solo Santa Hunt downed: A, Enter or pad Start skips the respawn countdown
	# (the HUD hint says A / ENTER: SKIP) instead of opening the pause menu.
	if _can_skip_solo_respawn() and (event.is_action_pressed("start") or event.is_action_pressed("ui_accept") or event.is_action_pressed("button_a")):
		skip_solo_respawn()
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("start"):
		return
	if _xmb_menu_open() or _dungeon_save_menu_open:
		return
	if pause_menu.is_open():
		# While the pause menu is open its focused buttons consume Enter, Space
		# and pad A (ui_accept) themselves, and PauseMenu closes on Escape or
		# gamepad Start. Main must not also react to Enter here.
		return
	# A modal screen in focus (card picker, replay, cinematic, sub-menu...) keeps
	# Start and Select to itself until it is dismissed.
	if UiModal.any():
		return
	_on_start_pressed()
	get_viewport().set_input_as_handled()


func _on_start_pressed() -> void:
	if UiModal.any():
		return
	if state == GameState.GAME_OVER or (not is_multiplayer and match_over):
		_start_new_game()
		return
	if state == GameState.PLAYING:
		_open_pause_menu()


## PLAY AGAIN button on the result overlay. Solo runs restart at once. In a
## multiplayer match the host returns everyone to the lobby right away and a
## client asks the host to do the same; with no live session (local test) the
## match scene reloads.
func _on_result_play_again() -> void:
	if is_multiplayer:
		if not match_over or _lobby_returning:
			return
		var net := _net()
		if net != null and bool(net.get("in_match")):
			if bool(net.get("is_host")):
				_request_return_to_lobby()
			else:
				net.call("request_return_to_lobby")
		else:
			_restart_local_multiplayer_match()
		return
	if state == GameState.GAME_OVER or match_over:
		_start_new_game()


## Offline / single-peer multiplayer result (no network session): load the
## same match again for a fresh round.
func _restart_local_multiplayer_match() -> void:
	get_tree().paused = false
	_cancel_potg_flow()
	_close_death_replay()
	if upgrade_overlay != null and upgrade_overlay.is_open():
		upgrade_overlay.close()
	if shop_overlay != null and shop_overlay.is_open():
		shop_overlay.close()
	if pause_menu.is_open():
		pause_menu.close()
	get_tree().reload_current_scene()


func _open_pause_menu() -> void:
	if _xmb_menu_open() or _dungeon_save_menu_open:
		return
	if UiModal.any():
		return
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
	# Closing the pause menu on a result screen gives focus back to PLAY AGAIN.
	if hud != null and hud.is_result_visible():
		hud.focus_result_default()


func _on_pause_restart() -> void:
	if is_multiplayer:
		return
	_force_close_pause()
	_start_new_game()


## Main menu button (pause menu Main Menu / Leave Match and the result
## screen's MAIN MENU): a multiplayer session is left first.
func _leave_to_main_menu() -> void:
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
	if UiModal.any():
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
	_close_death_replay()
	if upgrade_overlay != null and upgrade_overlay.is_open():
		upgrade_overlay.close()
	if pause_menu.is_open():
		pause_menu.close()
	if _story != null and is_instance_valid(_story):
		_story.queue_free()
		_story = null
	_clear_transient_actors()
	santa = null
	enemies.clear()
	snowballs.clear()
	player.reset_state()
	player.reset_upgrades()
	if not is_coop and not is_dungeon:
		player.surface_provider = Callable()
	if _uses_arena_scene():
		_load_arena_scene()
		_place_player_in_arena()
	elif is_coop or is_dungeon:
		# A custom seed is kept across restarts; a random run rolls fresh.
		_coop_seed = _run_seed_override if _run_seed_override > 0 else absi(_rng.randi()) % 900000 + 1
		_coop_seed_ready = true
		_setup_neighborhood(_coop_seed)
		_setup_solo_coop_record()
		camera.set_aiming(false, player.facing)
		camera.snap_to(player.global_position)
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
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_wave(wave)
	if is_arena:
		hud.set_score(0, 0, 0.0, _arena_info())
	else:
		hud.set_score(0, 0, 0)
	hud.set_cover(false)
	hud.set_homing(0.0, player.homing_cooldown_total(), true)
	audio.play("start")
	if is_tutorial:
		_begin_tutorial()
	elif is_coop:
		_setup_solo_coop()
	elif is_dungeon:
		_setup_dungeon()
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
	if is_dungeon:
		score = _dungeon_score()
		details = "WAVE %d  •  KNOCKOUTS %d  •  %d s SURVIVED  •  1 LIFE" % [wave, kos, int(run_time)]
	elif is_arena:
		details = "TIME %d s  •  KNOCKOUTS %d  •  WAVE %d" % [int(run_time), kos, wave]
	elif is_story:
		details = "THE STOLEN CHARITY FUND  •  MALL SANTA STILL AT LARGE"
	# Solo runs never record a replay and have no Play of the Game recap: the
	# result screen is the end state, and Start plays again right away.
	hud.show_game_over(score, kos, int(distance), details)
	if is_dungeon:
		var player_name := Game.username if _session() != null else "Snow Kid"
		_dungeon_leaderboard_rank = Leaderboard.submit(player_name, score, wave, kos, int(run_time))
		var entries := Leaderboard.load_entries()
		hud.show_leaderboard(entries, _dungeon_leaderboard_rank)
		audio.play("highscore" if _dungeon_leaderboard_rank == 0 else "game_over")
		return
	audio.play("game_over")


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
	_money_pickups.clear()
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
	if is_coop:
		_update_solo_coop(delta)
		return
	if is_dungeon:
		_update_dungeon(delta)
		return
	if not player.active:
		return
	_update_money_pickups()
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
	if _upgrade_pick_pending:
		return
	if _wave_break > 0.0:
		_wave_break = maxf(0.0, _wave_break - delta)
		if _wave_break <= 0.0:
			_begin_wave(wave + 1)
		return
	var size := _wave_size(wave)
	if _wave_spawned >= size and enemies.is_empty():
		if not _wave_cleared_offered:
			_wave_cleared_offered = true
			# Roguelike upgrades: after every cleared wave (not in the tutorial)
			# the run pauses on a pick-1-of-3 upgrade card screen.
			if is_tutorial:
				_wave_break = ARENA_WAVE_BREAK if arena else INFINITE_WAVE_BREAK
				hud.show_toast("WAVE %d CLEARED!" % wave, 1.5)
			else:
				_offer_wave_upgrade()
		return
	if _wave_cleared_offered or _wave_spawned >= size:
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
	_wave_cleared_offered = false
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


## Solo roguelike pick: freeze the run and show three upgrade cards.
func _offer_wave_upgrade() -> void:
	if is_multiplayer or is_tutorial:
		return
	_apply_wave_clear_heal()
	var offers := Upgrades.roll_wave_upgrades(_rng, player.cards, 3)
	if offers.is_empty():
		_wave_break = 0.8
		return
	_upgrade_pick_pending = true
	player.set_active(false)
	hud.set_cover(false)
	get_tree().paused = true
	upgrade_overlay.start_pick("WAVE %d CLEARED!" % wave, "Pick one upgrade for the next wave.", offers)


## One handler for every modal card picker: solo/co-op wave upgrades and
## versus round-loser modifier cards.
func _on_upgrade_chosen(id: String) -> void:
	if is_coop:
		_coop_on_card_chosen(id)
		return
	if is_multiplayer:
		_versus_on_card_chosen(id)
		return
	if not _upgrade_pick_pending:
		return
	_upgrade_pick_pending = false
	get_tree().paused = false
	player.apply_upgrade(id)
	player.set_active(true)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
	_wave_break = 0.9
	if is_dungeon:
		_dungeon_break = 0.9
	audio.play("heart", 1.1)
	hud.show_toast("UPGRADE: %s" % Upgrades.card_name(id), 1.9)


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
	_spawn_snowball("player", mode_name, origin, direction, 14.0, 0, false, player.snowball_mods())
	_play_throw_sound(mode_name)
	if _tutorial != null:
		# strafe_holding is still set while B is released: "aimed" + strafe = lob.
		_tutorial.notify_throw(mode_name, player.strafe_holding)
	_replay_add_event("throw", {"peer": my_peer_id, "v": origin, "v2": direction.normalized(), "mode": mode_name, "speed": _replay_throw_speed(mode_name)})


func _on_player_dashed() -> void:
	if state != GameState.PLAYING:
		return
	audio.play("jump", 1.5)
	audio.play("throw", 1.4)
	_spawn_puff(player.global_position + Vector3(0.0, 0.45, 0.0))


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


func _spawn_snowball(team: String, mode_name: String, origin: Vector3, dir: Vector3, speed: float, owner_peer: int = 0, mp: bool = false, mods: Dictionary = {}) -> Snowball:
	var ball := Snowball.new()
	ball.name = "Snowball"
	ball.team = team
	ball.owner_peer = owner_peer
	ball.is_multiplayer = mp
	ball.coop_mode = is_coop
	var is_player_ball := team == "player" or (is_coop and team.begins_with("p"))
	var damage := int(mods.get("damage", 1))
	var radius_scale := float(mods.get("radius_scale", 1.0))
	var homing_big := is_player_ball and bool(mods.get("homing_big", false))
	var homing_life_bonus := float(mods.get("homing_life_bonus", 0.0)) if is_player_ball else 0.0
	var homing_turn_scale := float(mods.get("homing_turn_scale", 1.0)) if is_player_ball else 1.0
	var all_homing := is_player_ball and bool(mods.get("all_homing", false))
	ball.damage = maxi(1, damage)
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
	ball.radius *= radius_scale
	if all_homing and mode_name != "lob":
		# ALL SNOWBALLS HOMING card: every throw chases the nearest rival.
		ball.mode = Snowball.Mode.HOMING
		ball.arc_gravity = 0.0
		ball.speed = 14.0
		ball.life = 3.6
	if ball.mode == Snowball.Mode.HOMING and mode_name != "lob":
		ball.life += homing_life_bonus
		ball.homing_turn_scale = homing_turn_scale
		if homing_big:
			# BIG HOMING SNOWBALL: bigger, harder to dodge, +1 damage, longer.
			# (Enemy lobs never turn into homing shots, so this is player-only.)
			ball.radius *= 1.45
			ball.life += 1.2
			ball.homing_turn_scale *= 1.2
			ball.damage += 1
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
	heart.position = Vector3(pos.x, pos.y, pos.z)
	_actors_root.add_child(heart)
	heart.collected.connect(_on_heart_collected)
	_replay_add_event("heart", {"peer": my_peer_id, "v": Vector3(pos.x, 0.0, pos.z)})
	return heart


## Rival money: coin pickups spawn where a rival kid is knocked out. Walk over
## one to collect it. The Mall upgrade shop takes this money for cards.
func _spawn_money(pos: Vector3, amount: int = -1) -> MoneyPickup:
	var value := amount if amount > 0 else _rng.randi_range(2, 5)
	var pickup := MoneyPickup.new()
	pickup.setup(value)
	pickup.position = Vector3(pos.x + _rng.randf_range(-0.35, 0.35), pos.y, pos.z + _rng.randf_range(-0.35, 0.35))
	_actors_root.add_child(pickup)
	_money_pickups.append(pickup)
	return pickup


func _money_collector_for(pos: Vector3) -> int:
	if not downed and player != null and is_instance_valid(player) and player.active:
		if Vector2(player.global_position.x - pos.x, player.global_position.z - pos.z).length() <= MoneyPickup.PICKUP_RANGE and absf(player.global_position.y - pos.y) <= 1.6:
			return my_peer_id
	if is_multiplayer:
		for id: int in _sorted_peer_ids():
			if id == my_peer_id:
				continue
			var rec: Dictionary = mp_players.get(id, {})
			if bool(rec.get("downed", false)):
				continue
			var rp: Vector3 = rec.get("pos", Vector3.ZERO) as Vector3
			if Vector2(rp.x - pos.x, rp.z - pos.z).length() <= MoneyPickup.PICKUP_RANGE and absf(rp.y - pos.y) <= 1.6:
				return id
	return 0


## Host / solo frame: collect any coin pickup a nearby kid touches.
func _update_money_pickups() -> void:
	if _actors_root == null or not is_instance_valid(_actors_root):
		return
	for i in range(_money_pickups.size() - 1, -1, -1):
		var pickup := _money_pickups[i]
		if not is_instance_valid(pickup) or pickup.collected_flag:
			_money_pickups.remove_at(i)
			continue
		var collector := _money_collector_for(pickup.global_position)
		if collector <= 0:
			continue
		var value := pickup.value
		pickup.collect()
		_money_pickups.remove_at(i)
		_money += value
		hud.set_money(_money)
		if collector == my_peer_id:
			hud.show_toast("MONEY  +$%d" % value, 1.2)
			audio.play("coin", 1.0)
		if is_multiplayer and my_peer_id == 1:
			_coop_broadcast_state()


## Client: mirror the host's uncollected coin pickups as spinning views.
func _sync_coop_money_views(raw: Array) -> void:
	if _actors_root == null or not is_instance_valid(_actors_root):
		return
	var wanted: Array = []
	for pv: Variant in raw:
		if pv is Dictionary:
			var d: Dictionary = pv as Dictionary
			if d.get("pos", null) is Vector3:
				wanted.append({"pos": d.get("pos") as Vector3, "value": maxi(1, int(d.get("value", 1)))})
	for i in range(_money_pickups.size() - 1, -1, -1):
		var view := _money_pickups[i]
		if not is_instance_valid(view):
			_money_pickups.remove_at(i)
			continue
		var matched := -1
		for j in wanted.size():
			var wpos: Vector3 = (wanted[j] as Dictionary).get("pos", Vector3.ZERO) as Vector3
			if Vector2(view.global_position.x - wpos.x, view.global_position.z - wpos.z).length() < 0.6:
				matched = j
				break
		if matched >= 0:
			wanted.remove_at(matched)
		else:
			view.queue_free()
			_money_pickups.remove_at(i)
	for entry_v: Variant in wanted:
		var entry: Dictionary = entry_v as Dictionary
		var pickup := MoneyPickup.new()
		pickup.setup(int(entry.get("value", 1)))
		pickup.position = entry.get("pos", Vector3.ZERO) as Vector3
		pickup.name = "MoneyView_%d" % _coop_enemy_next_id
		_coop_enemy_next_id += 1
		_actors_root.add_child(pickup)
		_money_pickups.append(pickup)


func _mall_complex() -> MallComplex:
	if neighborhood != null and is_instance_valid(neighborhood):
		return neighborhood.mall_complex()
	return null


## Roll the three upgrade cards the Mall shop sells this run. The roll uses
## its own RNG seeded from the run seed so the host and every co-op client see
## the same shop; hosts also send the offers in every co-op snapshot.
func _reset_shop_state() -> void:
	_shop_offers.clear()
	_shop_prices.clear()
	_shop_sold.clear()
	_shop_rerolls = 0
	var shop_rng := RandomNumberGenerator.new()
	if _coop_seed > 0:
		shop_rng.seed = _coop_seed ^ 0x53484f50
	else:
		shop_rng.randomize()
	var owned: Array = player.cards if player != null else []
	var offers := Upgrades.roll_wave_upgrades(shop_rng, owned, 3)
	var prices := Upgrades.shop_prices(offers.size())
	for i in offers.size():
		_shop_offers.append(offers[i])
		_shop_prices.append(prices[i] if i < prices.size() else 18 + i * 9)
		_shop_sold.append(false)


## True when the local kid already owns this one-time shop card.
func _shop_owns_one_time(id: String) -> bool:
	if player == null or not player.cards.has(id):
		return false
	return id in ["dash", "all_homing", "big_homing", "second_wind", "do_u_lift"]


func _open_shop() -> void:
	if shop_overlay == null or shop_overlay.is_open():
		return
	if state != GameState.PLAYING or match_over or downed or player == null:
		return
	if _shop_offers.is_empty():
		_reset_shop_state()
	player.swallow_a_press()
	player.cancel_crouch()
	shop_overlay.open_shop(_shop_offers, _shop_prices, _money, _shop_sold, Upgrades.shop_reroll_cost(_shop_rerolls))
	hud.set_cover(false)
	if is_multiplayer:
		_freeze_local_for_modal()
	else:
		player.set_active(false)
		get_tree().paused = true


func _on_shop_closed() -> void:
	if is_multiplayer:
		_unfreeze_local_after_modal()
	else:
		get_tree().paused = false
		if state == GameState.PLAYING and not downed and not match_over and not upgrade_overlay.is_open():
			player.set_active(true)
	hud.set_cover(player.is_protected() if player != null else false)


func _on_shop_buy(index: int) -> void:
	if not shop_overlay.is_open() or index < 0 or index >= _shop_offers.size():
		return
	if _shop_sold[index]:
		return
	var early_id := _shop_offers[index]
	if _shop_owns_one_time(early_id):
		hud.show_toast("ALREADY OWNED  •  %s" % Upgrades.card_name(early_id), 1.4)
		return
	var price := _shop_prices[index]
	if price > _money:
		hud.show_toast("NOT ENOUGH MONEY  •  NEED $%d" % price, 1.4)
		return
	if is_multiplayer and my_peer_id != 1:
		# Online co-op: the host owns the shared money and the sold flags.
		if match_sync != null:
			match_sync.broadcast_data("coop_shop_buy", {"index": index})
		return
	_host_apply_shop_purchase(my_peer_id, index)


## Reroll button pressed in the shop: the host validates and rolls new stock.
func _on_shop_reroll() -> void:
	if shop_overlay == null or not shop_overlay.is_open():
		return
	if is_multiplayer and my_peer_id != 1:
		if match_sync != null:
			match_sync.broadcast_data("coop_shop_reroll", {})
		return
	_host_apply_shop_reroll(my_peer_id)


## True when a peer's kid (host's local kid or a co-op remote kid) is at the
## mall upgrade shop counter.
func _peer_near_shop(peer_id: int) -> bool:
	var mall_shop := _mall_complex()
	if mall_shop == null:
		return false
	if peer_id == my_peer_id:
		return player != null and is_instance_valid(player) and mall_shop.is_near_shop(player.global_position)
	var rec_v: Variant = mp_players.get(peer_id, null)
	if not (rec_v is Dictionary):
		return false
	var node := (rec_v as Dictionary).get("node") as Node3D
	return node != null and is_instance_valid(node) and mall_shop.is_near_shop(node.global_position)


## Host: pay the reroll price and replace the three shop offers with fresh
## cards (never the ones already on sale or one-time cards already owned).
## [param requester_peer] is the peer that pressed REROLL: the host itself
## (needs the open shop) or a co-op client (must be near the shop counter).
func _host_apply_shop_reroll(requester_peer: int = -1) -> void:
	if player == null:
		return
	if requester_peer < 0 or requester_peer == my_peer_id:
		if shop_overlay == null or not shop_overlay.is_open():
			return
	elif not _peer_near_shop(requester_peer):
		return
	var cost := Upgrades.shop_reroll_cost(_shop_rerolls)
	if cost > _money:
		_refresh_open_shop()
		return
	_money -= cost
	_shop_rerolls += 1
	hud.set_money(_money)
	var shop_rng := RandomNumberGenerator.new()
	if _coop_seed > 0:
		shop_rng.seed = _coop_seed ^ 0x53484f50 ^ (_shop_rerolls * 0x9e3779b1)
	else:
		shop_rng.randomize()
	var offers := Upgrades.roll_wave_upgrades(shop_rng, player.cards, 3, _shop_offers)
	_shop_offers.assign(offers)
	_shop_prices.assign(Upgrades.shop_prices(_shop_offers.size()))
	_shop_sold.clear()
	for i in _shop_offers.size():
		_shop_sold.append(false)
	_refresh_open_shop()
	audio.play("heart", 0.9)
	if is_multiplayer and match_sync != null:
		match_sync.broadcast_data("coop_shop_bought", {"buyer": 0, "index": -1, "id": "", "money": _money, "sold": _shop_sold.duplicate(), "offers": _shop_offers.duplicate(), "prices": _shop_prices.duplicate(), "rerolls": _shop_rerolls})
		_coop_broadcast_state()


## Refresh the open shop overlay with the current stock, money and reroll price.
func _refresh_open_shop() -> void:
	if shop_overlay == null or not shop_overlay.is_open():
		return
	shop_overlay.refresh_shop(_shop_offers, _shop_prices, _money, _shop_sold, Upgrades.shop_reroll_cost(_shop_rerolls))


## Host: validate and apply one shop purchase for `buyer` (host or a client).
## The shared money pays, the card is marked sold, the buyer's local kid gets
## the upgrade and every client receives the updated money/sold state.
func _host_apply_shop_purchase(buyer: int, index: int) -> void:
	if index < 0 or index >= _shop_offers.size() or _shop_sold[index]:
		return
	var id := _shop_offers[index]
	if buyer == my_peer_id and _shop_owns_one_time(id):
		hud.show_toast("ALREADY OWNED  •  %s" % Upgrades.card_name(id), 1.4)
		return
	var price := _shop_prices[index]
	if price > _money:
		if buyer == my_peer_id:
			hud.show_toast("NOT ENOUGH MONEY  •  NEED $%d" % price, 1.4)
		elif match_sync != null:
			match_sync.broadcast_data("coop_shop_bought", {"buyer": buyer, "index": index, "id": "", "money": _money, "sold": _shop_sold.duplicate(), "rerolls": _shop_rerolls})
		return
	_money -= price
	_shop_sold[index] = true
	hud.set_money(_money)
	if buyer == my_peer_id:
		_apply_shop_card_local(id)
	_refresh_open_shop()
	if is_multiplayer and match_sync != null:
		match_sync.broadcast_data("coop_shop_bought", {"buyer": buyer, "index": index, "id": id, "money": _money, "sold": _shop_sold.duplicate(), "rerolls": _shop_rerolls})
		_coop_broadcast_state()


## Apply a bought card to the local kid and refresh the local HUD.
func _apply_shop_card_local(id: String) -> void:
	if id == "" or player == null:
		return
	player.apply_upgrade(id)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
	hud.show_toast("BOUGHT: %s" % Upgrades.card_name(id), 1.8)
	audio.play("heart", 1.15)


## Client: host confirmed a shop purchase. Apply the card when this peer is
## the buyer and refresh the open shop with the host's money and sold flags.
func _on_coop_shop_bought(data: Dictionary) -> void:
	if data.has("money"):
		_money = maxi(0, int(data.get("money", _money)))
		hud.set_money(_money)
	if data.has("offers") and data.get("offers") is Array:
		var offers_arr: Array = data.get("offers") as Array
		var prices_arr: Array = data.get("prices", []) as Array
		_shop_offers.clear()
		_shop_prices.clear()
		_shop_sold.clear()
		for i in offers_arr.size():
			_shop_offers.append(str(offers_arr[i]))
			_shop_prices.append(int(prices_arr[i]) if i < prices_arr.size() else 18 + i * 9)
			_shop_sold.append(false)
	if data.has("rerolls"):
		_shop_rerolls = maxi(0, int(data.get("rerolls", _shop_rerolls)))
	var raw_sold: Variant = data.get("sold", null)
	if raw_sold is Array:
		var sold_arr: Array = raw_sold as Array
		for i in _shop_sold.size():
			if i < sold_arr.size():
				_shop_sold[i] = bool(sold_arr[i])
	var buyer := int(data.get("buyer", 0))
	if buyer == my_peer_id:
		var id := str(data.get("id", ""))
		if id != "" and (not _shop_owns_one_time(id) or not bool(player.cards.has(id))):
			_apply_shop_card_local(id)
	_refresh_open_shop()


func _on_player_shield_changed(kind: String, hp: int, max_hp: int, wetness: float) -> void:
	hud.set_shield(kind, hp, max_hp, wetness)
	if is_multiplayer:
		_send_mp_state()


func _on_player_shield_broken(kind: String) -> void:
	var label := "TRASHCAN SHIELD BROKE!" if kind == "trashcan" else "BOX SHIELD SOAKED THROUGH!"
	hud.show_toast(label, 1.6)
	audio.play("crash", 1.1)
	camera.add_shake(0.35)
	if player != null:
		_spawn_puff(player.global_position + Vector3(0.0, 1.0, 0.0))


func _on_prop_broken(prop: PhysicsProp, pos: Vector3) -> void:
	audio.play("crash", 1.0)
	_spawn_puff(pos + Vector3(0.0, 0.4, 0.0))
	hud.set_cover(player.is_protected() and state == GameState.PLAYING)
	if is_multiplayer:
		_mp_prop_removed_event(prop, pos, "broken")


## Local kid lifted a prop as a shield: tell every peer to remove it and
## render the remote kid's worn shield from the state packet.
func _on_prop_taken(prop: PhysicsProp) -> void:
	if not is_multiplayer or prop == null or not is_instance_valid(prop):
		return
	_mp_prop_removed_event(prop, prop.global_position, "held")
	_send_mp_state()


func _on_heart_collected(heal_amount: int) -> void:
	if is_multiplayer or state != GameState.PLAYING:
		return
	var gained := player.heal(heal_amount)
	if gained > 0:
		hud.set_hearts(player.hearts, player.max_hearts)
		audio.play("heart")
		hud.show_toast("HEART  +%d" % gained, 1.3)


## Hidden collectibles tucked inside some small mall facade shops: apply the
## heart or upgrade card for the local kid and confirm the take so the mall
## frees the pickup.
func _try_collect_mall_pickup(kind: String, id: String) -> bool:
	if state != GameState.PLAYING or match_over or downed or player == null or not is_instance_valid(player) or not player.active:
		return false
	if kind == "heart":
		if player.hearts >= player.max_hearts:
			return false
		var gained := player.heal(1)
		if gained <= 0:
			return false
		hud.set_hearts(player.hearts, player.max_hearts)
		audio.play("heart")
		hud.show_toast("HIDDEN HEART  +%d" % gained, 1.4)
		if hud.has_method("show_pickup_card"):
			hud.call("show_pickup_card", kind, id)
		if is_multiplayer:
			_send_mp_state()
		return true
	if kind == "card":
		if not Upgrades.CARDS.has(id) or player.cards.has(id):
			return false
		player.apply_upgrade(id)
		hud.set_hearts(player.hearts, player.max_hearts)
		hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
		audio.play("block", 1.15)
		var card_name := str((Upgrades.CARDS.get(id, {}) as Dictionary).get("name", id))
		hud.show_toast("HIDDEN CARD  •  %s" % card_name, 2.0)
		if hud.has_method("show_pickup_card"):
			hud.call("show_pickup_card", kind, id)
		if is_multiplayer:
			_send_mp_state()
		return true
	return false


# -- Multiplayer physics sync -------------------------------------------------

## Stable key for a prop or cover node relative to its generated world root.
## Every peer builds the same neighborhood/map in the same order, so the tree
## path is identical on every peer.
func _physics_key(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if neighborhood != null and is_instance_valid(neighborhood) and neighborhood.is_ancestor_of(node):
		return str(neighborhood.get_path_to(node))
	if world != null and is_instance_valid(world) and world.is_ancestor_of(node):
		return str(world.get_path_to(node))
	if arena != null and is_instance_valid(arena) and arena.is_ancestor_of(node):
		return str(arena.get_path_to(node))
	if node.is_inside_tree():
		return str(node.get_path())
	return str(node.name)


func _pickup_key(pos: Vector3) -> String:
	return str(Vector3i(roundi(pos.x * 10.0), roundi(pos.y * 10.0), roundi(pos.z * 10.0)))


func _find_prop_by_key(key: String) -> PhysicsProp:
	if key == "" or not is_inside_tree():
		return null
	for node: Node in get_tree().get_nodes_in_group(PhysicsProp.GROUP):
		var prop := node as PhysicsProp
		if prop != null and is_instance_valid(prop) and not prop.is_queued_for_deletion() and _physics_key(prop) == key:
			return prop
	return null


func _find_cover_by_key(key: String) -> Cover:
	if key == "" or not is_inside_tree():
		return null
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and is_instance_valid(cover) and not cover.is_queued_for_deletion() and cover.is_alive() and _physics_key(cover) == key:
			return cover
	return null


func _mp_prop_removed_event(prop: PhysicsProp, pos: Vector3, reason: String) -> void:
	if not is_multiplayer or match_sync == null or prop == null or not is_instance_valid(prop):
		return
	var key := _physics_key(prop)
	if key == "":
		return
	_coop_props_removed[key] = reason
	match_sync.broadcast_data("prop_removed", {"key": key, "pos": pos, "reason": reason, "peer": my_peer_id})


func _mp_cover_removed_event(cover: Cover, pos: Vector3) -> void:
	if not is_multiplayer or match_sync == null or cover == null or not is_instance_valid(cover):
		return
	var key := _physics_key(cover)
	if key == "":
		return
	_coop_covers_removed[key] = true
	match_sync.broadcast_data("cover_removed", {"key": key, "pos": pos, "peer": my_peer_id})


## Hidden mall pickup consumed on this peer: remove it on every other peer
## (and on the host's copy) without granting the card twice.
func _on_shop_pickup_taken(kind: String, id: String, pos: Vector3) -> void:
	_coop_apply_shop_pickup_at(pos)
	if not is_multiplayer or match_sync == null:
		return
	match_sync.broadcast_data("shop_pickup_taken", {"pos": pos, "kind": kind, "id": id})


func _coop_apply_shop_pickup_at(pos: Vector3) -> void:
	_coop_shop_pickups_taken[_pickup_key(pos)] = pos
	var mall := _mall_complex()
	if mall != null and is_instance_valid(mall) and mall.has_method("remove_shop_pickup_near"):
		mall.call("remove_shop_pickup_near", pos, 0.8)


func _apply_remote_prop_removed(key: String, reason: String) -> void:
	var prop := _find_prop_by_key(key)
	if prop != null:
		prop.apply_remote_removed(reason == "held")


func _apply_remote_cover_removed(key: String) -> void:
	var cover := _find_cover_by_key(key)
	if cover != null:
		cover.apply_remote_destroy()


func _apply_remote_cover_damaged(key: String, hp: int) -> void:
	var cover := _find_cover_by_key(key)
	if cover != null:
		cover.apply_remote_hp(hp)


func _apply_remote_prop_push(data: Dictionary) -> void:
	var impulse_v: Variant = data.get("impulse", null)
	if not (impulse_v is Vector3):
		return
	var prop := _find_prop_by_key(str(data.get("key", "")))
	if prop == null:
		return
	var impulse: Vector3 = impulse_v as Vector3
	if impulse.length_squared() > 0.0001:
		prop.apply_central_impulse(impulse)


## Client walking into a prop: send the shove to the host so its simulation
## (and the host snapshot every peer converges on) follows the local push.
func _on_player_prop_pushed(prop: PhysicsProp, impulse: Vector3) -> void:
	if not is_multiplayer or match_sync == null:
		return
	if prop == null or not is_instance_valid(prop) or prop.is_queued_for_deletion():
		return
	if impulse.length_squared() <= 0.0001:
		return
	var key := _physics_key(prop)
	if key == "":
		return
	if my_peer_id == 1:
		# The host already applied the shove to its own prop: relay it to clients.
		match_sync.broadcast_data("prop_push", {"key": key, "impulse": impulse})
		return
	var acc := Vector3.ZERO
	var pending: Variant = _pending_prop_push.get(key, null)
	if pending is Dictionary:
		acc = (pending as Dictionary).get("impulse", Vector3.ZERO) as Vector3
	_pending_prop_push[key] = {"impulse": acc + impulse}


## Flush accumulated client prop pushes at most every 80 ms per prop.
func _flush_prop_pushes() -> void:
	if _pending_prop_push.is_empty():
		return
	if not is_multiplayer or match_sync == null or my_peer_id == 1:
		_pending_prop_push.clear()
		return
	var now := Time.get_ticks_msec()
	for key_v: Variant in _pending_prop_push.keys():
		var key := str(key_v)
		if now - int(_prop_push_last_msec.get(key, 0)) < 80:
			continue
		var entry: Variant = _pending_prop_push.get(key_v, null)
		_pending_prop_push.erase(key_v)
		if not (entry is Dictionary):
			continue
		var impulse: Vector3 = (entry as Dictionary).get("impulse", Vector3.ZERO) as Vector3
		if impulse.length_squared() <= 0.0001:
			continue
		_prop_push_last_msec[key] = now
		match_sync.broadcast_data("prop_push", {"key": key, "impulse": impulse})


## Physics-object control messages shared by versus and co-op. MatchSync relays
## client messages to every peer, so each peer applies the event from any
## sender except its own echo.
func _on_mp_physics_data(sender: int, kind: String, data: Dictionary) -> void:
	if sender == my_peer_id:
		return
	match kind:
		"cover_removed":
			var key := str(data.get("key", ""))
			if key != "":
				_coop_covers_removed[key] = true
				_apply_remote_cover_removed(key)
		"prop_removed":
			var pkey := str(data.get("key", ""))
			if pkey != "":
				var reason := str(data.get("reason", "broken"))
				_coop_props_removed[pkey] = reason
				_apply_remote_prop_removed(pkey, reason)
		"prop_push":
			# Host applies a client's push; clients apply the host's relay (or
			# another client's push relayed by the host). The origin peer ignores
			# its own echo at the top of this function, so each shove applies once.
			_apply_remote_prop_push(data)
		"shop_pickup_taken":
			var pos_v: Variant = data.get("pos", null)
			if pos_v is Vector3:
				_coop_apply_shop_pickup_at(pos_v as Vector3)


## Compact physics-object state used by versus modes (co-op carries the same
## fields in its full coop_state snapshot).
func _mp_physics_state() -> Dictionary:
	return {
		"props": _coop_props_snapshot(),
		"props_removed": _coop_props_removed.duplicate(),
		"covers_damaged": _coop_covers_damaged_snapshot(),
		"covers_removed": _coop_covers_removed.keys(),
		"shop_pickups_taken": _coop_shop_pickups_taken.values(),
	}


func _mp_broadcast_physics_state() -> void:
	if not is_multiplayer or match_sync == null or my_peer_id != 1:
		return
	match_sync.broadcast_data("physics_state", _mp_physics_state())


func _coop_props_snapshot() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for node: Node in get_tree().get_nodes_in_group(PhysicsProp.GROUP):
		var prop := node as PhysicsProp
		if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree() or prop.is_queued_for_deletion() or not prop.is_alive():
			continue
		var key := _physics_key(prop)
		if key == "" or _coop_props_removed.has(key):
			continue
		var q := prop.global_transform.basis.get_rotation_quaternion()
		if q.length_squared() < 0.01:
			q = Quaternion.IDENTITY
		else:
			q = q.normalized()
		out.append({"key": key, "pos": prop.global_position, "rot": q, "vel": prop.linear_velocity, "hp": prop.hp})
	return out


func _coop_covers_damaged_snapshot() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover == null or not is_instance_valid(cover) or not cover.is_inside_tree() or cover.is_queued_for_deletion() or not cover.is_alive() or not cover.is_destructible():
			continue
		var key := _physics_key(cover)
		if key == "" or _coop_covers_removed.has(key):
			continue
		if cover.hp < cover.max_hp:
			out.append({"key": key, "hp": cover.hp})
	return out


## Client: apply the host's prop/cover/pickup snapshot.
func _apply_coop_physics(data: Dictionary) -> void:
	var raw_taken: Variant = data.get("shop_pickups_taken", null)
	if raw_taken is Array:
		for pv: Variant in raw_taken as Array:
			if pv is Vector3:
				_coop_apply_shop_pickup_at(pv as Vector3)
	var raw_removed: Variant = data.get("props_removed", null)
	if raw_removed is Dictionary:
		for key_v: Variant in (raw_removed as Dictionary).keys():
			var key := str(key_v)
			var reason := str((raw_removed as Dictionary)[key_v])
			_coop_props_removed[key] = reason
			_apply_remote_prop_removed(key, reason)
	elif raw_removed is Array:
		for key_v2: Variant in raw_removed as Array:
			var key2 := str(key_v2)
			_coop_props_removed[key2] = "broken"
			_apply_remote_prop_removed(key2, "broken")
	var raw_props: Variant = data.get("props", null)
	if raw_props is Array:
		for entry_v: Variant in raw_props as Array:
			if not (entry_v is Dictionary):
				continue
			var entry := entry_v as Dictionary
			var pkey := str(entry.get("key", ""))
			if pkey == "" or _coop_props_removed.has(pkey):
				continue
			# A client shove is simulated locally first; keep that predicted
			# transform until the push is flushed and the host has had time to
			# include it in its snapshot (avoids rubber-banding under latency).
			if _pending_prop_push.has(pkey) or Time.get_ticks_msec() - int(_prop_push_last_msec.get(pkey, -100000)) < 400:
				continue
			var prop := _find_prop_by_key(pkey)
			if prop == null:
				continue
			var pos_v: Variant = entry.get("pos", prop.global_position)
			var rot_v: Variant = entry.get("rot", Quaternion.IDENTITY)
			var vel_v: Variant = entry.get("vel", Vector3.ZERO)
			if not (pos_v is Vector3) or not (rot_v is Quaternion) or not (vel_v is Vector3):
				continue
			prop.apply_remote_state(pos_v as Vector3, rot_v as Quaternion, vel_v as Vector3, int(entry.get("hp", prop.hp)))
	var raw_damaged: Variant = data.get("covers_damaged", null)
	if raw_damaged is Array:
		for dmg_v: Variant in raw_damaged as Array:
			if not (dmg_v is Dictionary):
				continue
			var dmg := dmg_v as Dictionary
			var dkey := str(dmg.get("key", ""))
			if dkey != "" and not _coop_covers_removed.has(dkey):
				_apply_remote_cover_damaged(dkey, int(dmg.get("hp", 1)))
	var raw_covers_removed: Variant = data.get("covers_removed", null)
	if raw_covers_removed is Array:
		for ckv: Variant in raw_covers_removed as Array:
			var ckey := str(ckv)
			_coop_covers_removed[ckey] = true
			_apply_remote_cover_removed(ckey)
	elif raw_covers_removed is Dictionary:
		for ckv2: Variant in (raw_covers_removed as Dictionary).keys():
			var ckey2 := str(ckv2)
			_coop_covers_removed[ckey2] = true
			_apply_remote_cover_removed(ckey2)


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
	hud.set_hearts(hearts_left, player.max_hearts)
	camera.add_shake(0.8)
	audio.play("hit")
	if is_multiplayer or is_coop:
		if hearts_left <= 0:
			_mark_minimap_death()
			_on_local_down()
		return
	if is_dungeon:
		if hearts_left <= 0:
			_mark_minimap_death()
			_trigger_game_over()
		return
	if hearts_left <= 0:
		_trigger_game_over()


func _on_enemy_defeated(enemy: Enemy, pos: Vector3) -> void:
	if is_coop:
		if state == GameState.PLAYING and not match_over:
			_on_coop_rival_defeated(enemy, pos)
		return
	if is_multiplayer or state != GameState.PLAYING:
		return
	kos += 1
	if is_dungeon:
		score = _dungeon_score()
		hud.set_score(score, kos, 0.0, _dungeon_info())
	elif is_tutorial:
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


func _on_cover_destroyed(cover: Cover, pos: Vector3) -> void:
	audio.play("crash", 0.9)
	# Only clear the badge if this was the cover protecting the player; Player's
	# cover_changed signal finishes the sync if protection is lost this frame.
	hud.set_cover(player.is_protected() and state == GameState.PLAYING)
	_spawn_puff(pos + Vector3(0.0, 0.55, 0.0))
	if is_multiplayer and cover != null and is_instance_valid(cover):
		_mp_cover_removed_event(cover, pos)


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


# -- Infinite Dungeon ----------------------------------------------------------

## Start (or restart) a solo Infinite Dungeon run on the generated Santa Hunt
## neighborhood. One life: the kid never respawns; zero hearts ends the run,
## the score goes to the local leaderboard and the result screen shows it.
func _setup_dungeon() -> void:
	if is_multiplayer:
		return
	hud.set_mode(false, _match_map_label(), 1, "INFINITE DUNGEON")
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_wave(1)
	hud.set_score(0, 0, 0.0, _dungeon_info())
	hud.set_leaderboard_visible(false)
	hud.set_minimap_visible(true)
	# The whole neighborhood is the arena: open every gate so the kid can roam.
	if neighborhood != null and is_instance_valid(neighborhood):
		for gate: Gate in neighborhood.gates():
			if gate != null and is_instance_valid(gate) and not gate.is_open:
				gate.open(false)
	_hunt_global_wave = 0
	wave = 1
	_dungeon_wave_spawned = 0
	_dungeon_break = 0.8
	_dungeon_wave_active = false
	_dungeon_started = false
	_dungeon_leaderboard_rank = -1
	_dungeon_visited.clear()
	_dungeon_wave_district = ""
	_dungeon_triggered_count = 0
	_dungeon_loops = 0
	_dungeon_refresh_timer = DUNGEON_REFRESH_INTERVAL
	_dungeon_save_house = -1
	_wire_traffic_audio()
	_update_minimap()
	audio.play("dungeon_start")
	hud.show_toast("INFINITE DUNGEON  •  ONE LIFE  •  SURVIVE FOR THE HIGH SCORE", 3.0)


func _dungeon_info() -> String:
	return "WAVE %d  •  %d s  •  KO %d" % [wave, int(run_time), kos]


func _dungeon_score() -> int:
	return kos * 100 + int(run_time) * 2 + maxi(0, wave - 1) * 25


func _dungeon_wave_size() -> int:
	return mini(ARENA_ENEMY_CAP, 2 + wave)


## One frame of Infinite Dungeon. One wave set lives in each fenced
## neighborhood (district a0..a5): entering a neighborhood the kid has not
## visited yet (or one that was refreshed while far behind) spawns its rivals
## inside its fence, and rivals never leave that neighborhood. Streets and the
## mall lot hold no waves. Clearing every living rival opens the upgrade pick.
func _update_dungeon(delta: float) -> void:
	if match_over or get_tree().paused or upgrade_overlay.is_open():
		return
	if not player.active:
		return
	run_time += delta
	_update_dungeon_loop()
	_dungeon_refresh_timer -= delta
	if _dungeon_refresh_timer <= 0.0:
		_dungeon_refresh_timer = DUNGEON_REFRESH_INTERVAL
		if neighborhood != null and is_instance_valid(neighborhood):
			var refreshed_cells := neighborhood.refresh_far_cells(player.global_position, DUNGEON_REFRESH_DISTANCE)
			if not refreshed_cells.is_empty():
				_wire_refreshed_placements()
				_on_dungeon_cells_refreshed(refreshed_cells)
			_refresh_far_dungeon_districts()
	score = _dungeon_score()
	_update_money_pickups()
	_cleanup_actors()
	if _upgrade_pick_pending:
		hud.set_score(score, kos, 0.0, _dungeon_info())
		return
	if _dungeon_break > 0.0:
		_dungeon_break = maxf(0.0, _dungeon_break - delta)
		hud.set_score(score, kos, 0.0, _dungeon_info())
		if _dungeon_break <= 0.0 and not _dungeon_started:
			_dungeon_started = true
			_check_dungeon_district_entry()
		return
	_check_dungeon_district_entry()
	_cleanup_actors()
	var living := 0
	for enemy: Enemy in enemies:
		if is_instance_valid(enemy) and not enemy.is_knocked_out():
			living += 1
	if _dungeon_wave_active and living == 0:
		_dungeon_wave_active = false
		var cleared_district := _dungeon_wave_district
		_dungeon_wave_district = ""
		if cleared_district != "":
			_mark_dungeon_district_cleared(cleared_district)
		_offer_wave_upgrade()
		return
	hud.set_score(score, kos, 0.0, _dungeon_info())


## Fenced neighborhood (district a0..a5) that contains `pos`, or "" in a
## street, the mall lot or the mall building.
func _dungeon_district_at(pos: Vector3) -> String:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return ""
	var id := neighborhood.district_of(pos)
	if id == "" or id == "mall" or not Neighborhood.HUNT_DISTRICTS.has(id):
		return ""
	return id


## Entering a fenced neighborhood that was never visited (or one that was
## refreshed since the kid left it) spawns that neighborhood's wave set.
func _check_dungeon_district_entry() -> void:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	var district := _dungeon_district_at(player.global_position)
	if district == "":
		return
	if _dungeon_visited.has(district):
		return
	_trigger_dungeon_district(district)


## Spawn the rival wave set that lives in one fenced neighborhood. Every rival
## gets the neighborhood's home bounds and only aggros while the kid is inside
## it. Only one neighborhood wave stands at a time: rivals from an earlier
## wave leave before the new neighborhood's wave spawns.
func _trigger_dungeon_district(district_id: String) -> void:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	if match_over or get_tree().paused or _upgrade_pick_pending:
		return
	if not Neighborhood.HUNT_DISTRICTS.has(district_id) or not neighborhood.has_district(district_id):
		return
	for enemy: Enemy in enemies:
		if is_instance_valid(enemy) and not enemy.is_knocked_out():
			enemy.despawn()
	_cleanup_actors()
	_dungeon_visited[district_id] = true
	_dungeon_wave_district = district_id
	_dungeon_triggered_count += 1
	if _dungeon_triggered_count > 1:
		wave += 1
	_hunt_global_wave = wave
	_dungeon_wave_spawned = 0
	var rect := _dungeon_district_rect(district_id)
	var spawned := 0
	for i in _dungeon_wave_size():
		if _spawn_dungeon_enemy_in_district(district_id, rect, i):
			spawned += 1
	_dungeon_wave_spawned = spawned
	_dungeon_wave_active = spawned > 0
	if spawned <= 0:
		_dungeon_wave_district = ""
		_mark_dungeon_district_cleared(district_id)
		return
	hud.set_wave(wave)
	hud.set_score(score, kos, 0.0, _dungeon_info())
	hud.show_wave_banner(wave)
	audio.play("wave", 1.0)


## Safe home rectangle (world XZ) of one fenced neighborhood, inset from its
## walls.
func _dungeon_district_rect(district_id: String) -> Rect2:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return Rect2()
	var bounds := neighborhood.district_bounds(district_id)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Rect2()
	return bounds.grow(-0.8)


## One rival of a neighborhood wave, spawned inside that neighborhood and tied
## to its home bounds.
func _spawn_dungeon_enemy_in_district(district_id: String, rect: Rect2, index: int) -> bool:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return false
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	var spot_v: Variant = _dungeon_spot_in_district(district_id, index)
	if spot_v != null:
		return _spawn_dungeon_enemy_at(spot_v as Vector3, rect, district_id)
	return false


func _spawn_dungeon_enemy_at(spot: Vector3, rect: Rect2, district_id: String) -> bool:
	var anchor := Vector3(spot.x, 0.0, spot.z)
	_coop_spawn_enemy(wave, anchor, "")
	var spawned: Enemy = enemies[enemies.size() - 1] if not enemies.is_empty() else null
	if spawned == null or not is_instance_valid(spawned):
		return false
	spawned.floor_y = 0.0
	spawned.lane_bounds = false
	spawned.throw_interval_scale = 1.35
	spawned.set_cell_bounds(rect, district_id)
	return true


## Refresh far behind: a fenced neighborhood becomes unvisited again so
## walking back into it spawns a fresh wave there. Its old rivals leave.
func _refresh_dungeon_district(district_id: String) -> void:
	if district_id == "" or not Neighborhood.HUNT_DISTRICTS.has(district_id):
		return
	if player != null and _dungeon_district_at(player.global_position) == district_id:
		return
	_dungeon_visited.erase(district_id)
	if neighborhood != null and is_instance_valid(neighborhood):
		for c: Vector2i in neighborhood.district_cells(district_id):
			_minimap_completed.erase(c)
	if _dungeon_wave_district == district_id:
		for enemy: Enemy in enemies:
			if is_instance_valid(enemy) and not enemy.is_knocked_out() and enemy.has_cell_bounds():
				enemy.despawn()
		_cleanup_actors()
		_dungeon_wave_district = ""
		_dungeon_wave_active = false


## True when the kid stands farther than the refresh distance from the
## nearest fence of a fenced neighborhood (or the id is not a real district).
func _dungeon_district_out_of_range(district_id: String) -> bool:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return false
	if not Neighborhood.HUNT_DISTRICTS.has(district_id):
		return true
	var rect := neighborhood.district_bounds(district_id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return true
	var kid := Vector2(player.global_position.x, player.global_position.z)
	var nearest := Vector2(clampf(kid.x, rect.position.x, rect.end.x), clampf(kid.y, rect.position.y, rect.end.y))
	return kid.distance_to(nearest) > DUNGEON_REFRESH_DISTANCE


## Unvisit every fenced neighborhood the kid left more than the refresh
## distance behind. Runs on the same timer as the cover refresh.
func _refresh_far_dungeon_districts() -> void:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	if _dungeon_visited.is_empty():
		return
	var current := _dungeon_district_at(player.global_position)
	var visited_ids: Array = _dungeon_visited.keys()
	for id_v: Variant in visited_ids:
		var id := str(id_v)
		if id == current:
			continue
		if not Neighborhood.HUNT_DISTRICTS.has(id):
			_dungeon_visited.erase(id)
			continue
		if _dungeon_district_out_of_range(id):
			_refresh_dungeon_district(id)


## Cleared fenced neighborhood: mark all of its cells green on the mini-map
## and drop any red death marks in it.
func _mark_dungeon_district_cleared(district_id: String) -> void:
	if neighborhood == null or not is_instance_valid(neighborhood) or district_id == "":
		return
	for c: Vector2i in neighborhood.district_cells(district_id):
		_minimap_completed[c] = true
		_minimap_danger.erase(c)


## Refreshed grid cells: map each one to its fenced neighborhood and re-arm
## any neighborhood that the kid left more than the refresh distance behind,
## so a far cover refresh never drops a nearby gang.
func _on_dungeon_cells_refreshed(cells: Array[Vector2i]) -> void:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	var current_district := _dungeon_district_at(player.global_position)
	for c: Vector2i in cells:
		var district := neighborhood.hunt_district_at_cell(c)
		if district == "" or district == current_district:
			continue
		if _dungeon_district_out_of_range(district):
			_refresh_dungeon_district(district)


## Free ground spot in one fenced neighborhood for a dungeon rival, or null.
## Uses the neighborhood cover slots first, then rings around its plaza and
## finally free ground anywhere inside the fence.
func _dungeon_spot_in_district(district_id: String, index: int) -> Variant:
	if neighborhood == null or player == null:
		return null
	var rect := _dungeon_district_rect(district_id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return null
	var kid := player.global_position
	var slots := neighborhood.wave_slots(district_id)
	var slot_count := slots.size()
	for k in slot_count:
		var p := slots[(index + k) % slot_count]
		if not rect.has_point(Vector2(p.x, p.z)):
			continue
		if Vector2(p.x - kid.x, p.z - kid.z).length() < 5.0:
			continue
		if _enemy_spot_free(p):
			return p
	var center := neighborhood.district_center(district_id)
	var seed_angle := float(district_id.hash() % 97) * 0.37
	for attempt in 24:
		var angle := float(index) * 1.9 + float(attempt) * 0.61 + seed_angle
		var radius := 3.1 + 0.5 * float(index % 5) + 0.55 * float(attempt % 4)
		var pos := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		if not rect.has_point(Vector2(pos.x, pos.z)):
			continue
		if Vector2(pos.x - kid.x, pos.z - kid.z).length() < 5.0:
			continue
		if _enemy_spot_free(pos):
			return pos
	for attempt2 in 24:
		var pos2 := Vector3(_rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0), 0.0, _rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0))
		if Vector2(pos2.x - kid.x, pos2.z - kid.z).length() < 4.0:
			continue
		if _enemy_spot_free(pos2):
			return pos2
	return null


# -- Infinite Dungeon: endless loop, cell refresh and XMB saves ----------------

## A wrapped destination is safe when it lands on a street corridor cell
## outside every room, the mall lot and the mall building.
func _dungeon_loop_dest_ok(dest: Vector3) -> bool:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return false
	var cell := Vector2i(
		clampi(roundi(dest.x / Neighborhood.AREA_VOXEL + Neighborhood.AREA_CENTER), 0, Neighborhood.AREA_GRID - 1),
		clampi(roundi(dest.z / Neighborhood.AREA_VOXEL + Neighborhood.AREA_CENTER), 0, Neighborhood.AREA_GRID - 1))
	if not neighborhood.is_corridor_cell(cell):
		return false
	if neighborhood.district_of(dest) != "":
		return false
	var mall := neighborhood.mall_complex()
	if mall != null and (mall.is_inside_mall(dest) or mall.is_inside_for_view(dest)):
		return false
	return true


## Endless loop: the same 29-cell neighborhood patch tiles every 464 m, so
## passing one grid edge wraps the kid to the opposite edge at the same
## relative position (Starfox 64 battle arena style). The mall lot and the
## mall building keep their interiors; when the wrapped spot falls inside a
## room or the mall building (the mall sticks out past the grid), the kid
## lands on the nearest safe street cell instead.
func _dungeon_loop_delta(pos: Vector3) -> Vector3:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return Vector3.ZERO
	var mall := neighborhood.mall_complex()
	if mall != null and (mall.is_inside_mall(pos) or mall.is_inside_for_view(pos)):
		return Vector3.ZERO
	var delta := Vector3.ZERO
	if pos.x > DUNGEON_LOOP_EDGE:
		delta.x = -DUNGEON_LOOP_PERIOD
	elif pos.x < -DUNGEON_LOOP_EDGE:
		delta.x = DUNGEON_LOOP_PERIOD
	if pos.z > DUNGEON_LOOP_EDGE:
		delta.z = -DUNGEON_LOOP_PERIOD
	elif pos.z < -DUNGEON_LOOP_EDGE:
		delta.z = DUNGEON_LOOP_PERIOD
	if delta == Vector3.ZERO:
		return Vector3.ZERO
	var dest := pos + delta
	if _dungeon_loop_dest_ok(dest):
		return delta
	var dest_flat := Vector2(dest.x, dest.z)
	var best_dist := INF
	var fallback := Vector3.ZERO
	var found := false
	for cell: Vector2i in neighborhood.corridor_cells():
		var ctr := neighborhood.cell_center(cell)
		if neighborhood.district_of(ctr) != "":
			continue
		if mall != null and (mall.is_inside_mall(ctr) or mall.is_inside_for_view(ctr)):
			continue
		var d := dest_flat.distance_squared_to(Vector2(ctr.x, ctr.z))
		if d < best_dist:
			best_dist = d
			fallback = ctr
			found = true
	if not found:
		return Vector3.ZERO
	fallback.y = pos.y
	return fallback - pos


## Wrap one world point across the tiled grid edges (x and z loop at +/-232).
func _wrap_point_in_grid(pos: Vector3) -> Vector3:
	var out := pos
	if out.x > DUNGEON_LOOP_EDGE:
		out.x -= DUNGEON_LOOP_PERIOD
	elif out.x < -DUNGEON_LOOP_EDGE:
		out.x += DUNGEON_LOOP_PERIOD
	if out.z > DUNGEON_LOOP_EDGE:
		out.z -= DUNGEON_LOOP_PERIOD
	elif out.z < -DUNGEON_LOOP_EDGE:
		out.z += DUNGEON_LOOP_PERIOD
	return out


## Loop the patch for the kid on the outer street ring: wrap the kid to the
## opposite edge at the same relative position and wrap thrown snowballs
## across the tiled grid too.
func _update_dungeon_loop() -> void:
	if player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	for ball: Snowball in snowballs:
		if ball != null and is_instance_valid(ball) and ball.active:
			var bp := ball.global_position
			var wb := _wrap_point_in_grid(bp)
			if wb != bp:
				ball.global_position = wb
	var delta := _dungeon_loop_delta(player.global_position)
	if delta == Vector3.ZERO:
		return
	var old_pos := player.global_position
	player.global_position = old_pos + delta
	player.velocity = Vector3.ZERO
	player.current_velocity = Vector3.ZERO
	camera.snap_to(player.global_position)
	_dungeon_loops += 1
	_update_minimap()
	hud.show_toast("THE STREETS LOOP ON  •  LOOP %d" % _dungeon_loops, 1.8)


## Connect covers / physics props rebuilt by Neighborhood.refresh_far_cells().
func _wire_refreshed_placements() -> void:
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and cover.is_inside_tree() and not cover.destroyed.is_connected(_on_cover_destroyed):
			cover.destroyed.connect(_on_cover_destroyed)
		var prop := node as PhysicsProp
		if prop != null and prop.is_inside_tree() and not prop.broken.is_connected(_on_prop_broken):
			prop.broken.connect(_on_prop_broken)
		if prop != null and prop.is_inside_tree() and not prop.taken.is_connected(_on_prop_taken):
			prop.taken.connect(_on_prop_taken)


func _xmb() -> Node:
	return get_node_or_null("/root/XMBSave")


func _xmb_menu_open() -> bool:
	var xmb := _xmb()
	return xmb != null and bool(xmb.call("is_menu_open"))


## Pending XMB load payload state when it is an Infinite Dungeon save (with a
## world seed), else an empty dictionary. Does not consume the pending save.
func _pending_dungeon_load() -> Dictionary:
	var xmb := _xmb()
	if xmb == null or not bool(xmb.call("has_pending_save")):
		return {}
	var payload: Variant = xmb.call("peek_pending_save")
	if not (payload is Dictionary):
		return {}
	var state_v: Variant = (payload as Dictionary).get("state", {})
	if not (state_v is Dictionary):
		return {}
	var st := state_v as Dictionary
	if str(st.get("game_mode", "")) != GameModes.DUNGEON:
		return {}
	if int(st.get("world_seed", 0)) <= 0:
		return {}
	return st.duplicate(true)


func _xmb_setup() -> void:
	var xmb := _xmb()
	if xmb == null:
		return
	xmb.set("default_game_scene_path", SAVE_SCENE_PATH)
	xmb.call("register_save_adapter", self, "capture_save_state", "apply_save_state")


## Endless Dungeon save houses: reaching a save house opens the XMB save
## screen once per visit; leaving the house re-arms the trigger.
func _update_dungeon_save_house() -> void:
	if neighborhood == null or player == null or state != GameState.PLAYING or match_over or downed:
		return
	if _dungeon_save_menu_open or _xmb_menu_open():
		return
	if upgrade_overlay != null and upgrade_overlay.is_open():
		return
	var idx := neighborhood.save_house_at(player.global_position)
	if idx < 0:
		_dungeon_save_house = -1
		return
	if idx == _dungeon_save_house:
		return
	_dungeon_save_house = idx
	_checkpoint_house = idx
	_open_dungeon_save_menu()


func _open_dungeon_save_menu() -> void:
	var xmb := _xmb()
	if xmb == null or bool(xmb.call("is_menu_open")):
		return
	var district := ""
	if neighborhood != null and is_instance_valid(neighborhood):
		var house := neighborhood.save_house(_dungeon_save_house)
		district = neighborhood.district_name(str(house.get("district", "")))
	hud.show_toast("SAVE HOUSE  •  %s" % district.to_upper(), 2.4)
	audio.play("heart", 1.2)
	player.swallow_a_press()
	player.cancel_crouch()
	player.set_active(false)
	get_tree().paused = true
	xmb.set("default_game_scene_path", SAVE_SCENE_PATH)
	_dungeon_save_menu_open = true
	xmb.call("open_save_menu")


func _on_dungeon_save_menu_closed() -> void:
	_dungeon_save_menu_open = false
	get_tree().paused = false
	if is_dungeon and state == GameState.PLAYING and not match_over and not downed and player != null and not (upgrade_overlay != null and upgrade_overlay.is_open()):
		player.set_active(true)


## XMB save adapter: only the solo Infinite Dungeon mode can be saved. Stores
## the world seed and the save house / last position where the kid was saved.
func capture_save_state() -> Dictionary:
	if not is_dungeon or player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return {}
	var house_idx := _dungeon_save_house
	if house_idx < 0:
		house_idx = neighborhood.save_house_at(player.global_position)
	var house: Dictionary = neighborhood.save_house(house_idx)
	return {
		"game_mode": GameModes.DUNGEON,
		"map_id": "street",
		"world_seed": _coop_seed,
		"save_house": house_idx,
		"save_district": str(house.get("district", "")),
		"saved_position": [player.global_position.x, player.global_position.y, player.global_position.z],
		"saved_facing": [player.facing.x, 0.0, player.facing.z],
		"wave": wave,
		"money": _money,
		"cards": player.cards.duplicate(),
		"hearts": player.hearts,
		"kos": kos,
		"run_time": run_time,
		"loops": _dungeon_loops,
		"score": _dungeon_score(),
	}


## XMB save adapter: restore an Infinite Dungeon run from a save payload.
## Only saves made by this mode (game_mode == dungeon with a world seed) apply.
func apply_save_state(payload: Dictionary) -> void:
	if not is_dungeon:
		return
	var state_v: Variant = payload.get("state", {})
	if not (state_v is Dictionary):
		return
	var st := state_v as Dictionary
	if str(st.get("game_mode", "")) != GameModes.DUNGEON or int(st.get("world_seed", 0)) <= 0:
		return
	var saved_seed := int(st.get("world_seed", _coop_seed))
	if saved_seed != _coop_seed or neighborhood == null or not is_instance_valid(neighborhood):
		_coop_seed = saved_seed
		_coop_seed_ready = true
		_setup_neighborhood(_coop_seed)
		_setup_dungeon()
	_restore_dungeon_state(st)
	_place_player_from_state(st)
	hud.show_toast("SAVE LOADED  •  WAVE %d" % wave, 2.4)


func _restore_dungeon_state(st: Dictionary) -> void:
	if player == null or neighborhood == null:
		return
	var raw_cards: Variant = st.get("cards", [])
	player.restore_cards(raw_cards if raw_cards is Array else [])
	player.hearts = clampi(int(st.get("hearts", player.max_hearts)), 1, player.max_hearts)
	_money = maxi(0, int(st.get("money", 0)))
	kos = maxi(0, int(st.get("kos", 0)))
	run_time = maxf(0.0, float(st.get("run_time", 0.0)))
	_dungeon_loops = maxi(0, int(st.get("loops", 0)))
	var saved_wave := clampi(int(st.get("wave", 1)), 1, 9999)
	wave = saved_wave
	_hunt_global_wave = saved_wave
	_dungeon_started = false
	_dungeon_wave_active = false
	_dungeon_wave_spawned = 0
	_dungeon_visited.clear()
	_dungeon_wave_district = ""
	_dungeon_triggered_count = 0
	_dungeon_break = 1.4
	_dungeon_refresh_timer = DUNGEON_REFRESH_INTERVAL
	score = _dungeon_score()
	hud.set_money(_money)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_wave(wave)
	hud.set_score(score, kos, 0.0, _dungeon_info())
	_reset_shop_state()
	_update_minimap()


func _place_player_from_state(st: Dictionary) -> void:
	if player == null or neighborhood == null:
		return
	var house_idx := int(st.get("save_house", -1))
	var pos := Vector3.ZERO
	var have_pos := false
	if house_idx >= 0 and house_idx < neighborhood.save_house_count():
		var house := neighborhood.save_house(house_idx)
		var bed: Variant = house.get("bed", null)
		if bed is Vector3:
			pos = Vector3((bed as Vector3).x, 0.0, (bed as Vector3).z)
			have_pos = true
	if not have_pos:
		var raw_pos: Variant = st.get("saved_position", null)
		if raw_pos is Array and (raw_pos as Array).size() >= 3:
			var arr := raw_pos as Array
			pos = Vector3(float(arr[0]), 0.0, float(arr[2]))
			have_pos = true
	if not have_pos:
		return
	var facing := Vector3(0.0, 0.0, -1.0)
	var raw_f: Variant = st.get("saved_facing", null)
	if raw_f is Array and (raw_f as Array).size() >= 3:
		var f_arr := raw_f as Array
		var f := Vector3(float(f_arr[0]), 0.0, float(f_arr[2]))
		if f.length() > 0.05:
			facing = f.normalized()
	player.set_spawn(pos, facing)
	camera.set_aiming(false, player.facing)
	camera.snap_to(player.global_position)
	_dungeon_save_house = house_idx
	if mp_players.has(my_peer_id):
		(mp_players[my_peer_id] as Dictionary)["pos"] = pos


# -- Dynamic music, traffic honks and mini-map -------------------------------

func _update_music() -> void:
	if music == null or not is_instance_valid(music):
		return
	var want := "explore"
	if is_coop and (_coop_phase == "boss" or (santa != null and is_instance_valid(santa) and santa.active)):
		want = "boss"
	elif is_coop and _coop_phase == "wave" and not _hunt_wave_pending:
		want = "combat"
	elif is_dungeon and _dungeon_wave_active:
		want = "combat"
	elif state == GameState.PLAYING and not get_tree().paused:
		for enemy: Enemy in enemies:
			if is_instance_valid(enemy) and not enemy.is_knocked_out():
				want = "combat"
				break
	if want != _music_state:
		_music_state = want
		music.set_state(want)


func _wire_traffic_audio() -> void:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return
	for car: TrafficCar in neighborhood.traffic_cars():
		if car != null and is_instance_valid(car) and not car.victim_hit.is_connected(_on_traffic_victim_hit):
			car.victim_hit.connect(_on_traffic_victim_hit)
	_wire_shopper_audio()


func _on_traffic_victim_hit(kind: String) -> void:
	if audio != null:
		audio.play("honk", 1.06 if kind == "player" else 0.92)


func _wire_shopper_audio() -> void:
	var mall := _mall_complex()
	if mall != null:
		for shopper: MallShopper in mall.shoppers():
			_wire_one_shopper(shopper)
	if neighborhood != null and is_instance_valid(neighborhood):
		for shopper2: MallShopper in neighborhood.pedestrians():
			_wire_one_shopper(shopper2)


func _wire_one_shopper(shopper: MallShopper) -> void:
	if shopper == null or not is_instance_valid(shopper):
		return
	if not shopper.reacted.is_connected(_on_shopper_reacted):
		shopper.reacted.connect(_on_shopper_reacted)
	if not shopper.pushed_player.is_connected(_on_shopper_pushed):
		shopper.pushed_player.connect(_on_shopper_pushed)
	if not shopper.fled.is_connected(_on_shopper_fled):
		shopper.fled.connect(_on_shopper_fled)


func _on_shopper_reacted(_shopper: MallShopper) -> void:
	if audio != null:
		audio.play("splat", 1.1)
		audio.play("shopper_gasp", 1.0 + _rng.randf_range(-0.08, 0.12))


func _on_shopper_pushed(_shopper: MallShopper) -> void:
	if audio != null:
		audio.play("push", 1.0)
		audio.play("shopper_grunt", 0.95)


func _on_shopper_fled(_shopper: MallShopper) -> void:
	if audio != null:
		audio.play("shopper_scream", 1.05)


## Rebuild the 13 x 13 mini-map state: visited cells are revealed, cleared
## districts are green, and a cell where the kid died with rivals still nearby
## stays red until it is cleared.
func _update_minimap() -> void:
	if hud == null or (not is_coop and not is_dungeon):
		return
	if neighborhood == null or not is_instance_valid(neighborhood) or player == null:
		return
	var cell := neighborhood.cell_of(player.global_position)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(cell.x + dx, cell.y + dz)
			if c.x >= 0 and c.x < Neighborhood.AREA_GRID and c.y >= 0 and c.y < Neighborhood.AREA_GRID:
				_minimap_revealed[c] = true
	var completed: Dictionary = {}
	for id: String in neighborhood.hunt_districts():
		if str(_district_state.get(id, "")) == "cleared":
			for c2: Vector2i in neighborhood.district_cells(id):
				completed[c2] = true
	if str(_district_state.get("mall", "")) == "cleared":
		for c3: Vector2i in neighborhood.district_cells("mall"):
			completed[c3] = true
	for c4_variant: Variant in _minimap_completed.keys():
		completed[c4_variant] = true
	for id2_variant: Variant in _district_state.keys():
		if str(_district_state[id2_variant]) == "cleared":
			for c5: Vector2i in neighborhood.district_cells(str(id2_variant)):
				_minimap_danger.erase(c5)
	for c6_variant: Variant in completed.keys():
		_minimap_danger.erase(c6_variant)
	# A red death cell stays red only while rivals are still near it.
	for c7_variant: Variant in _minimap_danger.keys():
		if not (c7_variant is Vector2i):
			continue
		var danger_cell: Vector2i = c7_variant
		var danger_center := neighborhood.cell_center(danger_cell)
		var rivals_near := false
		for danger_enemy: Enemy in enemies:
			if is_instance_valid(danger_enemy) and not danger_enemy.is_knocked_out():
				if Vector2(danger_enemy.global_position.x - danger_center.x, danger_enemy.global_position.z - danger_center.z).length() <= 32.0:
					rivals_near = true
					break
		if not rivals_near:
			_minimap_danger.erase(danger_cell)
	var labels: Dictionary = {}
	for id3: String in neighborhood.district_ids():
		var cc := neighborhood.cell_of(neighborhood.district_center(id3))
		if _minimap_revealed.has(cc):
			labels[cc] = neighborhood.district_name(id3).to_upper()
	var mall_minimap := _mall_complex()
	if mall_minimap != null and mall_minimap.is_inside_for_view(player.global_position):
		# Inside the mall the mini-map shows the floor plan of the floor the
		# kid is on, in mall-local metres, with the kid's local facing.
		var mall_local := mall_minimap.global_transform.affine_inverse() * player.global_position
		hud.update_mall_minimap(mall_minimap.minimap_data(mall_minimap.floor_at(player.global_position)), Vector2(mall_local.x, mall_local.z), player.global_rotation.y - mall_minimap.global_rotation.y)
	else:
		hud.update_minimap(_minimap_revealed, completed, _minimap_danger, cell, player.rotation.y, labels)
	var district := neighborhood.district_of(player.global_position)
	if district != _minimap_last_district:
		_minimap_last_district = district
		if district != "" and audio != null:
			if district == "mall":
				audio.play("ambient_mall", 0.8)
			audio.play("minimap_ping", 0.95)


func _mark_minimap_death() -> void:
	if not (is_coop or is_dungeon) or player == null or neighborhood == null or not is_instance_valid(neighborhood):
		return
	var nearby := false
	for enemy: Enemy in enemies:
		if is_instance_valid(enemy) and not enemy.is_knocked_out():
			if Vector2(enemy.global_position.x - player.global_position.x, enemy.global_position.z - player.global_position.z).length() <= 32.0:
				nearby = true
				break
	if not nearby:
		return
	var cell := neighborhood.cell_of(player.global_position)
	_minimap_danger[cell] = true
	_minimap_revealed[cell] = true
	_update_minimap()


func _clear_minimap_danger_for(district_id: String) -> void:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return
	for c: Vector2i in neighborhood.district_cells(district_id):
		_minimap_danger.erase(c)


# -- Multiplayer --------------------------------------------------------------

func _setup_multiplayer() -> void:
	if player != null:
		# Online co-op Santa Hunt still uses the generated neighborhood floors;
		# only the arena/street PvP match has no surface provider.
		if is_coop and neighborhood != null and is_instance_valid(neighborhood):
			player.surface_provider = Callable(neighborhood, "surface_height_at")
		else:
			player.surface_provider = Callable()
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
	hud.set_mode(true, _match_map_label(), mp_players.size(), GameModes.short_name(game_mode))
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
		"cards": [],
		"max_hearts": Player.MAX_HEARTS,
		"santa_hits": 0,
		"shield": "",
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
	if is_coop or is_dungeon:
		# Co-op and Infinite Dungeon: players start in district a0's plaza.
		if neighborhood != null:
			var points := neighborhood.player_spawn_points(maxi(1, ids.size()))
			return points[idx % points.size()]
		return Vector3.ZERO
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
	if is_coop:
		if my_peer_id == 1:
			_host_coop_start()
		else:
			hud.show_toast("Find the mall Santa with your team!", 2.6)
		return
	hud.show_toast("Snowball fight!  Select: scoreboard", 3.0)


func _update_multiplayer(delta: float) -> void:
	if match_over:
		return
	if not downed and player.active:
		score = (kos * 100 + _coop_santa_hits * 25) if is_coop else kos * 100

	if downed:
		_respawn_timer = maxf(0.0, _respawn_timer - delta)
		hud.set_down(true, _respawn_timer)
		if _death_overlay != null and is_instance_valid(_death_overlay):
			_death_overlay.set_respawn(_respawn_timer)
		if _respawn_timer <= 0.0:
			_respawn_local_player()

	if not _mp_sync_enabled:
		_mp_ready_timer -= delta
		if _mp_ready_timer <= 0.0:
			_enable_mp_sync()
		hud.set_score(score, kos, 0.0, _mode_info())
		return

	if is_coop:
		_update_coop(delta)
		if match_over:
			return
		_refresh_mp_frame(delta)
		return

	if _round_waiting_cards:
		if my_peer_id == 1:
			_round_pick_timeout -= delta
			if _members_picked(_round_losers) or _round_pick_timeout <= 0.0:
				_host_start_round(_round_number + 1)
		_refresh_mp_frame(delta)
		return

	match game_mode:
		GameModes.KOTH:
			_update_koth(delta)
		GameModes.CTF:
			_update_ctf(delta)
	_refresh_flag_looks()
	# The host decides when a round or the match is over and tells everyone.
	if my_peer_id == 1 and _round_active:
		_evaluate_match_end()
	if match_over:
		return
	_refresh_mp_frame(delta)


func _refresh_mp_frame(delta: float) -> void:
	hud.set_score(score, kos, 0.0, _mode_info())
	_mp_send_timer -= delta
	if _mp_send_timer <= 0.0:
		_mp_send_timer = MP_STATE_INTERVAL
		_send_mp_state()
	if my_peer_id == 1 and not is_coop:
		# Versus modes have no co-op snapshot: send the shared physics state
		# (prop transforms/removals, cover damage, hidden pickups) at 12 Hz.
		_mp_physics_timer -= delta
		if _mp_physics_timer <= 0.0:
			_mp_physics_timer = COOP_SNAP_INTERVAL
			_mp_broadcast_physics_state()
	_mp_scoreboard_timer -= delta
	if scoreboard_visible and _mp_scoreboard_timer <= 0.0:
		_mp_scoreboard_timer = MP_SCOREBOARD_INTERVAL
		hud.set_scoreboard_rows(_build_scoreboard_rows())
	_cleanup_actors()


## Close the HOW YOU DIED replay (if one is open) and drop its modal.
func _close_death_replay() -> void:
	if _death_overlay != null and is_instance_valid(_death_overlay):
		if _death_overlay.finished.is_connected(_on_death_replay_finished):
			_death_overlay.finished.disconnect(_on_death_replay_finished)
		_death_overlay.queue_free()
	_death_overlay = null


func _on_death_replay_finished(skipped: bool, respawn_now: bool) -> void:
	_death_overlay = null
	if respawn_now and downed:
		# 1v1 / two players: skipping the death replay skips the respawn timer.
		_respawn_timer = 0.0
		_respawn_local_player()
		return
	if downed:
		hud.set_down(true, _respawn_timer)
		if skipped:
			hud.show_toast("Replay skipped.  Respawning in %.1fs" % _respawn_timer, 1.4)


func _coop_respawn_pos(peer_id: int) -> Vector3:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return Vector3.ZERO
	var fallback_center := neighborhood.player_spawn_points(1)[0]
	# Save house checkpoint: wake up in the bed of the last save house entered,
	# with all upgrades kept (revive() never touches player.cards).
	if peer_id == my_peer_id and _checkpoint_house >= 0 and _checkpoint_house < neighborhood.save_house_count():
		return neighborhood.bed_spot(_checkpoint_house)
	var center := fallback_center
	if _coop_phase == "boss" or _coop_phase == "boss_intro":
		center = neighborhood.hideout_center()
	elif _active_district != "" and neighborhood.has_district(_active_district):
		center = neighborhood.wave_center(_active_district)
	else:
		center = fallback_center
	var idx := maxi(0, _sorted_peer_ids().find(peer_id))
	var angle := float(idx) * 2.1 + 0.6
	return center + Vector3(cos(angle) * 2.8, 0.0, 4.2 + sin(angle) * 1.6)


func _respawn_local_player() -> void:
	_close_death_replay()
	downed = false
	var hunt_run := is_coop
	var spawn_pos := _coop_respawn_pos(my_peer_id) if hunt_run else _spawn_for_peer(my_peer_id)
	var look := Vector3(0.0, 0.0, -1.0) if hunt_run else _look_for(spawn_pos)
	player.set_spawn(spawn_pos, look)
	player.revive()
	player.set_active(not (_round_waiting_cards or _coop_waiting_picks or upgrade_overlay.is_open()))
	camera.snap_to(player.global_position)
	hud.set_down(false)
	hud.set_hearts(player.hearts, player.max_hearts)
	if hunt_run and _checkpoint_house >= 0:
		hud.show_toast("You wake up in the save house bed!  Upgrades kept.", 2.2)
	else:
		hud.show_toast("Back in the fight!", 1.6)
	audio.play("respawn")
	_send_mp_state()


## Entering a save house (smoking chimney + warm door light) sets the run's
## respawn checkpoint. Nothing else changes: upgrades stay on the kid.
func _update_save_checkpoint() -> void:
	if neighborhood == null or player == null or downed:
		return
	var idx := neighborhood.save_house_at(player.global_position)
	if idx < 0 or idx == _checkpoint_house:
		return
	_checkpoint_house = idx
	var house: Dictionary = neighborhood.save_house(idx)
	var district := neighborhood.district_name(str(house.get("district", "")))
	hud.show_toast("CHECKPOINT  •  SAVE HOUSE IN %s" % district.to_upper(), 2.8)
	audio.play("heart", 1.2)
	if is_multiplayer and match_sync != null:
		# Co-op: tell the host this peer has a bed to wake up in.
		match_sync.broadcast_data("coop_bed", {"index": idx})


func _on_coop_bed(sender: int, index: int) -> void:
	var rec: Dictionary = mp_players.get(sender, {})
	if not rec.is_empty():
		rec["bed"] = index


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
			hill_points = minf(float(ROUND_TARGET_KOTH), hill_points + delta)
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
	elif kind == "coop_ko" and is_coop:
		# Host credited a rival kid KO to peer `team`.
		if team == my_peer_id:
			kos += 1
			score = kos * 100 + _coop_santa_hits * 25
			audio.play("ko")
			hud.show_toast("RIVAL KO!  +100", 1.6)
			_send_mp_state()
		elif mp_players.has(team):
			var rec: Dictionary = mp_players[team]
			rec["kos"] = int(rec.get("kos", 0)) + 1
	elif kind == "coop_santa_hit" and is_coop:
		# Host credited a Santa hit to peer `team` (value = damage).
		if mp_players.has(team):
			var rec: Dictionary = mp_players[team]
			rec["santa_hits"] = int(rec.get("santa_hits", 0)) + value
		if team == my_peer_id:
			_coop_santa_hits += value
			score = kos * 100 + _coop_santa_hits * 25
	elif kind == "match_over":
		# The winner's peer sends the final result reliably, so every peer ends
		# the match even if the last state packets were lost (for example a KOTH
		# kid reaching 20 s and stopping state updates at once).
		_on_remote_match_over(team, value)


## Winner of the current match, worked out from the local records.
func _match_winner() -> Dictionary:
	match game_mode:
		GameModes.FFA, GameModes.KOTH:
			# Versus champion: the player with the most round wins.
			var best_id := -1
			var best_wins := -1
			var best_kos := -1
			for id: int in _sorted_peer_ids():
				var rec: Dictionary = mp_players[id]
				var wins := int(_round_wins.get(id, 0))
				var rec_kos := int(rec.get("kos", 0))
				if wins > best_wins or (wins == best_wins and rec_kos > best_kos):
					best_wins = wins
					best_kos = rec_kos
					best_id = id
			return {"team": GameModes.TEAM_NONE, "id": best_id}
		GameModes.TDM, GameModes.CTF:
			var red := int(_team_round_wins.get(TEAM_RED, 0))
			var blue := int(_team_round_wins.get(TEAM_BLUE, 0))
			var winner := TEAM_RED if (red >= blue and (red > 0 or blue == 0)) else TEAM_BLUE
			return {"team": winner, "id": -1}
		GameModes.COOP:
			return {"team": GameModes.TEAM_NONE, "id": _coop_mvp}
	return {"team": GameModes.TEAM_NONE, "id": -1}


## The winner's peer told us the match is over: show the same kind of result
## overlay here (YOU WIN / <NAME> WINS / TEAM WINS with VICTORY or DEFEAT).
func _on_remote_match_over(winner_team: int, winner_id: int) -> void:
	if match_over or not is_multiplayer:
		return
	match game_mode:
		GameModes.FFA, GameModes.KOTH:
			if not mp_players.has(winner_id):
				return
			var wrec: Dictionary = mp_players[winner_id]
			var wname := str(wrec.get("name", "Player")).to_upper()
			var my_wins := int(_round_wins.get(my_peer_id, 0))
			var their_wins := int(_round_wins.get(winner_id, 0))
			if their_wins == 0 and my_wins == 0:
				# Event without a final round packet: the winner has the full set.
				their_wins = ROUNDS_TO_WIN
			var detail := "Best of %d  •  ROUNDS %d — %d" % [ROUNDS_TO_WIN * 2 - 1, their_wins, my_wins]
			if winner_id == my_peer_id:
				_finish_match("YOU WIN!", detail, true, false)
			else:
				_finish_match("%s WINS" % wname, detail, false, false)
		GameModes.TDM:
			if winner_team != TEAM_RED and winner_team != TEAM_BLUE:
				return
			var red := int(_team_round_wins.get(TEAM_RED, 0))
			var blue := int(_team_round_wins.get(TEAM_BLUE, 0))
			if red == 0 and blue == 0:
				if winner_team == TEAM_RED:
					red = ROUNDS_TO_WIN
				else:
					blue = ROUNDS_TO_WIN
			var verdict := "VICTORY" if winner_team == my_team else "DEFEAT"
			_finish_match("%s TEAM WINS!" % GameModes.team_name(winner_team), "%s  •  ROUNDS %d — %d" % [verdict, red, blue], winner_team == my_team, false)
		GameModes.CTF:
			if winner_team != TEAM_RED and winner_team != TEAM_BLUE:
				return
			var red_caps := int(_team_round_wins.get(TEAM_RED, 0))
			var blue_caps := int(_team_round_wins.get(TEAM_BLUE, 0))
			if red_caps == 0 and blue_caps == 0:
				if winner_team == TEAM_RED:
					red_caps = ROUNDS_TO_WIN
				else:
					blue_caps = ROUNDS_TO_WIN
			var verdict := "VICTORY" if winner_team == my_team else "DEFEAT"
			_finish_match("%s TEAM WINS!" % GameModes.team_name(winner_team), "%s  •  ROUNDS %d — %d" % [verdict, red_caps, blue_caps], winner_team == my_team, false)


# -- Match state / results -----------------------------------------------------

func _team_kos(team: int) -> int:
	var total := 0
	for id_variant: Variant in mp_players.keys():
		var id := int(id_variant)
		if _team_of(id) == team:
			var rec: Dictionary = mp_players[id]
			total += int(rec.get("kos", 0))
	return total


func _round_target() -> int:
	match game_mode:
		GameModes.FFA:
			return ROUND_TARGET_FFA
		GameModes.TDM:
			return ROUND_TARGET_TDM
		GameModes.KOTH:
			return ROUND_TARGET_KOTH
		GameModes.CTF:
			return ROUND_TARGET_CTF
	return 1


func _mode_info() -> String:
	if is_coop:
		return _hunt_info()
	match game_mode:
		GameModes.FFA:
			return "ROUND %d  •  FIRST TO %d KOs  •  ROUNDS WON %d/%d" % [_round_number, ROUND_TARGET_FFA, int(_round_wins.get(my_peer_id, 0)), ROUNDS_TO_WIN]
		GameModes.TDM:
			return "ROUND %d  •  TEAM KOs  RED %d — %d BLUE  •  TO %d  •  ROUNDS %d—%d" % [_round_number, _team_kos(TEAM_RED), _team_kos(TEAM_BLUE), ROUND_TARGET_TDM, int(_team_round_wins.get(TEAM_RED, 0)), int(_team_round_wins.get(TEAM_BLUE, 0))]
		GameModes.KOTH:
			var suffix := "  •  ON HILL" if on_hill else ""
			return "ROUND %d  •  HILL %.1f s / %d s%s  •  ROUNDS WON %d/%d" % [_round_number, hill_points, ROUND_TARGET_KOTH, suffix, int(_round_wins.get(my_peer_id, 0)), ROUNDS_TO_WIN]
		GameModes.CTF:
			return "ROUND %d  •  CAPTURES  RED %d — %d BLUE  •  TO %d  •  ROUNDS %d—%d" % [_round_number, int(_team_captures.get(TEAM_RED, 0)), int(_team_captures.get(TEAM_BLUE, 0)), ROUND_TARGET_CTF, int(_team_round_wins.get(TEAM_RED, 0)), int(_team_round_wins.get(TEAM_BLUE, 0))]
	return ""


## HUD line for the gated Santa Hunt run.
func _hunt_info() -> String:
	if _coop_phase == "boss" or _coop_phase == "boss_intro":
		var hp := 0
		var max_hp := 0
		if santa != null and is_instance_valid(santa):
			hp = santa.hp
			max_hp = santa.max_hp
		elif _coop_santa_view != null and is_instance_valid(_coop_santa_view):
			hp = _coop_santa_view.hp
			max_hp = _coop_santa_view.max_hp
		if my_peer_id == 1:
			var cops := _cops_alive_count()
			if cops > 0:
				return "MALL SANTA %d / %d HP  •  COPS %d GUARDING" % [hp, max_hp, cops]
			return "MALL SANTA %d / %d HP  •  GUARD DOWN" % [hp, max_hp]
		return "MALL SANTA %d / %d HP" % [hp, max_hp]
	var dname := "SNOWBALL STREET"
	if neighborhood != null and is_instance_valid(neighborhood) and _active_district != "":
		dname = neighborhood.district_name(_active_district).to_upper()
	if _coop_phase == "pick":
		return "%s  •  KEYS %d  •  CHOOSE AN UPGRADE" % [dname, _keys]
	if _coop_district_wave_total > 1:
		return "%s  •  KEYS %d  •  WAVE %d  •  PLOT %d/%d" % [dname, _keys, wave, _coop_district_wave, _coop_district_wave_total]
	return "%s  •  KEYS %d  •  WAVE %d  •  CLEAR THE WAVE" % [dname, _keys, wave]


## Host only: check the round win condition for the current versus round.
func _evaluate_match_end() -> void:
	if match_over or not is_multiplayer or is_coop or my_peer_id != 1:
		return
	if not _round_active or _round_waiting_cards:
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
			if best_id >= 0 and best_kos >= ROUND_TARGET_FFA:
				_host_finish_round(GameModes.TEAM_NONE, best_id)
		GameModes.TDM:
			var red := _team_kos(TEAM_RED)
			var blue := _team_kos(TEAM_BLUE)
			if red >= ROUND_TARGET_TDM or blue >= ROUND_TARGET_TDM:
				var winner := TEAM_RED if (red >= ROUND_TARGET_TDM and (blue < ROUND_TARGET_TDM or red >= blue)) else TEAM_BLUE
				_host_finish_round(winner, -1)
		GameModes.KOTH:
			var best_id := -1
			var best_points := 0.0
			for id_variant: Variant in mp_players.keys():
				var id := int(id_variant)
				var rec: Dictionary = mp_players[id]
				if float(rec.get("hill_points", 0.0)) > best_points:
					best_points = float(rec.get("hill_points", 0.0))
					best_id = id
			if best_id >= 0 and best_points >= float(ROUND_TARGET_KOTH) - 0.001:
				_host_finish_round(GameModes.TEAM_NONE, best_id)
		GameModes.CTF:
			var red_caps := int(_team_captures.get(TEAM_RED, 0))
			var blue_caps := int(_team_captures.get(TEAM_BLUE, 0))
			if red_caps >= ROUND_TARGET_CTF or blue_caps >= ROUND_TARGET_CTF:
				var winner := TEAM_RED if (red_caps >= ROUND_TARGET_CTF and (blue_caps < ROUND_TARGET_CTF or red_caps >= blue_caps)) else TEAM_BLUE
				_host_finish_round(winner, -1)


# -- Versus rounds -------------------------------------------------------------

## Host: a round was won. Record it, either end the match (two round wins) or
## send everyone to the modifier-card step (losers pick, winners wait).
func _host_finish_round(winner_team: int, winner_id: int) -> void:
	if not _round_active or match_over:
		return
	_round_active = false
	var won_match := false
	if is_team_mode:
		_team_round_wins[winner_team] = int(_team_round_wins.get(winner_team, 0)) + 1
		won_match = int(_team_round_wins[winner_team]) >= ROUNDS_TO_WIN
	else:
		_round_wins[winner_id] = int(_round_wins.get(winner_id, 0)) + 1
		won_match = int(_round_wins[winner_id]) >= ROUNDS_TO_WIN
	if won_match:
		# Publish the final round-win totals first so every peer agrees on the
		# champion before the match_over event starts the victory cinematic.
		if match_sync != null:
			match_sync.broadcast_data("round_final", {"round_wins": _round_wins.duplicate(), "team_wins": _team_round_wins.duplicate(), "winner_id": winner_id, "winner_team": winner_team})
		_host_end_versus_match(winner_team, winner_id)
		return
	var losers: Array[int] = []
	for id: int in _sorted_peer_ids():
		var is_loser := (_team_of(id) != winner_team) if is_team_mode else (id != winner_id)
		if is_loser:
			losers.append(id)
	_round_losers = losers
	_round_picks.clear()
	for id: int in losers:
		_round_picks[id] = false
	_round_waiting_cards = true
	_round_pick_timeout = 45.0
	var data := {
		"round": _round_number,
		"winner_id": winner_id,
		"winner_team": winner_team,
		"losers": losers.duplicate(),
		"round_wins": _round_wins.duplicate(),
		"team_wins": _team_round_wins.duplicate(),
	}
	if match_sync != null:
		match_sync.broadcast_data("round_cards", data)
	_apply_round_cards(data)


func _sync_round_wins(data: Dictionary) -> void:
	var rw: Variant = data.get("round_wins", null)
	if rw is Dictionary:
		_round_wins.clear()
		for key: Variant in (rw as Dictionary).keys():
			_round_wins[int(key)] = int((rw as Dictionary)[key])
	var tw: Variant = data.get("team_wins", null)
	if tw is Dictionary:
		_team_round_wins[TEAM_RED] = int((tw as Dictionary).get(TEAM_RED, 0))
		_team_round_wins[TEAM_BLUE] = int((tw as Dictionary).get(TEAM_BLUE, 0))


## Every peer: a round ended. Losers get the modifier-card picker, winners see
## the waiting panel (no card for the winner this round).
func _apply_round_cards(data: Dictionary) -> void:
	_round_active = false
	_round_waiting_cards = true
	_round_number = int(data.get("round", _round_number))
	_round_losers.clear()
	var raw_losers: Variant = data.get("losers", [])
	if raw_losers is Array:
		for item: Variant in raw_losers as Array:
			_round_losers.append(int(item))
	_round_picks.clear()
	for id: int in _round_losers:
		_round_picks[id] = false
	_sync_round_wins(data)
	_close_death_replay()
	_freeze_local_for_modal()
	if _round_losers.has(my_peer_id):
		var offers := Upgrades.roll_vs_cards(_rng, 3)
		upgrade_overlay.start_pick("ROUND %d LOST" % _round_number, "Pick one modifier card for the next round. Round winners get no card.", offers)
	else:
		upgrade_overlay.start_waiting("ROUND %d WON!" % _round_number, "No card for the winner this round. Waiting for the losers to pick...")


## Loser picked a modifier card. Applied at once; the host waits for every
## loser before starting the next round.
func _versus_on_card_chosen(id: String) -> void:
	if not _round_waiting_cards:
		return
	player.apply_upgrade(id)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
	audio.play("heart", 1.1)
	hud.show_toast("MODIFIER: %s" % Upgrades.card_name(id), 2.0)
	if my_peer_id == 1:
		_round_picks[my_peer_id] = true
	if match_sync != null:
		match_sync.broadcast_data("card_picked", {"round": _round_number, "id": id})
	# The loser stays frozen for the moment the host needs to start the round.


func _members_picked(members: Array[int]) -> bool:
	for id: int in members:
		if not bool(_round_picks.get(id, false)):
			return false
	return true


## Host: start the next versus round and tell everyone.
func _host_start_round(next_round: int) -> void:
	if match_over:
		return
	_round_waiting_cards = false
	_round_number = next_round
	if match_sync != null:
		match_sync.broadcast_data("round_start", {"round": _round_number, "round_wins": _round_wins.duplicate(), "team_wins": _team_round_wins.duplicate()})
	_on_round_start(_round_number)


func _on_round_start(round_number: int) -> void:
	if match_over or is_coop:
		return
	_round_number = round_number
	_round_active = true
	_round_waiting_cards = false
	if upgrade_overlay.is_open():
		upgrade_overlay.close()
	_reset_versus_round()
	_unfreeze_local_after_modal()
	if downed:
		_close_death_replay()
		downed = false
		var spawn_pos := _spawn_for_peer(my_peer_id)
		player.set_spawn(spawn_pos, _look_for(spawn_pos))
		player.revive()
		camera.snap_to(player.global_position)
	hud.set_down(false)
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_score(score, kos, 0.0, _mode_info())
	audio.play("wave", 1.1)
	hud.show_toast("ROUND %d" % _round_number, 1.6)
	_send_mp_state()


func _reset_versus_round() -> void:
	kos = 0
	score = 0
	hill_points = 0.0
	# Every round starts clean: full hearts for everyone and no leftover balls.
	for node: Node in get_tree().get_nodes_in_group("snowball"):
		if node is Snowball:
			(node as Snowball).despawn()
	snowballs.clear()
	player.hearts = player.max_hearts
	carrying = -1
	on_hill = false
	_team_captures = {TEAM_RED: 0, TEAM_BLUE: 0}
	_round_picks.clear()
	for id_variant: Variant in mp_players.keys():
		var rec: Dictionary = mp_players[int(id_variant)]
		rec["kos"] = 0
		rec["score"] = 0
		rec["hill_points"] = 0.0
		rec["carrying"] = -1
		rec["on_hill"] = false
	_set_carried_local_rec()
	_refresh_flag_looks()


## Host: a player/team reached the round wins needed. End the whole match.
func _host_end_versus_match(winner_team: int, winner_id: int) -> void:
	if match_over:
		return
	var title := ""
	var detail := ""
	var win := false
	if is_team_mode:
		var wname := GameModes.team_name(winner_team)
		win = winner_team == my_team
		title = "%s TEAM WINS!" % wname
		var verdict := "VICTORY" if win else "DEFEAT"
		detail = "%s  •  ROUNDS %d — %d" % [verdict, int(_team_round_wins.get(TEAM_RED, 0)), int(_team_round_wins.get(TEAM_BLUE, 0))]
	else:
		var wrec: Dictionary = mp_players.get(winner_id, {})
		var wname := str(wrec.get("name", "Player")).to_upper()
		win = winner_id == my_peer_id
		title = ("YOU WIN!" if win else "%s WINS" % wname)
		var runner := 0
		for id: int in _sorted_peer_ids():
			if id != winner_id:
				runner = maxi(runner, int(_round_wins.get(id, 0)))
		detail = "Best of %d  •  ROUNDS %d — %d" % [ROUNDS_TO_WIN * 2 - 1, int(_round_wins.get(winner_id, 0)), runner]
	_finish_match(title, detail, win)


## Multiplayer and solo player freeze helpers while a modal picker is open.
func _freeze_local_for_modal() -> void:
	if not is_multiplayer:
		# Solo Santa Hunt card picker: freeze the run and pause the tree (like
		# the solo wave upgrade picker).
		if is_coop and state == GameState.PLAYING and not match_over and player != null:
			if player.active:
				player.set_active(false)
			get_tree().paused = true
		return
	if downed or state != GameState.PLAYING or match_over or player == null:
		return
	if player.active:
		player.set_active(false)
		on_hill = false
		carrying = -1
		_set_carried_local_rec()
		_refresh_flag_looks()
		_send_mp_state()


func _unfreeze_local_after_modal() -> void:
	if not is_multiplayer:
		if is_coop and state == GameState.PLAYING and not match_over and player != null and not downed:
			get_tree().paused = false
			if not player.active and not upgrade_overlay.is_open() and not (shop_overlay != null and shop_overlay.is_open()):
				player.set_active(true)
		return
	if downed or state != GameState.PLAYING or match_over or player == null:
		return
	if not player.active and not (shop_overlay != null and shop_overlay.is_open()):
		player.set_active(true)
		_send_mp_state()


# -- Solo Santa Hunt (co-op run alone) and Story Mode --------------------------

## Solo Santa Hunt: one record for the local kid (peer 1), seeded by the local
## run seed. Spawns at the neighborhood entrance with the first palette.
func _setup_solo_coop_record() -> void:
	mp_players.clear()
	var local_label := Game.username if _session() != null else "Player"
	var rec := _new_mp_record(local_label, null)
	mp_players[my_peer_id] = rec
	var spawn_pos := _spawn_for_peer(my_peer_id)
	var color_i := _color_index_of(my_peer_id)
	rec["team"] = GameModes.TEAM_NONE
	rec["color"] = color_i
	rec["pos"] = spawn_pos
	my_team = GameModes.TEAM_NONE
	player.apply_player_color(color_i)
	player.lane_bounds = false
	player.set_spawn(spawn_pos, Vector3(0.0, 0.0, -1.0))
	camera.set_aiming(false, player.facing)
	camera.snap_to(player.global_position)


## Start solo Santa Hunt: the merged Santa Hunt + Story Mode run. The host
## functions run locally because match_sync is null; there is no seed broadcast
## when playing alone. Runs the full story on the generated neighborhood.
func _setup_solo_coop() -> void:
	if is_multiplayer:
		return
	hud.set_mode(false, _match_map_label(), 1, "SANTA HUNT")
	hud.set_hearts(player.hearts, player.max_hearts)
	hud.set_score(0, 0, 0.0, _mode_info())
	_begin_story()


## Solo Santa Hunt frame: respawn timer while downed (A / Enter skips it), the
## story beats, then the shared co-op wave / card-pick / boss flow.
func _update_solo_coop(delta: float) -> void:
	if _a_swallowed_until_release and not Input.is_action_pressed("button_a"):
		_a_swallowed_until_release = false
	if match_over or get_tree().paused or upgrade_overlay.is_open():
		return
	if downed:
		_respawn_timer = maxf(0.0, _respawn_timer - delta)
		hud.set_down(true, _respawn_timer, true)
		if _death_overlay != null and is_instance_valid(_death_overlay):
			_death_overlay.set_respawn(_respawn_timer)
		if _respawn_timer <= 0.0:
			_respawn_local_player()
			return
		if _solo_respawn_skip_pressed():
			skip_solo_respawn()
		return
	# The win timer must keep running after the ending deactivates the kid.
	if not player.active and not _coop_win_pending:
		return
	# Witness dialogue / hideout confrontation first: a single A press near a
	# witness and a gate must talk, not spend a key and start the next wave.
	if _story != null and is_instance_valid(_story):
		_story.update(delta, not _a_swallowed_until_release)
		if state != GameState.PLAYING or match_over:
			return
		hud.set_score(0, 0, 0.0, _story.objective_text())
	_cleanup_actors()
	score = kos * 100 + _coop_santa_hits * 25
	_update_coop(delta)
	if match_over:
		return
	_cleanup_actors()


## True when a downed solo Santa Hunt kid may skip the respawn countdown.
func _can_skip_solo_respawn() -> bool:
	if is_multiplayer or not is_coop or not downed:
		return false
	if state != GameState.PLAYING or match_over or get_tree().paused or UiModal.any():
		return false
	if _story != null and is_instance_valid(_story) and _story.is_busy():
		return false
	return true


## True while the solo downed player presses a skip button (A or Enter).
func _solo_respawn_skip_pressed() -> bool:
	if not _can_skip_solo_respawn():
		return false
	return Input.is_action_just_pressed("button_a") or Input.is_action_just_pressed("ui_accept")


## Solo Santa Hunt: end the respawn countdown right away and respawn. An A
## press that skips the timer is swallowed until release so it cannot also
## crouch, talk to a witness or use a gate on the first frame back.
func skip_solo_respawn() -> void:
	if not _can_skip_solo_respawn():
		return
	var a_held := Input.is_action_pressed("button_a")
	_respawn_timer = 0.0
	_respawn_local_player()
	if a_held:
		_a_swallowed_until_release = true
		if player != null:
			player.swallow_a_press()


## Roof reveal: hide the roof and chimney of the save house or the mall any
## player is inside, so the player stays visible indoors.
func _update_roof_reveal() -> void:
	if neighborhood == null or not is_instance_valid(neighborhood) or player == null:
		return
	var positions: Array[Vector3] = [player.global_position]
	for node: Node in get_tree().get_nodes_in_group("remote_players"):
		var rp := node as RemotePlayer
		if rp != null and is_instance_valid(rp):
			positions.append(rp.global_position)
	var allow_cutout := true
	if camera != null and is_instance_valid(camera):
		allow_cutout = not camera.is_aiming_view() and camera.get_aim_blend() < 0.05
	neighborhood.update_roofs(positions, allow_cutout)


## Coach Frost, the tutorial character who teaches each step with dialogue
## lines and button icons in a speech bubble.
func _tutorial_spawn_coach(pos: Vector3) -> StoryNpc:
	var coach := StoryNpc.new()
	coach.name = "CoachFrost"
	coach.setup("Coach Frost", 5, "", "", camera)
	coach.position = pos
	_actors_root.add_child(coach)
	return coach


## Solo Santa Hunt story: start (or restart) the full directed story on this
## run's seed. Locks Santa's hideout to the mall, but the run still uses the
## gated neighborhood, rival waves, giant keys, sliding doors and Mall Cops.
func _begin_story() -> void:
	if _story != null and is_instance_valid(_story):
		_story.queue_free()
		_story = null
	if neighborhood != null and is_instance_valid(neighborhood):
		neighborhood.set_hideout("mall")
	_init_hunt_state()
	_coop_host_begin_district("a0")
	_story = StoryDirector.new()
	_story.name = "StoryDirector"
	add_child(_story)
	_story.story_finished.connect(_on_story_finished)
	_story.begin(self, player, hud, camera, _actors_root, neighborhood)


## True when the hideout is ready for the final encounter: the hideout
## district's wave is cleared, and for the mall its sliding doors are open.
func hunt_hideout_ready() -> bool:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return false
	if _hideout_id == "mall":
		if _mall_doors == null or not is_instance_valid(_mall_doors) or not _mall_doors.is_open:
			return false
		var mall_ready := _mall_complex()
		return mall_ready != null and mall_ready.all_cells_cleared()
	return str(_district_state.get(_hideout_id, "")) == "cleared"


## Story Mode: spawn Santa and his Mall Cops frozen while the confrontation
## cinematic plays. StoryDirector activates them when the balloon finishes.
func _story_spawn_boss(district_id: String) -> void:
	_coop_host_begin_boss(district_id, false)


func _story_set_boss_active(active: bool) -> void:
	_coop_set_boss_active(active)


func _on_story_santa_throw(origin: Vector3, target_pos: Vector3, speed: float) -> void:
	if _story != null and is_instance_valid(_story) and _story.has_method("_on_santa_throw"):
		_story.call("_on_santa_throw", origin, target_pos, speed)


func _on_story_santa_defeated(pos: Vector3) -> void:
	if _story != null and is_instance_valid(_story) and _story.has_method("_on_santa_defeated"):
		_story.call("_on_santa_defeated", pos)


func _on_story_finished() -> void:
	if state == GameState.PLAYING and not match_over:
		_trigger_story_complete()


## Story Mode ending: the Mall Santa is beaten and the charity fund is back.
## Same solo result screen as game over / tutorial, so Start plays again.
func _trigger_story_complete() -> void:
	if not _freeze_solo_run():
		return
	audio.play("win")
	hud.show_match_over("CHARITY FUND RECOVERED!", "MALL SANTA DEFEATED  •  THE CHARITY FUND IS BACK FOR THE CHILDREN'S HOSPITAL", 0, true, "Thank you for saving the children's hospital!", false)
	hud.set_result_prompt("PRESS START TO PLAY AGAIN")


func _story_puff(pos: Vector3) -> void:
	_spawn_puff(pos, Color("ffd166"))


func _story_sound(sound_name: String, pitch: float = 1.0) -> void:
	if audio != null:
		audio.play(sound_name, pitch)


## Story Mode: the Mall Santa's heavy lob (2 damage) for the single local kid.
func _spawn_boss_lob(origin: Vector3, target: Vector3, speed: float, damage: int = 2, radius_scale: float = 1.35) -> void:
	if state != GameState.PLAYING:
		return
	var to := target - origin
	var flat := Vector2(to.x, to.z)
	if flat.length() < 0.05:
		return
	var flight := clampf(flat.length() / maxf(speed, 1.0), 0.55, 1.30)
	var target_y := maxf(0.95, target.y + 0.95)
	var vy := (target_y - origin.y + 0.5 * Snowball.GRAVITY * flight * flight) / flight
	var vel := Vector3(flat.x / flight, vy, flat.y / flight)
	_spawn_snowball("enemy", "lob", origin, vel.normalized(), vel.length(), 0, false, {"damage": damage, "radius_scale": radius_scale})
	audio.play("throw", 0.82)


# -- Co-op Santa Hunt ----------------------------------------------------------

func _setup_neighborhood(seed_value: int) -> void:
	if neighborhood != null and is_instance_valid(neighborhood):
		_world_root.remove_child(neighborhood)
		neighborhood.queue_free()
	_coop_props_removed.clear()
	_coop_covers_removed.clear()
	_coop_shop_pickups_taken.clear()
	_pending_prop_push.clear()
	_prop_push_last_msec.clear()
	neighborhood = Neighborhood.new()
	neighborhood.name = "Neighborhood"
	_world_root.add_child(neighborhood)
	neighborhood.build(seed_value)
	_mall_doors = neighborhood.mall_doors_node()
	var mall_setup := neighborhood.mall_complex()
	if mall_setup != null and is_instance_valid(mall_setup):
		mall_setup.shop_pickup_handler = Callable(self, "_try_collect_mall_pickup")
		if mall_setup.has_signal("shop_pickup_taken") and not mall_setup.is_connected("shop_pickup_taken", Callable(self, "_on_shop_pickup_taken")):
			mall_setup.connect("shop_pickup_taken", Callable(self, "_on_shop_pickup_taken"))
	if player != null:
		player.surface_provider = Callable(neighborhood, "surface_height_at")
	if _day_night != null and is_instance_valid(_day_night):
		neighborhood.set_night(_day_night.is_night())
	_wire_traffic_audio()
	if hud != null:
		hud.set_minimap_visible(is_coop or is_dungeon)
		_update_minimap()
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and cover.is_inside_tree() and not cover.destroyed.is_connected(_on_cover_destroyed):
			cover.destroyed.connect(_on_cover_destroyed)
		var prop := node as PhysicsProp
		if prop != null and prop.is_inside_tree() and not prop.broken.is_connected(_on_prop_broken):
			prop.broken.connect(_on_prop_broken)
		if prop != null and prop.is_inside_tree() and not prop.taken.is_connected(_on_prop_taken):
			prop.taken.connect(_on_prop_taken)


## Client: the host's seed arrived. Rebuild the same neighborhood and move
## everyone to the entrance line of the new layout.
func _coop_apply_seed(seed_value: int) -> void:
	if seed_value <= 0:
		return
	if _coop_seed_ready and seed_value == _coop_seed:
		return
	_coop_seed = seed_value
	_coop_seed_ready = true
	_coop_views.clear()
	_setup_neighborhood(seed_value)
	_init_hunt_state()
	_checkpoint_house = -1
	for id: int in _sorted_peer_ids():
		var pos := _spawn_for_peer(id)
		if mp_players.has(id):
			(mp_players[id] as Dictionary)["pos"] = pos
		if id == my_peer_id:
			player.set_spawn(pos, Vector3(0.0, 0.0, -1.0))
			camera.snap_to(player.global_position)
		else:
			var node := (mp_players.get(id, {}) as Dictionary).get("node") as RemotePlayer
			if node != null and is_instance_valid(node):
				node.target_pos = pos
				node.global_position = pos


## Reset the gated run: every district locked, no keys, fresh hideout.
func _init_hunt_state() -> void:
	_keys = 0
	_hunt_global_wave = 0
	_district_state.clear()
	for id: String in Neighborhood.HUNT_DISTRICTS:
		_district_state[id] = "locked"
	_district_state["mall"] = "locked"
	_hideout_id = neighborhood.hideout_district() if neighborhood != null and is_instance_valid(neighborhood) else "mall"
	_active_district = "a0"
	_a_swallowed_until_release = false
	_hideout_revealed = false
	_hunt_wave_pending = false
	_checkpoint_house = -1
	_cops_active = false
	_cops.clear()
	_key_pickups.clear()
	enemies.clear()
	santa = null
	_coop_wave_spawned = 0
	_hunt_wave_pending = false
	_coop_district_wave = 1
	_coop_district_wave_total = 1
	_mall_doors = neighborhood.mall_doors_node() if neighborhood != null and is_instance_valid(neighborhood) else null
	_money = 0
	_money_pickups.clear()
	if hud != null:
		hud.set_money(0)
		if shop_overlay != null and shop_overlay.is_open():
			shop_overlay.close()
	_reset_shop_state()


## Host: begin the run on South Gate and send the seed to every client.
func _host_coop_start() -> void:
	_init_hunt_state()
	if match_sync != null:
		match_sync.broadcast_data("coop_seed", {"seed": _coop_seed})
	_coop_host_begin_district("a0")


## Rivals per district wave: 4 for South Gate, 5/6 deeper in. Accepts a
## district id or a wave number (tests / HUD helpers use both).
func _coop_wave_size(district_id: Variant) -> int:
	var w := 1
	if district_id is int:
		w = int(district_id)
	elif neighborhood != null and is_instance_valid(neighborhood):
		w = neighborhood.district_wave_number(str(district_id))
	if w <= 0:
		w = 1
	return 3 + int((w + 1) / 2)


## Rival count for wave k of a district plot: each extra wave in the same
## plot brings one more rival (capped at 9 so the plaza stays fair).
func _coop_wave_size_for(district_id: Variant, plot_wave: int) -> int:
	return mini(9, _coop_wave_size(district_id) + maxi(0, plot_wave - 1))


## Per-plot twist for the current run seed (same on host and every client).
func _coop_plot_twist(district_id: String) -> String:
	return Neighborhood.plot_twist_for_seed(district_id, _coop_seed)


## Host: start (or restart) a district plot from wave 1. Every plot runs
## several rival waves; clearing the plot drops one giant key per wave.
func _coop_host_begin_district(district_id: String) -> void:
	_coop_district_wave_total = neighborhood.plot_wave_count(district_id) if neighborhood != null and is_instance_valid(neighborhood) else 1
	_coop_host_begin_plot_wave(district_id, 1)


## Host: start one rival wave of the active district plot.
func _coop_host_begin_plot_wave(district_id: String, plot_wave: int) -> void:
	if upgrade_overlay != null and upgrade_overlay.is_open():
		upgrade_overlay.close()
	_unfreeze_local_after_modal()
	_coop_phase = "wave"
	_active_district = district_id
	_district_state[district_id] = "wave"
	_coop_district_wave = clampi(plot_wave, 1, maxi(1, _coop_district_wave_total))
	# One global wave counter for the whole run: clearing wave 3 in one
	# district starts wave 4 in the next, never a lower district number.
	_hunt_global_wave += 1
	wave = _hunt_global_wave
	_coop_wave_spawned = 0
	_hunt_wave_pending = true
	_coop_snap_timer = 0.0
	# Remove any leftover rival kids from the previous wave.
	for i in range(enemies.size() - 1, -1, -1):
		var old_enemy := enemies[i]
		if is_instance_valid(old_enemy):
			old_enemy.despawn()
	enemies.clear()
	_cops.clear()
	hud.set_wave(wave)
	hud.show_wave_banner(wave)
	var dname := neighborhood.district_name(district_id).to_upper() if neighborhood != null and is_instance_valid(neighborhood) else "DISTRICT"
	var twist := _coop_plot_twist(district_id)
	var toast := "SEARCH %s  •  WAVE %d  •  CLEAR ALL FOR %d KEY%s" % [dname, wave, _coop_district_wave_total, "" if _coop_district_wave_total == 1 else "S"]
	var twist_text := Neighborhood.plot_twist_name(twist)
	var mall_plot := _mall_complex()
	if district_id == "mall" and mall_plot != null:
		var cell_name: String = mall_plot.cell_name(clampi(_coop_district_wave - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1)).to_upper()
		toast = "%s  •  WAVE %d  •  CLEAR TO UNLOCK THE NEXT SHOP" % [cell_name, wave]
		if twist_text != "":
			toast += "  •  " + twist_text
	hud.show_toast(toast + "  •  ENTER TO START", 3.0)
	audio.play("wave")
	if match_sync != null:
		match_sync.broadcast_data("coop_next", {"phase": "wave", "wave": wave, "global_wave": _hunt_global_wave, "district": district_id, "keys": _keys, "plot_wave": _coop_district_wave, "plot_waves": _coop_district_wave_total, "twist": twist})
	# Rival spawning is held back until a player actually enters the active
	# district (or the active mall cell). See _spawn_active_wave / _hunt_wave_entry_check.


## True while the current plot wave has not spawned yet because no player has
## entered its district / mall cell.
func hunt_wave_pending() -> bool:
	return _hunt_wave_pending and _coop_phase == "wave"


## Host: spawn every rival of the active wave inside the district / mall cell.
func _spawn_active_wave() -> void:
	if not _coop_phase == "wave":
		return
	var district_id := _active_district
	var twist := _coop_plot_twist(district_id)
	var mall_plot := _mall_complex()
	var slots: Array[Vector3] = neighborhood.wave_slots(district_id) if neighborhood != null and is_instance_valid(neighborhood) else ([] as Array[Vector3])
	if district_id == "mall" and mall_plot != null:
		slots = mall_plot.cell_wave_slots(clampi(_coop_district_wave - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1))
	var count := _coop_wave_size_for(district_id, _coop_district_wave)
	for i in count:
		var pos := Vector3(0.0, 0.0, -8.0)
		if i < slots.size():
			pos = slots[i]
		elif neighborhood != null:
			pos = neighborhood.wave_center(district_id) + Vector3(-8.0 + float(i) * 3.0, 0.0, -6.0)
		_coop_spawn_enemy(wave, pos, twist)
	_coop_wave_spawned = count
	_hunt_wave_pending = false


## Host: true once at least one living player is inside the active district or
## inside the active mall shop cell.
func _hunt_wave_entry_check() -> bool:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return false
	if _active_district == "mall":
		var mall := _mall_complex()
		if mall == null:
			return false
		var cell_index := clampi(_coop_district_wave - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1)
		for node: Node3D in _hunt_player_nodes():
			if mall.is_inside_cell(cell_index, node.global_position):
				return true
		return false
	if not neighborhood.has_district(_active_district):
		return false
	for node2: Node3D in _hunt_player_nodes():
		if neighborhood.district_of(node2.global_position) == _active_district:
			return true
	return false


## Living actor nodes of every player (local kid + remote players in co-op).
func _hunt_player_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_multiplayer:
		if player != null and is_instance_valid(player) and not downed:
			out.append(player)
		return out
	for id: int in _sorted_peer_ids():
		if id == my_peer_id:
			if not downed and player != null and is_instance_valid(player):
				out.append(player)
			continue
		var rec: Dictionary = mp_players.get(id, {})
		if bool(rec.get("downed", false)):
			continue
		var remote := rec.get("node") as Node3D
		if remote != null and is_instance_valid(remote):
			out.append(remote)
	return out


func _coop_spawn_enemy(wave_number: int, pos: Vector3, twist: String = "") -> void:
	var enemy := Enemy.new()
	enemy.name = "CoopRival_%d" % _coop_enemy_next_id
	enemy.coop_id = _coop_enemy_next_id
	_coop_enemy_next_id += 1
	enemy.setup(wave_number + 1, _rng.randi() % 4, player, pos, _rng.randi())
	enemy.lane_bounds = false
	enemy.floor_y = pos.y
	enemy.throw_interval_scale = 1.45
	if twist != "":
		enemy.apply_plot_twist(twist)
	enemy.target_provider = Callable(self, "_coop_nearest_player_node")
	_actors_root.add_child(enemy)
	if is_dungeon:
		# Solo Infinite Dungeon rivals lob at the kid through the arena throw path.
		enemy.throw_requested.connect(_on_enemy_throw)
	else:
		enemy.throw_requested.connect(_on_coop_rival_throw.bind(enemy))
	enemy.defeated.connect(_on_enemy_defeated)
	enemies.append(enemy)


## Host: final boss at the hideout. Santa stands on the hideout stage with his
## Mall Cops around him; while any cop is standing Santa takes half damage.
func _coop_host_begin_boss(district_id: String = "", p_active: bool = true) -> void:
	if district_id == "":
		district_id = _hideout_id
	if upgrade_overlay != null and upgrade_overlay.is_open():
		upgrade_overlay.close()
	# Story confrontation spawns the boss frozen (p_active false) while the
	# cinematic runs; StoryDirector thaw the kid and the actors when it ends.
	if p_active:
		_unfreeze_local_after_modal()
	_coop_phase = "boss"
	_active_district = district_id
	_hunt_global_wave += 1
	wave = _hunt_global_wave
	_coop_snap_timer = 0.0
	for i in range(enemies.size() - 1, -1, -1):
		var old_enemy := enemies[i]
		if is_instance_valid(old_enemy):
			old_enemy.despawn()
	enemies.clear()
	_cops.clear()
	if santa != null and is_instance_valid(santa):
		santa.despawn()
	santa = SantaBoss.new()
	santa.name = "SantaBoss"
	var spot := neighborhood.hideout_center() if neighborhood != null and is_instance_valid(neighborhood) else Neighborhood.SANTA_SPOT
	santa.position = spot
	if district_id == "mall":
		# The boss waits in his top-floor grotto room inside the mall.
		santa.arena_center = spot
		santa.arena_half_x = 11.0
		santa.arena_half_z = 8.0
	else:
		santa.arena_center = spot
		santa.arena_half_x = 9.0
		santa.arena_half_z = 4.0
	if is_story:
		santa.max_hp = StoryDirector.SANTA_HP
	else:
		santa.max_hp = SantaBoss.MAX_HP + 10 * maxi(0, mp_players.size() - 1)
	santa.hp = santa.max_hp
	santa.target = player
	santa.target_provider = Callable(self, "_coop_nearest_player_node")
	santa.guard_provider = Callable(self, "_cops_alive")
	_actors_root.add_child(santa)
	if is_story:
		santa.throw_requested.connect(_on_story_santa_throw)
		santa.defeated.connect(_on_story_santa_defeated)
		if _story != null and is_instance_valid(_story):
			_story.call("bind_santa", santa)
	else:
		santa.throw_requested.connect(_on_coop_santa_throw)
		santa.defeated.connect(_on_santa_defeated)
		santa.hit_landed.connect(_on_santa_hit)
	_spawn_mall_cops(spot, p_active)
	if match_sync != null:
		match_sync.broadcast_data("coop_next", {"phase": "boss", "wave": wave, "global_wave": _hunt_global_wave, "district": district_id, "spot": spot, "max_hp": santa.max_hp})
	hud.set_wave(wave)
	if not is_story:
		var hideout_name := neighborhood.district_name(district_id).to_upper() if neighborhood != null and is_instance_valid(neighborhood) else "HIDEOUT"
		hud.show_toast("%s  •  THE MALL SANTA AND HIS MALL COPS!" % hideout_name, 3.2)
	audio.play("wave", 0.9)
	audio.play("boss_roar", 1.0)
	_coop_set_boss_active(p_active)


func _spawn_mall_cops(spot: Vector3, p_active: bool) -> void:
	var offsets: Array[Vector3] = [Vector3(-3.6, 0.0, 1.8), Vector3(3.6, 0.0, 1.8), Vector3(0.0, 0.0, 3.4)]
	if mp_players.size() > 1:
		offsets.append(Vector3(-2.2, 0.0, 4.2))
	if mp_players.size() > 2:
		offsets.append(Vector3(2.2, 0.0, 4.2))
	for i in offsets.size():
		var cop := MallCop.new()
		cop.name = "MallCop_%d" % (i + 1)
		cop.coop_id = 1000 + _coop_enemy_next_id
		_coop_enemy_next_id += 1
		var cop_anchor := spot + offsets[i]
		cop.setup(6, i % 4, player, cop_anchor, _rng.randi())
		cop.floor_y = spot.y
		cop.lane_bounds = false
		cop.throw_interval_scale = 1.35
		cop.target_provider = Callable(self, "_coop_nearest_player_node")
		cop.guard_center_provider = Callable(self, "_boss_guard_center")
		cop.guard_offset = offsets[i]
		_actors_root.add_child(cop)
		cop.throw_requested.connect(_on_coop_rival_throw.bind(cop))
		cop.defeated.connect(_on_enemy_defeated)
		_cops.append(cop)
		enemies.append(cop)
	_coop_set_boss_active(p_active)


func _coop_set_boss_active(active: bool) -> void:
	_cops_active = active
	if santa != null and is_instance_valid(santa):
		santa.active = active
	for cop: MallCop in _cops:
		if is_instance_valid(cop):
			cop.active = active


func _boss_guard_center() -> Vector3:
	if santa != null and is_instance_valid(santa):
		return santa.global_position
	return Vector3.ZERO


func _cops_alive() -> bool:
	return _cops_alive_count() > 0


func _cops_alive_count() -> int:
	var count := 0
	for cop: MallCop in _cops:
		# is_standing() ignores active=false, so cops waiting through the story
		# confrontation still count as Santa's guards.
		if is_instance_valid(cop) and cop.is_standing():
			count += 1
	return count


## Host: all rival kids of the current plot wave are down. The last wave of a
## plot clears the district and drops one giant key per wave that spawned;
## earlier waves only open the card picker and chain into the next wave.
func _coop_wave_cleared() -> void:
	if _coop_phase != "wave":
		return
	_hunt_wave_pending = false
	var cleared := _active_district
	var plot_wave := _coop_district_wave
	var plot_waves := maxi(1, _coop_district_wave_total)
	var final_wave := plot_wave >= plot_waves
	var keys_dropped := 0
	var mall_cleared_now := _mall_complex()
	if cleared == "mall" and mall_cleared_now != null:
		mall_cleared_now.on_cell_cleared(plot_wave - 1)
	if final_wave:
		_district_state[cleared] = "cleared"
		_clear_minimap_danger_for(cleared)
		if cleared == "mall":
			keys_dropped = 0
		else:
			keys_dropped = plot_waves
			_spawn_key_pickups(cleared, plot_waves)
	_coop_phase = "pick"
	_coop_waiting_picks = true
	_coop_picks_done.clear()
	for id: int in _sorted_peer_ids():
		_coop_picks_done[id] = false
	_coop_pick_timeout = 45.0
	if match_sync != null:
		match_sync.broadcast_data("coop_clear", {"wave": wave, "district": cleared, "plot_wave": plot_wave, "plot_waves": plot_waves, "keys_dropped": keys_dropped, "mall_cleared": mall_cleared_now.cleared_count() if mall_cleared_now != null else 0})
	_coop_open_pick(wave, cleared, plot_wave, plot_waves)


## Drop one comically large key per wave of the cleared plot, fanned out in a
## ring around the plaza so each key can be grabbed on its own.
func _spawn_key_pickups(district_id: String, count: int) -> void:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return
	if district_id == "mall":
		return
	var have := 0
	for existing: KeyPickup in _key_pickups:
		if is_instance_valid(existing) and existing.district_id == district_id and not existing.collected_flag:
			have += 1
	if have >= count:
		return
	var center := neighborhood.wave_center(district_id)
	var total := maxi(1, count)
	var radius := 2.8 if total > 1 else 0.0
	for slot in range(have, total):
		var angle := -PI * 0.5 + TAU * float(slot) / float(total)
		var pos := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var pickup := KeyPickup.new()
		pickup.setup(district_id, pos, slot, total)
		_actors_root.add_child(pickup)
		_key_pickups.append(pickup)


## Second Wind card: heal one heart whenever a wave picker opens.
func _apply_wave_clear_heal() -> void:
	if player == null or not player.has_upgrade("second_wind"):
		return
	if player.heal(1) > 0:
		player.hit_taken.emit(player.hearts)
		hud.set_hearts(player.hearts, player.max_hearts)
		hud.show_toast("SECOND WIND  •  +1 HEART", 1.8)


func _coop_open_pick(cleared_wave: int, district_id: String = "", plot_wave: int = 1, plot_waves: int = 1) -> void:
	if upgrade_overlay.is_open():
		upgrade_overlay.close()
	_close_death_replay()
	_apply_wave_clear_heal()
	_freeze_local_for_modal()
	var offers := Upgrades.roll_wave_upgrades(_rng, player.cards, 3)
	if offers.is_empty():
		# No cards left: pick flow still completes (host advances, client acks).
		_coop_on_card_chosen("")
		return
	var dname := district_id
	if neighborhood != null and is_instance_valid(neighborhood) and district_id != "":
		dname = neighborhood.district_name(district_id)
	else:
		dname = "DISTRICT %d" % cleared_wave
	var title := "%s CLEARED!" % dname.to_upper()
	var sub := "A giant key dropped here. Choose one upgrade before you open the next gate."
	if district_id == "mall":
		var mall_pick := _mall_complex()
		if mall_pick != null:
			title = "%s CLEARED!" % mall_pick.cell_name(clampi(plot_wave - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1)).to_upper()
			sub = "Sliding doors unlocked! Choose one upgrade."
			if plot_wave >= plot_waves:
				sub = "All shops cleared! Choose one upgrade, then head to Santa's Grotto."
	elif plot_waves > 1 and plot_wave < plot_waves:
		title = "%s  •  WAVE %d DOWN!" % [dname.to_upper(), wave]
		sub = "Wave %d of %d in this district. The next wave is coming. Choose one upgrade." % [plot_wave, plot_waves]
	elif plot_waves > 1:
		title = "%s CLEARED!  %d WAVES" % [dname.to_upper(), plot_waves]
		sub = "%d giant keys dropped here. Choose one upgrade before you open the next gate." % plot_waves
	upgrade_overlay.start_pick(title, sub, offers)


func _coop_on_card_chosen(id: String) -> void:
	if not is_coop or not _coop_waiting_picks:
		return
	if id != "":
		player.apply_upgrade(id)
		hud.set_hearts(player.hearts, player.max_hearts)
		hud.set_homing(player.homing_cooldown, player.homing_cooldown_total(), player.homing_cooldown <= 0.0)
		audio.play("heart", 1.1)
		hud.show_toast("UPGRADE: %s" % Upgrades.card_name(id), 2.0)
	if my_peer_id == 1:
		_coop_picks_done[my_peer_id] = true
	elif match_sync != null:
		match_sync.broadcast_data("coop_pick", {"wave": wave, "id": id})
	# The player stays frozen until the host starts the next wave or the boss.
	_send_mp_state()
	if not is_multiplayer and my_peer_id == 1:
		# Solo Santa Hunt: no host/ack round trip, advance right away.
		_coop_host_advance()


func _coop_all_picked() -> bool:
	for id: int in _sorted_peer_ids():
		if not bool(_coop_picks_done.get(id, false)):
			return false
	return true


## Host: everyone picked a card -> next wave of the same plot while waves
## remain; otherwise boss if this district is Santa's hideout, or free
## exploration: grab the keys and choose which gate to open.
func _coop_host_advance() -> void:
	_coop_waiting_picks = false
	_coop_picks_done.clear()
	var d := _active_district
	if _coop_district_wave < maxi(1, _coop_district_wave_total):
		_coop_host_begin_plot_wave(d, _coop_district_wave + 1)
		return
	if d == "mall":
		if _hideout_id == "mall" and not is_story:
			_coop_host_begin_boss("mall")
			return
		_coop_phase = "explore"
		_unfreeze_local_after_modal()
		_coop_broadcast_state()
		if _hideout_id == "mall":
			var mall_top := _mall_complex()
			var top_floor_num := mall_top.floor_count() if mall_top != null else 1
			hud.show_toast("ALL SHOPS CLEARED  •  SANTA'S GROTTO IS OPEN ON FLOOR %d" % top_floor_num, 3.0)
		else:
			hud.show_toast("SNOWBALL MALL EXPLORED  •  FIND SANTA'S HIDEOUT", 2.8)
		return
	if d == _hideout_id and d != "mall":
		_coop_host_begin_boss(d)
		return
	_coop_phase = "explore"
	_unfreeze_local_after_modal()
	_coop_broadcast_state()
	var key_count := maxi(1, _coop_district_wave_total)
	hud.show_toast("GRAB THE %d GIANT KEY%s  •  OPEN THE NEXT GATE" % [key_count, "" if key_count == 1 else "S"], 2.6)


func _update_coop(delta: float) -> void:
	if _coop_win_pending:
		_coop_win_timer -= delta
		if _coop_win_timer <= 0.0:
			_coop_win_pending = false
			_finish_coop_win()
		return
	if my_peer_id == 1:
		_update_hunt_host(delta)
	else:
		_update_hunt_client_local()


## Host frame of the gated run, shared by solo/online Santa Hunt and Story.
func _update_hunt_host(delta: float) -> void:
	if shop_overlay != null and shop_overlay.is_open():
		return
	_update_money_pickups()
	match _coop_phase:
		"pick":
			_coop_pick_timeout -= delta
			if _coop_all_picked() or _coop_pick_timeout <= 0.0:
				_coop_host_advance()
		"wave":
			_coop_snap_timer -= delta
			if _coop_snap_timer <= 0.0:
				_coop_snap_timer = COOP_SNAP_INTERVAL
				_coop_broadcast_state()
			if _active_district == "mall":
				var mall_wave := _mall_complex()
				if mall_wave != null and player != null and player.active and not downed and not UiModal.any() and not player.aiming and Input.is_action_just_pressed("button_a") and not Input.is_action_pressed("button_b") and mall_wave.is_near_shop(player.global_position):
					_open_shop()
			if _hunt_wave_pending:
				if _hunt_wave_entry_check():
					_spawn_active_wave()
			var alive := 0
			for enemy: Enemy in enemies:
				if is_instance_valid(enemy) and not enemy.is_knocked_out():
					alive += 1
			if not _hunt_wave_pending and alive == 0 and _coop_wave_spawned >= _coop_wave_size_for(_active_district, _coop_district_wave):
				_coop_wave_cleared()
		"explore":
			_host_update_explore(delta)
		"boss":
			_coop_snap_timer -= delta
			if _coop_snap_timer <= 0.0:
				_coop_snap_timer = COOP_SNAP_INTERVAL
				_coop_broadcast_state()


## Host frame while exploring: collect a key when any player reaches it and
## open the gate or mall doors the local kid interacts with.
func _host_update_explore(delta: float) -> void:
	_coop_snap_timer -= delta
	if _coop_snap_timer <= 0.0:
		_coop_snap_timer = COOP_SNAP_INTERVAL
		_coop_broadcast_state()
	_update_key_pickups_host()
	if player != null and not downed:
		_update_local_hunt_prompts()
		var story_busy := is_story and _story != null and is_instance_valid(_story) and bool(_story.call("is_busy"))
		if player.active and not player.aiming and not story_busy and not _a_swallowed_until_release and Input.is_action_just_pressed("button_a") and not Input.is_action_pressed("button_b"):
			_host_try_interact_local()
	else:
		_clear_hunt_prompts()


func _update_key_pickups_host() -> void:
	for i in range(_key_pickups.size() - 1, -1, -1):
		var pickup := _key_pickups[i]
		if not is_instance_valid(pickup) or pickup.collected_flag:
			_key_pickups.remove_at(i)
			continue
		var collector := _nearest_key_collector(pickup.global_position)
		if collector <= 0:
			continue
		pickup.collect()
		_key_pickups.remove_at(i)
		_keys += 1
		if collector == my_peer_id:
			hud.show_toast("GIANT KEY!  KEYS x%d" % _keys, 2.2)
			audio.play("heart", 1.25)
		_coop_broadcast_state()


func _nearest_key_collector(pos: Vector3) -> int:
	if not downed and player != null and player.active:
		if Vector2(player.global_position.x - pos.x, player.global_position.z - pos.z).length() <= KeyPickup.PICKUP_RADIUS:
			return my_peer_id
	for id: int in _sorted_peer_ids():
		if id == my_peer_id:
			continue
		var rec: Dictionary = mp_players.get(id, {})
		if bool(rec.get("downed", false)):
			continue
		var rp: Vector3 = rec.get("pos", Vector3.ZERO) as Vector3
		if Vector2(rp.x - pos.x, rp.z - pos.z).length() <= KeyPickup.PICKUP_RADIUS:
			return id
	return 0


## Drive the HUD bottom-strip world prompt from the gate / mall-door prompts
## the hunt code highlights and from the player's liftable-prop prompt. This
## replaces the old floating 2D labels in the 3D world.
func _update_world_prompt() -> void:
	if hud == null:
		return
	var text := ""
	var hidden := state != GameState.PLAYING or match_over
	if pause_menu != null and pause_menu.is_open():
		hidden = true
	if UiModal.any():
		hidden = true
	if not hidden and player != null and is_instance_valid(player):
		if neighborhood != null and is_instance_valid(neighborhood):
			for gate: Gate in neighborhood.gates():
				if gate != null and is_instance_valid(gate) and gate.prompt_shown():
					text = gate.prompt_text()
					break
		if text == "" and _mall_doors != null and is_instance_valid(_mall_doors) and _mall_doors.prompt_shown():
			text = _mall_doors.prompt_text()
		if text == "":
			text = player.lift_prompt_text()
	hud.set_world_prompt(text)


func _clear_hunt_prompts() -> void:
	if neighborhood != null and is_instance_valid(neighborhood):
		for gate: Gate in neighborhood.gates():
			gate.set_prompt_shown(false)
	if _mall_doors != null and is_instance_valid(_mall_doors):
		_mall_doors.set_prompt_shown(false)


## Highlight the nearest closed gate or the mall doors for the local kid.
## Returns {"kind": "gate"/"mall"/"", "node": node}.
func _update_local_hunt_prompts() -> Dictionary:
	var result: Dictionary = {"kind": "", "node": null}
	if neighborhood == null or not is_instance_valid(neighborhood) or player == null:
		return result
	_clear_hunt_prompts()
	var p := player.global_position
	var best_d := 4.4
	var best_gate: Gate = null
	for gate: Gate in neighborhood.gates():
		if gate.is_open:
			continue
		var d := Vector2(gate.position.x - p.x, gate.position.z - p.z).length()
		if d <= best_d:
			best_d = d
			best_gate = gate
	var use_mall := false
	if _mall_doors != null and is_instance_valid(_mall_doors) and not _mall_doors.is_open:
		var dm := Vector2(_mall_doors.global_position.x - p.x, _mall_doors.global_position.z - p.z).length()
		if dm <= 5.2 and (best_gate == null or dm < best_d):
			use_mall = true
	if use_mall:
		_mall_doors.set_prompt_shown(true)
		return {"kind": "mall", "node": _mall_doors}
	if best_gate != null:
		var target_id := _gate_target_for(best_gate, p)
		if neighborhood != null and target_id != "":
			best_gate.set_prompt_target(neighborhood.district_name(target_id))
		best_gate.set_prompt_shown(true)
		return {"kind": "gate", "node": best_gate}
	return result


func _host_try_interact_local() -> bool:
	if player == null:
		return false
	return _try_interact_at(player.global_position, my_peer_id)


## Host validates gate / mall-door use for a player position.
func _try_interact_at(pos: Vector3, peer_id: int) -> bool:
	if neighborhood == null or not is_instance_valid(neighborhood):
		return false
	var mall_shop := _mall_complex()
	if mall_shop != null and mall_shop.is_near_shop(pos):
		if peer_id == my_peer_id:
			_open_shop()
		return true
	var best_gate: Gate = null
	var best_d := 4.4
	for gate: Gate in neighborhood.gates():
		if gate.is_open:
			continue
		var d := Vector2(gate.position.x - pos.x, gate.position.z - pos.z).length()
		if d <= best_d:
			best_d = d
			best_gate = gate
	if _mall_doors != null and is_instance_valid(_mall_doors) and not _mall_doors.is_open:
		var dm := Vector2(_mall_doors.global_position.x - pos.x, _mall_doors.global_position.z - pos.z).length()
		if dm <= 5.2 and (best_gate == null or dm < best_d):
			return _try_open_mall_doors(peer_id)
	if best_gate != null:
		return _try_open_gate(best_gate, peer_id, pos)
	return false


func _try_open_gate(gate: Gate, peer_id: int = 1, from_pos: Variant = null) -> bool:
	if gate == null or gate.is_open:
		return false
	var pos: Vector3 = gate.position
	if from_pos is Vector3:
		pos = from_pos as Vector3
	elif player != null and is_instance_valid(player):
		pos = player.global_position
	var to_id := _gate_target_for(gate, pos)
	# The mall front gate opens without a key: the giant key is spent on the
	# mall's sliding doors (which keeps the mall reachable without a soft lock).
	if to_id != "mall":
		if _keys <= 0:
			if peer_id == my_peer_id:
				hud.show_toast("NEED A GIANT KEY  •  CLEAR A DISTRICT WAVE", 2.0)
			return false
		_keys -= 1
	gate.open(true)
	audio.play("gate_open")
	if peer_id == my_peer_id:
		if to_id == "mall":
			hud.show_toast("MALL FRONT GATE OPEN  •  SLIDE THE DOORS WITH A KEY", 2.8)
		else:
			var to_name := neighborhood.district_name(to_id).to_upper() if neighborhood != null else to_id.to_upper()
			hud.show_toast("GATE OPEN TO %s  •  KEYS %d" % [to_name, _keys], 2.4)
		audio.play("heart", 1.1)
	if to_id != "mall" and str(_district_state.get(to_id, "")) != "cleared":
		_coop_host_begin_district(to_id)
	else:
		_coop_broadcast_state()
	return true


func _try_open_mall_doors(peer_id: int = 1) -> bool:
	if _mall_doors == null or not is_instance_valid(_mall_doors) or _mall_doors.is_open:
		return false
	if _keys <= 0:
		if peer_id == my_peer_id:
			hud.show_toast("NEED A GIANT KEY  •  CLEAR A DISTRICT WAVE", 2.0)
		return false
	_keys -= 1
	_mall_doors.open(true)
	audio.play("door_open")
	audio.play("bell", 1.0)
	if peer_id == my_peer_id:
		hud.show_toast("THE MALL DOORS SLIDE OPEN  •  KEYS %d" % _keys, 2.6)
	if _hideout_id != "mall":
		_hideout_revealed = true
		if neighborhood != null and is_instance_valid(neighborhood):
			neighborhood.show_trail_hint(_hideout_id)
			hud.show_toast("TRAIL! Santa was seen near %s" % neighborhood.district_name(_hideout_id).to_upper(), 4.2)
	else:
		hud.show_toast("INSIDE SNOWBALL MALL  •  CLEAR EACH SHOP TO UNLOCK THE NEXT SLIDING DOORS", 3.2)
	_coop_broadcast_state()
	_coop_host_begin_district("mall")
	return true


## Client frame during exploration: prompts, and A asks the host to open a gate.
func _update_hunt_client_local() -> void:
	if shop_overlay != null and shop_overlay.is_open():
		return
	if player == null or downed:
		_clear_hunt_prompts()
		return
	var mall_client := _mall_complex()
	if mall_client != null and player.active and not UiModal.any() and not player.aiming and mall_client.is_near_shop(player.global_position) and Input.is_action_just_pressed("button_a") and not Input.is_action_pressed("button_b"):
		_open_shop()
		return
	if _coop_phase != "explore":
		_clear_hunt_prompts()
		return
	_update_local_hunt_prompts()
	if player.active and not player.aiming and Input.is_action_just_pressed("button_a") and not Input.is_action_pressed("button_b"):
		if match_sync != null:
			match_sync.broadcast_data("coop_interact", {})


func _money_views() -> Array:
	var out: Array = []
	for pickup: MoneyPickup in _money_pickups:
		if is_instance_valid(pickup) and not pickup.collected_flag:
			out.append({"pos": pickup.global_position, "value": pickup.value})
	return out


func _mall_progress() -> int:
	var mall := _mall_complex()
	return mall.cleared_count() if mall != null else 0


func _coop_broadcast_state() -> void:
	if match_sync == null:
		return
	var rivals: Array = []
	for enemy: Enemy in enemies:
		if is_instance_valid(enemy) and not enemy.is_knocked_out():
			rivals.append(enemy.snapshot())
	var santa_snap: Variant = null
	if santa != null and is_instance_valid(santa):
		santa_snap = santa.snapshot()
	var opened_gates: Array = []
	if neighborhood != null and is_instance_valid(neighborhood):
		for gate: Gate in neighborhood.gates():
			if gate.is_open:
				opened_gates.append(gate.gate_id)
	var cleared: Array = []
	for id_variant: Variant in _district_state.keys():
		if str(_district_state[id_variant]) == "cleared":
			cleared.append(str(id_variant))
	var key_views: Array = []
	for pickup: KeyPickup in _key_pickups:
		if is_instance_valid(pickup) and not pickup.collected_flag:
			key_views.append({"pos": pickup.global_position, "slot": pickup.slot, "total": pickup.total})
	match_sync.broadcast_data("coop_state", {
		"rivals": rivals,
		"santa": santa_snap,
		"keys": _keys,
		"key_pickups": key_views,
		"money": _money,
		"money_pickups": _money_views(),
		"props": _coop_props_snapshot(),
		"props_removed": _coop_props_removed.duplicate(),
		"covers_damaged": _coop_covers_damaged_snapshot(),
		"covers_removed": _coop_covers_removed.keys(),
		"shop_pickups_taken": _coop_shop_pickups_taken.values(),
		"shop_offers": _shop_offers.duplicate(),
		"shop_prices": _shop_prices.duplicate(),
		"shop_sold": _shop_sold.duplicate(),
		"mall_progress": _mall_progress(),
		"gates": opened_gates,
		"cleared": cleared,
		"mall_open": _mall_doors != null and is_instance_valid(_mall_doors) and _mall_doors.is_open,
		"phase": _coop_phase,
		"district": _active_district,
		"wave": wave,
		"global_wave": _hunt_global_wave,
		"plot_wave": _coop_district_wave,
		"plot_waves": _coop_district_wave_total,
		"hideout_revealed": _hideout_revealed,
		"hideout": _hideout_id if _hideout_revealed else "",
	})


## Client: sync keys, opened gates, mall doors, phase and trail from a snapshot.
func _apply_coop_world_state(data: Dictionary) -> void:
	var new_keys := int(data.get("keys", _keys))
	if new_keys > _keys and is_multiplayer:
		hud.show_toast("GIANT KEY COLLECTED  •  KEYS x%d" % new_keys, 2.0)
	_keys = new_keys
	if data.has("money"):
		_money = maxi(0, int(data.get("money", _money)))
		hud.set_money(_money)
	if my_peer_id != 1:
		_apply_coop_physics(data)
		if data.has("money_pickups") and data.get("money_pickups") is Array:
			_sync_coop_money_views(data.get("money_pickups") as Array)
		if data.has("shop_offers") and data.get("shop_offers") is Array:
			var raw_offers: Array = data.get("shop_offers") as Array
			var raw_prices: Array = data.get("shop_prices", []) as Array
			var raw_sold: Array = data.get("shop_sold", []) as Array
			if raw_offers.size() == 3 or _shop_offers.is_empty():
				_shop_offers.clear()
				_shop_prices.clear()
				_shop_sold.clear()
				for i in raw_offers.size():
					_shop_offers.append(str(raw_offers[i]))
					_shop_prices.append(int(raw_prices[i]) if i < raw_prices.size() else 18 + i * 9)
					_shop_sold.append(bool(raw_sold[i]) if i < raw_sold.size() else false)
				_refresh_open_shop()
		if data.has("mall_progress"):
			var mall_state := _mall_complex()
			if mall_state != null:
				mall_state.apply_progress(int(data.get("mall_progress", 0)))
	var phase := str(data.get("phase", _coop_phase))
	if phase == "explore" and (_coop_phase == "pick" or _coop_phase == "boss_intro"):
		# Host finished the card pick round: leave the picker phase, clear the
		# waiting flag and let the client kid move again.
		_coop_phase = phase
		_coop_waiting_picks = false
		_coop_picks_done.clear()
		_coop_pick_timeout = 0.0
		_unfreeze_local_after_modal()
	elif phase != "" and _coop_phase != "pick" and _coop_phase != "boss_intro":
		_coop_phase = phase
	if my_peer_id != 1 and data.has("key_pickups") and (data.get("key_pickups") is Array):
		_sync_coop_key_views(data.get("key_pickups") as Array)
	var district := str(data.get("district", _active_district))
	if district != "":
		_active_district = district
	if data.has("plot_wave"):
		_coop_district_wave = maxi(1, int(data.get("plot_wave", _coop_district_wave)))
	if data.has("plot_waves"):
		_coop_district_wave_total = maxi(1, int(data.get("plot_waves", _coop_district_wave_total)))
	if data.has("global_wave"):
		_hunt_global_wave = maxi(_hunt_global_wave, int(data.get("global_wave", _hunt_global_wave)))
	if data.has("wave"):
		wave = maxi(1, int(data.get("wave", wave)))
	var raw_cleared: Variant = data.get("cleared", [])
	if raw_cleared is Array:
		for id_v: Variant in raw_cleared as Array:
			_district_state[str(id_v)] = "cleared"
	if neighborhood != null and is_instance_valid(neighborhood):
		var raw_gates: Variant = data.get("gates", [])
		if raw_gates is Array:
			for gid_v: Variant in raw_gates as Array:
				var gate := neighborhood.gate_by_id(str(gid_v))
				if gate != null and not gate.is_open:
					gate.open(false)
	if bool(data.get("mall_open", false)) and _mall_doors != null and is_instance_valid(_mall_doors) and not _mall_doors.is_open:
		_mall_doors.open(false)
	if bool(data.get("hideout_revealed", false)) and not _hideout_revealed:
		_hideout_revealed = true
		var hid := str(data.get("hideout", ""))
		if hid != "" and neighborhood != null and is_instance_valid(neighborhood):
			neighborhood.show_trail_hint(hid)
			hud.show_toast("TRAIL! Santa was seen near %s" % neighborhood.district_name(hid).to_upper(), 3.6)


## Client: show the host's uncollected giant keys as spinning pickup views.
## Entries are {pos, slot, total} so the client labels match the host's
## GIANT KEY k/N signs; bare Vector3 entries are still accepted.
func _sync_coop_key_views(raw_positions: Array) -> void:
	if _actors_root == null or not is_instance_valid(_actors_root):
		return
	var wanted: Array = []
	for pv: Variant in raw_positions:
		if pv is Vector3:
			wanted.append({"pos": pv as Vector3, "slot": 0, "total": 1})
		elif pv is Dictionary:
			var entry_d: Dictionary = pv as Dictionary
			if entry_d.get("pos", null) is Vector3:
				wanted.append({"pos": entry_d.get("pos") as Vector3, "slot": int(entry_d.get("slot", 0)), "total": maxi(1, int(entry_d.get("total", 1)))})
	for i in range(_key_pickups.size() - 1, -1, -1):
		var view := _key_pickups[i]
		if not is_instance_valid(view):
			_key_pickups.remove_at(i)
			continue
		var matched := -1
		for j in wanted.size():
			var wpos: Vector3 = (wanted[j] as Dictionary).get("pos", Vector3.ZERO) as Vector3
			if Vector2(view.global_position.x - wpos.x, view.global_position.z - wpos.z).length() < 0.6:
				matched = j
				break
		if matched >= 0:
			wanted.remove_at(matched)
		else:
			view.queue_free()
			_key_pickups.remove_at(i)
	for entry_v: Variant in wanted:
		var entry: Dictionary = entry_v as Dictionary
		var pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3
		var pickup := KeyPickup.new()
		pickup.setup("key_sync", pos, int(entry.get("slot", 0)), int(entry.get("total", 1)))
		pickup.name = "KeyView_%d" % _coop_enemy_next_id
		_coop_enemy_next_id += 1
		_actors_root.add_child(pickup)
		_key_pickups.append(pickup)


## Which district a gate leads to. Every generated gate sits on one door of
## its destination room (the random layout has no fixed compass axis), so a
## gate always leads to `to_district`.
func _gate_target_for(gate: Gate, _pos: Vector3) -> String:
	if gate == null:
		return ""
	return gate.to_district


## Client: host snapshot of the rival kids, mall cops and Santa becomes views.
## Views despawn themselves after their down animation, so freed entries are
## dropped here before any cast (casting a freed object used to crash a client
## when a player died in co-op Santa Hunt).
func _on_coop_state(data: Dictionary) -> void:
	_apply_coop_world_state(data)
	for rid_old_v: Variant in _coop_views.keys():
		var raw_old: Variant = _coop_views.get(rid_old_v)
		if raw_old == null or not is_instance_valid(raw_old):
			_coop_views.erase(rid_old_v)
	var seen: Dictionary = {}
	var raw_rivals: Variant = data.get("rivals", [])
	if raw_rivals is Array:
		for item: Variant in raw_rivals as Array:
			if not (item is Dictionary):
				continue
			var snap: Dictionary = item as Dictionary
			var rid := int(snap.get("id", 0))
			if rid <= 0:
				continue
			seen[rid] = true
			var view: CoopEnemyView = null
			var raw_view: Variant = _coop_views.get(rid)
			if raw_view != null and is_instance_valid(raw_view) and raw_view is CoopEnemyView:
				view = raw_view as CoopEnemyView
			if view == null:
				_coop_views.erase(rid)
				var kind := str(snap.get("kind", "rival"))
				view = CoopEnemyView.new()
				view.setup(rid, 2 + (rid % 5), "Mall Cop" if kind == "cop" else "Rival", kind)
				view.target_pos = snap.get("pos", Vector3.ZERO) as Vector3
				_actors_root.add_child(view)
				_coop_views[rid] = view
			view.apply_snapshot(snap)
	for rid_variant: Variant in _coop_views.keys():
		var rid2 := int(rid_variant)
		if seen.has(rid2):
			continue
		var raw_gone: Variant = _coop_views.get(rid2)
		if raw_gone == null or not is_instance_valid(raw_gone) or not (raw_gone is CoopEnemyView):
			_coop_views.erase(rid2)
			continue
		var gone_view := raw_gone as CoopEnemyView
		if not gone_view.down:
			gone_view.apply_snapshot({"down": true, "pos": gone_view.target_pos})
	var santa_snap: Variant = data.get("santa", null)
	if santa_snap is Dictionary:
		var santa_d: Dictionary = santa_snap as Dictionary
		var spot := neighborhood.hideout_center() if neighborhood != null and is_instance_valid(neighborhood) else Neighborhood.SANTA_SPOT
		var sv := _ensure_coop_santa_view(santa_d.get("pos", spot) as Vector3)
		if sv != null and is_instance_valid(sv):
			sv.apply_snapshot(santa_d)


func _ensure_coop_santa_view(pos: Vector3) -> SantaBoss:
	if not is_instance_valid(_coop_santa_view):
		_coop_santa_view = null
		_coop_santa_view = SantaBoss.new()
		_coop_santa_view.name = "SantaView"
		_coop_santa_view.setup_remote()
		_coop_santa_view.position = pos
		_actors_root.add_child(_coop_santa_view)
	return _coop_santa_view


## Client: next district wave / boss phase from the host.
func _coop_on_next(data: Dictionary) -> void:
	var phase := str(data.get("phase", "wave"))
	wave = int(data.get("wave", wave))
	_hunt_global_wave = maxi(int(data.get("global_wave", _hunt_global_wave)), wave)
	_active_district = str(data.get("district", _active_district))
	_keys = int(data.get("keys", _keys))
	_coop_phase = phase
	_coop_waiting_picks = false
	if upgrade_overlay.is_open():
		upgrade_overlay.close()
	_unfreeze_local_after_modal()
	if phase == "boss_intro":
		_send_mp_state()
		return
	if phase == "boss":
		_coop_district_wave = 1
		_coop_district_wave_total = 1
		var spot_raw: Variant = data.get("spot", null)
		var spot: Vector3 = spot_raw as Vector3 if spot_raw is Vector3 else (neighborhood.hideout_center() if neighborhood != null and is_instance_valid(neighborhood) else Neighborhood.SANTA_SPOT)
		_ensure_coop_santa_view(spot)
		hud.set_wave(wave)
		hud.show_toast("THE MALL SANTA!  Defeat him and his Mall Cops!", 3.2)
	else:
		if data.has("plot_wave"):
			_coop_district_wave = maxi(1, int(data.get("plot_wave", 1)))
		if data.has("plot_waves"):
			_coop_district_wave_total = maxi(1, int(data.get("plot_waves", 1)))
		hud.set_wave(wave)
		hud.show_wave_banner(wave)
		var dname := neighborhood.district_name(_active_district).to_upper() if neighborhood != null and is_instance_valid(neighborhood) else "DISTRICT"
		var toast := "SEARCH %s  •  WAVE %d  •  CLEAR ALL FOR %d KEY%s" % [dname, wave, _coop_district_wave_total, "" if _coop_district_wave_total == 1 else "S"]
		var mall_next := _mall_complex()
		if _active_district == "mall" and mall_next != null:
			toast = "%s  •  WAVE %d  •  CLEAR TO UNLOCK THE NEXT SHOP" % [mall_next.cell_name(clampi(_coop_district_wave - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1)).to_upper(), wave]
		var twist_text := Neighborhood.plot_twist_name(str(data.get("twist", "")))
		if twist_text != "":
			toast += "  •  " + twist_text
		hud.show_toast(toast + "  •  ENTER TO START", 2.6)
	audio.play("wave", 1.0)
	_send_mp_state()


func _coop_on_clear(data: Dictionary) -> void:
	_coop_phase = "pick"
	_coop_waiting_picks = true
	wave = int(data.get("wave", wave))
	_active_district = str(data.get("district", _active_district))
	var plot_wave := maxi(1, int(data.get("plot_wave", 1)))
	var plot_waves := maxi(1, int(data.get("plot_waves", 1)))
	_coop_district_wave = plot_wave
	_coop_district_wave_total = plot_waves
	if int(data.get("keys_dropped", 0)) > 0:
		_district_state[_active_district] = "cleared"
	var mall_clear := _mall_complex()
	if mall_clear != null and _active_district == "mall":
		mall_clear.apply_progress(int(data.get("mall_cleared", plot_wave)))
	_coop_open_pick(wave, _active_district, plot_wave, plot_waves)


## Co-op: nearest living player node (local kid or a remote kid) to `from`.
## Used by rival kids and the mall Santa so they chase every player, not only
## the host. Returns null when every player is down.
func _coop_nearest_player_node(from: Vector3) -> Node3D:
	# Solo Story Mode has no mp_players roster: the only living target is the kid.
	if not is_multiplayer:
		if player != null and is_instance_valid(player) and not downed and player.active:
			return player
		return null
	var best: Node3D = null
	var best_dist := 1.0e9
	for id: int in _sorted_peer_ids():
		var node: Node3D = null
		if id == my_peer_id:
			if downed or player == null or not player.active:
				continue
			node = player
		else:
			var rec: Dictionary = mp_players.get(id, {})
			if bool(rec.get("downed", false)):
				continue
			var remote := rec.get("node") as RemotePlayer
			if remote == null or not is_instance_valid(remote) or remote.downed:
				continue
			node = remote
		var d := Vector2(node.global_position.x - from.x, node.global_position.z - from.z).length()
		if d < best_dist:
			best_dist = d
			best = node
	return best


## The host's peer id whose kid was aimed at, or a point near the local kid.
func _coop_pick_target_pos(fallback: Vector3) -> Vector3:
	var alive: Array[int] = []
	for id: int in _sorted_peer_ids():
		var rec: Dictionary = mp_players.get(id, {})
		if not bool(rec.get("downed", false)):
			alive.append(id)
	if alive.is_empty():
		return fallback if my_peer_id != 1 else player.global_position + Vector3(0.0, 1.0, 0.0)
	var pick := alive[_rng.randi() % alive.size()]
	if pick == my_peer_id and not downed:
		return player.global_position + Vector3(0.0, 1.0, 0.0)
	var rec: Dictionary = mp_players[pick]
	return (rec.get("pos", fallback) as Vector3) + Vector3(0.0, 1.0, 0.0)


## Rival kid's lob: host picks a target player, spawns the arc on every peer.
func _on_coop_rival_throw(origin: Vector3, target_pos: Vector3, speed: float, _enemy: Enemy) -> void:
	if not is_coop or state != GameState.PLAYING or match_over:
		return
	var aim := _coop_pick_target_pos(target_pos)
	_spawn_coop_lob(origin, aim, speed, 1, 1.0)
	if match_sync != null:
		match_sync.broadcast_data("coop_lob", {"origin": origin, "target": aim, "speed": speed, "damage": 1, "radius": 1.0})


## Santa's heavy lob: 2 damage, bigger snowball.
func _on_coop_santa_throw(origin: Vector3, target_pos: Vector3, speed: float) -> void:
	if not is_coop or state != GameState.PLAYING or match_over:
		return
	var aim := _coop_pick_target_pos(target_pos)
	_spawn_coop_lob(origin, aim, speed, 2, 1.35)
	if match_sync != null:
		match_sync.broadcast_data("coop_lob", {"origin": origin, "target": aim, "speed": speed, "damage": 2, "radius": 1.35})


func _spawn_coop_lob(origin: Vector3, target: Vector3, speed: float, damage: int, radius_scale: float) -> void:
	if state != GameState.PLAYING:
		return
	var to := target - origin
	var flat := Vector2(to.x, to.z)
	if flat.length() < 0.05:
		return
	var flight := clampf(flat.length() / maxf(speed, 1.0), 0.55, 1.30)
	var target_y := maxf(0.95, target.y)
	var vy := (target_y - origin.y + 0.5 * Snowball.GRAVITY * flight * flight) / flight
	var vel := Vector3(flat.x / flight, vy, flat.y / flight)
	_spawn_snowball("enemy", "lob", origin, vel.normalized(), vel.length(), 0, true, {"damage": damage, "radius_scale": radius_scale})
	audio.play("throw", 0.82)


## Host: rival kid KO'd in co-op. Credit the peer whose snowball landed last.
func _on_coop_rival_defeated(enemy: Enemy, pos: Vector3) -> void:
	var attacker := enemy.last_attacker_peer
	if attacker <= 0 or not mp_players.has(attacker):
		attacker = my_peer_id
	if mp_players.has(attacker):
		var rec: Dictionary = mp_players[attacker]
		rec["kos"] = int(rec.get("kos", 0)) + 1
	if attacker == my_peer_id:
		kos += 1
		score = kos * 100 + _coop_santa_hits * 25
		hud.show_toast("MALL COP DOWN!  +100" if enemy is MallCop else "RIVAL KO!  +100", 1.6)
	elif match_sync != null:
		match_sync.broadcast_event("coop_ko", attacker, 1)
	audio.play("ko")
	_replay_add_event("hit", {"peer": attacker, "victim": 0, "v": pos + Vector3(0.0, 0.8, 0.0), "value": 2})
	_spawn_puff(pos + Vector3(0.0, 0.7, 0.0))
	_spawn_money(pos)
	if not is_multiplayer and player != null and not downed:
		_maybe_drop_heart(pos)


## Host: a snowball hit Santa. Credit the thrower's score.
func _on_santa_hit(attacker_peer: int, damage: int, _hp_left: int) -> void:
	if not is_coop:
		return
	var attacker := attacker_peer
	if attacker <= 0 or not mp_players.has(attacker):
		attacker = my_peer_id
	if mp_players.has(attacker):
		var rec: Dictionary = mp_players[attacker]
		rec["santa_hits"] = int(rec.get("santa_hits", 0)) + damage
	_replay_add_event("hit", {"peer": attacker, "victim": -1, "v": santa.global_position + Vector3(0.0, 1.2, 0.0), "value": 1})
	if attacker == my_peer_id:
		_coop_santa_hits += damage
		score = kos * 100 + _coop_santa_hits * 25
	elif match_sync != null:
		match_sync.broadcast_event("coop_santa_hit", attacker, damage)


## Host: the mall Santa is down. Work out everyone's run score and tell the team.
func _on_santa_defeated(pos: Vector3) -> void:
	if not is_coop or _coop_win_sent:
		return
	_coop_win_sent = true
	_coop_phase = "done"
	# Publish the knocked-out Santa snapshot first so client puppets play the
	# defeat animation before the result screen opens.
	_coop_broadcast_state()
	_spawn_puff(pos + Vector3(0.0, 1.2, 0.0), Color("ffd166"))
	audio.play("win")
	var scores: Dictionary = {}
	var mvp := -1
	var best := -1
	for id: int in _sorted_peer_ids():
		var rec: Dictionary = mp_players[id]
		var s := int(rec.get("kos", 0)) * 100 + int(rec.get("santa_hits", 0)) * 25 + int(rec.get("hearts", 0)) * 10 + 500
		scores[id] = s
		if s > best:
			best = s
			mvp = id
	if mvp < 0:
		mvp = my_peer_id
	_coop_mvp = mvp
	_coop_win_scores = scores
	_coop_win_timer = COOP_WIN_DELAY
	_coop_win_pending = true
	if match_sync != null:
		match_sync.broadcast_data("coop_win", {"scores": scores, "mvp": mvp, "delay": COOP_WIN_DELAY})


## Client: host sent the final run scores.
func _coop_on_win(data: Dictionary) -> void:
	_coop_phase = "done"
	_coop_win_sent = true
	_coop_win_scores.clear()
	var raw: Variant = data.get("scores", {})
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			_coop_win_scores[int(key)] = int((raw as Dictionary)[key])
	_coop_mvp = int(data.get("mvp", -1))
	_coop_win_timer = float(data.get("delay", COOP_WIN_DELAY))
	_coop_win_pending = true


func _finish_coop_win() -> void:
	if _coop_ended:
		return
	_coop_ended = true
	var mine := int(_coop_win_scores.get(my_peer_id, kos * 100 + _coop_santa_hits * 25 + 500))
	score = mine
	var team_total := 0
	for key: Variant in _coop_win_scores.keys():
		team_total += int(_coop_win_scores[key])
	var mvp_rec: Dictionary = mp_players.get(_coop_mvp, {})
	var mvp_name := str(mvp_rec.get("name", "Player"))
	var detail := ""
	if is_multiplayer:
		detail = "YOUR SCORE %d  •  TEAM SCORE %d  •  MVP %s" % [mine, team_total, mvp_name.to_upper()]
	else:
		detail = "FINAL SCORE %d  •  MALL SANTA DEFEATED" % mine
	_finish_match("SANTA DEFEATED!", detail, true, false)


## Data messages from MatchSync: co-op and versus-round control messages live
## here, next to the Play of the Game clip choice.
func _on_mp_data(sender: int, kind: String, data: Dictionary) -> void:
	if not is_multiplayer:
		return
	if kind == "potg":
		_on_potg_data(sender, data)
		return
	if kind == "cover_removed" or kind == "prop_removed" or kind == "prop_push" or kind == "shop_pickup_taken":
		_on_mp_physics_data(sender, kind, data)
		return
	if kind == "physics_state":
		if sender == 1 and my_peer_id != 1:
			_apply_coop_physics(data)
		return
	if is_coop:
		_coop_on_data(sender, kind, data)
		return
	match kind:
		"round_cards":
			if sender == 1 and my_peer_id != 1:
				_apply_round_cards(data)
		"round_start":
			if sender == 1 and my_peer_id != 1:
				_sync_round_wins(data)
				_on_round_start(int(data.get("round", _round_number + 1)))
		"card_picked":
			if my_peer_id == 1 and _round_waiting_cards:
				_round_picks[sender] = true
		"round_final":
			if sender == 1 and my_peer_id != 1:
				_sync_round_wins(data)


func _coop_on_data(sender: int, kind: String, data: Dictionary) -> void:
	if my_peer_id == 1:
		# The host's own broadcasts come back locally: ignore them here and
		# only accept client messages (picks, gate requests, beds).
		if sender == 1:
			return
		if kind == "coop_pick" and _coop_waiting_picks:
			_coop_picks_done[sender] = true
		elif kind == "coop_shop_buy":
			_host_apply_shop_purchase(sender, int(data.get("index", -1)))
		elif kind == "coop_shop_reroll":
			_host_apply_shop_reroll(sender)
		elif kind == "coop_interact":
			_coop_interact_from(sender)
		elif kind == "coop_bed":
			_on_coop_bed(sender, int(data.get("index", -1)))
		return
	if sender != 1:
		return
	match kind:
		"coop_seed":
			_coop_apply_seed(int(data.get("seed", 0)))
		"coop_state":
			_on_coop_state(data)
		"coop_next":
			_coop_on_next(data)
		"coop_shop_bought":
			_on_coop_shop_bought(data)
		"coop_clear":
			_coop_on_clear(data)
		"coop_lob":
			_spawn_coop_lob(
				data.get("origin", Vector3.ZERO) as Vector3,
				data.get("target", Vector3.ZERO) as Vector3,
				float(data.get("speed", 8.0)),
				int(data.get("damage", 1)),
				float(data.get("radius", 1.0))
			)
		"coop_win":
			_coop_on_win(data)


## Host: a client pressed A near a gate or the mall doors.
func _coop_interact_from(sender: int) -> void:
	if _coop_phase != "explore":
		return
	var rec: Dictionary = mp_players.get(sender, {})
	var pos: Vector3 = rec.get("pos", Vector3.ZERO) as Vector3
	if _try_interact_at(pos, sender):
		_coop_broadcast_state()


func _finish_match(title: String, detail: String, win: bool, announce: bool = true) -> void:
	if match_over:
		return
	match_over = true
	_round_active = false
	_round_waiting_cards = false
	_coop_waiting_picks = false
	_close_death_replay()
	if upgrade_overlay.is_open():
		upgrade_overlay.close()
	player.set_active(false)
	_set_scoreboard(false)
	hud.set_cover(false)
	hud.set_down(false)
	audio.play("win" if win else "game_over")
	if not is_multiplayer:
		# Solo result screens (tutorial, solo Santa Hunt, Story Mode): no
		# replay, no victory cinematic and no Play of the Game. Start plays
		# again right away.
		hud.show_match_over(title, detail, score, win, "")
		hud.set_result_prompt("PRESS START TO PLAY AGAIN")
		return
	var winner_peer := _potg_winner_peer()
	_finalize_replay({"result_title": title, "result_detail": detail, "win": win, "winner_peer": winner_peer, "score": score, "kos": kos, "distance": distance})
	var note := "Replay saved  •  Victory ceremony coming up..." if _replay_saved else "Victory ceremony coming up..."
	hud.show_match_over(title, detail, score, win, note)
	if announce and not _match_over_sent and match_sync != null:
		_match_over_sent = true
		var winner := _match_winner()
		match_sync.broadcast_event("match_over", int(winner.get("team", GameModes.TEAM_NONE)), int(winner.get("id", -1)))
	# The winner's cinematic plays first; the Play of the Game opens after it.
	_begin_victory_flow(title, detail)


# -- Victory cinematic ---------------------------------------------------------

## Peer whose kid gets the victory animation: the champion in versus, the run
## MVP in co-op.
func _victory_peer() -> int:
	if is_coop:
		return _coop_mvp
	if mp_players.is_empty():
		return -1
	if is_team_mode:
		var winning_team := int(_match_winner().get("team", GameModes.TEAM_NONE))
		var best := -1
		var best_kos := -1
		for id: int in _sorted_peer_ids():
			if _team_of(id) != winning_team:
				continue
			var k := int((mp_players[id] as Dictionary).get("kos", 0))
			if k > best_kos:
				best_kos = k
				best = id
		if best >= 0:
			return best
		return _sorted_peer_ids()[0]
	return int(_match_winner().get("id", -1))


func _victory_meta(title: String, detail: String) -> Dictionary:
	var winner_peer := _victory_peer()
	if winner_peer < 0 or not mp_players.has(winner_peer):
		winner_peer = _potg_winner_peer()
	if winner_peer < 0 or not mp_players.has(winner_peer):
		winner_peer = my_peer_id
	var rec: Dictionary = mp_players.get(winner_peer, {})
	var subtitle := "MATCH WINNER"
	if is_coop:
		subtitle = "SANTA HUNT MVP"
	elif is_team_mode:
		var wteam := int(rec.get("team", GameModes.TEAM_NONE))
		if wteam >= 0:
			subtitle = "%s TEAM  •  MATCH WINNER" % GameModes.team_name(wteam)
	if detail != "":
		subtitle += "  •  " + detail
	return {
		"name": str(rec.get("name", "Player")),
		"color_index": int(rec.get("color", _color_index_of(winner_peer))),
		"team": int(rec.get("team", GameModes.TEAM_NONE)),
		"title": "VICTORY",
		"subtitle": subtitle,
		"clip": "",
	}


func _begin_victory_flow(title: String, detail: String) -> void:
	var meta := _victory_meta(title, detail)
	if _victory_cinematic != null and is_instance_valid(_victory_cinematic):
		UiModal.pop(_victory_cinematic.get("_root") as Control)
		_victory_cinematic.queue_free()
	_victory_cinematic = VictoryCinematic.new()
	_victory_cinematic.name = "VictoryCinematic"
	add_child(_victory_cinematic)
	_victory_cinematic.finished.connect(_on_victory_finished)
	_victory_cinematic.start(meta)


func _on_victory_finished(_skipped: bool) -> void:
	_victory_cinematic = null
	if not match_over:
		return
	if not _potg_flow_active:
		_begin_potg_flow()
	# The result buttons are usable again until the Play of the Game opens (or
	# right away when there is no replay to recap).
	if _potg_overlay == null:
		hud.focus_result_default()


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


## Map seed stored in replay files: the built neighborhood seed for co-op /
## Infinite Dungeon, the custom stream seed for Infinite Run replays, else 0.
func _replay_map_seed() -> int:
	if is_coop or is_dungeon:
		return _coop_seed
	if GameModes.uses_map_seed(game_mode):
		return _run_seed_override
	return 0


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
		"map_id": "coop" if is_coop else map_id,
		"map_name": "Snowball Street" if is_coop else map_title_text,
		"game_mode": game_mode,
		"map_seed": _replay_map_seed(),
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
		# No usable replay: do not dead-end on the result screen. The host still
		# returns everyone to the lobby after the result countdown.
		var net0 := _net()
		var real0 := is_multiplayer and net0 != null and bool(net0.get("in_match"))
		if real0 and bool(net0.get("is_host")):
			_potg_flow_active = false
			_return_timer = RESULT_LOBBY_RETURN_DELAY
			hud.set_result_prompt("RETURNING TO LOBBY...")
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


func _on_potg_data(sender: int, data: Dictionary) -> void:
	if not is_multiplayer or _replay_data == null:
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
	else:
		_potg_info_ready = true
		if _potg_start_delay > 0.15:
			_potg_start_delay = 0.15


func _update_potg_flow(delta: float) -> void:
	if _victory_cinematic != null and is_instance_valid(_victory_cinematic):
		return
	if _return_timer >= 0.0 and not _lobby_returning:
		if not pause_menu.is_open():
			_return_timer -= delta
			_update_result_return_prompt()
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


## Host: show the seconds left before the automatic return to the lobby. The
## result screen still lets the host press PLAY AGAIN or MAIN MENU meanwhile.
func _update_result_return_prompt() -> void:
	if _return_timer < 0.0 or not is_multiplayer:
		return
	var net := _net()
	if net == null or not bool(net.get("in_match")) or not bool(net.get("is_host")):
		return
	hud.set_result_prompt("RETURNING TO LOBBY IN %d s..." % maxi(1, ceili(_return_timer)))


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
			_return_timer = RESULT_LOBBY_RETURN_DELAY
			hud.set_result_prompt("RETURNING TO LOBBY IN %d s..." % int(RESULT_LOBBY_RETURN_DELAY))
			hud.set_result_note("PLAY AGAIN returns to the lobby for the next round  •  MAIN MENU leaves the session")
		else:
			hud.set_result_prompt("WAITING FOR HOST...")
			hud.set_result_note("PLAY AGAIN asks the host to return everyone to the lobby now.")
		hud.focus_result_default()
		return
	hud.set_result_prompt("PRESS START TO PLAY AGAIN" if not is_multiplayer else "PRESS START FOR OPTIONS")
	if _replay_saved:
		hud.set_result_note("Replay saved to your replays folder. Watch it or render highlights from Replays on the main menu.")
	elif _replay_data != null:
		hud.set_result_note("Replay recorded for this session (could not be saved to disk on this platform).")
	hud.focus_result_default()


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
	_close_death_replay()
	if upgrade_overlay != null and upgrade_overlay.is_open():
		upgrade_overlay.close()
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
	if _victory_cinematic != null and is_instance_valid(_victory_cinematic):
		if _victory_cinematic.finished.is_connected(_on_victory_finished):
			_victory_cinematic.finished.disconnect(_on_victory_finished)
		_victory_cinematic.queue_free()
	_victory_cinematic = null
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
		"cards": player.cards.duplicate(),
		"max_hearts": player.max_hearts,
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
		"shield": player.shield_kind,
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
		rec["cards"] = player.cards.duplicate()
		rec["max_hearts"] = player.max_hearts
		rec["shield"] = player.shield_kind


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
	rec["shield"] = str(state.get("shield", ""))
	rec["input"] = int(state.get("input", 0))
	var raw_cards: Variant = state.get("cards", null)
	if raw_cards is Array:
		rec["cards"] = (raw_cards as Array).duplicate()
	rec["max_hearts"] = int(state.get("max_hearts", rec.get("max_hearts", Player.MAX_HEARTS)))


func _on_mp_throw(peer_id: int, mode_name: String, origin: Vector3, dir: Vector3) -> void:
	if state != GameState.PLAYING or match_over or not _mp_sync_enabled:
		return
	var mods: Dictionary = {}
	if peer_id == my_peer_id:
		mods = player.snowball_mods()
	elif mp_players.has(peer_id):
		mods = Upgrades.snowball_mods((mp_players[peer_id] as Dictionary).get("cards", []))
	var ball := _spawn_snowball("p%d" % peer_id, mode_name, origin, dir, 14.0, peer_id, true, mods)
	if ball == null:
		return
	_replay_add_event("throw", {"peer": peer_id, "v": origin, "v2": dir.normalized(), "mode": mode_name, "speed": _replay_throw_speed(mode_name)})
	if ball.mode == Snowball.Mode.HOMING and not is_coop:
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
	hud.set_down(true, _respawn_timer, not is_multiplayer)
	hud.show_toast("You were snowed in!  Respawning...", 2.0)
	if carrying >= 0:
		# A downed flag carrier drops the flag back at its base.
		carrying = -1
		_set_carried_local_rec()
	on_hill = false
	_send_mp_state()
	_open_death_replay()


## Show the HOW YOU DIED recap of the last seconds before this knockout while
## the 10 s respawn timer runs. 1v1 (two players) may skip the timer itself.
func _open_death_replay() -> void:
	_close_death_replay()
	# Solo Santa Hunt keeps the skippable respawn countdown, but solo runs record
	# no replay, so there is no HOW YOU DIED recap to show.
	if not is_multiplayer:
		return
	var respawn_skippable := mp_players.size() <= 2
	var clip: ReplayData = null
	if _replay_recorder != null:
		clip = _replay_recorder.build_clip(4.5, {
			"map_id": "coop" if is_coop else map_id,
			"map_name": _match_map_label(),
			"game_mode": game_mode,
			"map_seed": _replay_map_seed(),
			"is_multiplayer": true,
			"players": _replay_players_meta(),
			"result_title": "HOW YOU DIED",
			"result_detail": "%s was snowed in" % str(_local_rec().get("name", "Player")),
			"winner_peer": my_peer_id,
			"win": false,
		})
	_death_overlay = DeathReplayOverlay.new()
	_death_overlay.name = "DeathReplayOverlay"
	add_child(_death_overlay)
	_death_overlay.finished.connect(_on_death_replay_finished)
	_death_overlay.start(clip, {"peer": my_peer_id, "respawn_skippable": respawn_skippable, "respawn_left": _respawn_timer})


func _on_mp_hit(attacker: int, victim: int, pos: Vector3, ko: bool) -> void:
	_replay_add_event("hit", {"peer": attacker, "victim": victim, "v": pos, "value": 2 if ko else 1})
	if is_coop:
		# Co-op lobs are enemy fire (attacker 0): victim-side states already
		# carry the damage, so this is only the shared splat feedback.
		_spawn_puff(pos + Vector3(0.0, 0.6, 0.0))
		audio.play("block", 1.05)
		return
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
	_round_losers.erase(peer_id)
	_round_picks.erase(peer_id)
	_coop_picks_done.erase(peer_id)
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
		var row_score := rec_kos * 100 + int(rec.get("santa_hits", 0)) * 25 if is_coop else rec_kos * 100
		rows.append({
			"id": id,
			"name": str(rec.get("name", "Player")),
			"team": GameModes.team_name(team) if team >= 0 else "—",
			"team_id": team,
			"kos": rec_kos,
			"downs": int(rec.get("downs", 0)),
			"hearts": int(rec.get("hearts", 0)),
			"max_hearts": int(rec.get("max_hearts", Player.MAX_HEARTS)),
			"distance": float(rec.get("distance", 0.0)),
			"hill_points": float(rec.get("hill_points", 0.0)),
			"score": row_score,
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
