class_name ReplayPlayback
extends Node3D
## Plays a ReplayData inside a 3D world: loads the map (arena scene, the
## streamed StreetWorld for solo Infinite Run, or a plain snow field when a mod
## map is not installed), spawns one RemotePlayer pawn per recorded player and
## enemy, samples the recorded ticks at any time (for scrubbing) and drives a
## camera with three modes:
##   FOLLOW - snowball-cam over the shoulder of the focused player
##   PLAYER - cinematic chest-cam looking ahead of the focused player
##   FLY    - free camera to explore the map (mouse, stick or viewer controls)
## Throws, hits and captures recorded in the replay are replayed as snowball
## visuals and snow puffs, so clips render with gameplay effects.

enum CamMode { FOLLOW, PLAYER, FLY }

const OUTLINE_PLAYER := Color("1c3f88")
const OUTLINE_ENEMY := Color("7a2a3a")
const BALL_GRAVITY := Snowball.GRAVITY
const HOMING_TURN := 4.4
const HOMING_SPEED := 14.5

signal event_shown(ev: Dictionary)
signal playback_finished

var replay: ReplayData
var ticks: Array = []
var events: Array = []
var time := 0.0
var playing := false
var speed := 1.0
var camera_mode: int = CamMode.PLAYER
var focus_peer := 1
var fly_pos := Vector3(0.0, 14.0, 12.0)
var fly_speed := 14.0
var fly_yaw := 0.0
var fly_pitch := -0.45

var _actors_root: Node3D
var _world_root: Node3D
var _balls_root: Node3D
var _cam: Camera3D
var _world: StreetWorld = null
var _uses_stream := false
var _arena: Node3D = null
## Generated Santa Hunt / Infinite Dungeon neighborhood shown for procedural
## replays (built with the replay's saved map seed).
var _neighborhood: Neighborhood = null
var _actors: Dictionary = {}       # peer -> RemotePlayer
var _enemies: Dictionary = {}      # id -> RemotePlayer
var _balls: Array[Dictionary] = []
var _event_cursor := 0
var _focus_pos := Vector3.ZERO
var _focus_yaw := 0.0
var _focus_index := 0
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _has_cam := false
var _rig: ReplayCameraRig = null
var _cinematic_enabled := false
var _initialized := false
var _last_tick_state: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_roots()


func _build_roots() -> void:
	if _initialized:
		return
	_initialized = true
	_world_root = Node3D.new()
	_world_root.name = "World"
	add_child(_world_root)
	_actors_root = Node3D.new()
	_actors_root.name = "Actors"
	add_child(_actors_root)
	_balls_root = Node3D.new()
	_balls_root.name = "Balls"
	add_child(_balls_root)
	_cam = Camera3D.new()
	_cam.name = "ReplayCamera"
	_cam.fov = 62.0
	_cam.far = 500.0
	_cam.current = true
	add_child(_cam)
	# Phantom Camera rig: one host under the replay camera and a PhantomCamera3D
	# per replay camera mode (FOLLOW / PLAYER / FLY) plus four directed
	# cinematic shots for highlights and the Play of the Game.
	_rig = ReplayCameraRig.new()
	_rig.name = "ReplayCameraRig"
	add_child(_rig)
	_rig.setup(_cam)


## Load a replay and prepare the world. Does not start playback.
func load_replay(data: ReplayData) -> void:
	if not _initialized:
		_build_roots()
	_clear_replay()
	replay = data
	if replay == null:
		return
	ticks = replay.ticks()
	events = replay.events.duplicate(true)
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	time = 0.0
	playing = false
	_build_environment()
	_spawn_actors()
	_pick_default_focus()
	seek(0.0)
	update_camera(0.0, true)


func _clear_replay() -> void:
	for child: Node in _actors_root.get_children():
		child.queue_free()
	for child: Node in _balls_root.get_children():
		child.queue_free()
	for child: Node in _world_root.get_children():
		child.queue_free()
	_actors.clear()
	_enemies.clear()
	_balls.clear()
	_world = null
	_arena = null
	_neighborhood = null
	_uses_stream = false
	_has_cam = false
	_cinematic_enabled = false
	if _rig != null and is_instance_valid(_rig):
		_rig.reset_for_new_replay()
	_event_cursor = 0
	_last_tick_state = {}


func _build_environment() -> void:
	var map_id := replay.map_id
	var known := GameMaps.has_map(map_id)
	var procedural := GameModes.is_neighborhood_mode(replay.game_mode) or map_id == "coop"
	var cfg: Dictionary = GameMaps.get_map(map_id) if known else (GameMaps.get_map("street") if procedural else _fallback_theme())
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
	_world_root.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-58.0, -35.0, 0.0)
	sun.light_color = GameMaps.color_of(cfg, "sun_color", Color(1.0, 0.96, 0.88))
	sun.light_energy = GameMaps.float_of(cfg, "sun_energy", 1.25)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.3
	_world_root.add_child(sun)

	if procedural:
		# Procedural map (Santa Hunt co-op, Infinite Dungeon or any generated
		# replay): rebuild the same neighborhood from the saved map seed.
		_neighborhood = Neighborhood.new()
		_neighborhood.name = "Neighborhood"
		_world_root.add_child(_neighborhood)
		_neighborhood.build(replay.map_seed if replay.map_seed > 0 else 1)
		return
	if known and replay.game_mode == "infinite" and GameMaps.is_mod(map_id) == false:
		# Solo Infinite Run: rebuild the streamed street around the runner.
		_world = StreetWorld.new()
		_world.name = "Street"
		_world.configure(map_id)
		_world_root.add_child(_world)
		# Rebuild the same streamed street when the replay saved a seed.
		_world.set_seed(replay.map_seed)
		_world.reset_stream()
		_uses_stream = true
		return
	if known:
		var path := GameMaps.scene_path(map_id)
		if path != "" and ResourceLoader.exists(path):
			var packed := load(path) as PackedScene
			if packed != null:
				_arena = packed.instantiate() as Node3D
				if _arena != null:
					_arena.name = "Arena"
					_world_root.add_child(_arena)
					return
	_build_fallback_ground(cfg)


func _fallback_theme() -> Dictionary:
	return {
		"sky_top": Color("5aa9ff"),
		"sky_horizon": Color("d7edff"),
		"ground_horizon": Color("eef6ff"),
		"ground_bottom": Color("dbe9fb"),
		"ambient": Color(0.80, 0.88, 1.0),
		"ambient_energy": 0.74,
		"fog": Color(0.86, 0.93, 1.0),
		"fog_density": 0.006,
		"sun_color": Color(1.0, 0.95, 0.86),
		"sun_energy": 1.2,
		"ground": Color("eef6ff"),
	}


## Plain snowy field with a few snowbanks when the replay's mod map is not
## installed on this computer: the replay still plays with the recorded poses.
func _build_fallback_ground(cfg: Dictionary) -> void:
	var ground := MeshInstance3D.new()
	ground.name = "FallbackGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(96.0, 96.0)
	ground.mesh = plane
	ground.material_override = GameVisuals.mat(GameMaps.color_of(cfg, "ground", Color("eef6ff")))
	ground.position = Vector3(0.0, 0.0, 0.0)
	_world_root.add_child(ground)
	var ring := 8
	for i in ring:
		var angle := TAU * float(i) / float(ring)
		var radius := 34.0
		var bank := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 2.6
		sphere.height = 2.0
		sphere.radial_segments = 12
		sphere.rings = 6
		bank.mesh = sphere
		bank.material_override = GameVisuals.mat(Color("f4f9ff"))
		bank.position = Vector3(cos(angle) * radius, 0.2, sin(angle) * radius)
		bank.scale = Vector3(2.2, 1.0, 1.3)
		bank.rotation.y = -angle
		_world_root.add_child(bank)
	# A marker where the missing mod would be, plus a centre pole for scale.
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.18
	cyl.height = 4.0
	pole.mesh = cyl
	pole.material_override = GameVisuals.mat(Color("b6c8dd"))
	pole.position = Vector3(0.0, 2.0, 0.0)
	_world_root.add_child(pole)


func _spawn_actors() -> void:
	if replay == null:
		return
	var first_players: Array = []
	if not ticks.is_empty():
		first_players = (ticks[0] as Dictionary).get("players", [])
	for i in replay.players.size():
		var entry: Dictionary = replay.players[i]
		var peer := int(entry.get("peer", 1))
		var remote := RemotePlayer.new()
		remote.ragdoll_enabled = false
		remote.setup(peer, str(entry.get("name", "Player")), int(entry.get("color", i)))
		remote.target_pos = Vector3.ZERO
		_actors_root.add_child(remote)
		remote.name = "ReplayPlayer_%d" % peer
		var team := int(entry.get("team", -1))
		if team >= 0:
			remote.apply_team(team)
		_actors[peer] = remote
	# Start enemies from the first tick so they exist before the first seek.
	if not ticks.is_empty():
		var first_tick: Dictionary = ticks[0]
		var enemies: Array = first_tick.get("enemies", [])
		for e_variant: Variant in enemies:
			_spawn_enemy(int((e_variant as Dictionary).get("id", 0)))


func _spawn_enemy(enemy_id: int) -> RemotePlayer:
	if _enemies.has(enemy_id):
		return _enemies[enemy_id] as RemotePlayer
	var remote := RemotePlayer.new()
	remote.ragdoll_enabled = false
	var palette := 1 + (enemy_id % 4)
	remote.setup(9000 + enemy_id, "", palette)
	_actors_root.add_child(remote)
	remote.name = "ReplayEnemy_%d" % enemy_id
	var tag := remote.find_child("NameTag", false, false)
	if tag is Label3D:
		(tag as Label3D).visible = false
	_enemies[enemy_id] = remote
	return remote


func _pick_default_focus() -> void:
	focus_peer = replay.local_peer() if replay != null else 1
	if replay != null and replay.player_index(focus_peer) < 0:
		focus_peer = replay.local_peer()
	_focus_index = maxi(0, replay.player_index(focus_peer)) if replay != null else 0


func duration() -> float:
	return replay.duration if replay != null else 0.0


func player_peers() -> Array[int]:
	var out: Array[int] = []
	if replay == null:
		return out
	for entry_variant: Variant in replay.players:
		out.append(int((entry_variant as Dictionary).get("peer", 0)))
	return out


func set_focus_peer(peer: int, snap_camera: bool = true) -> void:
	if replay == null:
		return
	var idx := replay.player_index(peer)
	if idx < 0:
		return
	focus_peer = peer
	_focus_index = idx
	if snap_camera:
		update_camera(0.0, true)


func cycle_focus(step: int, snap_camera: bool = true) -> int:
	var peers := player_peers()
	if peers.is_empty():
		return focus_peer
	var idx := maxi(0, peers.find(focus_peer))
	idx = posmod(idx + step, peers.size())
	focus_peer = peers[idx]
	_focus_index = idx
	if snap_camera:
		update_camera(0.0, true)
	return focus_peer


func set_camera_mode(mode: int, snap_camera: bool = true) -> void:
	var next := clampi(mode, 0, CamMode.FLY)
	if next == CamMode.FLY and camera_mode != CamMode.FLY and _cam != null:
		# Start flying from wherever the camera is now.
		fly_pos = _cam.global_position
		var fwd := -_cam.global_transform.basis.z
		fly_yaw = atan2(-fwd.x, -fwd.z)
		fly_pitch = asin(clampf(fwd.y, -0.98, 0.98))
	camera_mode = next
	if snap_camera or _cinematic_enabled:
		update_camera(0.0, snap_camera)


## Enable or disable the directed cinematic Phantom Camera shots (Play of the
## Game, highlight clips and highlight renders). When disabled the replay
## returns to its manual camera_mode PhantomCamera3D.
func set_cinematic_enabled(enabled: bool, snap_camera: bool = false) -> void:
	if _cinematic_enabled == enabled:
		return
	_cinematic_enabled = enabled
	if _rig != null and is_instance_valid(_rig):
		_rig.reset_cinematic()
	update_camera(0.0, snap_camera)


func is_cinematic_enabled() -> bool:
	return _cinematic_enabled


## Name of the current cinematic shot ("orbit", "close", "action", "dolly")
## or "" while the manual replay camera modes are active.
func current_shot_name() -> String:
	if _rig == null or not is_instance_valid(_rig):
		return ""
	return _rig.current_shot_name()


## The Phantom Camera rig that drives the replay camera.
func camera_rig() -> ReplayCameraRig:
	return _rig


func fly_pos_hold(pos: Vector3) -> void:
	fly_pos = pos


func fly_look(relative: Vector2) -> void:
	fly_yaw -= relative.x * 0.0032
	fly_pitch = clampf(fly_pitch - relative.y * 0.0028, -1.45, 1.35)


func fly_move(input: Vector3, look: Vector2, delta: float) -> void:
	fly_yaw -= look.x * 2.4 * delta
	fly_pitch = clampf(fly_pitch - look.y * 1.8 * delta, -1.45, 1.35)
	if input.length_squared() > 1.0:
		input = input.normalized()
	var fwd_flat := Vector3(-sin(fly_yaw), 0.0, -cos(fly_yaw))
	var right := Vector3(cos(fly_yaw), 0.0, -sin(fly_yaw))
	fly_pos += (right * input.x + Vector3.UP * input.y + fwd_flat * input.z) * fly_speed * delta
	fly_pos.y = clampf(fly_pos.y, -2.0, 80.0)
	# Wide enough to explore the whole 464 m generated neighborhood.
	fly_pos.x = clampf(fly_pos.x, -260.0, 260.0)
	fly_pos.z = clampf(fly_pos.z, -260.0, 260.0)


func change_fly_speed(factor: float) -> void:
	fly_speed = clampf(fly_speed * factor, 2.0, 60.0)


func fly_snap_to_focus() -> void:
	if camera_mode != CamMode.FLY:
		return
	fly_pos = _focus_pos + Vector3(0.0, 12.0, 14.0)
	fly_yaw = 0.0
	fly_pitch = -0.55
	update_camera(0.0, true)


# -- Timeline ------------------------------------------------------------------

## Jump to time t (scrubbed by the viewer). Clears active balls and puts every
## actor at its recorded pose.
func seek(t: float) -> void:
	if replay == null:
		return
	time = clampf(t, 0.0, duration())
	_clear_balls()
	# Event cursor: the next event after the new time will be shown.
	_event_cursor = 0
	while _event_cursor < events.size() and float((events[_event_cursor] as Dictionary).get("t", 0.0)) <= time + 0.0001:
		_event_cursor += 1
	_apply_state_at(time)
	update_camera(0.0, true)


## Advance the playback by delta * speed seconds. Returns the game seconds
## advanced. Stops at the end and emits playback_finished.
func advance(delta: float) -> float:
	if replay == null or not playing:
		return 0.0
	var game_dt := minf(delta * speed, 0.25)
	var end_time := duration()
	var new_time := minf(time + game_dt, end_time)
	var step_dt := new_time - time
	if step_dt <= 0.0:
		playing = false
		playback_finished.emit()
		return 0.0
	_process_events(time, new_time)
	_advance_balls(step_dt)
	time = new_time
	_apply_state_at(time)
	if time >= end_time - 0.0001:
		time = end_time
		playing = false
		playback_finished.emit()
	return step_dt


## Fixed-step advance used by the highlight renderer (independent of real
## frame time). Does not stop at the end of the replay.
func step_fixed(game_dt: float) -> void:
	if replay == null:
		return
	var new_time := time + game_dt
	_process_events(time, new_time)
	_advance_balls(game_dt)
	time = new_time
	_apply_state_at(new_time)


func _apply_state_at(t: float) -> void:
	if replay == null or ticks.is_empty():
		if _cam != null:
			update_camera(0.0, true)
		return
	var ti := ReplayData.tick_index_at(ticks, t)
	if ti < 0:
		ti = 0
	var a: Dictionary = ticks[ti]
	var b: Dictionary = ticks[mini(ti + 1, ticks.size() - 1)]
	var ta := float(a.get("t", 0.0))
	var tb := float(b.get("t", 0.0))
	var f := 0.0 if tb <= ta else clampf((t - ta) / (tb - ta), 0.0, 1.0)
	var pa: Array = a.get("players", [])
	var pb: Array = b.get("players", [])
	var prev_positions: Dictionary = _last_tick_state
	_last_tick_state = {}
	for i in replay.players.size():
		var entry: Dictionary = replay.players[i]
		var peer := int(entry.get("peer", 1))
		if i >= pa.size():
			continue
		var sa: Dictionary = pa[i]
		var sb: Dictionary = pb[i] if i < pb.size() else sa
		var pos_a: Vector3 = sa.get("pos", Vector3.ZERO) as Vector3
		var pos_b: Vector3 = sb.get("pos", Vector3.ZERO) as Vector3
		var pos := pos_a.lerp(pos_b, f)
		var yaw_a := float(sa.get("yaw", 0.0))
		var yaw_b := float(sb.get("yaw", yaw_a))
		var yaw := lerp_angle(yaw_a, yaw_b, f)
		var jump_t := lerpf(float(sa.get("jump_t", 0.0)), float(sb.get("jump_t", 0.0)), f)
		var flags := int(sa.get("flags", 0))
		var remote := _actors.get(peer) as RemotePlayer
		if remote != null and is_instance_valid(remote):
			var prev: Vector3 = prev_positions.get(peer, pos) as Vector3
			var move_speed := 0.0
			if t > 0.0001:
				move_speed = Vector2(pos.x - prev.x, pos.z - prev.z).length() / maxf(0.016, t - float(prev_positions.get("__t", t - 0.05)))
			if absf(t - float(prev_positions.get("__t", t))) > 0.2:
				move_speed = 0.0
			remote.set_replay_pose({
				"pos": pos,
				"yaw": yaw,
				"jump_t": jump_t,
				"crouched": (flags & 1) != 0,
				"aiming": (flags & 2) != 0,
				"jumping": (flags & 4) != 0,
				"downed": (flags & 8) != 0,
				"hearts": int(sa.get("hearts", 0)),
				"move_speed": move_speed,
			})
		_last_tick_state[peer] = pos
		if peer == focus_peer:
			_focus_pos = pos
			_focus_yaw = yaw
	_last_tick_state["__t"] = t
	# Enemies (solo replays).
	var ea: Array = a.get("enemies", [])
	var eb: Array = b.get("enemies", [])
	var live_ids: Dictionary = {}
	for ei in ea.size():
		var e_a: Dictionary = ea[ei]
		var eid := int(e_a.get("id", 0))
		live_ids[eid] = true
		var epos_b: Vector3 = e_a.get("pos", Vector3.ZERO) as Vector3
		var eyaw_b := float(e_a.get("yaw", 0.0))
		for e_b_variant: Variant in eb:
			var e_b: Dictionary = e_b_variant
			if int(e_b.get("id", -1)) == eid:
				epos_b = e_b.get("pos", epos_b) as Vector3
				eyaw_b = float(e_b.get("yaw", eyaw_b))
				break
		var eremote := _spawn_enemy(eid)
		if eremote != null and is_instance_valid(eremote):
			eremote.set_replay_pose({
				"pos": (e_a.get("pos", Vector3.ZERO) as Vector3).lerp(epos_b, f),
				"yaw": lerp_angle(float(e_a.get("yaw", 0.0)), eyaw_b, f),
				"move_speed": 3.0,
			})
	for id_variant: Variant in _enemies.keys():
		var id := int(id_variant)
		if live_ids.has(id):
			continue
		var gone := _enemies.get(id) as RemotePlayer
		if gone != null and is_instance_valid(gone):
			gone.queue_free()
		_enemies.erase(id)
	if _uses_stream and _world != null:
		var z := _focus_pos.z if replay.player_index(focus_peer) >= 0 else 4.0
		_world.update_stream(z)


# -- Events and visuals --------------------------------------------------------

func _process_events(from_t: float, to_t: float) -> void:
	while _event_cursor < events.size():
		var ev: Dictionary = events[_event_cursor]
		var ev_t := float(ev.get("t", 0.0))
		if ev_t > to_t + 0.0001:
			break
		_event_cursor += 1
		if ev_t < from_t - 0.0001:
			continue
		_handle_event(ev)
		event_shown.emit(ev)


func _handle_event(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", ""))
	match kind:
		"throw":
			_spawn_event_ball(ev)
		"hit", "ko":
			var pos: Vector3 = ev.get("v", Vector3.ZERO) as Vector3
			_spawn_puff(pos + Vector3(0.0, 0.5, 0.0))
			# Remove the thrower's balls that reached the impact point.
			var thrower := int(ev.get("peer", 0))
			for i in range(_balls.size() - 1, -1, -1):
				var ball: Dictionary = _balls[i]
				if int(ball.get("owner", -1)) != thrower:
					continue
				var bpos: Vector3 = ball.get("pos", Vector3.ZERO) as Vector3
				if Vector2(bpos.x - pos.x, bpos.z - pos.z).length() < 1.6:
					_remove_ball(i)
		"capture":
			var pos: Vector3 = ev.get("v", Vector3.ZERO) as Vector3
			_spawn_puff(pos + Vector3(0.0, 0.8, 0.0), GameModes.team_color(int(ev.get("value", 0))))
		"heart":
			var pos: Vector3 = ev.get("v", Vector3.ZERO) as Vector3
			_spawn_puff(pos + Vector3(0.0, 0.4, 0.0), Color("ff8fa3"))


func _spawn_event_ball(ev: Dictionary) -> void:
	var mode_name := str(ev.get("mode", "normal"))
	var pos: Vector3 = ev.get("v", Vector3.ZERO) as Vector3
	var dir: Vector3 = ev.get("v2", Vector3(0.0, 0.0, -1.0)) as Vector3
	if dir.length() < 0.01:
		dir = Vector3(0.0, 0.0, -1.0)
	dir = dir.normalized()
	var owner_id := int(ev.get("peer", 0))
	var max_speed := float(ev.get("speed", 14.0))
	var radius := 0.2
	var color := Color("f8fbff")
	var gravity := 0.0
	var homing := false
	var speed := max_speed
	match mode_name:
		"aimed":
			radius = 0.18
			color = Color("fff8e1")
			gravity = BALL_GRAVITY
		"homing":
			radius = 0.21
			color = Color("f1e6ff")
			homing = true
			speed = maxf(HOMING_SPEED, max_speed)
		"lob":
			radius = 0.2
			color = Color("e8f4ff")
			gravity = BALL_GRAVITY
	var outline := OUTLINE_PLAYER if owner_id > 0 else OUTLINE_ENEMY
	var node := Node3D.new()
	_balls_root.add_child(node)
	node.global_position = pos
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	mesh.material = GameVisuals.mat(color, 0.42, 0.25)
	var ball_mesh := MeshInstance3D.new()
	ball_mesh.mesh = mesh
	node.add_child(ball_mesh)
	var outline_mesh := SphereMesh.new()
	outline_mesh.radius = radius * 1.13
	outline_mesh.height = radius * 2.26
	outline_mesh.radial_segments = 14
	outline_mesh.rings = 7
	outline_mesh.material = Snowball.make_outline_material(outline, 0.0)
	var outline_node := MeshInstance3D.new()
	outline_node.name = "Outline"
	outline_node.mesh = outline_mesh
	outline_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(outline_node)
	var shadow := GameVisuals.flat_shadow(_balls_root, radius * 1.35)
	shadow.top_level = true
	shadow.global_position = Vector3(pos.x, 0.03, pos.z)
	_balls.append({
		"node": node,
		"shadow": shadow,
		"pos": pos,
		"dir": dir,
		"speed": speed,
		"gravity": gravity,
		"homing": homing,
		"owner": owner_id,
		"age": 0.0,
		"life": 3.6 if mode_name == "homing" else (3.4 if mode_name == "aimed" else 2.6),
		"radius": radius,
	})


func _advance_balls(dt: float) -> void:
	for i in range(_balls.size() - 1, -1, -1):
		var ball: Dictionary = _balls[i]
		ball["age"] = float(ball["age"]) + dt
		var pos: Vector3 = ball["pos"] as Vector3
		var dir: Vector3 = ball["dir"] as Vector3
		var speed := float(ball["speed"])
		var gravity := float(ball["gravity"])
		if bool(ball["homing"]):
			var target := _nearest_target(int(ball["owner"]), pos)
			if target != null:
				var to_target := target - pos
				to_target.y = 0.0
				if to_target.length() > 0.2:
					var want := to_target.normalized()
					var flat_dir := Vector3(dir.x, 0.0, dir.z)
					flat_dir = flat_dir.normalized() if flat_dir.length() > 0.01 else want
					var angle := flat_dir.signed_angle_to(want, Vector3.UP)
					var turn := clampf(angle, -HOMING_TURN * dt, HOMING_TURN * dt)
					var new_flat := flat_dir.rotated(Vector3.UP, turn)
					dir = Vector3(new_flat.x, dir.y, new_flat.z).normalized()
		if gravity > 0.0:
			var vel := dir * speed
			vel.y -= gravity * dt
			dir = vel.normalized()
			speed = vel.length()
		pos += dir * speed * dt
		ball["pos"] = pos
		ball["dir"] = dir
		ball["speed"] = speed
		var node := ball["node"] as Node3D
		if node != null and is_instance_valid(node):
			node.global_position = pos
		var shadow := ball["shadow"] as MeshInstance3D
		if shadow != null and is_instance_valid(shadow):
			shadow.global_position = Vector3(pos.x, 0.03, pos.z)
		var dead := float(ball["age"]) >= float(ball["life"])
		if pos.y <= 0.08:
			_spawn_puff(Vector3(pos.x, 0.06, pos.z))
			dead = true
		if dead:
			_remove_ball(i)


func _remove_ball(index: int) -> void:
	if index < 0 or index >= _balls.size():
		return
	var ball: Dictionary = _balls[index]
	var node := ball.get("node") as Node3D
	if node != null and is_instance_valid(node):
		node.queue_free()
	var shadow := ball.get("shadow") as Node3D
	if shadow != null and is_instance_valid(shadow):
		shadow.queue_free()
	_balls.remove_at(index)


func _clear_balls() -> void:
	for i in range(_balls.size() - 1, -1, -1):
		_remove_ball(i)
	_balls.clear()


func _nearest_target(owner_id: int, from: Vector3) -> Vector3:
	# Homing target: the closest live player (or enemy) that is not the thrower.
	var best := Vector3.ZERO
	var best_dist := 1.0e9
	var found := false
	for peer_variant: Variant in _actors.keys():
		var peer := int(peer_variant)
		if peer == owner_id:
			continue
		var actor := _actors[peer] as RemotePlayer
		if actor == null or not is_instance_valid(actor) or actor.downed:
			continue
		var pos := actor.global_position
		var dist := Vector2(pos.x - from.x, pos.z - from.z).length()
		if dist < best_dist:
			best_dist = dist
			best = pos
			found = true
	for id_variant: Variant in _enemies.keys():
		var enemy := _enemies[id_variant] as RemotePlayer
		if enemy == null or not is_instance_valid(enemy):
			continue
		var pos := enemy.global_position
		var dist := Vector2(pos.x - from.x, pos.z - from.z).length()
		if dist < best_dist:
			best_dist = dist
			best = pos
			found = true
	return best if found else from + Vector3(0.0, 0.0, -5.0)


func _spawn_puff(pos: Vector3, color: Color = Color("f6faff")) -> void:
	var burst := CPUParticles3D.new()
	burst.name = "ReplayPuff"
	burst.amount = 16
	burst.lifetime = 0.5
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.randomness = 0.5
	burst.local_coords = false
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.gravity = Vector3(0.0, -6.0, 0.0)
	burst.initial_velocity_min = 1.6
	burst.initial_velocity_max = 4.0
	burst.scale_amount_min = 0.7
	burst.scale_amount_max = 1.5
	var puff := SphereMesh.new()
	puff.radius = 0.11
	puff.height = 0.22
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = GameVisuals.mat(color, 0.7)
	burst.mesh = puff
	burst.position = pos
	_balls_root.add_child(burst)
	burst.emitting = true
	# Free the puff by instance id so closing the viewer or the recap before
	# the timer fires never leaves a pending timer holding a freed node.
	var burst_id := burst.get_instance_id()
	var tree := get_tree()
	if tree != null:
		tree.create_timer(1.1, false).timeout.connect(func() -> void:
			if is_instance_id_valid(burst_id):
				var node: Variant = instance_from_id(burst_id)
				if node is Node:
					(node as Node).queue_free()
		)


# -- Camera --------------------------------------------------------------------

## Update the replay camera. Call every frame in the viewer / overlay. When
## snap_camera is true the camera jumps straight to its target pose (used for
## scrubbing and fixed-step video frames); otherwise it eases smoothly.
func update_camera(delta: float, snap_camera: bool = false) -> void:
	if _cam == null or _rig == null or not is_instance_valid(_rig):
		return
	var focus := _focus_pos
	var yaw := _focus_yaw
	var actor: RemotePlayer = null
	if replay != null and _actors.has(focus_peer):
		actor = _actors[focus_peer] as RemotePlayer
		if actor != null and is_instance_valid(actor):
			focus = actor.global_position
			yaw = actor.target_yaw
			_focus_pos = focus
			_focus_yaw = yaw
	# Feed the rig: the focused player, the free-fly state and every nearby
	# actor / enemy / snowball so the cinematic shots can frame the action.
	_rig.focus_pos = focus
	_rig.focus_yaw = yaw
	_rig.focus_actor = actor
	_rig.fly_pos = fly_pos
	_rig.fly_yaw = fly_yaw
	_rig.fly_pitch = fly_pitch
	_rig.action_points = _collect_action_points(focus)
	if _cinematic_enabled:
		_rig.apply_cinematic(time, snap_camera)
	else:
		_rig.apply_manual(camera_mode, delta, snap_camera)
	_has_cam = true


func _collect_action_points(focus: Vector3) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var range_sq := ReplayCameraRig.ACTION_RANGE * ReplayCameraRig.ACTION_RANGE
	for peer_variant: Variant in _actors.keys():
		var a := _actors[peer_variant] as Node3D
		if a == null or not is_instance_valid(a) or a.is_queued_for_deletion():
			continue
		var p := a.global_position
		if Vector2(p.x - focus.x, p.z - focus.z).length_squared() <= range_sq:
			pts.append(p)
	for id_variant: Variant in _enemies.keys():
		var e := _enemies[id_variant] as Node3D
		if e == null or not is_instance_valid(e) or e.is_queued_for_deletion():
			continue
		var pe := e.global_position
		if Vector2(pe.x - focus.x, pe.z - focus.z).length_squared() <= range_sq:
			pts.append(pe)
	for ball_variant: Variant in _balls:
		var ball: Dictionary = ball_variant as Dictionary
		var pb: Vector3 = ball.get("pos", Vector3.ZERO) as Vector3
		if Vector2(pb.x - focus.x, pb.z - focus.z).length_squared() <= range_sq:
			pts.append(pb)
	return pts


## Camera currently used (for tests and the viewer).
func camera() -> Camera3D:
	return _cam


## The generated neighborhood built for a procedural replay (null otherwise).
func neighborhood() -> Neighborhood:
	return _neighborhood


func focus_position() -> Vector3:
	return _focus_pos


func ball_count() -> int:
	return _balls.size()


func enemy_count() -> int:
	return _enemies.size()
