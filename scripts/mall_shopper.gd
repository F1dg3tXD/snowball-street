class_name MallShopper
extends Node3D
## Neutral mall shopper: walks a closed loop of walkway waypoints, window shops
## or hurries with a phone depending on its mood, and reacts to snowballs.
##
## Snowballs call `on_snowball_hit(hit_dir, source_pos)` once on every node in
## the "shoppers" group. The shopper goes limp into the shared KidRagdoll,
## stays down for RAGDOLL_TIME, gets up, and then either runs away (flee) or
## charges the nearest player and shoves them (`Player.apply_push`, no heart
## loss). Shoppers never join "enemies" and never damage the player.

signal reacted(shopper: MallShopper)
signal pushed_player(shopper: MallShopper)
signal fled(shopper: MallShopper)

const SPEED_MIN := 1.3
const SPEED_MAX := 1.9
const FLEE_SPEED := 3.5
const PUSH_SPEED := 3.3
const FLEE_TIME := 6.0
const RAGDOLL_TIME := 1.25
const PUSH_CHANCE := 0.4
const FLEE_CHANCE := 0.6
const PUSH_RANGE := 1.1
const PUSH_TIMEOUT := 4.5
const ANGRY_TIME := 2.2
const FLEE_SEARCH_RANGE := 14.0
const BAG_COLORS: Array[Color] = [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff"), Color("ff9f1c")]

var mood := "happy"
var push_count := 0
var flee_count := 0
var react_count := 0
var waypoints: Array[Vector3] = []
var waypoint_index := 0
var speed := 1.5
## Street pedestrians walk real sidewalks outside the mall and must not be
## clamped to the mall footprint when they stand up after a ragdoll.
var clamp_to_mall := true

var _floor_local_y := 0.0
var _palette: Dictionary = {}
var _skin: Color = Color("f6c8a8")
var _rng := RandomNumberGenerator.new()
var _model: KidModel
var _visual: Node3D
var _shadow: MeshInstance3D
var _built := false
var _state := "walk"
var _anim_t := 0.0
var _think_t := 0.0
var _ragdoll_t := 0.0
var _flee_t := 0.0
var _push_t := 0.0
var _angry_t := 0.0
var _source_pos := Vector3.ZERO
var _push_target: Node3D = null
var _vel_dir := Vector3.ZERO
var _flee_forward := 1


## Configure the shopper before (or after) adding it to the tree.
func setup(p_mood: String, p_waypoints: Array[Vector3], p_start_index: int, p_speed: float, p_seed: int, p_palette: Dictionary, p_clamp_to_mall: bool = true) -> void:
	mood = "stressed" if p_mood == "stressed" else "happy"
	clamp_to_mall = p_clamp_to_mall
	waypoints = p_waypoints.duplicate()
	waypoint_index = clampi(p_start_index, 0, maxi(0, waypoints.size() - 1))
	speed = clampf(p_speed, SPEED_MIN, SPEED_MAX)
	_palette = p_palette
	_rng.seed = int(p_seed) ^ 0x53484F50
	_skin = KidVisual.SKIN_TONES[_rng.randi() % KidVisual.SKIN_TONES.size()] as Color
	if not waypoints.is_empty():
		_floor_local_y = waypoints[0].y
	_build()
	if not waypoints.is_empty():
		position = waypoints[waypoint_index]


func _ready() -> void:
	add_to_group("shoppers")
	_build()


func is_ragdolled() -> bool:
	return _state == "ragdoll" or (_model != null and _model.is_ragdolled())


func is_fleeing() -> bool:
	return _state == "flee"


func is_pushing() -> bool:
	return _state == "push" or _state == "angry"


## Snowball hit contract. Called once per hit by Snowball._check_targets.
func on_snowball_hit(hit_dir: Vector3, source_pos: Vector3 = Vector3.ZERO) -> void:
	if not _built:
		_build()
	if _model == null or _state == "ragdoll":
		return
	if not is_inside_tree():
		return
	_react(hit_dir, source_pos)


func _build() -> void:
	if _built:
		return
	_built = true
	var coat: Color = _palette.get("coat", Color("3a86ff")) as Color
	var hat: Color = _palette.get("hat", Color("1d4ed8")) as Color
	var scarf: Color = _palette.get("scarf", Color("e0f2fe")) as Color
	if mood == "stressed":
		# Stressed shoppers wear slightly muted colours.
		coat = coat.darkened(0.08)
		hat = hat.darkened(0.1)
	else:
		coat = coat.lightened(0.06)
	var rig := KidVisual.build(self, coat, hat, scarf, _skin, Color("fff4e6"))
	_visual = rig["visual"] as Node3D
	_shadow = rig["shadow"] as MeshInstance3D
	_model = rig["animator"] as KidModel
	var held := rig["held_snowball"] as MeshInstance3D
	if held != null:
		held.visible = false
	_model.drive_anim(0.0, 0.0, 0.0)
	_add_hand_props(coat)


func _add_hand_props(coat: Color) -> void:
	if _model == null or _model.hand_attach == null:
		return
	if mood == "happy":
		# Two shopping bags, one in each hand.
		for side in 2:
			var attach := _hand_socket("Hand_R" if side == 0 else "Hand_L")
			if attach == null:
				continue
			var bag_col: Color = BAG_COLORS[(int(_rng.randi()) + side) % BAG_COLORS.size()] as Color
			var bag := GameVisuals.box(attach, Vector3(0.24, 0.3, 0.14), Vector3(0.0, 0.06, 0.03), bag_col, Vector3.ZERO, "ShoppingBag")
			bag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			GameVisuals.box(attach, Vector3(0.06, 0.1, 0.02), Vector3(0.0, 0.25, 0.03), Color("fff7ed"), Vector3.ZERO, "BagHandle").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		# Phone in one hand and a long shopping list in the other.
		var right := _hand_socket("Hand_R")
		if right != null:
			var phone := GameVisuals.box(right, Vector3(0.13, 0.22, 0.03), Vector3(0.0, 0.12, 0.0), Color("1e293b"), Vector3.ZERO, "Phone")
			phone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var screen := GameVisuals.box(right, Vector3(0.1, 0.16, 0.035), Vector3(0.0, 0.12, 0.0), Color("9fd8ff"), Vector3.ZERO, "PhoneScreen")
			screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			screen.material_override = GameVisuals.mat(Color("9fd8ff"), 0.3, 1.4)
		var left := _hand_socket("Hand_L")
		if left != null:
			var list := GameVisuals.box(left, Vector3(0.22, 0.3, 0.02), Vector3(0.0, 0.08, 0.02), Color("fff7ed"), Vector3.ZERO, "ShoppingList")
			list.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for line_i in 3:
				GameVisuals.box(left, Vector3(0.15, 0.02, 0.025), Vector3(0.0, 0.15 - float(line_i) * 0.06, 0.02), Color("64748b") if line_i % 2 == 0 else Color("e63946"), Vector3.ZERO, "ListLine").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _hand_socket(bone_name: String) -> BoneAttachment3D:
	if _model == null or _model.skeleton == null:
		return null
	if bone_name == "Hand_R":
		return _model.hand_attach
	if _model.skeleton.find_bone(bone_name) < 0:
		return null
	var attach := BoneAttachment3D.new()
	attach.name = "ShopperHand_" + bone_name
	attach.bone_name = bone_name
	_model.skeleton.add_child(attach)
	return attach


# -- Frame update ---------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _built or _model == null or waypoints.is_empty():
		return
	_anim_t += delta
	match _state:
		"ragdoll":
			_update_ragdoll(delta)
		"flee":
			_update_flee(delta)
		"push":
			_update_push(delta)
		"angry":
			_update_angry(delta)
		"think":
			_update_think(delta)
		_:
			_update_walk(delta)


func _waypoint_world(index: int) -> Vector3:
	if index < 0 or index >= waypoints.size():
		return global_position
	var holder := get_parent() as Node3D
	if holder != null:
		return holder.to_global(waypoints[index])
	return waypoints[index]


func _update_walk(delta: float) -> void:
	var target := _waypoint_world(waypoint_index)
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dist := to.length()
	if dist < 0.38:
		waypoint_index = (waypoint_index + 1) % waypoints.size()
		# Happy shoppers stop to window shop; stressed ones rarely pause.
		var pause_chance := 0.2 if mood == "happy" else 0.05
		if _rng.randf() < pause_chance:
			_state = "think"
			_think_t = _rng.randf_range(1.0, 2.2) if mood == "happy" else _rng.randf_range(0.4, 0.8)
			_drive(0.0, delta)
		return
	_move_along(to / dist, speed, delta)


func _update_think(delta: float) -> void:
	_think_t -= delta
	_visual.position.y = 0.0
	_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
	_drive(0.0, delta)
	if _think_t <= 0.0:
		_state = "walk"


func _update_flee(delta: float) -> void:
	_flee_t -= delta
	if _flee_t <= 0.0:
		_waypoint_index_nearest()
		_state = "walk"
		_reset_pose()
		return
	var target := _waypoint_world(waypoint_index)
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if to.length() < 0.45:
		# Keep running away: pick the neighbour waypoint farther from the source.
		var n := waypoints.size()
		var a := (waypoint_index + 1) % n
		var b := (waypoint_index - 1 + n) % n
		var da := _flat_dist(_waypoint_world(a), _source_pos)
		var db := _flat_dist(_waypoint_world(b), _source_pos)
		if absf(da - db) < 0.05:
			waypoint_index = a if _flee_forward > 0 else b
		else:
			waypoint_index = a if da > db else b
			_flee_forward = 1 if da > db else -1
		target = _waypoint_world(waypoint_index)
		to = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if to.length() < 0.01:
		return
	_move_along(to.normalized(), FLEE_SPEED, delta)
	_visual.rotation.x = lerp_angle(_visual.rotation.x, -0.12, 1.0 - exp(-9.0 * delta))


func _update_push(delta: float) -> void:
	_push_t -= delta
	if _push_t <= 0.0 or _push_target == null or not is_instance_valid(_push_target):
		_waypoint_index_nearest()
		_state = "walk"
		_push_target = null
		return
	var to := Vector3(_push_target.global_position.x - global_position.x, 0.0, _push_target.global_position.z - global_position.z)
	var dist := to.length()
	if dist > 26.0 or absf(_push_target.global_position.y - global_position.y) > 3.0:
		_waypoint_index_nearest()
		_state = "walk"
		_push_target = null
		return
	var dir := to / maxf(dist, 0.001)
	if dist <= PUSH_RANGE:
		# Shove the player: no heart loss, only a ragdoll push.
		if _push_target.has_method("apply_push"):
			_push_target.call("apply_push", dir)
		push_count += 1
		pushed_player.emit(self)
		_state = "angry"
		_angry_t = ANGRY_TIME
		_drive(0.0, delta)
		return
	_move_along(dir, PUSH_SPEED, delta)
	_visual.rotation.x = lerp_angle(_visual.rotation.x, -0.14, 1.0 - exp(-10.0 * delta))


func _update_angry(delta: float) -> void:
	_angry_t -= delta
	_drive(0.0, delta)
	_visual.position.y = absf(sin(_anim_t * 11.0)) * 0.05
	_visual.rotation.x = lerp_angle(_visual.rotation.x, 0.0, 1.0 - exp(-8.0 * delta))
	if _push_target != null and is_instance_valid(_push_target):
		var dx := _push_target.global_position.x - global_position.x
		var dz := _push_target.global_position.z - global_position.z
		if Vector2(dx, dz).length() > 0.1:
			_face_world_dir(Vector3(dx, 0.0, dz), 8.0, delta)
	if _angry_t <= 0.0:
		_visual.position.y = 0.0
		_push_target = null
		_waypoint_index_nearest()
		_state = "walk"


func _update_ragdoll(delta: float) -> void:
	_ragdoll_t -= delta
	if _shadow != null and is_instance_valid(_shadow) and _model.is_ragdolled():
		var hip := _model.ragdoll_hip_position()
		_shadow.global_position = Vector3(hip.x, _shadow.global_position.y, hip.z)
	if _ragdoll_t <= 0.0:
		_finish_ragdoll()


## Turn the shopper's local -Z toward a world-space direction. Shoppers live
## under a holder that copies the mall's transform, and the mall can be
## placed at any yaw, so the world direction is first brought into the
## parent's space before the local yaw is applied.
func _face_world_dir(dir: Vector3, sharpness: float, delta: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.001:
		return
	var holder := get_parent() as Node3D
	if holder != null:
		d = holder.global_transform.basis.inverse() * d
		d.y = 0.0
	if d.length() < 0.001:
		return
	d = d.normalized()
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-sharpness * delta))


func _move_along(dir: Vector3, move_speed: float, delta: float) -> void:
	_vel_dir = dir
	global_position += dir * move_speed * delta
	_face_world_dir(dir, 8.0, delta)
	_drive(clampf(move_speed / 4.4, 0.2, 0.95), delta)
	if mood == "happy" and _state == "walk":
		# Relaxed skipping stride.
		_visual.position.y = absf(sin(_anim_t * 5.2)) * 0.055
		_visual.rotation.x = lerp_angle(_visual.rotation.x, -0.02, 1.0 - exp(-8.0 * delta))
	else:
		_visual.position.y = lerpf(_visual.position.y, 0.0, 1.0 - exp(-12.0 * delta))
		var lean := -0.09 if mood == "stressed" else -0.10
		_visual.rotation.x = lerp_angle(_visual.rotation.x, lean, 1.0 - exp(-8.0 * delta))


func _drive(move: float, delta: float) -> void:
	if _model != null:
		_model.drive_anim_smooth(clampf(move, 0.0, 1.0), 0.0, 0.0, delta)


func _reset_pose() -> void:
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	if _shadow != null and is_instance_valid(_shadow):
		_shadow.visible = true
		_shadow.scale = Vector3.ONE
		_shadow.position = Vector3(0.0, 0.03, 0.0)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _waypoint_index_nearest() -> void:
	if waypoints.is_empty():
		return
	var best := 0
	var best_d := INF
	for i in waypoints.size():
		var d := _flat_dist(_waypoint_world(i), global_position)
		if d < best_d:
			best_d = d
			best = i
	waypoint_index = best


# -- Snowball reaction ------------------------------------------------------------

func _react(hit_dir: Vector3, source_pos: Vector3) -> void:
	react_count += 1
	reacted.emit(self)
	var flat_hit := Vector3(hit_dir.x, 0.0, hit_dir.z)
	if flat_hit.length() < 0.05:
		flat_hit = Vector3(0.0, 0.0, -1.0)
	flat_hit = flat_hit.normalized()
	_source_pos = source_pos if source_pos != Vector3.ZERO else global_position - flat_hit * 2.0
	# Normalise the visual first so the skeleton is upright at unit scale when
	# KidRagdoll captures the bone world poses.
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	_visual.visible = true
	var forward := -global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	forward = forward.normalized()
	var launch := KidRagdoll.knock_launch(flat_hit, -forward, KidRagdoll.KNOCK_SPEED * 0.85, KidRagdoll.KNOCK_LIFT)
	var started := _model.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
	if not started:
		# No ragdoll available (e.g. before the skeleton enters the tree): just
		# get up right away and still pick a reaction.
		_finish_ragdoll()
		return
	_state = "ragdoll"
	_ragdoll_t = RAGDOLL_TIME
	_push_target = null
	_vel_dir = Vector3.ZERO


func _finish_ragdoll() -> void:
	var hip := global_position
	if _model != null and _model.is_ragdolled():
		hip = _model.ragdoll_hip_position()
	if _model != null:
		_model.stop_ragdoll()
	# Stand up where the body came to rest. Mall shoppers are clamped inside
	# the mall footprint; street pedestrians stay on their sidewalk loop.
	var target := hip
	var holder := get_parent() as Node3D
	if holder != null:
		var lp := holder.to_local(hip)
		if clamp_to_mall:
			lp.x = clampf(lp.x, -46.0, 46.0)
			lp.z = clampf(lp.z, MallComplex.BACK_Z + 1.0, MallComplex.FRONT_Z - 1.0)
		lp.y = _floor_local_y
		target = holder.to_global(lp)
	global_position = Vector3(target.x, target.y, target.z)
	_reset_pose()
	_visual.rotation.x = 0.0
	if _model != null:
		_model.drive_anim(0.0, 0.0, 0.0)
	_waypoint_index_nearest()
	if _rng.randf() < FLEE_CHANCE:
		_begin_flee()
	else:
		_begin_push()


func _begin_flee() -> void:
	flee_count += 1
	fled.emit(self)
	_state = "flee"
	_flee_t = FLEE_TIME
	_flee_forward = 1 if _rng.randf() < 0.5 else -1
	_push_target = null


func _begin_push() -> void:
	var target := _nearest_player()
	if target == null:
		_begin_flee()
		return
	_push_target = target
	_push_t = PUSH_TIMEOUT
	_state = "push"
	_drive(0.0, 0.0)


func _nearest_player() -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d := FLEE_SEARCH_RANGE
	for node: Node in get_tree().get_nodes_in_group("player"):
		var n3 := node as Node3D
		if n3 == null or not is_instance_valid(n3):
			continue
		if absf(n3.global_position.y - global_position.y) > 3.0:
			continue
		var d := _flat_dist(n3.global_position, global_position)
		if d < best_d:
			best_d = d
			best = n3
	return best
