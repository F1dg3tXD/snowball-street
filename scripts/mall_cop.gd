class_name MallCop
extends Enemy
## A mall cop guarding the Mall Santa in the boss fight. Same rig, clips and
## throw AI as a rival kid, built from the Blender mall cop model, with more
## hit points. Cops hold a spot around Santa (guard_center_provider + offset),
## emit the rival red light, and while any cop is standing Santa takes half
## damage (see SantaBoss.guard_provider).
##
## Co-op snapshots carry "kind": "cop" so client puppets show the cop model
## (CoopEnemyView cop mode).

var guard_center_provider: Callable = Callable()
var guard_offset := Vector3.ZERO


func is_cop() -> bool:
	return true


func _ready() -> void:
	super._ready()
	add_to_group("mall_cops")


func model() -> MallCopModel:
	return _model as MallCopModel


## True while the cop is still standing (inactive spies during a cutscene are
## not knocked out).
func is_standing() -> bool:
	return state != State.KNOCKED_OUT and hp > 0


func _snapshot_kind() -> String:
	return "cop"


func setup(p_wave: int, color_index: int, p_target: Node3D, p_anchor: Vector3, rng_seed: int) -> void:
	super.setup(p_wave, color_index, p_target, p_anchor, rng_seed)
	max_hp = 3 + int((wave - 1) / 3)
	hp = max_hp
	# Cops are disciplined: tighter throws, a bit tougher than street rivals.
	_throw_interval = maxf(1.2, 2.2 - 0.08 * float(wave - 1))
	_throw_speed = 8.5
	_move_speed = 1.5


func _build_rig() -> void:
	var shadow := GameVisuals.flat_shadow(self, 0.48)
	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var model := MallCopModel.new()
	model.name = "MallCopModel"
	visual.add_child(model)
	model.ensure_built()
	model.apply_cop_colors()
	_visual = visual
	_shadow = shadow
	_model = model
	_held_ball = model.held_ball
	_meshes = model.meshes


func _physics_process(delta: float) -> void:
	if guard_center_provider.is_valid() and state != State.KNOCKED_OUT:
		var center: Variant = guard_center_provider.call()
		if center is Vector3:
			anchor = (center as Vector3) + guard_offset
	super._physics_process(delta)
