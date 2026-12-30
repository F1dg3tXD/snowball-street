class_name Neighborhood
extends Node3D
## Randomly generated gated neighborhood for Santa Hunt (solo story and co-op).
##
## Built from one integer seed (the host picks it and sends it to every peer),
## so every player walks through the same districts, houses, trees, parked cars
## and snowbanks, and the same mall with the sliding doors at the north end.
##
## Layout (south to north):
##   a0  South Gate        - entrance, first rival wave
##   a1  Maple Row West    - row 1, west branch
##   a2  Maple Row Center  - row 1, center branch
##   a3  Maple Row East    - row 1, east branch
##   a4  Cedar Lane        - row 2, west (reached from a1, or the side gate from a5)
##   a5  Station Square    - row 2, east (reached from a2 or a3)
##   mall Snowball Mall    - north, behind the sliding mall doors
##
## Gates (each costs one giant key dropped by the district's rival wave):
##   a0 -> a1, a0 -> a2, a0 -> a3
##   a1 -> a4, a2 -> a5, a3 -> a5, a4 <-> a5 (side gate)
##   a5 -> mall (the sliding mall doors)
##
## Santa hides in one district picked from the seed: 55% Snowball Mall, the
## other 45% split equally across the six hunt districts. Every district can
## still be reached, so a wrong guess never soft-locks a run.
##
## Save houses: one enterable hollow house per hunt district. Only these have
## chimney smoke, a warm yellow door light and a bed; the other houses are
## closed solid houses. Main sets the checkpoint when the kid walks inside.
## Each house, tree, car, bank and lamp is a physics body on layer 1 so the
## existing movement, cover and snowball code works unchanged.

const HALF_W := 54.0
const HALF_D := 70.0
## The neighborhood ground now runs back behind Snowball Mall to fit the huge
## multi-floor mall complex. HALF_D stays the south/entrance half-size.
const WORLD_BACK_Z := -175.0
const SAVE_HOUSE_COUNT := 2
const MALL_WAVES := 4
const WALL_HEIGHT := 4.0
const WALL_THICKNESS := 0.7
const ENTRANCE_Z := 64.0
const MALL_Z := -47.0
const MALL_FRONT_Z := -46.0
const SANTA_SPOT := Vector3(0.0, 0.0, -54.0)
const MALL_HIDEOUT_CHANCE := 0.55
const HUNT_DISTRICTS: Array[String] = ["a0", "a1", "a2", "a3", "a4", "a5"]
const ALL_DISTRICTS: Array[String] = ["a0", "a1", "a2", "a3", "a4", "a5", "mall"]
const GATE_HALF_GAP := 3.6
const HOUSE_COLORS: Array[Color] = [Color("c9d6e3"), Color("e8d5c4"), Color("b8d8d0"), Color("f2d0a4"), Color("d7c4e0"), Color("f4b6b6")]
const ROOF_COLORS: Array[Color] = [Color("7c3f58"), Color("4a6fa5"), Color("6b4f3a"), Color("3f5e5a"), Color("8a4f7d")]
const ALLY_LIGHT_COLOR := Color(0.2, 1.0, 0.35)
const WARM_LIGHT_COLOR := Color(1.0, 0.72, 0.28)
const STREET_LIGHT_COLOR := Color(1.0, 0.86, 0.62)
const SAVE_LIGHT_ENERGY := 1.75
const SAVE_LIGHT_RANGE := 7.0
const STREET_LIGHT_ENERGY := 2.3
const STREET_LIGHT_RANGE := 11.0
const DISTRICT_ACCENTS := {
	"a0": Color("e63946"), "a1": Color("2a9d8f"), "a2": Color("3a86ff"),
	"a3": Color("ff9f1c"), "a4": Color("9b5de5"), "a5": Color("2ec4b6"),
}
## Every plot runs several rival waves; clearing the plot drops one giant
## key for each wave that spawned there.
const PLOT_WAVES_BASE := 2
const PLOT_WAVES_DEEP := 3
const PLOT_TWIST_NONE := ""
const PLOT_TWIST_HEAVY := "heavy"
const PLOT_TWIST_RAPID := "rapid"

var seed_value := 0
var _rng := RandomNumberGenerator.new()
var _root: Node3D = null
var _blockers: Array[Rect2] = []
var _keep_clear: Array[Rect2] = []
var _districts: Dictionary = {}
var _gate_defs: Array[Dictionary] = []
var _gate_nodes: Array[Gate] = []
var _wave_slots: Dictionary = {}
var _spawn_points: Array[Vector3] = []
var _save_houses: Array[Dictionary] = []
var _plain_house_index := 0
var _mall_doors: MallDoors = null
var _mall: MallComplex = null
var _mall_roof: MeshInstance3D = null
var _trail_label: Label3D = null
var _stage_root: Node3D = null
var _street_lights: Array[OmniLight3D] = []
var _street_lamps: Array[MeshInstance3D] = []
var _warm_lights: Array[OmniLight3D] = []
var _hideout_id := "mall"
var _night_lights_on := false
var _lamp_day_mat: StandardMaterial3D
var _lamp_night_mat: StandardMaterial3D
var _gas_mat: StandardMaterial3D


## Pick the district where Santa hides for a seed (static, pure function so
## tests can sample the distribution without building a whole neighborhood).
## 55% Snowball Mall, 45% split equally across a0..a5.
static func pick_hideout_for_seed(p_seed: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p_seed) ^ 0x5EED1234
	var r := rng.randf()
	if r < MALL_HIDEOUT_CHANCE:
		return "mall"
	var t := (r - MALL_HIDEOUT_CHANCE) / (1.0 - MALL_HIDEOUT_CHANCE)
	var idx := clampi(int(t * float(HUNT_DISTRICTS.size())), 0, HUNT_DISTRICTS.size() - 1)
	return HUNT_DISTRICTS[idx]


static func hideout_weight(district_id: String) -> float:
	if district_id == "mall":
		return MALL_HIDEOUT_CHANCE
	if HUNT_DISTRICTS.has(district_id):
		return (1.0 - MALL_HIDEOUT_CHANCE) / float(HUNT_DISTRICTS.size())
	return 0.0


## Number of rival waves in one district plot. Deeper plots (Cedar Lane,
## Station Square) run one extra wave. Kept pure so host and clients agree.
static func plot_wave_count_for(district_id: String) -> int:
	if district_id == "mall":
		return MALL_WAVES
	if district_id == "a4" or district_id == "a5":
		return PLOT_WAVES_DEEP
	return PLOT_WAVES_BASE


func plot_wave_count(district_id: String) -> int:
	return plot_wave_count_for(district_id)


## Per-plot twist for a seed. About one plot in three is calm; the others
## bring heavy rivals (+1 HP, slower throws) or rapid rivals (-1 HP, faster
## throws). Pure function: the seed defines the same twist for every peer.
static func plot_twist_for_seed(district_id: String, p_seed: int) -> String:
	var w := HUNT_DISTRICTS.find(district_id) + 1
	if w <= 0:
		return PLOT_TWIST_NONE
	var h := (int(p_seed) * 1103515245 + w * 12345 + 7919) & 0x7fffffff
	match h % 3:
		0:
			return PLOT_TWIST_NONE
		1:
			return PLOT_TWIST_HEAVY
		_:
			return PLOT_TWIST_RAPID


func plot_twist(district_id: String) -> String:
	return plot_twist_for_seed(district_id, seed_value)


static func plot_twist_name(twist: String) -> String:
	match twist:
		PLOT_TWIST_HEAVY:
			return "HEAVY RIVALS (+1 HP)"
		PLOT_TWIST_RAPID:
			return "FAST THROWS (-1 HP)"
	return ""


## Build the whole neighborhood for a seed. Safe to call more than once: the
## previous build is removed first.
func build(p_seed: int) -> void:
	seed_value = p_seed
	if _root != null and is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
		_root = null
	_rng.seed = p_seed
	_blockers.clear()
	_keep_clear.clear()
	_wave_slots.clear()
	_spawn_points.clear()
	_gate_nodes.clear()
	_save_houses.clear()
	_plain_house_index = 0
	_street_lights.clear()
	_street_lamps.clear()
	_warm_lights.clear()
	_mall_doors = null
	_mall = null
	_trail_label = null
	_stage_root = null
	_lamp_day_mat = GameVisuals.mat(Color("ffe9a8"), 0.4, 0.25)
	_lamp_night_mat = GameVisuals.mat(Color("fff1c2"), 0.3, 3.0)
	_gas_mat = GameVisuals.mat(Color("9fe3ff"), 0.15, 1.6)
	_root = Node3D.new()
	_root.name = "NeighborhoodBuilt"
	add_child(_root)
	_init_layout()
	_hideout_id = pick_hideout_for_seed(p_seed)
	_build_ground_and_walls()
	_build_boundaries()
	_build_district_grounds()
	_build_gates()
	_build_mall()
	_build_houses()
	_build_covers()
	_build_physics_props()
	_build_trees()
	_build_street_lights()
	_build_district_markers()
	_build_boss_stage()
	set_night(false)
	_apply_visual_ranges()
	_compute_spawn_slots()


func _init_layout() -> void:
	_districts = {
		"a0": {"name": "South Gate", "center": Vector3(0.0, 0.0, 52.0), "x0": -HALF_W, "x1": HALF_W, "z0": 38.0, "z1": HALF_D, "wave": 1},
		"a1": {"name": "Maple Row West", "center": Vector3(-36.0, 0.0, 22.0), "x0": -HALF_W, "x1": -18.0, "z0": 6.0, "z1": 38.0, "wave": 2},
		"a2": {"name": "Maple Row Center", "center": Vector3(0.0, 0.0, 22.0), "x0": -18.0, "x1": 18.0, "z0": 6.0, "z1": 38.0, "wave": 3},
		"a3": {"name": "Maple Row East", "center": Vector3(36.0, 0.0, 22.0), "x0": 18.0, "x1": HALF_W, "z0": 6.0, "z1": 38.0, "wave": 4},
		"a4": {"name": "Cedar Lane", "center": Vector3(-27.0, 0.0, -10.0), "x0": -HALF_W, "x1": 0.0, "z0": -26.0, "z1": 6.0, "wave": 5},
		"a5": {"name": "Station Square", "center": Vector3(27.0, 0.0, -10.0), "x0": 0.0, "x1": HALF_W, "z0": -26.0, "z1": 6.0, "wave": 6},
		"mall": {"name": "Snowball Mall", "center": Vector3(0.0, 0.0, -38.0), "x0": -HALF_W, "x1": HALF_W, "z0": -HALF_D, "z1": -26.0, "wave": 7},
	}
	_gate_defs = [
		{"id": "g_a0_a1", "from": "a0", "to": "a1", "pos": Vector3(-36.0, 0.0, 38.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a0_a2", "from": "a0", "to": "a2", "pos": Vector3(0.0, 0.0, 38.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a0_a3", "from": "a0", "to": "a3", "pos": Vector3(36.0, 0.0, 38.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a1_a4", "from": "a1", "to": "a4", "pos": Vector3(-36.0, 0.0, 6.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a2_a5", "from": "a2", "to": "a5", "pos": Vector3(9.0, 0.0, 6.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a3_a5", "from": "a3", "to": "a5", "pos": Vector3(27.0, 0.0, 6.0), "yaw": 0.0, "kind": "gate"},
		{"id": "g_a4_a5", "from": "a4", "to": "a5", "pos": Vector3(0.0, 0.0, -10.0), "yaw": PI * 0.5, "kind": "gate"},
		{"id": "g_a5_mall", "from": "a5", "to": "mall", "pos": Vector3(27.0, 0.0, -26.0), "yaw": 0.0, "kind": "gate"},
	]


# -- Public queries -----------------------------------------------------------

func district_ids() -> Array[String]:
	return ALL_DISTRICTS.duplicate()


func hunt_districts() -> Array[String]:
	return HUNT_DISTRICTS.duplicate()


func has_district(id: String) -> bool:
	return _districts.has(id)


func district_name(id: String) -> String:
	var data: Dictionary = _districts.get(id, {})
	return str(data.get("name", id))


func district_center(id: String) -> Vector3:
	var data: Dictionary = _districts.get(id, {})
	return data.get("center", Vector3.ZERO) as Vector3


func district_wave_number(id: String) -> int:
	var idx := HUNT_DISTRICTS.find(id)
	return idx + 1 if idx >= 0 else 0


func district_for_wave(n: int) -> String:
	return HUNT_DISTRICTS[clampi(n - 1, 0, HUNT_DISTRICTS.size() - 1)]


## District containing a world position ("" outside the neighborhood).
func district_of(pos: Vector3) -> String:
	if not is_inside(pos):
		return ""
	if pos.z >= 38.0:
		return "a0"
	if pos.z >= 6.0:
		if pos.x < -18.0:
			return "a1"
		if pos.x <= 18.0:
			return "a2"
		return "a3"
	if pos.z >= -26.0:
		return "a4" if pos.x < 0.0 else "a5"
	return "mall"


func in_district(pos: Vector3, id: String) -> bool:
	return district_of(pos) == id


## Where Santa hides for this seed: "mall" or one of a0..a5.
func hideout_district() -> String:
	return _hideout_id


## Force the hideout (Story Mode locks the story to the mall).
func set_hideout(id: String) -> void:
	if not _districts.has(id):
		return
	_hideout_id = id
	_build_boss_stage()


func hideout_center() -> Vector3:
	if _hideout_id == "mall":
		if _mall != null and is_instance_valid(_mall):
			return _mall.boss_center()
		return SANTA_SPOT
	return district_center(_hideout_id)


func hideout_boss_spot() -> Vector3:
	return hideout_center()


func santa_spot() -> Vector3:
	return hideout_center()


## Rival rally point of a district (also used for respawn fallbacks).
func wave_center(district_id: Variant) -> Vector3:
	if district_id is int:
		return district_center(district_for_wave(int(district_id)))
	if str(district_id) == "mall" and _mall != null and is_instance_valid(_mall):
		return _mall.entry_pos()
	return district_center(str(district_id))


func wave_number(district_id: Variant) -> int:
	if district_id is int:
		return int(district_id)
	return district_wave_number(str(district_id))


func wave_count() -> int:
	return HUNT_DISTRICTS.size()


## Free spawn spots for a district's rival wave (deterministic from the seed).
func wave_slots(district_id: Variant) -> Array[Vector3]:
	var key := str(district_id)
	if district_id is int:
		key = district_for_wave(int(district_id))
	if key == "mall" and _mall != null and is_instance_valid(_mall):
		return _mall.cell_wave_slots(0)
	var out: Array[Vector3] = []
	for p: Variant in (_wave_slots.get(key, []) as Array):
		out.append(p as Vector3)
	return out


func player_spawn_points(count: int) -> Array[Vector3]:
	if _spawn_points.is_empty():
		_spawn_points.append(Vector3(0.0, 0.0, ENTRANCE_Z))
	var out: Array[Vector3] = []
	for i in maxi(1, count):
		out.append(_spawn_points[i % _spawn_points.size()])
	return out


func is_inside(pos: Vector3) -> bool:
	return absf(pos.x) <= HALF_W - 1.0 and pos.z >= WORLD_BACK_Z + 1.0 and pos.z <= HALF_D - 1.0


func gates() -> Array[Gate]:
	return _gate_nodes.duplicate()


func gate_by_id(id: String) -> Gate:
	for gate: Gate in _gate_nodes:
		if gate.gate_id == id:
			return gate
	return null


func gate_between(from_id: String, to_id: String) -> Gate:
	for gate: Gate in _gate_nodes:
		if (gate.from_district == from_id and gate.to_district == to_id) or (gate.from_district == to_id and gate.to_district == from_id):
			return gate
	return null


func gates_connecting(district_id: String) -> Array[Gate]:
	var out: Array[Gate] = []
	for gate: Gate in _gate_nodes:
		if gate.from_district == district_id or gate.to_district == district_id:
			out.append(gate)
	return out


func mall_doors_node() -> MallDoors:
	return _mall_doors


func save_house_count() -> int:
	return _save_houses.size()


func save_houses() -> Array[Dictionary]:
	return _save_houses.duplicate()


## Index of the save house whose interior contains pos, or -1.
func save_house_at(pos: Vector3) -> int:
	for i in _save_houses.size():
		if _house_contains(_save_houses[i], pos):
			return i
	return -1


## True when pos is inside the hollow footprint of a save house.
func _house_contains(house: Dictionary, pos: Vector3) -> bool:
	var center: Vector3 = house["pos"]
	var yaw := float(house["yaw"])
	var local := (pos - center).rotated(Vector3.UP, -yaw)
	var w := float(house["w"])
	var d := float(house["d"])
	return absf(local.x) <= w * 0.5 - 0.25 and absf(local.z) <= d * 0.5 - 0.25


## Roof nodes (roof, snow cap, chimney) of a save house.
func save_house_roof_nodes(index: int) -> Array:
	if index < 0 or index >= _save_houses.size():
		return []
	return (_save_houses[index].get("roof", []) as Array).duplicate()


## Hide the roof (and chimney) of the save house or the mall while any viewer
## is inside it, so the player stays visible indoors. Outside view restores it.
func update_roofs(viewer_positions: Array[Vector3]) -> void:
	for i in _save_houses.size():
		var house: Dictionary = _save_houses[i]
		var inside := false
		for pos: Vector3 in viewer_positions:
			if _house_contains(house, pos):
				inside = true
				break
		var roof_nodes: Variant = house.get("roof", [])
		if roof_nodes is Array:
			for node_v: Variant in roof_nodes as Array:
				var node := node_v as Node3D
				if node != null and is_instance_valid(node):
					node.visible = not inside
	if _mall != null and is_instance_valid(_mall):
		_mall.update_view(viewer_positions)


## The mall roof band (hidden while the player is inside the mall).
func mall_roof_node() -> MeshInstance3D:
	return _mall_roof


func mall_complex() -> MallComplex:
	return _mall


## Walkable floor height: mall floors, ramps and elevator inside Snowball
## Mall; the flat street at y = 0 everywhere else.
func surface_height_at(pos: Vector3, feet_y: float) -> float:
	if _mall != null and is_instance_valid(_mall) and _mall.is_inside_mall(pos):
		return _mall.surface_height_at(pos, feet_y)
	return 0.0


func nearest_save_house(pos: Vector3, radius: float) -> int:
	var best := -1
	var best_dist := radius
	for i in _save_houses.size():
		var house: Dictionary = _save_houses[i]
		var p: Vector3 = house["pos"]
		var dist := Vector2(p.x - pos.x, p.z - pos.z).length()
		if dist <= best_dist:
			best_dist = dist
			best = i
	return best


## Where the kid wakes up after dying: on top of the save house bed.
func bed_spot(index: int) -> Vector3:
	if index < 0 or index >= _save_houses.size():
		return Vector3(0.0, 0.0, ENTRANCE_Z)
	return _save_houses[index]["bed"] as Vector3


func save_house(index: int) -> Dictionary:
	if index < 0 or index >= _save_houses.size():
		return {}
	return _save_houses[index]


func street_lights() -> Array[OmniLight3D]:
	return _street_lights.duplicate()


func warm_lights() -> Array[OmniLight3D]:
	return _warm_lights.duplicate()


## Switch every street lamp on (night) or off (day). Save-house warm lights
## stay on all the time, only brighter at night.
func set_night(night: bool) -> void:
	_night_lights_on = night
	for light: OmniLight3D in _street_lights:
		if is_instance_valid(light):
			light.visible = night
			light.light_energy = STREET_LIGHT_ENERGY if night else 0.0
	for lamp: MeshInstance3D in _street_lamps:
		if is_instance_valid(lamp):
			lamp.material_override = _lamp_night_mat if night else _lamp_day_mat
	for light: OmniLight3D in _warm_lights:
		if is_instance_valid(light):
			light.visible = true
			light.light_energy = (SAVE_LIGHT_ENERGY + 0.5) if night else SAVE_LIGHT_ENERGY


func night_lights_on() -> bool:
	return _night_lights_on


func show_trail_hint(district_id: String) -> void:
	if _trail_label == null or not is_instance_valid(_trail_label):
		return
	_trail_label.text = "TRAIL: SANTA WAS SEEN NEAR %s" % district_name(district_id).to_upper()
	_trail_label.visible = true


func trail_hint_visible() -> bool:
	return _trail_label != null and is_instance_valid(_trail_label) and _trail_label.visible


func trail_hint_text() -> String:
	return _trail_label.text if _trail_label != null and is_instance_valid(_trail_label) else ""


# -- Building helpers ---------------------------------------------------------

func _add_blocker(pos: Vector3, size_xz: Vector2) -> void:
	_blockers.append(Rect2(pos.x - size_xz.x * 0.5, pos.z - size_xz.y * 0.5, size_xz.x, size_xz.y))


func _add_keep_clear_rect(rect: Rect2) -> void:
	_keep_clear.append(rect)


func _add_keep_clear(pos: Vector3, size_xz: Vector2) -> void:
	_keep_clear.append(Rect2(pos.x - size_xz.x * 0.5, pos.z - size_xz.y * 0.5, size_xz.x, size_xz.y))


func _pos_free(pos: Vector3, radius: float, avoid_keep_clear: bool = false) -> bool:
	var point := Vector2(pos.x, pos.z)
	for r: Rect2 in _blockers:
		if r.grow(radius).has_point(point):
			return false
	if avoid_keep_clear:
		for r: Rect2 in _keep_clear:
			if r.grow(radius).has_point(point):
				return false
	return absf(pos.x) < HALF_W - 2.0 and pos.z > -HALF_D + 3.0 and pos.z < HALF_D - 2.0


func _rect_free(pos: Vector3, size_xz: Vector2, grow: float) -> bool:
	var footprint := Rect2(pos.x - size_xz.x * 0.5, pos.z - size_xz.y * 0.5, size_xz.x, size_xz.y).grow(grow)
	for r: Rect2 in _blockers:
		if r.intersects(footprint):
			return false
	for r: Rect2 in _keep_clear:
		if r.intersects(footprint):
			return false
	return pos.x - size_xz.x * 0.5 > -HALF_W + 2.0 and pos.x + size_xz.x * 0.5 < HALF_W - 2.0 \
		and pos.z - size_xz.y * 0.5 > -HALF_D + 2.0 and pos.z + size_xz.y * 0.5 < HALF_D - 2.0


func _static_box(size: Vector3, pos: Vector3, color: Color, name_hint: String = "Block") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name_hint
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mesh.mesh = box
	body.add_child(mesh)
	_root.add_child(body)
	return body


func _visual_box(size: Vector3, pos: Vector3, color: Color, rot_y: float = 0.0, name_hint: String = "Visual") -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = name_hint
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mesh.mesh = box
	mesh.position = pos
	mesh.rotation.y = rot_y
	_root.add_child(mesh)
	return mesh


func _build_ground_and_walls() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	var depth := HALF_D - WORLD_BACK_Z
	var mid_z := (HALF_D + WORLD_BACK_Z) * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALF_W * 2.0 + 8.0, 1.0, depth + 8.0)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, -0.5, mid_z)
	ground.add_child(cs)
	_root.add_child(ground)
	_visual_box(Vector3(HALF_W * 2.0 + 8.0, 1.0, depth + 8.0), Vector3(0.0, -0.5, mid_z), Color("eef6ff"), 0.0, "SnowGround")

	# Perimeter walls (solid so nobody leaves the neighborhood). The north side
	# sits behind the mall complex.
	var wall_color := Color("8fa3bf")
	_static_box(Vector3(1.0, WALL_HEIGHT + 0.5, depth), Vector3(-HALF_W - 0.5, (WALL_HEIGHT + 0.5) * 0.5, mid_z), wall_color, "WallWest")
	_static_box(Vector3(1.0, WALL_HEIGHT + 0.5, depth), Vector3(HALF_W + 0.5, (WALL_HEIGHT + 0.5) * 0.5, mid_z), wall_color, "WallEast")
	_static_box(Vector3(HALF_W * 2.0 + 2.0, WALL_HEIGHT + 0.5, 1.0), Vector3(0.0, (WALL_HEIGHT + 0.5) * 0.5, WORLD_BACK_Z - 0.5), wall_color, "WallNorth")
	_static_box(Vector3(HALF_W * 2.0 + 2.0, WALL_HEIGHT + 0.5, 1.0), Vector3(0.0, (WALL_HEIGHT + 0.5) * 0.5, HALF_D + 0.5), wall_color, "WallSouth")


func _wall_h(z: float, x0: float, x1: float, label: String) -> void:
	if x1 - x0 < 0.3:
		return
	var length := x1 - x0
	var body := _static_box(Vector3(length, WALL_HEIGHT, WALL_THICKNESS), Vector3((x0 + x1) * 0.5, WALL_HEIGHT * 0.5, z), Color("93a6c0"), "DistrictWall_" + label)
	body.set_meta("district_wall", true)
	_visual_box(Vector3(length, 0.22, WALL_THICKNESS + 0.22), Vector3((x0 + x1) * 0.5, WALL_HEIGHT + 0.1, z), Color("f6fbff"), 0.0, "WallSnow")


func _wall_v(x: float, z0: float, z1: float, label: String) -> void:
	if z1 - z0 < 0.3:
		return
	var length := z1 - z0
	_static_box(Vector3(WALL_THICKNESS, WALL_HEIGHT, length), Vector3(x, WALL_HEIGHT * 0.5, (z0 + z1) * 0.5), Color("93a6c0"), "DistrictWall_" + label)
	_visual_box(Vector3(WALL_THICKNESS + 0.22, 0.22, length), Vector3(x, WALL_HEIGHT + 0.1, (z0 + z1) * 0.5), Color("f6fbff"), 0.0, "WallSnow")


func _build_boundaries() -> void:
	# Horizontal district borders (west to east), split around gate openings.
	_hboundary_with_gaps(38.0, [-36.0, 0.0, 36.0], "row0")
	_hboundary_with_gaps(6.0, [-36.0, 9.0, 27.0], "row1")
	_hboundary_with_gaps(-26.0, [27.0], "row2")
	# Vertical fences between the row-1 branches (no gates between them).
	_wall_v(-18.0, 6.0, 38.0, "a1_a2")
	_wall_v(18.0, 6.0, 38.0, "a2_a3")
	# Row-2 side border with the a4 <-> a5 gate gap.
	_vboundary_with_gaps(0.0, -26.0, 6.0, [-10.0], "row2_side")


func _hboundary_with_gaps(z: float, gate_xs: Array, label: String) -> void:
	var xs: Array[float] = []
	for gx: Variant in gate_xs:
		xs.append(float(gx))
	xs.sort()
	var cursor := -HALF_W
	var idx := 0
	for gx: float in xs:
		_wall_h(z, cursor, gx - GATE_HALF_GAP, "%s_%d" % [label, idx])
		cursor = gx + GATE_HALF_GAP
		idx += 1
	_wall_h(z, cursor, HALF_W, "%s_%d" % [label, idx])


func _vboundary_with_gaps(x: float, z0: float, z1: float, gate_zs: Array, label: String) -> void:
	var zs: Array[float] = []
	for gz: Variant in gate_zs:
		zs.append(float(gz))
	zs.sort()
	var cursor := z0
	var idx := 0
	for gz: float in zs:
		_wall_v(x, cursor, gz - GATE_HALF_GAP, "%s_%d" % [label, idx])
		cursor = gz + GATE_HALF_GAP
		idx += 1
	_wall_v(x, cursor, z1, "%s_%d" % [label, idx])


func _road_strip(from: Vector3, to: Vector3) -> void:
	# Axis-aligned street strip between two points (one coordinate matches).
	var color := Color("b6c8dd")
	if absf(from.x - to.x) < 0.6:
		var z0 := minf(from.z, to.z)
		var z1 := maxf(from.z, to.z)
		_visual_box(Vector3(4.2, 0.03, z1 - z0), Vector3(from.x, 0.025, (z0 + z1) * 0.5), color, 0.0, "DistrictRoad")
		_add_keep_clear(Vector3(from.x, 0.0, (z0 + z1) * 0.5), Vector2(4.6, z1 - z0 + 0.6))
	elif absf(from.z - to.z) < 0.6:
		var x0 := minf(from.x, to.x)
		var x1 := maxf(from.x, to.x)
		_visual_box(Vector3(x1 - x0, 0.03, 4.2), Vector3((x0 + x1) * 0.5, 0.025, from.z), color, 0.0, "DistrictRoad")
		_add_keep_clear(Vector3((x0 + x1) * 0.5, 0.0, from.z), Vector2(x1 - x0 + 0.6, 4.6))


func _build_district_grounds() -> void:
	# Central plaza per district with a warmer paving colour.
	var plaza_colors := {
		"a0": Color("d9c7b8"), "a1": Color("d6c3b4"), "a2": Color("d9c7b8"),
		"a3": Color("d6c3b4"), "a4": Color("d4c6b8"), "a5": Color("d8c8ba"),
	}
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		_visual_box(Vector3(11.0, 0.04, 11.0), center + Vector3(0.0, 0.03, 0.0), plaza_colors.get(id, Color("d9c7b8")), 0.0, "DistrictPlaza")
		_add_keep_clear(center, Vector2(11.4, 11.4))
	# Road from each district centre to every gate that touches it (L-shaped).
	for def: Dictionary in _gate_defs:
		var gate_pos: Vector3 = def["pos"]
		var yaw := float(def["yaw"])
		var apron := Vector2(9.0, 5.0) if absf(yaw) < 0.1 else Vector2(5.0, 9.0)
		_add_keep_clear(gate_pos, apron)
		for side: String in [str(def["from"]), str(def["to"])]:
			var center := district_center(side)
			if absf(gate_pos.x - center.x) < 0.6 or absf(gate_pos.z - center.z) < 0.6:
				_road_strip(gate_pos, center)
			else:
				var corner := Vector3(gate_pos.x, 0.0, center.z)
				_road_strip(gate_pos, corner)
				_road_strip(corner, center)
	# Entrance path from the player spawn to South Gate plaza.
	var a0_center := district_center("a0")
	_road_strip(Vector3(0.0, 0.0, ENTRANCE_Z), a0_center)
	for i in 6:
		_visual_box(Vector3(0.55, 0.045, 2.6), Vector3(-3.6 + float(i) * 1.44, 0.04, ENTRANCE_Z - 3.0), Color("f8fbff"), 0.0, "Crosswalk")
	# Mall plaza paving.
	_visual_box(Vector3(36.0, 0.045, 18.0), Vector3(0.0, 0.032, -37.0), Color("d9c7b8"), 0.0, "MallPlaza")
	_add_keep_clear(Vector3(0.0, 0.0, -37.0), Vector2(34.0, 16.0))


func _build_gates() -> void:
	for def: Dictionary in _gate_defs:
		var gate := Gate.new()
		var to_id := str(def["to"])
		gate.setup(str(def["id"]), str(def["from"]), to_id, district_name(to_id), def["pos"] as Vector3, float(def["yaw"]))
		_root.add_child(gate)
		_gate_nodes.append(gate)


func _build_mall() -> void:
	var mall_w := 94.0
	var mall_h := 19.6
	var front_z := MALL_FRONT_Z
	var wall_color := Color("d7e3f0")
	# Tall facade for the 3-floor mall; the interior complex sits behind it.
	var gap_half := 3.1
	var seg_w := mall_w * 0.5 - gap_half
	for side: float in [-1.0, 1.0]:
		var cx := side * (gap_half + seg_w * 0.5)
		_static_box(Vector3(seg_w, mall_h, 1.0), Vector3(cx, mall_h * 0.5, front_z), wall_color, "MallFrontWall")
		# Three rows of big festive windows, one per floor.
		for floor_i in MallComplex.FLOOR_COUNT:
			var wy := 3.0 + float(floor_i) * MallComplex.FLOOR_HEIGHT
			_visual_box(Vector3(seg_w - 4.0, 1.5, 0.14), Vector3(cx, wy, front_z + 0.55), Color("8fd3ff"), 0.0, "MallWindow")
			_visual_box(Vector3(seg_w * 0.65, 0.34, 0.18), Vector3(cx, wy + 0.95, front_z + 0.57), Color("ffd166"), 0.0, "MallWindowTrim")
		_static_box(Vector3(1.3, mall_h * 0.6, 1.8), Vector3(side * 4.6, mall_h * 0.3, front_z + 0.9), Color("f1e3d3"), "MallPillar")
		_visual_box(Vector3(1.1, 0.5, 2.2), Vector3(side * 4.6, mall_h * 0.6 + 0.25, front_z + 0.9), Color("f6fbff"), 0.0, "MallPillarSnow")
		_add_blocker(Vector3(side * 4.6, 0.0, front_z + 0.9), Vector2(1.8, 2.2))
	_static_box(Vector3(gap_half * 2.0, mall_h - 4.6, 1.0), Vector3(0.0, 4.6 + (mall_h - 4.6) * 0.5, front_z), wall_color, "MallDoorLintel")
	_visual_box(Vector3(gap_half * 2.0 + 1.2, 0.5, 0.5), Vector3(0.0, 4.75, front_z + 0.6), Color("c1121f"), 0.0, "MallDoorTopBand")
	_add_blocker(Vector3(0.0, 0.0, -109.0), Vector2(mall_w + 2.0, 127.0))

	_mall = MallComplex.new()
	_mall.name = "MallComplex"
	_root.add_child(_mall)
	_mall.build(seed_value)
	_mall_roof = _mall.roof_node()

	_mall_doors = MallDoors.new()
	_mall_doors.position = Vector3(0.0, 0.0, front_z + 0.05)
	_root.add_child(_mall_doors)

	# Signs above the doors and the trail hint board.
	var sign := Label3D.new()
	sign.name = "MallSign"
	sign.text = "SNOWBALL MALL"
	sign.font_size = 150
	sign.pixel_size = 0.013
	sign.outline_size = 28
	sign.modulate = Color("ffd166")
	sign.outline_modulate = Color("5a0d12")
	sign.position = Vector3(0.0, 12.0, front_z + 0.65)
	_root.add_child(sign)
	var grotto := Label3D.new()
	grotto.name = "MallSubSign"
	grotto.text = "3 FLOORS  •  SHOPS  •  SLIDING DOORS  •  UPGRADE SHOP"
	grotto.font_size = 64
	grotto.pixel_size = 0.008
	grotto.outline_size = 16
	grotto.modulate = Color("fff7ed")
	grotto.outline_modulate = Color("7a161d")
	grotto.position = Vector3(0.0, 8.3, front_z + 0.65)
	_root.add_child(grotto)
	_trail_label = Label3D.new()
	_trail_label.name = "TrailHint"
	_trail_label.text = ""
	_trail_label.font_size = 88
	_trail_label.pixel_size = 0.009
	_trail_label.outline_size = 18
	_trail_label.modulate = Color("ffd166")
	_trail_label.outline_modulate = Color("0b1730")
	_trail_label.position = Vector3(0.0, 20.4, front_z + 1.2)
	_trail_label.visible = false
	_root.add_child(_trail_label)

	# Stairs / threshold strip in front of the sliding doors.
	_visual_box(Vector3(7.0, 0.08, 1.6), Vector3(0.0, 0.05, front_z + 1.2), Color("c7b299"), 0.0, "MallStep")





func _build_boss_stage() -> void:
	if _stage_root != null and is_instance_valid(_stage_root):
		_root.remove_child(_stage_root)
		_stage_root.queue_free()
		_stage_root = null
	_stage_root = Node3D.new()
	_stage_root.name = "BossStage"
	_root.add_child(_stage_root)
	var spot := hideout_boss_spot()
	var podium := MeshInstance3D.new()
	podium.name = "BossPodium"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.2
	cyl.bottom_radius = 3.5
	cyl.height = 0.24
	cyl.radial_segments = 32
	cyl.material = GameVisuals.mat(Color("b5172b"), 0.6)
	podium.mesh = cyl
	podium.position = spot + Vector3(0.0, 0.12, 0.0)
	_stage_root.add_child(podium)
	for side: float in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		pole.name = "CandyPole"
		var box := BoxMesh.new()
		box.size = Vector3(0.32, 4.6, 0.32)
		box.material = GameVisuals.mat(Color("ffd166"))
		pole.mesh = box
		pole.position = spot + Vector3(side * 4.6, 2.3, 0.8)
		_stage_root.add_child(pole)
		var lamp := MeshInstance3D.new()
		lamp.name = "CandyLamp"
		var sphere := SphereMesh.new()
		sphere.radius = 0.38
		sphere.height = 0.76
		sphere.radial_segments = 16
		sphere.rings = 8
		sphere.material = GameVisuals.mat(Color("fff3b0"), 0.4, 1.8)
		lamp.mesh = sphere
		lamp.position = spot + Vector3(side * 4.6, 4.85, 0.8)
		_stage_root.add_child(lamp)


func _local_to_world(origin: Vector3, yaw: float, local: Vector3) -> Vector3:
	return origin + local.rotated(Vector3.UP, yaw)


## Which hunt districts get the rare save house(s) for a run seed. Uses its
## own RNG so it stays deterministic and does not shift the layout stream.
static func select_save_districts(p_seed: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p_seed) ^ 0x5A5645
	var pool: Array[String] = HUNT_DISTRICTS.duplicate()
	var out: Array[String] = []
	for pick in mini(SAVE_HOUSE_COUNT, pool.size()):
		var idx := rng.randi() % pool.size()
		out.append(pool[idx])
		pool.remove_at(idx)
	return out


func _build_houses() -> void:
	var save_index := 0
	# Save houses are rare checkpoints: only SAVE_HOUSE_COUNT of the six hunt
	# districts get one per seed, picked at random so every run differs.
	var save_districts: Array[String] = select_save_districts(seed_value)
	for id: String in HUNT_DISTRICTS:
		var slots := _find_house_slots(id)
		var center := district_center(id)
		var has_save := save_districts.has(id)
		for i in slots.size():
			var pos := slots[i]
			var to_center := center - pos
			to_center.y = 0.0
			var yaw := atan2(to_center.x, to_center.z) if to_center.length() > 0.1 else 0.0
			var w := _rng.randf_range(7.6, 8.2)
			var d := _rng.randf_range(6.6, 7.2)
			var h := _rng.randf_range(4.4, 4.9)
			var color: Color = HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()]
			var roof_color: Color = ROOF_COLORS[_rng.randi() % ROOF_COLORS.size()]
			if i == 0 and has_save:
				_build_save_house(save_index, id, pos, yaw, w, d, h, color, roof_color)
				save_index += 1
			else:
				_build_solid_house(pos, yaw, w, d, h, color, roof_color)
			_add_blocker(pos, Vector2(maxf(w, d) + 1.4, maxf(w, d) + 1.4))
		# Add a couple of smaller plain houses so save houses are only a
		# visible subset of the district's houses, not nearly all of them.
		for extra_pos: Vector3 in _find_extra_house_slots(id):
			var to_c := center - extra_pos
			to_c.y = 0.0
			var eyaw := atan2(to_c.x, to_c.z) if to_c.length() > 0.1 else 0.0
			var ew := _rng.randf_range(5.8, 6.4)
			var ed := _rng.randf_range(5.2, 5.8)
			var eh := _rng.randf_range(3.7, 4.2)
			_build_solid_house(extra_pos, eyaw, ew, ed, eh, HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()], ROOF_COLORS[_rng.randi() % ROOF_COLORS.size()])
			_add_blocker(extra_pos, Vector2(maxf(ew, ed) + 1.2, maxf(ew, ed) + 1.2))


## Small plain house positions left over after the save-house slots are placed.
func _find_extra_house_slots(id: String) -> Array[Vector3]:
	var data: Dictionary = _districts[id]
	var x0 := float(data["x0"])
	var x1 := float(data["x1"])
	var z0 := float(data["z0"])
	var z1 := float(data["z1"])
	var center := district_center(id)
	var gate_pts: Array[Vector3] = []
	for gate: Gate in _gate_nodes:
		if gate.from_district == id or gate.to_district == id:
			gate_pts.append(gate.position)
	var candidates: Array[Vector3] = []
	var inset := 4.4
	var step := 1.3
	var gz := z0 + inset
	while gz <= z1 - inset + 0.01:
		var gx := x0 + inset
		while gx <= x1 - inset + 0.01:
			candidates.append(Vector3(gx, 0.0, gz))
			gx += step
		gz += step
	candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var da := Vector2(a.x - center.x, a.z - center.z).length()
		var db := Vector2(b.x - center.x, b.z - center.z).length()
		return absf(da - 17.0) < absf(db - 17.0)
	)
	var valid: Array[Vector3] = []
	for p: Vector3 in candidates:
		var near_gate := false
		for gp: Vector3 in gate_pts:
			if Vector2(p.x - gp.x, p.z - gp.z).length() < 7.5:
				near_gate = true
				break
		if near_gate:
			continue
		if not _rect_free(p, Vector2(6.2, 5.6), 0.3):
			continue
		valid.append(p)
		if valid.size() >= 2:
			break
	return valid


## Candidate house positions in a district: corners / edge mids that stay clear
## of the wave plaza, streets, gate aprons and other houses.
func _find_house_slots(id: String) -> Array[Vector3]:
	var data: Dictionary = _districts[id]
	var x0 := float(data["x0"])
	var x1 := float(data["x1"])
	var z0 := float(data["z0"])
	var z1 := float(data["z1"])
	var center := district_center(id)
	var gate_pts: Array[Vector3] = []
	for gate: Gate in _gate_nodes:
		if gate.from_district == id or gate.to_district == id:
			gate_pts.append(gate.position)
	# Scan a grid inside the district for footprints clear of the plaza, roads,
	# gate aprons and walls. Prefer spots about 16 m from the plaza so houses
	# ring the district instead of blocking its centre.
	var candidates: Array[Vector3] = []
	var inset := 5.4
	var step := 1.5
	var gz := z0 + inset
	while gz <= z1 - inset + 0.01:
		var gx := x0 + inset
		while gx <= x1 - inset + 0.01:
			candidates.append(Vector3(gx, 0.0, gz))
			gx += step
		gz += step
	candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var da := Vector2(a.x - center.x, a.z - center.z).length()
		var db := Vector2(b.x - center.x, b.z - center.z).length()
		var sa := absf(da - 16.0)
		var sb := absf(db - 16.0)
		if absf(sa - sb) > 0.001:
			return sa < sb
		return da < db
	)
	var valid: Array[Vector3] = []
	for p: Vector3 in candidates:
		var near_gate := false
		for gp: Vector3 in gate_pts:
			if Vector2(p.x - gp.x, p.z - gp.z).length() < 7.5:
				near_gate = true
				break
		if near_gate:
			continue
		if not _rect_free(p, Vector2(8.6, 7.4), 0.35):
			continue
		var crowded := false
		for other: Vector3 in valid:
			if Vector2(p.x - other.x, p.z - other.z).length() < 10.5:
				crowded = true
				break
		if crowded:
			continue
		valid.append(p)
		if valid.size() >= 3:
			break
	return valid


func _build_save_house(index: int, district_id: String, pos: Vector3, yaw: float, w: float, d: float, h: float, wall_color: Color, roof_color: Color) -> void:
	var root := Node3D.new()
	root.name = "SaveHouse_%d" % index
	root.position = pos
	root.rotation.y = yaw
	_root.add_child(root)
	var t := 0.34
	var gap := 1.8
	var seg_w := (w - gap) * 0.5
	# Hollow walls: back, two sides and two front segments around the doorway.
	_house_wall(root, Vector3(w, h, t), Vector3(0.0, h * 0.5, -d * 0.5 + t * 0.5), wall_color, "BackWall")
	_house_wall(root, Vector3(t, h, d), Vector3(-w * 0.5 + t * 0.5, h * 0.5, 0.0), wall_color, "SideWallL")
	_house_wall(root, Vector3(t, h, d), Vector3(w * 0.5 - t * 0.5, h * 0.5, 0.0), wall_color, "SideWallR")
	_house_wall(root, Vector3(seg_w, h, t), Vector3(-gap * 0.5 - seg_w * 0.5, h * 0.5, d * 0.5 - t * 0.5), wall_color, "FrontWallL")
	_house_wall(root, Vector3(seg_w, h, t), Vector3(gap * 0.5 + seg_w * 0.5, h * 0.5, d * 0.5 - t * 0.5), wall_color, "FrontWallR")
	# Roof, snow and chimney (hidden while the player is inside this house).
	var roof_nodes: Array = _house_roof(root, w, d, h, roof_color)
	var chimney_local := Vector3(w * 0.26, h + 1.95, -d * 0.2)
	var chimney_node := _house_visual(root, Vector3(0.82, 2.1, 0.82), chimney_local, Color("8c5a4a"), "Chimney")
	roof_nodes.append(chimney_node)
	# Warm floor and rug inside.
	_house_visual(root, Vector3(w - 0.9, 0.06, d - 0.9), Vector3(0.0, 0.04, 0.0), Color("c79a6b"), "Floor")
	_house_visual(root, Vector3(2.2, 0.045, 1.5), Vector3(0.6, 0.075, 0.9), Color("a4161a"), "Rug")
	# Door frame and an open door leaf swung inward so the kid can walk in.
	_house_visual(root, Vector3(0.16, 2.55, 0.16), Vector3(-gap * 0.5 - 0.08, 1.275, d * 0.5 + 0.02), Color("6b4a35"), "DoorPostL")
	_house_visual(root, Vector3(0.16, 2.55, 0.16), Vector3(gap * 0.5 + 0.08, 1.275, d * 0.5 + 0.02), Color("6b4a35"), "DoorPostR")
	_house_visual(root, Vector3(gap + 0.32, 0.18, 0.16), Vector3(0.0, 2.6, d * 0.5 + 0.02), Color("6b4a35"), "DoorLintel")
	var door := _house_visual(root, Vector3(1.72, 2.3, 0.1), Vector3(gap * 0.5 + 0.76, 1.15, d * 0.5 - 0.75), Color("8a5a3c"), "OpenDoor")
	door.rotation.y = deg_to_rad(-62.0)
	# Warm glowing doorway threshold and windows.
	var threshold_mesh := _house_visual(root, Vector3(gap, 0.08, 0.22), Vector3(0.0, 0.03, d * 0.5 + 0.05), Color("ffd98a"), "WarmThreshold")
	threshold_mesh.mesh.material = GameVisuals.mat(Color("ffd98a"), 0.5, 1.4)
	var glow := GameVisuals.box(root, Vector3(gap + 0.1, 2.35, 0.08), Vector3(0.0, 1.2, d * 0.5 - 0.12), Color("ffcf70"))
	glow.mesh.material = GameVisuals.mat(Color("ffcf70"), 0.5, 1.3)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_house_window(root, Vector3(-w * 0.32, h * 0.60, d * 0.5 + 0.04), Vector2(1.2, 1.15), true)
	_house_window(root, Vector3(w * 0.32, h * 0.60, d * 0.5 + 0.04), Vector2(1.2, 1.15), true)
	_house_window(root, Vector3(-w * 0.5 - 0.04, h * 0.58, 0.0), Vector2(0.1, 1.2), true)
	# Bed with blanket and pillow (visual only; respawn point sits on it).
	var bed_local := Vector3(-w * 0.5 + 2.2, 0.0, -d * 0.5 + 1.55)
	_house_visual(root, Vector3(2.1, 0.5, 1.25), bed_local + Vector3(0.0, 0.27, 0.0), Color("6b4a35"), "BedFrame")
	_house_visual(root, Vector3(1.95, 0.18, 1.1), bed_local + Vector3(0.0, 0.59, 0.0), Color("c1121f"), "BedBlanket")
	_house_visual(root, Vector3(0.72, 0.15, 0.42), bed_local + Vector3(-0.55, 0.66, 0.0), Color("fff7ed"), "BedPillow")
	# Warm yellow lights spilling from the front door and a cosy lamp inside.
	var door_light := OmniLight3D.new()
	door_light.name = "WarmDoorLight"
	door_light.light_color = WARM_LIGHT_COLOR
	door_light.light_energy = SAVE_LIGHT_ENERGY
	door_light.omni_range = SAVE_LIGHT_RANGE
	door_light.distance_fade_enabled = true
	door_light.distance_fade_begin = 24.0
	door_light.distance_fade_length = 10.0
	door_light.position = Vector3(0.0, 2.1, d * 0.5 + 1.4)
	root.add_child(door_light)
	_warm_lights.append(door_light)
	var inner_light := OmniLight3D.new()
	inner_light.name = "WarmInsideLight"
	inner_light.light_color = WARM_LIGHT_COLOR
	inner_light.light_energy = 1.0
	inner_light.omni_range = 5.5
	inner_light.distance_fade_enabled = true
	inner_light.distance_fade_begin = 22.0
	inner_light.distance_fade_length = 8.0
	inner_light.position = Vector3(0.0, h - 0.8, 0.0)
	root.add_child(inner_light)
	# Chimney smoke rising from the roof.
	var smoke := CPUParticles3D.new()
	smoke.name = "ChimneySmoke"
	smoke.position = chimney_local + Vector3(0.0, 1.25, 0.0)
	smoke.amount = 16
	smoke.lifetime = 2.8
	smoke.preprocess = 1.6
	smoke.randomness = 0.5
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.18
	smoke.direction = Vector3(0.0, 1.0, 0.0)
	smoke.spread = 16.0
	smoke.gravity = Vector3(0.35, 0.55, 0.1)
	smoke.initial_velocity_min = 0.9
	smoke.initial_velocity_max = 1.6
	smoke.scale_amount_min = 0.35
	smoke.scale_amount_max = 0.75
	smoke.color = Color(0.86, 0.89, 0.94, 0.72)
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 7
	puff.rings = 4
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.albedo_color = Color(0.9, 0.92, 0.96, 0.8)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = puff_mat
	smoke.mesh = puff
	smoke.emitting = true
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smoke)
	# Sign over the door.
	var label := Label3D.new()
	label.name = "SaveHouseLabel"
	label.text = "SAVE HOUSE"
	label.font_size = 46
	label.pixel_size = 0.0056
	label.outline_size = 14
	label.modulate = Color("ffd98a")
	label.outline_modulate = Color("4a2c08")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, 3.0, d * 0.5 + 0.25)
	root.add_child(label)

	var bed_world := _local_to_world(pos, yaw, bed_local)
	var door_world := _local_to_world(pos, yaw, Vector3(0.0, 0.0, d * 0.5 + 1.0))
	_save_houses.append({
		"index": index, "district": district_id, "pos": pos, "yaw": yaw,
		"w": w, "d": d, "height": h,
		"bed": Vector3(bed_world.x, 0.06, bed_world.z),
		"door": Vector3(door_world.x, 0.0, door_world.z),
		"smoke": smoke,
		"door_light": door_light,
		"root": root,
		"roof": roof_nodes,
	})


func _build_solid_house(pos: Vector3, yaw: float, w: float, d: float, h: float, wall_color: Color, roof_color: Color) -> void:
	var root := Node3D.new()
	root.name = "House_%d" % _plain_house_index
	_plain_house_index += 1
	root.position = pos
	root.rotation.y = yaw
	_root.add_child(root)
	var body := StaticBody3D.new()
	body.name = "HouseBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(0.0, h * 0.5, 0.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, h, d)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, h, d)
	box.material = GameVisuals.mat(wall_color)
	mesh.mesh = box
	body.add_child(mesh)
	root.add_child(body)
	_house_roof(root, w, d, h, roof_color)
	_house_visual(root, Vector3(0.8, 1.9, 0.8), Vector3(w * 0.25, h + 1.9, -d * 0.2), Color("8c5a4a"), "Chimney")
	_house_visual(root, Vector3(1.15, 2.25, 0.12), Vector3(0.0, 1.125, d * 0.5 + 0.04), Color("7a4a2e"), "ClosedDoor")
	_house_visual(root, Vector3(1.6, 0.14, 0.5), Vector3(0.0, 0.09, d * 0.5 + 0.5), Color("f6fbff"), "DoorstepSnow")
	_house_window(root, Vector3(-w * 0.3, h * 0.60, d * 0.5 + 0.04), Vector2(1.3, 1.2), (_plain_house_index % 3) == 1)
	_house_window(root, Vector3(w * 0.3, h * 0.60, d * 0.5 + 0.04), Vector2(1.3, 1.2), (_plain_house_index % 4) == 0)
	_house_window(root, Vector3(-w * 0.5 - 0.04, h * 0.58, 0.0), Vector2(0.1, 1.25), false)
	_house_window(root, Vector3(w * 0.5 + 0.04, h * 0.58, 0.0), Vector2(0.1, 1.25), false)
	# Solid houses get an occluder too: with occlusion culling on, the houses
	# hide the scenery behind them from the top-down camera.
	MapProps.add_house_occluder(root)


func _house_wall(parent: Node3D, size: Vector3, local_pos: Vector3, color: Color, label: String) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = local_pos
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mesh.mesh = box
	body.add_child(mesh)
	parent.add_child(body)


func _house_visual(parent: Node3D, size: Vector3, local_pos: Vector3, color: Color, label: String) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = label
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mesh.mesh = box
	mesh.position = local_pos
	parent.add_child(mesh)
	return mesh


func _house_window(parent: Node3D, local_pos: Vector3, size: Vector2, warm: bool) -> void:
	var color := Color("ffd98a") if warm else Color("9fd8ff")
	var energy := 1.2 if warm else 0.15
	var mesh := GameVisuals.box(parent, Vector3(size.x, size.y, 0.12 if size.x >= size.y else size.x), local_pos, color)
	mesh.name = "Window"
	if size.x < size.y:
		mesh.mesh.size = Vector3(0.12, size.y, 1.3)
	mesh.mesh.material = GameVisuals.mat(color, 0.5, energy)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Build a house roof and snow cap. Returns the roof meshes so callers can
## hide them while a player is inside the house.
func _house_roof(parent: Node3D, w: float, d: float, h: float, roof_color: Color) -> Array:
	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var prism := PrismMesh.new()
	prism.size = Vector3(w + 0.8, 2.4, d + 0.8)
	prism.material = GameVisuals.mat(roof_color)
	roof.mesh = prism
	roof.position = Vector3(0.0, h + 1.2, 0.0)
	parent.add_child(roof)
	var snow := _house_visual(parent, Vector3(w * 0.82, 0.15, d * 0.42), Vector3(0.0, h + 1.3, 0.0), Color("f6fbff"), "RoofSnow")
	return [roof, snow]


func _build_covers() -> void:
	var car_colors: Array[Color] = [Color("3a86ff"), Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("9b5de5")]
	var cars_placed := 0
	var banks_placed := 0
	var cover_index := 0
	# Parked cars near the plazas of every hunt district.
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		var placed_here := 0
		var tries := 0
		while placed_here < 2 and tries < 24:
			tries += 1
			var angle := _rng.randf_range(0.0, TAU)
			var radius := _rng.randf_range(7.5, 11.5)
			var pos := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			if not _pos_free(pos, 2.2, true):
				continue
			var cover := Cover.new()
			cover.name = "Cover_%d" % cover_index
			cover_index += 1
			cover.kind = Cover.Kind.CAR
			cover.variant = _rng.randi() % 4
			cover.position = pos
			cover.rotation.y = 0.0 if _rng.randf() < 0.5 else PI
			_root.add_child(cover)
			_add_blocker(pos, Vector2(2.2, 3.8))
			placed_here += 1
			cars_placed += 1
	# Snowbanks along curbs, roads edges and yards across the whole map.
	var bank_tries := 0
	while banks_placed < 18 and bank_tries < 160:
		bank_tries += 1
		var pos := Vector3(_rng.randf_range(-HALF_W + 6.0, HALF_W - 6.0), 0.0, _rng.randf_range(-62.0, 62.0))
		if not _pos_free(pos, 1.8, true):
			continue
		var bank := Cover.new()
		bank.name = "Cover_%d" % cover_index
		cover_index += 1
		bank.kind = Cover.Kind.SNOWBANK
		bank.variant = _rng.randi() % 4
		bank.position = pos
		_root.add_child(bank)
		_add_blocker(pos, Vector2(2.4, 1.6))
		banks_placed += 1
	# Gift stacks on the mall plaza, kept off the door axis and boss podium.
	var gifts_placed := 0
	var gift_tries := 0
	while gifts_placed < 7 and gift_tries < 60:
		gift_tries += 1
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var pos := Vector3(side * _rng.randf_range(9.0, 21.0), 0.0, _rng.randf_range(-43.5, -32.0))
		if not _pos_free(pos, 2.0, true):
			continue
		var gift := Cover.new()
		gift.name = "Cover_%d" % cover_index
		cover_index += 1
		gift.kind = Cover.Kind.GIFT
		gift.variant = _rng.randi() % 4
		gift.position = pos
		_root.add_child(gift)
		_add_blocker(pos, Vector2(1.4, 1.4))
		gifts_placed += 1
	if cars_placed + banks_placed + gifts_placed < 12:
		# Guarantee enough cover even on unlucky seeds: extra snowbanks at fixed spots.
		for extra: Vector3 in [Vector3(8.0, 0.0, 44.0), Vector3(-8.0, 0.0, 30.0), Vector3(30.0, 0.0, -2.0), Vector3(-16.0, 0.0, 12.0)]:
			if _pos_free(extra, 1.6, true):
				var bank2 := Cover.new()
				bank2.name = "Cover_%d" % cover_index
				cover_index += 1
				bank2.kind = Cover.Kind.SNOWBANK
				bank2.position = extra
				_root.add_child(bank2)
				_add_blocker(extra, Vector2(2.4, 1.6))



## Knock-over physics props (trash cans and boxes) scattered around the hunt
## plazas as mobile cover.
func _build_physics_props() -> void:
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		for i in 2:
			var placed := false
			for attempt in 16:
				var angle := _rng.randf_range(0.0, TAU)
				var radius := _rng.randf_range(5.5, 10.5)
				var pos := center + Vector3(cos(angle) * radius, 0.03, sin(angle) * radius)
				if not _pos_free(pos, 1.0, true):
					continue
				var prop := PhysicsProp.new()
				prop.setup(PhysicsProp.Kind.TRASHCAN if (i + (attempt % 2)) % 2 == 0 else PhysicsProp.Kind.BOX)
				prop.position = pos
				_root.add_child(prop)
				placed = true
				break
			if not placed:
				var prop2 := PhysicsProp.new()
				prop2.setup(PhysicsProp.Kind.BOX if i == 0 else PhysicsProp.Kind.TRASHCAN)
				var off := Vector3(7.0 + float(i) * 1.8, 0.03, 4.5)
				prop2.position = center + off
				_root.add_child(prop2)


func _build_trees() -> void:
	var leaf_colors: Array[Color] = [Color("2f6b4f"), Color("3b7a57"), Color("285a45")]
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 260:
		tries += 1
		var id: String = HUNT_DISTRICTS[_rng.randi() % HUNT_DISTRICTS.size()]
		var data: Dictionary = _districts[id]
		var x0 := float(data["x0"]) + 4.0
		var x1 := float(data["x1"]) - 4.0
		var z0 := float(data["z0"]) + 4.0
		var z1 := float(data["z1"]) - 4.0
		var pos := Vector3(_rng.randf_range(x0, x1), 0.0, _rng.randf_range(z0, z1))
		if not _pos_free(pos, 1.2, true):
			continue
		var center := district_center(id)
		if Vector2(pos.x - center.x, pos.z - center.z).length() < 7.5:
			continue
		var trunk_h := _rng.randf_range(1.8, 2.6)
		var body := StaticBody3D.new()
		body.name = "Tree"
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		var shape := CylinderShape3D.new()
		shape.radius = 0.38
		shape.height = trunk_h
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = Vector3(0.0, trunk_h * 0.5, 0.0)
		body.add_child(cs)
		_root.add_child(body)
		_visual_box(Vector3(0.42, trunk_h, 0.42), pos + Vector3(0.0, trunk_h * 0.5, 0.0), Color("6b4a35"), 0.0, "Trunk")
		var leaf_color: Color = leaf_colors[_rng.randi() % leaf_colors.size()]
		for tier in 3:
			var cone := MeshInstance3D.new()
			cone.name = "PineTier%d" % tier
			var tree_mesh := CylinderMesh.new()
			var radius := 1.55 - float(tier) * 0.36
			tree_mesh.top_radius = 0.02
			tree_mesh.bottom_radius = radius
			tree_mesh.height = 1.7
			tree_mesh.radial_segments = 10
			tree_mesh.material = GameVisuals.mat(leaf_color.lightened(float(tier) * 0.06))
			cone.mesh = tree_mesh
			cone.position = pos + Vector3(0.0, trunk_h + 0.55 + float(tier) * 0.95, 0.0)
			_root.add_child(cone)
			var snow_cap := MeshInstance3D.new()
			snow_cap.name = "PineSnow%d" % tier
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = 0.02
			cap_mesh.bottom_radius = radius * 0.62
			cap_mesh.height = 0.62
			cap_mesh.radial_segments = 10
			cap_mesh.material = GameVisuals.mat(Color("f6fbff"))
			snow_cap.mesh = cap_mesh
			snow_cap.position = cone.position + Vector3(0.0, 0.56, 0.0)
			_root.add_child(snow_cap)
		_add_blocker(pos, Vector2(1.0, 1.0))
		placed += 1


func _add_street_lamp(pos: Vector3, with_light: bool = true) -> void:
	# Slim iron post with a glowing head. The OmniLight is off by day and
	# switched on by set_night(true).
	var body := StaticBody3D.new()
	body.name = "LampPost"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.3, 5.0, 0.3)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, 2.5, 0.0)
	body.add_child(cs)
	var post := MeshInstance3D.new()
	var post_box := BoxMesh.new()
	post_box.size = Vector3(0.22, 5.0, 0.22)
	post_box.material = GameVisuals.mat(Color("334155"))
	post.mesh = post_box
	post.position = Vector3(0.0, 2.5, 0.0)
	body.add_child(post)
	_root.add_child(body)

	var lamp := MeshInstance3D.new()
	lamp.name = "StreetLamp"
	var sphere := SphereMesh.new()
	sphere.radius = 0.34
	sphere.height = 0.68
	sphere.radial_segments = 16
	sphere.rings = 8
	lamp.mesh = sphere
	lamp.position = pos + Vector3(0.0, 5.15, 0.0)
	lamp.material_override = _lamp_day_mat
	_root.add_child(lamp)
	_street_lamps.append(lamp)

	if with_light:
		var light := OmniLight3D.new()
		light.name = "StreetLight"
		light.light_color = STREET_LIGHT_COLOR
		light.light_energy = 0.0
		light.omni_range = STREET_LIGHT_RANGE
		light.distance_fade_enabled = true
		light.distance_fade_begin = 36.0
		light.distance_fade_length = 12.0
		light.position = pos + Vector3(0.0, 4.9, 0.0)
		light.visible = false
		_root.add_child(light)
		_street_lights.append(light)
	_add_blocker(pos, Vector2(0.6, 0.6))


func _build_street_lights() -> void:
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		for off: Vector2 in [Vector2(-7.0, -5.0), Vector2(7.0, -5.0), Vector2(-7.0, 5.0), Vector2(7.0, 5.0)]:
			var pos := center + Vector3(off.x, 0.0, off.y)
			if _pos_free(pos, 0.5):
				_add_street_lamp(pos)
	# Extra lamps flanking the south entrance, the row-1 avenue and the mall plaza.
	for pos: Vector3 in [
		Vector3(-5.4, 0.0, 60.0), Vector3(5.4, 0.0, 60.0),
		Vector3(-17.0, 0.0, 36.0), Vector3(17.0, 0.0, 36.0),
		Vector3(-10.0, 0.0, -29.5), Vector3(10.0, 0.0, -29.5),
		Vector3(-8.0, 0.0, -40.0), Vector3(8.0, 0.0, -40.0),
	]:
		if _pos_free(pos, 0.5):
			_add_street_lamp(pos)


## Give every hunt plot its own look: a pastel medallion in the plaza, two
## accent-coloured banner poles and a floating district name sign. Cheap
## shared-material primitives keep the draw cost low while making each plot
## readable at a glance.
func _build_district_markers() -> void:
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		var accent: Color = DISTRICT_ACCENTS.get(id, Color("3a86ff")) as Color
		var marker := Node3D.new()
		marker.name = "DistrictMarker_" + id
		_root.add_child(marker)

		# Wide pastel medallion flat on the plaza paving.
		var disc := MeshInstance3D.new()
		disc.name = "DistrictMedallion_" + id
		var cyl := CylinderMesh.new()
		cyl.top_radius = 3.3
		cyl.bottom_radius = 3.3
		cyl.height = 0.025
		cyl.radial_segments = 28
		cyl.material = GameVisuals.mat(accent.lerp(Color("fff7ed"), 0.72), 0.85)
		disc.mesh = cyl
		disc.position = center + Vector3(0.0, 0.075, 0.0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(disc)
		var ring := MeshInstance3D.new()
		ring.name = "DistrictRing_" + id
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 3.42
		ring_mesh.outer_radius = 3.62
		ring_mesh.rings = 28
		ring_mesh.ring_segments = 8
		ring_mesh.material = GameVisuals.mat(accent.lerp(Color("fff7ed"), 0.18), 0.7)
		ring.mesh = ring_mesh
		ring.position = center + Vector3(0.0, 0.08, 0.0)
		ring.scale.y = 0.15
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(ring)

		# Two banner poles on the north corners of the plaza.
		for side: float in [-1.0, 1.0]:
			var pole_pos := center + Vector3(side * 4.7, 0.0, -4.7)
			var pole := _static_box(Vector3(0.24, 4.2, 0.24), pole_pos + Vector3(0.0, 2.1, 0.0), Color("5b4a3a"), "BannerPole_%s_%d" % [id, int(side)])
			pole.set_meta("district_marker", true)
			var banner := _visual_box(Vector3(1.25, 0.88, 0.06), pole_pos + Vector3(-side * 0.68, 3.45, 0.0), accent, 0.0, "DistrictBanner_%s_%d" % [id, int(side)])
			banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			banner.material_override = GameVisuals.mat(accent, 0.72)
			var cap := _visual_box(Vector3(0.44, 0.18, 0.44), pole_pos + Vector3(0.0, 4.32, 0.0), Color("f6fbff"), 0.0, "BannerSnow_%s_%d" % [id, int(side)])
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_blocker(pole_pos, Vector2(0.6, 0.6))

		# Floating district name above the medallion.
		var sign := Label3D.new()
		sign.name = "DistrictSign"
		sign.text = district_name(id).to_upper()
		sign.font_size = 58
		sign.pixel_size = 0.0085
		sign.outline_size = 14
		sign.modulate = Color("fffdf5")
		sign.outline_modulate = accent.darkened(0.55)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position = center + Vector3(0.0, 4.65, 0.0)
		marker.add_child(sign)


## Distance culling and cheap look polish: far scenery fades out while its
## physics stays active, so the neighborhood stays readable but never draws
## every roof, tree and lamp at once.
func _apply_visual_ranges() -> void:
	for node: Node in _root.find_children("*", "GeometryInstance3D", true, false):
		if node is CPUParticles3D:
			continue
		var gi := node as GeometryInstance3D
		if gi == null:
			continue
		var end := 92.0
		if gi is Label3D:
			end = 68.0
		else:
			var bucket := _visual_bucket(node)
			if bucket.begins_with("SaveHouse_") or bucket.begins_with("House_"):
				end = 82.0
			elif bucket == "Tree" or bucket.begins_with("Cover_") or bucket.begins_with("Pine") or bucket == "Trunk":
				end = 58.0
			elif bucket == "LampPost" or bucket == "StreetLamp":
				end = 62.0
			elif bucket.begins_with("DistrictMarker_") or bucket.begins_with("Banner") or bucket.begins_with("District"):
				end = 68.0
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = 10.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _visual_bucket(node: Node) -> String:
	var current: Node = node
	while current != null and current.get_parent() != null and current.get_parent() != _root:
		current = current.get_parent()
	return str(current.name) if current != null else ""


func _compute_spawn_slots() -> void:
	for i in 8:
		var x := -7.0 + float(i) * 2.0
		_spawn_points.append(Vector3(x, 0.0, ENTRANCE_Z))
	for id: String in HUNT_DISTRICTS:
		var center := district_center(id)
		var slots: Array[Vector3] = []
		var tries := 0
		while slots.size() < 10 and tries < 240:
			tries += 1
			var angle := _rng.randf_range(0.0, TAU)
			var radius := _rng.randf_range(4.2, 11.0)
			var pos := Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
			if district_of(pos) != id:
				continue
			if not _pos_free(pos, 1.2):
				continue
			var too_close := false
			for other: Vector3 in slots:
				if Vector2(other.x - pos.x, other.z - pos.z).length() < 2.4:
					too_close = true
					break
			if too_close:
				continue
			slots.append(pos)
		_wave_slots[id] = slots
