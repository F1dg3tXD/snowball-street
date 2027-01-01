class_name StoryNpc
extends Node3D
## Friendly neighborhood character for Story Mode and the Tutorial coach.
## Reuses the rigged kid pawn (PlayerPawn) and draws two screen-space speech
## bubbles above its head:
##   - a prompt bubble ("A: Talk") when the kid is close enough to interact;
##   - a speech bubble with the character's line, with [input_*] tokens turned
##     into device icons through InputIconText.
## The bubbles follow the character with Camera3D.unproject_position() and hide
## when the character is behind the camera or far away.

## Allies (neighbors, the Coach and friendly players) glow green.
const ALLY_LIGHT_COLOR := Color(0.2, 1.0, 0.35)

var npc_name := "Neighbor"
var color_index := 2
var cue := ""
var clue_text := ""
var talked := false

var _pawn: PlayerPawn
var _layer: CanvasLayer
var _bubble_root: Control
var _speech_panel: PanelContainer
var _speech_label: RichTextLabel
var _prompt_panel: PanelContainer
var _prompt_label: RichTextLabel
var _camera: Camera3D
var _prompt_shown := false
var _prompt_action := "button_a"
var _prompt_text := "Talk"
var _speech_raw := ""
var _prompt_raw := ""
## Logical visibility of each bubble. The panels are hidden while the
## character is behind the camera or far away, so their own `visible` flag
## cannot be used as the input state (or a bubble would never come back).
var _speech_shown := false
var _speech_until_msec := 0
var _built := false
var _icons: Node
var _ally_light: OmniLight3D = null


## Build the character before or after adding it to the tree.
func setup(display_name: String, palette_index: int, dialogue_cue: String, clue: String, camera_node: Camera3D) -> void:
	npc_name = display_name
	color_index = palette_index
	cue = dialogue_cue
	clue_text = clue
	_camera = camera_node
	_build()


func _ready() -> void:
	_build()
	_icons = get_tree().root.get_node_or_null("InputIcons")
	if _icons != null and _icons.has_signal("icons_changed") and not _icons.icons_changed.is_connected(_refresh_icons):
		_icons.icons_changed.connect(_refresh_icons)
	_refresh_icons()


func _exit_tree() -> void:
	if _icons != null and is_instance_valid(_icons) and _icons.has_signal("icons_changed") and _icons.icons_changed.is_connected(_refresh_icons):
		_icons.icons_changed.disconnect(_refresh_icons)


func _build() -> void:
	if _built:
		return
	_built = true
	_pawn = PlayerPawn.new()
	_pawn.name = "Pawn"
	_pawn.color_index = color_index
	add_child(_pawn)
	_pawn.apply_palette(color_index)
	_pawn.drive_anim(0.0, 0.0, 0.0)

	_ally_light = OmniLight3D.new()
	_ally_light.name = "AllyLight"
	_ally_light.light_color = ALLY_LIGHT_COLOR
	_ally_light.light_energy = 1.15
	_ally_light.omni_range = 4.4
	_ally_light.position = Vector3(0.0, 1.2, 0.0)
	add_child(_ally_light)

	_layer = CanvasLayer.new()
	_layer.name = "BubbleLayer"
	# Game UI band: hidden from XMB save thumbnails like the HUD.
	_layer.layer = 16
	add_child(_layer)
	_bubble_root = Control.new()
	_bubble_root.name = "Bubbles"
	_bubble_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_bubble_root)

	# Speech bubble (longer line, icons allowed).
	_speech_panel = PanelContainer.new()
	_speech_panel.name = "SpeechBubble"
	_speech_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(Color(0.06, 0.13, 0.28, 0.96), Color(0.62, 0.85, 1.0, 0.85), 3, 16, 8))
	_speech_panel.visible = false
	_bubble_root.add_child(_speech_panel)
	_speech_label = RichTextLabel.new()
	_speech_label.name = "SpeechLabel"
	_speech_label.bbcode_enabled = true
	_speech_label.fit_content = true
	_speech_label.scroll_active = false
	_speech_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_label.custom_minimum_size = Vector2(360.0, 0.0)
	_speech_label.add_theme_font_size_override("normal_font_size", 20)
	_speech_label.add_theme_color_override("default_color", MenuStyle.WHITE)
	_speech_panel.add_child(MenuStyle.margin(_speech_label, 14, 8))

	# Interaction prompt ("A: Talk" / "A: Next").
	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "PromptBubble"
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(MenuStyle.NAVY_PANEL, Color("ffd166"), 3, 14, 8))
	_prompt_panel.visible = false
	_bubble_root.add_child(_prompt_panel)
	_prompt_label = RichTextLabel.new()
	_prompt_label.name = "PromptLabel"
	_prompt_label.bbcode_enabled = true
	_prompt_label.fit_content = true
	_prompt_label.scroll_active = false
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt_label.add_theme_font_size_override("normal_font_size", 21)
	_prompt_label.add_theme_color_override("default_color", MenuStyle.SUNNY)
	_prompt_panel.add_child(MenuStyle.margin(_prompt_label, 14, 6))

	_refresh_icons()


## Turn toward a world position (the kid's spawn or the player).
func face_point(pos: Vector3) -> void:
	var dir := pos - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		rotation.y = atan2(-dir.x, -dir.z)


## Flat unit vector the witness is facing (used by the dialogue camera).
func forward_direction() -> Vector3:
	var flat := -global_transform.basis.z
	flat.y = 0.0
	return flat.normalized() if flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)


## Show or hide the interaction prompt bubble above the head.
func set_prompt_shown(shown: bool, action: String = "button_a", text: String = "Talk") -> void:
	_prompt_shown = shown
	_prompt_action = action
	_prompt_text = text
	if _prompt_panel != null:
		_prompt_panel.visible = shown
	_refresh_icons()


## Show a speech bubble. A duration of 0 keeps it visible until replaced.
func set_speech(text: String, duration: float = 0.0) -> void:
	_speech_raw = text
	_speech_shown = not text.strip_edges().is_empty()
	_speech_until_msec = 0 if duration <= 0.0 else Time.get_ticks_msec() + int(duration * 1000.0)
	if _speech_panel != null:
		_speech_panel.visible = _speech_shown
	_refresh_icons()


func clear_speech() -> void:
	_speech_raw = ""
	_speech_shown = false
	if _speech_panel != null:
		_speech_panel.visible = false


## Punch the Phantom Camera in on this character (and `listener`, usually the
## kid) for a talk. Returns true when the camera accepted the shot.
func begin_talk_shot(listener: Node3D = null) -> bool:
	var cam := _active_camera() as FollowCamera
	if cam != null and cam.has_method("begin_dialogue_shot"):
		return cam.begin_dialogue_shot(self, listener)
	return false


## Leave the dialogue punch-in started by begin_talk_shot().
func end_talk_shot() -> void:
	var cam := _active_camera() as FollowCamera
	if cam != null and cam.has_method("end_dialogue_shot"):
		cam.end_dialogue_shot()


## True while the talk punch-in is still on this character.
func is_talk_shot_active() -> bool:
	var cam := _active_camera() as FollowCamera
	return cam != null and cam.is_dialogue_shot_active() and cam.shot_focus() == self


func prompt_shown() -> bool:
	return _prompt_panel != null and _prompt_panel.visible


func speech_visible() -> bool:
	return _speech_panel != null and _speech_panel.visible


## Text shown in the speech bubble (after icon token replacement).
func speech_text() -> String:
	return _speech_label.text if _speech_label != null else ""


func prompt_text() -> String:
	return _prompt_label.text if _prompt_label != null else ""


func ally_light() -> OmniLight3D:
	return _ally_light


func speech_label() -> RichTextLabel:
	return _speech_label


func prompt_label() -> RichTextLabel:
	return _prompt_label


func _refresh_icons() -> void:
	if _speech_label == null or _prompt_label == null:
		return
	if _prompt_shown:
		_prompt_raw = "[input_%s] %s" % [_prompt_action, _prompt_text]
		_prompt_label.text = InputIconText.process(_prompt_raw, 20)
		_prompt_panel.reset_size()
	else:
		_prompt_raw = ""
	if _speech_raw != "":
		_speech_label.text = InputIconText.process(_speech_raw, 20)
		_speech_panel.reset_size()
	else:
		_speech_label.text = ""
	if not _prompt_shown:
		_prompt_panel.visible = false


func set_speech_persistent(text: String) -> void:
	set_speech(text, 0.0)


func _process(_delta: float) -> void:
	if _speech_until_msec > 0 and Time.get_ticks_msec() >= _speech_until_msec:
		_speech_until_msec = 0
		clear_speech()
	_update_bubbles()


func _update_bubbles() -> void:
	if _bubble_root == null:
		return
	var camera := _active_camera()
	# Use the logical flags, not the panel's own visible state: an off-screen
	# bubble is hidden here and must come back when the camera turns to it.
	var show_speech := _speech_shown
	var show_prompt := _prompt_shown
	if camera == null or (not show_speech and not show_prompt):
		_speech_panel.visible = false
		_prompt_panel.visible = false
		return
	if camera.global_position.distance_to(global_position) > 34.0 or camera.is_position_behind(global_position + Vector3(0.0, 2.15, 0.0)):
		_speech_panel.visible = false
		_prompt_panel.visible = false
		return
	var head := global_position + Vector3(0.0, 2.15, 0.0)
	var screen := camera.unproject_position(head)
	var vp := get_viewport().get_visible_rect().size
	var top_y := screen.y - 10.0
	if show_prompt:
		_prompt_panel.visible = true
		_prompt_panel.reset_size()
		var ps := _prompt_panel.size
		_prompt_panel.position = Vector2(clampf(screen.x - ps.x * 0.5, 6.0, maxf(6.0, vp.x - ps.x - 6.0)), maxf(6.0, top_y - ps.y))
		top_y = _prompt_panel.position.y - 6.0
	else:
		_prompt_panel.visible = false
	if show_speech:
		_speech_panel.visible = true
		_speech_panel.reset_size()
		var ss := _speech_panel.size
		_speech_panel.position = Vector2(clampf(screen.x - ss.x * 0.5, 6.0, maxf(6.0, vp.x - ss.x - 6.0)), maxf(6.0, top_y - ss.y))
		_speech_panel.modulate.a = 1.0
	else:
		_speech_panel.visible = false


func _active_camera() -> Camera3D:
	if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree():
		return _camera
	if is_inside_tree():
		return get_viewport().get_camera_3d()
	return null
