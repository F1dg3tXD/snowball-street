class_name StreetWorld
extends Node3D
## Endless, streamed lane for the selected map. Ground, road and sidewalks are
## long single meshes; scenery, center markings and cover objects are generated
## in 16 m segments ahead of the player and despawned once well behind.
## Call configure(map_id) before adding the world to the tree to pick the map.
##
## Cover objects join the "cover" group so the player can detect cover
## protection and snowballs can collide with them through physics layer 1.

signal cover_destroyed(cover: Cover, pos: Vector3)

const SEGMENT_LEN := 16.0
const FIRST_SEG_CENTER := 4.0
const BASE_SEED := 20261227
const X_LIMIT := 6.4
const SCENERY_X := 12.9
const LAMP_X := 6.65
const SNOW_WHITE := Color("f6faff")


var map_id := "street"
var config: Dictionary = {}

var _segments: Dictionary = {}
var _next_index := 0
var _rng := RandomNumberGenerator.new()
var _cover_positions: Array[Vector3] = []
var _root_built := false


## Choose the map before the world enters the tree.
func configure(id: String) -> void:
	map_id = GameMaps.normalize(id)
	config = GameMaps.get_map(map_id)


func _ready() -> void:
	if config.is_empty():
		configure(map_id)
	_build_static_world()


func reset_stream() -> void:
	# Remove the old street immediately so old covers cannot grant protection.
	for idx: Variant in _segments.keys():
		var seg: Node3D = _segments[idx]
		for child: Node in seg.get_children():
			var cover := child as Cover
			if cover != null:
				cover.deactivate()
		seg.queue_free()
	_segments.clear()
	_cover_positions.clear()
	_next_index = 0
	_rng.seed = BASE_SEED
	update_stream(Player.START_POS.z)


func update_stream(player_z: float, lookahead: float = 150.0, behind: float = 36.0) -> void:
	var front_limit := player_z - lookahead
	while _segment_center(_next_index) >= front_limit:
		_build_segment(_next_index)
		_next_index += 1

	var to_remove: Array[int] = []
	for idx: Variant in _segments.keys():
		if _segment_center(int(idx)) > player_z + behind:
			to_remove.append(int(idx))
	for idx: int in to_remove:
		var seg: Node3D = _segments[idx]
		for child: Node in seg.get_children():
			var cover := child as Cover
			if cover != null:
				cover.deactivate()
		seg.queue_free()
		_segments.erase(idx)


func alive_cover_count() -> int:
	var count := 0
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover != null and cover.is_alive():
			count += 1
	return count


func _segment_center(index: int) -> float:
	return FIRST_SEG_CENTER - SEGMENT_LEN * float(index)


func _cfg_color(key: String, fallback: Color) -> Color:
	return GameMaps.color_of(config, key, fallback)


func _cfg_float(key: String, fallback: float) -> float:
	return GameMaps.float_of(config, key, fallback)


func _build_static_world() -> void:
	if _root_built:
		return
	_root_built = true

	# Very long base strip (spans z = +200 to z = -19800) so the street never
	# runs out of ground even on a marathon run; segments stream scenery, center
	# markings and cover above it.
	var far_len := 20000.0
	var far_mid := -9800.0
	var ground_color := _cfg_color("ground", Color("eef6ff"))
	var road_color := _cfg_color("road", Color("b6c8dd"))
	var sidewalk_color := _cfg_color("sidewalk", Color("e6edf5"))
	var curb_color := _cfg_color("curb", Color("a3b4c8"))
	var edge_color := _cfg_color("edge_line", Color("f8fbff"))
	var road_width := _cfg_float("center_width", 10.0)

	var ground := MeshInstance3D.new()
	ground.name = "SnowGround"
	var pm := PlaneMesh.new()
	pm.size = Vector2(160.0, far_len)
	pm.material = GameVisuals.mat(ground_color, 0.97)
	ground.mesh = pm
	ground.position = Vector3(0.0, -0.04, far_mid)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# Solid snow surface on the world layer (layer 1): ragdolls land, bounce and
	# slide on it, and snowballs stop on it. The top face sits at y = 0, the
	# level the kid feet stand on; the snowy plane is sunk 4 cm below it.
	var ground_body := StaticBody3D.new()
	ground_body.name = "Ground"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(160.0, 1.0, far_len)
	var ground_col := CollisionShape3D.new()
	ground_col.name = "GroundShape"
	ground_col.shape = ground_shape
	ground_col.position = Vector3(0.0, -0.5, far_mid)
	ground_body.add_child(ground_col)
	add_child(ground_body)

	GameVisuals.box(self, Vector3(road_width, 0.06, far_len), Vector3(0.0, -0.035, far_mid), road_color, Vector3.ZERO, "Road")
	if bool(config.get("tracks", false)):
		# Subtle slushy tyre tracks.
		var track_color := _cfg_color("track", Color("a7b9ce"))
		GameVisuals.box(self, Vector3(0.85, 0.015, far_len), Vector3(-2.35, -0.004, far_mid), track_color, Vector3.ZERO, "TrackL")
		GameVisuals.box(self, Vector3(0.85, 0.015, far_len), Vector3(2.35, -0.004, far_mid), track_color, Vector3.ZERO, "TrackR")

	# Sidewalks and curbs on both sides.
	for side: float in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		GameVisuals.box(self, Vector3(2.35, 0.14, far_len), Vector3(side * 6.175, -0.075, far_mid), sidewalk_color, Vector3.ZERO, "Sidewalk" + tag)
		GameVisuals.box(self, Vector3(0.22, 0.16, far_len), Vector3(side * 5.06, -0.07, far_mid), curb_color, Vector3.ZERO, "Curb" + tag)
		GameVisuals.box(self, Vector3(0.13, 0.02, far_len), Vector3(side * 4.58, 0.002, far_mid), edge_color, Vector3.ZERO, "EdgeLine" + tag)


func _build_segment(index: int) -> void:
	var center_z := _segment_center(index)
	var seg := Node3D.new()
	seg.name = "Segment_%02d" % index
	seg.position = Vector3(0.0, 0.0, center_z)
	add_child(seg)
	_segments[index] = seg

	_build_center_marks(seg, index)

	match str(config.get("scenery", "street")):
		"park":
			_build_park_scenery(seg, index)
		"plaza":
			_build_plaza_scenery(seg, index)
		_:
			_build_street_scenery(seg)

	_place_covers(seg, index, center_z)
	_apply_scenery_ranges(seg)


## Distance culling: scenery fades out past 80 m from the camera (gone by
## 95 m) while the lane stays streamed 150 m ahead. With frustum culling and
## the house occluders this keeps the drawn instance count low on weak GPUs.
func _apply_scenery_ranges(seg: Node3D) -> void:
	for node: Node in seg.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if gi == null:
			continue
		gi.visibility_range_end = 95.0
		gi.visibility_range_end_margin = 15.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _build_center_marks(seg: Node3D, index: int) -> void:
	match str(config.get("center_style", "dashes")):
		"ice":
			# Frozen park trail: a glassy ice ribbon with pale sparkle chips.
			var ice := GameVisuals.box(seg, Vector3(1.9, 0.014, 15.4), Vector3(0.0, -0.004, 0.0), Color("d6eef8"), Vector3.ZERO, "IceRibbon")
			ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in 5:
				var chip_z := -6.4 + float(i) * 3.2 + _rng.randf_range(-0.5, 0.5)
				var chip := GameVisuals.box(seg, Vector3(_rng.randf_range(0.3, 0.7), 0.016, _rng.randf_range(0.3, 0.9)), Vector3(_rng.randf_range(-0.45, 0.45), -0.002, chip_z), Color("eaf7fd"), Vector3(0.0, _rng.randf_range(-30.0, 30.0), 0.0), "IceChip")
				chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"pavers":
			# Festival plaza: warm stone tiles in two alternating tones.
			for row in 8:
				for col in 2:
					var px := -1.32 + float(col) * 2.64
					var pz := -6.9 + float(row) * 1.86 + 0.8
					var tone := Color("cfa98c") if (row + col + index) % 2 == 0 else Color("d9b99b")
					var tile := GameVisuals.box(seg, Vector3(2.5, 0.012, 1.72), Vector3(px, -0.003, pz), tone, Vector3.ZERO, "Paver")
					tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_:
			# Street: yellow lane dashes down the middle of the road.
			var dash_color := _cfg_color("lane_dash", Color("ffd166"))
			for dz: float in [-6.0, -2.0, 2.0, 6.0]:
				var dash := GameVisuals.box(seg, Vector3(0.22, 0.02, 1.55), Vector3(0.0, 0.003, dz), dash_color, Vector3.ZERO, "LaneDash")
				dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# -- Scenery builders ---------------------------------------------------------

func _build_street_scenery(seg: Node3D) -> void:
	# Houses, driveways and snowy pine trees on both sides.
	for side: float in [-1.0, 1.0]:
		var house_z := _rng.randf_range(-1.2, 1.2)
		var wall_index := _rng.randi() % MapProps.HOUSE_WALLS.size()
		var roof_index := _rng.randi() % MapProps.HOUSE_ROOFS.size()
		var house := MapProps.build_house(wall_index, roof_index)
		house.name = "House_L" if side < 0.0 else "House_R"
		house.position = Vector3(side * (SCENERY_X + _rng.randf_range(-0.3, 0.5)), 0.0, house_z)
		house.rotation.y = side * PI * 0.5
		seg.add_child(house)

		# Driveway slab from the sidewalk toward the house.
		GameVisuals.box(seg, Vector3(3.0, 0.035, 2.3), Vector3(side * 8.9, -0.012, house_z - 0.4), Color("d6e0ec"), Vector3.ZERO, "Driveway")

		# Two snowy pines per side per segment.
		for t in 2:
			var tree_z := (-5.3 if t == 0 else 5.4) + _rng.randf_range(-0.5, 0.5)
			var tree_x := side * _rng.randf_range(9.3, 10.4)
			var tree := MapProps.build_tree(_rng.randf_range(0.82, 1.08))
			tree.position = Vector3(tree_x, 0.0, tree_z)
			seg.add_child(tree)

		# A little snow mound in the yard.
		var mound := GameVisuals.sphere(seg, 0.55, Vector3(side * _rng.randf_range(8.3, 9.0), 0.12, _rng.randf_range(-6.8, 6.8)), SNOW_WHITE, Vector3(1.2, 0.42, 1.0), "YardSnowMound")
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_park_scenery(seg: Node3D, index: int) -> void:
	for side: float in [-1.0, 1.0]:
		# Pine forest rows.
		for t in 3:
			var tree_z := -5.4 + float(t) * 5.4 + _rng.randf_range(-0.7, 0.7)
			var tree_x := side * _rng.randf_range(8.3, 11.0)
			var tree := MapProps.build_tree(_rng.randf_range(0.9, 1.35))
			tree.position = Vector3(tree_x, 0.0, tree_z)
			seg.add_child(tree)

		# A lamp post on the sidewalk edge.
		var lamp := MapProps.build_lamp(Color("ffd98a"))
		lamp.position = Vector3(side * LAMP_X, 0.0, _rng.randf_range(-4.5, 4.5))
		lamp.rotation.y = side * PI * 0.5
		seg.add_child(lamp)

		# Frozen pond every third segment on alternating sides.
		if (index + (0 if side < 0.0 else 1)) % 3 == 0:
			var pond_x := side * _rng.randf_range(10.4, 11.4)
			var pond_z := _rng.randf_range(-4.0, 4.0)
			var rim := GameVisuals.sphere(seg, 1.0, Vector3(pond_x, 0.02, pond_z), SNOW_WHITE, Vector3(4.6, 0.06, 2.9), "PondSnowRim")
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var pond := GameVisuals.sphere(seg, 1.0, Vector3(pond_x, 0.05, pond_z), Color("a9dcf5"), Vector3(3.9, 0.07, 2.35), "FrozenPond")
			pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var shine := GameVisuals.sphere(seg, 1.0, Vector3(pond_x - 0.5 * side, 0.085, pond_z - 0.4), Color("d8f1fd"), Vector3(1.5, 0.04, 0.5), "PondShine")
			shine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			# Snowman or bush mound in the yard.
			if _rng.randf() < 0.55:
				var snowman := MapProps.build_snowman(_rng.randf_range(0.85, 1.1))
				snowman.position = Vector3(side * _rng.randf_range(8.0, 8.8), 0.0, _rng.randf_range(-6.0, 6.0))
				snowman.rotation.y = _rng.randf_range(-0.6, 0.6) + (0.0 if side > 0.0 else PI)
				seg.add_child(snowman)
			else:
				var mound := GameVisuals.sphere(seg, 0.6, Vector3(side * _rng.randf_range(7.8, 8.6), 0.10, _rng.randf_range(-6.5, 6.5)), SNOW_WHITE, Vector3(1.3, 0.45, 1.1), "BushSnowMound")
				mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var bush := GameVisuals.sphere(seg, 0.42, Vector3(side * _rng.randf_range(7.6, 8.2), 0.28, _rng.randf_range(-6.5, 6.5)), Color("2f9270"), Vector3(1.0, 0.8, 1.0), "SnowyBush")
				bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_plaza_scenery(seg: Node3D, index: int) -> void:
	for side: float in [-1.0, 1.0]:
		# Market stall facing the plaza.
		var stall := MapProps.build_stall(_rng.randi() % MapProps.STALL_AWNINGS.size())
		stall.position = Vector3(side * _rng.randf_range(10.4, 11.2), 0.0, _rng.randf_range(-3.2, 3.2))
		stall.rotation.y = side * PI * 0.5
		seg.add_child(stall)

		# Warm lamp posts near the road.
		var lamp := MapProps.build_lamp(Color("ffc27a"))
		lamp.position = Vector3(side * LAMP_X, 0.0, -4.4 if index % 2 == 0 else 4.4)
		lamp.rotation.y = side * PI * 0.5
		seg.add_child(lamp)

		# Decorative gift towers or a pine on the far side (scenery only, no collision).
		if _rng.randf() < 0.5:
			var gift := MapProps.build_deco_gift(_rng.randi() % 6)
			gift.position = Vector3(side * _rng.randf_range(8.0, 8.7), 0.0, _rng.randf_range(-6.4, 6.4))
			gift.rotation.y = _rng.randf_range(-0.6, 0.6)
			seg.add_child(gift)
			gift.scale = Vector3.ONE * _rng.randf_range(0.8, 1.15)
		else:
			var tree := MapProps.build_tree(_rng.randf_range(0.85, 1.1))
			tree.position = Vector3(side * _rng.randf_range(8.4, 9.4), 0.0, _rng.randf_range(-6.4, 6.4))
			seg.add_child(tree)

		if (index + (0 if side < 0.0 else 1)) % 4 == 0:
			var snowman := MapProps.build_snowman(1.15)
			snowman.position = Vector3(side * _rng.randf_range(7.9, 8.6), 0.0, _rng.randf_range(-6.4, 6.4))
			snowman.rotation.y = 0.0 if side > 0.0 else PI
			seg.add_child(snowman)


# -- Cover placement ----------------------------------------------------------

func _place_covers(seg: Node3D, index: int, center_z: float) -> void:
	if index == 0:
		var opening: Array = []
		match map_id:
			"park":
				opening = [
					[Vector3(1.9, 0.0, 0.0), Cover.Kind.SNOWBANK],
					[Vector3(-2.6, 0.0, -1.0), Cover.Kind.FORT],
					[Vector3(4.2, 0.0, -2.2), Cover.Kind.BENCH],
					[Vector3(-3.8, 0.0, -5.0), Cover.Kind.SNOWBANK],
					[Vector3(2.6, 0.0, -7.2), Cover.Kind.BIN],
				]
			"plaza":
				opening = [
					[Vector3(1.9, 0.0, 0.0), Cover.Kind.SNOWBANK],
					[Vector3(4.2, 0.0, -1.2), Cover.Kind.GIFT],
					[Vector3(-2.8, 0.0, -3.2), Cover.Kind.FORT],
					[Vector3(-3.9, 0.0, -7.5), Cover.Kind.GIFT],
					[Vector3(2.4, 0.0, -6.0), Cover.Kind.BIN],
				]
			_:
				opening = [
					[Vector3(1.9, 0.0, 0.0), Cover.Kind.SNOWBANK],
					[Vector3(4.1, 0.0, -1.2), Cover.Kind.BIN],
					[Vector3(-2.7, 0.0, -3.5), Cover.Kind.SNOWBANK],
					[Vector3(-3.7, 0.0, -8.6), Cover.Kind.CAR],
				]
		for entry: Variant in opening:
			var pair: Array = entry
			var world_pos: Vector3 = pair[0] as Vector3
			var kind: Cover.Kind = pair[1] as Cover.Kind
			_add_cover(seg, center_z, world_pos, kind)
		return

	# Every other segment gets at least one snowbank plus weighted extra cover.
	var extra := int(_cfg_float("extra_covers", 2.0))
	var kinds: Array[Cover.Kind] = [Cover.Kind.SNOWBANK]
	for i in extra:
		kinds.append(_weighted_cover_kind())
	for kind: Cover.Kind in kinds:
		var pos := _pick_cover_pos(center_z)
		if pos.x < 9000.0:
			_add_cover(seg, center_z, pos, kind)
	# One knock-over physics prop per segment most of the time: mobile cover
	# the player can shove, jump on or (with Do U Lift) wear as a shield.
	if _rng.randf() < 0.8:
		var prop := PhysicsProp.new()
		prop.setup(PhysicsProp.Kind.TRASHCAN if _rng.randf() < 0.5 else PhysicsProp.Kind.BOX)
		prop.position = Vector3(_rng.randf_range(-3.6, 3.6), 0.03, _rng.randf_range(-4.2, 4.2))
		seg.add_child(prop)


func _weighted_cover_kind() -> Cover.Kind:
	var weights: Dictionary = config.get("cover_kinds", {})
	var total := 0.0
	for key: Variant in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return Cover.Kind.SNOWBANK
	var roll := _rng.randf() * total
	for key: Variant in weights.keys():
		roll -= float(weights[key])
		if roll <= 0.0:
			return Cover.kind_from_name(str(key))
	return Cover.Kind.SNOWBANK


func _pick_cover_pos(center_z: float) -> Vector3:
	for attempt in 24:
		var x := _rng.randf_range(-4.1, 4.1)
		var local_z := _rng.randf_range(-5.8, 6.2)
		var p := Vector3(x, 0.0, center_z + local_z)
		var ok := true
		for other in _cover_positions:
			if Vector2(p.x - other.x, p.z - other.z).length() < 2.75:
				ok = false
				break
		if ok:
			return p
	return Vector3(9999.0, 0.0, 0.0)


func _add_cover(seg: Node3D, center_z: float, world_pos: Vector3, kind: Cover.Kind) -> Cover:
	var cover := Cover.new()
	cover.kind = kind
	cover.variant = _rng.randi() % 8
	cover.name = "Cover_%s" % Cover.Kind.keys()[kind].capitalize()
	cover.position = Vector3(world_pos.x, 0.0, world_pos.z - center_z)
	seg.add_child(cover)
	cover.destroyed.connect(_on_cover_destroyed)
	_cover_positions.append(world_pos)
	return cover


func _on_cover_destroyed(cover: Cover, pos: Vector3) -> void:
	cover_destroyed.emit(cover, pos)


## Pick a spot near cover, ahead of the player, for a new enemy.
## near_z is the closest (largest) z and far_z the farthest (smallest) z.
func pick_enemy_anchor(rng: RandomNumberGenerator, near_z: float, far_z: float) -> Vector3:
	var candidates: Array[Cover] = []
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var cover := node as Cover
		if cover == null or not cover.is_alive():
			continue
		var cz := cover.global_position.z
		if cz <= near_z and cz >= far_z:
			candidates.append(cover)
	if not candidates.is_empty():
		var cover: Cover = candidates[rng.randi() % candidates.size()]
		var he := cover.half_extents()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var options: Array[Vector3] = [
			Vector3(cover.global_position.x, 0.0, cover.global_position.z - he.z - 0.85),
			Vector3(cover.global_position.x + (he.x + 0.95) * side, 0.0, cover.global_position.z - 0.1),
			Vector3(cover.global_position.x - (he.x + 0.95) * side, 0.0, cover.global_position.z - 0.1),
		]
		for pos in options:
			if absf(pos.x) <= X_LIMIT and not _point_blocked(pos):
				return pos
	for attempt in 18:
		var p := Vector3(rng.randf_range(-5.6, 5.6), 0.0, rng.randf_range(far_z, near_z))
		if not _point_blocked(p):
			return p
	return Vector3(0.0, 0.0, (near_z + far_z) * 0.5)


func _point_blocked(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var shape := SphereShape3D.new()
	shape.radius = 0.62
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.7, 0.0))
	query.collision_mask = 1
	var hits := space.intersect_shape(query, 1)
	return not hits.is_empty()
