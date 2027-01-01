class_name Enemy
extends CharacterBody3D
## Rival kid. Pops out near cover, strafes and peeks, and throws snowballs with
## slight lead prediction. Scales in HP, throw speed and throw rate per wave.
## Knocked out by player snowballs: falls over, fades and awards bonus score.

signal defeated(enemy: Enemy, pos: Vector3)
signal throw_requested(origin: Vector3, target_pos: Vector3, speed: float)

enum State { EMERGE, COMBAT, KNOCKED_OUT }

## Knock-out timeline in seconds: the ragdoll tumbles for the first part, then
## fades out and is removed.
const KNOCK_FADE_START := 0.80
const KNOCK_FADE_END := 1.35
const KNOCK_FREE_TIME := 1.45
## Physics layers the standing rival scans: world and props (1), the player
## (2), rival kids (4) and ragdoll bodies (16, `KidRagdoll.LAYER`), so rivals
## bump into a downed body while it is still on screen.
const BODY_MASK := 1 | 2 | 4 | KidRagdoll.LAYER

## Rivals light up the street with a red glow (allies are green, save
## houses warm yellow).
const SIGNAL_LIGHT_COLOR := Color(1.0, 0.16, 0.12)
const SIGNAL_LIGHT_ENERGY := 1.25
const SIGNAL_LIGHT_RANGE := 4.6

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
var target: Node3D = null
## Co-op: returns the nearest living player node for this rival to chase.
var target_provider: Callable = Callable()
## True in the streamed infinite lane (the kid is kept on the street bounds).
## Arena survival maps turn this off so rival kids can use the whole map.
var lane_bounds := true
## Floor height for multi-floor mall cells (0 on the street). Rivals stay on
## their shop cell floor.
var floor_y := 0.0
## Infinite Dungeon rivals belong to one fenced neighborhood: when active,
## the rival never leaves cell_bounds (world XZ Rect2) and only aggros while
## the target (the kid) is inside that home area.
var cell_bounds := Rect2()
var cell_bounds_active := false
## Infinite Dungeon: district id (a0..a5) of the fenced neighborhood this
## rival was spawned in, or "" outside that mode.
var home_district := ""

var _visual: Node3D
var _shadow: MeshInstance3D
var _model: KidModel
var _held_ball: MeshInstance3D
var _meshes: Array[MeshInstance3D] = []

var _palette_index := 0
var _skin_color := Color("f6c8a8")
var _signal_light: OmniLight3D = null
var _time := 0.0
var _emerge_t := 0.0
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
## Co-op: peer id of the last player whose snowball hit this rival kid.
var last_attacker_peer := 0
## Co-op: id shared with clients so their puppet views can follow this kid.
var coop_id := 0
## Co-op: rivals throw a bit slower so a group of them stays fair.
var throw_interval_scale := 1.0
var _knock_t := 0.0
var _dead := false


## Call before adding the enemy to the tree.
func setup(p_wave: int, color_index: int, p_target: Node3D, p_anchor: Vector3, rng_seed: int) -> void:
	wave = p_wave
	_palette_index = color_index % PALETTES.size()
	_skin_color = KidVisual.SKIN_TONES[color_index % KidVisual.SKIN_TONES.size()]
	target = p_target
	anchor = p_anchor
	position = p_anchor
	floor_y = p_anchor.y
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


## Tie this rival to a home area rectangle (world XZ): one fenced
## neighborhood in Infinite Dungeon. Called when a neighborhood wave spawns.
func set_cell_bounds(rect: Rect2, district_id: String = "") -> void:
	cell_bounds = rect
	cell_bounds_active = true
	home_district = district_id


func has_cell_bounds() -> bool:
	return cell_bounds_active


## Plot twist modifier from Neighborhood.plot_twist_for_seed(). Heavy rivals
## have one more heart and throw slower; rapid rivals have one less heart
## (never below 1) and throw faster. Call after setup() and the co-op
## throw_interval_scale are set.
func apply_plot_twist(twist: String) -> void:
	match twist:
		"heavy":
			max_hp += 1
			hp = max_hp
			throw_interval_scale *= 1.3
			_throw_speed = maxf(4.0, _throw_speed * 0.9)
		"rapid":
			max_hp = maxi(1, max_hp - 1)
			hp = max_hp
			throw_interval_scale *= 0.7
			_throw_speed = minf(17.0, _throw_speed * 1.06)


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = BODY_MASK
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.2
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	cs.shape = shape
	cs.position = Vector3(0.0, 0.64, 0.0)
	add_child(cs)

	_build_rig()
	_visual.scale = Vector3.ONE * 0.15
	_shadow.scale = Vector3.ONE * 0.15
	_held_ball.visible = false
	_add_signal_light()


## Build the visual rig for this enemy. Rival kids use KidVisual; the mall cop
## subclass overrides this with the Blender MallCopModel.
func _build_rig() -> void:
	var pal: Dictionary = PALETTES[_palette_index]
	var rig := KidVisual.build(self, pal["coat"] as Color, pal["hat"] as Color, pal["scarf"] as Color, _skin_color, Color("fff7ed"))
	_visual = rig["visual"] as Node3D
	_shadow = rig["shadow"] as MeshInstance3D
	_model = rig["animator"] as KidModel
	_held_ball = rig["held_snowball"] as MeshInstance3D
	_meshes = rig["meshes"] as Array[MeshInstance3D]


func _snapshot_kind() -> String:
	return "rival"


## Red glow under every rival (and mall cop / Santa) so enemies read at night.
func _add_signal_light() -> void:
	_signal_light = OmniLight3D.new()
	_signal_light.name = "RivalLight"
	_signal_light.light_color = SIGNAL_LIGHT_COLOR
	_signal_light.light_energy = SIGNAL_LIGHT_ENERGY
	_signal_light.omni_range = SIGNAL_LIGHT_RANGE
	_signal_light.position = Vector3(0.0, 1.15, 0.0)
	add_child(_signal_light)


func signal_light() -> OmniLight3D:
	return _signal_light


func is_knocked_out() -> bool:
	return state == State.KNOCKED_OUT or not active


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
	if _throw_anim > 0.0:
		_throw_anim = maxf(0.0, _throw_anim - delta / 0.30)

	if not active:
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

	if target_provider.is_valid():
		var chosen: Variant = target_provider.call(global_position)
		if chosen is Node3D:
			target = chosen as Node3D

	# Home-bound rivals only aggro while their target stands inside their own
	# fenced neighborhood; otherwise they wait where they are inside it.
	if cell_bounds_active:
		var inside_cell := false
		if target != null and is_instance_valid(target):
			var tp := target.global_position
			inside_cell = cell_bounds.grow(0.5).has_point(Vector2(tp.x, tp.z)) and absf(tp.y - floor_y) <= 2.0
		if not inside_cell:
			velocity = Vector3.ZERO
			_animate(delta, false)
			return

	# Combat: strafe around the chosen cover anchor and peek toward the player.
	_peek_timer -= delta
	if _peek_timer <= 0.0:
		_peeking = not _peeking
		_peek_timer = randf_range(1.3, 2.3) if _peeking else randf_range(1.0, 1.8)

	var desired := Vector3(
		anchor.x + sin(_time * _strafe_speed + _strafe_phase) * _strafe_radius,
		floor_y,
		anchor.z + (0.75 if _peeking else 0.0)
	)
	var to_desired := Vector3(desired.x - global_position.x, 0.0, desired.z - global_position.z)
	var moving := to_desired.length() > 0.08
	if moving:
		velocity = to_desired.limit_length(1.0) * _move_speed
	else:
		velocity = Vector3.ZERO
	move_and_slide()
	# Stepping onto a low ragdoll limb can slide the capsule upward; the rival
	# stays on its floor plane (street 0, mall cell floor 6 / 12).
	global_position.y = floor_y
	if lane_bounds:
		global_position.x = clampf(global_position.x, -6.2, 6.2)
		global_position.z = clampf(global_position.z, anchor.z - 2.4, anchor.z + 2.0)
	elif cell_bounds_active:
		global_position.x = clampf(global_position.x, cell_bounds.position.x, cell_bounds.end.x)
		global_position.z = clampf(global_position.z, cell_bounds.position.y, cell_bounds.end.y)

	if _target_alive():
		_throw_timer -= delta
		if _throw_timer <= 0.0:
			_throw_timer = _throw_interval * throw_interval_scale * randf_range(0.85, 1.15)
			var can_throw := global_position.z < target.global_position.z - 4.0
			if not lane_bounds:
				# Arena survival: rival kids cover the whole map and throw at
				# the player from any direction within range. Dungeon rivals
				# only throw at a kid inside their home neighborhood.
				var flat_dist := Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
				can_throw = flat_dist < 26.0
				if cell_bounds_active:
					can_throw = can_throw and cell_bounds.grow(0.5).has_point(Vector2(target.global_position.x, target.global_position.z))
			if can_throw:
				_throw_at_player()

	_animate(delta, moving)


## Co-op targets can be the local Player or a RemotePlayer puppet. RemotePlayer
## has no `active` flag; a living remote kid is simply one that is not downed.
func _target_alive() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var active_value: Variant = target.get("active")
	var downed_value: Variant = target.get("downed")
	return (active_value == null or bool(active_value)) and not bool(downed_value)


func _throw_at_player() -> void:
	_throw_anim = 1.0
	_model.play_throw()
	# The snowball leaves the rival kid's actual hand (the held snowball node);
	# Main turns the throw into a lob arc so it can clear the kid's own cover.
	var origin := global_position + Vector3(0.0, 0.5, 0.0)
	if _held_ball != null and is_instance_valid(_held_ball):
		origin = _held_ball.global_position
	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var lead_t := clampf((dist / maxf(_throw_speed, 1.0)) * 0.55, 0.0, 0.7)
	var raw_vel: Variant = target.get("current_velocity")
	var vel: Vector3 = raw_vel as Vector3 if raw_vel is Vector3 else Vector3.ZERO
	var aim := target.global_position + vel * lead_t
	aim.x += randf_range(-_inaccuracy, _inaccuracy)
	aim.z += randf_range(-_inaccuracy, _inaccuracy) * 0.6
	throw_requested.emit(origin, aim, _throw_speed)


## Returns true if the snowball connected (even when it knocks the enemy out).
func take_hit(damage: int, dir: Vector3) -> bool:
	if state == State.KNOCKED_OUT or not active:
		return false
	hp -= damage
	_model.play_hit()
	if hp <= 0:
		_knock_out(dir)
	return true


## Co-op snapshot sent by the host to every client (~12 times a second).
func snapshot() -> Dictionary:
	var yaw := 0.0
	if _visual != null:
		yaw = _visual.rotation.y
	return {"id": coop_id, "pos": global_position, "yaw": yaw, "hp": hp, "max_hp": max_hp, "kind": _snapshot_kind()}


func _knock_out(dir: Vector3) -> void:
	state = State.KNOCKED_OUT
	active = false
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_held_ball.visible = false
	_knock_t = 0.0
	# Go limp: the rival kid cartwheels along the snowball's travel direction
	# (or falls backward with no direction). Normalise the visual first: an
	# emerging kid is scaled down, and the skeleton must be at unit scale and
	# upright when the ragdoll captures its bone world poses.
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	var back := Vector3(sin(_visual.rotation.y), 0.0, cos(_visual.rotation.y))
	var launch := KidRagdoll.knock_launch(dir, back, KidRagdoll.KNOCK_SPEED, KidRagdoll.KNOCK_LIFT)
	_model.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
	defeated.emit(self, global_position)


func _update_knockout(delta: float) -> void:
	_knock_t += delta
	var p := clampf(_knock_t / KNOCK_FREE_TIME, 0.0, 1.0)
	var fade := clampf((_knock_t - KNOCK_FADE_START) / (KNOCK_FADE_END - KNOCK_FADE_START), 0.0, 1.0)
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.transparency = fade
	# Solid to the player and rivals while the body is visible; once it has
	# fully faded out it no longer blocks anyone for the last moments before
	# the node is freed.
	if fade >= 1.0 and _model.is_ragdolled() and _model.ragdoll.is_solid():
		_model.set_ragdoll_solid(false)
	if is_instance_valid(_shadow):
		# Keep the flat shadow under the tumbling body instead of the spot
		# where the rival kid was standing.
		var hip := _model.ragdoll_hip_position()
		_shadow.global_position = Vector3(hip.x, _shadow.global_position.y, hip.z)
		_shadow.scale = Vector3.ONE * (1.0 - 0.35 * p)
	if _knock_t >= KNOCK_FREE_TIME and not _dead:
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
		_model.drive_anim_smooth(0.0, 0.0, 0.0, delta)
		_held_ball.visible = false
		return

	# Blend tree: a light jog while strafing, the Aim hold while peeking, and
	# the hit / throw one-shots fired above. The clips carry the squash.
	var speed := Vector3(velocity.x, 0.0, velocity.z).length() if moving else 0.0
	var stride := clampf(speed / 1.5, 0.0, 1.0)
	_model.drive_anim_smooth(clampf(speed / 2.8, 0.0, 0.85), 0.0, 1.0 if _peeking else 0.0, delta)
	_model.set_knockout(0.0)
	_visual.position.y = 0.0
	_visual.rotation.x = lerp_angle(_visual.rotation.x, -0.03 * stride, 1.0 - exp(-8.0 * delta))
	_visual.scale = _visual.scale.lerp(Vector3.ONE, 1.0 - exp(-18.0 * delta))
	_shadow.scale = Vector3.ONE

	_held_ball.visible = _throw_anim > 0.35 or (_peeking and _throw_timer < 0.55)
