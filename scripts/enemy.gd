class_name Enemy
extends CharacterBody3D
## Rival kid. Pops out near cover, strafes and peeks, and throws snowballs with
## slight lead prediction. Scales in HP, throw speed and throw rate per wave.
## Knocked out by player snowballs: falls over, fades and awards bonus score.

signal defeated(enemy: Enemy, pos: Vector3)
signal throw_requested(origin: Vector3, target_pos: Vector3, speed: float)

enum State { EMERGE, COMBAT, KNOCKED_OUT }

const PALETTES := [
	{"coat": Color("3a86ff"), "hat": Color("1d4ed8"), "scarf": Color("e0f2fe")},
	{"coat": Color("2ec4b6"), "hat": Color("0f766e"), "scarf": Color("fef3c7")},
	{"coat": Color("9b5de5"), "hat": Color("6d28d9"), "scarf": Color("fde68a")},
	{"coat": Color("ff9f1c"), "hat": Color("c2410c"), "scarf": Color("e0f2fe")},
]

var wave := 1
var hp := 2
var max_hp := 2
var active := true
var state: State = State.EMERGE
var anchor := Vector3.ZERO
var target: Player = null
## True in the streamed infinite lane (the kid is kept on the street bounds).
## Arena survival maps turn this off so rival kids can use the whole map.
var lane_bounds := true
## Tutorial practice target: stands still and never throws, but can be hit.
var passive := false

var _visual: Node3D
var _shadow: MeshInstance3D
var _throw_arm: Node3D
var _held_ball: MeshInstance3D
var _meshes: Array[MeshInstance3D] = []

var _palette_index := 0
var _skin_color := Color("f6c8a8")
var _time := 0.0
var _bob_phase := 0.0
var _emerge_t := 0.0
var _hit_flash := 0.0
var _throw_anim := 0.0
var _throw_timer := 1.2
var _throw_interval := 1.9
var _throw_speed := 7.5
var _move_speed := 1.3
var _strafe_phase := 0.0
var _strafe_speed := 1.5
var _strafe_radius := 1.0
var _peeking := false
var _peek_timer := 0.8
var _inaccuracy := 0.9
var _knock_t := 0.0
var _knock_side := 1.0
var _dead := false


## Call before adding the enemy to the tree.
func setup(p_wave: int, color_index: int, p_target: Player, p_anchor: Vector3, rng_seed: int) -> void:
	wave = p_wave
	_palette_index = color_index % PALETTES.size()
	_skin_color = KidVisual.SKIN_TONES[color_index % KidVisual.SKIN_TONES.size()]
	target = p_target
	anchor = p_anchor
	position = p_anchor
	max_hp = mini(6, 2 + int((wave - 1) / 2))
	hp = max_hp
	_throw_speed = minf(15.0, 7.5 + 0.55 * float(wave - 1))
	_throw_interval = maxf(0.75, 1.9 - 0.13 * float(wave - 1))
	_move_speed = minf(2.4, 1.3 + 0.10 * float(wave - 1))
	_inaccuracy = clampf(1.0 - 0.08 * float(wave - 1), 0.15, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_throw_timer = rng.randf_range(0.9, 1.5)
	_strafe_phase = rng.randf_range(0.0, TAU)
	_strafe_speed = rng.randf_range(1.2, 1.85)
	_strafe_radius = rng.randf_range(0.8, 1.25)
	_peek_timer = rng.randf_range(0.35, 0.9)


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.2
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	cs.shape = shape
	cs.position = Vector3(0.0, 0.64, 0.0)
	add_child(cs)

	var pal: Dictionary = PALETTES[_palette_index]
	var rig := KidVisual.build(self, pal["coat"] as Color, pal["hat"] as Color, pal["scarf"] as Color, _skin_color, Color("fff7ed"))
	_visual = rig["visual"] as Node3D
	_shadow = rig["shadow"] as MeshInstance3D
	_throw_arm = rig["throw_arm"] as Node3D
	_held_ball = rig["held_snowball"] as MeshInstance3D
	_meshes = rig["meshes"] as Array[MeshInstance3D]
	_visual.scale = Vector3.ONE * 0.15
	_shadow.scale = Vector3.ONE * 0.15
	_held_ball.visible = false


func is_knocked_out() -> bool:
	return state == State.KNOCKED_OUT or not active


## Turn this rival kid into a still practice target for the tutorial. It does
## not move or throw, but it can be hit and knocked out like any other kid.
## Call after the node is in the tree.
func make_target(target_hp: int = 1) -> void:
	passive = true
	state = State.COMBAT
	_emerge_t = 1.0
	max_hp = target_hp
	hp = target_hp
	_throw_timer = 1.0e9
	velocity = Vector3.ZERO
	if _visual != null and is_instance_valid(_visual):
		_visual.scale = Vector3.ONE
	if _shadow != null and is_instance_valid(_shadow):
		_shadow.scale = Vector3.ONE
	if _held_ball != null and is_instance_valid(_held_ball):
		_held_ball.visible = false


## Remove this enemy at once for a restart or when it falls behind the player.
func despawn() -> void:
	active = false
	state = State.KNOCKED_OUT
	_dead = true
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	_held_ball.visible = false
	queue_free()


func _physics_process(delta: float) -> void:
	_time += delta
	if state == State.KNOCKED_OUT:
		_update_knockout(delta)
		return
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if _throw_anim > 0.0:
		_throw_anim = maxf(0.0, _throw_anim - delta / 0.30)

	if not active:
		velocity = Vector3.ZERO
		_animate(delta, false)
		return

	if passive:
		# Tutorial practice target: face the player, never move or throw.
		velocity = Vector3.ZERO
		_animate(delta, false)
		return

	if state == State.EMERGE:
		_emerge_t = minf(1.0, _emerge_t + delta / 0.45)
		velocity = Vector3.ZERO
		_animate(delta, false)
		if _emerge_t >= 1.0:
			state = State.COMBAT
		return

	# Combat: strafe around the chosen cover anchor and peek toward the player.
	_peek_timer -= delta
	if _peek_timer <= 0.0:
		_peeking = not _peeking
		_peek_timer = randf_range(1.3, 2.3) if _peeking else randf_range(1.0, 1.8)

	var desired := Vector3(
		anchor.x + sin(_time * _strafe_speed + _strafe_phase) * _strafe_radius,
		0.0,
		anchor.z + (0.75 if _peeking else 0.0)
	)
	var to_desired := Vector3(desired.x - global_position.x, 0.0, desired.z - global_position.z)
	var moving := to_desired.length() > 0.08
	if moving:
		velocity = to_desired.limit_length(1.0) * _move_speed
	else:
		velocity = Vector3.ZERO
	move_and_slide()
	if lane_bounds:
		global_position.x = clampf(global_position.x, -6.2, 6.2)
		global_position.z = clampf(global_position.z, anchor.z - 2.4, anchor.z + 2.0)

	if target != null and is_instance_valid(target) and target.active:
		_throw_timer -= delta
		if _throw_timer <= 0.0:
			_throw_timer = _throw_interval * randf_range(0.85, 1.15)
			var can_throw := global_position.z < target.global_position.z - 4.0
			if not lane_bounds:
				# Arena survival: rival kids cover the whole map and throw at
				# the player from any direction within range.
				var flat_dist := Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
				can_throw = flat_dist < 26.0
			if can_throw:
				_throw_at_player()

	_animate(delta, moving)


func _throw_at_player() -> void:
	_throw_anim = 1.0
	# The snowball leaves the rival kid's actual hand (the held snowball node);
	# Main turns the throw into a lob arc so it can clear the kid's own cover.
	var origin := global_position + Vector3(0.0, 0.5, 0.0)
	if _held_ball != null and is_instance_valid(_held_ball):
		origin = _held_ball.global_position
	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var lead_t := clampf((dist / maxf(_throw_speed, 1.0)) * 0.55, 0.0, 0.7)
	var aim := target.global_position + target.current_velocity * lead_t
	aim.x += randf_range(-_inaccuracy, _inaccuracy)
	aim.z += randf_range(-_inaccuracy, _inaccuracy) * 0.6
	throw_requested.emit(origin, aim, _throw_speed)


## Returns true if the snowball connected (even when it knocks the enemy out).
func take_hit(damage: int, dir: Vector3) -> bool:
	if state == State.KNOCKED_OUT or not active:
		return false
	hp -= damage
	_hit_flash = 0.14
	if hp <= 0:
		_knock_out(dir)
	return true


func _knock_out(dir: Vector3) -> void:
	state = State.KNOCKED_OUT
	active = false
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_held_ball.visible = false
	_knock_t = 0.0
	_knock_side = 1.0 if dir.x >= 0.0 else -1.0
	_visual.rotation.x = 0.0
	_visual.position = Vector3.ZERO
	_visual.scale = Vector3.ONE
	defeated.emit(self, global_position)


func _update_knockout(delta: float) -> void:
	_knock_t += delta
	var p := clampf(_knock_t / 0.9, 0.0, 1.0)
	_visual.rotation.z = lerp(0.0, 1.5 * _knock_side, ease(p, 0.45))
	_visual.position.y = 0.0
	var fade := clampf((_knock_t - 0.35) / 0.55, 0.0, 1.0)
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.transparency = fade
	if is_instance_valid(_shadow):
		_shadow.scale = Vector3.ONE * (1.0 - 0.7 * p)
	if _knock_t >= 1.05 and not _dead:
		_dead = true
		queue_free()


func _animate(delta: float, moving: bool) -> void:
	# Face the player (or up-street while emerging with no target).
	var target_yaw := 0.0
	if target != null and is_instance_valid(target):
		var to_p := target.global_position - global_position
		to_p.y = 0.0
		if to_p.length() > 0.1:
			target_yaw = atan2(-to_p.x, -to_p.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-10.0 * delta))

	if state == State.EMERGE:
		var s: float = clampf(lerpf(0.15, 1.0, float(ease(_emerge_t, 0.35))), 0.0, 1.0)
		_visual.scale = Vector3(s, s, s)
		_shadow.scale = Vector3(s, s, s)
		_throw_arm.rotation.x = 0.0
		_held_ball.visible = false
		return

	var stride := clampf(Vector3(velocity.x, 0.0, velocity.z).length() / 1.5, 0.0, 1.0) if moving else 0.0
	if moving:
		_bob_phase += delta * 7.0
	var bob := absf(sin(_bob_phase)) * 0.05 * stride if moving else 0.0
	_visual.position.y = bob
	_visual.rotation.x = lerp_angle(_visual.rotation.x, -0.08 * stride, 1.0 - exp(-8.0 * delta))

	if _hit_flash > 0.0:
		_visual.scale = Vector3(1.14, 0.88, 1.14)
	else:
		_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-18.0 * delta))
	_shadow.scale = Vector3.ONE

	var arm_angle := 0.55 if _peeking else 0.0
	if _throw_anim > 0.0:
		arm_angle += 2.2 * sin((1.0 - _throw_anim) * PI)
	_throw_arm.rotation.x = arm_angle
	_held_ball.visible = _throw_anim > 0.35 or (_peeking and _throw_timer < 0.55)
