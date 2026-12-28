class_name Player
extends CharacterBody3D
## The red-coat kid. The whole control scheme runs through two ButtonDetector
## state machines (A and B) plus the D-pad and the Start/Select keys handled by
## main.gd. See input_state_machine.gd for the tap / double-tap / hold rules.
##
## B: tap = normal throw, double-tap = homing throw (with cooldown), hold = aim
## and release = aimed throw. While aiming, D-pad left/right looks and D-pad
## up/down tilts the aim pitch so the aimed throw flies in an arc over cover
## (solo and multiplayer both use the over-the-shoulder camera). Holding A
## while aiming switches to strafe mode: D-pad left/right sidesteps the kid and
## D-pad up/down changes the arc travel distance (where the lob lands), so the
## throw becomes a lob to that spot. The kid does not run, crouch or jump while
## B is held.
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
const AIM_DISTANCE_MIN := 4.0
const AIM_DISTANCE_MAX := 30.0
const AIM_DISTANCE_DEFAULT := 14.0
## Metres per second the A + B arc distance grows or shrinks while held.
const AIM_DISTANCE_RATE := 11.0
const RESPAWN_INVULN := 2.6
const PAWN_SCENE := preload("res://scenes/player_pawn.tscn")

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
## A + B strafe mode: how many metres ahead the lobbed snowball lands. D-pad
## up/down changes this while A and B are both held.
var aim_distance := AIM_DISTANCE_DEFAULT
## True when A is held while aiming (sidestep left/right and arc distance).
var strafe_holding := false
## Solo: a hit grants 1.7 s of invulnerability. Multiplayer turns this off so
## only a respawn (spawn protection) is invulnerable.
var hit_grants_invuln := true
## Palette index picked from the sorted peer index (0-7).
var color_index := 0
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
## The camera that drives the over-the-shoulder look while B is held (solo
## and multiplayer). Main wires it to the match camera.
var aim_camera: FollowCamera = null

var _pawn: PlayerPawn
var _visual: Node3D
var _shadow: MeshInstance3D
var _throw_arm: Node3D
var _held_ball: MeshInstance3D
var _cover_label: Label3D
var _aim_dots: Array[MeshInstance3D] = []

var _det_a := ButtonDetector.new()
var _det_b := ButtonDetector.new()
## True after B ends the aim while A is still held (A was used for strafing or
## the lob distance): the rest of that A press is ignored, so letting go of A
## does not count as an A tap that toggles crouch.
var _a_swallow := false
var _time := 0.0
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

	# The kid model is the reusable PlayerPawn scene (same pawn as remotes).
	_pawn = PAWN_SCENE.instantiate() as PlayerPawn
	_pawn.name = "Pawn"
	add_child(_pawn)
	_visual = _pawn.visual
	_shadow = _pawn.shadow
	_throw_arm = _pawn.throw_arm
	_held_ball = _pawn.held_ball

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
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	_a_swallow = false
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
		aim_distance = AIM_DISTANCE_DEFAULT
		strafe_holding = false
		_a_swallow = false
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO
		_det_a.reset()
		_det_b.reset()
		if aim_camera != null and is_instance_valid(aim_camera):
			aim_camera.set_strafe_active(false)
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
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	if aim_camera != null and is_instance_valid(aim_camera):
		aim_camera.set_strafe_active(false)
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
	if _visual != null:
		_visual.rotation.y = atan2(-facing.x, -facing.z)


## Where a thrown snowball leaves the kid: the snowball in the throw hand.
func hand_position() -> Vector3:
	if _held_ball != null and is_instance_valid(_held_ball):
		return _held_ball.global_position
	return global_position + Vector3(0.0, 0.95, 0.0) + facing * 0.35


## Repaint the kid in one of the eight player palettes (sorted peer index).
func apply_player_color(index: int) -> void:
	color_index = index
	if _pawn != null:
		_pawn.apply_palette(index)


## Repaint the coat for a team mode (0 = red, 1 = blue). The hat and scarf keep
## the player's own palette colour so teammates still look different.
func apply_team_color(team: int) -> void:
	if _pawn == null or team < 0:
		return
	_pawn.apply_team(team)


## Launch direction for a lobbed throw from `from_height` metres that lands
## `distance` metres ahead along flat_dir, at the aimed-throw speed under the
## aim gravity. Returns the low arc direction.
static func arc_direction(flat_dir: Vector3, distance: float, from_height: float) -> Vector3:
	var flat := Vector3(flat_dir.x, 0.0, flat_dir.z)
	if flat.length() < 0.01:
		flat = Vector3(0.0, 0.0, -1.0)
	flat = flat.normalized()
	var d := clampf(distance, 0.5, 60.0)
	var v2 := AIMED_THROW_SPEED * AIMED_THROW_SPEED
	var h := maxf(0.0, from_height)
	var disc := v2 * v2 - AIM_GRAVITY * (AIM_GRAVITY * d * d - 2.0 * h * v2)
	var tan_theta := (v2 - sqrt(maxf(0.0, disc))) / (AIM_GRAVITY * d)
	var theta := atan(tan_theta)
	return (flat * cos(theta) + Vector3.UP * sin(theta)).normalized()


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
	invuln_time = RESPAWN_INVULN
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
	var a_phys := can_control and Input.is_action_pressed("button_a")
	if _a_swallow and not a_phys:
		_a_swallow = false
	var a_down := a_phys and not aiming and not _a_swallow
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
	# Hold B + A: left/right sidesteps and up/down changes the arc distance.
	if can_control and aiming:
		strafe_holding = Input.is_action_pressed("button_a")
		if not strafe_holding:
			# Back to plain B aiming: the next A + B mode starts at the default distance.
			aim_distance = AIM_DISTANCE_DEFAULT
		if aim_camera != null and is_instance_valid(aim_camera):
			# Over-the-shoulder aim (solo and multiplayer): the camera look sets
			# the aim direction. In strafe mode left/right is locked by the
			# camera and up/down changes the lob distance instead of the pitch.
			aim_camera.set_strafe_active(strafe_holding)
			aim_pitch = aim_camera.get_aim_pitch()
			if strafe_holding:
				if absf(raw_input.y) > 0.2:
					aim_distance = clampf(aim_distance + (-raw_input.y) * AIM_DISTANCE_RATE * delta, AIM_DISTANCE_MIN, AIM_DISTANCE_MAX)
				var cam_flat := aim_camera.get_aim_forward_flat()
				if cam_flat.length() > 0.01:
					facing = cam_flat.normalized()
				aim_dir = arc_direction(facing, aim_distance, hand_position().y)
			else:
				aim_dir = aim_camera.get_aim_forward()
				var flat := Vector3(aim_dir.x, 0.0, aim_dir.z)
				facing = flat.normalized() if flat.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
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
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	aim_dir = facing
	aiming_changed.emit(true)


func _on_b_hold_ended() -> void:
	if not aiming:
		return
	aiming = false
	# A may still be held from strafing or lobbing: swallow that press until
	# the button is let go so it cannot toggle crouch.
	if Input.is_action_pressed("button_a"):
		_a_swallow = true
		aim_distance = AIM_DISTANCE_DEFAULT
	aiming_changed.emit(false)
	# The hold itself is the pacing (>= 0.28 s), so a completed aim release must
	# always throw, even if another throw cooldown is still running.
	throw_cooldown = 0.0
	_throw("aimed")
	aim_pitch = 0.0
	aim_distance = AIM_DISTANCE_DEFAULT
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
		# Aimed throws fly in an arc. B alone uses the looked pitch; B + A
		# lobs the ball to the selected arc distance along the facing line.
		if strafe_holding:
			dir = arc_direction(facing, aim_distance, hand_position().y)
		else:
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
## by cover, was invulnerable (after a hit in solo, or spawn protection after a
## multiplayer respawn), was airborne, or is inactive.
func take_hit(amount: int = 1) -> bool:
	if not active or downed or invuln_time > 0.0 or is_protected() or is_airborne():
		return false
	hearts = maxi(0, hearts - amount)
	# Solo keeps the short hit invulnerability. In multiplayer only a respawn
	# grants invulnerability (spawn protection), so a hit here adds none.
	if hit_grants_invuln:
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
	# 9.8 m/s^2) starting at the hand. B alone: tilting up shows a higher, longer
	# arc. B + A: the dots trace the lob that lands at aim_distance.
	var arc_start := to_local(hand_position())
	var arc_v := aim_dir * AIMED_THROW_SPEED
	var arc_step := 0.055
	var arc_first := 0.09
	if aiming and strafe_holding:
		var vy := aim_v_y()
		var flight := (vy + sqrt(maxf(0.0, vy * vy + 2.0 * AIM_GRAVITY * maxf(0.0, arc_start.y)))) / AIM_GRAVITY
		flight = maxf(flight, 0.25)
		arc_step = flight / float(_aim_dots.size() + 1)
		arc_first = arc_step
	for i in _aim_dots.size():
		var dot := _aim_dots[i]
		var t := arc_first + float(i) * arc_step
		var arc_pos := arc_start + arc_v * t + Vector3(0.0, -0.5 * AIM_GRAVITY * t * t, 0.0)
		if active and aiming and arc_pos.y > 0.08:
			dot.visible = true
			dot.position = arc_pos
			var s := (1.0 - float(i) * 0.032) * (1.0 + 0.12 * sin(_time * 9.0 - float(i) * 0.55))
			dot.scale = Vector3.ONE * s
		else:
			dot.visible = false


func aim_v_y() -> float:
	return aim_dir.y * AIMED_THROW_SPEED
