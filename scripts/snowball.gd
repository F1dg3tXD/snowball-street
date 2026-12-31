class_name Snowball
extends Area3D
## A thrown snowball. Modes: NORMAL (tap B), AIMED (hold B, release) and HOMING
## (double-tap B, steers toward the nearest target).
##
## Normal and homing balls fly flat (gravity 0). Aimed throws and enemy lobs
## carry gravity: the ball follows a real arc, so aiming up lets a ball clear
## cover and come down on the other side. Balls start at the thrower's hand.
##
## Cover is checked with a physics ray on layer 1 so fast balls cannot tunnel
## (rays that start inside a collider count as a hit). Characters are checked
## against their body height range, so a jumping player can let a low ball pass
## underneath and a high ball over their head can fly past. Every ball has a
## dark inverted-hull outline and a soft ground shadow so it stays readable
## against the snow. Homing balls leave a warm fading trail.

signal splatted(pos: Vector3, blocked: bool)
## Multiplayer: this ball reached the local player. dealt_damage is false when
## the hit was blocked by cover, invulnerability or a jump.
signal struck_local(ball: Snowball, dealt_damage: bool)

enum Mode { NORMAL, AIMED, HOMING }

const HIT_HALF_WIDTH := 0.55
const HOMING_TURN_RATE := 4.4
const GRAVITY := 9.8
const GROUND_Y := 0.06
const OUTLINE_GROW := 0.04
const OUTLINE_PLAYER := Color("15346b")
const OUTLINE_ENEMY := Color("8a1c33")
const OUTLINE_HOMING := Color("4c1d95")

var team := "player"
var owner_peer := 0
var is_multiplayer := false
## Co-op Santa Hunt: player-team balls hit rivals and Santa (also on the host
## for remote peers' throws) and enemy lobs hit the local kid on every peer.
var coop_mode := false
var mode: Mode = Mode.NORMAL
var direction := Vector3(0.0, 0.0, -1.0)
var speed := 14.0
## Downward acceleration in m/s^2. 0 for flat throws, GRAVITY for aimed/lobs.
## (Named arc_gravity because Area3D already has a gravity property.)
var arc_gravity := 0.0
var target_player: Player = null
## Homing target. Solo: an Enemy (picked automatically when null). Multiplayer:
## the remote player node set by Main when the ball is spawned.
var target_node: Node3D = null
var _shadow_node: MeshInstance3D = null
var radius := 0.2
var life := 2.4
## Damage dealt to rivals, the training dummy, Santa and (multiplayer) players.
## Upgrades and versus modifier cards raise it.
var damage := 1
## Homing turn rate multiplier (the Lasting Homing upgrade sharpens it).
var homing_turn_scale := 1.0
var active := true
var outline_color := OUTLINE_PLAYER

var _dead := false
var _mesh: MeshInstance3D
var _outline: MeshInstance3D
var _spin := 0.0
var _trail_nodes: Array[MeshInstance3D] = []
var _trail_history: Array[Vector3] = []
var _trail_max := 0


static func make_outline_material(color: Color, grow_amount: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.grow = true
	m.grow_amount = grow_amount
	return m


func _ready() -> void:
	add_to_group("snowball")
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = radius
	var cs := CollisionShape3D.new()
	cs.name = "BallShape"
	cs.shape = shape
	add_child(cs)

	var ball_color := Color("f8fbff")
	outline_color = OUTLINE_ENEMY if team == "enemy" else OUTLINE_PLAYER
	if mode == Mode.AIMED:
		ball_color = Color("fff8e1")
	elif mode == Mode.HOMING:
		ball_color = Color("f1e6ff")
		outline_color = OUTLINE_HOMING

	_mesh = GameVisuals.sphere(self, radius, Vector3.ZERO, ball_color, Vector3.ONE, "SnowballMesh")
	_build_outline()
	_build_shadow()
	if mode == Mode.HOMING:
		_setup_trail()


func _build_outline() -> void:
	var outline_mesh := SphereMesh.new()
	outline_mesh.radius = radius
	outline_mesh.height = radius * 2.0
	outline_mesh.radial_segments = 18
	outline_mesh.rings = 9
	outline_mesh.material = make_outline_material(outline_color, OUTLINE_GROW)
	_outline = MeshInstance3D.new()
	_outline.name = "Outline"
	_outline.mesh = outline_mesh
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.add_child(_outline)


func _build_shadow() -> void:
	# Soft disc on the snow straight below the ball. It is top level and follows
	# the ball's x/z each step, so hand-height throws, lobs and arcs all keep the
	# shadow on the ground instead of moving it up or under the snow.
	var shadow := GameVisuals.flat_shadow(self, radius * 1.25)
	shadow.name = "BallShadow"
	shadow.top_level = true
	_shadow_node = shadow
	_sync_shadow()


func _sync_shadow() -> void:
	if _shadow_node != null and is_instance_valid(_shadow_node):
		_shadow_node.global_position = Vector3(global_position.x, 0.035, global_position.z)


func _setup_trail() -> void:
	_trail_max = 12
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(1.0, 0.62, 0.15, 0.78)
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var parent := get_parent()
	if parent == null:
		return
	var ghost_radius := radius * 0.82
	for i in _trail_max:
		var ghost := MeshInstance3D.new()
		ghost.name = "TrailGhost%d" % i
		var gm := SphereMesh.new()
		gm.radius = ghost_radius
		gm.height = ghost_radius * 2.0
		gm.radial_segments = 10
		gm.rings = 5
		gm.material = tm
		ghost.mesh = gm
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.visible = false
		ghost.top_level = true
		parent.add_child(ghost)
		ghost.global_position = global_position
		_trail_nodes.append(ghost)
	_trail_history.append(global_position)


func _physics_process(delta: float) -> void:
	if _dead or not active:
		return
	life -= delta
	if life <= 0.0:
		_vanish()
		return

	if mode == Mode.HOMING:
		_steer_homing(delta)

	var from := global_position
	var to: Vector3
	if arc_gravity > 0.0:
		# Ballistic arc: the aimed throw or enemy lob falls under gravity.
		var vel := direction * speed
		vel.y -= arc_gravity * delta
		direction = vel.normalized()
		to = from + vel * delta
	else:
		to = from + direction * speed * delta

	# Cover + snowbank collision: ray against physics layer 1. Cover colliders
	# end at the top of their model, so a ball only hits what it visibly reaches.
	# hit_from_inside makes a ball that starts inside a collider (the thrower is
	# pressed against cover) splat on that cover at once.
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, to, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider: Variant = hit.get("collider")
			var hit_pos: Vector3 = hit.get("position", from)
			if collider != null and collider.has_method("take_snowball_hit"):
				collider.call("take_snowball_hit", direction)
			_splat(hit_pos, false)
			return

	# The snow surface (or arena ground) stops arcing balls.
	if to.y <= GROUND_Y:
		_splat(Vector3(to.x, 0.04, to.z), false)
		return

	global_position = to
	_sync_shadow()
	_spin += delta * 9.0
	if _mesh != null:
		_mesh.rotation.x = _spin
		_mesh.rotation.z = _spin * 0.5

	if _trail_max > 0:
		_update_trail()

	_check_targets()


func _local_peer_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


# -- Homing -------------------------------------------------------------------

func _steer_homing(delta: float) -> void:
	var target_pos := Vector3.ZERO
	var has_target := false
	if is_multiplayer and not coop_mode:
		if target_node == null or not is_instance_valid(target_node):
			target_node = _nearest_remote_player()
		if target_node != null and is_instance_valid(target_node):
			target_pos = target_node.global_position
			has_target = true
	else:
		var chased := _valid_homing_target(target_node)
		if chased == null:
			chased = _pick_homing_target()
			target_node = chased
		if chased != null:
			target_pos = chased.global_position
			has_target = true
	if not has_target:
		return
	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() < 0.05:
		return
	var desired := to_target.normalized()
	var angle := direction.signed_angle_to(desired, Vector3.UP)
	var turn := HOMING_TURN_RATE * homing_turn_scale
	direction = direction.rotated(Vector3.UP, clampf(angle, -turn * delta, turn * delta)).normalized()


## A homing target is valid while it is still in the tree and not knocked out.
func _valid_homing_target(node: Variant) -> Node3D:
	if node == null or not is_instance_valid(node):
		return null
	var target_3d := node as Node3D
	if target_3d == null:
		return null
	if target_3d.has_method("is_knocked_out") and bool(target_3d.call("is_knocked_out")):
		return null
	return target_3d


## Solo homing target: the best rival kid (group "enemies") or training dummy
## (group `TrainingDummy.GROUP`) in front of the throw.
func _pick_homing_target() -> Node3D:
	var best: Node3D = null
	var best_score := 1.0e9
	for group_name: String in ["enemies", "santa_boss", "coop_enemy_views", TrainingDummy.GROUP]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			var candidate := _valid_homing_target(node)
			if candidate == null:
				continue
			var offset := candidate.global_position - global_position
			offset.y = 0.0
			var dist := offset.length()
			if dist > 60.0:
				continue
			# Prefer targets in front of the throw; behind-the-back targets need
			# to be clearly closer to win.
			var facing_amount := 1.0
			if dist > 0.1 and direction.dot(offset / dist) < 0.25:
				facing_amount = 1.55
			var score := dist * facing_amount
			if score < best_score:
				best_score = score
				best = candidate
	return best


func _nearest_remote_player() -> Node3D:
	var best: Node3D = null
	var best_dist := 1.0e9
	for node: Node in get_tree().get_nodes_in_group("remote_players"):
		var candidate := node as Node3D
		if candidate == null or not is_instance_valid(candidate):
			continue
		if bool(candidate.get("downed")):
			continue
		var dist := _flat_dist(candidate.global_position, global_position)
		if dist < best_dist:
			best_dist = dist
			best = candidate
	return best


func _update_trail() -> void:
	_trail_history.push_front(global_position)
	if _trail_history.size() > _trail_max + 1:
		_trail_history.resize(_trail_max + 1)
	for i in _trail_nodes.size():
		var ghost := _trail_nodes[i]
		if i + 1 < _trail_history.size():
			ghost.visible = true
			ghost.global_position = _trail_history[i + 1]
			var s := 1.0 - (float(i) / float(maxi(1, _trail_max))) * 0.80
			ghost.scale = Vector3.ONE * s
		else:
			ghost.visible = false


# -- Targets ------------------------------------------------------------------

func _check_targets() -> void:
	if is_multiplayer and not coop_mode:
		# Multiplayer is player-vs-player and self-authoritative: each peer only
		# applies damage to its own local player for balls thrown by other peers.
		if owner_peer == _local_peer_id():
			return
		_check_player_target()
		return
	# Co-op: every player-team ball ("player" or "p<peer>") hurts rival kids and
	# Santa; rival / Santa lobs ("enemy") hurt the local kid on every peer.
	if team == "player" or (coop_mode and team.begins_with("p")):
		for node: Node in get_tree().get_nodes_in_group("enemies"):
			var enemy := node as Enemy
			if enemy == null or enemy.is_knocked_out():
				continue
			# Rival kids are about 1.75 m tall: a high arc can fly over them.
			if _hits_body(enemy.global_position, 0.05, 1.75):
				if owner_peer > 0:
					enemy.last_attacker_peer = owner_peer
				enemy.take_hit(damage, direction)
				_splat(global_position, false)
				return
		# Co-op boss: the mall Santa (and his client-side view node).
		for node: Node in get_tree().get_nodes_in_group("santa_boss"):
			if not node.has_method("take_hit") or not (node is Node3D):
				continue
			if node.has_method("is_knocked_out") and bool(node.call("is_knocked_out")):
				continue
			var boss_pos := (node as Node3D).global_position
			if _hits_body(boss_pos, 0.05, 3.2):
				if owner_peer > 0:
					node.set("last_attacker_peer", owner_peer)
				node.call("take_hit", damage, direction)
				_splat(global_position, false)
				return
		# Client-side co-op rival views: visual only, the host applies damage.
		for node: Node in get_tree().get_nodes_in_group("coop_enemy_views"):
			if not (node is Node3D) or bool(node.get("gone")):
				continue
			if bool(node.get("down")):
				continue
			var hostile_value: Variant = node.get("hostile")
			if hostile_value != null and not bool(hostile_value):
				continue
			if _hits_body((node as Node3D).global_position, 0.05, 1.75):
				_splat(global_position, false)
				return
		# Neutral mall shoppers: they ragdoll, get up and then flee or shove the
		# thrower. They never take hearts and never count as rivals.
		for node: Node in get_tree().get_nodes_in_group("shoppers"):
			if not (node is Node3D) or not node.has_method("on_snowball_hit"):
				continue
			if node.has_method("is_ragdolled") and bool(node.call("is_ragdolled")):
				continue
			if _hits_body((node as Node3D).global_position, 0.05, 1.85):
				var src := global_position - direction * 2.0
				if target_player != null and is_instance_valid(target_player):
					src = target_player.global_position
				node.call("on_snowball_hit", direction, src)
				_splat(global_position, false)
				return
		# The tutorial training dummy takes every hit and never goes down.
		for node: Node in get_tree().get_nodes_in_group(TrainingDummy.GROUP):
			var dummy := node as TrainingDummy
			if dummy == null or dummy.is_knocked_out():
				continue
			if _hits_body(dummy.global_position, TrainingDummy.HIT_BOTTOM, TrainingDummy.HIT_TOP):
				dummy.take_hit(damage, direction)
				_splat(global_position, false)
				return
	else:
		_check_player_target()


## True when the ball is horizontally inside the body width and vertically
## inside [bottom, top] above the feet position.
func _hits_body(feet: Vector3, bottom: float, top: float) -> bool:
	var flat := Vector2(global_position.x - feet.x, global_position.z - feet.z).length()
	if flat > radius + HIT_HALF_WIDTH:
		return false
	var rel_y := global_position.y - feet.y
	return rel_y >= bottom and rel_y <= top


func _check_player_target() -> void:
	if target_player == null or not is_instance_valid(target_player) or not target_player.active:
		return
	# A jumping kid rises with the jump arc: low balls pass under the feet and
	# high balls pass over the head. A crouched kid is shorter.
	var jump_h := 0.0
	if target_player.jumping:
		jump_h = Player.JUMP_HEIGHT * 4.0 * target_player.jump_t * (1.0 - target_player.jump_t)
	var top := 1.15 if target_player.crouched else 1.75
	if not _hits_body(target_player.global_position, jump_h + 0.04, jump_h + top):
		return
	# Cover/invulnerability/jumping makes take_hit() return false: the ball
	# still splats harmlessly on the player instead of dealing damage.
	var dealt := target_player.take_hit(damage, direction)
	if is_multiplayer:
		struck_local.emit(self, dealt)
	_splat(global_position, not dealt)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Remove this snowball at once for a restart.
func despawn() -> void:
	if _dead:
		return
	_dead = true
	active = false
	_free_trail()
	queue_free()


func _splat(pos: Vector3, blocked: bool) -> void:
	if _dead:
		return
	_dead = true
	active = false
	_spawn_burst(pos)
	splatted.emit(pos, blocked)
	_free_trail()
	queue_free()


func _vanish() -> void:
	if _dead:
		return
	_dead = true
	active = false
	_free_trail()
	queue_free()


func _spawn_burst(pos: Vector3) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var burst := CPUParticles3D.new()
	burst.name = "SplatBurst"
	burst.amount = 14
	burst.lifetime = 0.42
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.randomness = 0.4
	burst.local_coords = false
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.gravity = Vector3(0.0, -8.0, 0.0)
	burst.initial_velocity_min = 1.6
	burst.initial_velocity_max = 3.8
	burst.scale_amount_min = 0.55
	burst.scale_amount_max = 1.15
	var puff := SphereMesh.new()
	puff.radius = 0.09
	puff.height = 0.18
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = GameVisuals.mat(Color("f6faff"), 0.7)
	burst.mesh = puff
	burst.position = pos
	parent.add_child(burst)
	burst.emitting = true
	# Free the burst by instance id so a restart that clears Actors never leaves
	# a pending timer holding a freed node.
	var burst_id := burst.get_instance_id()
	var tree := get_tree()
	if tree != null:
		var timer := tree.create_timer(0.8, false)
		timer.timeout.connect(func() -> void:
			if is_instance_id_valid(burst_id):
				var node: Variant = instance_from_id(burst_id)
				if node is Node:
					(node as Node).queue_free()
		)


func _free_trail() -> void:
	for ghost in _trail_nodes:
		if is_instance_valid(ghost):
			ghost.queue_free()
	_trail_nodes.clear()


func _exit_tree() -> void:
	_free_trail()
