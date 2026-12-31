class_name EnvSign
extends RefCounted
## Environment signs built from real Blender text-object meshes
## (res://models/signs/<id>.glb, see tools/blender_build_signs.py).
## Each sign gets an emissive StandardMaterial3D (emission map + colour) so the
## letters glow, plus an OmniLight3D that casts their colour onto the nearby
## walls and floor. Missing meshes fall back to a Label3D.

const SIGN_DIR := "res://models/signs/"
const EMISSION_TEXTURE := "res://models/signs/sign_emission.png"
const EMISSION_ENERGY := 2.5
const LIGHT_ENERGY := 1.2

static var _scene_cache: Dictionary = {}
static var _material_cache: Dictionary = {}


static func sign_path(id: String) -> String:
	return SIGN_DIR + id + ".glb"


static func has_mesh(id: String) -> bool:
	return ResourceLoader.exists(sign_path(id))


## Build one sign under `parent`. `letter_height` is the cap height in metres.
static func make(parent: Node3D, id: String, pos: Vector3, yaw: float = 0.0, letter_height: float = 0.5, color: Color = Color("ffd166"), with_light: bool = true) -> Node3D:
	if parent == null:
		return null
	if not has_mesh(id):
		return make_text(parent, id, id.replace("_", " ").to_upper(), pos, yaw, 0.0052 * maxf(0.6, letter_height / 0.5), color, with_light)
	var scene := _scene(id)
	if scene == null:
		return make_text(parent, id, id.replace("_", " ").to_upper(), pos, yaw, 0.0052 * maxf(0.6, letter_height / 0.5), color, with_light)
	var root := Node3D.new()
	root.name = "EnvSign_" + id
	root.position = pos
	root.rotation.y = yaw
	var model := scene.instantiate() as Node3D
	if model == null:
		model = null
		root.free()
		return make_text(parent, id, id.replace("_", " ").to_upper(), pos, yaw, 0.0052 * maxf(0.6, letter_height / 0.5), color, with_light)
	model.name = "Mesh"
	root.add_child(model)
	var bounds := _aabb_in_root(model)
	var current_h := maxf(bounds.size.y, 0.001)
	var sign_scale := letter_height / current_h
	model.scale = Vector3.ONE * sign_scale
	var mat := _material(color)
	var has_uvs := false
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var arrays := mi.mesh.surface_get_arrays(0)
		if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] != null:
			has_uvs = true
	if not has_uvs:
		mat.emission_texture = null
	if with_light:
		var light := OmniLight3D.new()
		light.name = "SignGlow"
		light.light_color = color.lerp(Color(1.0, 1.0, 1.0), 0.35)
		light.light_energy = LIGHT_ENERGY
		light.omni_range = clampf(bounds.size.x * sign_scale * 0.8 + 2.2, 3.2, 14.0)
		light.position = Vector3(0.0, 0.0, 0.45)
		root.add_child(light)
	parent.add_child(root)
	return root


## Label3D fallback with the same colour/light contract as the mesh sign.
static func make_text(parent: Node3D, id: String, fallback_text: String, pos: Vector3, yaw: float = 0.0, pixel_size: float = 0.0075, color: Color = Color("ffd166"), with_light: bool = true) -> Node3D:
	if parent == null:
		return null
	var root := Node3D.new()
	root.name = "EnvSign_" + id
	root.position = pos
	root.rotation.y = yaw
	var label := Label3D.new()
	label.name = "Text"
	label.text = fallback_text
	label.font_size = 64
	label.pixel_size = pixel_size
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color("0b1730")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(label)
	if with_light:
		var light := OmniLight3D.new()
		light.name = "SignGlow"
		light.light_color = color.lerp(Color(1.0, 1.0, 1.0), 0.35)
		light.light_energy = LIGHT_ENERGY
		light.omni_range = 5.0
		light.position = Vector3(0.0, 0.0, 0.45)
		root.add_child(light)
	parent.add_child(root)
	return root


static func _scene(id: String) -> PackedScene:
	if _scene_cache.has(id):
		return _scene_cache[id] as PackedScene
	if not has_mesh(id):
		return null
	var scene := load(sign_path(id)) as PackedScene
	_scene_cache[id] = scene
	return scene


static func _material(color: Color) -> StandardMaterial3D:
	var key := color.to_html(true)
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	mat.metallic = 0.0
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = EMISSION_ENERGY
	if ResourceLoader.exists(EMISSION_TEXTURE):
		mat.emission_texture = load(EMISSION_TEXTURE) as Texture2D
	_material_cache[key] = mat
	return mat


static func _aabb_in_root(root: Node3D) -> AABB:
	var out := AABB()
	var found := false
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			var n3 := n as Node3D
			if n3 == null:
				break
			t = n3.transform * t
			n = n.get_parent()
		var box := t * mi.mesh.get_aabb()
		if not found:
			out = box
			found = true
		else:
			out = out.merge(box)
	return out
