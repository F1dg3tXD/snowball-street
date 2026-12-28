extends SceneTree
## One-off project setup run with:
##   godot --headless --path . -s res://tools/setup_project.gd
## It writes the NES-style InputMap actions into project.godot and builds the
## main.tscn scene (Main root, MainCamera, World, Actors, HUD) with scripts
## attached. Run it again any time to restore the default bindings and scene.

const ACTIONS := {
	"dpad_up": {
		"keys": [KEY_W, KEY_UP],
		"buttons": [JOY_BUTTON_DPAD_UP],
		"axes": [[JOY_AXIS_LEFT_Y, -1.0]],
	},
	"dpad_down": {
		"keys": [KEY_S, KEY_DOWN],
		"buttons": [JOY_BUTTON_DPAD_DOWN],
		"axes": [[JOY_AXIS_LEFT_Y, 1.0]],
	},
	"dpad_left": {
		"keys": [KEY_A, KEY_LEFT],
		"buttons": [JOY_BUTTON_DPAD_LEFT],
		"axes": [[JOY_AXIS_LEFT_X, -1.0]],
	},
	"dpad_right": {
		"keys": [KEY_D, KEY_RIGHT],
		"buttons": [JOY_BUTTON_DPAD_RIGHT],
		"axes": [[JOY_AXIS_LEFT_X, 1.0]],
	},
	"button_a": {
		"keys": [KEY_X, KEY_K],
		"buttons": [JOY_BUTTON_A],
		"axes": [],
	},
	"button_b": {
		"keys": [KEY_Z, KEY_J],
		"buttons": [JOY_BUTTON_B],
		"axes": [],
	},
	"start": {
		"keys": [KEY_ENTER, KEY_KP_ENTER],
		"buttons": [JOY_BUTTON_START],
		"axes": [],
	},
	"select": {
		"keys": [KEY_SHIFT],
		"buttons": [JOY_BUTTON_BACK],
		"axes": [],
	},
}


func _init() -> void:
	_setup_input_map()
	_setup_project_settings()
	_build_main_scene()
	var err := ProjectSettings.save()
	print("setup_project: ProjectSettings.save() = ", err)
	quit(0 if err == OK else 1)


func _setup_input_map() -> void:
	for action_name in ACTIONS.keys():
		var info: Dictionary = ACTIONS[action_name]
		var events: Array = []
		for key in info["keys"]:
			var kev := InputEventKey.new()
			kev.physical_keycode = key
			events.append(kev)
		for button in info["buttons"]:
			var bev := InputEventJoypadButton.new()
			bev.device = -1
			bev.button_index = button
			events.append(bev)
		for pair in info["axes"]:
			var mev := InputEventJoypadMotion.new()
			mev.device = -1
			mev.axis = pair[0]
			mev.axis_value = pair[1]
			events.append(mev)
		ProjectSettings.set_setting("input/" + action_name, {
			"deadzone": 0.5,
			"events": events,
		})
		print("setup_project: input action '", action_name, "' with ", events.size(), " events")


func _setup_project_settings() -> void:
	ProjectSettings.set_setting("application/run/main_scene", "res://menuExamples/scenes/opening/opening.tscn")
	# Session state (Game) and WebRTC networking via Tube (Net) are autoloads.
	ProjectSettings.set_setting("autoload/Game", "*res://scripts/game_session.gd")
	ProjectSettings.set_setting("autoload/Net", "*res://scripts/net/network_manager.gd")
	ProjectSettings.set_setting("maaacks_menus_template/main_menu_scene_path", "res://scenes/menus/main_menu.tscn")
	ProjectSettings.set_setting("gui/theme/custom", "res://menuExamples/resources/themes/lab.tres")
	ProjectSettings.set_setting("display/window/size/viewport_width", 1280)
	ProjectSettings.set_setting("display/window/size/viewport_height", 720)
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 2)


func _build_main_scene() -> void:
	var root := Node3D.new()
	root.name = "Main"
	root.set_script(load("res://scripts/main.gd"))

	var camera := Camera3D.new()
	camera.name = "MainCamera"
	camera.position = Vector3(0.0, 16.5, 11.0)
	camera.fov = 48.0
	camera.current = true
	camera.set_script(load("res://scripts/camera_follow.gd"))
	_attach(root, camera)

	var world := Node3D.new()
	world.name = "World"
	_attach(root, world)

	var actors := Node3D.new()
	actors.name = "Actors"
	_attach(root, actors)

	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://scripts/hud.gd"))
	_attach(root, hud)

	var packed := PackedScene.new()
	var pack_err := packed.pack(root)
	var save_err := ResourceSaver.save(packed, "res://main.tscn")
	print("setup_project: main.tscn pack=", pack_err, " save=", save_err)
	root.free()


func _attach(root: Node, child: Node) -> void:
	root.add_child(child)
	child.owner = root
