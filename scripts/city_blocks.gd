class_name CityBlocks
extends Node3D
## Populates the empty 3 x 3 block slots between the generated neighborhoods
## with a modular city building set (models/props/city_*.glb built by
## tools/blender_build_city_kit.py).
##
## Every block gets a seeded style: a rowhouse terrace, a storefront row,
## apartment blocks around a courtyard, a townhouse row with yards, or a small
## snowy park with a frozen pond. Buildings are assembled from 4 m wall
## modules and 3 m floors so the whole kit snaps together: city_wall,
## city_wall_plain, city_shopfront, city_door, city_balcony, city_roof_flat,
## city_roof_gable and city_chimney. Each building gets one static box
## collider and one blocker rectangle (returned to Neighborhood so covers,
## trees and props stay out of the buildings).
##
## CityWall / CityTrim / CityAwning / CitySign surfaces are recoloured per
## building; CityGlass windows glow warm at night on lit buildings when
## set_night(true) is called.

const CELL := 16.0
const GRID_SIZE := 29
const GRID_CENTER := 14.0
const BLOCK_HALF := 24.0
const MODULE := 4.0
const FLOOR_H := 3.0
const SETBACK := 3.0
## Grid cell indices of the 3 x 3 block slot centres (2 + k * 4): the slot
## spans cells 1..3, 5..7, ... 25..27 with the street lines on 0, 4, ... 28.
const SLOT_INDICES: Array[int] = [2, 6, 10, 14, 18, 22, 26]

const STYLE_ROW := "row"
const STYLE_SHOPS := "shops"
const STYLE_APARTMENTS := "apartments"
const STYLE_TOWNHOUSES := "townhouses"
const STYLE_PARK := "park"

const WALL_COLORS: Array[Color] = [
	Color("e9dccd"), Color("d9c7b6"), Color("e7cfc0"), Color("cfd8df"),
	Color("f0e2c6"), Color("d7c0b2"), Color("c9d6cf"), Color("e6c9c2"),
	Color("b9c7d6"), Color("f3d9c8"),
]
const TRIM_COLORS: Array[Color] = [
	Color("fff7ed"), Color("f1e9dc"), Color("e2d7c3"), Color("ffeff0"), Color("e8eef5"),
]
const AWNING_COLORS: Array[Color] = [
	Color("c1121f"), Color("1d6f8a"), Color("2a7d52"), Color("7a3ea8"),
	Color("c26a00"), Color("2b4c8c"), Color("b03a5b"),
]
const YARD_PROPS: Array[String] = [
	"street_bench", "street_snowman", "street_planter", "street_bin",
	"street_pine_b", "street_fence", "street_sled", "street_hydrant", "street_mailbox",
]

var _seed := 0
var _rng := RandomNumberGenerator.new()
var _buildings: Array[Dictionary] = []
var _blocks: Array[Dictionary] = []
var _blockers: Array[Rect2] = []
var _glass_day: StandardMaterial3D
var _glass_night: StandardMaterial3D
var _sign_mat: StandardMaterial3D
var _night := false


## Build the city blocks for `block_seed`. `occupied_centers` are the world
## centers of the district / mall-lot rooms; any block slot that holds one is
## skipped (the rooms keep their own buildings and walls).
func build(block_seed: int, occupied_centers: Array[Vector3]) -> void:
	clear()
	_seed = block_seed
	_rng.seed = int(block_seed) ^ 0x43495459
	_glass_day = GameVisuals.mat(Color("25344d"), 0.16, 0.0)
	_glass_night = GameVisuals.mat(Color("ffd98a"), 0.35, 1.7)
	_sign_mat = GameVisuals.mat(Color("ffd166"), 0.35, 1.3)
	for row: int in SLOT_INDICES:
		for col: int in SLOT_INDICES:
			var center := Vector3((float(col) - GRID_CENTER) * CELL, 0.0, (float(row) - GRID_CENTER) * CELL)
			var taken := false
			for occ: Vector3 in occupied_centers:
				if Vector2(occ.x - center.x, occ.z - center.z).length() < 12.0:
					taken = true
					break
			if taken:
				continue
			_build_block(center)


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_buildings.clear()
	_blocks.clear()
	_blockers.clear()
	_night = false


## Blocker rectangles (world XZ) of every building and park tree.
func blockers() -> Array[Rect2]:
	return _blockers.duplicate()


func building_count() -> int:
	return _buildings.size()


func block_count() -> int:
	return _blocks.size()


func block_styles() -> Array[String]:
	var out: Array[String] = []
	for b: Dictionary in _blocks:
		out.append(str(b.get("style", "")))
	return out


func blocks() -> Array[Dictionary]:
	return _blocks.duplicate(true)


func buildings() -> Array[Dictionary]:
	return _buildings.duplicate(true)


func park_count() -> int:
	var n := 0
	for b: Dictionary in _blocks:
		if str(b.get("style", "")) == STYLE_PARK:
			n += 1
	return n


## Deterministic fingerprint of the built city (styles and building footprints)
## folded into Neighborhood.layout_signature().
func signature() -> String:
	var parts: Array[String] = []
	for b: Dictionary in _blocks:
		var c: Vector3 = b.get("center", Vector3.ZERO) as Vector3
		parts.append("%s@%.0f,%.0f" % [str(b.get("style", "")), c.x, c.z])
	for e: Dictionary in _buildings:
		var p: Vector3 = e.get("pos", Vector3.ZERO) as Vector3
		parts.append("%s:%.0f:%.0f:%.2f:%d:%.0f:%.0f:%d" % [
			str(e.get("style", "")), p.x, p.z, float(e.get("yaw", 0.0)),
			int(e.get("floors", 1)), float(e.get("width", 0.0)), float(e.get("depth", 0.0)),
			1 if bool(e.get("lit", false)) else 0,
		])
	return "|".join(parts)


## Switch the lit buildings' windows between day glass and warm night glow.
func set_night(night: bool) -> void:
	_night = night
	var mat: StandardMaterial3D = _glass_night if night else _glass_day
	for e: Dictionary in _buildings:
		if not bool(e.get("lit", false)):
			continue
		var id := int(e.get("root", 0))
		if not is_instance_id_valid(id):
			continue
		var root: Variant = instance_from_id(id)
		if root is Node and is_instance_valid(root):
			StreetPropLibrary.override_surface(root as Node, "CityGlass", mat)


# -- Block styles ----------------------------------------------------------------

func _build_block(center: Vector3) -> void:
	var roll := _rng.randf()
	var style := STYLE_PARK
	if roll < 0.30:
		style = STYLE_ROW
	elif roll < 0.52:
		style = STYLE_SHOPS
	elif roll < 0.72:
		style = STYLE_APARTMENTS
	elif roll < 0.86:
		style = STYLE_TOWNHOUSES
	_blocks.append({"center": center, "style": style})
	match style:
		STYLE_ROW:
			_build_row(center)
		STYLE_SHOPS:
			_build_shops(center)
		STYLE_APARTMENTS:
			_build_apartments(center)
		STYLE_TOWNHOUSES:
			_build_townhouses(center)
		_:
			_build_park(center)


## World position and facing yaw of a building that fronts the street on
## `edge` (0 = +Z, 1 = -Z, 2 = +X, 3 = -X) of the block at `c`. `along` is the
## offset along that edge; the front wall sits SETBACK metres inside the edge.
func _edge_spot(c: Vector3, edge: int, along: float, depth: float) -> Dictionary:
	var front := BLOCK_HALF - SETBACK
	match posmod(edge, 4):
		0:
			return {"pos": c + Vector3(along, 0.0, front - depth * 0.5), "yaw": PI}
		1:
			return {"pos": c + Vector3(along, 0.0, -front + depth * 0.5), "yaw": 0.0}
		2:
			return {"pos": c + Vector3(front - depth * 0.5, 0.0, along), "yaw": -PI * 0.5}
		_:
			return {"pos": c + Vector3(-front + depth * 0.5, 0.0, along), "yaw": PI * 0.5}


func _build_row(c: Vector3) -> void:
	# Two 12 m rowhouses on each of the four street edges (8 per block),
	# facing out around a shared snowy courtyard. The 12.5 m corner gap keeps
	# adjacent-edge buildings from overlapping.
	for edge in 4:
		for along: float in [-6.5, 6.5]:
			var spot := _edge_spot(c, edge, along, 8.0)
			var floors := 2 if _rng.randf() < 0.78 else 1
			_add_building(spot["pos"] as Vector3, float(spot["yaw"]), 12.0, 8.0, floors, {"gable": true, "style": STYLE_ROW})
	_yard_props(c, 4)


func _build_townhouses(c: Vector3) -> void:
	# Attached row of three narrow 8 m townhouses on each street edge (12 per
	# block) with small front yards and a shared courtyard.
	var spots: Array[float] = [-8.0, 0.0, 8.0]
	for edge in 4:
		for along: float in spots:
			var spot := _edge_spot(c, edge, along, 8.0)
			var floors := 2 if _rng.randf() < 0.62 else 1
			_add_building(spot["pos"] as Vector3, float(spot["yaw"]), 8.0, 8.0, floors, {"gable": true, "style": STYLE_TOWNHOUSES})
	_yard_props(c, 4)


func _build_shops(c: Vector3) -> void:
	# Storefront row on all four street edges (shops on the ground floor,
	# apartments above), 8 shops per block around the courtyard.
	for edge in 4:
		for along: float in [-6.5, 6.5]:
			var spot := _edge_spot(c, edge, along, 8.0)
			var floors := 2 if _rng.randf() < 0.8 else 3
			_add_building(spot["pos"] as Vector3, float(spot["yaw"]), 12.0, 8.0, floors, {"shop": true, "style": STYLE_SHOPS})
	_yard_props(c, 4)


func _build_apartments(c: Vector3) -> void:
	# One 3-4 storey apartment block on each street edge (4 per block) around
	# a central courtyard.
	for edge in 4:
		var spot := _edge_spot(c, edge, 0.0, 12.0)
		var floors := 3 + (1 if _rng.randf() < 0.45 else 0)
		_add_building(spot["pos"] as Vector3, float(spot["yaw"]), 16.0, 12.0, floors, {"style": STYLE_APARTMENTS})
	_yard_props(c, 4)


func _build_park(c: Vector3) -> void:
	# A small snowy neighborhood park: frozen pond, pines, benches and a snowman.
	var root := Node3D.new()
	root.name = "CityPark"
	root.position = c
	add_child(root)
	StreetPropLibrary.spawn(root, "town_frozen_pond", Vector3.ZERO, _rng.randf_range(0.0, PI))
	var pine_ring := 5 + _rng.randi() % 3
	for i in pine_ring:
		var ang := TAU * float(i) / float(pine_ring) + _rng.randf_range(-0.22, 0.22)
		var rad := _rng.randf_range(11.0, 18.0)
		var p := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		var id := "street_pine_a" if _rng.randf() < 0.5 else "street_pine_b"
		StreetPropLibrary.spawn(root, id, p, _rng.randf_range(0.0, TAU), _rng.randf_range(0.95, 1.25))
		_add_tree_collider(c + p, 0.45, 2.2)
		_blockers.append(Rect2(c.x + p.x - 1.1, c.z + p.z - 1.1, 2.2, 2.2))
	for i in 3:
		var ang2 := TAU * float(i) / 3.0 + 0.6
		var p2 := Vector3(cos(ang2) * 8.5, 0.0, sin(ang2) * 8.5)
		StreetPropLibrary.spawn(root, "street_bench", p2, atan2(p2.x, p2.z), 1.0)
		_blockers.append(Rect2(c.x + p2.x - 1.1, c.z + p2.z - 0.7, 2.2, 1.4))
	var snowman := Vector3(_rng.randf_range(-7.0, 7.0), 0.0, _rng.randf_range(7.0, 12.0))
	if StreetPropLibrary.spawn(root, "street_snowman", snowman, _rng.randf_range(0.0, TAU)) != null:
		_blockers.append(Rect2(c.x + snowman.x - 1.0, c.z + snowman.z - 0.9, 2.0, 1.8))


func _yard_props(c: Vector3, count: int) -> void:
	var placed := 0
	var tries := 0
	while placed < count and tries < 28:
		tries += 1
		var world := c + Vector3(_rng.randf_range(-18.0, 18.0), 0.0, _rng.randf_range(-18.0, 18.0))
		if not _spot_free(world, 2.0):
			continue
		var id: String = YARD_PROPS[_rng.randi() % YARD_PROPS.size()]
		if StreetPropLibrary.spawn(self, id, world, _rng.randf_range(0.0, TAU)) == null:
			continue
		if id.begins_with("street_pine"):
			_add_tree_collider(world, 0.4, 2.0)
			_blockers.append(Rect2(world.x - 1.0, world.z - 1.0, 2.0, 2.0))
		elif id == "street_bench":
			_blockers.append(Rect2(world.x - 1.0, world.z - 0.7, 2.0, 1.4))
		placed += 1


func _spot_free(world: Vector3, radius: float) -> bool:
	var pt := Vector2(world.x, world.z)
	for r: Rect2 in _blockers:
		if r.grow(radius).has_point(pt):
			return false
	return true


func _add_tree_collider(world: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.name = "ParkTreeBody"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = world + Vector3(0.0, height * 0.5, 0.0)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


# -- Modular building assembly -----------------------------------------------------

func _add_building(center: Vector3, yaw: float, width: float, depth: float, floors: int, opts: Dictionary) -> void:
	var shop := bool(opts.get("shop", false))
	var gable := bool(opts.get("gable", false)) and is_equal_approx(depth, 8.0)
	var lit := _rng.randf() < 0.72
	var wall_mat := GameVisuals.mat(WALL_COLORS[_rng.randi() % WALL_COLORS.size()], 0.88)
	var trim_mat := GameVisuals.mat(TRIM_COLORS[_rng.randi() % TRIM_COLORS.size()], 0.82)
	var awning_mat := GameVisuals.mat(AWNING_COLORS[_rng.randi() % AWNING_COLORS.size()], 0.65)
	var root := Node3D.new()
	root.name = "CityBuilding_%d" % _buildings.size()
	root.position = center
	root.rotation.y = yaw
	add_child(root)
	var cols := maxi(1, int(round(width / MODULE)))
	var rows := maxi(1, int(round(depth / MODULE)))
	var door_col := _rng.randi() % cols
	var front_z := -depth * 0.5
	for f in floors:
		var fy := float(f) * FLOOR_H
		for i in cols:
			var px := -width * 0.5 + MODULE * 0.5 + float(i) * MODULE
			var id := "city_wall"
			if f == 0:
				if shop:
					id = "city_door" if i == door_col else "city_shopfront"
				else:
					id = "city_door" if i == door_col else "city_wall"
			_spawn_piece(root, id, Vector3(px, fy, front_z), 0.0)
			_spawn_piece(root, "city_wall_plain", Vector3(px, fy, depth * 0.5), PI)
			# Upper-floor balconies on a different column than the front door.
			if f > 0 and cols >= 2 and i == (door_col + 1) % cols and _rng.randf() < 0.5:
				_spawn_piece(root, "city_balcony", Vector3(px, fy, front_z), 0.0)
		for j in rows:
			var pz := -depth * 0.5 + MODULE * 0.5 + float(j) * MODULE
			_spawn_piece(root, "city_wall", Vector3(-width * 0.5, fy, pz), PI * 0.5)
			_spawn_piece(root, "city_wall", Vector3(width * 0.5, fy, pz), -PI * 0.5)
	var roof_y := float(floors) * FLOOR_H
	if gable:
		for i in cols:
			var px2 := -width * 0.5 + MODULE * 0.5 + float(i) * MODULE
			_spawn_piece(root, "city_roof_gable", Vector3(px2, roof_y, 0.0), 0.0)
		var cx := _rng.randf_range(-width * 0.5 + 1.5, width * 0.5 - 1.5)
		_spawn_piece(root, "city_chimney", Vector3(cx, roof_y + 1.25, 0.0), 0.0)
	else:
		_spawn_piece(root, "city_roof_flat", Vector3(0.0, roof_y, 0.0), 0.0, Vector3(width / MODULE, 1.0, depth / MODULE))
		var chimneys := 1 + (1 if _rng.randf() < 0.35 else 0)
		for k in chimneys:
			var cx2 := _rng.randf_range(-width * 0.5 + 1.4, width * 0.5 - 1.4)
			var cz2 := _rng.randf_range(-depth * 0.5 + 1.4, depth * 0.5 - 1.4)
			_spawn_piece(root, "city_chimney", Vector3(cx2, roof_y + 0.5, cz2), 0.0)
	# One solid box collider for the whole building.
	var height := float(floors) * FLOOR_H + (2.0 if gable else 0.6)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(0.0, height * 0.5, 0.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, depth + 0.3)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	# Recolour the modular surfaces for this building.
	StreetPropLibrary.override_surface(root, "CityWall", wall_mat)
	StreetPropLibrary.override_surface(root, "CityTrim", trim_mat)
	StreetPropLibrary.override_surface(root, "CityAwning", awning_mat)
	StreetPropLibrary.override_surface(root, "CitySign", _sign_mat)
	StreetPropLibrary.override_surface(root, "CityGlass", _glass_night if (_night and lit) else _glass_day)
	_buildings.append({
		"root": root.get_instance_id(),
		"lit": lit,
		"style": str(opts.get("style", "")),
		"pos": center,
		"yaw": yaw,
		"width": width,
		"depth": depth,
		"floors": floors,
	})
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var hx := width * 0.5 * c + depth * 0.5 * s + 0.7
	var hz := width * 0.5 * s + depth * 0.5 * c + 0.7
	_blockers.append(Rect2(center.x - hx, center.z - hz, hx * 2.0, hz * 2.0))


func _spawn_piece(parent: Node3D, id: String, pos: Vector3, yaw: float, scl: Vector3 = Vector3.ONE) -> Node3D:
	var packed := StreetPropLibrary.scene(id)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	inst.name = id
	inst.position = pos
	inst.rotation.y = yaw
	if scl != Vector3.ONE:
		inst.scale = scl
	parent.add_child(inst)
	return inst
