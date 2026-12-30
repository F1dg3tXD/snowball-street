class_name KidRagdoll
extends Node3D
## Physics ragdoll for KidModel.
##
## One RigidBody3D per body part, with a collider fitted to the skinned
## vertices that belong to that bone in models/kid.glb (the Kid_Body and
## Kid_Head meshes). Body transforms start at the current bone poses, so the
## ragdoll starts exactly where the kid was standing, jumping or running.
##
## Joints are Generic6DOFJoint3D ball joints: the pivot sits on the child bone
## head (shoulder, elbow, wrist, hip, knee, ankle, neck, spine, scarf root) and
## the linear axes are locked to zero. The angular limits are in radians,
## measured in the joint frame: the kid's own upright frame at the moment the
## ragdoll starts (x = right, y = up, z = back, so it follows the facing yaw):
##   x = pitch (forward/back, right-hand rule: +x lifts a hanging limb forward),
##   y = twist (around the vertical), z = roll.
## Elbows and knees only bend one way, like real elbows and knees.
##
## While active the ragdoll turns the AnimationTree off and writes each body's
## transform back onto the Skeleton3D bones every physics frame, so the skinned
## meshes fold with the physical bodies.

## Physics layer 16 (bit 5) is the ragdoll layer: ragdolls collide with the
## ground, walls and props (layer 1), with each other, and with the standing
## player (layer 2) and rival (layer 4) bodies, so a kid can walk into a
## downed body while it is still on screen. Snowballs do not collide with
## ragdolls. `set_solid(false)` turns the body collision off for a rival kid
## once its ragdoll has fully faded out.
const LAYER := 16
const MASK := 1 | 2 | 4 | LAYER

## Knock-out launch: horizontal speed along the hit direction and upward speed,
## in metres per second. Downed remote kids use a softer backward fall because
## the knock direction is not sent over the network.
const KNOCK_SPEED := 3.4
const KNOCK_LIFT := 2.5
const REMOTE_KNOCK_SPEED := 1.9
const REMOTE_KNOCK_LIFT := 2.0

## Body parts in skeleton bone-local space (Godot rest space: each bone's +Y
## runs from its head to its tail; the torso bones' axes are world axes).
## "at" is the collider centre and the shape sizes come from the measured
## bounds of the vertices weighted to that bone (see DOCUMENTATION.md).
## "joint" is the parent body; "ang" is [x, y, z] pairs of [lower, upper] radians
## in the right-hand rule about the kid frame axes (see the file header).
const BODIES: Array[Dictionary] = [
	{"bone": "Hips", "shape": "box", "size": Vector3(0.42, 0.25, 0.32),
		"at": Vector3(0.0, -0.010, 0.002), "mass": 5.5},
	{"bone": "Spine", "shape": "box", "size": Vector3(0.32, 0.17, 0.26),
		"at": Vector3(0.0, 0.090, -0.013), "mass": 4.5,
		"joint": "Hips", "ang": [Vector2(-0.35, 0.45), Vector2(-0.35, 0.35), Vector2(-0.30, 0.30)]},
	{"bone": "Chest", "shape": "box", "size": Vector3(0.34, 0.20, 0.33),
		"at": Vector3(0.0, 0.113, 0.014), "mass": 6.5,
		"joint": "Spine", "ang": [Vector2(-0.30, 0.45), Vector2(-0.35, 0.35), Vector2(-0.30, 0.30)]},
	{"bone": "Neck", "shape": "capsule", "radius": 0.100, "height": 0.21,
		"at": Vector3(0.0, 0.035, -0.005), "mass": 0.9,
		"joint": "Chest", "ang": [Vector2(-0.45, 0.55), Vector2(-0.55, 0.55), Vector2(-0.40, 0.40)]},
	{"bone": "Head", "shape": "capsule", "radius": 0.150, "height": 0.42,
		"at": Vector3(0.0, 0.208, 0.006), "mass": 3.2,
		"joint": "Neck", "ang": [Vector2(-0.45, 0.45), Vector2(-0.65, 0.65), Vector2(-0.40, 0.40)]},
	{"bone": "PomPom", "shape": "sphere", "radius": 0.052,
		"at": Vector3(0.0, 0.060, 0.018), "mass": 0.15,
		"joint": "Head", "ang": [Vector2(-0.6, 0.6), Vector2(-1.5, 1.5), Vector2(-0.6, 0.6)]},

	# Arms: mitten capsule, cuff-to-elbow forearm, sleeve capsule. The shoulder
	# joint hangs off the chest body (the clavicles are inside the shoulders).
	{"bone": "UpperArm_R", "shape": "capsule", "radius": 0.058, "height": 0.26,
		"at": Vector3(0.0, 0.080, 0.0), "mass": 1.1,
		"joint": "Chest", "ang": [Vector2(-1.1, 2.4), Vector2(-0.9, 0.9), Vector2(-1.4, 1.4)]},
	{"bone": "LowerArm_R", "shape": "capsule", "radius": 0.068, "height": 0.225,
		"at": Vector3(0.0, 0.104, 0.0), "mass": 0.9,
		"joint": "UpperArm_R", "ang": [Vector2(-0.12, 2.35), Vector2(-0.25, 0.25), Vector2(-0.25, 0.25)]},
	{"bone": "Hand_R", "shape": "capsule", "radius": 0.053, "height": 0.18,
		"at": Vector3(0.0, 0.074, 0.005), "mass": 0.55,
		"joint": "LowerArm_R", "ang": [Vector2(-0.6, 0.6), Vector2(-0.3, 0.3), Vector2(-0.5, 0.5)]},
	{"bone": "UpperArm_L", "shape": "capsule", "radius": 0.058, "height": 0.26,
		"at": Vector3(0.0, 0.080, 0.0), "mass": 1.1,
		"joint": "Chest", "ang": [Vector2(-1.1, 2.4), Vector2(-0.9, 0.9), Vector2(-1.4, 1.4)]},
	{"bone": "LowerArm_L", "shape": "capsule", "radius": 0.068, "height": 0.225,
		"at": Vector3(0.0, 0.104, 0.0), "mass": 0.9,
		"joint": "UpperArm_L", "ang": [Vector2(-0.12, 2.35), Vector2(-0.25, 0.25), Vector2(-0.25, 0.25)]},
	{"bone": "Hand_L", "shape": "capsule", "radius": 0.053, "height": 0.18,
		"at": Vector3(0.0, 0.074, 0.005), "mass": 0.55,
		"joint": "LowerArm_L", "ang": [Vector2(-0.6, 0.6), Vector2(-0.3, 0.3), Vector2(-0.5, 0.5)]},

	# Legs: boot box (flat sole, aligned to the rest-world boot), shin capsule
	# (calf and boot shaft), thigh capsule (trouser leg).
	{"bone": "UpperLeg_R", "shape": "capsule", "radius": 0.072, "height": 0.215,
		"at": Vector3(0.0, 0.127, 0.003), "mass": 2.3,
		"joint": "Hips", "ang": [Vector2(-0.9, 1.9), Vector2(-0.5, 0.5), Vector2(-0.85, 0.85)]},
	{"bone": "LowerLeg_R", "shape": "capsule", "radius": 0.067, "height": 0.195,
		"at": Vector3(0.0, 0.095, 0.0), "mass": 1.7,
		"joint": "UpperLeg_R", "ang": [Vector2(-2.35, 0.10), Vector2(-0.15, 0.15), Vector2(-0.15, 0.15)]},
	{"bone": "Foot_R", "shape": "box", "size": Vector3(0.10, 0.165, 0.27),
		"at": Vector3(0.0, -0.0525, -0.050), "rest_box": true, "mass": 0.95,
		"joint": "LowerLeg_R", "ang": [Vector2(-0.6, 0.6), Vector2(-0.35, 0.35), Vector2(-0.45, 0.45)]},
	{"bone": "UpperLeg_L", "shape": "capsule", "radius": 0.072, "height": 0.215,
		"at": Vector3(0.0, 0.127, 0.003), "mass": 2.3,
		"joint": "Hips", "ang": [Vector2(-0.9, 1.9), Vector2(-0.5, 0.5), Vector2(-0.85, 0.85)]},
	{"bone": "LowerLeg_L", "shape": "capsule", "radius": 0.067, "height": 0.195,
		"at": Vector3(0.0, 0.095, 0.0), "mass": 1.7,
		"joint": "UpperLeg_L", "ang": [Vector2(-2.35, 0.10), Vector2(-0.15, 0.15), Vector2(-0.15, 0.15)]},
	{"bone": "Foot_L", "shape": "box", "size": Vector3(0.10, 0.165, 0.27),
		"at": Vector3(0.0, -0.0525, -0.050), "rest_box": true, "mass": 0.95,
		"joint": "LowerLeg_L", "ang": [Vector2(-0.6, 0.6), Vector2(-0.35, 0.35), Vector2(-0.45, 0.45)]},

	# Scarf tails: light ribbon capsules with pom-pom ends.
	{"bone": "ScarfA1", "shape": "capsule", "radius": 0.034, "height": 0.13,
		"at": Vector3(0.016, 0.100, -0.006), "mass": 0.12,
		"joint": "Neck", "ang": [Vector2(-1.1, 1.1), Vector2(-0.8, 0.8), Vector2(-1.0, 1.0)]},
	{"bone": "ScarfA2", "shape": "capsule", "radius": 0.036, "height": 0.15,
		"at": Vector3(0.018, 0.100, -0.028), "mass": 0.12,
		"joint": "ScarfA1", "ang": [Vector2(-1.1, 1.1), Vector2(-0.8, 0.8), Vector2(-1.0, 1.0)]},
	{"bone": "ScarfB1", "shape": "capsule", "radius": 0.032, "height": 0.11,
		"at": Vector3(-0.019, 0.085, -0.002), "mass": 0.12,
		"joint": "Neck", "ang": [Vector2(-1.1, 1.1), Vector2(-0.8, 0.8), Vector2(-1.0, 1.0)]},
	{"bone": "ScarfB2", "shape": "capsule", "radius": 0.036, "height": 0.17,
		"at": Vector3(-0.024, 0.090, 0.006), "mass": 0.12,
		"joint": "ScarfB1", "ang": [Vector2(-1.1, 1.1), Vector2(-0.8, 0.8), Vector2(-1.0, 1.0)]},
]

## Extra cull margin for the skinned meshes while bones fly far from the
## skeleton node; KidModel uses 0.6 when standing.
const RAGDOLL_CULL_MARGIN := 2.5

var _model: KidModel
var _skeleton: Skeleton3D
var _bodies: Dictionary = {}      # bone name -> RigidBody3D
var _sim_bones: Dictionary = {}   # bone index -> RigidBody3D
var _bone_ids: Dictionary = {}    # bone name -> bone index
var _base_local: Dictionary = {}  # bone index -> local pose for un-simulated bones
var _active := false
var _solid := true
var _rng := RandomNumberGenerator.new()


## Build the launch velocity and tumble for a knock-out. `flat_dir` is the
## horizontal direction the snowball was travelling; `fallback` is the
## horizontal direction the kid falls when `flat_dir` is (near) zero. Returns
## [velocity, spin] (Vector3, Vector3) with a small random drift and wobble.
static func knock_launch(flat_dir: Vector3, fallback: Vector3, speed: float, lift: float) -> Array:
	var flat := Vector3(flat_dir.x, 0.0, flat_dir.z)
	if flat.length() <= 0.05:
		flat = Vector3(fallback.x, 0.0, fallback.z)
	if flat.length() > 0.05:
		flat = flat.normalized()
	else:
		flat = Vector3.FORWARD
	var velocity := flat * speed + Vector3.UP * lift
	velocity.x += randf_range(-0.45, 0.45)
	velocity.z += randf_range(-0.45, 0.45)
	var spin := Vector3(-flat.z, randf_range(-1.0, 1.0), flat.x) * 2.0
	return [velocity, spin]


## Start the ragdoll for `model`. `velocity` is the launch velocity (m/s) given
## to every body and `spin` the base angular velocity (rad/s) added to the torso
## with a small random wobble on every part. Returns false when the model has
## no skeleton. Safe to call on an active ragdoll (it restarts).
func start(model: KidModel, velocity: Vector3 = Vector3.ZERO, spin: Vector3 = Vector3.ZERO) -> bool:
	if model == null or model.skeleton == null:
		return false
	if _active:
		stop()
	_solid = true
	_model = model
	_skeleton = model.skeleton
	top_level = true
	global_transform = Transform3D.IDENTITY
	var skel := _skeleton
	skel.force_update_all_bone_transforms()
	var skel_xf := skel.global_transform
	var count := skel.get_bone_count()
	_bone_ids.clear()
	_base_local.clear()
	_sim_bones.clear()
	_bodies.clear()
	var world_pose: Array[Transform3D] = []
	world_pose.resize(count)
	for i in count:
		_bone_ids[skel.get_bone_name(i)] = i
		_base_local[i] = skel.get_bone_pose(i)
		world_pose[i] = skel_xf * skel.get_bone_global_pose(i)
	_rng.randomize()
	var mat := PhysicsMaterial.new()
	mat.friction = 0.75
	mat.bounce = 0.04

	# Bodies.
	for spec_v: Dictionary in BODIES:
		var bone := String(spec_v["bone"])
		if not _bone_ids.has(bone):
			continue
		var bi := int(_bone_ids[bone])
		var body := RigidBody3D.new()
		body.name = "RB_" + bone
		body.mass = float(spec_v["mass"])
		body.collision_layer = LAYER
		body.collision_mask = MASK
		body.physics_material_override = mat
		body.linear_damp = 0.05
		body.angular_damp = 0.6
		body.continuous_cd = true
		body.can_sleep = true
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		cs.shape = _make_shape(spec_v)
		cs.transform = _shape_transform(skel.get_bone_global_rest(bi), spec_v)
		body.add_child(cs)
		add_child(body)
		var pose := world_pose[bi]
		body.global_transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
		_bodies[bone] = body
		_sim_bones[bi] = body

	# The joint frame is the kid's upright frame: right (x), up (y), back (z).
	# It follows the facing yaw of the model, so elbows and knees keep bending
	# the right way whichever way the kid faces.
	var skel_basis := skel_xf.basis.orthonormalized()
	var kid_right := Vector3(skel_basis.x.x, 0.0, skel_basis.x.z)
	if kid_right.length_squared() < 0.000001:
		kid_right = Vector3.RIGHT
	kid_right = kid_right.normalized()
	var kid_frame := Basis(kid_right, Vector3.UP, kid_right.cross(Vector3.UP))

	# Joints (after every body exists, so the node paths resolve).
	for spec_v: Dictionary in BODIES:
		if not spec_v.has("joint"):
			continue
		var bone := String(spec_v["bone"])
		var parent_name := String(spec_v["joint"])
		var child_body := _bodies.get(bone) as RigidBody3D
		var parent_body := _bodies.get(parent_name) as RigidBody3D
		if child_body == null or parent_body == null:
			continue
		var bi := int(_bone_ids[bone])
		var joint := Generic6DOFJoint3D.new()
		joint.name = "J_" + bone
		add_child(joint)
		# The pivot is the child bone head: shoulder, elbow, hip, knee, ankle...
		joint.global_transform = Transform3D(kid_frame, world_pose[bi].origin)
		joint.node_a = joint.get_path_to(parent_body)
		joint.node_b = joint.get_path_to(child_body)
		joint.exclude_nodes_from_collision = true
		var ang: Array = spec_v["ang"] as Array
		for axis_i in 3:
			var axis: String = ["x", "y", "z"][axis_i]
			joint.set("linear_limit_%s/enabled" % axis, true)
			joint.set("linear_limit_%s/lower_distance" % axis, 0.0)
			joint.set("linear_limit_%s/upper_distance" % axis, 0.0)
			joint.set("angular_limit_%s/enabled" % axis, true)
			var lim: Vector2 = ang[axis_i] as Vector2
			# In Jolt Physics the 6DOF angular limits run clockwise-positive and
			# the wrapper maps Godot [lower, upper] to Jolt [-upper, -lower], so
			# negate and swap to get right-hand-rule angles in the kid frame.
			joint.set("angular_limit_%s/lower_angle" % axis, -lim.y)
			joint.set("angular_limit_%s/upper_angle" % axis, -lim.x)

	# Launch velocity and flailing.
	for bone_v: Variant in _bodies.keys():
		var body := _bodies[bone_v] as RigidBody3D
		var drift := Vector3(_rng.randf_range(-0.30, 0.30), _rng.randf_range(-0.10, 0.30), _rng.randf_range(-0.30, 0.30))
		body.linear_velocity = velocity + drift
		var wobble := Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.6, 1.6))
		body.angular_velocity = spin + wobble

	# The ragdoll takes over the skeleton from the animation tree.
	if model.anim_tree != null:
		model.anim_tree.active = false
	for mi: MeshInstance3D in model.meshes:
		if is_instance_valid(mi):
			mi.extra_cull_margin = RAGDOLL_CULL_MARGIN
	_active = true
	set_physics_process(true)
	_drive_skeleton()
	return true


## Stop simulating and remove every physics body and joint.
func stop() -> void:
	if not _active:
		return
	_active = false
	set_physics_process(false)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_bodies.clear()
	_sim_bones.clear()
	_bone_ids.clear()
	_base_local.clear()
	if _model != null:
		for mi: MeshInstance3D in _model.meshes:
			if is_instance_valid(mi):
				mi.extra_cull_margin = KidModel.CULL_MARGIN
	_model = null
	_skeleton = null


func is_active() -> bool:
	return _active


## Turn physics collision on or off for every ragdoll body. A knocked-out rival
## body is solid while it is visible and stops blocking the player once it has
## fully faded out.
func set_solid(enabled: bool) -> void:
	_solid = enabled
	for body_v: Variant in _bodies.values():
		var body := body_v as RigidBody3D
		if body == null or not is_instance_valid(body):
			continue
		body.collision_layer = LAYER if enabled else 0
		body.collision_mask = MASK if enabled else 0


func is_solid() -> bool:
	return _solid


## World position of the pelvis body (for the ground shadow while downed).
func hip_position() -> Vector3:
	var body := _bodies.get("Hips") as RigidBody3D
	if body != null and is_instance_valid(body):
		return body.global_position
	return global_position


## Bone name of a simulated body, e.g. for tests and debug drawing.
func body_for_bone(bone: String) -> RigidBody3D:
	return _bodies.get(bone) as RigidBody3D


## All simulated bodies, in BODIES order.
func bodies() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for spec_v: Dictionary in BODIES:
		var body := _bodies.get(String(spec_v["bone"])) as RigidBody3D
		if body != null and is_instance_valid(body):
			out.append(body)
	return out


func _physics_process(_delta: float) -> void:
	if _active:
		_drive_skeleton()


## Copy the physics bodies onto the skeleton bones. Simulated bones take their
## world pose from their body; un-simulated bones (Root, the two clavicles) keep
## the local pose they had when the ragdoll started and ride on their parent.
func _drive_skeleton() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	var inv := _skeleton.global_transform.affine_inverse()
	var count := _skeleton.get_bone_count()
	var global: Array[Transform3D] = []
	global.resize(count)
	for i in count:
		var parent := _skeleton.get_bone_parent(i)
		var parent_global := Transform3D.IDENTITY
		if parent >= 0 and parent < i:
			parent_global = global[parent]
		var body := _sim_bones.get(i) as RigidBody3D
		if body != null and is_instance_valid(body):
			var t := inv * body.global_transform
			global[i] = Transform3D(t.basis.orthonormalized(), t.origin)
			_skeleton.set_bone_pose(i, parent_global.affine_inverse() * global[i])
		else:
			var local: Transform3D = _base_local.get(i, Transform3D.IDENTITY) as Transform3D
			global[i] = parent_global * local


func _make_shape(spec: Dictionary) -> Shape3D:
	match String(spec["shape"]):
		"box":
			var box := BoxShape3D.new()
			box.size = spec["size"] as Vector3
			return box
		"capsule":
			var cap := CapsuleShape3D.new()
			cap.radius = float(spec["radius"])
			cap.height = float(spec["height"])
			return cap
		_:
			var ball := SphereShape3D.new()
			ball.radius = float(spec["radius"])
			return ball


## Collision shape transform in bone-local space. Normal shapes are already in
## bone axes ("at" along the bone); the boot box ("rest_box") is axis-aligned
## in the rest world (flat sole on the ground) and is converted to bone space.
func _shape_transform(rest: Transform3D, spec: Dictionary) -> Transform3D:
	var at := spec["at"] as Vector3
	if bool(spec.get("rest_box", false)):
		var inv := rest.basis.transposed()
		return Transform3D(Basis(inv), inv * at)
	return Transform3D(Basis.IDENTITY, at)
