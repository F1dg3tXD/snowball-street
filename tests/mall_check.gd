extends SceneTree
## Mall verification harness for Snowball Street.
##
## Run either way:
##   godot --headless --path . -s tests/mall_check.gd
##   godot --headless --path . res://tests/mall_check.tscn
##
## Prints one `MALL_CHECK <group> checks=<N> fails=<M>` line per group, then
## `MALL_CHECK checks=<N> fails=<M>` as the last line. Exit code 0 = all
## checks passed, 1 = at least one failed.
##
## Groups:
##   A_layout          - every seed builds all mall rooms, connectors and 4 cells
##   A_walkable_cells  - open floor cells return their own floor height for the
##                       kid's feet on that floor (no other level's ramp/landing
##                       claims them)
##   A_room_floor      - shop/lobby/upgrade/boss floors return their own height
##                       everywhere inside the room
##   A_door_exits      - every room door exits onto walkable floor on its level
##   A_reachability    - every room door is reachable on its floor from the
##                       entry (lobby / stair top / escalator top) and the
##                       elevator has a reachable neighbour on every floor
##   A_storefronts     - no decorative storefront panel covers a room door
##   B_teleport        - door -> shop centre line, whole shop floor and the strip
##                       just outside the walls stay at the shop's floor height
##                       (teleport regression on the seeds that used to teleport)
##   C_shopper_facing  - walking shoppers face their world movement direction,
##                       with the mall unrotated and rotated + translated
##   D_world_text      - no 2D billboard labels on ent markers or the
##                       neighborhood (mall included)
##   E_shop_signs      - shop cell signs and storefront bay signs are flat,
##                       non-billboard 3D Label3D text; no billboard Label3D in
##                       the mall
##   J_scaling_pickups - forced 3..10 floor malls build with the right boss
##                       floor, connectors, floor signs and hidden pickups;
##                       hidden pickup collection protocol (heart / card)

## Entry point for tests/mall_check.tscn (the scene root is a Node because a
## SceneTree script cannot be attached to a scene node).
static func make_runner(tree: SceneTree) -> Variant:
	return MallHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	await runner.run_all()
	quit(int(runner.exit_code))


class MallHarness:
	extends RefCounted

	const SEED_LIST: Array[int] = [
		1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
		21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40,
		41, 42, 43, 44, 45, 46, 47, 48, 49, 50,
		9001, 9002, 9003, 424242, 5150, 10096, 10097, 13521, 13658, 31337, 777, 2024, 12345, 9999,
	]
	const TELEPORT_SEEDS: Array[int] = [9001, 10096, 13521, 13658]
	const SHOPPER_SEEDS: Array[int] = [9001, 10096]
	const NEIGHBORHOOD_SEED := 424242
	const TEXT_SEED := 9001
	const SHOPPER_YAW := 0.9
	const SHOPPER_OFFSET := Vector3(37.0, 0.0, -21.0)
	const ENTRANCE_SCENES: Array[String] = [
		"res://ent/ffa_spawn.tscn", "res://ent/team_spawn.tscn", "res://ent/flag.tscn", "res://ent/hill.tscn",
	]
	const GROUP_ORDER: Array[String] = [
		"A_layout", "A_walkable_cells", "A_room_floor", "A_door_exits", "A_reachability", "A_storefronts",
		"B_teleport", "C_shopper_facing", "D_world_text", "E_shop_signs",
		"F_store_grid", "G_culling", "H_entrance", "I_minimap", "J_scaling_pickups",
	]
	const STORE_SEEDS: Array[int] = [9001, 10096, 13521, 13658, 424242, 1, 2, 7]
	const CORE_METHODS: Array[String] = [
		"cells", "connectors", "floor_y", "surface_height_at", "is_inside_mall", "update_view",
		"_room_tf", "_room_base_y", "_room_floor_index", "_room_cell_origin", "_cell_is_walkable", "_is_hole",
	]
	const FLOOR_EPS := 0.05
	const TELEPORT_EPS := 0.3
	const SHOPPER_MIN_DOT := 0.85
	const MAX_FAIL_LINES := 8
	const MAX_INFO_LINES := 24

	var tree: SceneTree
	var checks := 0
	var fails := 0
	var exit_code := 0
	var _group_checks: Dictionary = {}
	var _group_fails: Dictionary = {}
	var _group_fail_lines: Dictionary = {}
	var _group_info: Dictionary = {}
	var _started_ms := 0

	func _init(p_tree: SceneTree) -> void:
		tree = p_tree
		_started_ms = Time.get_ticks_msec()

	# -- Check bookkeeping -----------------------------------------------------

	func _gcheck(group: String, name: String, ok: bool, fail_detail: String = "") -> void:
		checks += 1
		_group_checks[group] = int(_group_checks.get(group, 0)) + 1
		if ok:
			return
		fails += 1
		_group_fails[group] = int(_group_fails.get(group, 0)) + 1
		if not _group_fail_lines.has(group):
			_group_fail_lines[group] = []
		var lines: Array = _group_fail_lines[group]
		lines.append(fail_detail if fail_detail != "" else name)

	func _info(group: String, text: String) -> void:
		if not _group_info.has(group):
			_group_info[group] = []
		(_group_info[group] as Array).append(text)

	func _report() -> void:
		for group: String in GROUP_ORDER:
			print("MALL_CHECK %s checks=%d fails=%d" % [group, int(_group_checks.get(group, 0)), int(_group_fails.get(group, 0))])
			var flines: Array = _group_fail_lines.get(group, []) as Array
			for i in mini(flines.size(), MAX_FAIL_LINES):
				print("  FAIL %s: %s" % [group, str(flines[i])])
			if flines.size() > MAX_FAIL_LINES:
				print("  FAIL %s: ... %d more failures suppressed" % [group, flines.size() - MAX_FAIL_LINES])
			var ilines: Array = _group_info.get(group, []) as Array
			for i in mini(ilines.size(), MAX_INFO_LINES):
				print("  info %s: %s" % [group, str(ilines[i])])
			if ilines.size() > MAX_INFO_LINES:
				print("  info %s: ... %d more info lines suppressed" % [group, ilines.size() - MAX_INFO_LINES])
		print("MALL_CHECK runtime_ms=%d" % (Time.get_ticks_msec() - _started_ms))
		print("MALL_CHECK checks=%d fails=%d" % [checks, fails])
		exit_code = 0 if fails == 0 else 1

	# -- Geometry helpers ------------------------------------------------------

	func _grid_of_local(p: Vector3) -> Vector2i:
		return Vector2i(
			int(floorf((p.x + MallComplex.HALF_W) / MallComplex.VOXEL.x)),
			int(floorf((p.z - MallComplex.BACK_Z) / MallComplex.VOXEL.z))
		)

	func _in_grid(c: Vector2i) -> bool:
		return c.x >= 0 and c.x < MallComplex.GRID_X and c.y >= 0 and c.y < MallComplex.GRID_Z

	func _cell_center_local(gx: int, gz: int) -> Vector3:
		return Vector3(
			float(gx) * MallComplex.VOXEL.x - MallComplex.HALF_W + MallComplex.VOXEL.x * 0.5,
			0.0,
			MallComplex.BACK_Z + (float(gz) + 0.5) * MallComplex.VOXEL.z
		)

	func _walkable(mall: Node3D, f: int, c: Vector2i) -> bool:
		if not _in_grid(c) or f < 0 or f >= int(mall.floor_count()):
			return false
		return bool(mall.call("_cell_is_walkable", f, c.x, c.y))

	func _has_core_methods(mall: Node3D) -> bool:
		for m: String in CORE_METHODS:
			if not mall.has_method(m):
				return false
		return true

	func _core_rooms(mall: Node3D) -> Array:
		var out: Array = []
		for n: Node in mall.find_children("*", "DungeonRoom3D", true, false):
			var r := n as DungeonRoom3D
			if r == null:
				continue
			var kind := str(r.get("room_kind"))
			if kind == "" or kind == "corridor":
				continue
			out.append(r)
		return out

	func _room_floor(mall: Node3D, room: Node3D) -> int:
		return int(mall.call("_room_floor_index", room))

	## Door data in mall-local space: face point, outward direction on the
	## horizontal plane, door level (0 = lower floor of the room, 1 = upper),
	## probe point 1 m outside and the grid cell it lands in.
	func _door_infos(mall: Node3D, room: Node3D) -> Array:
		var out: Array = []
		var tf := mall.call("_room_tf", room) as Transform3D
		var base_floor := _room_floor(mall, room)
		var doors_v: Variant = room.call("get_doors")
		var doors: Array = (doors_v as Array) if doors_v is Array else []
		for dv: Variant in doors:
			var door := dv as DungeonRoom3D.Door
			if door == null:
				continue
			var face: Dictionary = RoomGeometry.door_face_point(room as DungeonRoom3D, door)
			var face_local: Vector3 = tf * (face["pos"] as Vector3)
			var dir_local: Vector3 = tf.basis * (face["dir"] as Vector3)
			dir_local.y = 0.0
			dir_local = dir_local.normalized()
			var level := int(door.local_pos.y)
			var floor_i := base_floor + level
			var local_y := float(floor_i) * MallComplex.FLOOR_HEIGHT
			var probe_xz := Vector3(face_local.x + dir_local.x, 0.0, face_local.z + dir_local.z)
			out.append({
				"room": room, "kind": str(room.get("room_kind")), "floor": floor_i, "level": level,
				"face_local": Vector3(face_local.x, local_y, face_local.z),
				"dir_local": dir_local,
				"exit_cell": _grid_of_local(probe_xz),
				"local_y": local_y,
			})
		return out

	## Height of the walkable surface at a mall-local (x, z) with the kid's feet
	## on floor `floor_i`, in world coordinates. Returns [world_pos, surface_y].
	func _surface_at(mall: Node3D, local_x: float, local_z: float, floor_i: int) -> Array:
		var w := mall.to_global(Vector3(local_x, float(floor_i) * MallComplex.FLOOR_HEIGHT, local_z))
		var h := float(mall.surface_height_at(w, w.y))
		return [w, h]

	func _flat_dist_point_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
		var p2 := Vector2(p.x, p.z)
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var ab := b2 - a2
		var len2 := ab.length_squared()
		if len2 < 0.0001:
			return p2.distance_to(a2)
		var t := clampf((p2 - a2).dot(ab) / len2, 0.0, 1.0)
		return p2.distance_to(a2 + ab * t)

	# -- Group A: layout, floor height and reachability across seeds -----------

	func _layout_issues(mall: Node3D, rooms: Array) -> Array:
		var issues: Array = []
		var fc := int(mall.floor_count())
		var kinds: Dictionary = {}
		for rv: Variant in rooms:
			var k := str((rv as Node3D).get("room_kind"))
			kinds[k] = int(kinds.get(k, 0)) + 1
		if fc < MallComplex.MIN_FLOORS or fc > MallComplex.MAX_FLOORS:
			issues.append("floor count %d out of range" % fc)
		if int(kinds.get("lobby", 0)) != 1:
			issues.append("lobby count %d" % int(kinds.get("lobby", 0)))
		if int(kinds.get("shop", 0)) != 4:
			issues.append("shop count %d" % int(kinds.get("shop", 0)))
		for k2: String in ["upgrade", "boss", "elevator"]:
			if int(kinds.get(k2, 0)) != 1:
				issues.append("%s count %d" % [k2, int(kinds.get(k2, 0))])
		var conn_rooms := int(kinds.get("stair", 0)) + int(kinds.get("escalator", 0))
		if conn_rooms != fc - 1:
			issues.append("stair/escalator room count %d != %d" % [conn_rooms, fc - 1])
		for rv2: Variant in rooms:
			var room := rv2 as Node3D
			var kind := str(room.get("room_kind"))
			var fl := _room_floor(mall, room)
			if kind == "boss" and fl != fc - 1:
				issues.append("boss on floor %d, expected top floor %d" % [fl, fc - 1])
			if kind == "upgrade" and fl != 1:
				issues.append("upgrade shop on floor %d, expected 1" % fl)
			if kind == "lobby" and fl != 0:
				issues.append("lobby on floor %d, expected 0" % fl)
			if kind == "elevator" and fl != 0:
				issues.append("elevator room on floor %d, expected 0" % fl)
		var shop_floors: Array = []
		for c: Dictionary in mall.cells():
			shop_floors.append(int(c["floor"]))
		shop_floors.sort()
		var want_shop_floors: Array = [0, 0, 1, maxi(2, fc - 2)]
		if shop_floors != want_shop_floors:
			issues.append("combat shop floors %s != %s" % [str(shop_floors), str(want_shop_floors)])
		# Every adjacent floor pair must have exactly one stair/escalator connector
		# and the elevator must span from floor 0 to the top floor.
		var pair_cover: Dictionary = {}
		var has_elev := false
		for cv: Dictionary in mall.connectors():
			var ck := str(cv.get("kind", ""))
			var c_from := int(cv.get("floor_from", -1))
			var c_to := int(cv.get("floor_to", -1))
			if ck == "stair" or ck == "escalator":
				if c_to != c_from + 1:
					issues.append("%s connector %d->%d is not adjacent" % [ck, c_from, c_to])
				pair_cover[c_from] = int(pair_cover.get(c_from, 0)) + 1
			elif ck == "elevator":
				has_elev = true
				if c_from != 0 or c_to != fc - 1:
					issues.append("elevator connector %d->%d does not span 0..%d" % [c_from, c_to, fc - 1])
		for pi in range(0, fc - 1):
			if int(pair_cover.get(pi, 0)) != 1:
				issues.append("floor pair %d-%d has %d connectors" % [pi, pi + 1, int(pair_cover.get(pi, 0))])
		if not has_elev:
			issues.append("no elevator connector")
		if fc >= 2 and not bool(mall.has_vertical_connection("stair")):
			issues.append("no stair connector")
		if fc >= 3 and not bool(mall.has_vertical_connection("escalator")):
			issues.append("no escalator connector")
		if mall.cells().size() != 4:
			issues.append("combat cells=%d" % mall.cells().size())
		return issues

	## Every open floor cell (the mall's own walkable grid) must return its own
	## floor height for a kid standing on it: a ramp, landing strip or hole from
	## any other level claiming the cell is a teleport bug.
	func _walkable_flat_issues(mall: Node3D) -> Array:
		var issues: Array = []
		var hx := MallComplex.VOXEL.x * 0.5
		var hz := MallComplex.VOXEL.z * 0.5
		var offs: Array[Vector2] = [
			Vector2.ZERO,
			Vector2(-hx + 0.6, -hz + 0.6), Vector2(hx - 0.6, -hz + 0.6),
			Vector2(-hx + 0.6, hz - 0.6), Vector2(hx - 0.6, hz - 0.6),
		]
		for f in int(mall.floor_count()):
			var fy_world: float = float(mall.floor_y(f))
			for gz in MallComplex.GRID_Z:
				for gx in MallComplex.GRID_X:
					var cell := Vector2i(gx, gz)
					if not _walkable(mall, f, cell):
						continue
					var cc := _cell_center_local(gx, gz)
					for off: Vector2 in offs:
						var res := _surface_at(mall, cc.x + off.x, cc.z + off.y, f)
						var w: Vector3 = res[0] as Vector3
						var h := float(res[1])
						if absf(h - fy_world) > FLOOR_EPS:
							issues.append("floor %d cell (%d,%d) at local(%.1f,%.1f): surface %.2f, floor %.2f" % [f, gx, gz, cc.x + off.x, cc.z + off.y, h, fy_world])
							break
		return issues

	## Every point inside a solid-floored room (sampled on the room's actual
	## rotated footprint) must return the room's floor height.
	func _room_flat_issues(mall: Node3D, rooms: Array) -> Array:
		var issues: Array = []
		for rv: Variant in rooms:
			var room := rv as Node3D
			var kind := str(room.get("room_kind"))
			if kind != "shop" and kind != "lobby" and kind != "upgrade" and kind != "boss":
				continue
			var tf := mall.call("_room_tf", room) as Transform3D
			var base_y := float(mall.call("_room_base_y", room))
			var dims := Vector3(room.get("size_in_voxels") as Vector3i) * (room.get("voxel_scale") as Vector3)
			var floor_i := _room_floor(mall, room)
			var fy_world: float = float(mall.floor_y(floor_i))
			var bad := 0
			var first := ""
			for ix in 9:
				for iz in 9:
					var lx := lerpf(-dims.x * 0.5 + 0.25, dims.x * 0.5 - 0.25, float(ix) / 8.0)
					var lz := lerpf(-dims.z * 0.5 + 0.25, dims.z * 0.5 - 0.25, float(iz) / 8.0)
					var loc := tf * Vector3(lx, base_y, lz)
					var res := _surface_at(mall, loc.x, loc.z, floor_i)
					var h := float(res[1])
					if absf(h - fy_world) > FLOOR_EPS:
						bad += 1
						if first == "":
							first = "local(%.1f,%.1f) -> mall(%.1f,%.1f) surface %.2f" % [lx, lz, loc.x, loc.z, h]
			if bad > 0:
				issues.append("%s room on floor %d: %d/81 points below the floor, first %s" % [kind, floor_i, bad, first])
		return issues

	## Every room door must exit onto a walkable grid cell on its own floor, and
	## that cell's centre must return the floor height.
	func _door_exit_issues(mall: Node3D, rooms: Array) -> Array:
		var issues: Array = []
		for rv: Variant in rooms:
			var room := rv as Node3D
			for dv: Dictionary in _door_infos(mall, room):
				var kind := str(dv["kind"])
				var floor_i := int(dv["floor"])
				var cell: Vector2i = dv["exit_cell"]
				if floor_i < 0 or floor_i >= int(mall.floor_count()):
					issues.append("%s door on bad floor %d" % [kind, floor_i])
					continue
				if not _in_grid(cell):
					issues.append("%s door exits off the grid at cell (%d,%d)" % [kind, cell.x, cell.y])
					continue
				if not _walkable(mall, floor_i, cell):
					issues.append("%s door exit cell (%d,%d) on floor %d is not walkable floor" % [kind, cell.x, cell.y, floor_i])
					continue
				var fy_world: float = float(mall.floor_y(floor_i))
				var cc := _cell_center_local(cell.x, cell.y)
				var res := _surface_at(mall, cc.x, cc.z, floor_i)
				var h := float(res[1])
				if absf(h - fy_world) > FLOOR_EPS:
					issues.append("%s door exit cell (%d,%d) on floor %d: surface %.2f, floor %.2f" % [kind, cell.x, cell.y, floor_i, h, fy_world])
		return issues

	func _reach_set(mall: Node3D, f: int, starts: Array) -> Dictionary:
		var seen: Dictionary = {}
		var queue: Array[Vector2i] = []
		for sv: Variant in starts:
			var s: Vector2i = sv
			if not seen.has(s) and _walkable(mall, f, s):
				seen[s] = true
				queue.append(s)
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			for dv: Vector2i in dirs:
				var n := cur + dv
				if seen.has(n) or not _walkable(mall, f, n):
					continue
				seen[n] = true
				queue.append(n)
		return seen

	## Flood-fill each floor from its entry exits (lobby doors on floor 0, the
	## top door of the stair/escalator room arriving on every upper floor).
	## Every room door exit must be in the reachable set of its floor, the lower
	## connector doors must be reachable from the floor below, and the elevator
	## must have a reachable walkable neighbour cell on every floor.
	func _reach_issues(mall: Node3D, rooms: Array) -> Array:
		var issues: Array = []
		var fc := int(mall.floor_count())
		var all_doors: Array = []
		var starts: Array = []
		for i in fc:
			starts.append([])
		for rv: Variant in rooms:
			var room := rv as Node3D
			var kind := str(room.get("room_kind"))
			for dv: Dictionary in _door_infos(mall, room):
				all_doors.append(dv)
				var floor_i := int(dv["floor"])
				if floor_i < 0 or floor_i >= fc:
					continue
				var cell: Vector2i = dv["exit_cell"]
				if kind == "lobby":
					(starts[0] as Array).append(cell)
				elif (kind == "stair" or kind == "escalator") and int(dv["level"]) > 0:
					(starts[floor_i] as Array).append(cell)
		var reach: Array = []
		for f in fc:
			reach.append(_reach_set(mall, f, starts[f] as Array))
		for f2 in fc:
			var fl := PackedStringArray()
			for sv: Variant in starts[f2] as Array:
				var sc: Vector2i = sv
				fl.append("(%d,%d)" % [sc.x, sc.y])
			if (starts[f2] as Array).is_empty():
				issues.append("floor %d has no entry connector door" % f2)
			elif not (reach[f2] as Dictionary).is_empty() and (reach[f2] as Dictionary).size() <= (starts[f2] as Array).size() and f2 > 0:
				# The entry exit itself is walkable but boxed in by rooms/holes.
				issues.append("floor %d entry exit %s cannot reach any other walkable cell" % [f2, ", ".join(fl)])
			elif (reach[f2] as Dictionary).is_empty():
				issues.append("floor %d entry exit %s is not walkable floor" % [f2, ", ".join(fl)])
		for dv2: Dictionary in all_doors:
			var fi := int(dv2["floor"])
			if fi < 0 or fi >= fc:
				continue
			var cell2: Vector2i = dv2["exit_cell"]
			if not (reach[fi] as Dictionary).has(cell2):
				var where := "not reachable from the floor entry"
				if not _walkable(mall, fi, cell2):
					where = "exit cell is not walkable floor"
				issues.append("%s door on floor %d exits to cell (%d,%d) %s" % [str(dv2["kind"]), fi, cell2.x, cell2.y, where])
		var elev_origin_v: Variant = null
		for rv2: Variant in rooms:
			var room2 := rv2 as Node3D
			if str(room2.get("room_kind")) == "elevator":
				elev_origin_v = mall.call("_room_cell_origin", room2)
				break
		if elev_origin_v == null:
			issues.append("no elevator room")
		else:
			var eo: Vector2i = elev_origin_v
			for f3 in fc:
				var access := false
				for dv3: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n := eo + dv3
					if _walkable(mall, f3, n) and (reach[f3] as Dictionary).has(n):
						access = true
						break
				if not access:
					issues.append("elevator cell (%d,%d) has no reachable walkable neighbour on floor %d" % [eo.x, eo.y, f3])
		return issues

	## Decorative storefront panels are 5.6 m wide. Any panel whose face passes
	## within 0.7 m of a room door face or its first 1.5 m of approach on the
	## door's floor visually seals that door. Small stores are checked with
	## their real interior footprint rect (mall-local XZ): no store may come
	## within 0.7 m of a room door face or its first 1.5 m of approach on the
	## same floor.
	func _storefront_issues(mall: Node3D, rooms: Array) -> Array:
		var issues: Array = []
		var specs: Array = mall.store_specs() as Array
		if specs.is_empty():
			return issues
		var doors_local: Array = []
		for rv: Variant in rooms:
			var room := rv as Node3D
			for dv: Dictionary in _door_infos(mall, room):
				var face_l: Vector3 = dv["face_local"]
				var dir_l: Vector3 = dv["dir_local"]
				var appr := Vector3(face_l.x + dir_l.x * 1.5, 0.0, face_l.z + dir_l.z * 1.5)
				doors_local.append({"kind": str(dv["kind"]), "floor": int(dv["floor"]), "face": Vector2(face_l.x, face_l.z), "approach": Vector2(appr.x, appr.z)})
		for spec_v: Variant in specs:
			var spec := spec_v as Dictionary
			var rect: Rect2 = spec["rect"] as Rect2
			var grown := rect.grow(0.7)
			var sf := int(spec["floor"])
			for dw: Dictionary in doors_local:
				if int(dw["floor"]) != sf:
					continue
				for key: String in ["face", "approach"]:
					if grown.has_point(dw[key] as Vector2):
						issues.append("store '%s' at (%.1f, %.1f) on floor %d covers the %s door %s point" % [str(spec["name"]), float(spec["x"]), float(spec["z"]), sf, str(dw["kind"]), key])
						break
		return issues

	func _group_a() -> void:
		var bad_walk: Array = []
		var bad_room: Array = []
		var bad_exit: Array = []
		var bad_reach: Array = []
		var bad_front: Array = []
		var bad_floor_count: Array = []
		var bad_hidden: Array = []
		var floor_counts: Dictionary = {}
		var total := SEED_LIST.size()
		for seed_i in total:
			var seed_v: int = SEED_LIST[seed_i]
			var holder := Node3D.new()
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallCheck_%d" % seed_v
			holder.add_child(mall)
			mall.build(seed_v)
			if not _has_core_methods(mall) or mall.cells().size() != 4:
				_gcheck("A_layout", "seed %d builds" % seed_v, false, "seed %d: mall failed to build 4 cells or lost a core helper (cells=%d)" % [seed_v, mall.cells().size()])
				holder.queue_free()
				if seed_i % 8 == 7:
					await tree.process_frame
				continue
			var rooms := _core_rooms(mall)
			var fc := int(mall.floor_count())
			floor_counts[fc] = int(floor_counts.get(fc, 0)) + 1
			if fc < MallComplex.MIN_FLOORS or fc > MallComplex.MAX_FLOORS:
				bad_floor_count.append(seed_v)
			var hidden: Array = mall.hidden_pickups()
			var hidden_hearts := 0
			var hidden_cards := 0
			for pv: Variant in hidden:
				if str((pv as Dictionary).get("kind", "")) == "heart":
					hidden_hearts += 1
				else:
					hidden_cards += 1
			if hidden_hearts < 1 or hidden_cards < 1 or hidden.size() >= (mall.store_specs() as Array).size():
				bad_hidden.append(seed_v)
			var layout_issues := _layout_issues(mall, rooms)
			_gcheck("A_layout", "seed %d builds all mall rooms and connectors" % seed_v, layout_issues.is_empty(), "seed %d: %s" % [seed_v, ", ".join(PackedStringArray(layout_issues))])
			if layout_issues.is_empty():
				var walk_issues := _walkable_flat_issues(mall)
				_gcheck("A_walkable_cells", "seed %d walkable cells are flat floor at their own level" % seed_v, walk_issues.is_empty(), "seed %d: %s" % [seed_v, "; ".join(PackedStringArray(walk_issues.slice(0, 3)))])
				if not walk_issues.is_empty():
					bad_walk.append(seed_v)
				var room_issues := _room_flat_issues(mall, rooms)
				_gcheck("A_room_floor", "seed %d room floors are flat at their own level" % seed_v, room_issues.is_empty(), "seed %d: %s" % [seed_v, "; ".join(PackedStringArray(room_issues.slice(0, 3)))])
				if not room_issues.is_empty():
					bad_room.append(seed_v)
				var exit_issues := _door_exit_issues(mall, rooms)
				_gcheck("A_door_exits", "seed %d door exit cells are walkable floor" % seed_v, exit_issues.is_empty(), "seed %d: %s" % [seed_v, "; ".join(PackedStringArray(exit_issues.slice(0, 3)))])
				if not exit_issues.is_empty():
					bad_exit.append(seed_v)
				var reach_issues := _reach_issues(mall, rooms)
				_gcheck("A_reachability", "seed %d every room door is reachable from its floor entry" % seed_v, reach_issues.is_empty(), "seed %d: %s" % [seed_v, "; ".join(PackedStringArray(reach_issues.slice(0, 3)))])
				if not reach_issues.is_empty():
					bad_reach.append(seed_v)
				var front_issues := _storefront_issues(mall, rooms)
				_gcheck("A_storefronts", "seed %d no storefront seals a room door" % seed_v, front_issues.is_empty(), "seed %d: %s" % [seed_v, "; ".join(PackedStringArray(front_issues.slice(0, 3)))])
				if not front_issues.is_empty():
					bad_front.append(seed_v)
			holder.queue_free()
			if seed_i % 8 == 7:
				await tree.process_frame
		await tree.process_frame
		_info("A_walkable_cells", "seeds with walkable cells claimed by another level: %d/%d %s" % [bad_walk.size(), total, str(bad_walk)])
		_info("A_room_floor", "seeds with room floors claimed by another level: %d/%d %s" % [bad_room.size(), total, str(bad_room)])
		_info("A_door_exits", "seeds with bad door exits: %d/%d %s" % [bad_exit.size(), total, str(bad_exit)])
		_info("A_reachability", "seeds with unreachable doors/elevator: %d/%d %s" % [bad_reach.size(), total, str(bad_reach)])
		_info("A_storefronts", "seeds with storefronts over doors: %d/%d %s" % [bad_front.size(), total, str(bad_front)])
		_info("A_layout", "floor count distribution over %d seeds: %s" % [total, str(floor_counts)])
		var seen_min := 999
		var seen_max := -1
		for k: Variant in floor_counts.keys():
			seen_min = mini(seen_min, int(k))
			seen_max = maxi(seen_max, int(k))
		_gcheck("A_layout", "seeded mall floor counts stay in 3..10 across all seeds", bad_floor_count.is_empty(), "bad floor counts: %s" % str(bad_floor_count))
		_gcheck("A_layout", "seeded mall floor counts vary and include both 3 and 10 floors", seen_min == MallComplex.MIN_FLOORS and seen_max == MallComplex.MAX_FLOORS, "seen min=%d max=%d distribution=%s" % [seen_min, seen_max, str(floor_counts)])
		_gcheck("A_layout", "every seeded mall hides at least one heart and one card in its small stores (not every store)", bad_hidden.is_empty(), "seeds missing hidden pickups: %s" % str(bad_hidden))

	# -- Group B: teleport regression ------------------------------------------

	## A kid walking into a shop stands on that shop's floor. Sample the entry
	## line (2.5 m outside the door -> cell centre), the whole shop floor and a
	## 0.6 m ring just outside the walls with the feet on the shop's floor level;
	## the surface provider must never return another level's height.
	func _group_b() -> void:
		for seed_v: int in TELEPORT_SEEDS:
			var holder := Node3D.new()
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallTeleport_%d" % seed_v
			holder.add_child(mall)
			mall.build(seed_v)
			await tree.process_frame
			var cells: Array = mall.cells() as Array
			if cells.size() < 4 or not _has_core_methods(mall):
				for i in 4:
					_gcheck("B_teleport", "seed %d cell %d" % [seed_v, i], false, "seed %d: mall built %d cells, cannot audit teleports" % [seed_v, cells.size()])
				holder.queue_free()
				await tree.process_frame
				continue
			var rooms_priv_v: Variant = mall.get("_cell_rooms")
			var cell_rooms: Array = (rooms_priv_v as Array) if rooms_priv_v is Array else []
			for ci in cells.size():
				var c: Dictionary = cells[ci]
				var floor_i := int(c["floor"])
				var fy_local := float(floor_i) * MallComplex.FLOOR_HEIGHT
				var fy_world: float = float(mall.floor_y(floor_i))
				var center_w: Vector3 = c["center"]
				var parts := PackedStringArray()
				var worst := -9999.0
				var worst_dev := 0.0
				var worst_where := ""
				var door_v: Variant = c.get("door")
				var door := door_v as Node3D
				# (a) straight line from 2.5 m outside the door to the shop centre.
				if door == null:
					parts.append("door=missing")
					worst_dev = 999.0
					worst_where = "shop door missing"
				else:
					var dp := door.global_position
					var out_v := door.global_transform.basis.z
					out_v.y = 0.0
					out_v = out_v.normalized()
					var start_w := Vector3(dp.x + out_v.x * 2.5, fy_world, dp.z + out_v.z * 2.5)
					var end_w := Vector3(center_w.x, fy_world, center_w.z)
					var line_max := -9999.0
					var line_min := 9999.0
					for i in 41:
						var pw := start_w.lerp(end_w, float(i) / 40.0)
						var loc := mall.to_local(pw)
						var res := _surface_at(mall, loc.x, loc.z, floor_i)
						var h := float(res[1])
						line_max = maxf(line_max, h)
						line_min = minf(line_min, h)
						var dev := absf(h - fy_world)
						if dev >= worst_dev:
							worst_dev = dev
							worst_where = "entry line at local(%.1f,%.1f) surface %.2f" % [loc.x, loc.z, h]
						worst = maxf(worst, h)
					parts.append("line=%.2f..%.2f" % [line_min, line_max])
				# (b) the room's actual rotated floor rectangle + (c) ring 0.6 m outside.
				if ci < cell_rooms.size() and cell_rooms[ci] != null and is_instance_valid(cell_rooms[ci] as Object):
					var room := cell_rooms[ci] as Node3D
					var tf := mall.call("_room_tf", room) as Transform3D
					var base_y := float(mall.call("_room_base_y", room))
					var dims := Vector3(room.get("size_in_voxels") as Vector3i) * (room.get("voxel_scale") as Vector3)
					var grid_max := -9999.0
					for ix in 11:
						for iz in 11:
							var lx := lerpf(-dims.x * 0.5 + 0.3, dims.x * 0.5 - 0.3, float(ix) / 10.0)
							var lz := lerpf(-dims.z * 0.5 + 0.3, dims.z * 0.5 - 0.3, float(iz) / 10.0)
							var loc2 := tf * Vector3(lx, base_y, lz)
							var res2 := _surface_at(mall, loc2.x, loc2.z, floor_i)
							var h2 := float(res2[1])
							grid_max = maxf(grid_max, h2)
							var dev2 := absf(h2 - fy_world)
							if dev2 >= worst_dev:
								worst_dev = dev2
								worst_where = "shop floor local(%.1f,%.1f) surface %.2f" % [lx, lz, h2]
							worst = maxf(worst, h2)
					parts.append("shop=%.2f" % grid_max)
					var ring_max := -9999.0
					var hx := dims.x * 0.5 + 0.6
					var hz := dims.z * 0.5 + 0.6
					for ring_i in 48:
						var ang := TAU * float(ring_i) / 48.0
						var fx := cos(ang)
						var fz := sin(ang)
						var sc := minf(hx / maxf(absf(fx), 0.0001), hz / maxf(absf(fz), 0.0001))
						var rx := fx * sc
						var rz := fz * sc
						var loc3 := tf * Vector3(rx, base_y, rz)
						var w3 := mall.to_global(Vector3(loc3.x, fy_local, loc3.z))
						if not mall.is_inside_mall(w3) or bool(mall.call("_is_hole", floor_i, loc3)):
							continue
						# Ring samples that land inside another room (for example the
						# stair volume next to a shop wall, where the walkable surface
						# really is the stair ramp) are not open floor on this level.
						# Every open floor cell is already audited by A_walkable_cells.
						var ring_cell := Vector2i(int(floorf((loc3.x + MallComplex.HALF_W) / MallComplex.VOXEL.x)), int(floorf((loc3.z - MallComplex.BACK_Z) / MallComplex.VOXEL.z)))
						if ring_cell.x < 0 or ring_cell.x >= MallComplex.GRID_X or ring_cell.y < 0 or ring_cell.y >= MallComplex.GRID_Z:
							continue
						if not _walkable(mall, floor_i, ring_cell):
							continue
						var res3 := _surface_at(mall, loc3.x, loc3.z, floor_i)
						var h3 := float(res3[1])
						ring_max = maxf(ring_max, h3)
						var dev3 := absf(h3 - fy_world)
						if dev3 >= worst_dev:
							worst_dev = dev3
							worst_where = "outside wall local(%.1f,%.1f) surface %.2f" % [rx, rz, h3]
						worst = maxf(worst, h3)
					parts.append("ring=%.2f" % ring_max)
				var open_tag := "open cell" if ci == 0 and floor_i == 0 else "cell %d" % ci
				var ok := worst_dev <= TELEPORT_EPS
				_gcheck("B_teleport", "seed %d cell %d stays on its floor" % [seed_v, ci], ok, "seed %d %s '%s' floor %d: surface reached %.2f on a %.2f floor (dev %.2f) at %s" % [seed_v, open_tag, str(c["name"]), floor_i, worst, fy_world, worst_dev, worst_where])
				_info("B_teleport", "seed %d %s '%s' floor %d: %s -> %s" % [seed_v, open_tag, str(c["name"]), floor_i, " ".join(parts), "OK" if ok else "FAIL (%s)" % worst_where])
			holder.queue_free()
			await tree.process_frame

	# -- Group C: shopper facing -----------------------------------------------

	## For every walking shopper, the horizontal world velocity must line up with
	## the shopper's world forward (-global basis Z, the direction the kid model
	## faces). Windows where the shopper turns a corner (first/second half
	## displacement disagree) are skipped. Tested with the mall unrotated and
	## with the mall rotated by SHOPPER_YAW and translated by SHOPPER_OFFSET.
	func _group_c() -> void:
		var configs: Array = [
			{"yaw": 0.0, "offset": Vector3.ZERO, "label": "unrotated"},
			{"yaw": SHOPPER_YAW, "offset": SHOPPER_OFFSET, "label": "rotated+translated"},
		]
		for seed_v: int in SHOPPER_SEEDS:
			for cfg_v: Variant in configs:
				var cfg: Dictionary = cfg_v as Dictionary
				var yaw := float(cfg["yaw"])
				var offset: Vector3 = cfg["offset"] as Vector3
				var tag := "seed %d %s (mall yaw %.2f rad at %s)" % [seed_v, str(cfg["label"]), yaw, str(offset)]
				var holder := Node3D.new()
				holder.position = offset
				holder.rotation.y = yaw
				tree.root.add_child(holder)
				var mall := MallComplex.new()
				mall.name = "MallShopper_%d" % seed_v
				holder.add_child(mall)
				mall.build(seed_v)
				await tree.process_frame
				var view: Array[Vector3] = [mall.entry_pos()]
				mall.update_view(view)
				for i in 36:
					await tree.physics_frame
				var shoppers: Array = mall.shoppers()
				var sample_counts: Array[int] = []
				var min_dots: Array[float] = []
				for si in shoppers.size():
					sample_counts.append(0)
					min_dots.append(1.0)
				for sample_i in 5:
					var p0 := PackedVector3Array()
					for shv: Variant in shoppers:
						p0.append((shv as Node3D).global_position)
					for i in 15:
						await tree.physics_frame
					var p1 := PackedVector3Array()
					for shv2: Variant in shoppers:
						p1.append((shv2 as Node3D).global_position)
					for i in 15:
						await tree.physics_frame
					for si2 in shoppers.size():
						var sh := shoppers[si2] as Node3D
						var d1 := Vector3(p1[si2].x - p0[si2].x, 0.0, p1[si2].z - p0[si2].z)
						var d2 := Vector3(sh.global_position.x - p1[si2].x, 0.0, sh.global_position.z - p1[si2].z)
						if d1.length() < 0.2 or d2.length() < 0.2:
							continue
						if d1.normalized().dot(d2.normalized()) < 0.94:
							continue
						var vel := (d1 + d2).normalized()
						var fwd := -sh.global_transform.basis.z
						fwd.y = 0.0
						if fwd.length() < 0.01:
							continue
						var dot := vel.dot(fwd.normalized())
						sample_counts[si2] = sample_counts[si2] + 1
						min_dots[si2] = minf(min_dots[si2], dot)
				var moving := 0
				var below := 0
				var worst := 1.0
				var per := PackedStringArray()
				for si3 in shoppers.size():
					if sample_counts[si3] <= 0:
						continue
					var shopper := shoppers[si3] as Node
					moving += 1
					worst = minf(worst, min_dots[si3])
					if min_dots[si3] <= SHOPPER_MIN_DOT:
						below += 1
					per.append("%s[%s/%s] %.2f(%d)" % [str(shopper.name), str(shopper.get("mood")), str(shopper.get("_state")), min_dots[si3], sample_counts[si3]])
				_info("C_shopper_facing", "%s: moving straight %d/%d, worst dot %.2f, below %.2f: %d" % [tag, moving, shoppers.size(), worst, SHOPPER_MIN_DOT, below])
				_info("C_shopper_facing", "%s worst per shopper: %s" % [tag, " ".join(per)])
				_gcheck("C_shopper_facing", "%s has walking shoppers to measure" % tag, shoppers.size() >= 12 and moving >= maxi(6, int(shoppers.size() / 2)), "%s: only %d of %d shoppers walked straight long enough to measure" % [tag, moving, shoppers.size()])
				_gcheck("C_shopper_facing", "%s walking shoppers face their movement direction" % tag, below == 0, "%s: %d/%d walking shoppers face away from where they walk (worst dot %.2f, need > %.2f)" % [tag, below, moving, worst, SHOPPER_MIN_DOT])
				holder.queue_free()
				await tree.process_frame

	# -- Group D: 2D world text audit ------------------------------------------

	func _group_d() -> void:
		var holder := Node3D.new()
		tree.root.add_child(holder)
		for path: String in ENTRANCE_SCENES:
			var packed := load(path) as PackedScene
			if packed == null:
				_gcheck("D_world_text", "%s loads" % path.get_file(), false, "%s: failed to load scene" % path)
				continue
			var inst := packed.instantiate()
			holder.add_child(inst)
			await tree.process_frame
			var labels: Array = inst.find_children("*", "Label3D", true, false)
			if inst is Label3D:
				labels.append(inst)
			var names := PackedStringArray()
			for lv: Variant in labels:
				var l3 := lv as Label3D
				names.append("%s='%s'" % [str(l3.name), l3.text])
			_gcheck("D_world_text", "%s has no Label3D" % path.get_file(), labels.is_empty(), "%s still contains Label3D: %s" % [path.get_file(), ", ".join(names)])
			inst.queue_free()
		await tree.process_frame
		var nb := Neighborhood.new()
		nb.name = "MallCheckNeighborhood"
		holder.add_child(nb)
		nb.build(NEIGHBORHOOD_SEED)
		await tree.process_frame
		var all_labels: Array = nb.find_children("*", "Label3D", true, false)
		var billboards := PackedStringArray()
		var billboard_count := 0
		for lv2: Variant in all_labels:
			var l3b := lv2 as Label3D
			if l3b.billboard == BaseMaterial3D.BILLBOARD_DISABLED:
				continue
			billboard_count += 1
			if billboards.size() < 12:
				var par := l3b.get_parent()
				billboards.append("%s '%s' in %s(%s)" % [str(l3b.name), l3b.text, str(par.name) if par != null else "?", str(par.get_class()) if par != null else "?"])
		_gcheck("D_world_text", "neighborhood has no billboard Label3D", billboard_count == 0, "neighborhood has %d billboard Label3D: %s" % [billboard_count, ", ".join(billboards)])
		_info("D_world_text", "neighborhood seed %d: %d Label3D total, %d billboard; %d ent scenes checked" % [NEIGHBORHOOD_SEED, all_labels.size(), billboard_count, ENTRANCE_SCENES.size()])
		holder.queue_free()
		await tree.process_frame

	# -- Group E: shop signs are flat 3D text ----------------------------------

	func _label_text_check(node: Node) -> Dictionary:
		var label: Label3D = null
		if node is Label3D:
			label = node as Label3D
		else:
			var found: Array = node.find_children("*", "Label3D", true, false)
			if not found.is_empty():
				label = found[0] as Label3D
		if label == null:
			return {"ok": false, "why": "no Label3D inside (node is %s)" % node.get_class(), "text": ""}
		if label.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			return {"ok": false, "why": "Label3D billboard=%d, must be BILLBOARD_DISABLED (0)" % label.billboard, "text": label.text}
		if label.text.strip_edges() == "":
			return {"ok": false, "why": "Label3D text is empty", "text": ""}
		return {"ok": true, "why": "", "text": label.text}

	func _group_e() -> void:
		var holder := Node3D.new()
		tree.root.add_child(holder)
		var mall := MallComplex.new()
		mall.name = "MallSigns_%d" % TEXT_SEED
		holder.add_child(mall)
		mall.build(TEXT_SEED)
		await tree.process_frame
		# Shop cell signs: one flat 3D text sign per combat shop cell.
		var cell_signs: Array = mall.find_children("CellSign", "", true, false)
		_gcheck("E_shop_signs", "four shop CellSign nodes exist", cell_signs.size() == 4, "expected 4 CellSign nodes (one per shop cell), found %d" % cell_signs.size())
		var cell_texts := PackedStringArray()
		for cv: Variant in cell_signs:
			var res := _label_text_check(cv as Node)
			cell_texts.append(str(res["text"]))
			_gcheck("E_shop_signs", "CellSign '%s' is flat 3D text" % str(res["text"]), bool(res["ok"]), "CellSign '%s': %s" % [str(res["text"]), str(res["why"])])
		# Storefront bays: every MallStoreSign must be flat 3D text.
		var bay_signs: Array = mall.find_children("MallStoreSign", "", true, false)
		var bay_texts: Dictionary = {}
		var bad_bays := 0
		for bv: Variant in bay_signs:
			var bs := bv as Node
			var res2 := _label_text_check(bs)
			bay_texts[str(res2["text"]).to_upper()] = true
			if not bool(res2["ok"]):
				bad_bays += 1
				var par2 := bs.get_parent()
				_gcheck("E_shop_signs", "MallStoreSign is flat 3D text", false, "MallStoreSign in %s: %s" % [str(par2.name) if par2 != null else "?", str(res2["why"])])
		_gcheck("E_shop_signs", "storefront bays carry flat 3D text signs", bay_signs.size() > 0 and bad_bays == 0, "found %d MallStoreSign nodes, %d are not flat 3D text" % [bay_signs.size(), bad_bays])
		# Every storefront name fits its fascia box: long names use a smaller
		# fitted Label3D font size so text never overlaps the sign border or a
		# neighbouring sign.
		var spec_by_node: Dictionary = {}
		for spec_v2: Variant in mall.store_specs() as Array:
			var sd2 := spec_v2 as Dictionary
			spec_by_node[sd2.get("node")] = sd2
		var fit_bad := 0
		var shrunk := 0
		var fit_detail := ""
		for bv2: Variant in bay_signs:
			var sn := bv2 as Node3D
			var lbl2 := sn.get_node_or_null("Text") as Label3D
			var par3 := sn.get_parent() as Node3D
			var spec3: Dictionary = spec_by_node.get(par3, {}) as Dictionary
			if lbl2 == null or spec3.is_empty():
				fit_bad += 1
				continue
			var mods3 := int(spec3.get("modules", 1))
			var kit3 := str(spec3.get("kit", ""))
			var sign_box3 := MallComplex.store_sign_box(mods3, kit3, float(spec3.get("width", 5.6)))
			var box_w := sign_box3.x
			var box_h := sign_box3.y
			var sw := EnvSign.text_width_px(lbl2.text, lbl2.font, lbl2.font_size, lbl2.outline_size) * lbl2.pixel_size
			var sh := EnvSign.text_height_px(lbl2.font_size, lbl2.outline_size) * lbl2.pixel_size
			if sw > box_w + 0.002 or sh > box_h + 0.002:
				fit_bad += 1
				if fit_detail == "":
					fit_detail = "'%s' font=%d outline=%d width=%.2f/%.2f height=%.2f/%.2f" % [lbl2.text, lbl2.font_size, lbl2.outline_size, sw, box_w, sh, box_h]
			if lbl2.font_size < EnvSign.FONT_SIZE:
				shrunk += 1
		_gcheck("E_shop_signs", "every MallStoreSign name is shrunk to fit inside its fascia box (no overlapping text)", bay_signs.size() > 0 and fit_bad == 0, "%d/%d storefront signs overflow their box; %s" % [fit_bad, bay_signs.size(), fit_detail])
		_gcheck("E_shop_signs", "long storefront names change to a smaller fitted font size", shrunk > 0, "no MallStoreSign reduced its font size (all at %d)" % EnvSign.FONT_SIZE)
		# No billboard Label3D left anywhere under the mall.
		var all_labels: Array = mall.find_children("*", "Label3D", true, false)
		var mall_billboards := PackedStringArray()
		var mall_billboard_count := 0
		for lv: Variant in all_labels:
			var l3 := lv as Label3D
			if l3.billboard == BaseMaterial3D.BILLBOARD_DISABLED:
				continue
			mall_billboard_count += 1
			if mall_billboards.size() < 8:
				mall_billboards.append("%s '%s'" % [str(l3.name), l3.text])
		_gcheck("E_shop_signs", "mall has no billboard Label3D", mall_billboard_count == 0, "mall has %d billboard Label3D: %s" % [mall_billboard_count, ", ".join(mall_billboards)])
		_info("E_shop_signs", "seed %d: %d CellSign texts=%s" % [TEXT_SEED, cell_signs.size(), str(Array(cell_texts))])
		_info("E_shop_signs", "seed %d: %d MallStoreSign nodes (%d distinct names), %d Label3D total (%d billboard)" % [TEXT_SEED, bay_signs.size(), bay_texts.size(), all_labels.size(), mall_billboard_count])
		holder.queue_free()
		await tree.process_frame

	# -- Group F: grid of small stores with interiors and colliders -----------

	## True when any StaticBody3D box collider under the store root contains
	## the store-local point `local_p` (store root at facade centre, floor 0).
	func _store_collider_blocked(store_root: Node3D, local_p: Vector3) -> bool:
		for body_v: Node in store_root.find_children("*", "StaticBody3D", true, false):
			var body := body_v as StaticBody3D
			if body == null or body.collision_layer == 0:
				continue
			var rel := local_p
			var parent3 := body.get_parent() as Node3D
			if parent3 != null and parent3 != store_root:
				rel = parent3.transform.affine_inverse() * local_p
			rel -= body.position
			for cs_v: Node in body.get_children():
				var cs := cs_v as CollisionShape3D
				if cs == null or not (cs.shape is BoxShape3D):
					continue
				var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
				var lp: Vector3 = rel - cs.position
				if absf(lp.x) <= half.x + 0.001 and absf(lp.y) <= half.y + 0.001 and absf(lp.z) <= half.z + 0.001:
					return true
		return false

	func _store_grid_issues(mall: Node3D) -> Array:
		var issues: Array = []
		var specs: Array = mall.store_specs() as Array
		for spec_v: Variant in specs:
			var s := spec_v as Dictionary
			var f := int(s["floor"])
			var w := float(s["width"])
			var d := float(s["depth"])
			var mods := int(s["modules"])
			var door_x := float(s["door_offset"])
			var door_w := float(s["door_width"])
			var door_h := float(s["door_height"])
			var store_name := str(s["name"])
			var root := s.get("node", null) as Node3D
			if root == null or not is_instance_valid(root):
				issues.append("store '%s' has no node" % store_name)
				continue
			for child_name: String in ["StorefrontPanel", "StoreInterior", "MallStoreSign", "StoreFloor", "StoreFacade", "StoreWallLeft", "StoreWallRight", "StoreWallBack"]:
				if root.get_node_or_null(child_name) == null:
					issues.append("store '%s' missing %s" % [store_name, child_name])
			var interior := root.get_node_or_null("StoreInterior")
			var props := 0
			if interior != null:
				for ch in interior.get_children():
					if str(ch.name).begins_with("Prop_"):
						props += 1
			if props < 1:
				issues.append("store '%s' has no interior prop" % store_name)
			if absf(w - float(mods) * MallComplex.STORE_MODULE) > 0.01 or mods < 1 or mods > 3:
				issues.append("store '%s' width %.2f is off the 2.8 m module grid" % [store_name, w])
			if door_w < 1.8 - 0.001:
				issues.append("store '%s' doorway %.2f m is narrower than 1.8 m" % [store_name, door_w])
			# Doorway gap free of colliders, interior centre free, walls solid.
			if _store_collider_blocked(root, Vector3(door_x, 1.0, 0.0)) or _store_collider_blocked(root, Vector3(door_x - 0.85, 1.0, 0.0)) or _store_collider_blocked(root, Vector3(door_x + 0.85, 1.0, 0.0)):
				issues.append("store '%s' doorway is blocked by a collider" % store_name)
			if _store_collider_blocked(root, Vector3(door_x, 0.6, 0.9)):
				issues.append("store '%s' is blocked just inside the doorway" % store_name)
			if _store_collider_blocked(root, Vector3(0.0, 1.0, 1.2)):
				issues.append("store '%s' interior centre is blocked" % store_name)
			if not _store_collider_blocked(root, Vector3(0.0, 1.0, d - 0.11)):
				issues.append("store '%s' back wall has no collider" % store_name)
			if not _store_collider_blocked(root, Vector3(-(w * 0.5 - 0.11), 1.0, d * 0.5)):
				issues.append("store '%s' left wall has no collider" % store_name)
			if not _store_collider_blocked(root, Vector3(w * 0.5 - 0.11, 1.0, d * 0.5)):
				issues.append("store '%s' right wall has no collider" % store_name)
			if not _store_collider_blocked(root, Vector3(door_x, door_h + 0.3, 0.0)):
				issues.append("store '%s' lintel has no collider" % store_name)
			var left_panel_x := door_x - door_w * 0.5 - 0.25
			if left_panel_x >= -w * 0.5 + 0.05 and not _store_collider_blocked(root, Vector3(left_panel_x, 1.0, 0.0)):
				issues.append("store '%s' left facade panel has no collider" % store_name)
			var right_panel_x := door_x + door_w * 0.5 + 0.25
			if right_panel_x <= w * 0.5 - 0.05 and not _store_collider_blocked(root, Vector3(right_panel_x, 1.0, 0.0)):
				issues.append("store '%s' right facade panel has no collider" % store_name)
			# Grid alignment along the cell's wall edge.
			var rect: Rect2 = s["rect"] as Rect2
			var gx := int(s["gx"])
			var gz := int(s["gz"])
			var dir: Vector2i = s["dir"] as Vector2i
			if dir.x != 0:
				var z0 := MallComplex.BACK_Z + float(gz) * MallComplex.VOXEL.z + MallComplex.STORE_EDGE_MARGIN
				var kz := (rect.position.y - z0) / MallComplex.STORE_MODULE
				if absf(kz - roundf(kz)) > 0.02 or absf(rect.size.y - w) > 0.02:
					issues.append("store '%s' is off the 2.8 m grid along Z (%.2f)" % [store_name, rect.position.y])
			else:
				var x0 := float(gx) * MallComplex.VOXEL.x - MallComplex.HALF_W + MallComplex.STORE_EDGE_MARGIN
				var kx := (rect.position.x - x0) / MallComplex.STORE_MODULE
				if absf(kx - roundf(kx)) > 0.02 or absf(rect.size.x - w) > 0.02:
					issues.append("store '%s' is off the 2.8 m grid along X (%.2f)" % [store_name, rect.position.x])
			# Interior sits on the floor: the surface provider returns floor height.
			var interior_world: Vector3 = mall.to_global(root.transform * Vector3(0.0, 0.0, 1.0))
			var fy_world: float = float(mall.floor_y(f))
			var surf: float = float(mall.surface_height_at(interior_world, fy_world))
			if absf(surf - fy_world) > 0.05:
				issues.append("store '%s' interior surface %.2f != floor %.2f" % [store_name, surf, fy_world])
			# Door approach lands on a walkable floor cell; no exit cell has a store.
			var door_rect: Rect2 = s["door_rect"] as Rect2
			var dc := door_rect.get_center()
			var cgx := int(floorf((dc.x + MallComplex.HALF_W) / MallComplex.VOXEL.x))
			var cgz := int(floorf((dc.y - MallComplex.BACK_Z) / MallComplex.VOXEL.z))
			if cgx < 0 or cgx >= MallComplex.GRID_X or cgz < 0 or cgz >= MallComplex.GRID_Z or not bool(mall.call("_cell_is_walkable", f, cgx, cgz)):
				issues.append("store '%s' door approach cell (%d,%d) is not walkable" % [store_name, cgx, cgz])
			if bool(mall.call("_cell_is_exit", f, gx, gz)):
				issues.append("store '%s' sits in a room door exit cell" % store_name)
		return issues

	func _group_f() -> void:
		for seed_v: int in STORE_SEEDS:
			var holder := Node3D.new()
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallStores_%d" % seed_v
			holder.add_child(mall)
			mall.build(seed_v)
			await tree.process_frame
			var specs: Array = mall.store_specs() as Array
			var fc := int(mall.floor_count())
			var per_floor: Array = []
			var floor_modules: Array = []
			for i in fc:
				per_floor.append(0)
				floor_modules.append({})
			for s_v: Variant in specs:
				var s := s_v as Dictionary
				var f := int(s["floor"])
				per_floor[f] += 1
				(floor_modules[f] as Dictionary)[int(s["modules"])] = true
			var counts_ok := specs.size() >= 40
			for f2 in fc:
				if per_floor[f2] < 12:
					counts_ok = false
			_gcheck("F_store_grid", "seed %d generates a grid of small stores on every floor" % seed_v, counts_ok, "seed %d: %d stores, per floor %s" % [seed_v, specs.size(), str(per_floor)])
			var vary_ok := true
			for f3 in fc:
				if (floor_modules[f3] as Dictionary).size() < 2:
					vary_ok = false
			_gcheck("F_store_grid", "seed %d has varying small store widths (2.8 / 5.6 / 8.4 m modules) on every floor" % seed_v, vary_ok, "seed %d modules per floor: %s" % [seed_v, str(floor_modules)])
			var issues := _store_grid_issues(mall)
			_gcheck("F_store_grid", "seed %d every small store has an interior, prop, walls, doorway gap and grid alignment" % seed_v, issues.is_empty(), "seed %d (%d stores): %s" % [seed_v, specs.size(), "; ".join(PackedStringArray(issues.slice(0, 3)))])
			_info("F_store_grid", "seed %d (fc=%d): %d small stores, per floor %s, modules per floor %s, issues %d" % [seed_v, fc, specs.size(), str(per_floor), str(floor_modules), issues.size()])
			holder.queue_free()
			await tree.process_frame

	# -- Group G: exterior + per-floor visibility culling -----------------------

	func _group_g() -> void:
		var configs: Array = [
			{"yaw": 0.0, "offset": Vector3.ZERO, "label": "unrotated"},
			{"yaw": 0.9, "offset": Vector3(37.0, 0.0, -21.0), "label": "rotated+translated"},
		]
		for cfg_v: Variant in configs:
			var cfg := cfg_v as Dictionary
			var holder := Node3D.new()
			holder.position = cfg["offset"] as Vector3
			holder.rotation.y = float(cfg["yaw"])
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallCull_%s" % str(cfg["label"])
			holder.add_child(mall)
			mall.build(9001)
			await tree.process_frame
			var label := str(cfg["label"])
			var shell := mall.get("_shell_root") as Node3D
			var interior := mall.get("_interior_root") as Node3D
			var floors := mall.get("_floor_roots") as Array
			var rooms_container := mall.get("_rooms_container") as Node3D
			var door_root := mall.get("_door_root") as Node3D
			var connector_root := mall.get("_connector_root") as Node3D
			var roof := mall.roof_node()
			var roof_snow := mall.get("_roof_snow") as Node3D
			var rail_entries := mall.get("_elev_rails") as Array
			var shopper_floors := mall.get("_shopper_floors") as Array
			var fc := int(mall.floor_count())
			for f in fc:
				var inside_pos := mall.to_global(Vector3(0.0, float(f) * MallComplex.FLOOR_HEIGHT + 0.3, 0.0))
				var view: Array[Vector3] = [inside_pos]
				mall.update_view(view)
				var shell_ok := shell != null and not shell.visible and roof != null and not roof.visible and roof_snow != null and not roof_snow.visible
				var interior_ok := interior != null and interior.visible and connector_root != null and connector_root.visible
				var floors_ok := true
				for fi in floors.size():
					if (floors[fi] as Node3D).visible != (fi == f):
						floors_ok = false
				var rooms_ok := true
				var room_detail := ""
				var stairs_ok := true
				for rv: Node in rooms_container.get_children():
					if not (rv is DungeonRoom3D):
						continue
					var frange: Vector2i = mall.call("_room_floor_range", rv) as Vector2i
					var want := f >= frange.x and f <= frange.y
					if (rv as Node3D).visible != want:
						rooms_ok = false
						if room_detail == "":
							room_detail = "%s(%s) visible=%s want=%s" % [str(rv.name), str(rv.get("room_kind")), str((rv as Node3D).visible), str(want)]
					var kind := str(rv.get("room_kind"))
					if kind == "stair" or kind == "escalator":
						if (rv as Node3D).visible != (f >= frange.x and f <= frange.y):
							stairs_ok = false
				var doors_ok := true
				for dv: Node in door_root.get_children():
					var df := int(roundf((dv as Node3D).position.y / MallComplex.FLOOR_HEIGHT))
					if (dv as Node3D).visible != (df == f):
						doors_ok = false
				var rails_ok := rail_entries.size() == fc
				for ri in rail_entries.size():
					if ri != f and ((rail_entries[ri] as Dictionary)["root"] as Node3D).visible:
						rails_ok = false
				var shoppers := mall.shoppers()
				var shoppers_ok := true
				for si in shoppers.size():
					var sf := int(shopper_floors[si]) if si < shopper_floors.size() else 0
					if shoppers[si].visible != (sf == f):
						shoppers_ok = false
				var elev_ok := (mall.get("_elevator_plat") as Node3D) != null and (mall.get("_elevator_plat") as Node3D).visible
				_gcheck("G_culling", "%s inside floor %d shows only that floor and hides the outside shell" % [label, f], shell_ok and interior_ok and floors_ok and rooms_ok and doors_ok and rails_ok and shoppers_ok and stairs_ok and elev_ok, "%s f%d: shell=%s roof=%s floors=%s rooms=%s %s doors=%s rails=%s shoppers=%s stairs=%s elev=%s" % [label, f, str(shell.visible if shell != null else false), str(roof.visible if roof != null else false), str(floors.map(func(fr: Node3D) -> bool: return fr.visible)), str(rooms_ok), room_detail, str(doors_ok), str(rails_ok), str(shoppers_ok), str(stairs_ok), str(elev_ok)])
				var cut_ok := not mall.cutout_active() and mall.cutout_center().is_zero_approx() and mall.cutout_material_count() == 0
				_gcheck("G_culling", "%s inside floor %d needs no cutout shader (floors are culled instead)" % [label, f], cut_ok, "cutout active=%s center=%s mats=%d" % [str(mall.cutout_active()), str(mall.cutout_center()), mall.cutout_material_count()])
				_gcheck("G_culling", "%s floor_at returns %d for a position on floor %d" % [label, f, f], int(mall.floor_at(inside_pos)) == f, "floor_at=%d" % int(mall.floor_at(inside_pos)))
			var outside_pos := mall.to_global(Vector3(0.0, 0.0, MallComplex.FRONT_Z + 8.0))
			var out_view: Array[Vector3] = [outside_pos]
			mall.update_view(out_view)
			var out_ok := shell != null and shell.visible and roof != null and roof.visible and roof_snow != null and roof_snow.visible and interior != null and not interior.visible
			var floors_hidden := true
			for fr2: Node3D in floors:
				if fr2.visible:
					floors_hidden = false
			var rooms_hidden := true
			for rv2: Node in rooms_container.get_children():
				if rv2 is DungeonRoom3D and (rv2 as Node3D).visible:
					rooms_hidden = false
			var doors_hidden := true
			for dv2: Node in door_root.get_children():
				if (dv2 as Node3D).visible:
					doors_hidden = false
			var rails_closed := rail_entries.size() == fc and not ((rail_entries[0] as Dictionary)["root"] as Node3D).visible
			for ri2 in range(1, rail_entries.size()):
				if not ((rail_entries[ri2] as Dictionary)["root"] as Node3D).visible:
					rails_closed = false
			_gcheck("G_culling", "%s outside shows only the exterior shell, facade and roof" % label, out_ok and floors_hidden and rooms_hidden and doors_hidden and rails_closed, "%s outside: shell=%s roof=%s interior=%s floors_hidden=%s rooms_hidden=%s doors_hidden=%s rails_closed=%s" % [label, str(shell.visible), str(roof.visible), str(interior.visible), str(floors_hidden), str(rooms_hidden), str(doors_hidden), str(rails_closed)])
			# Local player outside, a co-op partner inside: the local view stays exterior.
			var remote_inside := mall.to_global(Vector3(0.0, MallComplex.FLOOR_HEIGHT + 0.3, 0.0))
			var mixed_view: Array[Vector3] = [outside_pos, remote_inside]
			mall.update_view(mixed_view)
			var mixed_ok := shell != null and shell.visible and interior != null and not interior.visible
			for fr3: Node3D in floors:
				if fr3.visible:
					mixed_ok = false
			_gcheck("G_culling", "%s local player outside stays exterior-only when a remote player is inside" % label, mixed_ok, "%s mixed view: shell=%s interior=%s" % [label, str(shell.visible), str(interior.visible)])
			holder.queue_free()
			await tree.process_frame

	# -- Group H: mall entrance floor geometry (no z-fighting) ------------------

	func _world_aabb(mi: MeshInstance3D) -> AABB:
		var aabb := mi.get_aabb()
		var gtf := mi.global_transform
		var out := AABB(Vector3.ZERO, Vector3.ZERO)
		for i in 8:
			var wc := gtf * aabb.get_endpoint(i)
			if i == 0:
				out = AABB(wc, Vector3.ZERO)
			else:
				out = out.expand(wc)
		return out

	func _floor_level_meshes(root_node: Node3D, min_x: float, max_x: float, min_z: float, max_z: float) -> Array:
		var out: Array = []
		if root_node == null:
			return out
		for node: Node in root_node.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var wa := _world_aabb(mi)
			if wa.end.y < 0.03 or wa.end.y > 0.25 or wa.position.y < -0.1:
				continue
			if wa.end.x < min_x or wa.position.x > max_x or wa.end.z < min_z or wa.position.z > max_z:
				continue
			var nm := str(mi.name)
			if nm.contains("Shadow") or nm.begins_with("MallFloorMedallion") or nm.begins_with("MallWalkwayInlay"):
				continue
			out.append({"name": nm, "aabb": wa})
		return out

	func _group_h() -> void:
		var holder := Node3D.new()
		tree.root.add_child(holder)
		var lot_scene := load("res://scenes/dungeon_rooms/mall_lot.tscn") as PackedScene
		var lot := lot_scene.instantiate() as Node3D
		lot.position = Vector3(0.0, 2.0, 84.0)
		holder.add_child(lot)
		var mall := MallComplex.new()
		mall.name = "MallEntrance"
		holder.add_child(mall)
		mall.build(9001)
		await tree.process_frame
		var lot_meshes := _floor_level_meshes(lot, -12.0, 12.0, 50.0, 72.0)
		var lobby := mall.find_child("MallLobby_0", true, false) as Node3D
		var lobby_meshes := _floor_level_meshes(lobby, -12.0, 12.0, 46.0, 72.0)
		var floor0 := (mall.get("_floor_roots") as Array)[0] as Node3D
		var slab_meshes := _floor_level_meshes(floor0, -12.0, 12.0, 46.0, 72.0)
		var all: Array = []
		for arr_v: Variant in [lot_meshes, lobby_meshes, slab_meshes]:
			for item_v: Variant in arr_v as Array:
				all.append(item_v)
		var bad_pairs := 0
		var first := ""
		for i in all.size():
			var a := all[i] as Dictionary
			var aa := a["aabb"] as AABB
			for j in range(i + 1, all.size()):
				var b := all[j] as Dictionary
				var bb := b["aabb"] as AABB
				var ox := minf(aa.end.x, bb.end.x) - maxf(aa.position.x, bb.position.x)
				var oz := minf(aa.end.z, bb.end.z) - maxf(aa.position.z, bb.position.z)
				if ox <= 0.02 or oz <= 0.02:
					continue
				var same_top := absf(aa.end.y - bb.end.y) < 0.003
				var same_bottom := absf(aa.position.y - bb.position.y) < 0.003
				var overlap_y := minf(aa.end.y, bb.end.y) - maxf(aa.position.y, bb.position.y)
				if same_top or same_bottom or overlap_y > 0.003:
					bad_pairs += 1
					if first == "":
						first = "%s vs %s (same_top=%s same_bottom=%s overlap_y=%.3f)" % [str(a["name"]), str(b["name"]), str(same_top), str(same_bottom), overlap_y]
		_gcheck("H_entrance", "no overlapping or coplanar floor-level meshes at the mall entrance", all.size() >= 6 and bad_pairs == 0, "%d floor meshes, %d bad pairs, first: %s" % [all.size(), bad_pairs, first])
		var plaza := _world_aabb(lot.get_node("MallPlaza") as MeshInstance3D)
		var walk := _world_aabb(lot.get_node("MallPlazaWalk") as MeshInstance3D)
		var step := _world_aabb(lot.get_node("MallStep") as MeshInstance3D)
		var lot_ok := plaza.size.x > 47.0 and walk.size.x > 5.4 and walk.size.x < 6.2 and walk.size.z > 36.0 and step.size.x > 5.0
		if lot_ok:
			# The walkway and the doorstep are solid slabs embedded 2 mm into
			# the plaza (no float gap), with distinct tops 52 mm / 72 mm above it,
			# and they stop 0.10 m apart. The walkway leads from the street gate
			# side of the lot to just before the doorstep.
			lot_ok = walk.position.y <= plaza.end.y + 0.001 and walk.position.y >= plaza.end.y - 0.01
			lot_ok = lot_ok and step.position.y <= plaza.end.y + 0.001 and step.position.y >= plaza.end.y - 0.01
			lot_ok = lot_ok and walk.end.y >= plaza.end.y + 0.04 and step.end.y >= walk.end.y + 0.01 and absf(walk.end.y - step.end.y) >= 0.01
			var swx := minf(step.end.x, walk.end.x) - maxf(step.position.x, walk.position.x)
			var swz := minf(step.end.z, walk.end.z) - maxf(step.position.z, walk.position.z)
			lot_ok = lot_ok and not (swx > 0.02 and swz > 0.02)
			lot_ok = lot_ok and step.position.z >= 60.0 - 0.01 and walk.position.z >= step.end.z + 0.05 and walk.end.z >= 100.0
		_gcheck("H_entrance", "walkway leads from the street gate to the doorstep, sits on the plaza with distinct tops and no overlap", lot_ok, "plaza top %.3f walk %.3f..%.3f z %.2f..%.2f step %.3f..%.3f step z %.2f..%.2f" % [plaza.end.y, walk.position.y, walk.end.y, walk.position.z, walk.end.z, step.position.y, step.end.y, step.position.z, step.end.z])
		var lobby_by_name: Dictionary = {}
		var trim_i := 0
		for m_v2: Variant in lobby_meshes:
			var m2 := m_v2 as Dictionary
			var nm2 := str(m2["name"])
			if nm2 == "mall_welcome_mat" or nm2 == "WelcomeMat":
				lobby_by_name["mat"] = m2["aabb"] as AABB
			elif nm2 == "LobbyRunner":
				lobby_by_name["runner"] = m2["aabb"] as AABB
			elif nm2 == "LobbyRunnerTrim":
				lobby_by_name["trim%d" % trim_i] = m2["aabb"] as AABB
				trim_i += 1
		var mat_aabb: AABB = lobby_by_name.get("mat", AABB())
		var runner_aabb: AABB = lobby_by_name.get("runner", AABB())
		var mat_ok := mat_aabb.size.x > 4.0 and mat_aabb.end.z <= 60.0 - 0.2 and runner_aabb.size.z > 10.0
		if mat_ok:
			mat_ok = mat_aabb.end.y >= runner_aabb.end.y + 0.01 and mat_aabb.position.z >= runner_aabb.end.z + 0.05
			for ti in trim_i:
				var trim_aabb: AABB = lobby_by_name.get("trim%d" % ti, AABB())
				if trim_aabb.size.x > 0.01 and mat_aabb.position.z < trim_aabb.end.z + 0.05:
					mat_ok = false
		_gcheck("H_entrance", "red WelcomeMat sits inside the lobby, 1 cm+ above the runner and clear of it", mat_ok, "mat z %.2f..%.2f y %.3f..%.3f runner z ..%.2f top %.3f" % [mat_aabb.position.z, mat_aabb.end.z, mat_aabb.position.y, mat_aabb.end.y, runner_aabb.end.z, runner_aabb.end.y])
		holder.queue_free()
		await tree.process_frame

	# -- Group I: mini-map floor-plan data -------------------------------------

	func _group_i() -> void:
		for seed_v: int in [9001, 424242]:
			var holder := Node3D.new()
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallMap_%d" % seed_v
			holder.add_child(mall)
			mall.build(seed_v)
			await tree.process_frame
			var fc := int(mall.floor_count())
			var allowed := ["walk", "lobby", "shop", "combat", "upgrade", "boss", "stair", "escalator", "elevator", "store"]
			var bounds := Rect2(-MallComplex.HALF_W, MallComplex.BACK_Z, MallComplex.HALF_W * 2.0, MallComplex.FRONT_Z - MallComplex.BACK_Z)
			var combats_per_floor: Array = []
			var cells_by_floor: Dictionary = {}
			var expected_stair: Array = []
			var expected_escalator: Array = []
			for i in fc:
				combats_per_floor.append(0)
				cells_by_floor[i] = {}
				expected_stair.append(0)
				expected_escalator.append(0)
			for n: Node in mall.find_children("*", "DungeonRoom3D", true, false):
				var rm := n as DungeonRoom3D
				var rk := str(rm.get("room_kind"))
				if rk != "stair" and rk != "escalator":
					continue
				var frange: Vector2i = mall.call("_room_floor_range", rm) as Vector2i
				for ff in range(frange.x, frange.y + 1):
					if ff < 0 or ff >= fc:
						continue
					if rk == "stair":
						expected_stair[ff] += 1
					else:
						expected_escalator[ff] += 1
			for ci in mall.cells().size():
				var cf := mall.cell_floor(ci)
				if cf < 0 or cf >= fc:
					continue
				combats_per_floor[cf] += 1
				(cells_by_floor[cf] as Dictionary)[mall.cell_name(ci)] = ci
			for f in fc:
				var data: Dictionary = mall.call("minimap_data", f) as Dictionary
				var rects: Array = data.get("rects", []) as Array
				var kinds: Dictionary = {}
				var bad := 0
				var combats: Array = []
				for rv: Variant in rects:
					var r := rv as Dictionary
					var kind := str(r.get("kind", ""))
					kinds[kind] = int(kinds.get(kind, 0)) + 1
					var x0 := float(r.get("x0", 0.0))
					var z0 := float(r.get("z0", 0.0))
					var x1 := float(r.get("x1", 0.0))
					var z1 := float(r.get("z1", 0.0))
					if not allowed.has(kind) or x1 <= x0 or z1 <= z0 or x0 < bounds.position.x - 0.6 or z0 < bounds.position.y - 0.6 or x1 > bounds.end.x + 0.6 or z1 > bounds.end.y + 0.6:
						bad += 1
					if kind == "combat":
						combats.append(r)
				var stores_expected := (mall.store_specs(f) as Array).size()
				var map_ok := int(data.get("floor", -1)) == f and int(data.get("floor_count", 0)) == fc and (data.get("bounds", Rect2()) as Rect2).is_equal_approx(bounds)
				_gcheck("I_minimap", "seed %d floor %d minimap rects are valid and inside the mall bounds" % [seed_v, f], map_ok and rects.size() > 10 and bad == 0, "seed %d f%d: floor=%s bounds=%s rects=%d bad=%d kinds=%s" % [seed_v, f, str(data.get("floor")), str(data.get("bounds")), rects.size(), bad, str(kinds.keys())])
				_gcheck("I_minimap", "seed %d floor %d minimap has walk cells, %d stores and the right rooms" % [seed_v, f, stores_expected], int(kinds.get("walk", 0)) > 0 and int(kinds.get("store", 0)) == stores_expected and int(kinds.get("combat", 0)) == int(combats_per_floor[f]) and int(kinds.get("lobby", 0)) == (1 if f == 0 else 0) and int(kinds.get("boss", 0)) == (1 if f == fc - 1 else 0) and int(kinds.get("upgrade", 0)) == (1 if f == 1 else 0), "seed %d f%d kinds=%s stores=%d/%d" % [seed_v, f, str(kinds), int(kinds.get("store", 0)), stores_expected])
				_gcheck("I_minimap", "seed %d floor %d minimap connectors: every stair/escalator room on its floors and the elevator on every floor" % [seed_v, f], int(kinds.get("stair", 0)) == int(expected_stair[f]) and int(kinds.get("escalator", 0)) == int(expected_escalator[f]) and int(kinds.get("elevator", 0)) == 1, "seed %d f%d kinds=%s expected stair=%d esc=%d" % [seed_v, f, str(kinds), int(expected_stair[f]), int(expected_escalator[f])])
				# Entrance arrows: only the big rooms and stairs/escalators, never the
				# small facade stores.
				var entrances: Array = data.get("entrances", []) as Array
				var ent_kinds: Dictionary = {}
				var ent_bad := 0
				for ev: Variant in entrances:
					if not (ev is Dictionary):
						ent_bad += 1
						continue
					var e := ev as Dictionary
					var ex := float(e.get("x", 0.0))
					var ez := float(e.get("z", 0.0))
					var edx := float(e.get("dx", 0.0))
					var edz := float(e.get("dz", 0.0))
					if not is_finite(ex) or not is_finite(ez) or not is_finite(edx) or not is_finite(edz):
						ent_bad += 1
						continue
					if ex < bounds.position.x - 0.6 or ex > bounds.end.x + 0.6 or ez < bounds.position.y - 0.6 or ez > bounds.end.y + 0.6:
						ent_bad += 1
					if absf(Vector2(edx, edz).length() - 1.0) > 0.001:
						ent_bad += 1
					var ek := str(e.get("kind", ""))
					ent_kinds[ek] = int(ent_kinds.get(ek, 0)) + 1
				_gcheck("I_minimap", "seed %d floor %d minimap entrances: small facade stores are not marked as entrances" % [seed_v, f], ent_bad == 0 and int(ent_kinds.get("store", 0)) == 0 and not ent_kinds.has("store"), "seed %d f%d entrance kinds=%s bad=%d" % [seed_v, f, str(ent_kinds), ent_bad])
				var room_arrows_ok := true
				if f == 0:
					room_arrows_ok = int(ent_kinds.get("lobby", 0)) >= 1 and int(ent_kinds.get("entrance", 0)) == 1
				if f == 1:
					room_arrows_ok = room_arrows_ok and int(ent_kinds.get("upgrade", 0)) == 1
				if f == fc - 1:
					room_arrows_ok = room_arrows_ok and int(ent_kinds.get("boss", 0)) == 1
				if f >= 1:
					room_arrows_ok = room_arrows_ok and (int(ent_kinds.get("stair", 0)) + int(ent_kinds.get("escalator", 0))) >= 1
				_gcheck("I_minimap", "seed %d floor %d minimap entrances: big rooms and stair/escalator doors have arrows" % [seed_v, f], room_arrows_ok, "seed %d f%d entrance kinds=%s" % [seed_v, f, str(ent_kinds)])
				var combat_names_ok := combats.size() == int(combats_per_floor[f])
				if combat_names_ok:
					for c_rec_v: Variant in combats:
						var c_rec := c_rec_v as Dictionary
						if not (cells_by_floor[f] as Dictionary).has(str(c_rec.get("label", ""))) or bool(c_rec.get("cleared", true)):
							combat_names_ok = false
				_gcheck("I_minimap", "seed %d floor %d minimap combat store labels match the cells and start uncleared" % [seed_v, f], combat_names_ok, "seed %d f%d combats=%s" % [seed_v, f, str(combats)])
			var flat_ok := true
			for cf2 in fc:
				var wp: Vector3 = mall.to_global(Vector3(0.0, float(cf2) * MallComplex.FLOOR_HEIGHT + 0.4, 0.0))
				if int(mall.floor_at(wp)) != cf2:
					flat_ok = false
			_gcheck("I_minimap", "seed %d floor_at maps each mall floor height to its floor index" % seed_v, flat_ok, "floor_at mismatch")
			mall.on_cell_cleared(0)
			var d0: Dictionary = mall.call("minimap_data", 0) as Dictionary
			var cleared_name := mall.cell_name(0)
			var cleared_ok := false
			for rv2: Variant in d0.get("rects", []) as Array:
				var r2 := rv2 as Dictionary
				if str(r2.get("kind", "")) == "combat":
					if str(r2.get("label", "")) == cleared_name:
						cleared_ok = bool(r2.get("cleared", false))
					elif bool(r2.get("cleared", false)):
						cleared_ok = false
			_gcheck("I_minimap", "seed %d minimap marks cleared combat store '%s' as cleared" % [seed_v, cleared_name], cleared_ok and mall.cell_is_cleared(0), "cleared store %s not reflected" % cleared_name)
			holder.queue_free()
			await tree.process_frame

	# -- Group J: 3..10 floor scaling + hidden shop pickups ---------------------

	func _group_j() -> void:
		var seed_v := 9001
		for fc in range(MallComplex.MIN_FLOORS, MallComplex.MAX_FLOORS + 1):
			var holder := Node3D.new()
			tree.root.add_child(holder)
			var mall := MallComplex.new()
			mall.name = "MallScale_%d" % fc
			holder.add_child(mall)
			mall.build(seed_v, fc)
			await tree.process_frame
			var got := int(mall.floor_count())
			var rooms := _core_rooms(mall)
			var layout_issues := _layout_issues(mall, rooms)
			_gcheck("J_scaling_pickups", "forced %d-floor mall builds with %d floors, all rooms/connectors and no layout issues" % [fc, fc], got == fc and layout_issues.is_empty(), "fc=%d got=%d issues=%s" % [fc, got, ", ".join(PackedStringArray(layout_issues))])
			var boss_floor := -1
			for rv: Variant in rooms:
				if str((rv as Node3D).get("room_kind")) == "boss":
					boss_floor = _room_floor(mall, rv as Node3D)
			_gcheck("J_scaling_pickups", "forced %d-floor mall puts the boss grotto on the top floor %d" % [fc, fc - 1], boss_floor == fc - 1, "boss floor %d" % boss_floor)
			var signs := mall.find_children("MallFloorSign*", "Node3D", true, false)
			var sign_texts: Array = []
			var sign_ok := signs.size() == fc
			for sv: Node in signs:
				var lbl := sv.get_node_or_null("Text") as Label3D
				sign_texts.append(lbl.text if lbl != null else "?")
				if lbl == null or not lbl.text.begins_with("FLOOR "):
					sign_ok = false
			if not sign_texts.has("FLOOR %d" % fc):
				sign_ok = false
			_gcheck("J_scaling_pickups", "forced %d-floor mall has a FLOOR sign for every floor up to FLOOR %d" % [fc, fc], sign_ok, "signs=%s" % str(sign_texts))
			var sub := mall.find_child("MallSubSign", true, false)
			var sub_lbl := (sub.get_node_or_null("Text") as Label3D) if sub != null else null
			_gcheck("J_scaling_pickups", "forced %d-floor mall facade sub-sign reads '%d FLOORS OF SHOPS'" % [fc, fc], sub_lbl != null and sub_lbl.text == "%d FLOORS OF SHOPS" % fc, "sub sign=%s" % (sub_lbl.text if sub_lbl != null else "missing"))
			var picks: Array = mall.hidden_pickups()
			var specs: Array = mall.store_specs() as Array
			var hearts := 0
			var cards_n := 0
			var ids_ok := true
			var place_ok := true
			var store_hits := {}
			for pv: Variant in picks:
				var pd := pv as Dictionary
				var pk := str(pd.get("kind", ""))
				var pid := str(pd.get("card_id", ""))
				if pk == "heart":
					hearts += 1
				else:
					cards_n += 1
					if not Upgrades.UPGRADE_IDS.has(pid):
						ids_ok = false
				var lpos: Vector3 = mall.to_local(pd["position"] as Vector3)
				var pf := int(pd.get("floor", -1))
				var in_store := false
				for sv2: Variant in specs:
					var sd := sv2 as Dictionary
					if int(sd["floor"]) != pf:
						continue
					if (sd["rect"] as Rect2).has_point(Vector2(lpos.x, lpos.z)):
						in_store = true
						store_hits[int(sd["index"])] = true
						break
				if not in_store or absf(lpos.y - (float(pf) * MallComplex.FLOOR_HEIGHT + 0.96)) > 0.25:
					place_ok = false
			_gcheck("J_scaling_pickups", "forced %d-floor mall hides hearts and cards in some (not all) small stores" % fc, hearts >= 1 and cards_n >= 1 and store_hits.size() < specs.size() and ids_ok, "hearts=%d cards=%d stores_with=%d/%d ids_ok=%s" % [hearts, cards_n, store_hits.size(), specs.size(), str(ids_ok)])
			_gcheck("J_scaling_pickups", "forced %d-floor mall hidden pickups sit inside their store floors at pickup height" % fc, place_ok, "%d pickups checked" % picks.size())
			# Pickups must sit clear of fixtures inside their store and carry an
			# Area3D trigger on the player layer so walking into one picks it up.
			var spec_by_node_j: Dictionary = {}
			for spec_vj: Variant in specs:
				var sdj := spec_vj as Dictionary
				spec_by_node_j[sdj.get("node")] = sdj
			var trigger_ok := true
			var clear_ok := true
			var clear_detail := ""
			for pn_v: Variant in mall.find_children("HiddenShopPickup_*", "Node3D", true, false):
				var pn := pn_v as Node3D
				var trigger := pn.get_node_or_null("PickupTrigger") as Area3D
				if trigger == null or trigger.collision_mask != 2 or not trigger.monitoring:
					trigger_ok = false
				var sroot := pn.get_parent() as Node3D
				if sroot == null or not spec_by_node_j.has(sroot):
					clear_ok = false
					continue
				var plocal := sroot.to_local(pn.global_position)
				for fr_v: Variant in sroot.get_meta("fixture_rects", []) as Array:
					if (fr_v as Rect2).grow(0.18).has_point(Vector2(plocal.x, plocal.z)):
						clear_ok = false
						if clear_detail == "":
							clear_detail = "pickup at store-local (%.2f, %.2f) overlaps a fixture" % [plocal.x, plocal.z]
						break
			_gcheck("J_scaling_pickups", "forced %d-floor mall hidden pickups sit clear of store fixtures and have a player-contact trigger" % fc, trigger_ok and clear_ok, "trigger_ok=%s clear_ok=%s %s" % [str(trigger_ok), str(clear_ok), clear_detail])
			var expected_shoppers := int(MallComplex.LOBBY_SHOPPER_COUNT)
			for fi in fc:
				expected_shoppers += int(MallComplex.FLOOR_SHOPPER_COUNTS[fi]) if fi < MallComplex.FLOOR_SHOPPER_COUNTS.size() else int(MallComplex.EXTRA_FLOOR_SHOPPER_COUNT)
			var shoppers_j := mall.shoppers()
			var happy_j := 0
			var stressed_j := 0
			for sjv: Variant in shoppers_j:
				if (sjv as MallShopper).mood == "happy":
					happy_j += 1
				else:
					stressed_j += 1
			_gcheck("J_scaling_pickups", "forced %d-floor mall is busy with %d shoppers (happy and stressed)" % [fc, expected_shoppers], shoppers_j.size() == expected_shoppers and happy_j > 0 and stressed_j > 0, "got %d shoppers (%d happy, %d stressed), expected %d" % [shoppers_j.size(), happy_j, stressed_j, expected_shoppers])
			holder.queue_free()
			await tree.process_frame
		# Collection protocol: handler accepts -> consumed + signal; rejects -> stays; no handler -> stays.
		var holder_p := Node3D.new()
		tree.root.add_child(holder_p)
		var mall_p := MallComplex.new()
		mall_p.name = "MallPickupProtocol"
		holder_p.add_child(mall_p)
		mall_p.build(9001, 3)
		await tree.process_frame
		var calls: Array = []
		var state := {"accept": true}
		mall_p.shop_pickup_handler = func(kind: String, id: String) -> bool:
			calls.append([kind, id])
			return bool(state["accept"])
		var collected: Array = []
		var taken: Array = []
		mall_p.shop_pickup_collected.connect(func(kind: String, id: String) -> void:
			collected.append([kind, id])
		)
		mall_p.shop_pickup_taken.connect(func(kind: String, id: String, pos: Vector3) -> void:
			taken.append([kind, id, pos])
		)
		var probe := Node3D.new()
		probe.name = "PickupProbePlayer"
		tree.root.add_child(probe)
		probe.add_to_group("player")
		var picks_p: Array = mall_p.hidden_pickups()
		var before := picks_p.size()
		var target: Dictionary = picks_p[0] as Dictionary
		calls.clear()
		probe.global_position = target["position"] as Vector3
		await tree.physics_frame
		await tree.physics_frame
		await tree.physics_frame
		_gcheck("J_scaling_pickups", "touching a hidden pickup with an accepting handler consumes it, calls the handler and emits collected", calls.size() == 1 and str(calls[0][0]) == str(target["kind"]) and str(calls[0][1]) == str(target["card_id"]) and collected.size() == 1 and int(mall_p.hidden_pickup_count()) == before - 1, "calls=%s collected=%s count=%d/%d" % [str(calls), str(collected), int(mall_p.hidden_pickup_count()), before])
		_gcheck("J_scaling_pickups", "consuming a hidden pickup emits shop_pickup_taken with its world position", taken.size() == 1 and str(taken[0][0]) == str(target["kind"]) and str(taken[0][1]) == str(target["card_id"]) and (taken[0][2] as Vector3).distance_to(target["position"] as Vector3) < 0.1, "taken=%s target=%s" % [str(taken), str(target)])
		state["accept"] = false
		var picks_r: Array = mall_p.hidden_pickups()
		var target2: Dictionary = {}
		for pv2: Variant in picks_r:
			var pd2 := pv2 as Dictionary
			if (pd2["position"] as Vector3).distance_to(probe.global_position) > 2.0:
				target2 = pd2
				break
		calls.clear()
		var collected_before := collected.size()
		probe.global_position = target2.get("position", Vector3.ZERO) as Vector3
		await tree.physics_frame
		await tree.physics_frame
		await tree.physics_frame
		_gcheck("J_scaling_pickups", "a hidden pickup stays in place when the handler rejects it (e.g. full hearts)", not target2.is_empty() and calls.size() >= 1 and str(calls[0][0]) == str(target2.get("kind", "")) and collected.size() == collected_before and int(mall_p.hidden_pickup_count()) == before - 1, "calls=%d target=%s count=%d" % [calls.size(), str(target2), int(mall_p.hidden_pickup_count())])
		mall_p.shop_pickup_handler = Callable()
		var picks_n: Array = mall_p.hidden_pickups()
		var target3: Dictionary = {}
		for pv3: Variant in picks_n:
			var pd3 := pv3 as Dictionary
			if (pd3["position"] as Vector3).distance_to(probe.global_position) > 2.0:
				target3 = pd3
				break
		calls.clear()
		probe.global_position = target3.get("position", Vector3.ZERO) as Vector3
		await tree.physics_frame
		await tree.physics_frame
		_gcheck("J_scaling_pickups", "a hidden pickup does nothing without a handler", not target3.is_empty() and calls.is_empty() and int(mall_p.hidden_pickup_count()) == before - 1, "calls=%d count=%d" % [calls.size(), int(mall_p.hidden_pickup_count())])
		# Real player body (CharacterBody3D on the player layer, group "player")
		# walking into a pickup triggers it on contact.
		var body_pickup: Node3D = null
		for pn_v: Variant in mall_p.find_children("HiddenShopPickup_*", "Node3D", true, false):
			var pn := pn_v as Node3D
			if pn != null and pn.global_position.distance_to(probe.global_position) > 2.0:
				body_pickup = pn
				break
		mall_p.shop_pickup_handler = func(kind: String, id: String) -> bool:
			calls.append([kind, id])
			return true
		var body := CharacterBody3D.new()
		body.name = "ContactProbePlayer"
		body.collision_layer = 2
		body.collision_mask = 1
		body.add_to_group("player")
		var cap := CapsuleShape3D.new()
		cap.radius = 0.36
		cap.height = 1.25
		var body_cs := CollisionShape3D.new()
		body_cs.shape = cap
		body_cs.position = Vector3(0.0, 0.66, 0.0)
		body.add_child(body_cs)
		tree.root.add_child(body)
		var body_target := body_pickup.global_position if body_pickup != null else Vector3.ZERO
		var floor_pos := Vector3(body_target.x, body_target.y - 0.96, body_target.z)
		body.global_position = floor_pos + Vector3(0.0, 0.0, 1.6)
		calls.clear()
		var collected_before_body := collected.size()
		var taken_before_body := taken.size()
		for step in 16:
			body.global_position = body.global_position.move_toward(floor_pos, 0.12)
			await tree.physics_frame
			if calls.size() >= 1:
				break
		await tree.physics_frame
		_gcheck("J_scaling_pickups", "a player body walking into a hidden pickup triggers it on contact", body_pickup != null and calls.size() == 1 and collected.size() == collected_before_body + 1 and taken.size() == taken_before_body + 1 and int(mall_p.hidden_pickup_count()) == before - 2, "calls=%s collected=%d->%d taken=%d->%d count=%d" % [str(calls), collected_before_body, collected.size(), taken_before_body, taken.size(), int(mall_p.hidden_pickup_count())])
		# Removing a pickup another peer collected grants nothing and is idempotent.
		var target_rm: Dictionary = {}
		for pv_rm: Variant in mall_p.hidden_pickups():
			var pd_rm := pv_rm as Dictionary
			var ppos_rm: Vector3 = pd_rm["position"] as Vector3
			if ppos_rm.distance_to(probe.global_position) > 2.0 and ppos_rm.distance_to(body.global_position) > 2.0:
				target_rm = pd_rm
				break
		calls.clear()
		var collected_before_rm := collected.size()
		var taken_before_rm := taken.size()
		var count_before_rm := int(mall_p.hidden_pickup_count())
		var rm_pos: Vector3 = target_rm.get("position", Vector3.ZERO) as Vector3
		var rem1 := mall_p.remove_shop_pickup_near(rm_pos, 0.5)
		var rem2 := mall_p.remove_shop_pickup_near(rm_pos, 0.5)
		_gcheck("J_scaling_pickups", "remove_shop_pickup_near frees a hidden pickup with no handler call, signal or reward", not target_rm.is_empty() and rem1 and not rem2 and int(mall_p.hidden_pickup_count()) == count_before_rm - 1 and calls.is_empty() and collected.size() == collected_before_rm and taken.size() == taken_before_rm, "target=%s rem=%s/%s count=%d->%d calls=%d collected_delta=%d taken_delta=%d" % [str(target_rm), str(rem1), str(rem2), count_before_rm, int(mall_p.hidden_pickup_count()), calls.size(), collected.size() - collected_before_rm, taken.size() - taken_before_rm])
		body.queue_free()
		probe.queue_free()
		await tree.process_frame
		holder_p.queue_free()
		await tree.process_frame

	# -- Driver ----------------------------------------------------------------

	func run_all() -> void:
		await _group_a()
		await _group_b()
		await _group_c()
		await _group_d()
		await _group_e()
		await _group_f()
		await _group_g()
		await _group_h()
		await _group_i()
		await _group_j()
		_report()
