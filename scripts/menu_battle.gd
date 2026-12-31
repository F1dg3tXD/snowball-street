class_name MenuBattle
extends Node3D
## Live AI-vs-AI snowball fight used as the animated 3D main menu backdrop.
## Two teams of three kids hop behind snow piles and pelt each other forever:
## wind-up, lobbed snowball with outline, dodges, splats, knock-downs and
## respawn-style get-ups. The camera drifts slowly for a cinematic backdrop.

const RED := 0
const BLUE := 1
const WINDUP_TIME := 0.24
const DODGE_TIME := 0.45
const DODGE_CHANCE := 0.35
const STAGGER_TIME := 1.05
## Real physics ragdoll time after a hit, then a short get-up blend back to the
## standing kid at its home spot.
const RAGDOLL_TIME := 1.15
const GETUP_TIME := 0.32
const FACE_YAW_RED := -PI * 0.5
const FACE_YAW_BLUE := PI * 0.5

const RED_HOMES: Array[Vector3] = [
	Vector3(-3.7, 0.0, 1.45),
	Vector3(-4.4, 0.0, -0.05),
	Vector3(-3.6, 0.0, -1.55),
]
const BLUE_HOMES: Array[Vector3] = [
	Vector3(3.7, 0.0, 1.45),
	Vector3(4.4, 0.0, -0.05),
	Vector3(3.6, 0.0, -1.55),
]


class BattleKid:
	var team := 0
	var root: Node3D
	var visual: Node3D
	var shadow: MeshInstance3D
	var model: KidModel
	var held: MeshInstance3D
	var home := Vector3.ZERO
	var pos := Vector3.ZERO
	var phase := 0.0
	var think_t := 0.8
	var windup := 0.0
	var throw_anim := 0.0
	var stagger_t := 0.0
	var ragdoll_t := 0.0
	var getup_t := 0.0
	var dodge_t := 0.0
	var dodge_dir := 1.0
	var target: BattleKid = null


class BattleBall:
	var node: Node3D
	var start := Vector3.ZERO
	var end := Vector3.ZERO
	var t := 0.0
	var dur := 0.5
	var arc := 1.0
	var team := 0
	var target: BattleKid = null


var red_score := 0
var blue_score := 0
var swing_count := 0

var _kids: Array[BattleKid] = []
var _balls: Array[BattleBall] = []
var _bursts: Array[Dictionary] = []
var _camera: Camera3D
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _active_ragdolls := 0
var _total_ragdolls := 0


func _ready() -> void:
	# Low-end phones: the diorama is the first 3D screen, so drop MSAA here too.
	if OS.has_feature("mobile") and get_viewport() != null:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	_rng.seed = 77123
	_build_environment()
	_build_arena()
	_build_scenery()
	_spawn_team(RED)
	_spawn_team(BLUE)
	_build_snowfall()
	_camera = Camera3D.new()
	_camera.name = "BattleCamera"
	_camera.fov = 46.0
	_camera.near = 0.2
	_camera.far = 140.0
	_camera.h_offset = -2.55
	_camera.current = true
	add_child(_camera)
	_update_camera(0.0)


func get_kid_count() -> int:
	return _kids.size()


func get_throw_count() -> int:
	return swing_count


## How many menu kids are ragdolling right now.
func ragdoll_count() -> int:
	return _active_ragdolls


## Total ragdoll hits since the backdrop started (tests / debug).
func total_ragdolls() -> int:
	return _total_ragdolls


# -- Frame update -------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_update_camera(delta)
	for kid in _kids:
		_update_kid(kid, delta)
	_update_balls(delta)
	_update_bursts(delta)


func _update_camera(delta: float) -> void:
	if _camera == null:
		return
	var sway := sin(_time * 0.22)
	var desired := Vector3(sway * 2.6, 3.5 + sin(_time * 0.31) * 0.4, 12.2 + cos(_time * 0.17) * 0.9)
	if _camera.position.length() < 0.01:
		_camera.position = desired
	else:
		_camera.position = _camera.position.lerp(desired, 1.0 - exp(-2.5 * delta))
	_camera.look_at(Vector3(sway * 0.5, 1.15, 0.0), Vector3.UP)


func _update_kid(kid: BattleKid, delta: float) -> void:
	# Real ragdoll in progress: physics drives the skeleton while it tumbles.
	if kid.ragdoll_t > 0.0:
		kid.ragdoll_t = maxf(0.0, kid.ragdoll_t - delta)
		kid.windup = 0.0
		kid.target = null
		kid.throw_anim = 0.0
		kid.held.visible = false
		if kid.ragdoll_t <= 0.0:
			_finish_ragdoll(kid)
		return
	# Get up: blend from the knockout pose back to standing before fighting again.
	if kid.getup_t > 0.0:
		kid.getup_t = maxf(0.0, kid.getup_t - delta)
		kid.windup = 0.0
		kid.target = null
		kid.held.visible = false
		kid.model.set_knockout(clampf(kid.getup_t / GETUP_TIME, 0.0, 1.0))
		kid.model.drive_anim_smooth(0.35, 0.0, 0.0, delta)
		if kid.getup_t <= 0.0:
			kid.model.set_knockout(0.0)
			kid.think_t = _rng.randf_range(0.4, 0.9)
		return
	var stunned := kid.stagger_t > 0.0
	if stunned:
		kid.stagger_t = maxf(0.0, kid.stagger_t - delta)
		kid.windup = 0.0
		kid.target = null
	else:
		kid.think_t -= delta
		if kid.windup > 0.0:
			kid.windup = maxf(0.0, kid.windup - delta)
			if kid.windup <= 0.0:
				_release_throw(kid)
		elif kid.think_t <= 0.0:
			_begin_throw(kid)
	if kid.dodge_t > 0.0:
		kid.dodge_t = maxf(0.0, kid.dodge_t - delta)
	if kid.throw_anim > 0.0:
		kid.throw_anim = maxf(0.0, kid.throw_anim - delta / 0.24)

	# Strafe around the home spot, plus a sideways hop when dodging.
	var dodge_wave := 0.0
	if kid.dodge_t > 0.0:
		dodge_wave = sin(PI * (1.0 - kid.dodge_t / DODGE_TIME)) * kid.dodge_dir
	var desired := kid.home + Vector3(0.0, 0.0, (sin(_time * 0.9 + kid.phase) * 0.34) + dodge_wave * 1.15)
	kid.pos = kid.pos.lerp(desired, 1.0 - exp(-10.0 * delta))
	kid.root.position = Vector3(kid.pos.x, 0.0, kid.pos.z)

	var visual := kid.visual
	if stunned:
		# Staggered: the Knockout blend knocks the kid flat, then it gets up.
		visual.rotation.z = lerp_angle(visual.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))
		visual.rotation.x = lerp_angle(visual.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
		visual.position.y = lerpf(visual.position.y, 0.0, 1.0 - exp(-10.0 * delta))
		kid.model.set_knockout(1.0)
		kid.model.set_aim(0.0)
		kid.held.visible = false
		return

	visual.rotation.z = lerp_angle(visual.rotation.z, 0.0, 1.0 - exp(-9.0 * delta))
	var hop := absf(dodge_wave) * 0.35
	visual.position.y = lerpf(visual.position.y, hop, 1.0 - exp(-14.0 * delta))
	var lean := -0.03 if kid.windup > 0.0 else 0.0
	visual.rotation.x = lerp_angle(visual.rotation.x, lean, 1.0 - exp(-8.0 * delta))

	# Blend tree: light bounce on the spot, Aim hold while winding up and the
	# Throw one-shot fired on release.
	kid.model.drive_anim_smooth(0.35, 0.0, 1.0 if kid.windup > 0.0 else 0.0, delta)
	kid.model.set_knockout(0.0)
	kid.held.visible = kid.windup > 0.0 or kid.throw_anim > 0.45


func _begin_throw(kid: BattleKid) -> void:
	var enemies: Array[BattleKid] = []
	for other in _kids:
		if other.team != kid.team and other.stagger_t <= 0.0 and other.ragdoll_t <= 0.0 and other.getup_t <= 0.0:
			enemies.append(other)
	if enemies.is_empty():
		kid.think_t = 0.25
		return
	kid.target = enemies[_rng.randi() % enemies.size()]
	kid.windup = WINDUP_TIME
	kid.think_t = _rng.randf_range(0.6, 1.2)


func _release_throw(kid: BattleKid) -> void:
	kid.throw_anim = 1.0
	kid.model.play_throw()
	var target := kid.target
	kid.target = null
	swing_count += 1
	if target == null or target.stagger_t > 0.0 or target.ragdoll_t > 0.0 or target.getup_t > 0.0:
		return
	# The target may hop aside; the ball is already committed to this spot.
	if _rng.randf() < DODGE_CHANCE:
		target.dodge_t = DODGE_TIME
		target.dodge_dir = 1.0 if _rng.randf() < 0.5 else -1.0
	# Lead the target's strafe a little so some shots land on moving kids.
	var flight := 0.55
	var lead_z := cos(_time * 0.9 + target.phase) * 0.34 * 0.9 * flight * 0.5
	var end := Vector3(target.pos.x, 1.05, target.pos.z + lead_z)
	var dir_x := 1.0 if kid.team == RED else -1.0
	var start := Vector3(kid.pos.x + dir_x * 0.6, 1.38, kid.pos.z + 0.1)

	var ball_node := Node3D.new()
	ball_node.name = "BattleBall"
	add_child(ball_node)
	var mesh := GameVisuals.sphere(ball_node, 0.17, Vector3.ZERO, Color("f8fbff"), Vector3.ONE, "BallMesh")
	var outline_mesh := SphereMesh.new()
	outline_mesh.radius = 0.17
	outline_mesh.height = 0.34
	outline_mesh.radial_segments = 14
	outline_mesh.rings = 7
	outline_mesh.material = Snowball.make_outline_material(Color("b5172b") if kid.team == RED else Color("1d4ed8"), 0.035)
	var outline := MeshInstance3D.new()
	outline.name = "Outline"
	outline.mesh = outline_mesh
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.add_child(outline)
	ball_node.position = start

	var ball := BattleBall.new()
	ball.node = ball_node
	ball.start = start
	ball.end = end
	ball.dur = clampf(Vector2(end.x - start.x, end.z - start.z).length() / 9.0, 0.34, 0.85)
	ball.arc = 1.0 + _rng.randf_range(0.0, 0.35)
	ball.team = kid.team
	ball.target = target
	_balls.append(ball)


func _update_balls(delta: float) -> void:
	for i in range(_balls.size() - 1, -1, -1):
		var ball := _balls[i]
		ball.t += delta / ball.dur
		var t := clampf(ball.t, 0.0, 1.0)
		var pos := ball.start.lerp(ball.end, t)
		pos.y += sin(t * PI) * ball.arc
		ball.node.position = pos
		if ball.t < 1.0:
			continue
		_spawn_splat(ball.end, 13)
		var target := ball.target
		if target != null and target.stagger_t <= 0.0 and target.ragdoll_t <= 0.0 and target.getup_t <= 0.0:
			var flat := Vector2(target.pos.x - ball.end.x, target.pos.z - ball.end.z).length()
			if flat <= 0.95:
				_hit_kid(target, ball.end - ball.start)
				if ball.team == RED:
					red_score += 1
				else:
					blue_score += 1
		ball.node.queue_free()
		_balls.remove_at(i)


## A snowball connected with `kid`: launch its real ragdoll (the KidRagdoll
## from the game's rival kids) and restore the standing kid at home after it
## settles. Falls back to the simple stagger if the model has no skeleton or
## the backdrop is not in a physics world.
func _hit_kid(kid: BattleKid, hit_dir: Vector3) -> void:
	if kid == null or kid.model == null:
		return
	kid.windup = 0.0
	kid.target = null
	kid.throw_anim = 0.0
	kid.dodge_t = 0.0
	kid.stagger_t = 0.0
	kid.held.visible = false
	# Normalise the visual so the skeleton is upright at unit scale when the
	# ragdoll captures its bone world poses.
	kid.pos = kid.home
	kid.root.position = Vector3(kid.home.x, 0.0, kid.home.z)
	kid.visual.scale = Vector3.ONE
	kid.visual.position = Vector3.ZERO
	kid.visual.rotation.x = 0.0
	kid.visual.rotation.z = 0.0
	var launched := false
	if is_inside_tree() and is_instance_valid(kid.model) and kid.model.is_inside_tree() and get_world_3d() != null:
		kid.model.ensure_built()
		if kid.model.skeleton != null:
			var flat := Vector3(hit_dir.x, 0.0, hit_dir.z)
			var back := Vector3(0.0, 0.0, 1.0 if kid.team == RED else -1.0)
			var launch := KidRagdoll.knock_launch(flat, back, KidRagdoll.KNOCK_SPEED, KidRagdoll.KNOCK_LIFT)
			launched = kid.model.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
	if launched:
		kid.ragdoll_t = RAGDOLL_TIME
		kid.getup_t = 0.0
		_active_ragdolls += 1
		_total_ragdolls += 1
		if kid.shadow != null and is_instance_valid(kid.shadow):
			kid.shadow.visible = false
	else:
		kid.stagger_t = STAGGER_TIME
		kid.model.play_hit()


## Ragdoll settled: stop the physics, snap the kid back to its home spot and
## start the short get-up blend.
func _finish_ragdoll(kid: BattleKid) -> void:
	if kid == null:
		return
	if kid.model != null and is_instance_valid(kid.model) and kid.model.is_ragdolled():
		kid.model.stop_ragdoll()
	_active_ragdolls = maxi(0, _active_ragdolls - 1)
	kid.ragdoll_t = 0.0
	kid.pos = kid.home
	kid.root.position = Vector3(kid.home.x, 0.0, kid.home.z)
	kid.root.rotation.y = FACE_YAW_RED if kid.team == RED else FACE_YAW_BLUE
	kid.visual.position = Vector3.ZERO
	kid.visual.rotation.x = 0.0
	kid.visual.rotation.z = 0.0
	kid.visual.scale = Vector3.ONE
	if kid.shadow != null and is_instance_valid(kid.shadow):
		kid.shadow.visible = true
		kid.shadow.scale = Vector3.ONE
	kid.model.set_knockout(0.0)
	kid.held.visible = false
	kid.getup_t = GETUP_TIME
	kid.think_t = _rng.randf_range(0.5, 1.0)


func _spawn_splat(pos: Vector3, amount: int) -> void:
	var burst := CPUParticles3D.new()
	burst.name = "MenuSplat"
	burst.amount = amount
	burst.lifetime = 0.42
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.randomness = 0.5
	burst.local_coords = false
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.gravity = Vector3(0.0, -8.0, 0.0)
	burst.initial_velocity_min = 1.4
	burst.initial_velocity_max = 3.4
	burst.scale_amount_min = 0.55
	burst.scale_amount_max = 1.1
	var puff := SphereMesh.new()
	puff.radius = 0.075
	puff.height = 0.15
	puff.radial_segments = 6
	puff.rings = 3
	puff.material = GameVisuals.mat(Color("f6faff"), 0.7)
	burst.mesh = puff
	burst.position = pos
	add_child(burst)
	burst.emitting = true
	_bursts.append({"node": burst, "t": 0.75})


func _update_bursts(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var entry: Dictionary = _bursts[i]
		var remaining := float(entry["t"]) - delta
		entry["t"] = remaining
		if remaining <= 0.0:
			var node: Variant = entry.get("node")
			if node is Node and is_instance_valid(node):
				(node as Node).queue_free()
			_bursts.remove_at(i)


# -- Teams --------------------------------------------------------------------

func _spawn_team(team: int) -> void:
	var homes: Array[Vector3] = RED_HOMES if team == RED else BLUE_HOMES
	for i in homes.size():
		var home: Vector3 = homes[i]
		var kid := BattleKid.new()
		kid.team = team
		kid.home = home
		kid.pos = home
		kid.phase = _rng.randf_range(0.0, TAU)
		kid.think_t = _rng.randf_range(0.35, 1.2)
		kid.root = Node3D.new()
		kid.root.name = ("RedKid%d" if team == RED else "BlueKid%d") % i
		add_child(kid.root)
		var coat: Color
		var hat: Color
		var scarf: Color
		if team == RED:
			coat = [Color("e63946"), Color("f2545b"), Color("d62839")][i]
			hat = [Color("b5172b"), Color("9d0208"), Color("c9184a")][i]
			scarf = [Color("ffd166"), Color("fff4e6"), Color("ffb703")][i]
		else:
			coat = [Color("3a86ff"), Color("2ec4b6"), Color("7c5cff")][i]
			hat = [Color("1d4ed8"), Color("0f766e"), Color("5b21b6")][i]
			scarf = [Color("e0f2fe"), Color("fef3c7"), Color("fde68a")][i]
		var skin: Color = KidVisual.SKIN_TONES[i % KidVisual.SKIN_TONES.size()]
		var rig := KidVisual.build(kid.root, coat, hat, scarf, skin, Color("fff7ed"))
		kid.visual = rig["visual"] as Node3D
		kid.shadow = rig["shadow"] as MeshInstance3D
		kid.model = rig["animator"] as KidModel
		kid.held = rig["held_snowball"] as MeshInstance3D
		kid.root.position = home
		kid.root.rotation.y = FACE_YAW_RED if team == RED else FACE_YAW_BLUE
		_kids.append(kid)


# -- Diorama ------------------------------------------------------------------

func _build_environment() -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "BattleEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("4f9fff")
	sky_mat.sky_horizon_color = Color("d9efff")
	sky_mat.ground_horizon_color = Color("eef6ff")
	sky_mat.ground_bottom_color = Color("dbe9fb")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.88, 1.0)
	env.ambient_light_energy = 0.84
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.04
	env.adjustment_saturation = 1.14
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "BattleSun"
	sun.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.32
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 38.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	add_child(sun)


func _build_arena() -> void:
	var ground := GameVisuals.box(self, Vector3(70.0, 0.2, 50.0), Vector3(0.0, -0.12, -6.0), Color("eef6ff"), Vector3.ZERO, "SnowGround")
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Floor collider (layer 1) so ragdolled kids land on the snow instead of
	# falling through the backdrop world.
	var floor_body := StaticBody3D.new()
	floor_body.name = "MenuFloorCollider"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	floor_body.position = Vector3(0.0, -0.12, -6.0)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(70.0, 0.2, 50.0)
	var floor_cs := CollisionShape3D.new()
	floor_cs.name = "Shape"
	floor_cs.shape = floor_shape
	floor_body.add_child(floor_cs)
	add_child(floor_body)

	# Icy play pad with soft team zones on each side.
	var pad := GameVisuals.sphere(self, 1.0, Vector3(0.0, -0.02, 0.0), Color("c6d8ee"), Vector3(10.6, 0.02, 5.2), "ArenaPad")
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pad_inner := GameVisuals.sphere(self, 1.0, Vector3(0.0, -0.008, 0.0), Color("dbe8f6"), Vector3(9.2, 0.02, 4.2), "ArenaPadInner")
	pad_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var red_zone := GameVisuals.sphere(self, 1.0, Vector3(-4.6, 0.002, 0.0), Color("ffd9dc"), Vector3(2.4, 0.02, 3.6), "RedZone")
	red_zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blue_zone := GameVisuals.sphere(self, 1.0, Vector3(4.6, 0.002, 0.0), Color("cfe3ff"), Vector3(2.4, 0.02, 3.6), "BlueZone")
	blue_zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# A snow pile in front of every kid keeps the middle of the arena clear.
	for z: float in [1.45, -0.05, -1.55]:
		_snow_pile(Vector3(-1.95, 0.0, z), 0.95, Color("f6faff"))
		_snow_pile(Vector3(1.95, 0.0, z), 0.95, Color("f6faff"))


func _snow_pile(pos: Vector3, pile_scale: float, color: Color) -> void:
	var pile := Node3D.new()
	pile.name = "MenuSnowPile"
	pile.position = pos
	pile.scale = Vector3.ONE * pile_scale
	add_child(pile)
	var shade := color.darkened(0.07)
	GameVisuals.sphere(pile, 0.60, Vector3(-0.62, 0.36, 0.02), shade, Vector3(0.95, 0.72, 0.9), "LumpL")
	GameVisuals.sphere(pile, 0.60, Vector3(0.62, 0.36, -0.02), shade, Vector3(0.95, 0.72, 0.9), "LumpR")
	GameVisuals.sphere(pile, 0.64, Vector3(0.0, 0.44, 0.0), color, Vector3(0.98, 0.84, 0.92), "LumpC")
	GameVisuals.sphere(pile, 0.40, Vector3(-0.22, 0.70, 0.06), color, Vector3(1.0, 0.72, 0.9), "TopL")
	GameVisuals.sphere(pile, 0.38, Vector3(0.26, 0.72, -0.06), color, Vector3(1.0, 0.70, 0.9), "TopR")


func _build_scenery() -> void:
	# Pastel houses at the back of the diorama.
	_simple_house(Vector3(-6.4, 0.0, -7.6), Color("f4a6a0"), Color("d1495b"), 1.18)
	_simple_house(Vector3(0.4, 0.0, -8.4), Color("9ad9c7"), Color("2a9d8f"), 1.05)
	_simple_house(Vector3(6.9, 0.0, -7.4), Color("ffe08a"), Color("4d6bfe"), 1.2)

	# Pines around the edges.
	var pine_spots: Array[Vector3] = [
		Vector3(-9.8, 0.0, -2.5), Vector3(-10.2, 0.0, 1.2), Vector3(9.9, 0.0, -2.2),
		Vector3(10.3, 0.0, 1.6), Vector3(-4.2, 0.0, -5.2), Vector3(4.6, 0.0, -5.4),
	]
	for i in pine_spots.size():
		_simple_tree(pine_spots[i], 1.15 + 0.15 * float(i % 3))

	# Lamp posts and a couple of presents frame the stage.
	_simple_lamp(Vector3(-8.4, 0.0, 2.9))
	_simple_lamp(Vector3(8.4, 0.0, 2.9))
	_present(Vector3(-7.6, 0.0, 3.6), Color("ef476f"), 1.0)
	_present(Vector3(7.7, 0.0, 3.8), Color("2ec4b6"), 1.1)
	# A snowman on the far left.
	var snowman := Node3D.new()
	snowman.name = "MenuSnowman"
	snowman.position = Vector3(-6.6, 0.0, 2.6)
	snowman.rotation.y = 0.5
	add_child(snowman)
	GameVisuals.sphere(snowman, 0.46, Vector3(0.0, 0.4, 0.0), Color("f6faff"), Vector3(1.0, 0.9, 1.0), "Body")
	GameVisuals.sphere(snowman, 0.34, Vector3(0.0, 0.98, 0.0), Color("f6faff"), Vector3.ONE, "Torso")
	GameVisuals.sphere(snowman, 0.24, Vector3(0.0, 1.44, 0.0), Color("f6faff"), Vector3.ONE, "Head")
	GameVisuals.sphere(snowman, 0.035, Vector3(-0.08, 1.49, -0.21), Color("1f2937"), Vector3.ONE, "EyeL")
	GameVisuals.sphere(snowman, 0.035, Vector3(0.08, 1.49, -0.21), Color("1f2937"), Vector3.ONE, "EyeR")
	GameVisuals.cone(snowman, 0.06, 0.28, Vector3(0.0, 1.43, -0.36), Color("ff8c1a"), Vector3(-90.0, 0.0, 0.0), "Nose")
	GameVisuals.cylinder(snowman, 0.27, 0.30, 0.11, Vector3(0.0, 1.24, 0.0), Color("e63946"), Vector3.ZERO, "Scarf")
	GameVisuals.cylinder(snowman, 0.17, 0.22, 0.2, Vector3(0.0, 1.7, 0.0), Color("2b3a55"), Vector3.ZERO, "Hat")
	GameVisuals.cylinder(snowman, 0.29, 0.29, 0.05, Vector3(0.0, 1.62, 0.0), Color("2b3a55"), Vector3.ZERO, "HatBrim")


func _simple_house(pos: Vector3, wall: Color, accent: Color, house_scale: float) -> void:
	var house := Node3D.new()
	house.name = "MenuHouse"
	house.position = pos
	house.scale = Vector3.ONE * house_scale
	add_child(house)
	var snow := Color("f6faff")
	GameVisuals.box(house, Vector3(4.6, 2.6, 3.0), Vector3(0.0, 1.3, 0.0), wall, Vector3.ZERO, "Walls")
	GameVisuals.box(house, Vector3(3.2, 0.24, 3.8), Vector3(1.32, 3.28, 0.0), snow, Vector3(0.0, 0.0, -33.0), "RoofSlabR")
	GameVisuals.box(house, Vector3(3.2, 0.24, 3.8), Vector3(-1.32, 3.28, 0.0), snow, Vector3(0.0, 0.0, 33.0), "RoofSlabL")
	GameVisuals.box(house, Vector3(0.3, 0.16, 3.86), Vector3(0.0, 4.14, 0.0), accent, Vector3.ZERO, "RoofRidge")
	GameVisuals.box(house, Vector3(0.56, 1.3, 0.56), Vector3(1.2, 3.72, 0.5), Color("b5654f"), Vector3.ZERO, "Chimney")
	GameVisuals.box(house, Vector3(0.7, 0.14, 0.7), Vector3(1.2, 4.42, 0.5), snow, Vector3.ZERO, "ChimneySnow")
	GameVisuals.box(house, Vector3(0.86, 1.7, 0.08), Vector3(0.0, 0.85, -1.53), Color("6b4226"), Vector3.ZERO, "Door")
	GameVisuals.box(house, Vector3(1.06, 1.9, 0.06), Vector3(0.0, 0.95, -1.5), Color("fffaf0"), Vector3.ZERO, "DoorFrame")
	GameVisuals.box(house, Vector3(1.36, 0.12, 0.5), Vector3(0.0, 2.0, -1.7), accent, Vector3.ZERO, "Awning")
	var win_mat := GameVisuals.mat(Color("ffe7a0"), 0.5, 0.6)
	for wx: float in [-1.45, 1.45]:
		GameVisuals.box(house, Vector3(0.96, 0.96, 0.08), Vector3(wx, 1.5, -1.51), Color("fffaf0"), Vector3.ZERO, "WindowFrame")
		var glass := GameVisuals.box(house, Vector3(0.76, 0.76, 0.08), Vector3(wx, 1.5, -1.56), Color("ffe7a0"), Vector3.ZERO, "WindowGlass")
		glass.material_override = win_mat
		GameVisuals.box(house, Vector3(0.07, 0.78, 0.06), Vector3(wx, 1.5, -1.6), Color("fffaf0"), Vector3.ZERO, "WindowBarV")
		GameVisuals.box(house, Vector3(0.78, 0.07, 0.06), Vector3(wx, 1.5, -1.6), Color("fffaf0"), Vector3.ZERO, "WindowBarH")


func _simple_tree(pos: Vector3, tree_scale: float) -> void:
	var tree := Node3D.new()
	tree.name = "MenuPine"
	tree.position = pos
	tree.scale = Vector3.ONE * tree_scale
	add_child(tree)
	var snow := Color("f6faff")
	GameVisuals.cylinder(tree, 0.15, 0.21, 1.2, Vector3(0.0, 0.6, 0.0), Color("8a5a3c"), Vector3.ZERO, "Trunk")
	GameVisuals.cone(tree, 1.1, 1.6, Vector3(0.0, 1.7, 0.0), Color("2f9270"), Vector3.ZERO, "Tier1")
	GameVisuals.cone(tree, 0.84, 0.78, Vector3(0.0, 2.24, 0.0), snow, Vector3.ZERO, "Snow1")
	GameVisuals.cone(tree, 0.86, 1.35, Vector3(0.0, 2.52, 0.0), Color("3aa67f"), Vector3.ZERO, "Tier2")
	GameVisuals.cone(tree, 0.58, 0.62, Vector3(0.0, 2.94, 0.0), snow, Vector3.ZERO, "Snow2")
	GameVisuals.cone(tree, 0.62, 1.1, Vector3(0.0, 3.2, 0.0), Color("2f9270"), Vector3.ZERO, "Tier3")
	GameVisuals.cone(tree, 0.34, 0.42, Vector3(0.0, 3.5, 0.0), snow, Vector3.ZERO, "Snow3")


func _simple_lamp(pos: Vector3) -> void:
	var lamp := Node3D.new()
	lamp.name = "MenuLamp"
	lamp.position = pos
	add_child(lamp)
	var iron := Color("2b3a55")
	GameVisuals.cylinder(lamp, 0.12, 0.2, 0.24, Vector3(0.0, 0.12, 0.0), iron, Vector3.ZERO, "Base")
	GameVisuals.cylinder(lamp, 0.06, 0.075, 3.3, Vector3(0.0, 1.82, 0.0), iron, Vector3.ZERO, "Pole")
	var glow := Color("ffd98a")
	var bulb := GameVisuals.sphere(lamp, 0.2, Vector3(0.0, 3.5, 0.0), glow, Vector3.ONE, "Bulb")
	bulb.material_override = GameVisuals.mat(glow, 0.4, 1.6)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GameVisuals.cylinder(lamp, 0.1, 0.24, 0.14, Vector3(0.0, 3.72, 0.0), iron, Vector3.ZERO, "Cap")


func _present(pos: Vector3, wrap: Color, present_scale: float) -> void:
	var gift := Node3D.new()
	gift.name = "MenuPresent"
	gift.position = pos
	gift.scale = Vector3.ONE * present_scale
	gift.rotation.y = 0.35
	add_child(gift)
	var ribbon := Color("fff4d6")
	GameVisuals.box(gift, Vector3(0.9, 0.7, 0.9), Vector3(0.0, 0.35, 0.0), wrap, Vector3.ZERO, "Box")
	GameVisuals.box(gift, Vector3(0.2, 0.73, 0.93), Vector3(0.0, 0.36, 0.0), ribbon, Vector3.ZERO, "RibbonX")
	GameVisuals.box(gift, Vector3(0.93, 0.73, 0.2), Vector3(0.0, 0.36, 0.0), ribbon, Vector3.ZERO, "RibbonZ")
	GameVisuals.sphere(gift, 0.12, Vector3(-0.1, 0.78, 0.0), ribbon, Vector3(1.2, 0.75, 0.9), "BowL")
	GameVisuals.sphere(gift, 0.12, Vector3(0.1, 0.78, 0.0), ribbon, Vector3(1.2, 0.75, 0.9), "BowR")


func _build_snowfall() -> void:
	var snow := CPUParticles3D.new()
	snow.name = "MenuSnowfall"
	snow.amount = 90 if OS.has_feature("mobile") else 150
	snow.lifetime = 6.0
	snow.preprocess = 6.0
	snow.emitting = true
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(14.0, 0.4, 7.0)
	snow.direction = Vector3(0.0, -1.0, 0.0)
	snow.spread = 20.0
	snow.gravity = Vector3(0.4, -0.85, 0.0)
	snow.initial_velocity_min = 1.0
	snow.initial_velocity_max = 2.0
	snow.scale_amount_min = 0.10
	snow.scale_amount_max = 0.19
	snow.color = Color(1.0, 1.0, 1.0, 0.92)
	var flake := SphereMesh.new()
	flake.radius = 0.5
	flake.height = 1.0
	flake.radial_segments = 6
	flake.rings = 3
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 1.0, 1.0, 0.92)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = fm
	snow.mesh = flake
	snow.position = Vector3(0.0, 7.5, 2.0)
	add_child(snow)
