class_name StreetTraffic
extends Node3D
## Street traffic for the generated neighborhood. Builds seeded car routes
## from the generated 1x1 street corridor cells (straight paved runs of at
## least 3 cells), so every car drives on real street paving and never
## through district blocks, houses or the mall lot.
##
## Each chosen run gets cars in both directions, each in its right-hand lane
## (`LANE_OFFSET` from the street centreline); long runs get several evenly
## spaced cars per lane up to `MAX_CARS`. Speeds, colours and starting
## progress are deterministic for the seed, so online co-op peers see the same
## traffic. The cars themselves are `TrafficCar` nodes in the "traffic_cars"
## group.

const CELL_SIZE := 16.0
const GRID_SIZE := 29
const GRID_HALF_CELLS := 14.0
const MIN_RUN_CELLS := 3
## Grid runs shorter than this are stubs around the mall or district footprints;
## they are left out of traffic selection so lanes keep comfortable spacing.
const MIN_TRAFFIC_RUN_CELLS := 6
const MAX_CARS := 128
## Street runs that get a pair of cars (one per direction) before extras.
const MAX_RUNS := 18
## Cap of cars in one lane so a single long street is not packed wall to wall.
const MAX_CARS_PER_LANE := 4
## Closest average spacing between two cars in the same lane (metres).
const MIN_CAR_SPACING := 14.0
const LANE_OFFSET := 2.4
## How far a car centre travels into the first/last cell (keeps the whole car
## on the paved cell edge: 5.8 + 1.75 m car half length < 8 m cell half).
const RUN_EDGE_MARGIN := 5.8
## Footprint padding used to keep freshly spawned cars from overlapping.
const SPAWN_CLEAR_PAD := 0.4
const SPEED_MIN := 7.5
const SPEED_MAX := 10.0
## Clear strip kept free of new cover/props along each lane (m from centreline).
const LANE_CLEAR_HALF := 5.5
## Street grid lines (rows/columns) inside the outer ring. Traffic prefers
## these so cars drive around the district blocks and through the crossings
## the kid walks over, not only on the far outer ring.
const INNER_LINES: Array[int] = [4, 8]

var _cars: Array[TrafficCar] = []


## Maximal straight runs of >= MIN_RUN_CELLS corridor cells, in world space.
## Each run entry: {"dir": Vector3, "start_center": Vector3, "end_center": Vector3,
## "cells": int, "axis": "h"|"v", "line": int}.
static func find_runs(cells: Array[Vector2i]) -> Array[Dictionary]:
	var has: Dictionary = {}
	for c: Vector2i in cells:
		has[c] = true
	var runs: Array[Dictionary] = []
	for row in GRID_SIZE:
		var col := 0
		while col < GRID_SIZE:
			if not has.has(Vector2i(col, row)):
				col += 1
				continue
			var start_c := col
			while col < GRID_SIZE and has.has(Vector2i(col, row)):
				col += 1
			var count := col - start_c
			if count >= MIN_RUN_CELLS:
				runs.append({
					"dir": Vector3(1.0, 0.0, 0.0),
					"start_center": _cell_center(start_c, row),
					"end_center": _cell_center(col - 1, row),
					"cells": count, "axis": "h", "line": row,
				})
	for column in GRID_SIZE:
		var row2 := 0
		while row2 < GRID_SIZE:
			if not has.has(Vector2i(column, row2)):
				row2 += 1
				continue
			var start_r := row2
			while row2 < GRID_SIZE and has.has(Vector2i(column, row2)):
				row2 += 1
			var count2 := row2 - start_r
			if count2 >= MIN_RUN_CELLS:
				runs.append({
					"dir": Vector3(0.0, 0.0, 1.0),
					"start_center": _cell_center(column, start_r),
					"end_center": _cell_center(column, row2 - 1),
					"cells": count2, "axis": "v", "line": column,
				})
	return runs


## World XZ rectangle covering the paved street strip of one run, grown by
## `half_width` around the street centreline.
static func run_rect(run: Dictionary, half_width: float = LANE_CLEAR_HALF) -> Rect2:
	var a: Vector3 = run["start_center"] as Vector3
	var b: Vector3 = run["end_center"] as Vector3
	var half_cell := CELL_SIZE * 0.5
	if str(run["axis"]) == "h":
		var x0 := minf(a.x, b.x) - half_cell
		var x1 := maxf(a.x, b.x) + half_cell
		return Rect2(x0, a.z - half_width, x1 - x0, half_width * 2.0)
	var z0 := minf(a.z, b.z) - half_cell
	var z1 := maxf(a.z, b.z) + half_cell
	return Rect2(a.x - half_width, z0, half_width * 2.0, z1 - z0)


static func _cell_center(gx: int, gz: int) -> Vector3:
	return Vector3((float(gx) - GRID_HALF_CELLS) * CELL_SIZE, 0.0, (float(gz) - GRID_HALF_CELLS) * CELL_SIZE)


## Build the traffic for `seed_value` on the given corridor cells. `focus` is
## the player's start point: inner street runs near it are picked first so a
## car is a real threat in the playable area, not only on the far outer ring.
## Clears any previous cars and children.
func setup(seed_value: int, cells: Array[Vector2i], focus: Vector3 = Vector3.ZERO) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_cars.clear()
	var runs := find_runs(cells)
	if runs.is_empty():
		return
	# Keep traffic on the main 29 x 29 street grid lines (rows/columns 0, 4, 8
	# ... 28). SimpleDungeons also routes a few off-grid corridor tiles; cars
	# there are not on the street grid the mini-map and road shader expect.
	var grid_runs: Array[Dictionary] = []
	for run: Dictionary in runs:
		if int(run["line"]) % 4 == 0 and int(run["cells"]) >= MIN_TRAFFIC_RUN_CELLS:
			grid_runs.append(run)
	if grid_runs.is_empty():
		for run: Dictionary in runs:
			if int(run["line"]) % 4 == 0:
				grid_runs.append(run)
	if not grid_runs.is_empty():
		runs = grid_runs
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) ^ 0x54524146
	# Inner street runs first (they pass the district blocks and gates), then
	# the runs closest to the player start, then the longest runs, with a
	# seeded shuffle for ties.
	var ranked: Array[Dictionary] = []
	for i in runs.size():
		var run: Dictionary = runs[i]
		var a: Vector3 = run["start_center"] as Vector3
		var b: Vector3 = run["end_center"] as Vector3
		var mid := (a + b) * 0.5
		var along := clampf((focus - a).dot((b - a).normalized()), 0.0, (b - a).length())
		var closest := a + (b - a).normalized() * along
		ranked.append({
			"index": i, "rank": rng.randf(),
			"inner": 1 if INNER_LINES.has(int(run["line"])) else 0,
			"dist": Vector2(closest.x - focus.x, closest.z - focus.z).length(),
			"mid_dist": Vector2(mid.x - focus.x, mid.z - focus.z).length(),
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["inner"]) != int(b["inner"]):
			return int(a["inner"]) > int(b["inner"])
		if absf(float(a["dist"]) - float(b["dist"])) > 0.5:
			return float(a["dist"]) < float(b["dist"])
		var ca := int(runs[int(a["index"])]["cells"])
		var cb := int(runs[int(b["index"])]["cells"])
		if ca != cb:
			return ca > cb
		if absf(float(a["mid_dist"]) - float(b["mid_dist"])) > 0.5:
			return float(a["mid_dist"]) < float(b["mid_dist"])
		return float(a["rank"]) < float(b["rank"])
	)
	var chosen: Array[int] = []
	for i in mini(MAX_RUNS, ranked.size()):
		chosen.append(int(ranked[i]["index"]))
	if chosen.is_empty():
		return
	# Every chosen run gets one car in each direction; extra cars are then
	# handed out round-robin across the runs and lanes (never more than
	# MAX_CARS_PER_LANE in one lane) so many streets carry traffic at once.
	var lane_counts: Dictionary = {}
	for run_index: int in chosen:
		lane_counts[run_index] = [1, 1]
	var assigned := chosen.size() * 2
	var tries := 0
	while assigned < MAX_CARS and tries < MAX_CARS * 8:
		var pick_run: int = chosen[tries % chosen.size()]
		tries += 1
		var run_for_cap: Dictionary = runs[pick_run]
		var counts: Array = lane_counts[pick_run] as Array
		# Fill the less populated lane of this run so both directions grow
		# evenly (a fixed lane parity by run index starves one lane).
		var lane := 0 if int(counts[0]) <= int(counts[1]) else 1
		var next_count := int(counts[lane]) + 1
		if next_count > MAX_CARS_PER_LANE:
			continue
		var lane_len := float(int(run_for_cap["cells"]) - 1) * CELL_SIZE + RUN_EDGE_MARGIN * 2.0
		if lane_len / float(next_count) < MIN_CAR_SPACING:
			continue
		counts[lane] = next_count
		assigned += 1
	# Plan the cars evenly staggered around each lane loop. A seeded random
	# phase shifts the whole group along the lane, then any car that would
	# spawn overlapping a crossing car is slid along its lane until clear.
	var planned: Array[Dictionary] = []
	for run_index2: int in chosen:
		var run: Dictionary = runs[run_index2]
		var counts2: Array = lane_counts[run_index2] as Array
		for lane_side in 2:
			var n := int(counts2[lane_side])
			var phase := rng.randf()
			for k in n:
				if planned.size() >= MAX_CARS:
					break
				var base_progress := fposmod(phase + float(k) / float(n), 1.0)
				var progress := _clear_progress(run, float(lane_side), base_progress, planned)
				planned.append({"run": run, "lane": float(lane_side), "progress": progress})
	var car_i := 0
	for entry: Dictionary in planned:
		if car_i >= MAX_CARS:
			break
		_spawn_car(entry["run"] as Dictionary, float(entry["lane"]), rng, car_i, float(entry["progress"]))
		car_i += 1


func cars() -> Array[TrafficCar]:
	return _cars.duplicate()


func car_count() -> int:
	return _cars.size()


## Lane start/end points and travel direction for one run and lane side.
## Right-hand lane: right = forward x up.
static func _lane_route(run: Dictionary, lane_side: float) -> Dictionary:
	var dir: Vector3 = run["dir"] as Vector3
	var start_center: Vector3 = run["start_center"] as Vector3
	var end_center: Vector3 = run["end_center"] as Vector3
	if lane_side > 0.5:
		# Opposite direction: swap the route ends and flip the travel vector.
		dir = -dir
		var tmp := start_center
		start_center = end_center
		end_center = tmp
	var right := dir.cross(Vector3.UP).normalized()
	var a := start_center - dir * RUN_EDGE_MARGIN + right * LANE_OFFSET
	var b := end_center + dir * RUN_EDGE_MARGIN + right * LANE_OFFSET
	return {"a": a, "b": b, "dir": dir}


## True when two cars at `pos_a`/`pos_b` with directions `dir_a`/`dir_b`
## would touch or overlap (including a small clearance pad).
static func _cars_overlap(pos_a: Vector3, dir_a: Vector3, pos_b: Vector3, dir_b: Vector3) -> bool:
	var ax := (1.75 if absf(dir_a.x) > 0.5 else 0.95) + SPAWN_CLEAR_PAD
	var az := (0.95 if absf(dir_a.x) > 0.5 else 1.75) + SPAWN_CLEAR_PAD
	var bx := (1.75 if absf(dir_b.x) > 0.5 else 0.95) + SPAWN_CLEAR_PAD
	var bz := (0.95 if absf(dir_b.x) > 0.5 else 1.75) + SPAWN_CLEAR_PAD
	return absf(pos_b.x - pos_a.x) < ax + bx and absf(pos_b.z - pos_a.z) < az + bz


## Smallest deterministic slide along the lane from `progress` that starts
## this car clear of every already planned car (keeps cars off each other at
## crossings when the seeded phases happen to line up).
static func _clear_progress(run: Dictionary, lane_side: float, progress: float, planned: Array[Dictionary]) -> float:
	if planned.is_empty():
		return progress
	var route := _lane_route(run, lane_side)
	var a: Vector3 = route["a"] as Vector3
	var b: Vector3 = route["b"] as Vector3
	var dir: Vector3 = route["dir"] as Vector3
	var lane_len := maxf(a.distance_to(b), 1.0)
	var step := 1.5 / lane_len
	for attempt in 65:
		var shift := 0.0
		if attempt > 0:
			var n := float((attempt + 1) / 2)
			shift = n * step if attempt % 2 == 1 else -n * step
		var cand := fposmod(progress + shift, 1.0)
		var pos := a.lerp(b, cand)
		var free := true
		for entry: Dictionary in planned:
			var e_run: Dictionary = entry["run"] as Dictionary
			var e_route := _lane_route(e_run, float(entry["lane"]))
			var e_a: Vector3 = e_route["a"] as Vector3
			var e_b: Vector3 = e_route["b"] as Vector3
			var e_pos := e_a.lerp(e_b, float(entry["progress"]))
			if _cars_overlap(pos, dir, e_pos, e_route["dir"] as Vector3):
				free = false
				break
		if free:
			return cand
	return progress


func _spawn_car(run: Dictionary, lane_side: float, rng: RandomNumberGenerator, index: int, progress: float) -> void:
	var route := _lane_route(run, lane_side)
	var a: Vector3 = route["a"] as Vector3
	var b: Vector3 = route["b"] as Vector3
	var car := TrafficCar.new()
	car.name = "TrafficCar_%d" % index
	car.setup(a, b, rng.randf_range(SPEED_MIN, SPEED_MAX), rng.randi() % TrafficCar.CAR_COLORS.size(), progress)
	add_child(car)
	_cars.append(car)
