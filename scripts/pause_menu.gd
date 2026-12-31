class_name PauseMenu
extends CanvasLayer
## Pause menu opened with Start. Works in solo (the tree is paused by Main) and
## in multiplayer (the match keeps running; Restart becomes hidden and Main
## Menu becomes Leave Match). Buttons: Resume, Restart, Options, Main Menu /
## Leave Match, Quit Game. The Options button opens the Maaack options window
## (audio, video and input mapping).

signal closed
signal restart_requested
signal main_menu_requested
signal quit_requested

const NAVY_PANEL := Color(0.06, 0.12, 0.27, 0.96)
const ICE := Color("9fd8ff")
const SUNNY := Color("ffd166")
const WHITE := Color("f8fbff")
const OPTIONS_SCENE := "res://menuExamples/scenes/windows/pause_menu_options_window.tscn"

var _root: Control
var _panel: PanelContainer
var _panel_tween: Tween
var _subtitle: Label
var _resume_button: Button
var _restart_button: Button
var _options_button: Button
var _main_button: Button
var _quit_button: Button
var _options_window: Node = null
var _multiplayer := false
var _nav: MenuInput


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	UiScale.wrap_layer(self, _root)
	visible = false
	_nav = MenuInput.new()
	_nav.name = "PauseNav"
	# Child of the modal root so the nav belongs to the modal that is in focus.
	_root.add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.on_back = Callable(self, "close")
	_nav.set_enabled(false)


func is_open() -> bool:
	return visible


func is_options_open() -> bool:
	return _options_window != null and is_instance_valid(_options_window) and (_options_window as Control).visible


func open(is_multiplayer: bool) -> void:
	_multiplayer = is_multiplayer
	_close_options()
	_subtitle.text = "The match keeps running for everyone." if _multiplayer else "Take a snow break."
	_restart_button.visible = not _multiplayer
	_main_button.text = "Leave Match" if _multiplayer else "Main Menu"
	visible = true
	UiModal.push(_root)
	_animate_open()
	if _nav != null:
		_nav.set_enabled(true)
	_resume_button.grab_focus()


## Panel pop + fade on open (220 ms ease-out, runs while the tree is paused).
## The root keeps the exact compact UI scale set by UiScale.wrap_layer().
func _animate_open() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	if _panel_tween != null and _panel_tween.is_valid():
		_panel_tween.kill()
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.96, 0.96)
	if not is_inside_tree():
		_panel.modulate.a = 1.0
		_panel.scale = Vector2.ONE
		return
	_panel_tween = _panel.create_tween()
	_panel_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_panel_tween.set_ease(Tween.EASE_OUT)
	_panel_tween.set_trans(Tween.TRANS_CUBIC)
	_panel_tween.tween_callback(func() -> void:
		if is_instance_valid(_panel):
			_panel.pivot_offset = _panel.size * 0.5
	)
	_panel_tween.tween_property(_panel, "modulate:a", 1.0, 0.22)
	_panel_tween.parallel().tween_property(_panel, "scale", Vector2.ONE, 0.22)


func close() -> void:
	if not visible:
		return
	_close_options()
	if _panel_tween != null and _panel_tween.is_valid():
		_panel_tween.kill()
	_panel_tween = null
	if _panel != null and is_instance_valid(_panel):
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 1.0
	visible = false
	UiModal.pop(_root)
	if _nav != null:
		_nav.set_enabled(false)
	closed.emit()


func _nav_ring() -> Array:
	var out: Array = [_resume_button]
	if _restart_button.visible:
		out.append(_restart_button)
	out.append_array([_options_button, _main_button, _quit_button])
	return out


## Focusable controls inside the options window (all tabs), so the controller
## D-pad / A / B work there with the game's own (possibly remapped) actions.
func _options_ring() -> Array:
	var out: Array = []
	if _options_window != null and is_instance_valid(_options_window):
		_collect_focusables(_options_window, out)
	return out


func _collect_focusables(node: Node, out: Array) -> void:
	for child: Node in node.get_children():
		if child is Control:
			var control := child as Control
			if not control.is_visible_in_tree():
				continue
			if control is BaseButton and not (control as BaseButton).disabled and not (control is TabBar):
				if control.focus_mode != Control.FOCUS_NONE:
					out.append(control)
			elif control is HSlider and control.focus_mode != Control.FOCUS_NONE:
				out.append(control)
		_collect_focusables(child, out)


func _close_options() -> void:
	if _options_window != null and is_instance_valid(_options_window):
		if _options_window is Control:
			UiModal.pop(_options_window as Control)
		_options_window.queue_free()
	_options_window = null


# -- UI construction ----------------------------------------------------------

func _label(text: String, font_size: int, color: Color, outline_color: Color = NAVY_PANEL, outline: int = 6, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline_color)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_style(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.03, 0.1, 0.4)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


func _style_button(button: Button, accent: Color, base_bg: Color) -> void:
	button.custom_minimum_size = Vector2(340.0, 54.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 24)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 18.0
		sb.content_margin_right = 18.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		sb.bg_color = base_bg
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.35)
		sb.set_border_width_all(2)
		if state == "hover":
			sb.bg_color = base_bg.lightened(0.12)
			sb.border_color = accent
		elif state == "pressed":
			sb.bg_color = base_bg.darkened(0.15)
			sb.border_color = accent
		elif state == "focus":
			sb.bg_color = base_bg.lightened(0.16)
			sb.border_color = SUNNY
			sb.set_border_width_all(4)
		elif state == "disabled":
			sb.bg_color = Color(base_bg.r, base_bg.g, base_bg.b, 0.45)
			sb.border_color = Color(0.6, 0.7, 0.85, 0.2)
		button.add_theme_stylebox_override(state, sb)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.7, 0.78, 0.9, 0.5))


func _make_button(text: String, accent: Color, base_bg: Color) -> Button:
	var button := Button.new()
	button.text = text
	_style_button(button, accent, base_bg)
	MenuStyle.add_focus_lift(button)
	return button


func _build() -> void:
	_root = Control.new()
	_root.name = "PauseRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.14, 0.66)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", _panel_style(NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 28))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	vbox.add_child(_label("PAUSED", 68, WHITE, Color("1d4fae"), 14))
	_subtitle = _label("Take a snow break.", 21, ICE, NAVY_PANEL, 4)
	vbox.add_child(_subtitle)

	var spacer_top := Control.new()
	spacer_top.custom_minimum_size = Vector2(0.0, 4.0)
	vbox.add_child(spacer_top)

	_resume_button = _make_button("Resume", SUNNY, Color(0.13, 0.25, 0.48, 0.95))
	_resume_button.pressed.connect(close)
	vbox.add_child(_resume_button)

	_restart_button = _make_button("Restart", ICE, Color(0.10, 0.20, 0.40, 0.95))
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	vbox.add_child(_restart_button)

	_options_button = _make_button("Options", ICE, Color(0.10, 0.20, 0.40, 0.95))
	_options_button.pressed.connect(_open_options)
	vbox.add_child(_options_button)

	_main_button = _make_button("Main Menu", ICE, Color(0.10, 0.20, 0.40, 0.95))
	_main_button.pressed.connect(func() -> void: main_menu_requested.emit())
	vbox.add_child(_main_button)

	_quit_button = _make_button("Quit Game", Color("ff8fa3"), Color(0.22, 0.10, 0.18, 0.95))
	_quit_button.pressed.connect(func() -> void: quit_requested.emit())
	vbox.add_child(_quit_button)

	var hint := _label("D-pad / stick: select    •    A / Enter: confirm    •    B / Esc / Start: resume", 16, Color("cfe3ff"), NAVY_PANEL, 4)
	vbox.add_child(hint)


func _open_options() -> void:
	if _options_window != null and is_instance_valid(_options_window):
		return
	var packed: PackedScene = load(OPTIONS_SCENE) as PackedScene
	if packed == null:
		return
	_options_window = packed.instantiate()
	_root.add_child(_options_window)
	if _options_window.has_signal("closed"):
		_options_window.connect("closed", _on_options_closed)
	if _options_window is Control:
		UiModal.push(_options_window as Control)
	if _nav != null:
		_nav.set_enabled(false)
	var options_nav := MenuInput.new()
	options_nav.name = "OptionsNav"
	_options_window.add_child(options_nav)
	options_nav.get_ring = Callable(self, "_options_ring")
	options_nav.on_back = Callable(self, "_close_options_window")
	options_nav.set_enabled(true)


func _close_options_window() -> void:
	if _options_window != null and is_instance_valid(_options_window):
		if _options_window is Control:
			UiModal.pop(_options_window as Control)
		_options_window.call("close")


func _on_options_closed() -> void:
	_close_options()
	if visible:
		if _nav != null:
			_nav.set_enabled(true)
		_resume_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or is_options_open():
		return
	# Keyboard Escape closes the menu. Gamepad Start closes it too; the menu
	# template also maps Start to ui_cancel, so the Start button is matched
	# directly and the keyboard check stays on Escape only. Enter is left to
	# the focused button (ui_accept).
	var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if event.is_action_pressed("ui_cancel") or (from_pad and (event.is_action_pressed("start") or event.is_action_pressed("button_b"))):
		get_viewport().set_input_as_handled()
		close()
