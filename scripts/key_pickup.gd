class_name KeyPickup
extends Node3D
## The comically large golden key a rival wave drops in its district. Built
## from the Blender key model (models/key.glb) with its slow showroom Spin loop
## and a warm gold glow on the snow so players can spot it from the street.

signal collected(pickup: KeyPickup)

const MODEL_PATH := "res://models/key.glb"
const PICKUP_RADIUS := 2.0
const GOLD_LIGHT := Color(1.0, 0.82, 0.35)

var district_id := ""
var slot := 0
var total := 1
var collected_flag := false
var _model: BakedPropModel
var _light: OmniLight3D
var _label: Label3D


## p_slot / p_total index this key among the keys a plot dropped (0-based).
func setup(p_district: String, p_pos: Vector3, p_slot: int = 0, p_total: int = 1) -> void:
	district_id = p_district
	slot = p_slot
	total = maxi(1, p_total)
	name = "KeyPickup_" + p_district if p_slot <= 0 else "KeyPickup_%s_%d" % [p_district, p_slot]
	position = Vector3(p_pos.x, 0.0, p_pos.z)


func _ready() -> void:
	add_to_group("key_pickups")
	_model = BakedPropModel.new()
	_model.name = "KeyModel"
	add_child(_model)
	_model.setup(MODEL_PATH, 1.0)
	_model.play_clip("Spin_loop", 1.0, true)

	_light = OmniLight3D.new()
	_light.name = "KeyGlow"
	_light.light_color = GOLD_LIGHT
	_light.light_energy = 1.4
	_light.omni_range = 5.5
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 30.0
	_light.distance_fade_length = 10.0
	_light.position = Vector3(0.0, 1.5, 0.0)
	add_child(_light)

	_label = Label3D.new()
	_label.name = "KeyLabel"
	_label.text = "GIANT KEY" if total <= 1 else "GIANT KEY %d/%d" % [slot + 1, total]
	_label.font_size = 48
	_label.pixel_size = 0.0056
	_label.outline_size = 16
	_label.modulate = Color("ffe08a")
	_label.outline_modulate = Color("5a3a08")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, 2.9, 0.0)
	add_child(_label)


func model() -> BakedPropModel:
	return _model


func light() -> OmniLight3D:
	return _light


func collect() -> void:
	if collected_flag:
		return
	collected_flag = true
	collected.emit(self)
	queue_free()
