@tool
class_name HillZone
extends Area3D
## Map entity: the King of the Hill zone. Stand inside `radius` while no other
## player is inside to score. Set `radius` in the inspector to resize the hill:
## the editor's debug ring and rim follow it. The running game and replay
## playback hide the ring, rim and label and only use the capture zone.

@export var radius := 4.2:
	set(value):
		radius = value
		if Engine.is_editor_hint() and is_inside_tree():
			_apply_ring()


func _ready() -> void:
	# In the editor the painted ring, rim and label stay visible as debug
	# shapes at the zone size. The running game hides them.
	if Engine.is_editor_hint():
		_apply_ring()
		return
	add_to_group("koth_hill")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	apply_size()
	hide_editor_markers()


## Rebuild the capture shape and resize the painted ring and rim from `radius`.
func apply_size() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.4
	var cs := get_node_or_null("Shape") as CollisionShape3D
	if cs != null:
		cs.shape = shape
		cs.position = Vector3(0.0, 0.2, 0.0)
	_apply_ring()


func _apply_ring() -> void:
	for path: String in ["Ring", "Rim"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.scale = Vector3(radius, 1.0, radius)


func contains_point(point: Vector3) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= radius


## Hide the editor-only debug shapes in the running game.
func hide_editor_markers() -> void:
	for path: String in ["Ring", "Rim", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = false
