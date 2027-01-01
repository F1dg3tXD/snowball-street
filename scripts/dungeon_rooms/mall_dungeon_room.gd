extends DungeonRoom3D
## SimpleDungeons prefab room used for every part of Snowball Mall.
## Each scene sets `room_kind` (lobby, shop, upgrade, boss, stair, escalator,
## elevator, corridor). Door layouts are synthesized so the generator can route
## corridors between rooms; geometry and collision are built in `_ready()`.
##
## Room floors span the full room cell (under the walls) at the height of the
## mall floor slab's visual top; the mall skips its slab visual under room
## cells so the two floor meshes never overlap (no z-fighting), and corridor
## tiles add no floor of their own (the slab is one continuous surface), so
## generated cells join without visible preview squares or gaps at door
## thresholds.
## Stair and escalator rooms (is_stair_room cells) build a sloped ramp collider
## that matches the walkable ramp surface, flat landing colliders and visual
## steps.

@export var room_kind := "shop"

const DOOR_GAP := 5.2
const ROOM_WALL_HEIGHT := 4.4
const WALL_PALETTE := [Color("f1f5f9"), Color("e2e8f0"), Color("ffe8d6"), Color("dbeafe"), Color("fce7f3")]
const STEP_COUNT := 14
## Room floor thickness: its top (base_y + 0.041) matches the mall floor
## slab visual (MallFloorVisual top at floor_y + 0.041), so room and corridor
## floors meet flush at every door.
const FLOOR_THICKNESS := 0.041
const RAMP_THICKNESS := 0.3
## Decorative rugs / walkway strips sit this thick on top of the floor mesh.
const RUNNER_THICKNESS := 0.012
const CELL_SIGN_POS_Y := 3.55
## Shop cell name sign box: usable wall width inside the side walls and the
## cap height that keeps the flat text clear of the ceiling and shelves.
const CELL_SIGN_MAX_HEIGHT := 0.62
const CELL_SIGN_WIDTH_MARGIN := 1.0

var _built := false
var _room_size := Vector3.ZERO
var _room_base_y := 0.0
var _dressed_store := false
## Real character NPC running the upgrade shop (null on other room kinds).
var _clerk: Shopkeeper = null


func _ready() -> void:
	super._ready()
	_build()


func allows_no_doors() -> bool:
	# The mall elevator has no doors of its own: MallComplex builds the shaft
	# rails, platform and floor gates, so the missing DOOR warning is noise.
	return room_kind == "elevator"


func get_doors() -> Array:
	if OS.get_thread_caller_id() != OS.get_main_thread_id() or virtualized_from != null:
		return _doors_cache
	if not _doors_cache.is_empty():
		return _doors_cache
	var size := Vector3i(size_in_voxels)
	var doors: Array = []
	match room_kind:
		"lobby", "shop", "upgrade":
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.BACK, false, self, null))
		"boss":
			doors.append(DungeonRoom3D.Door.new(Vector3(1, 0, 0), DungeonUtils.Direction.BACK, false, self, null))
		"stair", "escalator":
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.FRONT, false, self, null))
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 1, 0), DungeonUtils.Direction.BACK, false, self, null))
		"elevator":
			pass
		_:
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.LEFT, true, self, null))
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.RIGHT, true, self, null))
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.FRONT, true, self, null))
			doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.BACK, true, self, null))
	_doors_cache = doors
	return doors


func floor_local_y() -> float:
	return -float(size_in_voxels.y) * voxel_scale.y * 0.5


## The upgrade shop keeper NPC (null when this room is not the upgrade shop).
func clerk() -> Shopkeeper:
	return _clerk


func room_size() -> Vector3:
	return Vector3(size_in_voxels) * voxel_scale


func _build() -> void:
	if _built:
		return
	_built = true
	var size := room_size()
	var base_y := -size.y * 0.5
	_room_size = size
	_room_base_y = base_y
	match room_kind:
		"lobby":
			_build_lobby(size, base_y)
		"shop":
			_build_shop_cell(size, base_y)
		"upgrade":
			_build_upgrade_shop(size, base_y)
		"boss":
			_build_boss(size, base_y)
		"stair":
			_build_stair(size, base_y, false)
		"escalator":
			_build_stair(size, base_y, true)
		"elevator":
			_build_elevator_shaft(size, base_y)
		_:
			# Corridor tiles need no floor mesh: the mall floor slab under them is
			# a single continuous slab, so they stitch to rooms without squares.
			pass


func _wall_color() -> Color:
	return WALL_PALETTE[absi(hash(room_kind)) % WALL_PALETTE.size()] as Color


## Floor mesh that spans the whole room cell (under the walls), with its top
## flush with the corridor floor slab visual so door thresholds have no gap.
func _inner_floor(size: Vector3, base_y: float, color: Color, label: String) -> void:
	var inner := Vector3(size.x, FLOOR_THICKNESS, size.z)
	GameVisuals.box(self, inner, Vector3(0.0, base_y + FLOOR_THICKNESS * 0.5, 0.0), color, Vector3.ZERO, label)


func _build_lobby(size: Vector3, base_y: float) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	# Front facade entrance (world/local +Z) is cut by the lobby itself; the
	# outer shell builds the facade wall around it.
	openings.append({"face": "front", "offset": 0.0, "width": 5.6, "y0": 0.0, "y1": 3.8})
	RoomGeometry.build_walls_with_openings(self, size, base_y, ROOM_WALL_HEIGHT, _wall_color(), openings)
	_inner_floor(size, base_y, Color("f7efe3"), "LobbyFloor")
	var floor_top := base_y + FLOOR_THICKNESS
	# Entrance mat (dark red): sits inside the lobby 0.65 m clear of the front
	# wall and ends 0.15 m before the walkway runner, so the mat never overlaps
	# the runner or the forecourt pavement. Its bottom is 2 mm above the lobby
	# floor top and its top stays 1 cm+ above the runner top: no coplanar
	# surfaces and no z-fighting with the parking lot.
	var mat_depth := 2.6
	var mat_front := size.z * 0.5 - 0.65
	var mat_center_z := mat_front - mat_depth * 0.5
	var mat_base := floor_top + 0.002
	var mat_node: Node3D = null
	if MallPropLibrary.has("mall_welcome_mat"):
		mat_node = MallPropLibrary.spawn(self, "mall_welcome_mat", Vector3(0.0, mat_base, mat_center_z), 0.0)
	if mat_node != null:
		mat_node.name = "WelcomeMat"
		var msize := MallPropLibrary.size_of("mall_welcome_mat")
		if msize.y < 0.022:
			mat_node.scale.y = 0.03 / maxf(msize.y, 0.001)
	else:
		_decor_box(self, Vector3(5.0, 0.03, mat_depth), Vector3(0.0, mat_base + 0.015, mat_center_z), Color("8c2f39"), "WelcomeMat")
	for bench_side: float in [-1.0, 1.0]:
		var bench_pos := Vector3(bench_side * (size.x * 0.5 - 1.05), base_y, 1.0)
		var bench: Node3D = null
		if MallPropLibrary.has("mall_lobby_bench"):
			bench = MallPropLibrary.spawn(self, "mall_lobby_bench", bench_pos, bench_side * PI * 0.5)
		if bench != null:
			bench.name = "LobbyBench"
		else:
			GameVisuals.box(self, Vector3(0.8, 0.9, 4.2), bench_pos + Vector3(0.0, 0.45, 0.0), Color("8c6a4f"), Vector3.ZERO, "LobbyBench")
	# Clear carpet walkway from the mat back through the lobby. The runner ends
	# 0.15 m before the mat and the gold trims sit 1 cm outside the runner at
	# their own higher top plane (2 mm above the runner), so nothing overlaps.
	var runner_front := mat_center_z - mat_depth * 0.5 - 0.15
	var runner_back := -size.z * 0.5 + 0.8
	var runner_len := runner_front - runner_back
	var runner_center := (runner_front + runner_back) * 0.5
	var runner_w := 2.5
	_decor_box(self, Vector3(runner_w, RUNNER_THICKNESS, runner_len), Vector3(0.0, floor_top + RUNNER_THICKNESS * 0.5, runner_center), Color("9b2335"), "LobbyRunner")
	for trim_side: float in [-1.0, 1.0]:
		_decor_box(self, Vector3(0.16, RUNNER_THICKNESS, runner_len), Vector3(trim_side * (runner_w * 0.5 + 0.01 + 0.08), floor_top + 0.002 + RUNNER_THICKNESS * 0.5, runner_center), Color("ffd166"), "LobbyRunnerTrim")
	# Food court tables in the four corners, clear of the doorway centre line.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var table_pos := Vector3(sx * (size.x * 0.5 - 3.2), base_y, sz * (size.z * 0.5 - 3.8))
			MallPropLibrary.spawn(self, "mall_food_table", table_pos, 0.0)
			MallPropLibrary.spawn(self, "mall_stool", table_pos + Vector3(0.95, 0.0, 0.1), 0.0)
			MallPropLibrary.spawn(self, "mall_stool", table_pos + Vector3(-0.95, 0.0, -0.1), 0.0)
		_planter(self, Vector3(sx * (size.x * 0.5 - 1.7), base_y, size.z * 0.5 - 1.4), Color("5b8c5a"))
	# Directory board against the right wall (doorways stay clear): Blender
	# directory board GLB facing into the lobby, code-built board as fallback.
	var board_x := size.x * 0.5 - RoomGeometry.WALL_T - 0.14
	var board_model: Node3D = null
	if MallPropLibrary.has("mall_directory_board"):
		board_model = MallPropLibrary.spawn(self, "mall_directory_board", Vector3(board_x - 0.02, base_y + 0.2, -5.0), PI * 0.5)
	if board_model == null:
		_decor_box(self, Vector3(0.16, 2.4, 5.6), Vector3(board_x, base_y + 1.9, -5.0), Color("1e293b"), "MallDirectoryBoard")
		for row in 4:
			_decor_box(self, Vector3(0.05, 0.26, 4.9), Vector3(board_x - 0.11, base_y + 2.9 - float(row) * 0.48, -5.0), Color("9fd8ff") if row % 2 == 0 else Color("ffd166"), "DirectoryRow")
	# Fairy lights along the ceiling edges and a warm skip of glow.
	_string_lights(self, size.x * 0.5 - 1.6, base_y + 4.0, -size.z * 0.5 + 1.1, 9, Color("fff3c4"))
	_string_lights(self, size.x * 0.5 - 1.6, base_y + 4.0, size.z * 0.5 - 1.1, 9, Color("ffd9a0"))
	# Gift stacks in the back corners.
	_gift_stack(self, Vector3(-size.x * 0.5 + 3.0, base_y, -size.z * 0.5 + 3.0), 1)
	_gift_stack(self, Vector3(size.x * 0.5 - 3.0, base_y, -size.z * 0.5 + 3.0), 2)
	# Flat 3D text DIRECTORY sign on the right wall above the directory board.
	_replace_env_sign("MallDirectory", "directory", Vector3(board_x - 0.12, base_y + 3.55, -5.0), -PI * 0.5, 0.42, Color("ffd166"), false)
	var light := OmniLight3D.new()
	light.name = "LobbyLight"
	light.light_color = Color("ffe6b0")
	light.light_energy = 1.2
	light.omni_range = 18.0
	light.position = Vector3(0.0, base_y + 3.6, 0.0)
	add_child(light)


func _build_shop_cell(size: Vector3, base_y: float) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	RoomGeometry.build_walls_with_openings(self, size, base_y, ROOM_WALL_HEIGHT, _wall_color(), openings)
	_inner_floor(size, base_y, Color("e6edf5"), "ShopFloor")
	var floor_top := base_y + FLOOR_THICKNESS
	var wall_in := RoomGeometry.WALL_T
	# Clear walkway runner from the door through the middle of the shop.
	_decor_box(self, Vector3(2.8, RUNNER_THICKNESS, size.z - 1.2), Vector3(0.0, floor_top + RUNNER_THICKNESS * 0.5, 0.0), Color("9b2335"), "ShopRunner")
	_decor_box(self, Vector3(0.26, RUNNER_THICKNESS, size.z - 1.2), Vector3(-1.3, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("ffd166"), "ShopRunnerTrim")
	_decor_box(self, Vector3(0.26, RUNNER_THICKNESS, size.z - 1.2), Vector3(1.3, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("ffd166"), "ShopRunnerTrim")
	# Back wall shelves on both sides of the door so the doorway stays clear.
	for shelf_side: float in [-1.0, 1.0]:
		GameVisuals.box(self, Vector3(size.x * 0.5 - 3.8, 0.55, 0.6), Vector3(shelf_side * (size.x * 0.25 + 0.9), base_y + 0.275, -size.z * 0.5 + wall_in + 0.45), Color("cbd5e1"), Vector3.ZERO, "ShopShelf")
	# Side wall shelving units: Blender shop shelf GLBs (three per side, facing
	# into the shop), code-built shelving kept as a fallback.
	var shelf_kit := MallPropLibrary.has("shop_shelf")
	for side: float in [-1.0, 1.0]:
		var sx := side * (size.x * 0.5 - wall_in - 0.5)
		if shelf_kit:
			for k in 3:
				MallPropLibrary.spawn(self, "shop_shelf", Vector3(sx, base_y, -size.z * 0.5 + 4.0 + float(k - 1) * 1.75), side * PI * 0.5)
		else:
			GameVisuals.box(self, Vector3(0.6, 2.5, 5.2), Vector3(sx, base_y + 1.25, -size.z * 0.5 + 4.0), Color("cbd5e1"), Vector3.ZERO, "ShopShelf")
			GameVisuals.box(self, Vector3(0.75, 0.4, 5.4), Vector3(sx, base_y + 2.6, -size.z * 0.5 + 4.0), Color("8c2f39"), Vector3.ZERO, "ShopShelfTrim")
			for shelf_y: float in [0.95, 1.65, 2.25]:
				GameVisuals.box(self, Vector3(0.72, 0.07, 5.0), Vector3(sx, base_y + shelf_y, -size.z * 0.5 + 4.0), Color("e2e8f0"), Vector3.ZERO, "ShopShelfBoard")
		GameVisuals.sphere(self, 0.36, Vector3(side * (size.x * 0.5 - wall_in - 0.9), base_y + 3.05, -size.z * 0.5 + 4.0), Color("9fd8ff"), Vector3.ONE, "SnowGlobe")
	# Checkout counter in the front-left corner (clear of the centre walkway):
	# Blender checkout counter GLB (register, bell, gift display, card stand)
	# with the old code-built boxes kept as a fallback.
	var counter_pos := Vector3(-size.x * 0.5 + 3.4, base_y, size.z * 0.5 - 2.6)
	var counter_model: Node3D = null
	if MallPropLibrary.has("shop_checkout_counter"):
		counter_model = MallPropLibrary.spawn(self, "shop_checkout_counter", counter_pos, 0.0)
	if counter_model == null:
		_decor_box(self, Vector3(3.2, 0.95, 1.1), Vector3(-size.x * 0.5 + 3.4, base_y + 0.48, size.z * 0.5 - 2.6), Color("7c3f2c"), "CheckoutCounter")
		_decor_box(self, Vector3(3.4, 0.12, 1.3), Vector3(-size.x * 0.5 + 3.4, base_y + 1.0, size.z * 0.5 - 2.6), Color("ffd166"), "CheckoutTop")
		_decor_box(self, Vector3(0.5, 0.35, 0.45), Vector3(-size.x * 0.5 + 4.3, base_y + 1.22, size.z * 0.5 - 2.6), Color("334155"), "CashRegister")
		_decor_box(self, Vector3(0.55, 0.08, 0.12), Vector3(-size.x * 0.5 + 2.7, base_y + 1.08, size.z * 0.5 - 2.6), Color("e63946"), "ShopBell")
	# Display window on the front wall: Blender window frame (glowing glass,
	# mullions, sill) and a striped awning above it, code fallback otherwise.
	var win_x := size.x * 0.18
	var win_model: Node3D = null
	if MallPropLibrary.has("shop_window_frame"):
		win_model = MallPropLibrary.spawn(self, "shop_window_frame", Vector3(win_x, base_y + 0.5, size.z * 0.5 - wall_in), 0.0)
	if win_model == null:
		_decor_box(self, Vector3(5.6, 2.1, 0.16), Vector3(win_x, base_y + 1.65, size.z * 0.5 - wall_in - 0.12), Color("334155"), "DisplayWindowFrame")
		var glass := GameVisuals.box(self, Vector3(5.2, 1.7, 0.06), Vector3(win_x, base_y + 1.65, size.z * 0.5 - wall_in - 0.22), Color("9fd8ff"), Vector3.ZERO, "DisplayWindowGlass")
		glass.material_override = GameVisuals.mat(Color("9fd8ff"), 0.2, 0.5)
	_decor_box(self, Vector3(5.2, 0.16, 0.5), Vector3(win_x, base_y + 0.78, size.z * 0.5 - wall_in - 0.42), Color("e2e8f0"), "DisplayShelf")
	var awning_model: Node3D = null
	if MallPropLibrary.has("shop_awning"):
		awning_model = MallPropLibrary.spawn(self, "shop_awning", Vector3(win_x, base_y + 2.95, size.z * 0.5 - wall_in), 0.0)
	if awning_model == null:
		for i in 6:
			_decor_box(self, Vector3(0.92, 0.14, 1.0), Vector3(win_x - 2.5 + float(i) * 1.0, base_y + 3.0, size.z * 0.5 - wall_in - 0.5), Color("e63946") if i % 2 == 0 else Color("f8fbff"), "ShopAwning")
	# Wood wainscot along the side walls.
	for side2: float in [-1.0, 1.0]:
		_decor_box(self, Vector3(0.14, 1.25, size.z - 2.0), Vector3(side2 * (size.x * 0.5 - wall_in - 0.08), base_y + 0.62, 0.0), Color("c7b299"), "ShopWainscot")
	# Placeholder 3D text sign; MallComplex swaps it for the shop's own rolled
	# two-word name sign when it dresses the cell.
	EnvSign.make_text(self, "CellSign", "SHOP", Vector3(0.0, base_y + CELL_SIGN_POS_Y, -size.z * 0.5 + RoomGeometry.WALL_T + 0.22), 0.0, 0.55, Color("ffffff"), true, _cell_sign_max_width(), CELL_SIGN_MAX_HEIGHT)


func _build_upgrade_shop(size: Vector3, base_y: float) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	RoomGeometry.build_walls_with_openings(self, size, base_y, ROOM_WALL_HEIGHT, _wall_color(), openings)
	_inner_floor(size, base_y, Color("fff3e0"), "ShopFloor")
	var floor_top := base_y + FLOOR_THICKNESS
	var wall_in := RoomGeometry.WALL_T
	_decor_box(self, Vector3(2.8, RUNNER_THICKNESS, size.z - 1.2), Vector3(0.0, floor_top + RUNNER_THICKNESS * 0.5, 0.0), Color("8c2f39"), "UpgradeShopRunner")
	_decor_box(self, Vector3(0.26, RUNNER_THICKNESS, size.z - 1.2), Vector3(-1.3, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("ffd166"), "UpgradeShopRunnerTrim")
	_decor_box(self, Vector3(0.26, RUNNER_THICKNESS, size.z - 1.2), Vector3(1.3, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("ffd166"), "UpgradeShopRunnerTrim")
	# Upgrade shop counter + hanging awning: Blender checkout counter and
	# striped awning GLBs with the old boxes kept as a fallback.
	var up_counter: Node3D = null
	if MallPropLibrary.has("shop_checkout_counter"):
		up_counter = MallPropLibrary.spawn(self, "shop_checkout_counter", Vector3(0.0, base_y, -2.0), 0.0)
	if up_counter == null:
		GameVisuals.box(self, Vector3(4.0, 0.95, 1.5), Vector3(0.0, base_y + 0.48, -2.0), Color("7c3f2c"), Vector3.ZERO, "ShopCounter")
		GameVisuals.box(self, Vector3(4.2, 0.12, 1.7), Vector3(0.0, base_y + 1.0, -2.0), Color("ffd166"), Vector3.ZERO, "ShopCounterTop")
	var up_awning: Node3D = null
	if MallPropLibrary.has("shop_awning"):
		up_awning = MallPropLibrary.spawn(self, "shop_awning", Vector3(0.0, base_y + 2.6, -0.9), 0.0)
	if up_awning == null:
		GameVisuals.box(self, Vector3(4.8, 0.16, 2.6), Vector3(0.0, base_y + 2.7, -2.0), Color("c1121f"), Vector3.ZERO, "ShopAwning")
	# Hanging card racks and shelves along the side walls.
	for side: float in [-1.0, 1.0]:
		var sx := side * (size.x * 0.5 - wall_in - 0.7)
		GameVisuals.box(self, Vector3(0.7, 2.6, 4.2), Vector3(sx, base_y + 1.3, 1.6), Color("cbd5e1"), Vector3.ZERO, "UpgradeShelf")
		GameVisuals.box(self, Vector3(0.85, 0.4, 4.4), Vector3(sx, base_y + 2.7, 1.6), Color("c1121f"), Vector3.ZERO, "UpgradeShelfTrim")
		for shelf_y: float in [0.9, 1.6, 2.2]:
			GameVisuals.box(self, Vector3(0.82, 0.07, 4.0), Vector3(sx, base_y + shelf_y, 1.6), Color("fff7ed"), Vector3.ZERO, "UpgradeShelfBoard")
		for row in 3:
			for k in 3:
				_decor_box(self, Vector3(0.5, 0.34, 0.62), Vector3(sx - side * 0.36, base_y + 0.9 + float(row) * 0.7 + 0.24, 0.3 + float(k) * 1.25), [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff")][(row + k + (0 if side < 0.0 else 1)) % 4] as Color, "UpgradeCardPack")
		GameVisuals.sphere(self, 0.34, Vector3(side * (size.x * 0.5 - wall_in - 0.9), base_y + 3.1, 1.6), Color("9fd8ff"), Vector3.ONE, "SnowGlobe")
	# Gift display stands on the front corners.
	_gift_stack(self, Vector3(-size.x * 0.5 + 3.2, base_y, size.z * 0.5 - 3.0), 3)
	_gift_stack(self, Vector3(size.x * 0.5 - 3.2, base_y, size.z * 0.5 - 3.0), 4)
	# Upgrade shop fixtures from the prop library.
	MallPropLibrary.spawn(self, "shop_display_table", Vector3(5.6, base_y, 4.6), 0.0)
	MallPropLibrary.spawn(self, "shop_rack", Vector3(-6.2, base_y, 4.6), 0.0)
	MallPropLibrary.spawn(self, "mall_bin", Vector3(size.x * 0.5 - 1.6, base_y, size.z * 0.5 - 1.5), 0.0)
	# Counter display items. The Blender counter already carries a register,
	# bell, gift boxes and a card stand on top, so the loose card packs move
	# to the display table; the old boxes keep them on the counter top.
	for i in 4:
		if up_counter != null:
			_decor_box(self, Vector3(0.42, 0.3, 0.34), Vector3(5.35 + float(i % 2) * 0.5, base_y + 1.15, 4.35 + float(i / 2) * 0.5), [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff")][i] as Color, "UpgradeCardPack")
			continue
		_decor_box(self, Vector3(0.42, 0.3, 0.34), Vector3(-1.3 + float(i) * 0.85, base_y + 1.21, -2.0), [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff")][i] as Color, "UpgradeCardPack")
	# Fairy lights over the counter.
	_string_lights(self, 7.5, base_y + 3.6, -2.0, 9, Color("ffe6b0"))
	# Shop keeper NPC on the staff side of the counter (z > -2, the door is on
	# the -Z wall), facing the customers with a wave and a speech bubble. Uses
	# the rigged kid pawn (Shopkeeper / PlayerPawn), not a static blockout.
	var keeper := Shopkeeper.new()
	keeper.name = "ShopClerk"
	keeper.home_yaw = 0.0
	keeper.position = Vector3(0.0, base_y, -0.8)
	add_child(keeper)
	_clerk = keeper
	# Extra upgrade-card stacks on the counter top beside the keeper.
	var card_stack := GameVisuals.box(self, Vector3(0.5, 0.45, 0.22), Vector3(1.15, base_y + 1.57 + 0.225, -2.0), Color("9fd8ff"), Vector3.ZERO, "CardStack")
	card_stack.name = "CardStack"
	_replace_env_sign("UpgradeShopSign", "upgrade_shop", Vector3(0.0, base_y + 3.65, -size.z * 0.5 + RoomGeometry.WALL_T + 0.22), 0.0, 0.55, Color("ffd166"), true)
	var light := OmniLight3D.new()
	light.name = "ShopLight"
	light.light_color = Color("ffcf70")
	light.light_energy = 1.5
	light.omni_range = 12.0
	light.position = Vector3(0.0, base_y + 2.8, -1.0)
	add_child(light)


func _build_boss(size: Vector3, base_y: float) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	RoomGeometry.build_walls_with_openings(self, size, base_y, ROOM_WALL_HEIGHT, Color("f3d9df"), openings)
	_inner_floor(size, base_y, Color("b91c1c"), "BossCarpet")
	var floor_top := base_y + FLOOR_THICKNESS
	var wall_in := RoomGeometry.WALL_T
	# Gold walkway runner from the door to the stage.
	_decor_box(self, Vector3(4.0, RUNNER_THICKNESS, size.z - 2.2), Vector3(0.0, floor_top + RUNNER_THICKNESS * 0.5, 0.0), Color("ffd166"), "BossRunner")
	_decor_box(self, Vector3(0.4, RUNNER_THICKNESS, size.z - 2.2), Vector3(-1.85, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("fff7ed"), "BossRunnerTrim")
	_decor_box(self, Vector3(0.4, RUNNER_THICKNESS, size.z - 2.2), Vector3(1.85, floor_top + RUNNER_THICKNESS * 0.5 + 0.002, 0.0), Color("fff7ed"), "BossRunnerTrim")
	GameVisuals.box(self, Vector3(6.0, 0.25, 6.0), Vector3(0.0, base_y + 0.16, 0.0), Color("7f1d1d"), Vector3.ZERO, "BossStage")
	for side: float in [-1.0, 1.0]:
		var pillar: Node3D = null
		if MallPropLibrary.has("boss_candy_pillar"):
			pillar = MallPropLibrary.spawn(self, "boss_candy_pillar", Vector3(side * 12.0, base_y, 3.0), 0.0)
		if pillar == null:
			GameVisuals.box(self, Vector3(0.45, 4.4, 0.45), Vector3(side * 12.0, base_y + 2.2, 3.0), Color("c1121f"), Vector3.ZERO, "CandyPillar")
			GameVisuals.box(self, Vector3(0.7, 0.3, 0.7), Vector3(side * 12.0, base_y + 4.55, 3.0), Color("ffffff"), Vector3.ZERO, "CandyPillarCap")
	# Giant candy canes beside the pillars and gift stacks in the far corners.
	for side2: float in [-1.0, 1.0]:
		var cane: Node3D = null
		if MallPropLibrary.has("boss_candy_cane"):
			cane = MallPropLibrary.spawn(self, "boss_candy_cane", Vector3(side2 * 10.4, base_y, 5.4), side2 * 0.35)
		if cane == null:
			GameVisuals.cylinder(self, 0.14, 0.14, 3.4, Vector3(side2 * 10.4, base_y + 1.7, 5.4), Color("f8fbff"), Vector3.ZERO, "CandyCane")
			for stripe in 5:
				GameVisuals.cylinder(self, 0.155, 0.155, 0.22, Vector3(side2 * 10.4, base_y + 0.35 + float(stripe) * 0.65, 5.4), Color("e63946"), Vector3.ZERO, "CandyCaneStripe")
			GameVisuals.sphere(self, 0.34, Vector3(side2 * 10.4, base_y + 3.5, 5.2), Color("e63946"), Vector3(1.0, 0.8, 1.0), "CandyCaneHook")
	_gift_stack(self, Vector3(-size.x * 0.5 + wall_in + 2.6, base_y, -size.z * 0.5 + wall_in + 2.8), 5)
	_gift_stack(self, Vector3(size.x * 0.5 - wall_in - 2.6, base_y, -size.z * 0.5 + wall_in + 2.8), 6)
	_gift_stack(self, Vector3(-size.x * 0.5 + wall_in + 2.8, base_y, size.z * 0.5 - wall_in - 3.0), 7)
	_gift_stack(self, Vector3(size.x * 0.5 - wall_in - 2.8, base_y, size.z * 0.5 - wall_in - 3.0), 8)
	# Decorated trees flanking the stage behind the candy pillars.
	MallPropLibrary.spawn(self, "mall_tree", Vector3(-8.4, base_y, 8.4), 0.0)
	MallPropLibrary.spawn(self, "mall_tree", Vector3(8.4, base_y, 8.4), 0.0)
	# Warm fairy lights along the side walls.
	_string_lights(self, size.z * 0.5 - 2.5, base_y + 4.0, -size.x * 0.5 + wall_in + 0.25, 11, Color("ffe6b0"), true)
	_string_lights(self, size.z * 0.5 - 2.5, base_y + 4.0, size.x * 0.5 - wall_in - 0.25, 11, Color("ffe6b0"), true)
	# Snow drifts tucked against the walls.
	for side3: float in [-1.0, 1.0]:
		GameVisuals.sphere(self, 0.9, Vector3(side3 * (size.x * 0.5 - wall_in - 1.2), base_y + 0.2, -4.0), Color("f6faff"), Vector3(1.0, 0.45, 1.5), "BossSnowDrift")
	_replace_env_sign("BossRoomSign", "santas_grotto", Vector3(0.0, base_y + 3.7, -size.z * 0.5 + RoomGeometry.WALL_T + 0.22), 0.0, 0.8, Color("ffd166"), false)
	var light := OmniLight3D.new()
	light.name = "BossLight"
	light.light_color = Color("ffcf70")
	light.light_energy = 1.4
	light.omni_range = 22.0
	light.position = Vector3(0.0, base_y + 4.0, 0.0)
	add_child(light)


## Stairs (and the escalator, same geometry) climb from the +Z door at the
## lower floor to the -Z door at the upper floor. The walkable surface is the
## straight ramp line through the middle of the visual steps: the mall's
## surface provider returns exactly this line, and a sloped StaticBody3D ramp
## collider (RAMP_THICKNESS thick, top face on the line) gives the stair cell
## real physics collision for the kid, snowballs, props and ragdolls.
func _build_stair(size: Vector3, base_y: float, is_escalator: bool) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	var total_h := voxel_scale.y + ROOM_WALL_HEIGHT
	RoomGeometry.build_walls_with_openings(self, size, base_y, total_h, Color("dbe7f3"), openings)
	var climb_h := voxel_scale.y
	var run := size.z - 1.4
	var z_bottom := size.z * 0.5 - 0.7
	var step_d := run / float(STEP_COUNT)
	var step_h := climb_h / float(STEP_COUNT)
	var width := size.x - 2.0
	var inner_w := size.x - RoomGeometry.WALL_T * 2.0
	var slope := atan2(climb_h, run)
	var len3 := sqrt(run * run + climb_h * climb_h)
	var mid_y := base_y + climb_h * 0.5
	var belt_color := Color("38bdf8") if is_escalator else Color("cbd5e1")
	var rail_color := Color("94a3b8") if is_escalator else Color("8c2f39")
	# Visual steps climb from +Z at the bottom floor to -Z on the upper floor.
	# Each tread top sits on the ramp line at the tread centre, so the kid's
	# feet (which follow the ramp line) line up with the steps.
	for i in range(STEP_COUNT):
		var frac := (float(i) + 0.5) / float(STEP_COUNT)
		var z := z_bottom - frac * run
		var top_y := base_y + frac * climb_h
		var color := Color("e2e8f0") if i % 2 == 0 else belt_color
		GameVisuals.box(self, Vector3(width, RAMP_THICKNESS, step_d + 0.04), Vector3(0.0, top_y - RAMP_THICKNESS * 0.5, z), color, Vector3.ZERO, "EscalatorStep" if is_escalator else "StairStep")
	# Side rails/balustrades following the slope (visual only). A rotation of
	# +slope about X lowers the +Z end onto the lower floor, matching the ramp.
	for side: float in [-1.0, 1.0]:
		var rx := side * (width * 0.5 + 0.22)
		for i in range(0, STEP_COUNT, 2):
			var frac2 := (float(i) + 1.0) / float(STEP_COUNT)
			var z2 := z_bottom - frac2 * run
			var top_y2 := base_y + frac2 * climb_h
			var post_h := 1.0 if is_escalator else 0.85
			GameVisuals.box(self, Vector3(0.16, post_h, 0.16), Vector3(rx, top_y2 + post_h * 0.5, z2), rail_color, Vector3.ZERO, "StairRail")
		var rail_h := 1.06 if is_escalator else 0.9
		var rail := GameVisuals.box(self, Vector3(0.12, 0.12, len3), Vector3(rx, mid_y + rail_h, 0.0), rail_color, Vector3(rad_to_deg(slope), 0.0, 0.0), "HandRail")
		rail.set_meta("slope_rad", slope)
		if is_escalator:
			var glass := GameVisuals.box(self, Vector3(0.06, 0.65, len3), Vector3(rx, mid_y + rail_h - 0.42, 0.0), Color(0.75, 0.9, 1.0, 0.45), Vector3(rad_to_deg(slope), 0.0, 0.0), "EscalatorGlass")
			glass.set_meta("slope_rad", slope)
		# Physical side barrier so the kid cannot step off the ramp edge.
		var side_body := StaticBody3D.new()
		side_body.name = "StairSideBarrier_L" if side < 0.0 else "StairSideBarrier_R"
		side_body.collision_layer = 1
		side_body.collision_mask = 0
		side_body.position = Vector3(rx, mid_y + 0.65, 0.0)
		side_body.rotation = Vector3(slope, 0.0, 0.0)
		var side_shape := BoxShape3D.new()
		side_shape.size = Vector3(0.22, 1.7, len3)
		var side_cs := CollisionShape3D.new()
		side_cs.shape = side_shape
		side_body.add_child(side_cs)
		add_child(side_body)
	# Ramp collision for the stair cell: a sloped slab whose top face lies on
	# the walkable ramp line from (z_bottom, base_y) to (-z_bottom, base_y + H).
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "EscalatorRampCollision" if is_escalator else "StairRampCollision"
	ramp_body.collision_layer = 1
	ramp_body.collision_mask = 0
	var half_t := RAMP_THICKNESS * 0.5
	ramp_body.position = Vector3(0.0, mid_y - half_t * cos(slope), -half_t * sin(slope))
	ramp_body.rotation = Vector3(slope, 0.0, 0.0)
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(width, RAMP_THICKNESS, len3)
	var ramp_cs := CollisionShape3D.new()
	ramp_cs.name = "Shape"
	ramp_cs.shape = ramp_shape
	ramp_body.add_child(ramp_cs)
	add_child(ramp_body)
# Landing strip at the upper door, flush to the room boundary and wall inner
	# face (the steps start right after the bottom landing). The lower landing
	# needs no mesh of its own: the floor slab visual already covers it, and a
	# second box at the same height would z-fight with the slab.
	GameVisuals.box(self, Vector3(inner_w, FLOOR_THICKNESS, 0.7), Vector3(0.0, base_y + climb_h + FLOOR_THICKNESS * 0.5, -size.z * 0.5 + 0.35), Color("e2e8f0"), Vector3.ZERO, "StairLanding")
	# Flat landing colliders at both doors: 1.0 m deep from the ramp end to
	# 0.3 m past the room boundary, so the upper floor hole seam next to a
	# rotated stair cell is covered by solid floor collision.
	for landing_i in 2:
		var landing_top := base_y + (climb_h if landing_i == 1 else 0.0)
		var landing_z := (size.z * 0.5 - 0.2) * (1.0 if landing_i == 0 else -1.0)
		var landing_body := StaticBody3D.new()
		landing_body.name = "StairLandingCollisionBottom" if landing_i == 0 else "StairLandingCollisionTop"
		landing_body.collision_layer = 1
		landing_body.collision_mask = 0
		landing_body.position = Vector3(0.0, landing_top - 0.15, landing_z)
		var landing_shape := BoxShape3D.new()
		landing_shape.size = Vector3(inner_w, 0.3, 1.0)
		var landing_cs := CollisionShape3D.new()
		landing_cs.name = "Shape"
		landing_cs.shape = landing_shape
		landing_body.add_child(landing_cs)
		add_child(landing_body)
	# Warm guide lamps up both side walls along the climb.
	for lamp_side: float in [-1.0, 1.0]:
		for li in 4:
			var lfrac := (float(li) + 0.5) / 4.0
			var lz := z_bottom - lfrac * run
			var ly := base_y + lfrac * climb_h + 1.9
			var lamp := GameVisuals.sphere(self, 0.12, Vector3(lamp_side * (size.x * 0.5 - 0.6), ly, lz), Color("ffe6b0"), Vector3.ONE, "StairLamp")
			lamp.material_override = GameVisuals.mat(Color("ffe6b0"), 0.35, 2.2)
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_replace_env_sign("EscalatorSign" if is_escalator else "StairSign", "escalator" if is_escalator else "stairs", Vector3(0.0, base_y + 3.7, size.z * 0.5 - 0.5), PI, 0.5, Color("38bdf8") if is_escalator else Color("ffd166"), true)


## Remove an old sign node and build a flat 3D text environment sign in its
## place, keeping the node name tests and callers expect.
func _replace_env_sign(node_name: String, sign_id: String, pos: Vector3, yaw: float, letter_height: float, color: Color, with_light: bool = false) -> Node3D:
	var old := get_node_or_null(node_name)
	if old != null:
		remove_child(old)
		old.queue_free()
	var created := EnvSign.make(self, sign_id, pos, yaw, letter_height, color, with_light)
	if created != null:
		created.name = node_name
	return created


## Remove an old sign node and build a flat 3D text sign with any text in its
## place (used for the rolled two-word shop names).
func _replace_name_sign(node_name: String, text: String, pos: Vector3, yaw: float, letter_height: float, color: Color, with_light: bool = false, max_width: float = 0.0, max_height: float = 0.0) -> Node3D:
	var old := get_node_or_null(node_name)
	if old != null:
		remove_child(old)
		old.queue_free()
	return EnvSign.make_text(self, node_name, text, pos, yaw, letter_height, color, with_light, max_width, max_height)


## Usable width of the shop cell's back-wall name sign box (metres): inside
## the side walls with a 1 m margin so long rolled names never touch a wall.
func _cell_sign_max_width() -> float:
	var room_w := _room_size.x if _room_size != Vector3.ZERO else float(size_in_voxels.x) * voxel_scale.x
	return maxf(2.4, room_w - RoomGeometry.WALL_T * 2.0 - CELL_SIGN_WIDTH_MARGIN)


## MallComplex calls this after it picks a shop cell's rolled two-word store
## name and theme: swap the placeholder sign for the store's own flat 3D text
## name sign in the store's trim colour.
func set_cell_sign(store_name: String, wave_number: int, theme: Dictionary) -> void:
	if room_kind != "shop" or _room_size == Vector3.ZERO:
		return
	var trim: Color = theme.get("trim", Color("ffd166")) as Color
	var chars := maxi(store_name.length(), 5)
	var letter_h := clampf(9.0 / (float(chars) * 0.88), 0.4, 0.62)
	_replace_name_sign("CellSign", store_name, Vector3(0.0, _room_base_y + CELL_SIGN_POS_Y, -_room_size.z * 0.5 + RoomGeometry.WALL_T + 0.22), 0.0, letter_h, trim, true, _cell_sign_max_width(), CELL_SIGN_MAX_HEIGHT)


func _build_elevator_shaft(size: Vector3, base_y: float) -> void:
	# Decorative corner posts; the mall shell builds the real shaft rails,
	# platform and floor gates.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			GameVisuals.box(self, Vector3(0.35, size.y, 0.35), Vector3(sx * (size.x * 0.5 - 0.3), 0.0, sz * (size.z * 0.5 - 0.4)), Color("64748b"), Vector3.ZERO, "ElevatorPost")


# -- Store dressing and walkway decor -------------------------------------------

## Theme one combat shop cell: storefront colours, striped awning, glowing
## name plate, shelves stocked with the store's goods. Called by MallComplex
## after it picks the store name; safe to call once per room.
func dress_store(store_name: String, theme: Dictionary) -> void:
	if _dressed_store or room_kind != "shop" or _room_size == Vector3.ZERO:
		return
	_dressed_store = true
	var size := _room_size
	var base_y := _room_base_y
	var wall_in := RoomGeometry.WALL_T
	var accent: Color = theme.get("accent", Color("e63946")) as Color
	var trim: Color = theme.get("trim", Color("ffd166")) as Color
	var wall: Color = theme.get("wall", Color("dbeafe")) as Color
	var kind := str(theme.get("kind", "gifts"))
	# Coloured wainscot along the side walls and front wall.
	for side: float in [-1.0, 1.0]:
		_decor_box(self, Vector3(0.1, 1.15, size.z - 2.2), Vector3(side * (size.x * 0.5 - wall_in - 0.18), base_y + 0.62, 0.0), wall, "StoreWainscot")
	_decor_box(self, Vector3(size.x - 2.4, 1.15, 0.14), Vector3(0.0, base_y + 0.6, size.z * 0.5 - wall_in - 0.22), wall, "StoreFrontPanel")
	# Themed striped awning over the display window.
	var win_x := size.x * 0.18
	for i in 6:
		_decor_box(self, Vector3(0.94, 0.16, 1.06), Vector3(win_x - 2.5 + float(i) * 1.0, base_y + 3.03, size.z * 0.5 - wall_in - 0.56), accent if i % 2 == 0 else trim, "StoreAwning")
	# Glowing header band above the window.
	var header := _decor_box(self, Vector3(6.2, 0.16, 0.12), Vector3(win_x, base_y + 3.2, size.z * 0.5 - wall_in - 0.34), trim, "StoreHeaderGlow")
	header.material_override = GameVisuals.mat(trim, 0.35, 1.6)
	_stock_store(kind, size, base_y, accent, trim)
	# Solid shop fixtures from the mall prop library: stocked shelves against
	# the side walls, display tables, a window mannequin, a clothes rack and a
	# themed centre piece, all clear of the centre walkway and the door.
	var half_w := size.x * 0.5
	var half_d := size.z * 0.5
	var wall_x := half_w - wall_in - 0.36
	for side: float in [-1.0, 1.0]:
		MallPropLibrary.spawn(self, "shop_shelf", Vector3(side * wall_x, base_y, 1.4), side * PI * 0.5)
	MallPropLibrary.spawn(self, "shop_display_table", Vector3(-half_w * 0.42, base_y, 3.2), 0.0)
	MallPropLibrary.spawn(self, "shop_mannequin", Vector3(half_w * 0.34, base_y, half_d - 2.0), PI)
	MallPropLibrary.spawn(self, "shop_rack", Vector3(half_w - wall_in - 0.42, base_y, 5.6), PI * 0.5)
	MallPropLibrary.spawn(self, "mall_bin", Vector3(half_w - 2.4, base_y, half_d - 1.4), 0.0)
	match kind:
		"arcade":
			for i in 3:
				MallPropLibrary.spawn(self, "mall_arcade", Vector3(-half_w + wall_in + 0.7, base_y, -2.6 + float(i) * 1.3), -PI * 0.5)
		"coffee", "food", "bakery":
			MallPropLibrary.spawn(self, "mall_food_table", Vector3(half_w * 0.42, base_y, 3.2), 0.0)
			MallPropLibrary.spawn(self, "mall_stool", Vector3(half_w * 0.42 + 0.95, base_y, 3.2), 0.0)
			MallPropLibrary.spawn(self, "mall_stool", Vector3(half_w * 0.42 - 0.95, base_y, 3.2), 0.0)
		"gifts", "sweets", "toys":
			MallPropLibrary.spawn(self, "mall_gift_stack", Vector3(half_w * 0.42, base_y, 3.2), 0.4)
		"winter", "sports":
			MallPropLibrary.spawn(self, "shop_rack", Vector3(-half_w * 0.44, base_y, 6.2), -PI * 0.5)
		"books":
			MallPropLibrary.spawn(self, "shop_shelf", Vector3(half_w * 0.42, base_y, 6.4), PI)


## Stock one shop cell with merchandise for its store kind.
func _stock_store(kind: String, size: Vector3, base_y: float, accent: Color, trim: Color) -> void:
	var wall_in := RoomGeometry.WALL_T
	var palette := _stock_palette(kind)
	# Back wall shelf tops, either side of the door.
	var shelf_z := -size.z * 0.5 + wall_in + 0.45
	for i in 10:
		var bx := (-10.4 + float(i) * 2.0) if i < 5 else (2.4 + float(i - 5) * 2.0)
		_stock_item(kind, Vector3(bx, base_y + 0.55, shelf_z), i, palette, accent, trim, 0.95)
	# Side shelf boards: 3 rows x 4 items per side.
	for side: float in [-1.0, 1.0]:
		var sx := side * (size.x * 0.5 - wall_in - 0.72)
		for row in 3:
			var board_top := base_y + [0.985, 1.685, 2.285][row] as float
			for k in 4:
				_stock_item(kind, Vector3(sx, board_top, -size.z * 0.5 + 2.2 + float(k) * 1.35), row * 4 + k, palette, accent, trim, 0.72)
	# Display window pieces on the front shelf.
	var win_z := size.z * 0.5 - wall_in - 0.62
	for i in 3:
		_stock_item(kind, Vector3(size.x * 0.18 - 1.6 + float(i) * 1.6, base_y + 0.86, win_z), i + 3, palette, accent, trim, 1.3)
	# Checkout counter items.
	var counter_z := size.z * 0.5 - 2.6
	_stock_item(kind, Vector3(-size.x * 0.5 + 2.6, base_y + 1.06, counter_z), 1, palette, accent, trim, 0.6)
	_stock_item(kind, Vector3(-size.x * 0.5 + 3.6, base_y + 1.06, counter_z), 2, palette, accent, trim, 0.6)
	# Store-specific centrepiece run along the bottom of the shelf.
	_stock_item(kind, Vector3(size.x * 0.18 - 1.6, base_y + 0.86, size.z * 0.5 - wall_in - 0.9), 5, palette, accent, trim, 1.5)


func _stock_palette(kind: String) -> Array:
	match kind:
		"toys":
			return [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff"), Color("ff9f1c")]
		"bakery":
			return [Color("f4a261"), Color("e9c46a"), Color("d96c4f"), Color("f6bd60"), Color("c98a4b")]
		"books":
			return [Color("1d4ed8"), Color("b5172b"), Color("2a9d8f"), Color("9b5de5"), Color("ff9f1c"), Color("3f6212")]
		"sports":
			return [Color("ef476f"), Color("2ec4b6"), Color("ffd166"), Color("3a86ff"), Color("ff9f1c")]
		"sweets":
			return [Color("ff70a6"), Color("ffd166"), Color("9fd8ff"), Color("b9fbc0"), Color("c4b5fd")]
		"coffee":
			return [Color("fff7ed"), Color("c98a4b"), Color("8c5a3c"), Color("f4a261"), Color("e9c46a")]
		"winter":
			return [Color("3a86ff"), Color("e63946"), Color("2a9d8f"), Color("6d28d9"), Color("f59e0b")]
		"arcade":
			return [Color("7c5cff"), Color("2ec4b6"), Color("ef476f"), Color("ffd166"), Color("3a86ff")]
		"food":
			return [Color("e63946"), Color("ffd166"), Color("2a9d8f"), Color("f4a261"), Color("fff7ed")]
	return [Color("e63946"), Color("ffd166"), Color("2ec4b6"), Color("9fd8ff"), Color("c4b5fd")]


## One piece of merchandise. `bottom` is the resting point on the shelf.
func _stock_item(kind: String, bottom: Vector3, index: int, palette: Array, accent: Color, trim: Color, s: float = 1.0) -> void:
	var col: Color = palette[index % palette.size()] as Color
	var root := Node3D.new()
	root.name = "Merch_" + kind
	root.position = bottom
	add_child(root)
	match kind:
		"bakery":
			if index % 3 == 0:
				_decor_box(root, Vector3(0.44, 0.28, 0.3) * s, Vector3(0.0, 0.14 * s, 0.0), col, "Loaf")
			elif index % 3 == 1:
				_decor_cyl(root, 0.22 * s, 0.24 * s, 0.24 * s, Vector3(0.0, 0.12 * s, 0.0), Color("fff7ed"), "Cake")
				_decor_sphere(root, 0.07 * s, Vector3(0.0, 0.28 * s, 0.0), Color("e63946"), Vector3.ONE, "Cherry")
			else:
				_decor_sphere(root, 0.17 * s, Vector3(0.0, 0.16 * s, 0.0), col, Vector3(1.15, 0.85, 1.0), "Bun")
		"books":
			for b in 3:
				_decor_box(root, Vector3(0.1, 0.4, 0.28) * s, Vector3(-0.14 * s + float(b) * 0.14 * s, 0.2 * s, 0.0), palette[(index + b) % palette.size()] as Color, "Book")
		"gifts":
			_decor_box(root, Vector3(0.36, 0.34, 0.34) * s, Vector3(0.0, 0.17 * s, 0.0), col, "GiftBox")
			_decor_box(root, Vector3(0.38, 0.08, 0.08) * s, Vector3(0.0, 0.17 * s, 0.0), trim, "GiftRibbon")
			_decor_box(root, Vector3(0.08, 0.36, 0.08) * s, Vector3(0.0, 0.17 * s, 0.0), trim, "GiftRibbon")
		"sports":
			if index % 3 == 2:
				_decor_cyl(root, 0.04 * s, 0.18 * s, 0.34 * s, Vector3(0.0, 0.17 * s, 0.0), col, "Cone")
			else:
				_decor_sphere(root, 0.18 * s, Vector3(0.0, 0.18 * s, 0.0), col, Vector3.ONE, "Ball")
				_decor_box(root, Vector3(0.2, 0.05, 0.2) * s, Vector3(0.0, 0.01 * s, 0.0), trim, "BallBase")
		"sweets":
			if index % 2 == 0:
				_decor_cyl(root, 0.15 * s, 0.15 * s, 0.36 * s, Vector3(0.0, 0.18 * s, 0.0), Color("e0f2fe"), "CandyJar")
				for c in 3:
					_decor_sphere(root, 0.05 * s, Vector3(-0.05 * s + float(c) * 0.05 * s, 0.08 * s + float(c) * 0.06 * s, 0.11 * s), col, Vector3.ONE, "Candy")
			else:
				_decor_cyl(root, 0.025 * s, 0.025 * s, 0.26 * s, Vector3(0.0, 0.13 * s, 0.0), Color("fff7ed"), "LollipopStick")
				_decor_sphere(root, 0.15 * s, Vector3(0.0, 0.34 * s, 0.0), col, Vector3.ONE, "Lollipop")
		"coffee":
			if index % 2 == 0:
				_decor_cyl(root, 0.15 * s, 0.11 * s, 0.28 * s, Vector3(0.0, 0.14 * s, 0.0), col, "CoffeeCup")
				_decor_cyl(root, 0.159 * s, 0.159 * s, 0.06 * s, Vector3(0.0, 0.24 * s, 0.0), Color("8c5a3c"), "CupSleeve")
			else:
				_decor_box(root, Vector3(0.4, 0.18, 0.28) * s, Vector3(0.0, 0.09 * s, 0.0), col, "Pastry")
		"winter":
			for w in 2:
				_decor_box(root, Vector3(0.42, 0.12, 0.32) * s, Vector3(0.0, 0.07 * s + float(w) * 0.13 * s, 0.0), col if w == 0 else accent, "FoldedKnit")
		"arcade":
			_decor_box(root, Vector3(0.36, 0.44, 0.28) * s, Vector3(0.0, 0.22 * s, 0.0), col.darkened(0.35), "ArcadeCabinet")
			var screen := _decor_box(root, Vector3(0.26, 0.16, 0.03) * s, Vector3(0.0, 0.3 * s, 0.145 * s), col, "ArcadeScreen")
			screen.material_override = GameVisuals.mat(col, 0.3, 1.6)
		"food":
			_decor_box(root, Vector3(0.4, 0.08, 0.3) * s, Vector3(0.0, 0.04 * s, 0.0), Color("cbd5e1"), "Tray")
			_decor_cyl(root, 0.1 * s, 0.08 * s, 0.18 * s, Vector3(0.0, 0.17 * s, 0.0), col, "FoodCup")
		"toys":
			if index % 4 == 3:
				_decor_sphere(root, 0.17 * s, Vector3(0.0, 0.17 * s, 0.0), col, Vector3.ONE, "ToyBall")
			else:
				_decor_box(root, Vector3(0.36, 0.32, 0.3) * s, Vector3(0.0, 0.16 * s, 0.0), col, "ToyBlock")
				_decor_box(root, Vector3(0.38, 0.06, 0.32) * s, Vector3(0.0, 0.2 * s, 0.0), trim, "ToyStripe")
		_:
			_decor_box(root, Vector3(0.34, 0.3, 0.3) * s, Vector3(0.0, 0.15 * s, 0.0), col, "StoreItem")


func _decor_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, name_hint: String = "StoreDecor", rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := GameVisuals.box(parent, size, pos, color, rot_deg, name_hint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _decor_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, pos: Vector3, color: Color, name_hint: String = "StoreDecor") -> MeshInstance3D:
	var mi := GameVisuals.cylinder(parent, top_r, bot_r, height, pos, color, Vector3.ZERO, name_hint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _decor_sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, scale: Vector3 = Vector3.ONE, name_hint: String = "StoreDecor") -> MeshInstance3D:
	var mi := GameVisuals.sphere(parent, radius, pos, color, scale, name_hint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Small round food-court table with two stools.
func _food_court_table(pos: Vector3, color: Color) -> void:
	var root := Node3D.new()
	root.name = "FoodCourtTable"
	root.position = pos
	add_child(root)
	_decor_cyl(root, 0.82, 0.82, 0.09, Vector3(0.0, 0.8, 0.0), Color("f1e3d3"), "TableTop")
	_decor_cyl(root, 0.06, 0.06, 0.76, Vector3(0.0, 0.38, 0.0), color, "TableLeg")
	_decor_cyl(root, 0.36, 0.42, 0.05, Vector3(0.0, 0.025, 0.0), color.darkened(0.2), "TableBase")
	for side: float in [-1.0, 1.0]:
		_decor_cyl(root, 0.28, 0.28, 0.08, Vector3(side * 1.15, 0.46, 0.0), Color("e63946") if side < 0.0 else Color("2ec4b6"), "StoolSeat")
		_decor_cyl(root, 0.05, 0.05, 0.42, Vector3(side * 1.15, 0.21, 0.0), color.darkened(0.25), "StoolLeg")
	_decor_cyl(root, 0.09, 0.07, 0.2, Vector3(0.22, 0.95, 0.15), Color("fff7ed"), "TableCup")


## Decorative planter with a snow-dusted shrub.
func _planter(parent: Node3D, pos: Vector3, foliage: Color) -> void:
	var root := Node3D.new()
	root.name = "MallPlanter"
	root.position = pos
	parent.add_child(root)
	if MallPropLibrary.has("mall_planter"):
		var planter_model := MallPropLibrary.spawn(root, "mall_planter", Vector3.ZERO, 0.0)
		if planter_model != null:
			return
	_decor_box(root, Vector3(0.95, 0.62, 0.95), Vector3(0.0, 0.31, 0.0), Color("8c6a4f"), "PlanterBox")
	_decor_box(root, Vector3(1.02, 0.1, 1.02), Vector3(0.0, 0.64, 0.0), Color("c7b299"), "PlanterRim")
	_decor_sphere(root, 0.46, Vector3(0.0, 0.98, 0.0), foliage, Vector3(1.0, 1.1, 1.0), "Shrub")
	_decor_sphere(root, 0.34, Vector3(0.24, 1.24, 0.1), foliage.lightened(0.08), Vector3.ONE, "Shrub")
	_decor_sphere(root, 0.27, Vector3(-0.2, 1.18, -0.16), Color("f6faff"), Vector3(1.0, 0.5, 1.0), "PlanterSnow")


## Stack of wrapped gifts with ribbons.
func _gift_stack(parent: Node3D, pos: Vector3, variant: int) -> void:
	var colors: Array[Color] = [Color("e63946"), Color("2ec4b6"), Color("ffd166"), Color("7c5cff"), Color("ff9f1c"), Color("3a86ff")]
	var root := Node3D.new()
	root.name = "GiftDisplay"
	root.position = pos
	parent.add_child(root)
	if MallPropLibrary.has("mall_gift_stack"):
		var gift_model := MallPropLibrary.spawn(root, "mall_gift_stack", Vector3.ZERO, float(variant % 4) * PI * 0.5)
		if gift_model != null:
			return
	var sizes: Array[Vector3] = [Vector3(0.85, 0.7, 0.85), Vector3(0.6, 0.5, 0.6), Vector3(0.42, 0.36, 0.42)]
	var stack_y := 0.0
	for i in sizes.size():
		var sz: Vector3 = sizes[i]
		var col := colors[posmod(variant + i, colors.size())] as Color
		var off := Vector3(0.08 * float(i), stack_y + sz.y * 0.5, -0.04 * float(i))
		stack_y += sz.y
		_decor_box(root, sz, off, col, "GiftBox")
		var ribbon := Color("fff7ed") if col != Color("ffd166") else Color("c1121f")
		_decor_box(root, Vector3(sz.x + 0.03, 0.07, 0.09), off, ribbon, "GiftRibbon")
		_decor_box(root, Vector3(0.09, sz.y + 0.03, 0.09), off, ribbon, "GiftRibbon")


## Row of small emissive fairy-light bulbs along X (or Z when `along_z`).
func _string_lights(parent: Node3D, half_extent: float, y: float, fixed: float, count: int, color: Color, along_z: bool = false) -> void:
	var mat := GameVisuals.mat(color, 0.35, 2.2)
	for i in count:
		var t := -half_extent + 2.0 * half_extent * (float(i) / float(maxi(1, count - 1)))
		var pos := Vector3(fixed, y + 0.07 * sin(float(i) * 1.7), t) if along_z else Vector3(t, y + 0.07 * sin(float(i) * 1.7), fixed)
		var bulb := GameVisuals.sphere(parent, 0.09, pos, color, Vector3.ONE, "FairyLight")
		bulb.material_override = mat
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
