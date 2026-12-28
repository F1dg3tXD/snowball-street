class_name Cover
extends StaticBody3D
## Solid street cover. Snowbanks and snow forts block snowballs and can be
## broken after several hits, removing their cover bonus. Cars, bins, benches
## and gift stacks are indestructible.
##
## The physics collider is fitted to the built model: its top is exactly the
## highest point of the visible mesh and its footprint stays within the model,
## so nothing collides above or beyond what the player can see.

signal destroyed(cover: Cover, pos: Vector3)

enum Kind { SNOWBANK, CAR, BIN, BENCH, FORT, GIFT }

const SNOWBANK_HP := 4
const FORT_HP := 5

## Footprint half sizes along X and Z. The Y half extent is derived from the
## built model height so the collider never reaches above the model.
const FOOTPRINTS := {
	Kind.SNOWBANK: Vector2(1.1, 0.65),
	Kind.CAR: Vector2(0.95, 1.75),
	Kind.BIN: Vector2(0.45, 0.45),
	Kind.BENCH: Vector2(0.95, 0.42),
	Kind.FORT: Vector2(0.98, 0.55),
	Kind.GIFT: Vector2(0.56, 0.56),
}

const KIND_BY_NAME := {
	"snowbank": Kind.SNOWBANK,
	"car": Kind.CAR,
	"bin": Kind.BIN,
	"bench": Kind.BENCH,
	"fort": Kind.FORT,
	"gift": Kind.GIFT,
}

const CAR_COLORS := [
	Color("ef476f"),
	Color("2ec4b6"),
	Color("ffd166"),
	Color("7c5cff"),
	Color("ff9f1c"),
	Color("3a86ff"),
]
const BIN_COLORS := [
	Color("2a9d8f"),
	Color("3a86ff"),
	Color("6a994e"),
	Color("577590"),
]
const GIFT_COLORS := [
	Color("ef476f"),
	Color("2ec4b6"),
	Color("ffd166"),
	Color("7c5cff"),
	Color("ff9f1c"),
	Color("3a86ff"),
]
const SNOW_COLOR := Color("f6faff")
const SNOW_SHADE := Color("d9e8f8")

## Cover type and colour/shape variant, both set in the Godot Inspector so a map
## author can place covers by hand. The model and its fitted collider are built
## when the map runs.
@export var kind: Kind = Kind.SNOWBANK
@export_range(0, 7) var variant := 0
var hp := SNOWBANK_HP
var max_hp := SNOWBANK_HP
## Highest point of the visible model, measured after it is built.
var model_top := 1.0

var _visual: Node3D
var _col_shape: CollisionShape3D
var _meshes: Array[MeshInstance3D] = []
var _destroyed := false
var _punch := 0.0


func _ready() -> void:
	add_to_group("cover")
	collision_layer = 1
	collision_mask = 0
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "Shape"
	add_child(_col_shape)
	match kind:
		Kind.SNOWBANK:
			_build_snowbank()
		Kind.CAR:
			_build_car()
		Kind.BIN:
			_build_bin()
		Kind.BENCH:
			_build_bench()
		Kind.FORT:
			_build_fort()
		Kind.GIFT:
			_build_gift()
	model_top = _measure_visual_top()
	_build_collider()


static func kind_from_name(kind_name: String) -> Kind:
	if KIND_BY_NAME.has(kind_name):
		return KIND_BY_NAME[kind_name] as Kind
	return Kind.SNOWBANK


func is_destructible() -> bool:
	return kind == Kind.SNOWBANK or kind == Kind.FORT


func footprint() -> Vector2:
	return FOOTPRINTS[kind] as Vector2


func half_extents() -> Vector3:
	var fp := footprint()
	var half_h := _half_height()
	return Vector3(fp.x, half_h, fp.y)


## Half height of the collider (the collider top equals the model top).
func collider_top() -> float:
	if _col_shape == null or _col_shape.shape == null:
		return model_top
	return _col_shape.position.y + _col_shape.shape.get_debug_mesh().get_aabb().size.y * 0.5


func is_alive() -> bool:
	return not _destroyed


## Horizontal distance from a world point to this cover's footprint (0 = touching).
func distance_xz(point: Vector3) -> float:
	var he := half_extents()
	var dx := maxf(absf(point.x - global_position.x) - he.x, 0.0)
	var dz := maxf(absf(point.z - global_position.z) - he.z, 0.0)
	return sqrt(dx * dx + dz * dz)


## Called by Snowball when a snowball hits this cover.
func take_snowball_hit(_dir: Vector3 = Vector3.ZERO, _power: int = 1) -> void:
	if _destroyed:
		return
	if is_destructible():
		hp -= _power
		_punch = 1.0
		if hp <= 0:
			_destroy()


## Remove this cover from play without effects (used when its segment despawns).
func deactivate() -> void:
	_destroyed = true
	remove_from_group("cover")
	collision_layer = 0
	collision_mask = 0
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)


func _process(delta: float) -> void:
	if _destroyed or _visual == null:
		return
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta * 5.5)
		var amount := sin(_punch * PI) * 0.08
		_visual.scale = Vector3(1.0 + amount, 1.0 - amount * 0.7, 1.0 + amount)
		if _punch <= 0.0:
			_visual.scale = Vector3.ONE


func _destroy() -> void:
	_destroyed = true
	remove_from_group("cover")
	collision_layer = 0
	collision_mask = 0
	_col_shape.set_deferred("disabled", true)
	destroyed.emit(self, global_position)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_visual, "scale", Vector3(1.18, 0.12, 1.18), 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	for mi in _meshes:
		tw.tween_property(mi, "transparency", 1.0, 0.30)
	tw.chain().tween_callback(queue_free)


# -- Collider fitting ---------------------------------------------------------

func _fallback_top() -> float:
	match kind:
		Kind.SNOWBANK:
			return 1.06
		Kind.CAR:
			return 1.56
		Kind.BIN:
			return 1.18
		Kind.BENCH:
			return 1.12
		Kind.FORT:
			return 1.22
		_:
			return 1.30


func _half_height() -> float:
	if model_top > 0.05:
		return model_top * 0.5
	return _fallback_top() * 0.5


## Highest Y point of every mesh under the Visual node, in cover local space.
func _measure_visual_top() -> float:
	var top := 0.0
	for node: Node in _visual.get_children():
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mesh_aabb := mi.mesh.get_aabb()
		var placed: AABB = mi.transform * mesh_aabb
		top = maxf(top, placed.end.y)
	if top <= 0.05:
		return _fallback_top()
	return top


## Build a collision shape whose top touches the top of the visible model.
func _build_collider() -> void:
	var fp := footprint()
	var height := model_top
	if kind == Kind.BIN:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = fp.x
		cylinder.height = height
		_col_shape.shape = cylinder
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(fp.x * 2.0, height, fp.y * 2.0)
		_col_shape.shape = box
	_col_shape.position = Vector3(0.0, height * 0.5, 0.0)


func _add(mi: MeshInstance3D) -> void:
	_meshes.append(mi)


# -- Model builders -----------------------------------------------------------

func _build_snowbank() -> void:
	hp = SNOWBANK_HP
	max_hp = SNOWBANK_HP
	# Lumpy pile of squashed snow spheres.
	_add(GameVisuals.sphere(_visual, 0.60, Vector3(-0.74, 0.40, 0.04), SNOW_SHADE, Vector3(0.95, 0.74, 0.95), "LumpL"))
	_add(GameVisuals.sphere(_visual, 0.60, Vector3(0.74, 0.40, -0.04), SNOW_SHADE, Vector3(0.95, 0.74, 0.95), "LumpR"))
	_add(GameVisuals.sphere(_visual, 0.64, Vector3(-0.34, 0.45, -0.02), SNOW_COLOR, Vector3(0.95, 0.82, 0.92), "LumpML"))
	_add(GameVisuals.sphere(_visual, 0.64, Vector3(0.34, 0.45, 0.02), SNOW_COLOR, Vector3(0.95, 0.82, 0.92), "LumpMR"))
	_add(GameVisuals.sphere(_visual, 0.66, Vector3(0.0, 0.47, -0.08), SNOW_COLOR, Vector3(0.92, 0.85, 0.90), "LumpC"))
	_add(GameVisuals.sphere(_visual, 0.44, Vector3(-0.20, 0.74, 0.08), SNOW_COLOR, Vector3(1.0, 0.72, 0.9), "TopL"))
	_add(GameVisuals.sphere(_visual, 0.40, Vector3(0.28, 0.76, -0.08), SNOW_COLOR, Vector3(1.0, 0.70, 0.9), "TopR"))
	_add(GameVisuals.sphere(_visual, 0.36, Vector3(-0.62, 0.30, -0.52), SNOW_SHADE, Vector3(1.0, 0.62, 0.65), "SkirtL"))
	_add(GameVisuals.sphere(_visual, 0.38, Vector3(0.60, 0.30, 0.50), SNOW_SHADE, Vector3(1.0, 0.62, 0.65), "SkirtR"))


func _build_car() -> void:
	hp = 9999
	max_hp = 9999
	var body_color: Color = CAR_COLORS[variant % CAR_COLORS.size()]
	var glass := Color("9fd8ff")
	var tire := Color("1f2937")

	_add(GameVisuals.box(_visual, Vector3(1.72, 0.34, 3.34), Vector3(0.0, 0.36, 0.0), Color("33415c"), Vector3.ZERO, "Chassis"))
	_add(GameVisuals.box(_visual, Vector3(1.82, 0.58, 3.40), Vector3(0.0, 0.68, 0.0), body_color, Vector3.ZERO, "CarBody"))
	_add(GameVisuals.box(_visual, Vector3(1.54, 0.56, 1.70), Vector3(0.0, 1.16, -0.10), body_color.darkened(0.08), Vector3.ZERO, "Cabin"))
	_add(GameVisuals.box(_visual, Vector3(1.40, 0.40, 0.08), Vector3(0.0, 1.18, -0.97), glass, Vector3.ZERO, "Windshield"))
	_add(GameVisuals.box(_visual, Vector3(1.40, 0.40, 0.08), Vector3(0.0, 1.18, 0.77), glass, Vector3.ZERO, "RearWindow"))
	_add(GameVisuals.box(_visual, Vector3(0.06, 0.36, 1.20), Vector3(0.79, 1.19, -0.10), glass, Vector3.ZERO, "SideWindowR"))
	_add(GameVisuals.box(_visual, Vector3(0.06, 0.36, 1.20), Vector3(-0.79, 1.19, -0.10), glass, Vector3.ZERO, "SideWindowL"))
	_add(GameVisuals.box(_visual, Vector3(1.42, 0.12, 1.54), Vector3(0.0, 1.50, -0.10), SNOW_COLOR, Vector3.ZERO, "RoofSnow"))
	_add(GameVisuals.box(_visual, Vector3(1.56, 0.08, 0.78), Vector3(0.0, 1.01, -1.24), SNOW_COLOR, Vector3.ZERO, "HoodSnow"))
	_add(GameVisuals.sphere(_visual, 0.16, Vector3(0.55, 0.99, -1.46), SNOW_COLOR, Vector3(1.5, 0.32, 1.1), "HoodSnowLump"))
	_add(GameVisuals.cylinder(_visual, 0.34, 0.34, 0.24, Vector3(0.93, 0.34, -1.12), tire, Vector3(0.0, 0.0, 90.0), "WheelFL"))
	_add(GameVisuals.cylinder(_visual, 0.34, 0.34, 0.24, Vector3(-0.93, 0.34, -1.12), tire, Vector3(0.0, 0.0, 90.0), "WheelFR"))
	_add(GameVisuals.cylinder(_visual, 0.34, 0.34, 0.24, Vector3(0.93, 0.34, 1.12), tire, Vector3(0.0, 0.0, 90.0), "WheelRL"))
	_add(GameVisuals.cylinder(_visual, 0.34, 0.34, 0.24, Vector3(-0.93, 0.34, 1.12), tire, Vector3(0.0, 0.0, 90.0), "WheelRR"))
	var head := GameVisuals.sphere(_visual, 0.10, Vector3(0.58, 0.72, -1.70), Color("fff3b0"), Vector3(1.0, 0.9, 0.5), "HeadlightR")
	head.material_override = GameVisuals.mat(Color("fff3b0"), 0.4, 0.7)
	_add(head)
	var head_l := GameVisuals.sphere(_visual, 0.10, Vector3(-0.58, 0.72, -1.70), Color("fff3b0"), Vector3(1.0, 0.9, 0.5), "HeadlightL")
	head_l.material_override = GameVisuals.mat(Color("fff3b0"), 0.4, 0.7)
	_add(head_l)
	_add(GameVisuals.box(_visual, Vector3(0.34, 0.12, 0.06), Vector3(0.55, 0.72, 1.71), Color("ff5d73"), Vector3.ZERO, "TaillightR"))
	_add(GameVisuals.box(_visual, Vector3(0.34, 0.12, 0.06), Vector3(-0.55, 0.72, 1.71), Color("ff5d73"), Vector3.ZERO, "TaillightL"))


func _build_bin() -> void:
	hp = 9999
	max_hp = 9999
	var body_color: Color = BIN_COLORS[variant % BIN_COLORS.size()]
	_add(GameVisuals.cylinder(_visual, 0.40, 0.35, 0.86, Vector3(0.0, 0.45, 0.0), body_color, Vector3.ZERO, "BinBody"))
	_add(GameVisuals.cylinder(_visual, 0.42, 0.42, 0.08, Vector3(0.0, 0.30, 0.0), body_color.darkened(0.12), Vector3.ZERO, "BinBandLow"))
	_add(GameVisuals.cylinder(_visual, 0.43, 0.43, 0.07, Vector3(0.0, 0.70, 0.0), body_color.darkened(0.12), Vector3.ZERO, "BinBandHigh"))
	_add(GameVisuals.cylinder(_visual, 0.46, 0.46, 0.12, Vector3(0.0, 0.93, 0.0), body_color.darkened(0.22), Vector3.ZERO, "BinLid"))
	_add(GameVisuals.box(_visual, Vector3(0.26, 0.08, 0.10), Vector3(0.0, 1.02, -0.36), body_color.darkened(0.25), Vector3.ZERO, "BinHandle"))
	_add(GameVisuals.sphere(_visual, 0.40, Vector3(0.0, 1.03, 0.02), SNOW_COLOR, Vector3(1.06, 0.32, 1.06), "BinSnow"))
	_add(GameVisuals.sphere(_visual, 0.15, Vector3(0.16, 1.10, -0.10), SNOW_COLOR, Vector3(1.0, 0.55, 1.0), "BinSnowLump"))


func _build_bench() -> void:
	hp = 9999
	max_hp = 9999
	var wood := Color("b9773f")
	var wood_dark := Color("8a5326")
	var iron := Color("2b3a55")
	# Iron legs and back posts.
	for lx: float in [-0.78, 0.78]:
		_add(GameVisuals.box(_visual, Vector3(0.10, 0.46, 0.56), Vector3(lx, 0.23, -0.02), iron, Vector3.ZERO, "BenchLeg"))
		_add(GameVisuals.box(_visual, Vector3(0.08, 0.56, 0.08), Vector3(lx, 0.74, -0.33), iron, Vector3.ZERO, "BenchPost"))
	# Wooden seat slats.
	_add(GameVisuals.box(_visual, Vector3(1.86, 0.07, 0.20), Vector3(0.0, 0.47, 0.10), wood, Vector3.ZERO, "SeatFront"))
	_add(GameVisuals.box(_visual, Vector3(1.86, 0.07, 0.20), Vector3(0.0, 0.47, -0.14), wood_dark, Vector3.ZERO, "SeatBack"))
	# Backrest slats.
	_add(GameVisuals.box(_visual, Vector3(1.86, 0.16, 0.07), Vector3(0.0, 0.72, -0.32), wood, Vector3.ZERO, "BackLow"))
	_add(GameVisuals.box(_visual, Vector3(1.86, 0.16, 0.07), Vector3(0.0, 0.93, -0.32), wood_dark, Vector3.ZERO, "BackHigh"))
	# Snow sitting on the seat and along the top rail.
	_add(GameVisuals.sphere(_visual, 0.30, Vector3(-0.48, 0.55, 0.03), SNOW_COLOR, Vector3(1.75, 0.42, 0.62), "SeatSnowL"))
	_add(GameVisuals.sphere(_visual, 0.32, Vector3(0.30, 0.56, 0.0), SNOW_COLOR, Vector3(1.85, 0.45, 0.60), "SeatSnowR"))
	_add(GameVisuals.sphere(_visual, 0.12, Vector3(-0.42, 1.04, -0.32), SNOW_COLOR, Vector3(3.2, 0.52, 0.72), "RailSnowL"))
	_add(GameVisuals.sphere(_visual, 0.12, Vector3(0.44, 1.05, -0.32), SNOW_COLOR, Vector3(2.9, 0.56, 0.72), "RailSnowR"))


func _build_fort() -> void:
	hp = FORT_HP
	max_hp = FORT_HP
	# Two rows of packed snow bricks.
	for row: int in 2:
		for i: int in 3:
			var offset := 0.30 if row == 1 else 0.0
			var bx := -0.62 + float(i) * 0.62 + offset
			if bx > 0.72:
				bx = 0.30
			var col := SNOW_COLOR if (i + row) % 2 == 0 else SNOW_SHADE
			_add(GameVisuals.box(_visual, Vector3(0.62, 0.36, 0.60), Vector3(bx - 0.10, 0.18 + float(row) * 0.36, 0.0), col, Vector3.ZERO, "FortBrick"))
	# Crenellations along the top.
	for cx: float in [-0.66, 0.0, 0.66]:
		_add(GameVisuals.box(_visual, Vector3(0.40, 0.26, 0.58), Vector3(cx, 0.85, 0.0), SNOW_COLOR, Vector3.ZERO, "FortCrenel"))
	# Rounded snow towers on both ends.
	_add(GameVisuals.sphere(_visual, 0.30, Vector3(-0.74, 0.62, 0.0), SNOW_SHADE, Vector3(1.0, 1.35, 1.0), "FortTowerL"))
	_add(GameVisuals.sphere(_visual, 0.30, Vector3(0.74, 0.62, 0.0), SNOW_SHADE, Vector3(1.0, 1.35, 1.0), "FortTowerR"))
	_add(GameVisuals.sphere(_visual, 0.16, Vector3(-0.74, 1.05, 0.0), SNOW_COLOR, Vector3(1.0, 0.62, 1.0), "FortCapL"))
	_add(GameVisuals.sphere(_visual, 0.16, Vector3(0.74, 1.05, 0.0), SNOW_COLOR, Vector3(1.0, 0.62, 1.0), "FortCapR"))
	_add(GameVisuals.sphere(_visual, 0.22, Vector3(0.0, 1.0, 0.10), SNOW_COLOR, Vector3(1.5, 0.40, 1.0), "FortSnowCap"))


func _build_gift() -> void:
	hp = 9999
	max_hp = 9999
	var wrap: Color = GIFT_COLORS[variant % GIFT_COLORS.size()]
	var ribbon := Color("fff4d6")
	# Big bottom present with crossing ribbons.
	_add(GameVisuals.box(_visual, Vector3(0.94, 0.74, 0.94), Vector3(0.0, 0.37, 0.0), wrap, Vector3.ZERO, "GiftBig"))
	_add(GameVisuals.box(_visual, Vector3(0.20, 0.76, 0.96), Vector3(0.0, 0.38, 0.0), ribbon, Vector3.ZERO, "GiftRibbonX"))
	_add(GameVisuals.box(_visual, Vector3(0.96, 0.76, 0.20), Vector3(0.0, 0.38, 0.0), ribbon, Vector3.ZERO, "GiftRibbonZ"))
	# Smaller top present.
	_add(GameVisuals.box(_visual, Vector3(0.56, 0.44, 0.56), Vector3(0.06, 0.96, -0.04), wrap.darkened(0.08), Vector3.ZERO, "GiftTop"))
	_add(GameVisuals.box(_visual, Vector3(0.12, 0.46, 0.58), Vector3(0.06, 0.97, -0.04), ribbon, Vector3.ZERO, "GiftTopRibbonX"))
	_add(GameVisuals.box(_visual, Vector3(0.58, 0.46, 0.12), Vector3(0.06, 0.97, -0.04), ribbon, Vector3.ZERO, "GiftTopRibbonZ"))
	# Bow loops on top plus a dusting of snow.
	_add(GameVisuals.sphere(_visual, 0.11, Vector3(-0.06, 1.22, -0.04), ribbon, Vector3(1.2, 0.75, 0.9), "GiftBowL"))
	_add(GameVisuals.sphere(_visual, 0.11, Vector3(0.18, 1.22, -0.04), ribbon, Vector3(1.2, 0.75, 0.9), "GiftBowR"))
	_add(GameVisuals.sphere(_visual, 0.075, Vector3(0.06, 1.2, -0.04), ribbon, Vector3.ONE, "GiftBowKnot"))
	_add(GameVisuals.sphere(_visual, 0.10, Vector3(-0.20, 1.21, 0.05), SNOW_COLOR, Vector3(1.3, 0.5, 1.2), "GiftSnow"))
