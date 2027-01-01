class_name PhysicsProp
extends RigidBody3D
## Knock-over physics prop: trash cans and cardboard boxes. They block
## snowballs and count as cover for the player, can be shoved or knocked over
## by snowball hits, and (with the "Do U Lift" card) can be picked up and worn
## as a temporary shield.

enum Kind { TRASHCAN, BOX }

const GROUP := "physics_props"
const TRASHCAN_HP := 4
const BOX_HP := 2
const TRASHCAN_TOP := 0.95
const BOX_TOP := 0.64
const TRASHCAN_HALF := Vector2(0.44, 0.44)
const BOX_HALF := Vector2(0.43, 0.43)

signal broken(prop: PhysicsProp, pos: Vector3)
## The local kid picked this prop up to wear it as a shield (Do U Lift).
signal taken(prop: PhysicsProp)

var kind: Kind = Kind.TRASHCAN
var hp := TRASHCAN_HP
var max_hp := TRASHCAN_HP
var alive := true
var held := false
var _visual: Node3D
var _punch := 0.0
var _broken := false
var _remote_removed := false


func setup(p_kind: Kind) -> void:
	kind = p_kind
	max_hp = TRASHCAN_HP if kind == Kind.TRASHCAN else BOX_HP
	hp = max_hp
	name = "Prop_Trashcan" if kind == Kind.TRASHCAN else "Prop_Box"


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("cover")
	collision_layer = 1
	collision_mask = 1 | 2 | 4
	mass = 2.4 if kind == Kind.TRASHCAN else 0.95
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.08 if kind == Kind.TRASHCAN else 0.02
	mat.friction = 0.72 if kind == Kind.TRASHCAN else 0.9
	physics_material_override = mat
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	if kind == Kind.TRASHCAN:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.42
		cyl.height = TRASHCAN_TOP
		shape.shape = cyl
		shape.position = Vector3(0.0, TRASHCAN_TOP * 0.5, 0.0)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(0.82, BOX_TOP, 0.82)
		shape.shape = box
		shape.position = Vector3(0.0, BOX_TOP * 0.5, 0.0)
	add_child(shape)
	add_trashcan_visual(_visual) if kind == Kind.TRASHCAN else add_box_visual(_visual)


static func add_trashcan_visual(parent: Node3D) -> void:
	# Blender trash can model (tools/blender_build_rem_props.py); the old
	# code-built cylinders stay as a fallback when the GLB is missing.
	if parent != null and StreetPropLibrary.spawn(parent, "rem_trashcan", Vector3.ZERO, 0.0) != null:
		return
	var body := MeshInstance3D.new()
	body.name = "Body"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.39
	cyl.bottom_radius = 0.35
	cyl.height = 0.84
	cyl.radial_segments = 14
	cyl.material = GameVisuals.mat(Color("64748b"), 0.55, 0.45)
	body.mesh = cyl
	body.position = Vector3(0.0, 0.42, 0.0)
	parent.add_child(body)
	var rib := MeshInstance3D.new()
	var rib_mesh := CylinderMesh.new()
	rib_mesh.top_radius = 0.41
	rib_mesh.bottom_radius = 0.41
	rib_mesh.height = 0.08
	rib_mesh.radial_segments = 14
	rib_mesh.material = GameVisuals.mat(Color("94a3b8"), 0.45, 0.55)
	rib.mesh = rib_mesh
	rib.position = Vector3(0.0, 0.72, 0.0)
	parent.add_child(rib)
	var lid := MeshInstance3D.new()
	lid.name = "Lid"
	var lid_mesh := CylinderMesh.new()
	lid_mesh.top_radius = 0.43
	lid_mesh.bottom_radius = 0.46
	lid_mesh.height = 0.09
	lid_mesh.radial_segments = 14
	lid_mesh.material = GameVisuals.mat(Color("475569"), 0.5, 0.55)
	lid.mesh = lid_mesh
	lid.position = Vector3(0.0, 0.875, 0.0)
	parent.add_child(lid)
	var handle := GameVisuals.box(parent, Vector3(0.34, 0.07, 0.10), Vector3(0.0, 0.95, 0.0), Color("334155"))
	handle.name = "Handle"


static func add_box_visual(parent: Node3D) -> void:
	# Blender cardboard box model; the old code-built boxes stay as a fallback.
	if parent != null and StreetPropLibrary.spawn(parent, "rem_cardboard_box", Vector3.ZERO, 0.0) != null:
		return
	var body := GameVisuals.box(parent, Vector3(0.8, 0.58, 0.8), Vector3(0.0, 0.30, 0.0), Color("b08968"))
	body.name = "Body"
	GameVisuals.box(parent, Vector3(0.82, 0.07, 0.18), Vector3(0.0, 0.60, 0.0), Color("e6ccb2")).name = "TapeTop"
	GameVisuals.box(parent, Vector3(0.18, 0.07, 0.82), Vector3(0.0, 0.60, 0.0), Color("d4a373")).name = "TapeCross"
	var flap_l := GameVisuals.box(parent, Vector3(0.34, 0.05, 0.24), Vector3(-0.20, 0.64, -0.16), Color("cda27f"))
	flap_l.name = "FlapL"
	flap_l.rotation.x = deg_to_rad(-18.0)
	var flap_r := GameVisuals.box(parent, Vector3(0.34, 0.05, 0.24), Vector3(0.20, 0.64, 0.16), Color("cda27f"))
	flap_r.name = "FlapR"
	flap_r.rotation.x = deg_to_rad(20.0)


func is_alive() -> bool:
	return alive and not _broken


func is_liftable() -> bool:
	return alive and not _broken and not held


func half_extents() -> Vector2:
	return TRASHCAN_HALF if kind == Kind.TRASHCAN else BOX_HALF


func top_height() -> float:
	return TRASHCAN_TOP if kind == Kind.TRASHCAN else BOX_TOP


func top_y() -> float:
	return global_position.y + top_height()


func distance_xz(point: Vector3) -> float:
	var he := half_extents()
	var dx := maxf(absf(point.x - global_position.x) - he.x, 0.0)
	var dz := maxf(absf(point.z - global_position.z) - he.y, 0.0)
	return sqrt(dx * dx + dz * dz)


func supports_xz(point: Vector3, margin: float = 0.0) -> bool:
	var he := half_extents()
	return absf(point.x - global_position.x) <= he.x + margin and absf(point.z - global_position.z) <= he.y + margin


## Snowball impact: shove the prop and wear it down. Boxes break faster.
func take_snowball_hit(dir: Vector3 = Vector3.ZERO, power: int = 1) -> void:
	if _broken or held:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() > 0.01:
		apply_central_impulse(flat.normalized() * (4.2 * float(power)) + Vector3(0.0, 0.7, 0.0))
	_punch = 1.0
	hp -= maxi(1, power)
	if hp <= 0:
		_break_apart()


func _process(delta: float) -> void:
	if _visual == null or _broken:
		return
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta * 5.0)
		var s := sin(_punch * PI) * 0.06
		_visual.scale = Vector3(1.0 + s, 1.0 - s, 1.0 + s)
		if _punch <= 0.0:
			_visual.scale = Vector3.ONE


func _break_apart() -> void:
	if _broken:
		return
	_broken = true
	alive = false
	remove_from_group("cover")
	remove_from_group(GROUP)
	collision_layer = 0
	collision_mask = 0
	_visual.visible = false
	broken.emit(self, global_position)
	queue_free()


## Consume this prop as a worn shield (the player takes over its visuals).
func take_for_shield() -> void:
	if _broken or held:
		return
	held = true
	alive = false
	remove_from_group("cover")
	remove_from_group(GROUP)
	collision_layer = 0
	collision_mask = 0
	taken.emit(self)
	queue_free()


## Multiplayer: apply the host's transform, velocity and hp without changing
## local ownership. Props stay simulated locally for responsive pushing, and
## snap toward the authoritative transform when they drift.
func apply_remote_state(pos: Vector3, rot: Quaternion, vel: Vector3, new_hp: int) -> void:
	if _broken or held or _remote_removed or is_queued_for_deletion():
		return
	if new_hp <= 0:
		apply_remote_removed(false)
		return
	hp = clampi(new_hp, 1, max_hp)
	var safe_rot := rot
	if safe_rot.length_squared() < 0.01:
		safe_rot = Quaternion.IDENTITY
	else:
		safe_rot = safe_rot.normalized()
	var cur_q := global_transform.basis.get_rotation_quaternion()
	if cur_q.length_squared() < 0.01:
		cur_q = Quaternion.IDENTITY
	var dist := global_position.distance_to(pos)
	var rot_diff := cur_q.angle_to(safe_rot)
	if dist > 0.12 or rot_diff > 0.15 or linear_velocity.distance_to(vel) > 1.5:
		global_transform = Transform3D(Basis(safe_rot), pos)
		linear_velocity = vel
		angular_velocity = Vector3.ZERO
		sleeping = vel.length() < 0.2


## Multiplayer: remove the prop because another peer broke it or wore it as a
## shield. Does not emit `broken` or `taken`, so sync code never loops.
func apply_remote_removed(as_shield: bool = false) -> void:
	if _remote_removed:
		return
	_remote_removed = true
	_broken = true
	held = as_shield
	alive = false
	remove_from_group("cover")
	remove_from_group(GROUP)
	collision_layer = 0
	collision_mask = 0
	if _visual != null:
		_visual.visible = false
	queue_free()
