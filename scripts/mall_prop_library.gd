class_name MallPropLibrary
extends RefCounted
## Blender-made mall and shop props (models/props/mall_*.glb, shop_*.glb,
## boss_*.glb; built by tools/blender_build_mall_props.py and
## tools/blender_build_mall_kit.py).
##
## Every prop has its pivot at the footprint base centre and faces -Z; sizes
## below are the measured Godot-space extents (x width, y height, z depth) in
## metres. mall_light_panel is ceiling anchored: its origin is at the top and
## the fixture hangs 0.12 m down. Props have no collision and no scripts.

const DIR := "res://models/props/"

## id -> {file, size, ceiling}
const CATALOG := {
	# Mall furniture
	"mall_bench": {"file": "mall_bench", "size": Vector3(1.80, 1.00, 0.63), "ceiling": false},
	"mall_planter": {"file": "mall_planter", "size": Vector3(1.20, 1.62, 1.20), "ceiling": false},
	"mall_kiosk": {"file": "mall_kiosk", "size": Vector3(2.24, 2.23, 1.01), "ceiling": false},
	"mall_directory": {"file": "mall_directory", "size": Vector3(1.34, 2.30, 0.56), "ceiling": false},
	"mall_fountain": {"file": "mall_fountain", "size": Vector3(2.59, 2.20, 2.66), "ceiling": false},
	"mall_tree": {"file": "mall_tree", "size": Vector3(2.05, 3.45, 2.10), "ceiling": false},
	"mall_gift_stack": {"file": "mall_gift_stack", "size": Vector3(1.08, 0.79, 1.00), "ceiling": false},
	"mall_bin": {"file": "mall_bin", "size": Vector3(0.54, 0.97, 0.54), "ceiling": false},
	"mall_food_table": {"file": "mall_food_table", "size": Vector3(1.10, 1.01, 1.12), "ceiling": false},
	"mall_stool": {"file": "mall_stool", "size": Vector3(0.41, 0.46, 0.42), "ceiling": false},
	"mall_vending": {"file": "mall_vending", "size": Vector3(1.03, 2.00, 0.88), "ceiling": false},
	"mall_arcade": {"file": "mall_arcade", "size": Vector3(0.82, 2.00, 0.95), "ceiling": false},
	"mall_light_panel": {"file": "mall_light_panel", "size": Vector3(2.00, 0.12, 0.81), "ceiling": true},
	"mall_railing": {"file": "mall_railing", "size": Vector3(2.07, 1.15, 0.16), "ceiling": false},
	# Shop fixtures
	"shop_shelf": {"file": "shop_shelf", "size": Vector3(1.66, 2.06, 0.54), "ceiling": false},
	"shop_rack": {"file": "shop_rack", "size": Vector3(1.25, 1.62, 0.55), "ceiling": false},
	"shop_mannequin": {"file": "shop_mannequin", "size": Vector3(0.71, 1.91, 0.48), "ceiling": false},
	"shop_counter": {"file": "shop_counter", "size": Vector3(1.90, 1.44, 0.79), "ceiling": false},
	"shop_display_table": {"file": "shop_display_table", "size": Vector3(1.24, 1.00, 0.84), "ceiling": false},
	"shop_fridge": {"file": "shop_fridge", "size": Vector3(0.90, 2.00, 0.75), "ceiling": false},
	# Mall architecture / storefront kit (tools/blender_build_mall_kit.py).
	# Facades: 5.6 m body (5.66 with cornice trim), wall plane at +Z 0 and
	# geometry toward -Z; clear doorway local x 0.795..2.505, y 0..3.005;
	# blank sign fascia y 3.20..3.92 (place the store Label3D near y 3.55).
	"mall_facade_a": {"file": "mall_facade_a", "size": Vector3(5.66, 4.20, 0.71), "ceiling": false},
	"mall_facade_b": {"file": "mall_facade_b", "size": Vector3(5.66, 4.20, 0.71), "ceiling": false},
	"mall_facade_c": {"file": "mall_facade_c", "size": Vector3(5.66, 4.20, 0.71), "ceiling": false},
	"mall_facade_d": {"file": "mall_facade_d", "size": Vector3(5.66, 4.20, 0.71), "ceiling": false},
	"mall_facade_kiosk": {"file": "mall_facade_kiosk", "size": Vector3(2.80, 4.20, 0.54), "ceiling": false},
	"mall_facade_wing": {"file": "mall_facade_wing", "size": Vector3(1.40, 4.20, 0.54), "ceiling": false},
	"mall_welcome_mat": {"file": "mall_welcome_mat", "size": Vector3(5.00, 0.04, 2.50), "ceiling": false},
	"mall_directory_board": {"file": "mall_directory_board", "size": Vector3(2.44, 2.00, 0.25), "ceiling": false},
	"mall_lobby_bench": {"file": "mall_lobby_bench", "size": Vector3(2.04, 0.94, 0.71), "ceiling": false},
	"shop_checkout_counter": {"file": "shop_checkout_counter", "size": Vector3(3.26, 1.57, 1.11), "ceiling": false},
	"shop_clerk": {"file": "shop_clerk", "size": Vector3(0.77, 1.87, 0.45), "ceiling": false},
	"shop_window_frame": {"file": "shop_window_frame", "size": Vector3(5.72, 2.34, 0.26), "ceiling": false},
	"shop_awning": {"file": "shop_awning", "size": Vector3(5.44, 1.00, 0.91), "ceiling": false},
	"boss_candy_pillar": {"file": "boss_candy_pillar", "size": Vector3(0.99,4.41, 0.96), "ceiling": false},
	"boss_candy_cane": {"file": "boss_candy_cane", "size": Vector3(0.52, 3.75, 1.17), "ceiling": false},
}

static var _cache: Dictionary = {}


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for key in CATALOG.keys():
		out.append(str(key))
	return out


static func has(id: String) -> bool:
	return CATALOG.has(id)


## Measured size in metres: x width, y height, z depth.
static func size_of(id: String) -> Vector3:
	if not CATALOG.has(id):
		return Vector3.ZERO
	var entry: Dictionary = CATALOG[id]
	var v: Vector3 = entry.get("size", Vector3.ZERO)
	return v


static func is_ceiling(id: String) -> bool:
	if not CATALOG.has(id):
		return false
	var entry: Dictionary = CATALOG[id]
	var b: bool = entry.get("ceiling", false)
	return b


## Load (and cache) the imported PackedScene for a prop id, or null if the
## prop is unknown or its GLB has not been imported yet.
static func scene(id: String) -> PackedScene:
	if not CATALOG.has(id):
		return null
	if _cache.has(id):
		return _cache[id] as PackedScene
	var entry: Dictionary = CATALOG[id]
	var path: String = DIR + str(entry.get("file", id)) + ".glb"
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	_cache[id] = packed
	return packed


## Instance a prop under `parent` at `pos` facing `yaw` (rotation.y, radians).
## Returns the new node named "Prop_<id>", or null when the prop is missing.
static func spawn(parent: Node3D, id: String, pos: Vector3, yaw: float = 0.0, scl: float = 1.0) -> Node3D:
	if parent == null:
		return null
	var packed := scene(id)
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		return null
	node.name = "Prop_" + id
	node.position = pos
	node.rotation.y = yaw
	if not is_equal_approx(scl, 1.0):
		node.scale = Vector3.ONE * scl
	parent.add_child(node)
	return node
