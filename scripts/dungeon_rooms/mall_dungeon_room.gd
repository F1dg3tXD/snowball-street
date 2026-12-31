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

var _built := false


func _ready() -> void:
	super._ready()
	_build()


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


func room_size() -> Vector3:
	return Vector3(size_in_voxels) * voxel_scale


func _build() -> void:
	if _built:
		return
	_built = true
	var size := room_size()
	var base_y := -size.y * 0.5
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
	GameVisuals.box(self, Vector3(5.0, 0.06, 2.6), Vector3(0.0, base_y + FLOOR_THICKNESS + 0.015, size.z * 0.5 - 2.2), Color("8c2f39"), Vector3.ZERO, "WelcomeMat")
	GameVisuals.box(self, Vector3(2.2, 0.14, 4.6), Vector3(-size.x * 0.5 + 2.0, base_y + 0.35, 1.0), Color("8c6a4f"), Vector3.ZERO, "LobbyBench")
	GameVisuals.box(self, Vector3(2.2, 0.16, 4.6), Vector3(size.x * 0.5 - 2.0, base_y + 0.35, 1.0), Color("8c6a4f"), Vector3.ZERO, "LobbyBench")
	var sign := Label3D.new()
	sign.name = "MallDirectory"
	sign.text = "SNOWBALL MALL  •  FLOOR 1 SHOPS  •  STEPS + ESCALATORS + ELEVATOR"
	sign.font_size = 40
	sign.pixel_size = 0.006
	sign.outline_size = 12
	sign.modulate = Color("ffd166")
	sign.outline_modulate = Color("0b1730")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0.0, base_y + 3.4, -size.z * 0.5 + 1.0)
	add_child(sign)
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
	# Wall trim and snow globes/shelf displays so a cell reads as a shop.
	GameVisuals.box(self, Vector3(size.x - 3.0, 0.5, 0.6), Vector3(0.0, base_y + 0.25, -size.z * 0.5 + 1.0), Color("cbd5e1"), Vector3.ZERO, "ShopShelf")
	for side: float in [-1.0, 1.0]:
		GameVisuals.box(self, Vector3(0.6, 2.4, 4.2), Vector3(side * (size.x * 0.5 - 1.2), base_y + 1.2, -size.z * 0.5 + 3.2), Color("cbd5e1"), Vector3.ZERO, "ShopShelf")
		GameVisuals.box(self, Vector3(0.75, 0.5, 4.4), Vector3(side * (size.x * 0.5 - 1.2), base_y + 2.45, -size.z * 0.5 + 3.2), Color("8c2f39"), Vector3.ZERO, "ShopShelfTrim")
		GameVisuals.sphere(self, 0.38, Vector3(side * (size.x * 0.5 - 1.0), base_y + 2.95, -size.z * 0.5 + 3.2), Color("9fd8ff"), Vector3.ONE, "SnowGlobe")
	var sign := Label3D.new()
	sign.name = "CellSign"
	sign.text = "SHOP"
	sign.font_size = 52
	sign.pixel_size = 0.0075
	sign.outline_size = 14
	sign.modulate = Color("ffffff")
	sign.outline_modulate = Color("0b1730")
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0.0, base_y + 3.2, 0.0)
	add_child(sign)


func _build_upgrade_shop(size: Vector3, base_y: float) -> void:
	var openings := RoomGeometry.door_openings(self, DOOR_GAP, RoomGeometry.DOOR_H)
	RoomGeometry.build_walls_with_openings(self, size, base_y, ROOM_WALL_HEIGHT, _wall_color(), openings)
	_inner_floor(size, base_y, Color("fff3e0"), "ShopFloor")
	GameVisuals.box(self, Vector3(4.0, 0.95, 1.5), Vector3(0.0, base_y + 0.48, -2.0), Color("7c3f2c"), Vector3.ZERO, "ShopCounter")
	GameVisuals.box(self, Vector3(4.2, 0.12, 1.7), Vector3(0.0, base_y + 1.0, -2.0), Color("ffd166"), Vector3.ZERO, "ShopCounterTop")
	GameVisuals.box(self, Vector3(4.8, 0.16, 2.6), Vector3(0.0, base_y + 2.7, -2.0), Color("c1121f"), Vector3.ZERO, "ShopAwning")
	var clerk := Node3D.new()
	clerk.name = "ShopClerk"
	clerk.position = Vector3(0.0, base_y, -3.2)
	add_child(clerk)
	GameVisuals.box(clerk, Vector3(0.7, 1.2, 0.5), Vector3(0.0, 0.6, 0.0), Color("2f6b4f"))
	GameVisuals.sphere(clerk, 0.32, Vector3(0.0, 1.42, 0.0), Color("f6c8a8"))
	var hat := GameVisuals.box(clerk, Vector3(0.72, 0.2, 0.72), Vector3(0.0, 1.78, 0.0), Color("c1121f"))
	hat.name = "ClerkHat"
	var card_stack := GameVisuals.box(clerk, Vector3(0.5, 0.45, 0.22), Vector3(1.3, 1.28, 0.0), Color("9fd8ff"))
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
	sign.position = Vector3(0.0, base_y + 2.5, -2.0)
	add_child(sign)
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
	GameVisuals.box(self, Vector3(6.0, 0.25, 6.0), Vector3(0.0, base_y + 0.16, 0.0), Color("7f1d1d"), Vector3.ZERO, "BossStage")
	for side: float in [-1.0, 1.0]:
		GameVisuals.box(self, Vector3(0.45, 4.4, 0.45), Vector3(side * 12.0, base_y + 2.2, 3.0), Color("c1121f"), Vector3.ZERO, "CandyPillar")
		GameVisuals.box(self, Vector3(0.7, 0.3, 0.7), Vector3(side * 12.0, base_y + 4.55, 3.0), Color("ffffff"), Vector3.ZERO, "CandyPillarCap")
	var label := Label3D.new()
	label.name = "BossRoomSign"
	label.text = "SANTA'S GROTTO"
	label.font_size = 70
	label.pixel_size = 0.01
	label.outline_size = 18
	label.modulate = Color("ffd166")
	label.outline_modulate = Color("5a0d12")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, base_y + 4.8, 0.0)
	add_child(label)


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
	var label := Label3D.new()
	label.name = "EscalatorSign" if is_escalator else "StairSign"
	label.text = "ESCALATOR  ▲" if is_escalator else "STAIRS  ▲"
	label.font_size = 42
	label.pixel_size = 0.007
	label.outline_size = 12
	label.modulate = Color("38bdf8") if is_escalator else Color("ffd166")
	label.outline_modulate = Color("0b1730")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, base_y + 3.6, size.z * 0.5 - 1.5)
	add_child(label)


func _build_elevator_shaft(size: Vector3, base_y: float) -> void:
	# Decorative corner posts; the mall shell builds the real shaft rails,
	# platform and floor gates.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			GameVisuals.box(self, Vector3(0.35, size.y, 0.35), Vector3(sx * (size.x * 0.5 - 0.3), 0.0, sz * (size.z * 0.5 - 0.4)), Color("64748b"), Vector3.ZERO, "ElevatorPost")
