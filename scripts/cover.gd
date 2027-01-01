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
	hp = SNOWBANK_HP if kind == Kind.SNOWBANK else (FORT_HP if kind == Kind.FORT else 9999)
	max_hp = hp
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


## Multiplayer: apply a remote hp change (host snapshot) without emitting
## `destroyed` when it breaks, so sync handling cannot loop.
func apply_remote_hp(new_hp: int) -> void:
	if _destroyed or not is_destructible():
		return
	var clamped := clampi(new_hp, 0, max_hp)
	if clamped < hp:
		_punch = 1.0
	hp = clamped
	if hp <= 0:
		apply_remote_destroy()


## Multiplayer: another peer broke or synced away this cover. Plays the local
## break fade but emits no destroyed signal (the local event already fired on
## the peer that owned the hit).
func apply_remote_destroy() -> void:
	if _destroyed:
		return
	_destroy(false)


func _destroy(emit_signal: bool = true) -> void:
	if _destroyed:
		return
	_destroyed = true
	remove_from_group("cover")
	collision_layer = 0
	collision_mask = 0
	_col_shape.set_deferred("disabled", true)
	if emit_signal:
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
	# Blender GLB models sit inside a small node tree under Visual: walk every
	# MeshInstance3D and accumulate its transform up to the Visual node.
	for node: Node in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rel := mi.transform
		var par := mi.get_parent()
		while par != null and par != _visual:
			if par is Node3D:
				rel = (par as Node3D).transform * rel
			par = par.get_parent()
		var placed: AABB = rel * mi.mesh.get_aabb()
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


# -- Blender GLB cover models ---------------------------------------------------

## Cover kind -> GLB in res://models/props (built by tools/blender_build_town_props.py).
const MODEL_IDS := {
	Kind.SNOWBANK: "town_cover_snowbank",
	Kind.CAR: "town_cover_car",
	Kind.BIN: "town_cover_bin",
	Kind.BENCH: "town_cover_bench",
	Kind.FORT: "town_cover_fort",
	Kind.GIFT: "town_cover_gift",
}


func _build_snowbank() -> void:
	_build_from_glb()


func _build_car() -> void:
	_build_from_glb()


func _build_bin() -> void:
	_build_from_glb()


func _build_bench() -> void:
	_build_from_glb()


func _build_fort() -> void:
	_build_from_glb()


func _build_gift() -> void:
	_build_from_glb()


## Spawn this cover's full 3D Blender model under Visual, recolour its paint
## surfaces for the cover variant and collect its meshes for the break fade.
func _build_from_glb() -> void:
	var inst := StreetPropLibrary.spawn(_visual, str(MODEL_IDS[kind]), Vector3.ZERO, 0.0)
	if inst == null:
		return
	inst.name = "Model"
	_apply_variant_tint(inst)
	for node: Node in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			_add(mi)


func _apply_variant_tint(inst: Node3D) -> void:
	match kind:
		Kind.CAR:
			var body: Color = CAR_COLORS[variant % CAR_COLORS.size()] as Color
			StreetPropLibrary.override_surface(inst, "CarPaint", GameVisuals.mat(body, 0.35))
		Kind.BIN:
			var body: Color = BIN_COLORS[variant % BIN_COLORS.size()] as Color
			StreetPropLibrary.override_surface(inst, "BinPaint", GameVisuals.mat(body, 0.55))
			StreetPropLibrary.override_surface(inst, "BinPaintDark", GameVisuals.mat(body.darkened(0.18), 0.55))
		Kind.GIFT:
			var wrap: Color = GIFT_COLORS[variant % GIFT_COLORS.size()] as Color
			StreetPropLibrary.override_surface(inst, "GiftWrap", GameVisuals.mat(wrap, 0.6))
			StreetPropLibrary.override_surface(inst, "GiftWrapDark", GameVisuals.mat(wrap.darkened(0.12), 0.6))
