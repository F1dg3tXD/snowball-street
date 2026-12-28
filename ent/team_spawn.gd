class_name TeamSpawn
extends Area3D
## Map entity: a team spawn point (Red or Blue). Used by Team Deathmatch and
## Capture the Flag. Change `team` in the inspector to switch sides.

@export_enum("Red", "Blue") var team: int = 0


func _ready() -> void:
	add_to_group("spawn_team")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	apply_look()


## Update the pad colour and label to match the team (also callable from a test).
func apply_look() -> void:
	var color := GameModes.team_color(team)
	var pad := get_node_or_null("Pad") as MeshInstance3D
	if pad != null:
		pad.material_override = GameVisuals.mat(color, 0.55, 0.3)
	var label := get_node_or_null("Label") as Label3D
	if label != null:
		label.text = "RED SPAWN" if team == GameModes.TEAM_RED else "BLUE SPAWN"
		label.modulate = color.lightened(0.4)


## Show or hide the editor pad and label (Main hides markers of entities that
## the current game mode does not use).
func set_markers_visible(value: bool) -> void:
	for path: String in ["Pad", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = value
