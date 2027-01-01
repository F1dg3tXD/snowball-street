class_name Shopkeeper
extends Node3D
## Friendly NPC who runs the mall upgrade-card shop. Uses the same rigged kid
## pawn as the player and the neighborhood neighbors (PlayerPawn / KidModel) in
## a green shop apron and red cap, instead of a static blockout mannequin:
##   - idles behind the counter and turns to face the kid when they walk up;
##   - waves and greets the kid (speech bubble) when they come close;
##   - shows a screen-space "[A] Upgrade Shop" prompt while the kid is in range.
## The interaction itself (opening ShopOverlay) stays in Main / MallComplex:
## this node only owns the character and its bubbles.

## Shop uniform colours (apron green, red cap, gold scarf).
const UNIFORM_COAT := Color("2f6b4f")
const UNIFORM_HAT := Color("c1121f")
const UNIFORM_SCARF := Color("ffd166")
const UNIFORM_SKIN := Color("f2c6a0")
const UNIFORM_TRIM := Color("fff4e6")
const WARM_LIGHT_COLOR := Color(1.0, 0.78, 0.32)

const GREET_RADIUS := 4.6
const GREET_LEVEL_HEIGHT := 2.6
const GREET_COOLDOWN := 8.0
const WAVE_TIME := 2.2
const GREET_LINE := "Upgrade cards for sale! Spend your snowball money here."
const PROMPT_TEXT := "Upgrade Shop"

## Yaw (rotation.y) the keeper returns to when nobody is close. 0 faces -Z
## (the shop door / counter front).
var home_yaw := 0.0
## Automatic "[A] Upgrade Shop" prompt while the kid stands in front of the
## counter. Call set_prompt_shown() to drive it manually instead.
var auto_prompt := true

var _pawn: PlayerPawn
var _light: OmniLight3D
var _layer: CanvasLayer
var _bubble_root: Control
var _speech_panel: PanelContainer
var _speech_label: RichTextLabel
var _prompt_panel: PanelContainer
var _prompt_label: RichTextLabel
var _prompt_text_override := ""
var _prompt_shown := false
var _speech_raw := ""
var _speech_until_msec := 0
var _speech_shown := false
var _near := false
var _was_near := false
var _greet_cd := 0.0
var _wave_left := 0.0
var _built := false
var _icons: Node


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
	add_child(_pawn)
	_pawn.ensure_built()
	_pawn.model.apply_colors(UNIFORM_COAT, UNIFORM_HAT, UNIFORM_SCARF, UNIFORM_SKIN, UNIFORM_TRIM)
	_pawn.drive_anim(0.0, 0.0, 0.0)
	_pawn.model.set_leg_ik_enabled(false)

	_light = OmniLight3D.new()
	_light.name = "KeeperLight"
	_light.light_color = WARM_LIGHT_COLOR
	_light.light_energy = 1.1
	_light.omni_range = 4.2
	_light.position = Vector3(0.0, 1.3, 0.0)
	add_child(_light)

	_layer = CanvasLayer.new()
	_layer.name = "BubbleLayer"
	# Same game UI band as the HUD and NPC bubbles (16..199), so the XMB save
	# preview hides the speech bubble and the shop prompt too.
	_layer.layer = 16
	add_child(_layer)
	_bubble_root = Control.new()
	_bubble_root.name = "Bubbles"
	_bubble_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_bubble_root)

	_speech_panel = PanelContainer.new()
	_speech_panel.name = "SpeechBubble"
	_speech_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(Color(0.06, 0.18, 0.14, 0.96), Color(1.0, 0.82, 0.4, 0.9), 3, 16, 8))
	_speech_panel.visible = false
	_bubble_root.add_child(_speech_panel)
	_speech_label = RichTextLabel.new()
	_speech_label.name = "SpeechLabel"
	_speech_label.bbcode_enabled = true
	_speech_label.fit_content = true
	_speech_label.scroll_active = false
	_speech_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_label.custom_minimum_size = Vector2(340.0, 0.0)
	_speech_label.add_theme_font_size_override("normal_font_size", 20)
	_speech_label.add_theme_color_override("default_color", MenuStyle.WHITE)
	_speech_panel.add_child(MenuStyle.margin(_speech_label, 14, 8))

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


## The rigged pawn this NPC drives (tests and animation code).
func pawn() -> PlayerPawn:
	_build()
	return _pawn


## True while the keeper has a customer in front of the counter.
func customer_near() -> bool:
	return _near


## Local yaw (rotation.y) that turns the keeper toward a world position.
## Converts into the parent room's space so a rotated shop room (the mall
## rotates its rooms) still makes the keeper face the kid straight on.
func face_yaw_to(world_pos: Vector3) -> float:
	var local_pos := world_pos
	var parent3d := get_parent() as Node3D
	if parent3d != null:
		local_pos = parent3d.to_local(world_pos)
	var dx := local_pos.x - position.x
	var dz := local_pos.z - position.z
	if Vector2(dx, dz).length() < 0.001:
		return rotation.y
	return atan2(-dx, -dz)


## Override the automatic prompt: show/hide it with your own text. An empty
## text keeps the default "A: Upgrade Shop".
func set_prompt_shown(shown: bool, text: String = "") -> void:
	auto_prompt = false
	_prompt_shown = shown
	_prompt_text_override = text
	_refresh_icons()


## Back to the automatic prompt near the counter.
func use_auto_prompt() -> void:
	auto_prompt = true
	_prompt_shown = false
	_refresh_icons()


## Show a speech bubble for `duration` seconds (0 keeps it until replaced).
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
	_speech_until_msec = 0
	if _speech_panel != null:
		_speech_panel.visible = false


func prompt_shown() -> bool:
	return _prompt_panel != null and _prompt_panel.visible


func speech_visible() -> bool:
	return _speech_panel != null and _speech_panel.visible


func speech_text() -> String:
	return _speech_label.text if _speech_label != null else ""


func prompt_text() -> String:
	return _prompt_label.text if _prompt_label != null else ""


func is_waving() -> bool:
	return _wave_left > 0.0


## Wave and greet the kid. Called automatically when they walk up to the
## counter; also safe to call from dialogue / a cutscene.
func greet() -> void:
	_greet_cd = GREET_COOLDOWN
	set_speech(GREET_LINE, 3.2)
	if _pawn != null and _pawn.model.play_victory_anim("Victory_Wave"):
		_wave_left = WAVE_TIME
	else:
		_wave_left = 0.0


func _process(delta: float) -> void:
	if not _built:
		return
	# The mall hides floors that are not being viewed; skip all work (and hide
	# the screen-space bubbles) while this room is culled.
	if not is_visible_in_tree():
		if _near or _was_near:
			_near = false
			_was_near = false
			_refresh_icons()
		if _speech_panel != null:
			_speech_panel.visible = false
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return
	_greet_cd = maxf(0.0, _greet_cd - delta)
	if _speech_until_msec > 0 and Time.get_ticks_msec() >= _speech_until_msec:
		clear_speech()
	var player := _player_node() if is_inside_tree() else null
	_near = false
	var face_yaw := home_yaw
	if player != null and is_instance_valid(player):
		var to := player.global_position - global_position
		var flat := Vector2(to.x, to.z).length()
		_near = flat <= GREET_RADIUS and absf(to.y) <= GREET_LEVEL_HEIGHT
		if _near and flat > 0.15:
			face_yaw = face_yaw_to(player.global_position)
	if _near != _was_near:
		_refresh_icons()
	if absf(angle_difference(rotation.y, face_yaw)) > 0.002:
		rotation.y = lerp_angle(rotation.y, face_yaw, 1.0 - exp(-6.0 * delta))
	if _wave_left > 0.0:
		_wave_left = maxf(0.0, _wave_left - delta)
		if _wave_left <= 0.0:
			_pawn.model.stop_victory_anim()
			_pawn.drive_anim(0.0, 0.0, 0.0)
	else:
		_pawn.drive_anim_smooth(0.0, 0.0, 0.0, delta)
	if _near and not _was_near and _greet_cd <= 0.0:
		greet()
	_was_near = _near
	_update_bubbles()


func _refresh_icons() -> void:
	if _prompt_label == null or _speech_label == null:
		return
	var show_prompt := _prompt_shown or (auto_prompt and _near)
	if show_prompt:
		var label := _prompt_text_override if _prompt_text_override != "" else PROMPT_TEXT
		_prompt_label.text = InputIconText.process("[input_button_a] %s" % label, 20)
		_prompt_panel.reset_size()
	else:
		_prompt_label.text = ""
	if _speech_raw != "":
		_speech_label.text = InputIconText.process(_speech_raw, 20)
		_speech_panel.reset_size()
	else:
		_speech_label.text = ""


func _update_bubbles() -> void:
	if _bubble_root == null:
		return
	var camera := _active_camera()
	var show_speech := _speech_shown and is_visible_in_tree()
	var show_prompt := (_prompt_shown or (auto_prompt and _near)) and is_visible_in_tree()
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
	else:
		_speech_panel.visible = false


func _player_node() -> Node3D:
	if not is_inside_tree():
		return null
	for node: Node in get_tree().get_nodes_in_group("player"):
		if node is Node3D and is_instance_valid(node):
			return node as Node3D
	return null


func _active_camera() -> Camera3D:
	if is_inside_tree():
		return get_viewport().get_camera_3d()
	return null
