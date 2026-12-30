class_name MallComplex
extends Node3D
## Huge, seeded, multi-floor Snowball Mall behind the sliding entrance doors.
##
## Three floors (y = 0, 6, 12) hold four combat shop cells, a card shop cell
## and the final Mall Santa room. Every new run reshuffles which wing each
## cell sits in, room sizes and depth, shop names, decor and colours. Each
## combat cell's sliding door stays locked until the previous cell's rival wave
## is cleared; clearing cell 0 also unlocks the upgrade shop and clearing the
## last cell opens the boss room. Stairs (floor 0 -> 1) and an escalator
## (floor 1 -> 2) join the floors in the central atrium, next to a glass
## elevator that stops on the floor a kid waits at and cycles between all
## three floors.

const FLOOR_COUNT := 3
const FLOOR_HEIGHT := 6.0
const COMBAT_CELL_COUNT := 4
const HALF_W := 46.0
const BACK_Z := -172.0
const FRONT_Z := -46.8
const ELEVATOR_Z := -118.0
const STAIR_Z_FRONT := -56.0
const STAIR_Z_BACK := -70.0
const ESCALATOR_Z_FRONT := -92.0
const ESCALATOR_Z_BACK := -106.0
const SHOP_NAMES: Array[String] = [
	"TOY EMPORIUM", "BOOK NOOK", "COCOA CORNER", "SPORTS DEPOT",
	"GAME ARCADE", "BAKERY", "WINTER WEAR", "TECH HUT", "GIFT GALLERY",
]
const DECO_NAMES: Array[String] = [
	"TOYS", "BOOKS", "COFFEE", "GAMES", "BAKERY", "FASHION",
	"SPORTS", "ELECTRONICS", "CARDS", "CANDLES", "SHOES", "HATS",
]
const WALL_PALETTE: Array[Color] = [
	Color("d7e3f0"), Color("e8d5c4"), Color("cde7df"), Color("f1ddc0"),
	Color("dccfe8"), Color("f3c9c9"), Color("c9d8f0"),
]
const FLOOR_PALETTE: Array[Color] = [
	Color("c9b8a8"), Color("b9c6d6"), Color("d6c4b4"), Color("bfd0c8"),
]

var seed_value := 0
var _rng := RandomNumberGenerator.new()
var _root: Node3D
var _floor_roots: Array[Node3D] = []
var _connector_root: Node3D
var _roof: MeshInstance3D
var _cells: Array[Dictionary] = []
var _cell_doors: Array[MallCellDoor] = []
var _cleared: Array[bool] = [false, false, false, false]
var _shop: Dictionary = {}
var _shop_door: MallCellDoor
var _shop_pos := Vector3.ZERO
var _shop_floor := 1
var _boss: Dictionary = {}
var _boss_door: MallCellDoor
var _boss_center := Vector3(0.0, 12.0, -144.0)
var _ramps: Array[Dictionary] = []
var _connectors: Array[Dictionary] = []
var _signature := ""
var _elevator_plat: Node3D
var _elevator_y := 0.0
var _elevator_target := 0.0
var _elevator_index := 0
var _elevator_moving := false
var _elevator_wait := 0.0
var _elevator_light: OmniLight3D
var _lights: Array[OmniLight3D] = []


func build(p_seed: int) -> void:
	seed_value = p_seed
	if _root != null and is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = Node3D.new()
	_root.name = "MallComplexBuilt"
	add_child(_root)
	_rng.seed = int(p_seed) ^ 0x4D414C4C
	_floor_roots.clear()
	_cells.clear()
	_cell_doors.clear()
	_cleared = [false, false, false, false]
	_ramps.clear()
	_connectors.clear()
	_lights.clear()
	_shop = {}
	_boss = {}
	for f in FLOOR_COUNT:
		var fr := Node3D.new()
		fr.name = "Floor%d" % f
		_root.add_child(fr)
		_floor_roots.append(fr)
	_connector_root = Node3D.new()
	_connector_root.name = "VerticalConnectors"
	_root.add_child(_connector_root)
	_build_shell()
	_build_roof()
	_build_lobby()
	_build_cells()
	_build_shop_cell()
	_build_boss_room()
	_build_connectors()
	_build_decor()
	_build_physics_props()
	_compute_signature()
	update_view([Vector3.ZERO])


func floor_y(floor_index: int) -> float:
	return clampf(float(floor_index), 0.0, float(FLOOR_COUNT - 1)) * FLOOR_HEIGHT


func roof_node() -> MeshInstance3D:
	return _roof


func entry_pos() -> Vector3:
	return Vector3(0.0, 0.0, -52.0)


func is_inside_mall(pos: Vector3) -> bool:
	return absf(pos.x) <= HALF_W and pos.z <= -45.5 and pos.z >= BACK_Z - 0.6


func _build_shell() -> void:
	var z0 := FRONT_Z
	var z1 := BACK_Z
	var depth := z0 - z1
	var mid_z := (z0 + z1) * 0.5
	for f in FLOOR_COUNT:
		var fy := floor_y(f)
		var fr := _floor_roots[f]
		var floor_color: Color = FLOOR_PALETTE[_rng.randi() % FLOOR_PALETTE.size()]
		# Slab top is exactly fy; the player's surface provider walks on it.
		var body := StaticBody3D.new()
		body.name = "MallFloorSlab%d" % f
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(HALF_W * 2.0, 0.5, depth)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		body.position = Vector3(0.0, fy - 0.25, mid_z)
		fr.add_child(body)
		GameVisuals.box(fr, Vector3(HALF_W * 2.0, 0.04, depth), Vector3(0.0, fy + 0.02, mid_z), floor_color)
		# Floor colour inlay down the central atrium.
		GameVisuals.box(fr, Vector3(11.0, 0.03, depth - 6.0), Vector3(0.0, fy + 0.045, mid_z), Color("e9d7bf"))
		# Outer walls for this floor.
		var wcol := Color("d7e3f0")
		_add_wall(fr, Vector3(1.0, 4.6, depth), Vector3(-HALF_W - 0.5, fy + 2.3, mid_z), wcol)
		_add_wall(fr, Vector3(1.0, 4.6, depth), Vector3(HALF_W + 0.5, fy + 2.3, mid_z), wcol)
		_add_wall(fr, Vector3(HALF_W * 2.0 + 2.0, 4.6, 1.0), Vector3(0.0, fy + 2.3, BACK_Z - 0.5), wcol)
		# Tall front-outer wall pieces beside the facade (keeps the mall sealed).
		_add_wall(fr, Vector3(1.0, 4.6, 3.0), Vector3(-HALF_W - 0.5, fy + 2.3, FRONT_Z - 1.0), wcol)
		_add_wall(fr, Vector3(1.0, 4.6, 3.0), Vector3(HALF_W + 0.5, fy + 2.3, FRONT_Z - 1.0), wcol)


func _build_roof() -> void:
	var depth := FRONT_Z - BACK_Z
	var mid_z := (FRONT_Z + BACK_Z) * 0.5
	_roof = MeshInstance3D.new()
	_roof.name = "MallRoofBand"
	var box := BoxMesh.new()
	box.size = Vector3(HALF_W * 2.0 + 2.0, 0.9, depth + 2.4)
	box.material = GameVisuals.mat(Color("a4161a"))
	_roof.mesh = box
	_roof.position = Vector3(0.0, FLOOR_COUNT * FLOOR_HEIGHT + 0.45, mid_z)
	_root.add_child(_roof)
	var snow := GameVisuals.box(_root, Vector3(HALF_W * 2.0 - 2.0, 0.12, depth - 2.0), Vector3(0.0, FLOOR_COUNT * FLOOR_HEIGHT + 0.96, mid_z), Color("f6fbff"))
	snow.name = "MallRoofSnow"


func _build_lobby() -> void:
	var fr := _floor_roots[0]
	# Welcome mat and directory sign in the entrance lobby.
	GameVisuals.box(fr, Vector3(8.0, 0.04, 4.0), Vector3(0.0, 0.055, -51.5), Color("8b1e2d"))
	GameVisuals.box(fr, Vector3(4.0, 0.035, 2.2), Vector3(0.0, 0.08, -51.5), Color("ffd166"))
	var sign := Label3D.new()
	sign.name = "MallDirectory"
	sign.text = "SNOWBALL MALL  •  3 FLOORS  •  CLEAR SHOPS TO UNLOCK SLIDING DOORS"
	sign.font_size = 46
	sign.pixel_size = 0.008
	sign.outline_size = 12
	sign.modulate = Color("fff7ed")
	sign.outline_modulate = Color("5a0d12")
	sign.position = Vector3(0.0, 3.4, -57.5)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fr.add_child(sign)
	# Atrium planters and benches for cover / jumping practice.
	for i in 4:
		var z := -58.0 - float(i) * 26.0
		for side: float in [-1.0, 1.0]:
			var cover := Cover.new()
			cover.kind = Cover.Kind.BENCH if (i + int(side)) % 2 == 0 else Cover.Kind.GIFT
			cover.position = Vector3(side * 5.4, 0.0, z)
			cover.hp = 4
			fr.add_child(cover)
	# Lobby pillars.
	for side: float in [-1.0, 1.0]:
		for z: float in [-49.5, -59.0, -66.0]:
			_add_wall(fr, Vector3(0.9, 4.4, 0.9), Vector3(side * 11.5, 2.2, z), Color("f1e3d3"))


func _build_cells() -> void:
	var names_pool := SHOP_NAMES.duplicate()
	_shuffle(names_pool)
	var defs: Array[Dictionary] = [
		{"floor": 0, "z": -73.0 + _rng.randf_range(-3.0, 3.0), "w": _rng.randf_range(26.0, 30.0), "d": _rng.randf_range(22.0, 27.0), "side": 1.0 if _rng.randf() < 0.5 else -1.0},
		{"floor": 0, "z": -119.0 + _rng.randf_range(-5.0, 5.0), "w": _rng.randf_range(28.0, 33.0), "d": _rng.randf_range(25.0, 30.0), "side": 1.0 if _rng.randf() < 0.5 else -1.0},
		{"floor": 1, "z": -84.0 + _rng.randf_range(-5.0, 5.0), "w": _rng.randf_range(26.0, 31.0), "d": _rng.randf_range(23.0, 28.0), "side": 1.0 if _rng.randf() < 0.5 else -1.0},
		{"floor": 2, "z": -86.0 + _rng.randf_range(-6.0, 6.0), "w": _rng.randf_range(28.0, 33.0), "d": _rng.randf_range(24.0, 29.0), "side": 1.0 if _rng.randf() < 0.5 else -1.0},
	]
	for i in defs.size():
		var d: Dictionary = defs[i]
		var floor_i := int(d["floor"])
		var fy := floor_y(floor_i)
		var side := float(d["side"])
		var w := float(d["w"])
		var depth := float(d["d"])
		var cz := float(d["z"])
		var cx := side * (8.0 + w * 0.5)
		var wall_color: Color = WALL_PALETTE[_rng.randi() % WALL_PALETTE.size()]
		var cell_name := str(names_pool[i % names_pool.size()])
		var fr := _floor_roots[floor_i]
		var inner_x := cx - side * w * 0.5
		_build_room_walls(fr, cx, fy, cz, w, depth, wall_color, "x", inner_x, 5.0)
		var door := MallCellDoor.new()
		door.setup("%s  •  WAVE %d" % [cell_name, i + 1], i == 0)
		door.position = Vector3(inner_x, fy, cz)
		door.rotation.y = PI * 0.5
		fr.add_child(door)
		_cell_doors.append(door)
		var center := Vector3(cx, fy, cz)
		var slots: Array[Vector3] = []
		for k in 8:
			var sx := -w * 0.30 + float(k % 4) * (w * 0.20) - w * 0.04
			var sz := -depth * 0.26 + float(k / 4) * (depth * 0.48)
			slots.append(Vector3(cx + sx, fy, cz + sz))
		_cells.append({
			"index": i, "name": cell_name, "floor": floor_i, "center": center,
			"size": Vector2(w, depth), "side": side, "door": door,
			"slots": slots, "wall_color": wall_color,
		})
		_build_cell_cover(fr, i, center, w, depth, fy, side)


func _build_cell_cover(fr: Node3D, index: int, center: Vector3, w: float, depth: float, fy: float, side: float) -> void:
	var kinds: Array[Cover.Kind] = [Cover.Kind.SNOWBANK, Cover.Kind.BENCH, Cover.Kind.GIFT, Cover.Kind.BIN, Cover.Kind.CAR]
	for k in 3:
		var ox := _rng.randf_range(-w * 0.28, w * 0.28)
		var oz := _rng.randf_range(-depth * 0.28, depth * 0.28)
		if k == 0:
			ox = -side * w * 0.22
			oz = -depth * 0.20
		var kind: Cover.Kind = kinds[(index + k) % kinds.size()]
		var cover := Cover.new()
		cover.kind = kind
		cover.name = "MallCover_%d_%d" % [index, k]
		cover.position = Vector3(center.x + ox, fy, center.z + oz)
		cover.rotation.y = 0.0 if k % 2 == 0 else PI * 0.5
		fr.add_child(cover)
	# Guarantee one trash can and one box per combat cell for Do U Lift.
	for prop_i in 2:
		var prop := PhysicsProp.new()
		prop.setup(PhysicsProp.Kind.TRASHCAN if prop_i == 0 else PhysicsProp.Kind.BOX)
		prop.name = "MallProp_%d_%d" % [index, prop_i]
		prop.position = Vector3(center.x + (side * (w * 0.18) if prop_i == 0 else -side * w * 0.2), fy + 0.03, center.z + depth * (0.24 if prop_i == 0 else -0.22))
		fr.add_child(prop)


func _build_shop_cell() -> void:
	var floor_i := 1
	var fy := floor_y(floor_i)
	var side := -1.0 if bool(_rng.randf() < 0.5) else 1.0
	var w := _rng.randf_range(23.0, 27.0)
	var depth := _rng.randf_range(22.0, 26.0)
	var cz := -126.0 + _rng.randf_range(-4.0, 4.0)
	var cx := side * (8.0 + w * 0.5)
	var fr := _floor_roots[floor_i]
	var wall_color: Color = WALL_PALETTE[_rng.randi() % WALL_PALETTE.size()]
	var inner_x := cx - side * w * 0.5
	_build_room_walls(fr, cx, fy, cz, w, depth, wall_color, "x", inner_x, 5.0)
	_shop_door = MallCellDoor.new()
	_shop_door.setup("UPGRADE SHOP  •  CLEAR SHOP 1", false)
	_shop_door.position = Vector3(inner_x, fy, cz)
	_shop_door.rotation.y = PI * 0.5
	fr.add_child(_shop_door)
	# Kiosk counter and clerk inside the shop cell.
	var center := Vector3(cx, fy, cz)
	GameVisuals.box(fr, Vector3(4.0, 0.95, 1.5), center + Vector3(side * 1.6, 0.48, 0.0), Color("7c3f2c")).name = "ShopCounter"
	GameVisuals.box(fr, Vector3(4.2, 0.12, 1.7), center + Vector3(side * 1.6, 1.0, 0.0), Color("ffd166")).name = "ShopCounterTop"
	GameVisuals.box(fr, Vector3(4.8, 0.16, 2.6), center + Vector3(side * 1.6, 2.7, 0.0), Color("c1121f")).name = "ShopAwning"
	var clerk := Node3D.new()
	clerk.name = "ShopClerk"
	clerk.position = center + Vector3(side * 2.8, 0.0, 0.0)
	fr.add_child(clerk)
	GameVisuals.box(clerk, Vector3(0.7, 1.2, 0.5), Vector3(0.0, 0.6, 0.0), Color("2f6b4f"))
	GameVisuals.sphere(clerk, 0.32, Vector3(0.0, 1.42, 0.0), Color("f6c8a8"))
	var hat := GameVisuals.box(clerk, Vector3(0.72, 0.2, 0.72), Vector3(0.0, 1.78, 0.0), Color("c1121f"))
	hat.name = "ClerkHat"
	var card_stack := GameVisuals.box(clerk, Vector3(0.5, 0.45, 0.22), Vector3(-side * 1.3, 1.28, 0.0), Color("9fd8ff"))
	card_stack.name = "CardStack"
	var sign := Label3D.new()
	sign.name = "UpgradeShopSign"
	sign.text = "UPGRADE SHOP  •  SPEND RIVAL MONEY  •  A: SHOP"
	sign.font_size = 46
	sign.pixel_size = 0.0075
	sign.outline_size = 14
	sign.modulate = Color("ffd166")
	sign.outline_modulate = Color("0b1730")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = center + Vector3(-side * 1.8, 2.5, 0.0)
	fr.add_child(sign)
	var light := OmniLight3D.new()
	light.name = "ShopLight"
	light.light_color = Color("ffcf70")
	light.light_energy = 1.5
	light.omni_range = 12.0
	light.position = center + Vector3(0.0, 2.8, 0.0)
	fr.add_child(light)
	_lights.append(light)
	_shop = {"floor": floor_i, "center": center, "side": side, "size": Vector2(w, depth)}
	_shop_floor = floor_i
	_shop_pos = center - Vector3(side * 1.6, 0.0, 0.0)


func _build_boss_room() -> void:
	var floor_i := 2
	var fy := floor_y(floor_i)
	var w := _rng.randf_range(38.0, 42.0)
	var depth := _rng.randf_range(30.0, 34.0)
	var cx := _rng.randf_range(-4.0, 4.0)
	var cz := -144.0 + _rng.randf_range(-3.0, 3.0)
	var fr := _floor_roots[floor_i]
	var wall_color: Color = WALL_PALETTE[_rng.randi() % WALL_PALETTE.size()]
	var door_z := cz + depth * 0.5
	_build_room_walls(fr, cx, fy, cz, w, depth, wall_color, "z", door_z, 5.0)
	_boss_door = MallCellDoor.new()
	_boss_door.setup("THE MALL SANTA  •  CLEAR ALL SHOPS", false)
	_boss_door.position = Vector3(cx, fy, door_z)
	fr.add_child(_boss_door)
	_boss_center = Vector3(cx, fy, cz)
	_boss = {"floor": floor_i, "center": _boss_center, "size": Vector2(w, depth), "door": _boss_door}
	var label := Label3D.new()
	label.name = "BossRoomSign"
	label.text = "SANTA'S GROTTO"
	label.font_size = 70
	label.pixel_size = 0.01
	label.outline_size = 18
	label.modulate = Color("ffd166")
	label.outline_modulate = Color("5a0d12")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = _boss_center + Vector3(0.0, 4.8, 0.0)
	fr.add_child(label)
	# Candy pillars and gift cover around the boss stage.
	for side: float in [-1.0, 1.0]:
		_add_wall(fr, Vector3(0.4, 4.4, 0.4), _boss_center + Vector3(side * 9.0, 2.2, 2.0), Color("c1121f"))
		var cover := Cover.new()
		cover.kind = Cover.Kind.GIFT if side < 0.0 else Cover.Kind.SNOWBANK
		cover.position = _boss_center + Vector3(side * 7.5, 0.0, -4.0)
		fr.add_child(cover)
	var gift := Cover.new()
	gift.kind = Cover.Kind.GIFT
	gift.position = _boss_center + Vector3(0.0, 0.0, -6.5)
	fr.add_child(gift)


func _build_room_walls(fr: Node3D, cx: float, fy: float, cz: float, w: float, depth: float, wall_color: Color, entry_axis: String, entry_coord: float, gap: float) -> void:
	var wh := 4.4
	var t := 0.45
	var h := wh * 0.5
	if entry_axis == "x":
		# Entry door on the atrium-facing X wall; split around the gap along Z.
		var seg := (depth - gap) * 0.5
		_add_wall(fr, Vector3(t, wh, seg), Vector3(entry_coord, fy + h, cz - gap * 0.5 - seg * 0.5), wall_color)
		_add_wall(fr, Vector3(t, wh, seg), Vector3(entry_coord, fy + h, cz + gap * 0.5 + seg * 0.5), wall_color)
		var far_x := cx + (entry_coord - cx) * -1.0
		_add_wall(fr, Vector3(t, wh, depth), Vector3(far_x, fy + h, cz), wall_color)
		_add_wall(fr, Vector3(w, wh, t), Vector3(cx, fy + h, cz - depth * 0.5), wall_color)
		_add_wall(fr, Vector3(w, wh, t), Vector3(cx, fy + h, cz + depth * 0.5), wall_color)
	else:
		var seg_z := (w - gap) * 0.5
		_add_wall(fr, Vector3(seg_z, wh, t), Vector3(cx - gap * 0.5 - seg_z * 0.5, fy + h, entry_coord), wall_color)
		_add_wall(fr, Vector3(seg_z, wh, t), Vector3(cx + gap * 0.5 + seg_z * 0.5, fy + h, entry_coord), wall_color)
		var far_z := cz + (entry_coord - cz) * -1.0
		_add_wall(fr, Vector3(w, wh, t), Vector3(cx, fy + h, far_z), wall_color)
		_add_wall(fr, Vector3(t, wh, depth), Vector3(cx - w * 0.5, fy + h, cz), wall_color)
		_add_wall(fr, Vector3(t, wh, depth), Vector3(cx + w * 0.5, fy + h, cz), wall_color)
	# Interior shelf/window trim and shop sign on the far wall (visual only).
	var accent: Color = WALL_PALETTE[(_rng.randi() + int(absf(cx))) % WALL_PALETTE.size()]
	GameVisuals.box(fr, Vector3(w - 2.0, 0.16, 0.16), Vector3(cx, fy + 3.8, cz - depth * 0.5 + 0.2), accent)


func _add_wall(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mi.mesh = box
	body.add_child(mi)
	parent.add_child(body)
	return body


func _build_connectors() -> void:
	# Stairs floor 0 -> 1 (west lane of the atrium).
	_ramps.append({"kind": "stair", "x0": -4.8, "x1": -1.4, "z_front": STAIR_Z_FRONT, "z_back": STAIR_Z_BACK, "y_front": 0.0, "y_back": 6.0})
	_connectors.append({"kind": "stair", "floor_from": 0, "floor_to": 1, "pos": Vector3(-3.1, 0.0, STAIR_Z_FRONT)})
	# Escalator floor 1 -> 2 (east lane of the atrium).
	_ramps.append({"kind": "escalator", "x0": 1.4, "x1": 4.8, "z_front": ESCALATOR_Z_FRONT, "z_back": ESCALATOR_Z_BACK, "y_front": 6.0, "y_back": 12.0})
	_connectors.append({"kind": "escalator", "floor_from": 1, "floor_to": 2, "pos": Vector3(3.1, 6.0, ESCALATOR_Z_FRONT)})
	# Elevator floor 0/1/2.
	_connectors.append({"kind": "elevator", "floor_from": 0, "floor_to": 2, "pos": Vector3(0.0, 0.0, ELEVATOR_Z)})
	_build_ramp_visual(_ramps[0], Color("b9c6d6"), 14)
	_build_ramp_visual(_ramps[1], Color("9fd8ff"), 12)
	_build_elevator_visual()


func _build_ramp_visual(ramp: Dictionary, color: Color, steps: int) -> void:
	var x0 := float(ramp["x0"])
	var x1 := float(ramp["x1"])
	var zf := float(ramp["z_front"])
	var zb := float(ramp["z_back"])
	var yf := float(ramp["y_front"])
	var yb := float(ramp["y_back"])
	var width := x1 - x0
	var cx := (x0 + x1) * 0.5
	var depth_step := absf(zb - zf) / float(steps)
	var root := Node3D.new()
	root.name = "Mall%s" % ("Stairs" if str(ramp["kind"]) == "stair" else "Escalator")
	_connector_root.add_child(root)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var z := lerpf(zf, zb, t)
		var h := lerpf(yf, yb, t)
		var step := GameVisuals.box(root, Vector3(width, 0.14, depth_step + 0.03), Vector3(cx, h - 0.02, z), color.darkened(float(i % 2) * 0.08))
		step.name = "Step%d" % i
	# Side rails.
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var t2 := (float(i) + 0.5) / 3.0
			var z2 := lerpf(zf, zb, t2)
			var h2 := lerpf(yf, yb, t2)
			var post := GameVisuals.box(root, Vector3(0.1, 0.95, 0.1), Vector3(cx + side * (width * 0.5 + 0.05), h2 + 0.45, z2), Color("475569"))
			post.name = "RailPost"
	# Direction sign at the bottom.
	var sign := Label3D.new()
	sign.text = "UP TO FLOOR 2" if str(ramp["kind"]) == "stair" else "UP TO FLOOR 3"
	sign.font_size = 40
	sign.pixel_size = 0.007
	sign.outline_size = 10
	sign.modulate = Color("fff7ed")
	sign.outline_modulate = Color("0b1730")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(cx, yf + 2.3, zf + 0.8)
	root.add_child(sign)


func _build_elevator_visual() -> void:
	# Shaft frame shared by all floors.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var post := GameVisuals.box(_connector_root, Vector3(0.22, 16.0, 0.22), Vector3(sx * 1.9, 8.0, ELEVATOR_Z + sz * 1.9), Color("475569"))
			post.name = "ElevatorShaftPost"
	var top := GameVisuals.box(_connector_root, Vector3(4.2, 0.24, 4.2), Vector3(0.0, 16.0, ELEVATOR_Z), Color("334155"))
	top.name = "ElevatorShaftTop"
	_elevator_light = OmniLight3D.new()
	_elevator_light.name = "ElevatorLight"
	_elevator_light.light_color = Color("ffd166")
	_elevator_light.light_energy = 1.4
	_elevator_light.omni_range = 8.0
	_elevator_light.position = Vector3(0.0, 2.4, ELEVATOR_Z)
	_connector_root.add_child(_elevator_light)
	_elevator_plat = Node3D.new()
	_elevator_plat.name = "ElevatorPlatform"
	_elevator_plat.position = Vector3(0.0, _elevator_y, ELEVATOR_Z)
	_connector_root.add_child(_elevator_plat)
	GameVisuals.box(_elevator_plat, Vector3(3.5, 0.18, 3.5), Vector3(0.0, -0.09, 0.0), Color("64748b")).name = "ElevatorFloor"
	GameVisuals.box(_elevator_plat, Vector3(3.0, 0.05, 0.24), Vector3(0.0, 0.0, 1.55), Color("ffd166")).name = "ElevatorStripe"
	GameVisuals.box(_elevator_plat, Vector3(0.24, 0.05, 3.0), Vector3(-1.55, 0.0, 0.0), Color("ffd166")).name = "ElevatorStripe"
	var label := Label3D.new()
	label.name = "ElevatorLabel"
	label.text = "ELEVATOR  •  STEP ON TO RIDE"
	label.font_size = 40
	label.pixel_size = 0.007
	label.outline_size = 10
	label.modulate = Color("ffd166")
	label.outline_modulate = Color("0b1730")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 4.6, ELEVATOR_Z)
	_connector_root.add_child(label)


func elevator_position() -> Vector3:
	return Vector3(0.0, _elevator_y, ELEVATOR_Z)


func elevator_y() -> float:
	return _elevator_y


func _elevator_start_next() -> void:
	if _elevator_moving:
		return
	_elevator_index = (_elevator_index + 1) % FLOOR_COUNT
	_elevator_target = floor_y(_elevator_index)
	_elevator_moving = true


func _process(delta: float) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	if _elevator_moving:
		_elevator_y = move_toward(_elevator_y, _elevator_target, 2.4 * delta)
		if _elevator_plat != null:
			_elevator_plat.position.y = _elevator_y
		if _elevator_light != null:
			_elevator_light.position.y = _elevator_y + 2.4
		if absf(_elevator_y - _elevator_target) < 0.02:
			_elevator_y = _elevator_target
			_elevator_moving = false
			_elevator_wait = 1.3
		return
	_elevator_wait = maxf(0.0, _elevator_wait - delta)
	if _elevator_wait > 0.0:
		return
	for node: Node in get_tree().get_nodes_in_group("player"):
		var n3 := node as Node3D
		if n3 == null or not is_instance_valid(n3):
			continue
		var p := n3.global_position
		if absf(p.x) > 1.9 or absf(p.z - ELEVATOR_Z) > 1.9:
			continue
		var on_floor := -1
		for fi in FLOOR_COUNT:
			if absf(p.y - floor_y(fi)) <= 1.2:
				on_floor = fi
				break
		if on_floor < 0:
			continue
		if on_floor == _elevator_index:
			# Riding: step on the stopped car and it moves on to the next floor.
			_elevator_start_next()
			break
		# Waiting at another floor's shaft opening: call the car down/up.
		_elevator_index = on_floor
		_elevator_target = floor_y(on_floor)
		_elevator_moving = true
		break


func _build_decor() -> void:
	var names := DECO_NAMES.duplicate()
	_shuffle(names)
	var labels_used := 0
	for f in FLOOR_COUNT:
		var fr := _floor_roots[f]
		var fy := floor_y(f)
		for side: float in [-1.0, 1.0]:
			for z: float in [-59.0, -102.0, -137.0, -158.0]:
				if f == 2 and absf(z - _boss_center.z) < 24.0:
					continue
				var color: Color = WALL_PALETTE[_rng.randi() % WALL_PALETTE.size()]
				var panel := GameVisuals.box(fr, Vector3(0.35, 3.4, 8.5), Vector3(side * 7.6, fy + 1.7, z), color.darkened(0.18))
				panel.name = "MallStorefront"
				var sign := Label3D.new()
				sign.name = "MallStoreSign"
				sign.text = str(names[labels_used % names.size()])
				sign.font_size = 44
				sign.pixel_size = 0.0075
				sign.outline_size = 10
				sign.modulate = Color("ffd166") if labels_used % 2 == 0 else Color("9fd8ff")
				sign.outline_modulate = Color("0b1730")
				sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				sign.position = Vector3(side * 7.35, fy + 2.9, z)
				fr.add_child(sign)
				labels_used += 1
				var snow_pile := GameVisuals.box(fr, Vector3(2.2, 0.45, 3.2), Vector3(side * 12.0, fy + 0.22, z + 4.6), Color("f6fbff"))
				snow_pile.name = "MallSnowPile"
		# Hanging floor sign in the atrium.
		var floor_sign := Label3D.new()
		floor_sign.name = "MallFloorSign%d" % f
		floor_sign.text = "FLOOR %d  •  %s" % [f + 1, ["LOBBY SHOPS", "UPGRADE SHOP & SHOPS", "SANTA'S GROTTO"][f]]
		floor_sign.font_size = 48
		floor_sign.pixel_size = 0.0075
		floor_sign.outline_size = 12
		floor_sign.modulate = Color("fff7ed")
		floor_sign.outline_modulate = Color("5a0d12")
		floor_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		floor_sign.position = Vector3(0.0, fy + 4.0, -49.5)
		fr.add_child(floor_sign)


func _build_physics_props() -> void:
	for f in FLOOR_COUNT:
		var fr := _floor_roots[f]
		var fy := floor_y(f)
		# Atrium props on every floor, plus the upgrade shop cell.
		var spots: Array[Vector3] = [
			Vector3(-5.2, fy + 0.03, -78.0), Vector3(5.2, fy + 0.03, -112.0),
			Vector3(-5.2, fy + 0.03, -150.0), Vector3(5.2, fy + 0.03, -50.0),
		]
		for i in spots.size():
			var prop := PhysicsProp.new()
			prop.setup(PhysicsProp.Kind.TRASHCAN if (i + f) % 2 == 0 else PhysicsProp.Kind.BOX)
			prop.position = spots[i]
			fr.add_child(prop)
	var shop_fr := _floor_roots[_shop_floor]
	var shop_center: Vector3 = _shop.get("center", Vector3.ZERO)
	for i in 2:
		var prop2 := PhysicsProp.new()
		prop2.setup(PhysicsProp.Kind.TRASHCAN if i == 0 else PhysicsProp.Kind.BOX)
		prop2.position = shop_center + Vector3((-1.0 if i == 0 else 1.0) * 4.2, 0.03, -3.0)
		shop_fr.add_child(prop2)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _compute_signature() -> void:
	var parts: Array[String] = []
	for c: Dictionary in _cells:
		var cc: Vector3 = c["center"] as Vector3
		var sz: Vector2 = c["size"] as Vector2
		parts.append("%s:%d:%.1f:%.1f:%.1f:%.1f:%d" % [str(c["name"]), int(c["floor"]), cc.x, cc.z, sz.x, sz.y, int(float(c["side"]))])
	parts.append("shop:%.1f:%.1f" % [_shop_pos.x, _shop_pos.z])
	parts.append("boss:%.1f:%.1f" % [_boss_center.x, _boss_center.z])
	_signature = "|".join(parts)


func layout_signature() -> String:
	return _signature


# -- Public queries -----------------------------------------------------------

func floor_count() -> int:
	return FLOOR_COUNT


func combat_cell_count() -> int:
	return COMBAT_CELL_COUNT


func cells() -> Array[Dictionary]:
	return _cells.duplicate(true)


func cell_center(index: int) -> Vector3:
	if index < 0 or index >= _cells.size():
		return entry_pos()
	return _cells[index]["center"] as Vector3


func cell_name(index: int) -> String:
	if index < 0 or index >= _cells.size():
		return "SNOWBALL MALL"
	return str(_cells[index]["name"])


func cell_floor(index: int) -> int:
	if index < 0 or index >= _cells.size():
		return 0
	return int(_cells[index]["floor"])


func cell_wave_slots(index: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if index < 0 or index >= _cells.size():
		return out
	for p: Variant in _cells[index]["slots"] as Array:
		out.append(p as Vector3)
	return out


func cell_door(index: int) -> MallCellDoor:
	if index < 0 or index >= _cell_doors.size():
		return null
	return _cell_doors[index]


func shop_door() -> MallCellDoor:
	return _shop_door


func boss_door() -> MallCellDoor:
	return _boss_door


func shop_position() -> Vector3:
	return _shop_pos


func shop_floor() -> int:
	return _shop_floor


func shop_available() -> bool:
	return _shop_door != null and _shop_door.is_unlocked()


func is_near_shop(pos: Vector3) -> bool:
	if not shop_available():
		return false
	var dy := absf(pos.y - floor_y(_shop_floor))
	if dy > 2.4:
		return false
	return Vector2(pos.x - _shop_pos.x, pos.z - _shop_pos.z).length() <= 4.6


func boss_center() -> Vector3:
	return _boss_center


func shop_center() -> Vector3:
	return _shop.get("center", Vector3.ZERO) as Vector3


func connectors() -> Array[Dictionary]:
	return _connectors.duplicate(true)


func has_vertical_connection(kind: String) -> bool:
	for c: Dictionary in _connectors:
		if str(c["kind"]) == kind:
			return true
	return false


func cleared_count() -> int:
	var count := 0
	for done: bool in _cleared:
		if done:
			count += 1
	return count


func all_cells_cleared() -> bool:
	return cleared_count() >= COMBAT_CELL_COUNT


func cell_is_cleared(index: int) -> bool:
	return index >= 0 and index < _cleared.size() and _cleared[index]


## Host: a shop cell's wave was cleared. Open the next cell's sliding door (and
## the upgrade shop after cell 0, or the boss room after the final cell).
func on_cell_cleared(index: int) -> void:
	if index < 0 or index >= COMBAT_CELL_COUNT:
		return
	if _cleared[index]:
		return
	_cleared[index] = true
	if index + 1 < COMBAT_CELL_COUNT:
		var next_door := cell_door(index + 1)
		if next_door != null:
			next_door.unlock(true)
	if index == 0 and _shop_door != null:
		_shop_door.unlock(true)
	if index == COMBAT_CELL_COUNT - 1 and _boss_door != null:
		_boss_door.unlock(true)


## Client: mirror the host's cleared cell count and unlock the same doors.
func apply_progress(count: int) -> void:
	for i in clampi(count, 0, COMBAT_CELL_COUNT):
		if _cleared[i]:
			continue
		_cleared[i] = true
		if i + 1 < COMBAT_CELL_COUNT and cell_door(i + 1) != null:
			cell_door(i + 1).unlock(false)
		if i == 0 and _shop_door != null:
			_shop_door.unlock(false)
		if i == COMBAT_CELL_COUNT - 1 and _boss_door != null:
			_boss_door.unlock(false)


## Walkable height for the player's surface provider. Returns the ramp height
## when on stairs/escalator within step tolerance, the elevator platform while
## standing on it, or the highest floor slab at or just below the feet.
func surface_height_at(pos: Vector3, feet_y: float) -> float:
	if not is_inside_mall(pos):
		return 0.0
	for ramp: Dictionary in _ramps:
		if pos.x < float(ramp["x0"]) - 0.15 or pos.x > float(ramp["x1"]) + 0.15:
			continue
		var zf := float(ramp["z_front"])
		var zb := float(ramp["z_back"])
		var zmin := minf(zf, zb)
		var zmax := maxf(zf, zb)
		if pos.z < zmin - 0.05 or pos.z > zmax + 0.05:
			continue
		var t := clampf((pos.z - zf) / (zb - zf), 0.0, 1.0)
		var h := lerpf(float(ramp["y_front"]), float(ramp["y_back"]), t)
		if absf(h - feet_y) <= 1.5:
			return h
	if absf(pos.x) <= 1.9 and absf(pos.z - ELEVATOR_Z) <= 1.9:
		if absf(_elevator_y - feet_y) <= 1.6:
			return _elevator_y
	var best := 0.0
	for f in FLOOR_COUNT:
		var fy := floor_y(f)
		if fy <= feet_y + 0.9 and fy >= best:
			best = fy
	return best


func update_view(viewer_positions: Array[Vector3]) -> void:
	var visible_floors: Dictionary = {}
	var any_inside := false
	for p: Vector3 in viewer_positions:
		if is_inside_mall(p):
			any_inside = true
			var f := clampi(int(round(p.y / FLOOR_HEIGHT)), 0, FLOOR_COUNT - 1)
			visible_floors[f] = true
	if _roof != null and is_instance_valid(_roof):
		_roof.visible = not any_inside
		var snow := _roof.get_parent().get_node_or_null("MallRoofSnow") as Node3D
		if snow != null:
			snow.visible = not any_inside
	if _floor_roots.is_empty():
		return
	for f in _floor_roots.size():
		_floor_roots[f].visible = any_inside and visible_floors.has(f)
	if _connector_root != null and is_instance_valid(_connector_root):
		_connector_root.visible = any_inside
