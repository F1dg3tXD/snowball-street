class_name StreetTraffic
extends Node3D
## Street traffic for the generated neighborhood. Builds seeded car routes
## from the generated 1x1 street corridor cells (straight paved runs of at
## least 3 cells), so every car drives on real street paving and never
## through district blocks, houses or the mall lot.
##
## Each chosen run gets cars in both directions, each in its right-hand lane
## (`LANE_OFFSET` from the street centreline). Speeds, colours and starting
## progress are deterministic for the seed, so online co-op peers see the same
## traffic. The cars themselves are `TrafficCar` nodes in the "traffic_cars"
## group.

const CELL_SIZE := 16.0
const GRID_SIZE := 29
const GRID_HALF_CELLS := 14.0
const MIN_RUN_CELLS := 3
const MAX_CARS := 12
## Street runs that get a pair of cars (one per direction) before extras.
const MAX_RUNS := 6
const LANE_OFFSET := 2.4
## How far a car centre travels into the first/last cell (keeps the whole car
## on the paved cell edge: 5.8 + 1.75 m car half length < 8 m cell half).
const RUN_EDGE_MARGIN := 5.8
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
	var car_i := 0
	for run_index: int in chosen:
		if car_i >= MAX_CARS:
			break
		var run: Dictionary = runs[run_index]
		for lane_side in 2:
			if car_i >= MAX_CARS:
				break
			_spawn_car(run, float(lane_side), rng, car_i, rng.randf() * 0.8)
			car_i += 1
	# Fewer runs than MAX_RUNS (rare): add extra cars in both directions,
	# staggered evenly along the lane so they never start on top of each other.
	var extra := 0
	while car_i < MAX_CARS and extra < MAX_CARS * 2:
		var long_run: Dictionary = runs[chosen[extra % chosen.size()]]
		if int(long_run["cells"]) >= 5:
			var lane_pick := float(extra % 2)
			var progress := fposmod(0.16 + 0.24 * float(extra / 2), 0.92)
			_spawn_car(long_run, lane_pick, rng, car_i, progress)
			car_i += 1
		extra += 1


func cars() -> Array[TrafficCar]:
	return _cars.duplicate()


func car_count() -> int:
	return _cars.size()


func _spawn_car(run: Dictionary, lane_side: float, rng: RandomNumberGenerator, index: int, progress: float) -> void:
	var dir: Vector3 = run["dir"] as Vector3
	var start_center: Vector3 = run["start_center"] as Vector3
	var end_center: Vector3 = run["end_center"] as Vector3
	if lane_side > 0.5:
		# Opposite direction: swap the route ends and flip the travel vector.
		dir = -dir
		var tmp := start_center
		start_center = end_center
		end_center = tmp
	# Right-hand lane: right = forward x up.
	var right := dir.cross(Vector3.UP).normalized()
	var a := start_center - dir * RUN_EDGE_MARGIN + right * LANE_OFFSET
	var b := end_center + dir * RUN_EDGE_MARGIN + right * LANE_OFFSET
	var car := TrafficCar.new()
	car.name = "TrafficCar_%d" % index
	car.setup(a, b, rng.randf_range(SPEED_MIN, SPEED_MAX), rng.randi() % TrafficCar.CAR_COLORS.size(), progress)
	add_child(car)
	_cars.append(car)
