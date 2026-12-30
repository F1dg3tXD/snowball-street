class_name VictoryCinematic
extends CanvasLayer
## End-of-game victory cinematic, played at the full end of a multiplayer game
## (versus match or co-op run) BEFORE the Play of the Game recap.
##
## A SubViewport stage shows the winning player's kid on a podium under festive
## lights with confetti, playing one of the baked victory clips from the player
## Blender file (Victory_Wave, Victory_Jump, Victory_Spin, Victory_Dance,
## Victory_Flex), while the UI shows the winner's name and title. A / Enter /
## click / B / Esc skips it; it closes by itself after the clip show and emits
## finished(skipped).

signal finished(skipped: bool)

const DURATION := 5.5
const SKIP_GRACE := 0.2
const CAM_RADIUS := 4.9
const CAM_HEIGHT := 1.55
const LOOK_AT := Vector3(0.0, 1.06, 0.0)

var _root: Control
var _viewport: SubViewport
var _stage: Node3D
var _camera: Camera3D
var _pawn: PlayerPawn
var _model: KidModel
var _confetti: CPUParticles3D
var _title_label: Label
var _name_label: Label
var _subtitle_label: Label
var _skip_hint: Label
var _skip_button: Button
var _built := false
var _elapsed := 0.0
var _done := false
var _winner_name := ""
var _clip := ""
var _title := "VICTORY"


func _ready() -> void:
	layer = 39
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	if _root != null:
		UiScale.wrap_layer(self, _root)


func _build() -> void:
	if _built:
		return
	_built = true
	_root = Control.new()
	_root.name = "VictoryRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var container := SubViewportContainer.new()
	container.name = "Stage"
	_root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.name = "VictoryViewport"
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_viewport)

	var top := ColorRect.new()
	top.color = Color(0.03, 0.06, 0.16, 0.72)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	top.anchor_right = 1.0
	top.offset_bottom = 168.0

	var bottom := ColorRect.new()
	bottom.color = Color(0.03, 0.06, 0.16, 0.82)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom)
	bottom.anchor_top = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -62.0

	_title_label = MenuStyle.label("VICTORY", 44, MenuStyle.SUNNY, MenuStyle.NAVY, 10, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_title_label)
	_title_label.anchor_right = 1.0
	_title_label.offset_top = 18.0
	_title_label.offset_bottom = 70.0

	_name_label = MenuStyle.label("", 72, MenuStyle.WHITE, Color("1d4fae"), 16, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_name_label)
	_name_label.anchor_right = 1.0
	_name_label.offset_top = 64.0
	_name_label.offset_bottom = 140.0
	_name_label.clip_text = true

	_subtitle_label = MenuStyle.label("", 22, MenuStyle.ICE, MenuStyle.NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
	_root.add_child(_subtitle_label)
	_subtitle_label.anchor_top = 1.0
	_subtitle_label.anchor_right = 1.0
	_subtitle_label.anchor_bottom = 1.0
	_subtitle_label.offset_top = -122.0
	_subtitle_label.offset_bottom = -88.0

	_skip_hint = MenuStyle.label("A / ENTER / CLICK: SKIP", 19, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_RIGHT)
	_root.add_child(_skip_hint)
	_skip_hint.anchor_left = 1.0
	_skip_hint.anchor_top = 1.0
	_skip_hint.anchor_right = 1.0
	_skip_hint.anchor_bottom = 1.0
	_skip_hint.offset_left = -460.0
	_skip_hint.offset_right = -28.0
	_skip_hint.offset_top = -44.0
	_skip_hint.offset_bottom = -12.0

	_skip_button = Button.new()
	_skip_button.name = "SkipButton"
	_skip_button.flat = true
	_skip_button.focus_mode = Control.FOCUS_ALL
	_skip_button.text = ""
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		_skip_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_skip_button.pressed.connect(_skip)
	_root.add_child(_skip_button)
	_skip_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_stage()


func _build_stage() -> void:
	_stage = Node3D.new()
	_stage.name = "CinematicStage"
	_viewport.add_child(_stage)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("0b1730")
	sky_mat.sky_horizon_color = Color("1d4fae")
	sky_mat.ground_horizon_color = Color("1d3f88")
	sky_mat.ground_bottom_color = Color("0b1730")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.82, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("16265c")
	env.fog_density = 0.02
	env_node.environment = env
	_stage.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.rotation_degrees = Vector3(-42.0, 160.0, 0.0)
	key_light.light_color = Color(1.0, 0.96, 0.88)
	key_light.light_energy = 1.25
	key_light.shadow_enabled = true
	_stage.add_child(key_light)

	var front_light := OmniLight3D.new()
	front_light.name = "FrontLight"
	front_light.position = Vector3(0.9, 2.4, -3.0)
	front_light.light_color = Color("ffe8c2")
	front_light.light_energy = 3.0
	front_light.omni_range = 10.0
	_stage.add_child(front_light)

	var rim_light := OmniLight3D.new()
	rim_light.name = "RimLight"
	rim_light.position = Vector3(-1.7, 2.2, 2.3)
	rim_light.light_color = Color("9fd8ff")
	rim_light.light_energy = 2.6
	rim_light.omni_range = 9.0
	_stage.add_child(rim_light)

	# Snowy floor disc + festive podium with a gold rim.
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "SnowFloor"
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = 7.5
	floor_cyl.bottom_radius = 7.5
	floor_cyl.height = 0.2
	floor_cyl.radial_segments = 40
	floor_cyl.material = GameVisuals.mat(Color("eef6ff"), 0.9)
	floor_mesh.mesh = floor_cyl
	floor_mesh.position = Vector3(0.0, -0.1, 0.0)
	_stage.add_child(floor_mesh)

	var podium := MeshInstance3D.new()
	podium.name = "Podium"
	var pod_mesh := CylinderMesh.new()
	pod_mesh.top_radius = 1.30
	pod_mesh.bottom_radius = 1.50
	pod_mesh.height = 0.36
	pod_mesh.radial_segments = 36
	pod_mesh.material = GameVisuals.mat(Color("b5172b"), 0.55)
	podium.mesh = pod_mesh
	podium.position = Vector3(0.0, 0.18, 0.0)
	_stage.add_child(podium)

	var rim := MeshInstance3D.new()
	rim.name = "PodiumRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 1.28
	rim_mesh.outer_radius = 1.44
	rim_mesh.rings = 36
	rim_mesh.ring_segments = 10
	rim_mesh.material = GameVisuals.mat(Color("ffd166"), 0.35, 1.2)
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, 0.37, 0.0)
	_stage.add_child(rim)

	_confetti = CPUParticles3D.new()
	_confetti.name = "Confetti"
	_confetti.amount = 80
	_confetti.lifetime = 3.4
	_confetti.preprocess = 3.4
	_confetti.local_coords = false
	_confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_confetti.emission_box_extents = Vector3(3.2, 0.1, 2.2)
	_confetti.position = Vector3(0.0, 4.2, 0.0)
	_confetti.direction = Vector3(0.0, -1.0, 0.0)
	_confetti.spread = 28.0
	_confetti.gravity = Vector3(0.0, -2.4, 0.0)
	_confetti.initial_velocity_min = 0.5
	_confetti.initial_velocity_max = 1.6
	_confetti.scale_amount_min = 0.6
	_confetti.scale_amount_max = 1.4
	var confetti_mesh := BoxMesh.new()
	confetti_mesh.size = Vector3(0.09, 0.015, 0.05)
	confetti_mesh.material = GameVisuals.mat(Color("ffd166"), 0.25, 1.1)
	_confetti.mesh = confetti_mesh
	_confetti.color = Color("ffd166")
	_stage.add_child(_confetti)

	_camera = Camera3D.new()
	_camera.name = "CinematicCamera"
	_camera.fov = 50.0
	_camera.far = 120.0
	_camera.current = true
	_stage.add_child(_camera)


## Start the show. meta: {name, color_index, team, title, subtitle, clip}.
func start(meta: Dictionary) -> void:
	_build()
	_elapsed = 0.0
	_done = false
	_winner_name = str(meta.get("name", "Player"))
	_title = str(meta.get("title", "VICTORY"))
	_title_label.text = _title.to_upper()
	_name_label.text = _winner_name.to_upper()
	_subtitle_label.text = str(meta.get("subtitle", "")).to_upper()

	if _pawn != null and is_instance_valid(_pawn):
		_pawn.queue_free()
	_pawn = PlayerPawn.new()
	_pawn.name = "WinnerPawn"
	_stage.add_child(_pawn)
	_pawn.position = Vector3(0.0, 0.36, 0.0)
	_pawn.scale = Vector3.ONE * 1.2
	var color_index := int(meta.get("color_index", 0))
	if meta.has("team") and int(meta.get("team", -1)) >= 0:
		_pawn.apply_palette(color_index)
		_pawn.apply_team(int(meta["team"]))
	else:
		_pawn.apply_palette(color_index)
	_pawn.ensure_built()
	_model = _pawn.model

	var requested := str(meta.get("clip", ""))
	_clip = ""
	if requested != "" and _model.play_victory_anim(requested):
		_clip = requested
	else:
		var start_idx := absi(_winner_name.hash()) % KidModel.VICTORY_CLIPS.size()
		for i in KidModel.VICTORY_CLIPS.size():
			var candidate := KidModel.VICTORY_CLIPS[(start_idx + i) % KidModel.VICTORY_CLIPS.size()]
			if _model.play_victory_anim(candidate):
				_clip = candidate
				break
	if _confetti != null:
		_confetti.restart()
		_confetti.emitting = true
	_update_camera()
	UiModal.push(_root)
	if _skip_button != null:
		_skip_button.grab_focus.call_deferred()


func _update_camera() -> void:
	if _camera == null:
		return
	var t := clampf(_elapsed / DURATION, 0.0, 1.0)
	var angle := lerpf(-0.42, 0.42, t)
	var pos := Vector3(sin(angle) * CAM_RADIUS, CAM_HEIGHT + 0.12 * sin(_elapsed * 0.9), -cos(angle) * CAM_RADIUS)
	_camera.position = pos
	_camera.look_at(LOOK_AT, Vector3.UP)


func _process(delta: float) -> void:
	if _done or not _built:
		return
	_elapsed += delta
	_update_camera()
	if _elapsed > SKIP_GRACE:
		_skip_hint.modulate.a = 0.68 + 0.32 * sin(_elapsed * 5.0)
	if _elapsed >= DURATION:
		_finish(false)


func _unhandled_input(event: InputEvent) -> void:
	if not UiModal.is_top(_root):
		return
	if _done or _elapsed < SKIP_GRACE:
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_skip()


func _skip() -> void:
	if _done or _elapsed < SKIP_GRACE:
		return
	_finish(true)


## Public for tests and scripts: finish the cinematic now.
func skip_now() -> void:
	_finish(true)


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _model != null and is_instance_valid(_model):
		_model.stop_victory_anim()
	UiModal.pop(_root)
	finished.emit(skipped)
	queue_free()


func _exit_tree() -> void:
	if _root != null:
		UiModal.pop(_root)


func winner_name() -> String:
	return _winner_name


func clip_name() -> String:
	return _clip


func model() -> KidModel:
	return _model


func title_text() -> String:
	return _title_label.text if _title_label != null else ""


func is_done() -> bool:
	return _done


func elapsed() -> float:
	return _elapsed
