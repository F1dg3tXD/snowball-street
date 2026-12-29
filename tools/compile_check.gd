extends Node
## Loads every script under res://scripts, res://ent and res://tools, plus the
## game, menu, entity and arena map scenes to surface parse and compile errors. Run as a
## scene (autoloads must exist so Game/Net resolve):
##   godot --headless --path . res://tools/compile_check.tscn


func _ready() -> void:
	var paths: Array[String] = []
	paths.append_array(_collect("res://scripts"))
	paths.append_array(_collect("res://ent"))
	paths.append_array(_collect("res://tools"))
	var failed := 0
	for path: String in paths:
		var res: Resource = load(path)
		var ok := res != null
		if ok and res is GDScript:
			ok = (res as GDScript).can_instantiate()
		if not ok:
			failed += 1
			printerr("FAILED: ", path)
		else:
			print("ok: ", path)
	for scene_path: String in [
		"res://main.tscn",
		"res://menuExamples/scenes/opening/opening.tscn",
		"res://scenes/menus/main_menu.tscn",
		"res://scenes/menus/map_picker.tscn",
		"res://scenes/menus/multiplayer_menu.tscn",
		"res://scenes/menus/mods_menu.tscn",
		"res://scenes/menus/replays_menu.tscn",
		"res://scenes/replay_viewer.tscn",
		"res://menuExamples/scenes/menus/options_menu/controller/controller_options_menu.tscn",
		"res://scenes/loading_screen.tscn",
		"res://ent/heart.tscn",
		"res://ent/ffa_spawn.tscn",
		"res://ent/team_spawn.tscn",
		"res://ent/flag.tscn",
		"res://ent/hill.tscn",
		"res://maps/street.tscn",
		"res://maps/park.tscn",
		"res://maps/plaza.tscn",
	]:
		var packed := load(scene_path) as PackedScene
		if packed == null:
			failed += 1
			printerr("FAILED SCENE: ", scene_path)
		else:
			print("ok scene: ", scene_path)
	print("compile_check: ", paths.size(), " scripts, failed=", failed)
	get_tree().quit(0 if failed == 0 else 1)


func _collect(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir():
			if not entry.begins_with("."):
				out.append_array(_collect(dir_path + "/" + entry))
		elif entry.ends_with(".gd"):
			out.append(dir_path + "/" + entry)
		entry = dir.get_next()
	return out
