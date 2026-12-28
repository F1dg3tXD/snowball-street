class_name RemotePlayer
extends Node3D
## Another human player in a multiplayer match. Uses the same reusable
## PlayerPawn scene as the local kid, so both look and move the same in solo
## and multiplayer. Main feeds it the state that arrives over the network; this
## node smooths the position, turns the model and plays the same crouch / jump /
## aim / throw / knockout poses as the local kid, plus a floating name tag.

const JUMP_HEIGHT := 2.25
const PAWN_SCENE := preload("res://scenes/player_pawn.tscn")

var peer_id := 0
var display_name := "Player"
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var crouched := false
var aiming := false
var jumping := false
var jump_t := 0.0
var downed := false
var invuln := false
var hearts := Player.MAX_HEARTS
var team := GameModes.TEAM_NONE
var carrying := -1
var on_hill := false
var hill_points := 0.0
var move_speed := 0.0
var throw_anim := 0.0
## Palette index (sorted peer index) shared by every peer, so colours are synced.
var color_index := 0

var _pawn: PlayerPawn
var _visual: Node3D
var _shadow: MeshInstance3D
var _throw_arm: Node3D
var _held_ball: MeshInstance3D
var _name_label: Label3D
var _tag_color := Color("9fd8ff")
var _time := 0.0
var _bob_phase := 0.0
var _has_state := false
var _last_pos := Vector3.ZERO
var _last_state_msec := 0


## Call before adding to the tree. color_index is the player's sorted peer
## index (0-7), the same on every peer, and picks its unique palette.
func setup(p_peer_id: int, p_name: String, palette_index: int) -> void:
	peer_id = p_peer_id
	display_name = p_name
	color_index = palette_index
	_tag_color = GameModes.player_color(color_index).lightened(0.35)


func _ready() -> void:
	_pawn = PAWN_SCENE.instantiate() as PlayerPawn
	_pawn.name = "Pawn"
	add_child(_pawn)
	_pawn.apply_palette(color_index)
	_visual = _pawn.visual
	_shadow = _pawn.shadow
	_throw_arm = _pawn.throw_arm
	_held_ball = _pawn.held_ball
	_held_ball.visible = false

	_name_label = Label3D.new()
	_name_label.name = "NameTag"
	_name_label.text = display_name
	_name_label.font_size = 44
	_name_label.pixel_size = 0.0052
	_name_label.outline_size = 14
	_name_label.modulate = _tag_color
	_name_label.outline_modulate = Color("0b1730")
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.position = Vector3(0.0, 2.25, 0.0)
	add_child(_name_label)

	add_to_group("remote_players")
	name = "RemotePlayer_%d" % peer_id
	global_position = target_pos
	_last_pos = target_pos
	_last_state_msec = Time.get_ticks_msec()


## Main calls this whenever a state packet arrives for this peer.
func apply_state(state: Dictionary) -> void:
	var now_msec := Time.get_ticks_msec()
	var new_pos: Vector3 = state.get("pos", target_pos) as Vector3
	var elapsed := float(now_msec - _last_state_msec) / 1000.0
	if _has_state and elapsed > 0.004:
		move_speed = Vector2(new_pos.x - _last_pos.x, new_pos.z - _last_pos.z).length() / elapsed
	target_pos = new_pos
	_last_pos = new_pos
	_last_state_msec = now_msec
	target_yaw = float(state.get("yaw", target_yaw))
	crouched = bool(state.get("crouched", false))
	aiming = bool(state.get("aiming", false))
	jumping = bool(state.get("jumping", false))
	jump_t = float(state.get("jump_t", 0.0))
	downed = bool(state.get("downed", false))
	invuln = bool(state.get("invuln", false))
	hearts = int(state.get("hearts", hearts))
	on_hill = bool(state.get("on_hill", false))
	hill_points = float(state.get("hill_points", hill_points))
	var new_carrying := int(state.get("carrying", -1))
	if new_carrying != carrying:
		carrying = new_carrying
		_refresh_name_label()
	_has_state = true
	if downed:
		move_speed = 0.0
		jumping = false
		aiming = false


## Replay viewer/playback: place the kid exactly at a recorded pose. Unlike
## apply_state this snaps global_position at once (no time-based smoothing),
## so scrubbing the timeline and rendering fixed-step video frames are exact.
func set_replay_pose(pose: Dictionary) -> void:
	target_pos = pose.get("pos", target_pos) as Vector3
	global_position = target_pos
	target_yaw = float(pose.get("yaw", target_yaw))
	crouched = bool(pose.get("crouched", crouched))
	aiming = bool(pose.get("aiming", aiming))
	jumping = bool(pose.get("jumping", jumping))
	jump_t = clampf(float(pose.get("jump_t", jump_t)), 0.0, 1.0)
	downed = bool(pose.get("downed", downed))
	invuln = false
	hearts = int(pose.get("hearts", hearts))
	move_speed = float(pose.get("move_speed", move_speed))
	_last_pos = target_pos
	_last_state_msec = Time.get_ticks_msec()
	_has_state = true
	if downed:
		move_speed = 0.0
		jumping = false
		aiming = false


## Repaint the kid in one of the eight synced player palettes.
func apply_palette(index: int) -> void:
	color_index = index
	if _pawn != null:
		_pawn.apply_palette(index)
	_tag_color = GameModes.player_color(index).lightened(0.35)
	if team >= 0:
		apply_team(team)
	else:
		_refresh_name_label()


## Repaint the coat and name tag for a team mode (0 = red, 1 = blue). The hat
## and scarf keep the player's own palette colour.
func apply_team(team_id: int) -> void:
	team = team_id
	if _pawn != null:
		_pawn.apply_team(team_id)
	_tag_color = GameModes.team_color(team_id).lightened(0.4)
	_refresh_name_label()


func _refresh_name_label() -> void:
	if _name_label == null:
		return
	var text := display_name
	if carrying >= 0:
		text += "  •  %s FLAG" % GameModes.team_name(carrying)
	_name_label.text = text


func play_throw() -> void:
	throw_anim = 1.0


func is_airborne() -> bool:
	return jumping


func _process(delta: float) -> void:
	_time += delta
	if throw_anim > 0.0:
		throw_anim = maxf(0.0, throw_anim - delta / 0.28)
	if _visual == null:
		return
	if _has_state:
		var blend := 1.0 - exp(-14.0 * delta)
		global_position = global_position.lerp(target_pos, blend)
		# Fade stale walk speed when packets stop arriving.
		if float(Time.get_ticks_msec() - _last_state_msec) > 260.0:
			move_speed = lerpf(move_speed, 0.0, 1.0 - exp(-10.0 * delta))

	if _name_label != null:
		_name_label.position = Vector3(0.0, 2.25 + (0.0 if not jumping else JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)), 0.0)
		_name_label.modulate = Color("8fa3c4") if downed else _tag_color

	if downed:
		_visual.rotation.z = lerp_angle(_visual.rotation.z, 1.45, 1.0 - exp(-9.0 * delta))
		_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 1.0 - exp(-9.0 * delta))
		_visual.position.y = lerpf(_visual.position.y, 0.24, 1.0 - exp(-9.0 * delta))
		_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		_visual.visible = true
		_shadow.scale = Vector3.ONE
		_throw_arm.rotation.x = 0.0
		_held_ball.visible = false
		return

	var moving := move_speed > 0.6
	var stride := clampf(move_speed / Player.WALK_SPEED, 0.0, 1.4)
	if moving:
		_bob_phase += delta * (7.5 + stride * 3.5)
	var bob := absf(sin(_bob_phase)) * 0.055 * stride if moving else 0.0

	var target_scale := Vector3.ONE
	if crouched:
		target_scale = Vector3(1.12, 0.62, 1.12)
	_visual.scale = _visual.scale.lerp(target_scale, 1.0 - exp(-14.0 * delta))
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
	var target_lean := -0.13 * clampf(stride, 0.0, 1.0) if moving else 0.0
	if aiming:
		target_lean = -0.04
	_visual.rotation.x = lerp_angle(_visual.rotation.x, target_lean, 1.0 - exp(-10.0 * delta))
	_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))

	var jump_h := 0.0
	if jumping:
		jump_h = JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)
	_visual.position.y = jump_h + bob
	var jump_ratio := jump_h / JUMP_HEIGHT
	_shadow.scale = Vector3.ONE * (1.0 - 0.30 * jump_ratio)

	var arm_angle := 1.15 if aiming else 0.0
	if throw_anim > 0.0:
		arm_angle += 2.3 * sin((1.0 - throw_anim) * PI)
	_throw_arm.rotation.x = arm_angle
	_held_ball.visible = aiming or throw_anim > 0.45

	if invuln and not downed:
		_visual.visible = fmod(_time, 0.14) < 0.085
	else:
		_visual.visible = true
