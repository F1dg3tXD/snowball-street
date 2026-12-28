class_name GameVisuals
extends RefCounted
## Shared helpers that build the game's bright, toy-like primitives from code.
## No external art assets are used: every prop and character is made of standard
## Godot meshes and flat StandardMaterial3D colours.

static var _mat_cache: Dictionary = {}


static func mat(color: Color, rough: float = 0.88, emit_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(true), rough, emit_energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = 0.0
	m.metallic_specular = 0.25
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit_energy
	_mat_cache[key] = m
	return m


static func shadow_mat() -> StandardMaterial3D:
	if not _mat_cache.has("__shadow"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.06, 0.12, 0.24, 0.32)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_cache["__shadow"] = m
	return _mat_cache["__shadow"]


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, name_hint: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat(color)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if name_hint != "":
		mi.name = name_hint
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, scale: Vector3 = Vector3.ONE, name_hint: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 9
	mesh.material = mat(color)
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	if name_hint != "":
		mi.name = name_hint
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, top_radius: float, bottom_radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, name_hint: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 4
	mesh.material = mat(color)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if name_hint != "":
		mi.name = name_hint
	parent.add_child(mi)
	return mi


static func capsule(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, name_hint: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0 + 0.01)
	mesh.radial_segments = 18
	mesh.rings = 8
	mesh.material = mat(color)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if name_hint != "":
		mi.name = name_hint
	parent.add_child(mi)
	return mi


static func flat_shadow(parent: Node3D, radius: float = 0.48) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "GroundShadow"
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.02
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.material = shadow_mat()
	mi.mesh = mesh
	mi.position = Vector3(0.0, 0.03, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func cone(parent: Node3D, bottom_radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, name_hint: String = "") -> MeshInstance3D:
	return cylinder(parent, 0.02, bottom_radius, height, pos, color, rot_deg, name_hint)
