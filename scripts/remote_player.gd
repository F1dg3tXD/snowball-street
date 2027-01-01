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
## Worn shield from "Do U Lift" ("" = none, "trashcan" or "box").
var shield := ""
var on_hill := false
var hill_points := 0.0
var move_speed := 0.0
var throw_anim := 0.0
## Palette index (sorted peer index) shared by every peer, so colours are synced.
var color_index := 0
## A downed remote kid ragdolls on every screen. Replay actors turn this off so
## scrubbing the timeline always shows the same Knockout clip.
var ragdoll_enabled := true

var _pawn: PlayerPawn
var _visual: Node3D
var _shadow: MeshInstance3D
var _held_ball: MeshInstance3D
var _name_label: Label3D
var _tag_color := Color("9fd8ff")
var _time := 0.0
var _was_jumping := false
var _ragdoll_down := false
var _has_state := false
var _last_pos := Vector3.ZERO
var _last_state_msec := 0
var _ally_light: OmniLight3D = null
var _shield_visual: Node3D
var _shield_trash: Node3D
var _shield_box: Node3D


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

	# Friendly human players are allies: green glow under the kid.
	_ally_light = OmniLight3D.new()
	_ally_light.name = "AllyLight"
	_ally_light.light_color = StoryNpc.ALLY_LIGHT_COLOR
	_ally_light.light_energy = 1.15
	_ally_light.omni_range = 4.4
	_ally_light.position = Vector3(0.0, 1.2, 0.0)
	add_child(_ally_light)

	# Worn shield visuals follow the remote kid model, like the local kid.
	_shield_visual = Node3D.new()
	_shield_visual.name = "WornShield"
	_shield_visual.position = Vector3(0.0, 0.92, 0.0)
	_shield_visual.visible = false
	_visual.add_child(_shield_visual)
	_shield_trash = Node3D.new()
	_shield_trash.name = "WornTrashcan"
	_shield_trash.scale = Vector3(0.82, 0.62, 0.82)
	_shield_trash.position = Vector3(0.0, -0.34, 0.0)
	_shield_trash.visible = false
	_shield_visual.add_child(_shield_trash)
	PhysicsProp.add_trashcan_visual(_shield_trash)
	_shield_box = Node3D.new()
	_shield_box.name = "WornBox"
	_shield_box.scale = Vector3(0.88, 0.82, 0.88)
	_shield_box.position = Vector3(0.0, -0.54, 0.0)
	_shield_box.visible = false
	_shield_visual.add_child(_shield_box)
	PhysicsProp.add_box_visual(_shield_box)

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
	var new_shield := str(state.get("shield", shield))
	if new_shield != shield:
		shield = new_shield
		_refresh_shield_visual()
	_has_state = true
	if downed:
		move_speed = 0.0
		jumping = false
		aiming = false


func _refresh_shield_visual() -> void:
	if _shield_visual == null:
		return
	_shield_visual.visible = shield != "" and not downed
	if _shield_trash != null:
		_shield_trash.visible = shield == "trashcan"
	if _shield_box != null:
		_shield_box.visible = shield == "box"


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
	shield = ""
	_refresh_shield_visual()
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


func ally_light() -> OmniLight3D:
	return _ally_light


func play_throw() -> void:
	throw_anim = 1.0
	if _pawn != null:
		_pawn.play_throw()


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

	if _shield_visual != null:
		_shield_visual.visible = shield != "" and not downed

	if downed:
		_visual.visible = true
		_held_ball.visible = false
		_was_jumping = false
		if ragdoll_enabled:
			# Go limp: the ragdoll falls backward; the shadow and the name tag
			# follow the tumbling body.
			if not _ragdoll_down:
				_ragdoll_down = true
				_visual.scale = Vector3.ONE
				_visual.position = Vector3.ZERO
				_visual.rotation.x = 0.0
				_visual.rotation.z = 0.0
				_start_down_ragdoll()
			var hip := _pawn.ragdoll_hip_position()
			if is_instance_valid(_shadow):
				_shadow.global_position = Vector3(hip.x, _shadow.global_position.y, hip.z)
				_shadow.scale = Vector3.ONE
			if _name_label != null:
				_name_label.position = Vector3(hip.x - global_position.x, hip.y - global_position.y + 0.45, hip.z - global_position.z)
			return
		# Replay actors keep the Knockout clip so seeking is deterministic.
		_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, 1.0 - exp(-9.0 * delta))
		_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 1.0 - exp(-9.0 * delta))
		_visual.position.y = lerpf(_visual.position.y, 0.0, 1.0 - exp(-9.0 * delta))
		_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		_shadow.scale = Vector3.ONE
		_pawn.drive_anim(0.0, 0.0, 0.0)
		_pawn.set_knockout(1.0)
		return

	if _ragdoll_down:
		# Back up: stop the ragdoll and hand the skeleton to the blend tree.
		# Keep the facing yaw; the normal path below turns toward target_yaw.
		_ragdoll_down = false
		_pawn.stop_ragdoll()
		_visual.position = Vector3.ZERO
		_visual.rotation.x = 0.0
		_visual.rotation.z = 0.0
		_visual.scale = Vector3.ONE
		_shadow.position = Vector3(0.0, 0.03, 0.0)
		_shadow.scale = Vector3.ONE

	# The Jump one-shot fires when the jump state arrives.
	if jumping and not _was_jumping:
		_pawn.play_jump()
	_was_jumping = jumping

	var moving := move_speed > 0.6
	var stride := clampf(move_speed / Player.WALK_SPEED, 0.0, 1.4)
	var move_amount := clampf(move_speed / Player.RUN_SPEED, 0.0, 1.0) * 1.15 if moving else 0.0
	_pawn.drive_anim_smooth(clampf(move_amount, 0.0, 1.0), 1.0 if crouched else 0.0, 1.0 if aiming else 0.0, delta)
	_pawn.set_knockout(0.0)

	_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-14.0 * delta))
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
	var target_lean := -0.04 * clampf(stride, 0.0, 1.0) if moving else 0.0
	if aiming:
		target_lean = -0.02
	_visual.rotation.x = lerp_angle(_visual.rotation.x, target_lean, 1.0 - exp(-10.0 * delta))
	_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))

	var jump_h := 0.0
	if jumping:
		jump_h = JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)
	_visual.position.y = jump_h
	var jump_ratio := jump_h / JUMP_HEIGHT
	_shadow.scale = Vector3.ONE * (1.0 - 0.30 * jump_ratio)

	_held_ball.visible = aiming or throw_anim > 0.45

	if invuln and not downed:
		_visual.visible = fmod(_time, 0.14) < 0.085
	else:
		_visual.visible = true


## Local ragdoll launch for a downed remote kid. The knock direction is not
## sent over the network, so the kid always falls backward.
func _start_down_ragdoll() -> void:
	if _pawn == null:
		return
	var yaw := _visual.rotation.y
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var launch := KidRagdoll.knock_launch(Vector3.ZERO, -forward, KidRagdoll.REMOTE_KNOCK_SPEED, KidRagdoll.REMOTE_KNOCK_LIFT)
	_pawn.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
