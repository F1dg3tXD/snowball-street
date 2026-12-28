class_name HillZone
extends Area3D
## Map entity: the King of the Hill zone. Stand inside `radius` while no other
## player is inside to score. Set `radius` in the inspector to resize the hill.

@export var radius := 4.2


func _ready() -> void:
	add_to_group("koth_hill")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	apply_size()


## Rebuild the capture shape and resize the painted ring from `radius`.
func apply_size() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.4
	var cs := get_node_or_null("Shape") as CollisionShape3D
	if cs != null:
		cs.shape = shape
		cs.position = Vector3(0.0, 0.2, 0.0)
	var ring := get_node_or_null("Ring") as MeshInstance3D
	if ring != null:
		ring.scale = Vector3(radius, 1.0, radius)


func contains_point(point: Vector3) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= radius


## Show or hide the painted hill ring and label (KOTH only; the zone stays).
func set_markers_visible(value: bool) -> void:
	for path: String in ["Ring", "Rim", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = value
