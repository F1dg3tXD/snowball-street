@tool
class_name FfaSpawn
extends Area3D
## Map entity: a free-for-all spawn point. Place it in a map scene to mark where
## players (and arena-survival enemies) can start. Entity scenes live in
## res://ent and are built with Area3D nodes so the Godot editor is the map
## editor: drop the entity, move it, run the game.

func _ready() -> void:
	# In the editor the pad stays visible as a debug shape (this script is
	# @tool, so the scene editor can show it). The running game only uses the
	# spawn point and hides it.
	if Engine.is_editor_hint():
		return
	add_to_group("spawn_ffa")
	add_to_group("map_entity")
	monitoring = false
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	hide_editor_markers()


## Hide the editor-only debug shapes in the running game.
func hide_editor_markers() -> void:
	for path: String in ["Pad"]:
		var marker := get_node_or_null(path) as Node3D
		if marker != null:
			marker.visible = false
