class_name SantaBoss
extends Node3D
## The mall Santa boss of the co-op "Santa Hunt" run. Built on SantaModel
## (models/santa.glb, the same rig and clips as the kid) with a big coat, belt,
## beard and hat. On the host he stands on the mall plaza, turns toward the
## nearest player, shuffles around the stage and lobs heavy snowballs (2
## damage). Every snowball hit takes one of his hit points; at zero he plays
## the Knockout clip and raises `defeated`.
##
## On clients `remote_mode` is on: the node is a puppet that only plays the
## snapshots the host sends (position, facing, hit points, knocked out).

signal defeated(pos: Vector3)
signal throw_requested(origin: Vector3, target_pos: Vector3, speed: float)
## Host: a snowball hit landed. attacker_peer is the thrower (0 = unknown).
signal hit_landed(attacker_peer: int, damage: int, hp_left: int)
## Host: a hit landed while mall cops were still standing (damage was halved).
signal guarded_hit(attacker_peer: int, hp_left: int)

const MAX_HP := 24
const ATTACK_INTERVAL := 2.15
const MOVE_SPEED := 1.9
const STAGE_HALF_X := 20.0
const STAGE_MIN_Z := -45.0
const STAGE_MAX_Z := -36.0
const SANTA_COAT := Color("c1121f")
const SANTA_HAT := Color("a4161a")
const SANTA_SCARF := Color("b91c1c")
const SANTA_SKIN := Color("f6c8a8")
const SANTA_TRIM := Color("fff7ed")
const SIGNAL_LIGHT_COLOR := Color(1.0, 0.16, 0.12)
## While any mall cop is standing, snowballs only deal half damage to Santa
## (rounded up, at least 1).
const GUARD_DAMAGE_SCALE := 0.5
## Knock-out ragdoll launch: Santa is heavier than a kid, so he tumbles slower
## and a little lower before he settles on the floor.
const KNOCK_SPEED := 2.3
const KNOCK_LIFT := 2.4

var max_hp := MAX_HP
var hp := MAX_HP
var active := true
var remote_mode := false
var target: Node3D = null
## Co-op: peer id of the last player whose snowball hit Santa.
var last_attacker_peer := 0
## Peer id used only for picking the nearest player on the host.
var target_provider: Callable = Callable()
## Returns true while at least one mall cop guards Santa (Main wires this).
var guard_provider: Callable = Callable()
## Arena rectangle Santa shuffles inside (Main sets it per hideout district).
var arena_center := Vector3(0.0, 0.0, -40.5)
var arena_half_x := STAGE_HALF_X
var arena_half_z := 4.5
## Floor height of the arena (mall boss room sits on floor 3, y = 12).
var floor_y := 0.0
var _signal_light: OmniLight3D = null

var _model: SantaModel
var _visual: Node3D
var _shadow: MeshInstance3D
var _throw_timer := 1.6
var _throw_anim := 0.0
var _time := 0.0
var _knocked := false
var _knock_t := 0.0
var _move_speed := 0.0
var _last_pos := Vector3.ZERO
var _remote_running := false
var _last_hit_dir := Vector3.ZERO


func _ready() -> void:
	add_to_group("santa_boss")
	floor_y = global_position.y
	_build_visual()
	_last_pos = global_position
	if not remote_mode:
		_build_body_collider(4)


func _build_body_collider(layer: int) -> void:
	# Layer 4 (rival kids): the standing player walks into Santa and stops, but
	# snowball rays only test layer 1 so every throw reaches take_hit().
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.68
	shape.height = 2.2
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, 1.1, 0.0)
	body.add_child(cs)
	add_child(body)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_model = SantaModel.new()
	_model.name = "SantaModel"
	_visual.add_child(_model)
	_model.ensure_built()
	_model.apply_colors(SANTA_COAT, SANTA_HAT, SANTA_SCARF, SANTA_SKIN, SANTA_TRIM)
	_visual.scale = Vector3.ONE * 1.12
	_shadow = GameVisuals.flat_shadow(self, 0.72)
	_shadow.position = Vector3(0.0, 0.035, 0.0)
	_shadow.scale = Vector3.ONE * 1.15
	# Santa is a rival too: red glow around him.
	_signal_light = OmniLight3D.new()
	_signal_light.name = "SantaLight"
	_signal_light.light_color = SIGNAL_LIGHT_COLOR
	_signal_light.light_energy = 1.5
	_signal_light.omni_range = 5.5
	_signal_light.position = Vector3(0.0, 1.6, 0.0)
	add_child(_signal_light)


## Client puppet: no AI, no collider; Main feeds apply_snapshot().
func setup_remote() -> void:
	remote_mode = true


func model() -> SantaModel:
	return _model


func signal_light() -> OmniLight3D:
	return _signal_light


## Turn Santa on the spot toward a world position. Also works while he is
## inactive, so the story confrontation frames his face instead of his back.
func face_point(pos: Vector3) -> void:
	if _visual == null:
		return
	var dir := pos - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		_visual.rotation.y = atan2(-dir.x, -dir.z)


## Flat unit vector Santa is facing (used by the dialogue/cutscene camera).
func forward_direction() -> Vector3:
	if _visual == null:
		return Vector3(0.0, 0.0, -1.0)
	var flat := -_visual.global_transform.basis.z
	flat.y = 0.0
	return flat.normalized() if flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)


## True while Santa's physics ragdoll is active (after a knock-out).
func is_ragdolled() -> bool:
	return _model != null and is_instance_valid(_model) and _model.is_ragdolled()


## World position of the ragdoll hip when knocked out (the standing root
## otherwise). Cameras and face-to-face turns aim at this point.
func ragdoll_hip_position() -> Vector3:
	if is_ragdolled():
		return _model.ragdoll_hip_position()
	return global_position + Vector3(0.0, 0.55, 0.0)


## Camera/aim point: chest height while standing, the fallen body once knocked
## out so close-ups and two-shots keep him in frame where he lies.
func camera_focus_position() -> Vector3:
	if is_defeated():
		return ragdoll_hip_position()
	return global_position + Vector3(0.0, 1.58, 0.0)


func is_guarded() -> bool:
	if not guard_provider.is_valid():
		return false
	return bool(guard_provider.call())


func _physics_process(delta: float) -> void:
	if remote_mode:
		return
	_time += delta
	if _throw_anim > 0.0:
		_throw_anim = maxf(0.0, _throw_anim - delta / 0.32)
	if _knocked:
		if _model != null and not _model.is_ragdolled():
			_knock_t = minf(_knock_t + delta, 1.0)
			_model.drive_anim_smooth(0.0, 0.0, 0.0, delta)
			_model.set_knockout(clampf(_knock_t / 0.35, 0.0, 1.0))
		_update_ragdoll_shadow()
		return
	if target_provider.is_valid():
		var chosen: Variant = target_provider.call(global_position)
		if chosen is Node3D:
			target = chosen as Node3D
	if not active or target == null or not is_instance_valid(target):
		return
	var target_pos := target.global_position
	var to_target := target_pos - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var yaw := 0.0
	if dist > 0.05:
		yaw = atan2(-to_target.x, -to_target.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, 1.0 - exp(-6.0 * delta))
	# Shuffle toward the player when far away, strafe a little on the stage.
	var move := Vector3.ZERO
	if dist > 8.0:
		move = to_target.normalized() * MOVE_SPEED
		move += Vector3(-to_target.z, 0.0, to_target.x).normalized() * sin(_time * 0.9) * 0.8
	else:
		move = Vector3(-to_target.z, 0.0, to_target.x).normalized() * sin(_time * 1.3) * 1.1 if dist > 0.5 else Vector3.ZERO
	global_position += move * delta
	global_position.x = clampf(global_position.x, arena_center.x - arena_half_x, arena_center.x + arena_half_x)
	global_position.z = clampf(global_position.z, arena_center.z - arena_half_z, arena_center.z + arena_half_z)
	global_position.y = floor_y
	_move_speed = move.length()
	_model.drive_anim_smooth(clampf(_move_speed / 6.2, 0.0, 1.0) * 0.75, 0.0, 0.0, delta)
	_model.set_knockout(0.0)
	# Throw heavy lobs at the local kid.
	var active_value: Variant = target.get("active")
	var downed_value: Variant = target.get("downed")
	var can_throw := (active_value == null or bool(active_value)) and not bool(downed_value)
	_throw_timer -= delta
	if can_throw and _throw_timer <= 0.0:
		_throw_timer = ATTACK_INTERVAL * randf_range(0.82, 1.15)
		_throw_anim = 1.0
		_model.play_throw()
		throw_requested.emit(hand_position(), target_pos, 9.5)


## Where Santa's snowballs leave: the throw hand bone of the model.
func hand_position() -> Vector3:
	if _model != null and _model.held_ball != null and is_instance_valid(_model.held_ball):
		return _model.held_ball.global_position
	return global_position + Vector3(0.0, 1.6, 0.0) + (-global_transform.basis.z) * 0.5


## Called by snowballs. Returns true when the hit landed.
func take_hit(damage: int, dir: Vector3 = Vector3.ZERO) -> bool:
	if _knocked or not active:
		return false
	if remote_mode:
		# Client view: the host confirms the damage; show a small flinch.
		if _model != null:
			_model.play_hit()
		return false
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length() > 0.05:
		_last_hit_dir = flat_dir.normalized()
	var applied := maxi(1, damage)
	var guarded := is_guarded()
	if guarded:
		applied = maxi(1, int(ceil(float(applied) * GUARD_DAMAGE_SCALE)))
	hp = maxi(0, hp - applied)
	if _model != null:
		_model.play_hit()
	if guarded:
		guarded_hit.emit(last_attacker_peer, hp)
	hit_landed.emit(last_attacker_peer, applied, hp)
	if hp <= 0:
		_knock_out()
	return true


func _knock_out() -> void:
	if _knocked:
		return
	_knocked = true
	active = false
	_knock_t = 0.0
	# Drop the standing blocker first: the ragdoll bodies collide with layer 4.
	var body := get_node_or_null("Body") as StaticBody3D
	if body != null:
		body.collision_layer = 0
	if _model != null:
		_model.drive_anim(0.0, 0.0, 0.0)
		_model.set_knockout(0.0)
		var backward := Vector3(0.0, 0.0, 1.0)
		if _visual != null:
			var fwd := -_visual.global_transform.basis.z
			fwd.y = 0.0
			if fwd.length() > 0.05:
				backward = -fwd.normalized()
		var launch := KidRagdoll.knock_launch(_last_hit_dir, backward, KNOCK_SPEED, KNOCK_LIFT)
		_start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
	defeated.emit(global_position)


## Physics ragdoll: the SantaModel skeleton follows the rigid bodies instead of
## the animation tree, so Santa tumbles away from the hit and lies where he
## falls. Used on the host at knock-out and by clients for the knocked snapshot.
func _start_ragdoll(velocity: Vector3, spin: Vector3) -> bool:
	if _model == null or not is_instance_valid(_model):
		return false
	return _model.start_ragdoll(velocity, spin)


func _update_ragdoll_shadow() -> void:
	if _model == null or not _model.is_ragdolled():
		return
	var hip := ragdoll_hip_position()
	if _shadow != null:
		_shadow.global_position = Vector3(hip.x, floor_y + 0.035, hip.z)
	if _signal_light != null and is_instance_valid(_signal_light):
		_signal_light.global_position = Vector3(hip.x, floor_y + 0.85, hip.z)


func is_knocked_out() -> bool:
	return _knocked or not active


## True once Santa has actually been knocked out (_knocked). Unlike
## is_knocked_out(), this ignores the frozen inactive state he waits in
## before the story confrontation wakes him, so cutscenes still frame his
## standing chest and turn him toward the kid.
func is_defeated() -> bool:
	return _knocked


func despawn() -> void:
	active = false
	queue_free()


## Snapshot sent by the host to every client (~12 times a second).
func snapshot() -> Dictionary:
	var yaw := 0.0
	if _visual != null:
		yaw = _visual.rotation.y
	return {"pos": global_position, "yaw": yaw, "hp": hp, "max_hp": max_hp, "knocked": _knocked, "moving": _move_speed > 0.6}


## Client puppet snapshot from the host.
func apply_snapshot(snap: Dictionary) -> void:
	var new_pos: Vector3 = snap.get("pos", global_position) as Vector3
	global_position = global_position.lerp(new_pos, 0.35)
	_last_pos = new_pos
	_remote_running = bool(snap.get("moving", false))
	var yaw := float(snap.get("yaw", 0.0))
	if _visual != null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, 0.3)
	hp = int(snap.get("hp", hp))
	max_hp = int(snap.get("max_hp", max_hp))
	var was_knocked := _knocked
	_knocked = bool(snap.get("knocked", false))
	active = not _knocked
	if _knocked and not was_knocked:
		_knock_t = 0.0
		_remote_running = false
		if remote_mode and _model != null and not _model.is_ragdolled():
			var push := Vector3(0.0, 0.0, 1.0)
			if target != null and is_instance_valid(target):
				var away := global_position - target.global_position
				away.y = 0.0
				if away.length() > 0.05:
					push = away.normalized()
			var launch := KidRagdoll.knock_launch(Vector3.ZERO, push, KidRagdoll.REMOTE_KNOCK_SPEED, KidRagdoll.REMOTE_KNOCK_LIFT)
			_start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)


func _process(delta: float) -> void:
	if not remote_mode:
		return
	if _knocked:
		if _model != null and not _model.is_ragdolled():
			_knock_t = minf(_knock_t + delta, 1.0)
			var push := Vector3(0.0, 0.0, 1.0)
			if _visual != null:
				push = _visual.global_transform.basis.z
			var launch := KidRagdoll.knock_launch(Vector3.ZERO, push, KidRagdoll.REMOTE_KNOCK_SPEED, KidRagdoll.REMOTE_KNOCK_LIFT)
			_start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
		_update_ragdoll_shadow()
	elif _model != null:
		_model.drive_anim_smooth(0.75 if _remote_running else 0.0, 0.0, 0.0, delta)
		_model.set_knockout(0.0)
