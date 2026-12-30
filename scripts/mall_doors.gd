class_name MallDoors
extends Node3D
## The sliding mall entrance doors at the north end of the neighborhood. Uses
## the rigged doors model (models/mall_doors.glb, glass leaves skinned to
## Door_L / Door_R with the Blender Open / Close slide clips). Opening them
## costs one giant key and defines the mall leg of the run.

signal opened(doors: MallDoors)

const MODEL_PATH := "res://models/mall_doors.glb"
const COLLIDER_SIZE := Vector3(5.4, 3.8, 0.6)
const PROMPT_HEIGHT := 5.1

var is_open := false
var _model: BakedPropModel
var _body: StaticBody3D
var _collider: CollisionShape3D
var _prompt: Label3D
var _prompt_shown := false


func _ready() -> void:
	add_to_group("mall_doors")
	name = "MallDoors"
	_model = BakedPropModel.new()
	_model.name = "MallDoorsModel"
	add_child(_model)
	_model.setup(MODEL_PATH, 1.0)

	_body = StaticBody3D.new()
	_body.name = "MallDoorsBlocker"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_collider = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = COLLIDER_SIZE
	_collider.shape = box
	_collider.position = Vector3(0.0, COLLIDER_SIZE.y * 0.5, 0.0)
	_body.add_child(_collider)
	add_child(_body)

	_prompt = Label3D.new()
	_prompt.name = "MallDoorsPrompt"
	_prompt.font_size = 44
	_prompt.pixel_size = 0.006
	_prompt.outline_size = 14
	_prompt.modulate = Color("ffd166")
	_prompt.outline_modulate = Color("0b1730")
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.position = Vector3(0.0, PROMPT_HEIGHT, 0.0)
	_prompt.visible = false
	add_child(_prompt)
	_update_prompt()


func _update_prompt() -> void:
	if _prompt != null:
		_prompt.text = "A: OPEN MALL DOORS  •  1 KEY"
		_prompt.visible = _prompt_shown and not is_open


func model() -> BakedPropModel:
	return _model


func open(animated: bool = true) -> void:
	if is_open:
		return
	is_open = true
	if _body != null:
		_body.collision_layer = 0
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _model != null:
		if animated:
			_model.play_clip("Open", 1.0, false)
		else:
			_model.finish_clip_instant("Open")
	_prompt_shown = false
	_update_prompt()
	opened.emit(self)


func set_prompt_shown(shown: bool) -> void:
	_prompt_shown = shown
	_update_prompt()


func prompt_shown() -> bool:
	return _prompt != null and _prompt.visible


func prompt_text() -> String:
	return _prompt.text if _prompt != null else ""


func collider_disabled() -> bool:
	return _collider != null and _collider.disabled
