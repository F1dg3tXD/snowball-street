extends SceneTree
## Street traffic and sidewalk pedestrian density check for Snowball Street.
##
## Run either way:
##   godot --headless --path . -s tests/street_crowd_check.gd
##   godot --headless --path . res://tests/street_crowd_check.tscn
##
## Prints `STREET_CROWD checks=<N> fails=<M>` as the last line. Exit code 0 =
## all checks passed, 1 = at least one failed.

## Entry point for tests/street_crowd_check.tscn (the scene root is a Node
## because a SceneTree script cannot be attached to a scene node directly).
static func make_runner(tree: SceneTree) -> Variant:
	return StreetCrowdHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	await runner.run_all()
	quit(int(runner.exit_code))


class StreetCrowdHarness:
	extends RefCounted

	const SEED_MAIN := 12345
	const SEED_OTHER := 7
	const MIN_CARS := 40
	const MIN_PEDESTRIANS := 120
	const MIN_PER_LOOP := 3
	const MAX_PER_LOOP := 5
	const SIM_FRAMES := 180

	var tree: SceneTree
	var checks := 0
	var fails := 0
	var exit_code := 0
	var _fail_lines: Array[String] = []

	func _init(p_tree: SceneTree) -> void:
		tree = p_tree

	func _check(name: String, ok: bool, detail: String = "") -> void:
		checks += 1
		if ok:
			print("PASS %s" % name)
			return
		fails += 1
		var line := name if detail == "" else "%s: %s" % [name, detail]
		_fail_lines.append(line)
		print("FAIL %s" % line)

	func _build(seed_value: int, node_name: String) -> Dictionary:
		var t0 := Time.get_ticks_msec()
		var nb := Neighborhood.new()
		nb.name = node_name
		tree.root.add_child(nb)
		nb.build(seed_value)
		var ms := Time.get_ticks_msec() - t0
		return {"nb": nb, "ms": ms}

	func _car_overlaps(pos_a: Vector3, dir_a: Vector3, pos_b: Vector3, dir_b: Vector3) -> bool:
		var ax := 1.75 if absf(dir_a.x) > 0.5 else 0.95
		var az := 0.95 if absf(dir_a.x) > 0.5 else 1.75
		var bx := 1.75 if absf(dir_b.x) > 0.5 else 0.95
		var bz := 0.95 if absf(dir_b.x) > 0.5 else 1.75
		return absf(pos_b.x - pos_a.x) < ax + bx and absf(pos_b.z - pos_a.z) < az + bz

	func _check_cars(nb: Neighborhood, tag: String) -> void:
		var cars := nb.traffic_cars()
		var runs := nb.traffic_runs()
		_check("%s: spawns many cars along many street runs" % tag, cars.size() >= MIN_CARS and cars.size() <= StreetTraffic.MAX_CARS and runs.size() >= 6, "cars=%d max=%d runs=%d" % [cars.size(), StreetTraffic.MAX_CARS, runs.size()])
		var fwd := 0
		var back := 0
		var lanes_ok := true
		var grid_lines_ok := runs.size() > 0
		var min_lane := 1.0e9
		var start_overlaps := 0
		for i in cars.size():
			var car := cars[i]
			if absf(car.direction.x) > 0.5:
				if car.direction.x > 0.0:
					fwd += 1
				else:
					back += 1
			else:
				if car.direction.z > 0.0:
					fwd += 1
				else:
					back += 1
			# Same lane: same direction and on one street lane line.
			for j in range(i + 1, cars.size()):
				var other := cars[j]
				var rel := other.global_position - car.global_position
				var same_lane := car.direction.dot(other.direction) > 0.99 and absf(rel.dot(car.direction.cross(Vector3.UP))) < 0.5
				if same_lane:
					min_lane = minf(min_lane, rel.length())
				if _car_overlaps(car.global_position, car.direction, other.global_position, other.direction):
					start_overlaps += 1
			var on_run := false
			for run_d: Dictionary in runs:
				if absf((run_d["dir"] as Vector3).dot(car.direction)) < 0.99:
					continue
				var ra: Vector3 = run_d["start_center"] as Vector3
				var rb: Vector3 = run_d["end_center"] as Vector3
				if absf(car.direction.x) > 0.5:
					if absf(absf(car.global_position.z - ra.z) - StreetTraffic.LANE_OFFSET) < 0.05 and car.global_position.x >= minf(ra.x, rb.x) - 8.0 and car.global_position.x <= maxf(ra.x, rb.x) + 8.0:
						on_run = true
				else:
					if absf(absf(car.global_position.x - ra.x) - StreetTraffic.LANE_OFFSET) < 0.05 and car.global_position.z >= minf(ra.z, rb.z) - 8.0 and car.global_position.z <= maxf(ra.z, rb.z) + 8.0:
						on_run = true
			if not on_run:
				lanes_ok = false
			var car_gx := int(round(car.global_position.x / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var car_gz := int(round(car.global_position.z / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			if (absf(car.direction.x) > 0.5 and car_gz % 4 != 0) or (absf(car.direction.z) > 0.5 and car_gx % 4 != 0):
				grid_lines_ok = false
		_check("%s: cars drive both directions on paved right-hand lanes" % tag, fwd > 0 and back > 0 and lanes_ok, "fwd=%d back=%d lanes_ok=%s" % [fwd, back, str(lanes_ok)])
		_check("%s: every car drives along the main street grid lines" % tag, grid_lines_ok, "runs=%d" % runs.size())
		_check("%s: no cars start overlapping and same-lane spacing is clear" % tag, start_overlaps == 0 and min_lane >= StreetTraffic.MIN_CAR_SPACING - 0.05, "overlaps=%d min_lane=%.1f" % [start_overlaps, min_lane])

	func _simulate_traffic(nb: Neighborhood) -> void:
		var cars := nb.traffic_cars()
		if cars.is_empty():
			return
		var moved: Array[bool] = []
		var prev: Array[Vector3] = []
		for car: TrafficCar in cars:
			moved.append(false)
			prev.append(car.global_position)
		var overlap_frames := 0
		for f in SIM_FRAMES:
			await tree.physics_frame
			for ci in cars.size():
				var car := cars[ci]
				if car.global_position.distance_to(prev[ci]) > 0.04:
					moved[ci] = true
				prev[ci] = car.global_position
			for ci in cars.size():
				for cj in range(ci + 1, cars.size()):
					if _car_overlaps(cars[ci].global_position, cars[ci].direction, cars[cj].global_position, cars[cj].direction):
						overlap_frames += 1
		var moved_count := 0
		for m: bool in moved:
			if m:
				moved_count += 1
		_check("traffic cars drive and never overlap over %.1f s" % (float(SIM_FRAMES) / 60.0), overlap_frames == 0 and moved_count >= cars.size() - 2, "overlap_frames=%d moved=%d/%d" % [overlap_frames, moved_count, cars.size()])

	func _check_pedestrians(nb: Neighborhood, tag: String) -> void:
		var peds := nb.pedestrians()
		var loops := nb.pedestrian_loops()
		_check("%s: spawns many sidewalk pedestrians" % tag, peds.size() >= MIN_PEDESTRIANS and loops.size() >= 30, "peds=%d loops=%d" % [peds.size(), loops.size()])
		var loop_keys: Dictionary = {}
		for loop_v: Variant in loops:
			var pts: Array = loop_v as Array
			if not pts.is_empty():
				loop_keys[str(pts[0])] = 0
		var in_group := true
		var street_ok := true
		var spread_ok := true
		var loop_use: Dictionary = {}
		for loop_key: String in loop_keys.keys():
			loop_use[loop_key] = 0
		for ped: MallShopper in peds:
			if not ped.is_in_group("shoppers"):
				in_group = false
			if ped.clamp_to_mall:
				street_ok = false
			if ped.waypoints.size() != 16:
				street_ok = false
				continue
			var key := str(ped.waypoints[0])
			if not loop_keys.has(key):
				street_ok = false
				continue
			loop_use[key] = int(loop_use.get(key, 0)) + 1
		var min_use := 999999
		var max_use := 0
		for key2: String in loop_use.keys():
			var n := int(loop_use[key2])
			min_use = mini(min_use, n)
			max_use = maxi(max_use, n)
			if n < MIN_PER_LOOP or n > MAX_PER_LOOP:
				spread_ok = false
		_check("%s: pedestrians are street shoppers on sidewalk loops, spread 3-5 per block" % tag, in_group and street_ok and spread_ok, "group=%s street=%s spread=%s min=%d max=%d" % [str(in_group), str(street_ok), str(spread_ok), min_use, max_use])
		# Every walker stands on its sidewalk loop ring (within 0.25 m of a
		# segment between two of its loop waypoints) and outside the districts.
		var on_ring := true
		var in_district := 0
		for ped2: MallShopper in peds:
			if nb.district_of(ped2.global_position) != "":
				in_district += 1
				continue
			var nearest := 1.0e9
			var pts2 := ped2.waypoints
			for wi in pts2.size():
				var a := pts2[wi]
				var b := pts2[(wi + 1) % pts2.size()]
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var len2 := maxf(ab.length_squared(), 0.0001)
				var t := clampf((Vector2(ped2.position.x - a.x, ped2.position.z - a.z).dot(ab)) / len2, 0.0, 1.0)
				var closest := Vector2(a.x, a.z) + ab * t
				nearest = minf(nearest, closest.distance_to(Vector2(ped2.position.x, ped2.position.z)))
			if nearest > 0.25:
				on_ring = false
				break
		_check("%s: every pedestrian stays on its sidewalk loop outside districts" % tag, on_ring and in_district == 0, "in_district=%d" % in_district)

	func _check_lanes_clear(nb: Neighborhood, tag: String) -> void:
		var runs := nb.traffic_runs()
		var hits := 0
		for group_name: String in ["physics_props", "cover"]:
			for node: Node in tree.get_nodes_in_group(group_name):
				var n3 := node as Node3D
				if n3 == null or str(n3.get_path()).contains("/MallComplex/"):
					continue
				for run_d: Dictionary in runs:
					if StreetTraffic.run_rect(run_d, 3.4).has_point(Vector2(n3.global_position.x, n3.global_position.z)):
						hits += 1
						break
		_check("%s: street props and covers stay out of traffic lanes" % tag, hits == 0, "lane_hits=%d" % hits)

	func _signature(nb: Neighborhood) -> String:
		var parts: Array[String] = []
		for car: TrafficCar in nb.traffic_cars():
			parts.append("c:%.2f,%.2f,%.2f" % [car.global_position.x, car.global_position.z, car.speed])
		for ped: MallShopper in nb.pedestrians():
			parts.append("p:%.2f,%.2f,%d" % [ped.position.x, ped.position.z, ped.waypoint_index])
		return "|".join(parts)

	func run_all() -> void:
		var first := _build(SEED_MAIN, "StreetCrowdMain")
		var nb: Neighborhood = first["nb"] as Neighborhood
		var ms := int(first["ms"])
		var peds0 := nb.pedestrian_count()
		var cars0 := nb.traffic_cars().size()
		var sig_a := _signature(nb)
		print("STREET_CROWD seed=%d build_ms=%d cars=%d pedestrians=%d loops=%d" % [SEED_MAIN, ms, cars0, peds0, nb.pedestrian_loops().size()])
		_check("neighborhood build time stays reasonable", ms < 8000, "build_ms=%d" % ms)
		await tree.process_frame
		_check_cars(nb, "seed %d" % SEED_MAIN)
		await _simulate_traffic(nb)
		_check_pedestrians(nb, "seed %d" % SEED_MAIN)
		_check_lanes_clear(nb, "seed %d" % SEED_MAIN)
		nb.queue_free()
		await tree.process_frame

		var again := _build(SEED_MAIN, "StreetCrowdAgain")
		var nb2: Neighborhood = again["nb"] as Neighborhood
		var sig_b := _signature(nb2)
		await tree.process_frame
		_check("same seed spawns identical traffic and pedestrians", sig_a == sig_b and nb2.pedestrian_count() == peds0 and nb2.traffic_cars().size() == cars0, "cars=%d/%d peds=%d/%d" % [cars0, nb2.traffic_cars().size(), peds0, nb2.pedestrian_count()])
		nb2.queue_free()
		await tree.process_frame

		var other := _build(SEED_OTHER, "StreetCrowdOther")
		var nb3: Neighborhood = other["nb"] as Neighborhood
		var ms3 := int(other["ms"])
		print("STREET_CROWD seed=%d build_ms=%d cars=%d pedestrians=%d loops=%d" % [SEED_OTHER, ms3, nb3.traffic_cars().size(), nb3.pedestrian_count(), nb3.pedestrian_loops().size()])
		await tree.process_frame
		_check("second seed also builds in reasonable time", ms3 < 8000, "build_ms=%d" % ms3)
		_check_cars(nb3, "seed %d" % SEED_OTHER)
		_check_pedestrians(nb3, "seed %d" % SEED_OTHER)
		_check_lanes_clear(nb3, "seed %d" % SEED_OTHER)
		nb3.queue_free()
		await tree.process_frame

		exit_code = 1 if fails > 0 else 0
		print("STREET_CROWD checks=%d fails=%d" % [checks, fails])
