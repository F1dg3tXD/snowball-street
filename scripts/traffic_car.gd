class_name TrafficCar
extends AnimatableBody3D
## A car driving along one street lane of the generated neighborhood.
##
## The car is a rideable moving body: its box collider (layer 1, world) matches
## the visible car and its roof top (`top_y()`) is the surface the kid lands on
## when jumping onto it. While a kid stands on the roof the car carries them
## along its lane (`Player._apply_ground_support` adds `last_move_delta()`).
##
## A car that reaches a kid standing at street level runs them over: the kid
## loses one heart and goes into a short ragdoll (`Player.take_hit` with
## knockdown), then gets back up. Kids in the air, on a car roof, on cover or
## above street level are safe.

## Emitted when the car runs over a kid ("player") or a rival ("rival").
## Main listens to this to play the car horn.
signal victim_hit(kind: String)

const HALF_EXTENTS := Vector3(0.95, 0.78, 1.75)
## Highest point of the car visible model (snow on the roof).
const TOP_Y := 1.56
## Extra reach around the car footprint for the run-over check (player radius).
const HIT_PAD := 0.46
const WHEEL_RADIUS := 0.34
const CAR_COLORS: Array[Color] = [
	Color("ef476f"), Color("2ec4b6"), Color("ffd166"),
	Color("7c5cff"), Color("ff9f1c"), Color("3a86ff"),
]
const SNOW_COLOR := Color("f6faff")

## Route endpoints and speed (set by StreetTraffic.setup before add_child).
var route_start := Vector3.ZERO
var route_end := Vector3.ZERO
var speed := 8.5
var variant := 0
## Distance driven along the route in metres (wraps at `route_length`).
var travel := 0.0
var route_length := 1.0
var direction := Vector3.FORWARD

var _last_delta := Vector3.ZERO
var _wheel_pivots: Array[Node3D] = []
var _built := false


## Configure the car before it enters the tree. `start_progress` is 0..1 along
## the route; returns self so the caller can chain add_child().
func setup(start: Vector3, end: Vector3, p_speed: float, p_variant: int, start_progress: float = 0.0) -> TrafficCar:
	route_start = start
	route_end = end
	speed = maxf(0.0, p_speed)
	variant = p_variant
	var flat := Vector3(end.x - start.x, 0.0, end.z - start.z)
	route_length = maxf(flat.length(), 0.01)
	direction = flat / route_length if flat.length() > 0.001 else Vector3(0.0, 0.0, -1.0)
	travel = clampf(start_progress, 0.0, 1.0) * route_length
	position = route_start + direction * travel
	rotation.y = atan2(-direction.x, -direction.z)
	return self


func _ready() -> void:
	add_to_group("traffic_cars")
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = false
	_build_model()


## Roof height (world Y) where a kid can stand and ride.
func top_y() -> float:
	return global_position.y + TOP_Y


## True when `point` (any Y) is over the car roof footprint, grown by `margin`.
func supports_xz(point: Vector3, margin: float = 0.0) -> bool:
	var local := to_local(Vector3(point.x, global_position.y, point.z))
	return absf(local.x) <= HALF_EXTENTS.x + margin and absf(local.z) <= HALF_EXTENTS.z + margin


## World translation the car applied in its last physics step (zero on wrap).
func last_move_delta() -> Vector3:
	return _last_delta


func _physics_process(delta: float) -> void:
	if route_length <= 0.02:
		return
	var step := speed * delta
	if step <= 0.0:
		_last_delta = Vector3.ZERO
		return
	if _should_yield():
		# Wait for a car ahead or for the lower-index car at a crossing.
		_last_delta = Vector3.ZERO
		return
	travel += step
	if travel >= route_length:
		# Wrap to the start of the lane. A rider is not carried by the jump.
		travel = fposmod(travel, route_length)
		position = route_start + direction * travel
		_last_delta = Vector3.ZERO
	else:
		var before := position
		position = route_start + direction * travel
		_last_delta = position - before
	for pivot: Node3D in _wheel_pivots:
		if is_instance_valid(pivot):
			pivot.rotation.x -= step / WHEEL_RADIUS
	_check_run_over()


## Simple right-of-way so cars do not drive through each other:
## - Same-direction cars in one lane wait behind the car ahead (4.2 m gap).
##   Opposite lanes are 4.8 m apart and never block each other.
## - Perpendicular cars at a crossing let the car that is nearest to (or
##   already through) the crossing go first; an exact tie goes to the lower
##   scene index. Only one of the two cars can win a tie, so crossings never
##   deadlock, and the rule is stateless and deterministic for co-op peers.
func _should_yield() -> bool:
	if not is_inside_tree():
		return false
	var right := direction.cross(Vector3.UP).normalized()
	var my_id := get_index()
	for node: Node in get_tree().get_nodes_in_group("traffic_cars"):
		var other := node as TrafficCar
		if other == null or other == self or not is_instance_valid(other):
			continue
		var rel := other.global_position - global_position
		if absf(rel.y) > 1.0:
			continue
		var ahead := rel.dot(direction)
		if absf(direction.dot(other.direction)) > 0.5:
			# Parallel: 2 * 1.75 + 0.7 m along, 2 * 0.95 + 0.4 m across.
			if absf(ahead) > 4.2:
				continue
			if absf(rel.dot(right)) > 2.3:
				continue
			if ahead > 0.6:
				return true
			if ahead >= -0.6 and my_id > other.get_index():
				return true
		else:
			# Perpendicular: signed distance of each car to the crossing of
			# their centre lines. Positive = crossing still ahead, negative =
			# already past it.
			var other_dist := -rel.dot(other.direction)
			if ahead < -3.2 or ahead > 5.0 or other_dist < -3.2 or other_dist > 5.0:
				continue
			var self_progress := -ahead
			var other_progress := -other_dist
			if other_progress > self_progress + 0.05:
				return true
			if absf(other_progress - self_progress) <= 0.05 and my_id > other.get_index():
				return true
	return false


# -- Run-over ----------------------------------------------------------------

func _check_run_over() -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group("player"):
		var kid := node as Player
		if kid == null or not is_instance_valid(kid):
			continue
		if not kid.active or kid.downed or kid.is_knocked_down():
			continue
		if kid.standing_car == self or kid.standing_cover != null:
			continue
		if kid.is_airborne() or kid.global_position.y > 0.7:
			continue
		if not supports_xz(kid.global_position, HIT_PAD):
			continue
		# One heart and a ragdoll tumble away from the car (the car travel
		# direction is the knock direction).
		if kid.take_hit(1, direction, true):
			victim_hit.emit("player")
	# Rival kids (and mall cops) standing in the road get knocked out too, and
	# the car honks for them as well.
	for enemy_node: Node in get_tree().get_nodes_in_group("enemies"):
		var rival := enemy_node as Enemy
		if rival == null or not is_instance_valid(rival):
			continue
		if rival.is_knocked_out() or rival.is_queued_for_deletion():
			continue
		if rival.global_position.y > 0.7:
			continue
		if not supports_xz(rival.global_position, HIT_PAD):
			continue
		if rival.take_hit(99, direction):
			victim_hit.emit("rival")


# -- Model -------------------------------------------------------------------

func _build_model() -> void:
	if _built:
		return
	_built = true
	var body_color: Color = CAR_COLORS[variant % CAR_COLORS.size()]
	var glass := Color("9fd8ff")
	var tire := Color("1f2937")

	var shape := BoxShape3D.new()
	shape.size = Vector3(HALF_EXTENTS.x * 2.0, TOP_Y, HALF_EXTENTS.z * 2.0 - 0.06)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	cs.position = Vector3(0.0, TOP_Y * 0.5, 0.0)
	add_child(cs)

	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	GameVisuals.box(visual, Vector3(1.72, 0.34, 3.34), Vector3(0.0, 0.36, 0.0), Color("33415c"), Vector3.ZERO, "Chassis")
	GameVisuals.box(visual, Vector3(1.82, 0.58, 3.40), Vector3(0.0, 0.68, 0.0), body_color, Vector3.ZERO, "CarBody")
	GameVisuals.box(visual, Vector3(1.54, 0.56, 1.70), Vector3(0.0, 1.16, -0.10), body_color.darkened(0.08), Vector3.ZERO, "Cabin")
	GameVisuals.box(visual, Vector3(1.40, 0.40, 0.08), Vector3(0.0, 1.18, -0.97), glass, Vector3.ZERO, "Windshield")
	GameVisuals.box(visual, Vector3(1.40, 0.40, 0.08), Vector3(0.0, 1.18, 0.77), glass, Vector3.ZERO, "RearWindow")
	GameVisuals.box(visual, Vector3(0.06, 0.36, 1.20), Vector3(0.79, 1.19, -0.10), glass, Vector3.ZERO, "SideWindowR")
	GameVisuals.box(visual, Vector3(0.06, 0.36, 1.20), Vector3(-0.79, 1.19, -0.10), glass, Vector3.ZERO, "SideWindowL")
	GameVisuals.box(visual, Vector3(1.42, 0.12, 1.54), Vector3(0.0, 1.50, -0.10), SNOW_COLOR, Vector3.ZERO, "RoofSnow")
	GameVisuals.box(visual, Vector3(1.56, 0.08, 0.78), Vector3(0.0, 1.01, -1.24), SNOW_COLOR, Vector3.ZERO, "HoodSnow")
	GameVisuals.sphere(visual, 0.16, Vector3(0.55, 0.99, -1.46), SNOW_COLOR, Vector3(1.5, 0.32, 1.1), "HoodSnowLump")
	for wheel_i in 4:
		var wx := 0.93 if wheel_i % 2 == 0 else -0.93
		var wz := -1.12 if wheel_i < 2 else 1.12
		var pivot := Node3D.new()
		pivot.name = "WheelPivot%d" % wheel_i
		pivot.position = Vector3(wx, WHEEL_RADIUS, wz)
		visual.add_child(pivot)
		GameVisuals.cylinder(pivot, WHEEL_RADIUS, WHEEL_RADIUS, 0.24, Vector3.ZERO, tire, Vector3(0.0, 0.0, 90.0), "Wheel")
		_wheel_pivots.append(pivot)
	var head_material := GameVisuals.mat(Color("fff3b0"), 0.4, 0.7)
	for side: float in [-1.0, 1.0]:
		var head := GameVisuals.sphere(visual, 0.10, Vector3(side * 0.58, 0.72, -1.70), Color("fff3b0"), Vector3(1.0, 0.9, 0.5), "Headlight")
		head.material_override = head_material
		GameVisuals.box(visual, Vector3(0.34, 0.12, 0.06), Vector3(side * 0.55, 0.72, 1.71), Color("ff5d73"), Vector3.ZERO, "Taillight")
