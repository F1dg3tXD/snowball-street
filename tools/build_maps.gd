extends Node
## Builds the built-in arena map scenes stored in res://maps:
##   res://maps/street.tscn    (Snowball Street)
##   res://maps/park.tscn      (Frozen Park)
##   res://maps/plaza.tscn     (Festival Plaza)
##   res://maps/tutorial.tscn  (Training Yard, solo Tutorial mode: one fixed
##                              snowbank cover, a clear throwing lane and 8 spawns)
## Run with:
##   godot --headless --path . res://tools/build_maps.tscn
##
## Each saved scene is a normal Godot scene: ground and boundary colliders, snow
## / road / scenery meshes, cover nodes (scripts/cover.gd) and the gameplay key
## points from res://ent (spawn points, team spawns, flags, hill). Mod authors
## can use these scenes as examples: place ent key points in any scene in the
## Godot editor and the game picks them up.

const OUT_DIR := "res://maps"
const WALL_POS := 21.0          # wall centre line; inner face at 20.4
const WALL_H := 2.4
const WALL_T := 1.2
const GROUND_EXTENT := 72.0
const COVER_MIN_DIST := 3.5
const SNOW_WHITE := Color("f6faff")
const SNOW_SHADE := Color("d9e8f8")

var _name_counters: Dictionary = {}


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failed := 0
	for map_id: String in GameMaps.ORDER:
		if not _build_map(map_id):
			failed += 1
	print("build_maps: built ", GameMaps.ORDER.size() - failed, " maps, failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _build_map(map_id: String) -> bool:
	_name_counters.clear()
	var theme := GameMaps.get_map(map_id)
	var root := Node3D.new()
	root.name = map_id.capitalize() + "Arena"
	_build_ground(root, theme)
	match map_id:
		"park":
			_build_park_floor(root, theme)
		"plaza":
			_build_plaza_floor(root, theme)
		"tutorial":
			_build_tutorial_floor(root, theme)
		_:
			_build_street_floor(root, theme)
	_build_boundary(root)
	match map_id:
		"park":
			_build_park_scenery(root)
		"plaza":
			_build_plaza_scenery(root)
		"tutorial":
			_build_tutorial_scenery(root)
		_:
			_build_street_scenery(root)
	_build_covers(root, map_id, theme)
	_build_entities(root, map_id)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT_DIR.path_join(map_id + ".tscn"))
	if err != OK:
		printerr("build_maps: failed to save ", map_id, " err=", err)
		root.free()
		return false
	print("build_maps: saved %s.tscn  covers=%d  children=%d" % [map_id, int(GameMaps.analyze_scene(OUT_DIR.path_join(map_id + ".tscn")).get("covers", 0)), root.find_children("*", "", true, false).size()])
	root.free()
	return true


# -- Ownership / naming helpers ----------------------------------------------

func _unique(base: String) -> String:
	var n := int(_name_counters.get(base, 0)) + 1
	_name_counters[base] = n
	return base if n == 1 else "%s%d" % [base, n]


func _own(root: Node, node: Node) -> Node:
	node.owner = root
	return node


## Give `root` ownership of a prop tree. A node that is the root of an
## instanced scene (a Blender GLB prop, `scene_file_path != ""`) gets owned so
## the scene is saved as an instance, but its subtree is left alone: the GLB's
## own children belong to the GLB scene, and owning them here saved duplicate
## child overrides into the map that clashed with the nested scene on load.
func _own_tree(root: Node, node: Node) -> void:
	node.owner = root
	if node.scene_file_path != "":
		return
	for child: Node in node.get_children():
		if child.owner != null and child.owner != root:
			# Already owned by an instanced sub-scene (never take it over).
			continue
		_own_tree(root, child)


func _box(root: Node, parent: Node, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, base_name: String = "Box") -> MeshInstance3D:
	var mi := GameVisuals.box(parent as Node3D, size, pos, color, rot_deg, _unique(base_name))
	mi.owner = root
	return mi


func _sphere(root: Node, parent: Node, radius: float, pos: Vector3, color: Color, scale: Vector3 = Vector3.ONE, base_name: String = "Snow") -> MeshInstance3D:
	var mi := GameVisuals.sphere(parent as Node3D, radius, pos, color, scale, _unique(base_name))
	mi.owner = root
	return mi


func _group(root: Node, node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	root.add_child(n)
	n.owner = root
	return n


# -- Ground, floor and walls ---------------------------------------------------

func _build_ground(root: Node3D, theme: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	body.owner = root
	var shape := BoxShape3D.new()
	shape.size = Vector3(GROUND_EXTENT, 1.0, GROUND_EXTENT)
	var cs := CollisionShape3D.new()
	cs.name = "GroundShape"
	cs.shape = shape
	cs.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	cs.owner = root

	var snow := MeshInstance3D.new()
	snow.name = "SnowGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_EXTENT, GROUND_EXTENT)
	plane.material = GameVisuals.mat(GameMaps.color_of(theme, "ground", Color("eef6ff")), 0.97)
	snow.mesh = plane
	snow.position = Vector3(0.0, -0.04, 0.0)
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(snow)
	snow.owner = root


func _build_street_floor(root: Node3D, theme: Dictionary) -> void:
	var floor_node := _group(root, "StreetFloor")
	var road := GameMaps.color_of(theme, "road", Color("b6c8dd"))
	var sidewalk := GameMaps.color_of(theme, "sidewalk", Color("e6edf5"))
	var curb := GameMaps.color_of(theme, "curb", Color("a3b4c8"))
	# Two roads crossing in the middle of the block.
	_box(root, floor_node, Vector3(43.2, 0.06, 5.6), Vector3(0.0, -0.03, 0.0), road, Vector3.ZERO, "RoadZ")
	_box(root, floor_node, Vector3(43.2, 0.075, 5.6), Vector3(0.0, -0.03, 0.0), road, Vector3.ZERO, "RoadX")
	for side: float in [-1.0, 1.0]:
		_box(root, floor_node, Vector3(42.6, 0.14, 2.1), Vector3(0.0, -0.06, side * 3.95), sidewalk, Vector3.ZERO, "Sidewalk")
		_box(root, floor_node, Vector3(2.1, 0.14, 42.6), Vector3(side * 3.95, -0.057, 0.0), sidewalk, Vector3.ZERO, "Sidewalk")
		_box(root, floor_node, Vector3(42.6, 0.16, 0.2), Vector3(0.0, -0.065, side * 2.92), curb, Vector3.ZERO, "Curb")
		_box(root, floor_node, Vector3(0.2, 0.17, 42.6), Vector3(side * 2.92, -0.062, 0.0), curb, Vector3.ZERO, "Curb")
	# Yellow lane dashes down both roads (skipped near the hill in the middle).
	for i in 10:
		var p := -19.5 + float(i) * 4.33
		if absf(p) > 3.4:
			_box(root, floor_node, Vector3(0.22, 0.02, 1.5), Vector3(0.0, 0.014, p), Color("ffd166"), Vector3.ZERO, "LaneDash")
			_box(root, floor_node, Vector3(1.5, 0.02, 0.22), Vector3(p, 0.016, 0.0), Color("ffd166"), Vector3.ZERO, "LaneDash")


func _build_park_floor(root: Node3D, theme: Dictionary) -> void:
	var floor_node := _group(root, "ParkFloor")
	var path_color := GameMaps.color_of(theme, "sidewalk", Color("dff1ee"))
	for side: float in [-1.0, 1.0]:
		_box(root, floor_node, Vector3(43.2, 0.05, 2.4), Vector3(0.0, -0.012, side * 13.6), path_color, Vector3.ZERO, "ParkPath")
		_box(root, floor_node, Vector3(2.4, 0.05, 43.2), Vector3(side * 13.6, -0.010, 0.0), path_color, Vector3.ZERO, "ParkPath")
	# Frozen pond in the middle (the hill zone sits on the ice).
	_sphere(root, floor_node, 1.0, Vector3(0.0, 0.005, 0.0), SNOW_WHITE, Vector3(9.4, 0.04, 7.6), "PondSnowRim")
	_sphere(root, floor_node, 1.0, Vector3(0.0, 0.012, 0.0), Color("a9dcf5"), Vector3(8.4, 0.04, 6.6), "FrozenPond")
	_sphere(root, floor_node, 1.0, Vector3(-1.6, 0.04, -1.2), Color("d8f1fd"), Vector3(1.9, 0.03, 0.6), "PondShine")


func _build_plaza_floor(root: Node3D, theme: Dictionary) -> void:
	var floor_node := _group(root, "PlazaFloor")
	var pavers := GameMaps.color_of(theme, "road", Color("d9b99b"))
	var accent := GameMaps.color_of(theme, "sidewalk", Color("f3e3d3"))
	var curb := GameMaps.color_of(theme, "curb", Color("b88f72"))
	_box(root, floor_node, Vector3(26.4, 0.05, 26.4), Vector3(0.0, -0.015, 0.0), pavers, Vector3.ZERO, "PaverSquare")
	for x: float in [-6.6, 0.0, 6.6]:
		for z: float in [-6.6, 0.0, 6.6]:
			if x == 0.0 and z == 0.0:
				continue
			if int(absf(x) + absf(z)) % 2 == 0:
				_box(root, floor_node, Vector3(5.6, 0.014, 5.6), Vector3(x, 0.014, z), accent, Vector3.ZERO, "PaverAccent")
	for side: float in [-1.0, 1.0]:
		_box(root, floor_node, Vector3(26.8, 0.03, 0.32), Vector3(0.0, 0.022, side * 13.2), curb, Vector3.ZERO, "PaverBorder")
		_box(root, floor_node, Vector3(0.32, 0.03, 26.8), Vector3(side * 13.2, 0.024, 0.0), curb, Vector3.ZERO, "PaverBorder")


## Training Yard: one shoveled practice lane running north from the start spot.
func _build_tutorial_floor(root: Node3D, theme: Dictionary) -> void:
	var floor_node := _group(root, "TutorialFloor")
	var lane := GameMaps.color_of(theme, "sidewalk", Color("e4eef9"))
	var mark := GameMaps.color_of(theme, "accent", Color("ffd166"))
	_box(root, floor_node, Vector3(4.4, 0.04, 21.0), Vector3(0.0, -0.012, 0.5), lane, Vector3.ZERO, "TrainingLane")
	for i in 7:
		var z := 8.5 - float(i) * 2.5
		_box(root, floor_node, Vector3(1.3, 0.018, 0.24), Vector3(0.0, 0.014, z), mark, Vector3.ZERO, "LaneMark")
	# Warm-up mat where the tutorial starts (FfaSpawn1 sits here).
	_box(root, floor_node, Vector3(3.2, 0.03, 2.2), Vector3(0.0, -0.02, 8.0), Color("bfd8f2"), Vector3.ZERO, "StartMat")


func _build_boundary(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	body.owner = root
	# Four plowed snow walls keep everyone inside the block.
	var span := WALL_POS * 2.0 + WALL_T
	var defs := [
		["SnowWallN", Vector3(span, WALL_H, WALL_T), Vector3(0.0, WALL_H * 0.5, -WALL_POS), Vector3(span, WALL_T, WALL_T)],
		["SnowWallS", Vector3(span, WALL_H, WALL_T), Vector3(0.0, WALL_H * 0.5, WALL_POS), Vector3(span, WALL_T, WALL_T)],
		["SnowWallW", Vector3(WALL_T, WALL_H, span), Vector3(-WALL_POS, WALL_H * 0.5, 0.0), Vector3(WALL_T, WALL_T, span)],
		["SnowWallE", Vector3(WALL_T, WALL_H, span), Vector3(WALL_POS, WALL_H * 0.5, 0.0), Vector3(WALL_T, WALL_T, span)],
	]
	for entry: Array in defs:
		var wall_name := str(entry[0])
		var size: Vector3 = entry[1] as Vector3
		var pos: Vector3 = entry[2] as Vector3
		var shape_size: Vector3 = entry[3] as Vector3
		var shape := BoxShape3D.new()
		shape.size = shape_size
		var cs := CollisionShape3D.new()
		cs.name = wall_name + "Shape"
		cs.shape = shape
		cs.position = pos
		body.add_child(cs)
		cs.owner = root
		var mesh := _box(root, root, size, pos, SNOW_WHITE, Vector3.ZERO, wall_name)
		mesh.name = wall_name
		# Snow cap strip on top of each wall.
		var cap_size := Vector3(shape_size.x + 0.15, 0.16, shape_size.z + 0.15)
		_box(root, root, cap_size, Vector3(pos.x, WALL_H + 0.06, pos.z), SNOW_SHADE, Vector3.ZERO, "SnowWallCap")


# -- Scenery (outside the walls) ----------------------------------------------

func _add_prop(root: Node3D, parent: Node3D, prop: Node3D, pos: Vector3, yaw: float = 0.0, name_base: String = "Prop") -> Node3D:
	prop.position = pos
	prop.rotation.y = yaw
	parent.add_child(prop)
	if prop.owner == null:
		_own_tree(root, prop)
	return prop


func _build_street_scenery(root: Node3D) -> void:
	var scenery := _group(root, "Scenery")
	# A row of houses on the north and south sides of the block.
	var xs: Array[float] = [-16.0, -5.4, 5.4, 16.0]
	for i in xs.size():
		var wall_i := (i * 2) % MapProps.HOUSE_WALLS.size()
		var roof_i := (i * 3 + 1) % MapProps.HOUSE_ROOFS.size()
		var north := MapProps.build_house(wall_i, roof_i)
		_add_prop(root, scenery, north, Vector3(xs[i], 0.0, -26.8), PI, "House")
		var south := MapProps.build_house((wall_i + 3) % MapProps.HOUSE_WALLS.size(), (roof_i + 2) % MapProps.HOUSE_ROOFS.size())
		_add_prop(root, scenery, south, Vector3(xs[i], 0.0, 26.8), 0.0, "House")
	# Snowy pines around the outside corners and between the houses.
	var trees := [
		[Vector3(-23.2, 0.0, -23.2), 1.1], [Vector3(23.2, 0.0, -23.2), 1.0],
		[Vector3(-23.2, 0.0, 23.2), 1.05], [Vector3(23.2, 0.0, 23.2), 1.15],
		[Vector3(-23.6, 0.0, -11.0), 0.95], [Vector3(23.6, 0.0, -11.0), 1.05],
		[Vector3(-23.6, 0.0, 11.0), 1.0], [Vector3(23.6, 0.0, 11.0), 0.9],
		[Vector3(-10.6, 0.0, -23.4), 0.95], [Vector3(10.6, 0.0, -23.4), 1.0],
		[Vector3(-10.6, 0.0, 23.4), 1.05], [Vector3(10.6, 0.0, 23.4), 0.95],
	]
	for t: Array in trees:
		_add_prop(root, scenery, MapProps.build_tree(float(t[1])), t[0] as Vector3, 0.0, "SnowyPine")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_prop(root, scenery, MapProps.build_lamp(Color("ffd98a")), Vector3(sx * 19.2, 0.0, sz * 19.2), 0.0, "LampPost")
	# Snowmen on the corner sidewalks outside the walls.
	_add_prop(root, scenery, MapProps.build_snowman(1.1), Vector3(-24.4, 0.0, -5.8), 0.4, "Snowman")
	_add_prop(root, scenery, MapProps.build_snowman(1.0), Vector3(24.4, 0.0, 5.8), -0.5, "Snowman")


func _build_park_scenery(root: Node3D) -> void:
	var scenery := _group(root, "Scenery")
	# Pine forest ring around the park block.
	var ring := 22
	for i in ring:
		var angle := TAU * float(i) / float(ring)
		var radius := 25.6 + sin(float(i) * 2.7) * 1.6
		var pos := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var scale_factor := 0.95 + fposmod(sin(float(i) * 1.9), 1.0) * 0.45
		_add_prop(root, scenery, MapProps.build_tree(scale_factor), pos, 0.0, "SnowyPine")
	# Inner corner pines (outside the walls, between the ring and the block).
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_prop(root, scenery, MapProps.build_tree(1.15), Vector3(sx * 23.4, 0.0, sz * 23.4), 0.0, "SnowyPine")
			_add_prop(root, scenery, MapProps.build_lamp(Color("ffd98a")), Vector3(sx * 19.2, 0.0, sz * 19.2), 0.0, "LampPost")
			_add_prop(root, scenery, MapProps.build_snowman(1.05), Vector3(sx * 23.6, 0.0, sz * 7.5), PI * 0.5 * sx, "Snowman")
	# Snowy bushes just inside the corners.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_sphere(root, scenery, 0.85, Vector3(sx * 18.9, 0.16, sz * 18.9), SNOW_WHITE, Vector3(1.7, 0.42, 1.4), "BushSnowMound")
			_sphere(root, scenery, 0.55, Vector3(sx * 18.9, 0.45, sz * 18.9), Color("2f9270"), Vector3(1.15, 0.85, 1.1), "SnowyBush")


func _build_plaza_scenery(root: Node3D) -> void:
	var scenery := _group(root, "Scenery")
	# Market stalls along every side, facing the plaza.
	var along: Array[float] = [-14.6, 0.0, 14.6]
	var stall_i := 0
	for pos_x: float in along:
		_add_prop(root, scenery, MapProps.build_stall(stall_i % MapProps.STALL_AWNINGS.size()), Vector3(pos_x, 0.0, -24.4), PI, "MarketStall")
		stall_i += 1
		_add_prop(root, scenery, MapProps.build_stall(stall_i % MapProps.STALL_AWNINGS.size()), Vector3(pos_x, 0.0, 24.4), 0.0, "MarketStall")
		stall_i += 1
	for pos_z: float in along:
		_add_prop(root, scenery, MapProps.build_stall(stall_i % MapProps.STALL_AWNINGS.size()), Vector3(-24.4, 0.0, pos_z), -PI * 0.5, "MarketStall")
		stall_i += 1
		_add_prop(root, scenery, MapProps.build_stall(stall_i % MapProps.STALL_AWNINGS.size()), Vector3(24.4, 0.0, pos_z), PI * 0.5, "MarketStall")
		stall_i += 1
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_prop(root, scenery, MapProps.build_tree(1.1), Vector3(sx * 23.6, 0.0, sz * 23.6), 0.0, "SnowyPine")
			_add_prop(root, scenery, MapProps.build_lamp(Color("ffc27a")), Vector3(sx * 19.2, 0.0, sz * 19.2), 0.0, "LampPost")
			var gift := MapProps.build_deco_gift(int(absf(sx) + absf(sz)) + 2)
			_add_prop(root, scenery, gift, Vector3(sx * 24.3, 0.0, sz * 7.4), 0.3 * sx, "DecoGift")
			gift.scale = Vector3.ONE * 1.35
			_add_prop(root, scenery, MapProps.build_snowman(1.1), Vector3(sx * 17.8, 0.0, sz * 24.4), -0.4 * sx, "Snowman")


func _build_tutorial_scenery(root: Node3D) -> void:
	var scenery := _group(root, "Scenery")
	# Snowy pine ring around the practice yard.
	var ring := 20
	for i in ring:
		var angle := TAU * float(i) / float(ring)
		var radius := 25.0 + sin(float(i) * 2.1) * 1.4
		var scale_factor := 0.92 + fposmod(sin(float(i) * 1.7), 1.0) * 0.42
		_add_prop(root, scenery, MapProps.build_tree(scale_factor), Vector3(cos(angle) * radius, 0.0, sin(angle) * radius), 0.0, "SnowyPine")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_prop(root, scenery, MapProps.build_lamp(Color("ffd98a")), Vector3(sx * 19.2, 0.0, sz * 19.2), 0.0, "LampPost")
			_add_prop(root, scenery, MapProps.build_snowman(1.05), Vector3(sx * 23.8, 0.0, sz * 6.4), PI * 0.5 * sx, "Snowman")
			_sphere(root, scenery, 0.8, Vector3(sx * 18.9, 0.15, sz * 18.9), SNOW_WHITE, Vector3(1.6, 0.4, 1.3), "BushSnowMound")


# -- Covers --------------------------------------------------------------------

## Entity key points placed in every built-in arena. Covers keep clear of these.
func _entity_layout(map_id: String = "") -> Array[Dictionary]:
	if map_id == "tutorial":
		return _tutorial_entity_layout()
	var list: Array[Dictionary] = []
	list.append({"name": "Hill", "scene": "res://ent/hill.tscn", "pos": Vector3(0.0, 0.0, 0.0), "props": {"radius": 4.2}})
	list.append({"name": "FlagRed", "scene": "res://ent/flag.tscn", "pos": Vector3(-15.0, 0.0, 0.0), "props": {"team": 0}})
	list.append({"name": "FlagBlue", "scene": "res://ent/flag.tscn", "pos": Vector3(15.0, 0.0, 0.0), "props": {"team": 1}})
	var red_positions: Array[Vector3] = [Vector3(-15.0, 0.0, 3.6), Vector3(-15.0, 0.0, -3.6), Vector3(-17.8, 0.0, 0.0)]
	var blue_positions: Array[Vector3] = [Vector3(15.0, 0.0, 3.6), Vector3(15.0, 0.0, -3.6), Vector3(17.8, 0.0, 0.0)]
	for i in red_positions.size():
		list.append({"name": "TeamSpawnRed%d" % (i + 1), "scene": "res://ent/team_spawn.tscn", "pos": red_positions[i], "props": {"team": 0}})
		list.append({"name": "TeamSpawnBlue%d" % (i + 1), "scene": "res://ent/team_spawn.tscn", "pos": blue_positions[i], "props": {"team": 1}})
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var pos := Vector3(cos(angle) * 11.5, 0.0, sin(angle) * 11.5)
		list.append({"name": "FfaSpawn%d" % (i + 1), "scene": "res://ent/ffa_spawn.tscn", "pos": pos, "props": {}})
	return list


## Training Yard: the kid starts on FfaSpawn1 looking down the lane (-Z). The
## other spawns are spread around the yard for completeness.
func _tutorial_entity_layout() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var spots: Array[Vector3] = [
		Vector3(0.0, 0.0, 8.0),
		Vector3(0.0, 0.0, -9.0), Vector3(9.0, 0.0, -9.0), Vector3(-9.0, 0.0, -9.0),
		Vector3(13.0, 0.0, 0.0), Vector3(-13.0, 0.0, 0.0),
		Vector3(9.0, 0.0, 9.0), Vector3(-9.0, 0.0, 9.0),
	]
	for i in spots.size():
		list.append({"name": "FfaSpawn%d" % (i + 1), "scene": "res://ent/ffa_spawn.tscn", "pos": spots[i], "props": {}})
	return list


func _build_entities(root: Node3D, map_id: String = "") -> void:
	var holder := _group(root, "Entities")
	for entry: Dictionary in _entity_layout(map_id):
		var packed := load(str(entry["scene"])) as PackedScene
		if packed == null:
			printerr("build_maps: missing entity scene ", entry["scene"])
			continue
		var inst := packed.instantiate() as Node3D
		inst.name = str(entry["name"])
		var props: Dictionary = entry["props"] as Dictionary
		for key: Variant in props.keys():
			inst.set(str(key), props[key])
		inst.position = entry["pos"] as Vector3
		holder.add_child(inst)
		inst.owner = root


func _build_covers(root: Node3D, map_id: String, theme: Dictionary) -> void:
	var holder := _group(root, "Covers")
	var weights: Dictionary = theme.get("cover_kinds", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228 + map_id.hash() % 1000
	var avoid: Array[Vector3] = []
	if map_id == "tutorial":
		_build_tutorial_covers(root, holder)
		return
	for entry: Dictionary in _entity_layout(map_id):
		avoid.append(entry["pos"] as Vector3)
	var target_count := 16 if map_id != "park" else 15
	var placed: Array[Vector3] = []
	var attempts := 0
	while placed.size() < target_count and attempts < 800:
		attempts += 1
		var p := Vector3(rng.randf_range(-18.0, 18.0), 0.0, rng.randf_range(-18.0, 18.0))
		if Vector2(p.x, p.z).length() < 6.8:
			continue
		var ok := true
		for other: Vector3 in avoid:
			if Vector2(p.x - other.x, p.z - other.z).length() < 3.1:
				ok = false
				break
		if ok:
			for other: Vector3 in placed:
				if Vector2(p.x - other.x, p.z - other.z).length() < COVER_MIN_DIST:
					ok = false
					break
		if not ok:
			continue
		placed.append(p)
		var kind := _weighted_kind(weights, rng)
		var cover := Cover.new()
		cover.kind = kind
		cover.variant = rng.randi() % 8
		cover.name = "Cover_%s_%02d" % [Cover.Kind.keys()[kind].capitalize(), placed.size()]
		cover.position = p
		holder.add_child(cover)
		cover.owner = root
	if placed.size() < target_count:
		printerr("build_maps: ", map_id, " placed only ", placed.size(), " of ", target_count, " covers")


## Training Yard: a fixed cover layout. The snowbank at (-2.6, 5.6) is the
## crouch-cover lesson, right beside the start of the lane, and nothing sits in
## the lane in front of the start spot so every throw has a clear path.
func _build_tutorial_covers(root: Node3D, holder: Node3D) -> void:
	var defs := [
		["snowbank", Vector3(-2.6, 0.0, 5.6)],
		["fort", Vector3(-8.4, 0.0, -1.6)],
		["snowbank", Vector3(8.2, 0.0, 1.4)],
		["bench", Vector3(6.4, 0.0, 9.4)],
		["bin", Vector3(-6.8, 0.0, 9.6)],
	]
	for i in defs.size():
		var kind_name := str(defs[i][0])
		var pos: Vector3 = defs[i][1] as Vector3
		var cover := Cover.new()
		cover.kind = Cover.kind_from_name(kind_name)
		cover.variant = 0
		cover.name = "Cover_%s_%02d" % [kind_name.capitalize(), i + 1]
		cover.position = pos
		holder.add_child(cover)
		cover.owner = root


func _weighted_kind(weights: Dictionary, rng: RandomNumberGenerator) -> Cover.Kind:
	var total := 0.0
	for key: Variant in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return Cover.Kind.SNOWBANK
	var roll := rng.randf() * total
	for key: Variant in weights.keys():
		roll -= float(weights[key])
		if roll <= 0.0:
			return Cover.kind_from_name(str(key))
	return Cover.Kind.SNOWBANK
