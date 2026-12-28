class_name Player
extends CharacterBody3D
## The red-coat kid. The whole control scheme runs through two ButtonDetector
## state machines (A and B) plus the D-pad and the Start/Select keys handled by
## main.gd. See input_state_machine.gd for the tap / double-tap / hold rules.
##
## B: tap = normal throw, double-tap = homing throw (with cooldown), hold = aim
## and release = aimed throw. While aiming, D-pad left/right looks (turns the
## view in solo; turns the kid in the top-down multiplayer view) and D-pad
## up/down tilts the aim pitch so the aimed throw flies in an arc over cover.
## Holding A while aiming switches to strafe mode: D-pad left/right moves the
## kid sideways and up/down keeps tilting the aim. The kid does not run, crouch
## or jump while B is held.
##
## Every snowball leaves from the kid's actual hand (the held-snowball node),
## never from a fixed point above the feet, so cover in front of the kid stops
## the throw unless the aim arc is high enough to clear it.

signal throw_requested(direction: Vector3, mode: String, origin: Vector3)
signal aiming_changed(aiming: bool)
signal homing_denied
signal jumped
signal crouched_changed(crouched: bool)
signal hit_taken(hearts_left: int)
signal cover_changed(in_cover: bool)

const WALK_SPEED := 6.2
const RUN_SPEED := 9.5
const CROUCH_SPEED := 3.3
const JUMP_DURATION := 0.72
const JUMP_HEIGHT := 2.25
const COVER_RANGE := 1.15
const MAX_HEARTS := 5
const START_POS := Vector3(0.0, 0.0, 4.0)
const AIM_DOT_COUNT := 14
const HOMING_COOLDOWN := 6.0
const AIMED_THROW_SPEED := 18.0
const AIM_GRAVITY := 9.8
const AIM_STRAFE_SPEED := 4.2
const AIM_PITCH_MIN := -0.45
const AIM_PITCH_MAX := 1.05
const TOPDOWN_TURN_RATE := 2.4
const TOPDOWN_PITCH_RATE := 1.2

var active := false
var hearts := MAX_HEARTS
var crouched := false
var running := false
var aiming := false
var downed := false
var facing := Vector3(0.0, 0.0, -1.0)
var aim_dir := Vector3(0.0, 0.0, -1.0)
## Up/down aim pitch in radians (positive aims up).
var aim_pitch := 0.0
## True when A is held while aiming (strafe left/right instead of look only).
var strafe_holding := false
## True in the streamed infinite lane: the kid stays inside the street bounds.
## Arena maps use their own walls, so the clamp is off there.
var lane_bounds := true
var in_cover := false
var invuln_time := 0.0
var jumping := false
var jump_t := 0.0
var throw_cooldown := 0.0
var homing_cooldown := 0.0
var last_throw_mode := ""
var current_velocity := Vector3.ZERO
## True in solo: hold B uses the shoulder camera as the look/aim control.
var ots_aim := true
var aim_camera: FollowCamera = null

var _visual: Node3D
var _shadow: MeshInstance3D
var _throw_arm: Node3D
var _held_ball: MeshInstance3D
var _cover_label: Label3D
var _aim_dots: Array[MeshInstance3D] = []

var _det_a := ButtonDetector.new()
var _det_b := ButtonDetector.new()
var _time := 0.0
var _td_yaw := 0.0
var _throw_anim := 0.0
var _bob_phase := 0.0
var _land_squash := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.25
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	cs.shape = shape
	cs.position = Vector3(0.0, 0.66, 0.0)
	add_child(cs)

	var rig := KidVisual.build(self, Color("e63946"), Color("b5172b"), Color("ffd166"), KidVisual.SKIN_TONES[0], Color("fff4e6"))
	_visual = rig["visual"] as Node3D
	_shadow = rig["shadow"] as MeshInstance3D
	_throw_arm = rig["throw_arm"] as Node3D
	_held_ball = rig["held_snowball"] as MeshInstance3D

	_cover_label = Label3D.new()
	_cover_label.name = "CoverLabel"
	_cover_label.text = "IN COVER"
	_cover_label.font_size = 46
	_cover_label.pixel_size = 0.0058
	_cover_label.outline_size = 14
	_cover_label.modulate = Color("8dffb8")
	_cover_label.outline_modulate = Color("0f2a22")
	_cover_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cover_label.no_depth_test = true
	_cover_label.position = Vector3(0.0, 2.45, 0.0)
	_cover_label.visible = false
	add_child(_cover_label)

	# Dotted aim trajectory: bright yellow dots floating just above the street.
	var dot_mat := GameVisuals.mat(Color("ffb703"), 0.35, 1.1)
	for i in AIM_DOT_COUNT:
		var dot := GameVisuals.sphere(self, 0.10, Vector3.ZERO, Color("ffb703"), Vector3.ONE, "AimDot%02d" % i)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.material_override = dot_mat
		dot.visible = false
		_aim_dots.append(dot)

	# A button: tap = crouch toggle, double-tap = jump, hold = run.
	_det_a.tapped.connect(_on_a_tapped)
	_det_a.double_tapped.connect(_on_a_double_tapped)
	_det_a.hold_started.connect(_on_a_hold_started)
	_det_a.hold_ended.connect(_on_a_hold_ended)
	# B button: tap = throw, double-tap = homing throw, hold = aim.
	_det_b.tapped.connect(_on_b_tapped)
	_det_b.double_tapped.connect(_on_b_double_tapped)
	_det_b.hold_started.connect(_on_b_hold_started)
	_det_b.hold_ended.connect(_on_b_hold_ended)

	reset_state()


func reset_state() -> void:
	hearts = MAX_HEARTS
	crouched = false
	running = false
	downed = false
	if aiming:
		aiming = false
		aiming_changed.emit(false)
	facing = Vector3(0.0, 0.0, -1.0)
	aim_dir = facing
	aim_pitch = 0.0
	strafe_holding = false
	_td_yaw = 0.0
	in_cover = false
	invuln_time = 0.0
	jumping = false
	jump_t = 0.0
	throw_cooldown = 0.0
	homing_cooldown = 0.0
	last_throw_mode = ""
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_throw_anim = 0.0
	_land_squash = 0.0
	_bob_phase = 0.0
	_det_a.reset()
	_det_b.reset()
	position = START_POS
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	_visual.scale = Vector3.ONE
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE
	_throw_arm.rotation.x = 0.0
	_held_ball.visible = false
	_cover_label.visible = false
	for dot in _aim_dots:
		dot.visible = false


func set_active(value: bool) -> void:
	active = value
	if not value:
		running = false
		if aiming:
			aiming = false
			aiming_changed.emit(false)
		crouched = false
		in_cover = false
		aim_pitch = 0.0
		strafe_holding = false
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO
		_det_a.reset()
		_det_b.reset()
		_held_ball.visible = false
		_cover_label.visible = false
		for dot in _aim_dots:
			dot.visible = false


## Clear held-button state when the pause menu opens, so a release while the
## menu is up cannot fire a stale tap or aim-throw after resume.
func on_game_paused() -> void:
	_det_a.reset()
	_det_b.reset()
	running = false
	if aiming:
		aiming = false
		aiming_changed.emit(false)
	aim_pitch = 0.0
	strafe_holding = false
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_held_ball.visible = false
	for dot in _aim_dots:
		dot.visible = false


## Put the kid at a spawn point and face a direction (arena maps, restarts).
func set_spawn(pos: Vector3, look_dir: Vector3) -> void:
	position = pos
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	var flat := Vector3(look_dir.x, 0.0, look_dir.z)
	facing = flat.normalized() if flat.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
	aim_dir = facing
	_td_yaw = atan2(-facing.x, -facing.z)
	if _visual != null:
		_visual.rotation.y = _td_yaw


## Where a thrown snowball leaves the kid: the snowball in the throw hand.
func hand_position() -> Vector3:
	if _held_ball != null and is_instance_valid(_held_ball):
		return _held_ball.global_position
	return global_position + Vector3(0.0, 0.95, 0.0) + facing * 0.35


## Repaint the coat for a team mode (0 = red, 1 = blue).
func apply_team_color(team: int) -> void:
	if _visual == null or team < 0:
		return
	var coat_mat := GameVisuals.mat(GameModes.team_color(team), 0.82)
	for path: String in ["Body", "ThrowArm/RightSleeve", "LeftArm/LeftSleeve"]:
		var mi := _visual.get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.material_override = coat_mat


## Restore hearts from a health pickup. Returns the number of hearts gained.
func heal(amount: int) -> int:
	var before := hearts
	hearts = mini(MAX_HEARTS, hearts + amount)
	return hearts - before


func is_airborne() -> bool:
	return jumping


func is_protected() -> bool:
	return active and crouched and in_cover


## Bring a downed multiplayer player back with full hearts.
func revive() -> void:
	hearts = MAX_HEARTS
	downed = false
	invuln_time = 2.6
	active = true
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_det_a.reset()
	_det_b.reset()


func _physics_process(delta: float) -> void:
	_time += delta
	if throw_cooldown > 0.0:
		throw_cooldown = maxf(0.0, throw_cooldown - delta)
	if homing_cooldown > 0.0:
		homing_cooldown = maxf(0.0, homing_cooldown - delta)
	if invuln_time > 0.0:
		invuln_time = maxf(0.0, invuln_time - delta)
	if _throw_anim > 0.0:
		_throw_anim = maxf(0.0, _throw_anim - delta / 0.28)

	# Feed both button state machines every frame, even when inactive, so a
	# button held across a pause/restart cannot fire a stale tap or hold.
	# While B-aiming, A is the strafe switch, so A's tap/hold actions pause.
	var can_control := active and not downed
	var a_down := can_control and not aiming and Input.is_action_pressed("button_a")
	var b_down := can_control and Input.is_action_pressed("button_b")
	_det_a.update(a_down, delta)
	_det_b.update(b_down, delta)

	var raw_input := Vector2.ZERO
	if can_control:
		raw_input.x = Input.get_action_strength("dpad_right") - Input.get_action_strength("dpad_left")
		raw_input.y = Input.get_action_strength("dpad_down") - Input.get_action_strength("dpad_up")
	var move_vec := Vector3(raw_input.x, 0.0, raw_input.y)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()

	# Aiming. Hold B alone: look only (left/right turns, up/down tilts the aim).
	# Hold B + A: strafe left/right with left/right while up/down tilts the aim.
	if can_control and aiming:
		strafe_holding = Input.is_action_pressed("button_a")
		if ots_aim and aim_camera != null and is_instance_valid(aim_camera):
			# Solo over-the-shoulder aim: the camera look sets the aim direction.
			aim_camera.set_strafe_active(strafe_holding)
			aim_dir = aim_camera.get_aim_forward()
			aim_pitch = aim_camera.get_aim_pitch()
			var flat := Vector3(aim_dir.x, 0.0, aim_dir.z)
			facing = flat.normalized() if flat.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
		else:
			_update_aim_topdown(raw_input, delta)
		if strafe_holding:
			var right := facing.cross(Vector3.UP)
			move_vec = right * raw_input.x
			if move_vec.length() > 1.0:
				move_vec = move_vec.normalized()
		else:
			move_vec = Vector3.ZERO
	elif not aiming:
		strafe_holding = false
		if aim_camera != null and is_instance_valid(aim_camera):
			aim_camera.set_strafe_active(false)

	# Jump arc timer: the visual jumps while the physics body stays grounded,
	# so cover still blocks movement and the shadow stays on the street.
	if jumping:
		jump_t += delta / JUMP_DURATION
		if jump_t >= 1.0:
			jump_t = 1.0
			jumping = false
			_land_squash = 1.0

	var speed := WALK_SPEED
	if aiming:
		speed = AIM_STRAFE_SPEED
	elif crouched and not jumping:
		speed = CROUCH_SPEED
	elif running and not crouched:
		speed = RUN_SPEED
	elif jumping and running:
		speed = RUN_SPEED

	if can_control:
		velocity = Vector3(move_vec.x * speed, 0.0, move_vec.z * speed)
		move_and_slide()
		if lane_bounds:
			global_position.x = clampf(global_position.x, -6.45, 6.45)
			global_position.z = minf(global_position.z, 12.0)
		if move_vec.length() > 0.01:
			if not aiming:
				facing = Vector3(move_vec.x, 0.0, move_vec.z).normalized()
				aim_dir = facing
			current_velocity = Vector3(velocity.x, 0.0, velocity.z)
		else:
			current_velocity = Vector3.ZERO
	else:
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO

	_update_cover_status()
	_animate(delta)


## Top-down aiming (multiplayer): D-pad left/right turns the kid, up/down tilts
## the aim, and A + left/right strafes without turning. _td_yaw follows the
## same convention as the shoulder camera: 0 looks toward -Z.
func _update_aim_topdown(raw_input: Vector2, delta: float) -> void:
	if not strafe_holding and absf(raw_input.x) > 0.2:
		_td_yaw -= raw_input.x * TOPDOWN_TURN_RATE * delta
	if absf(raw_input.y) > 0.2:
		aim_pitch = clampf(aim_pitch + (-raw_input.y) * TOPDOWN_PITCH_RATE * delta, AIM_PITCH_MIN, AIM_PITCH_MAX)
	var flat := Vector3(-sin(_td_yaw), 0.0, -cos(_td_yaw))
	facing = flat
	aim_dir = (flat * cos(aim_pitch) + Vector3.UP * sin(aim_pitch)).normalized()


func _update_cover_status() -> void:
	var now_in_cover := false
	if active and crouched and not jumping and not downed:
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cover := node as Cover
			if cover == null or not cover.is_alive():
				continue
			if cover.distance_xz(global_position) <= COVER_RANGE:
				now_in_cover = true
				break
	if now_in_cover != in_cover:
		in_cover = now_in_cover
		cover_changed.emit(in_cover)


# -- A button handlers --------------------------------------------------------

func _on_a_tapped() -> void:
	if not active or jumping or downed:
		return
	crouched = not crouched
	crouched_changed.emit(crouched)


func _on_a_double_tapped() -> void:
	if not active or downed:
		return
	if crouched:
		crouched = false
		crouched_changed.emit(false)
	_start_jump()


func _on_a_hold_started() -> void:
	if not active or downed:
		return
	running = true
	if crouched:
		crouched = false
		crouched_changed.emit(false)


func _on_a_hold_ended() -> void:
	running = false


func _start_jump() -> void:
	if jumping:
		return
	jumping = true
	jump_t = 0.0
	jumped.emit()


# -- B button handlers --------------------------------------------------------

func _on_b_tapped() -> void:
	if not active or aiming or downed:
		return
	_throw("normal")


func _on_b_double_tapped() -> void:
	if not active or aiming or downed:
		return
	_throw("homing")


func _on_b_hold_started() -> void:
	if not active or jumping or downed:
		return
	aiming = true
	aim_pitch = 0.0
	strafe_holding = false
	aim_dir = facing
	_td_yaw = atan2(-facing.x, -facing.z)
	aiming_changed.emit(true)


func _on_b_hold_ended() -> void:
	if not aiming:
		return
	aiming = false
	aiming_changed.emit(false)
	# The hold itself is the pacing (>= 0.28 s), so a completed aim release must
	# always throw, even if another throw cooldown is still running.
	throw_cooldown = 0.0
	_throw("aimed")
	aim_pitch = 0.0
	strafe_holding = false
	if aim_camera != null and is_instance_valid(aim_camera):
		aim_camera.set_strafe_active(false)


func _throw(mode: String) -> void:
	if not active or downed:
		return
	var special := mode == "homing"
	if special and homing_cooldown > 0.0:
		homing_denied.emit()
		return
	if throw_cooldown > 0.0:
		# A double-tap homing shot may follow its own first normal tap at once;
		# otherwise the short cooldown (0.30 tap / 0.35 aim / 0.55 homing) gates.
		if not (special and last_throw_mode == "normal"):
			if special:
				homing_denied.emit()
			return

	var dir: Vector3
	if mode == "aimed":
		# Aimed throws keep the up/down pitch and fly in an arc.
		dir = aim_dir
		if dir.length() < 0.1:
			dir = Vector3(0.0, 0.0, -1.0)
		dir = dir.normalized()
	else:
		dir = Vector3(facing.x, 0.0, facing.z)
		if dir.length() < 0.1:
			dir = Vector3(0.0, 0.0, -1.0)
		dir = dir.normalized()

	if mode == "homing":
		homing_cooldown = HOMING_COOLDOWN
	match mode:
		"normal":
			throw_cooldown = 0.30
		"aimed":
			throw_cooldown = 0.35
		_:
			throw_cooldown = 0.55
	last_throw_mode = mode
	_throw_anim = 1.0
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length() > 0.01:
		facing = flat_dir.normalized()
	aim_dir = dir
	# Throws leave the kid's actual hand (the held snowball), not a fixed point
	# above the feet, so cover in front of the kid blocks the ball.
	throw_requested.emit(dir, mode, hand_position())


# -- Damage -------------------------------------------------------------------

## Returns true when damage was applied. False means the player was protected
## by cover, was invulnerable after a recent hit, was airborne, or is inactive.
func take_hit(amount: int = 1) -> bool:
	if not active or downed or invuln_time > 0.0 or is_protected() or is_airborne():
		return false
	hearts = maxi(0, hearts - amount)
	invuln_time = 1.7
	hit_taken.emit(hearts)
	if hearts <= 0:
		downed = true
		active = false
		running = false
		if aiming:
			aiming = false
			aiming_changed.emit(false)
		crouched = false
		aim_pitch = 0.0
		strafe_holding = false
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO
		_cover_label.visible = false
		for dot in _aim_dots:
			dot.visible = false
	return true


# -- Presentation -------------------------------------------------------------

func _animate(delta: float) -> void:
	if downed:
		# Knocked-out pose: tip over onto the snow.
		_visual.rotation.z = lerp_angle(_visual.rotation.z, 1.45, 1.0 - exp(-9.0 * delta))
		_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 1.0 - exp(-9.0 * delta))
		_visual.position.y = lerpf(_visual.position.y, 0.24, 1.0 - exp(-9.0 * delta))
		_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		_visual.visible = true
		_shadow.scale = Vector3.ONE
		_throw_arm.rotation.x = 0.0
		_held_ball.visible = false
		_cover_label.visible = false
		for dot: MeshInstance3D in _aim_dots:
			dot.visible = false
		return

	var speed_now := current_velocity.length()
	var moving := active and speed_now > 0.5
	var stride := clampf(speed_now / WALK_SPEED, 0.0, 1.4)

	# Bob while moving.
	if moving:
		_bob_phase += delta * (7.5 + stride * 3.5)
	var bob := absf(sin(_bob_phase)) * 0.055 * stride if moving else 0.0

	# Crouch squash, landing squash and a small idle breathing bounce.
	var target_scale := Vector3.ONE
	if crouched:
		target_scale = Vector3(1.12, 0.62, 1.12)
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - delta * 5.0)
		var sq := sin(_land_squash * PI) * 0.16
		target_scale.x += sq * 0.5
		target_scale.z += sq * 0.5
		target_scale.y -= sq
	if not crouched and not jumping:
		target_scale.y += sin(_time * 2.2) * 0.012
	_visual.scale = _visual.scale.lerp(target_scale, 1.0 - exp(-14.0 * delta))

	# Turn the model toward the facing direction.
	var target_yaw := atan2(-facing.x, -facing.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
	# Lean forward while moving.
	var target_lean := -0.13 * clampf(stride, 0.0, 1.0) if moving else 0.0
	if aiming:
		target_lean = -0.04
	_visual.rotation.x = lerp_angle(_visual.rotation.x, target_lean, 1.0 - exp(-10.0 * delta))
	_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))

	# Jump arc: the character rises, the ground shadow stays on the street and
	# shrinks as the kid gets higher.
	var jump_h := 0.0
	if jumping:
		jump_h = JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)
	_visual.position.y = jump_h + bob
	var jump_ratio := jump_h / JUMP_HEIGHT
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE * (1.0 - 0.30 * jump_ratio)

	# Throw arm: raised while aiming (higher with the aim pitch), swings
	# forward on release. The held snowball marks the throw hand.
	var arm_angle := (1.15 + aim_pitch * 0.55) if aiming else 0.0
	if _throw_anim > 0.0:
		arm_angle += 2.3 * sin((1.0 - _throw_anim) * PI)
	_throw_arm.rotation.x = arm_angle
	_held_ball.visible = active and (aiming or _throw_anim > 0.45)

	# Hit invulnerability blink.
	if invuln_time > 0.0 and active:
		_visual.visible = fmod(_time, 0.14) < 0.085
	else:
		_visual.visible = true

	# "IN COVER" badge floats above the crouched kid.
	_cover_label.visible = active and crouched and in_cover

	# Dotted aim arc: dots follow the real aimed-throw flight (18 m/s, gravity
	# 9.8 m/s^2), so tilting the aim up shows the ball flying higher and farther.
	var arc_start := Vector3(0.0, 1.15, 0.0)
	var arc_v := aim_dir * AIMED_THROW_SPEED
	for i in _aim_dots.size():
		var dot := _aim_dots[i]
		var t := 0.09 + float(i) * 0.055
		var arc_pos := arc_start + arc_v * t + Vector3(0.0, -0.5 * AIM_GRAVITY * t * t, 0.0)
		if active and aiming and arc_pos.y > 0.08:
			dot.visible = true
			dot.position = arc_pos
			var s := (1.0 - float(i) * 0.032) * (1.0 + 0.12 * sin(_time * 9.0 - float(i) * 0.55))
			dot.scale = Vector3.ONE * s
		else:
			dot.visible = false
