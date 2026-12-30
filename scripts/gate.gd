class_name Gate
extends Node3D
## One neighborhood gate between two districts. Uses the rigged gate model
## (models/gate.glb, leaves skinned to Gate_L / Gate_R). Closed, its collider
## blocks players and snowballs; open() spends a giant key from Main and plays
## the Blender Open clip so the two leaves swing apart.

signal opened(gate: Gate)

const MODEL_PATH := "res://models/gate.glb"
const COLLIDER_SIZE := Vector3(8.4, 2.8, 0.6)
const PROMPT_HEIGHT := 3.5

var gate_id := ""
var from_district := ""
var to_district := ""
var to_label := ""
var is_open := false
var _model: BakedPropModel
var _body: StaticBody3D
var _collider: CollisionShape3D
var _prompt: Label3D
var _prompt_shown := false
var _prompt_target_label := ""


## Call before adding to the tree. `yaw` 0 spans the gate along X (east-west
## boundary), PI/2 spans it along Z (north-south boundary).
func setup(p_id: String, p_from: String, p_to: String, p_to_label: String, p_pos: Vector3, yaw: float = 0.0) -> void:
	gate_id = p_id
	from_district = p_from
	to_district = p_to
	to_label = p_to_label
	_prompt_target_label = p_to_label
	name = "Gate_" + p_id
	position = p_pos
	rotation.y = yaw


func _ready() -> void:
	add_to_group("gates")
	_model = BakedPropModel.new()
	_model.name = "GateModel"
	add_child(_model)
	_model.setup(MODEL_PATH, 1.0)

	_body = StaticBody3D.new()
	_body.name = "GateBlocker"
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
	_prompt.name = "GatePrompt"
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
		var target := _prompt_target_label if _prompt_target_label != "" else to_label
		_prompt.text = "A: OPEN GATE TO %s  •  1 KEY" % target.to_upper()
		_prompt.visible = _prompt_shown and not is_open


## Prompt text names the district on the player's far side of the gate.
func set_prompt_target(label: String) -> void:
	var cleaned := label.strip_edges()
	if cleaned == "" or cleaned == _prompt_target_label:
		return
	_prompt_target_label = cleaned
	_update_prompt()


func model() -> BakedPropModel:
	return _model


## Open the gate: play the Blender swing animation and free the path.
func open(animated: bool = true) -> void:
	if is_open:
		return
	is_open = true
	_set_blocking(false)
	if _model != null:
		if animated:
			_model.play_clip("Open", 1.0, false)
		else:
			_model.finish_clip_instant("Open")
	_prompt_shown = false
	_update_prompt()
	opened.emit(self)


func _set_blocking(blocking: bool) -> void:
	if _body != null:
		_body.collision_layer = 1 if blocking else 0
	if _collider != null:
		_collider.set_deferred("disabled", not blocking)


func set_prompt_shown(shown: bool) -> void:
	_prompt_shown = shown
	_update_prompt()


func prompt_shown() -> bool:
	return _prompt != null and _prompt.visible


func prompt_text() -> String:
	return _prompt.text if _prompt != null else ""


func collider_disabled() -> bool:
	return _collider != null and _collider.disabled
