class_name FlagPoint
extends Area3D
## Map entity: a Capture the Flag home base. Team 0 = Red flag, 1 = Blue flag.
## In CTF a player grabs the enemy flag by getting inside `capture_radius` of
## it and carries it back to their own flag base to score. The cloth hides while
## the flag is carried.

@export_enum("Red", "Blue") var team: int = 0
@export var capture_radius := 1.6

var carried := false
var _markers_visible := true


func _ready() -> void:
	add_to_group("ctf_flag")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = capture_radius
	shape.height = 0.4
	var cs := get_node_or_null("Shape") as CollisionShape3D
	if cs != null:
		cs.shape = shape
		cs.position = Vector3(0.0, 0.2, 0.0)
	apply_look()


func contains_point(point: Vector3) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= capture_radius


func set_carried(value: bool) -> void:
	if carried == value:
		return
	carried = value
	apply_look()


func apply_look() -> void:
	var color := GameModes.team_color(team)
	var cloth := get_node_or_null("Cloth") as MeshInstance3D
	if cloth != null:
		cloth.material_override = GameVisuals.mat(color, 0.6, 0.15)
		cloth.visible = _markers_visible and not carried
	var label := get_node_or_null("Label") as Label3D
	if label != null:
		var base := "RED FLAG" if team == GameModes.TEAM_RED else "BLUE FLAG"
		label.text = base + (" (TAKEN)" if carried else "")
		label.modulate = color.lightened(0.4)


## Show or hide the flag model and label (CTF only; the capture shape stays).
func set_markers_visible(value: bool) -> void:
	_markers_visible = value
	for path: String in ["Pole", "Base", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = value
	apply_look()
