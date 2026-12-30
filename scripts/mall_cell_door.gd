class_name MallCellDoor
extends Node3D
## Sliding glass door that guards a mall shop cell. Closed and solid until the
## previous shop's wave is cleared, then it slides open and disables its
## collider. Door local X is the opening span (width), local Z is the wall.

const WIDTH := 5.0
const HEIGHT := 3.6

var label_text := "LOCKED"
var unlocked := false
var _body: StaticBody3D
var _shape: CollisionShape3D
var _left: MeshInstance3D
var _right: MeshInstance3D
var _label: Label3D
var _built := false


func setup(p_label: String, p_unlocked: bool = false) -> void:
	label_text = p_label
	unlocked = p_unlocked
	name = "MallCellDoor"


func _ready() -> void:
	_build()
	if unlocked:
		_apply_unlocked(false, true)


func _build() -> void:
	if _built:
		return
	_built = true
	_body = StaticBody3D.new()
	_body.name = "DoorBody"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_shape = CollisionShape3D.new()
	_shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, 0.55)
	_shape.shape = box
	_shape.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	_body.add_child(_shape)
	var frame_mat := GameVisuals.mat(Color("334155"), 0.35, 0.3)
	for side: float in [-1.0, 1.0]:
		var post := GameVisuals.box(self, Vector3(0.28, HEIGHT + 0.2, 0.7), Vector3(side * (WIDTH * 0.5 + 0.14), (HEIGHT + 0.2) * 0.5, 0.0), Color("334155"))
		post.name = "DoorPost"
		post.material_override = frame_mat
	var lintel := GameVisuals.box(self, Vector3(WIDTH + 0.56, 0.3, 0.7), Vector3(0.0, HEIGHT + 0.15, 0.0), Color("334155"))
	lintel.name = "DoorLintel"
	lintel.material_override = frame_mat
	_left = GameVisuals.box(self, Vector3(WIDTH * 0.5 - 0.05, HEIGHT - 0.1, 0.18), Vector3(-WIDTH * 0.25, HEIGHT * 0.5, 0.0), Color("8fd3ff"))
	_left.name = "PanelLeft"
	_left.mesh.material = GameVisuals.mat(Color("8fd3ff"), 0.12, 0.55)
	_right = GameVisuals.box(self, Vector3(WIDTH * 0.5 - 0.05, HEIGHT - 0.1, 0.18), Vector3(WIDTH * 0.25, HEIGHT * 0.5, 0.0), Color("8fd3ff"))
	_right.name = "PanelRight"
	_right.mesh.material = _left.mesh.material
	_label = Label3D.new()
	_label.name = "DoorLabel"
	_label.text = label_text
	_label.font_size = 48
	_label.pixel_size = 0.006
	_label.outline_size = 14
	_label.modulate = Color("ffd166") if unlocked else Color("ff8fa3")
	_label.outline_modulate = Color("0b1730")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, 4.15, 0.0)
	add_child(_label)


func is_unlocked() -> bool:
	return unlocked


func is_open() -> bool:
	return unlocked


func collider_disabled() -> bool:
	return unlocked and _body != null and _body.collision_layer == 0


## Slide the door open and remove its blocking collider.
func unlock(animated: bool = true) -> void:
	if unlocked:
		return
	_build()
	unlocked = true
	_apply_unlocked(animated, false)


func _apply_unlocked(animated: bool, silent: bool) -> void:
	_build()
	unlocked = true
	if _body != null:
		_body.collision_layer = 0
	if _shape != null:
		_shape.set_deferred("disabled", true)
	if !silent and animated and is_inside_tree():
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_left, "position:x", -WIDTH * 0.86, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_right, "position:x", WIDTH * 0.86, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_left.position.x = -WIDTH * 0.86
		_right.position.x = WIDTH * 0.86
	if _label != null:
		_label.text = "OPEN"
		_label.modulate = Color("8dffb8")
	if _left != null and _left.mesh != null and _left.mesh.material is StandardMaterial3D:
		(_left.mesh.material as StandardMaterial3D).albedo_color = Color(0.55, 0.95, 0.72, 0.5)
	if _right != null and _right.mesh != null and _right.mesh.material is StandardMaterial3D:
		(_right.mesh.material as StandardMaterial3D).albedo_color = Color(0.55, 0.95, 0.72, 0.5)
