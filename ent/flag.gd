@tool
class_name FlagPoint
extends Area3D
## Map entity: a Capture the Flag home base. Team 0 = Red flag, 1 = Blue flag.
## In CTF a player grabs the enemy flag by getting inside `capture_radius` of
## it and carries it back to their own flag base to score. The pole, base,
## cloth and label are editor-only debug shapes that follow the team in the
## editor; the running game and replay playback hide them. Read `carried` for
## the flag state.

@export_enum("Red", "Blue") var team: int = 0:
	set(value):
		team = value
		if Engine.is_editor_hint() and is_inside_tree():
			apply_look()
@export var capture_radius := 1.6

var carried := false


func _ready() -> void:
	# In the editor the pole, base, cloth and label stay visible as debug
	# shapes. The running game hides them and only uses the capture area.
	if Engine.is_editor_hint():
		apply_look()
		return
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
	hide_editor_markers()


func contains_point(point: Vector3) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= capture_radius


func set_carried(value: bool) -> void:
	if carried == value:
		return
	carried = value
	apply_look()


## Update the debug cloth colour and label text to match the team and state
## (editor debug look and runtime state).
func apply_look() -> void:
	var color := GameModes.team_color(team)
	var cloth := get_node_or_null("Cloth") as MeshInstance3D
	if cloth != null:
		cloth.material_override = GameVisuals.mat(color, 0.6, 0.15)
	var label := get_node_or_null("Label") as Label3D
	if label != null:
		var base := "RED FLAG" if team == GameModes.TEAM_RED else "BLUE FLAG"
		label.text = base + (" (TAKEN)" if carried else "")
		label.modulate = color.lightened(0.4)


## Hide the editor-only debug shapes in the running game.
func hide_editor_markers() -> void:
	for path: String in ["Pole", "Base", "Cloth", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = false
