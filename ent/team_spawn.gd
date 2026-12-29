@tool
class_name TeamSpawn
extends Area3D
## Map entity: a team spawn point (Red or Blue). Used by Team Deathmatch and
## Capture the Flag. Change `team` in the inspector to switch sides: the
## editor's debug pad and label follow the team.

@export_enum("Red", "Blue") var team: int = 0:
	set(value):
		team = value
		if Engine.is_editor_hint() and is_inside_tree():
			apply_look()


func _ready() -> void:
	# In the editor the pad and label stay visible as debug shapes in the team
	# colour. The running game only uses the spawn point and hides them.
	if Engine.is_editor_hint():
		apply_look()
		return
	add_to_group("spawn_team")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	apply_look()
	hide_editor_markers()


## Update the pad colour and label to match the team (editor debug look and
## runtime state).
func apply_look() -> void:
	var color := GameModes.team_color(team)
	var pad := get_node_or_null("Pad") as MeshInstance3D
	if pad != null:
		pad.material_override = GameVisuals.mat(color, 0.55, 0.3)
	var label := get_node_or_null("Label") as Label3D
	if label != null:
		label.text = "RED SPAWN" if team == GameModes.TEAM_RED else "BLUE SPAWN"
		label.modulate = color.lightened(0.4)


## Hide the editor-only debug shapes in the running game.
func hide_editor_markers() -> void:
	for path: String in ["Pad", "Label"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = false
