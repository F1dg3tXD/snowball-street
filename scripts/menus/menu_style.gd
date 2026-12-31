class_name MenuStyle
extends RefCounted
## Shared code-built UI style for Snowball Street menus (main menu, map picker,
## multiplayer lobby). Matches the in-game HUD and pause menu palette.

const NAVY := Color("0b1730")
const NAVY_PANEL := Color(0.06, 0.12, 0.27, 0.95)
const CARD_BG := Color(0.09, 0.17, 0.36, 0.94)
const ICE := Color("9fd8ff")
const SUNNY := Color("ffd166")
const WHITE := Color("f8fbff")
const SOFT := Color("cfe3ff")
const ROSE := Color("ff8fa3")


# -- Motion helpers ------------------------------------------------------------
# Short, ease-out, interruptible motion for menu controls (200-350 ms). Every
# helper kills the previous tween it started under the same key, so fast
# repeated input never queues or glitches. Tweens keep running while the scene
# tree is paused (pause menu, modals).

## Cancel a named tween started by one of the helpers below.
static func cancel_tween(node: CanvasItem, key: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var meta := "_menu_tw_" + key
	if node.has_meta(meta):
		var old: Variant = node.get_meta(meta)
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		node.remove_meta(meta)


## Kill the old tween for `key` and return a fresh ease-out tween.
static func fresh_tween(node: CanvasItem, key: String) -> Tween:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	cancel_tween(node, key)
	var tw := node.create_tween()
	if tw == null:
		return null
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_CUBIC)
	node.set_meta("_menu_tw_" + key, tw)
	return tw


## Fade and slightly scale a column of controls in, one after another (30 ms
## stagger, ease-out, no bounce). Controls stay visible and keep their layout;
## only opacity and scale animate.
static func stagger_in(controls: Array, base_delay: float = 0.0, stagger: float = 0.03, duration: float = 0.26, from_scale: float = 0.97) -> void:
	var index := 0
	for item: Variant in controls:
		var control := item as Control
		if control == null or not is_instance_valid(control):
			continue
		var delay := base_delay + float(index) * stagger
		index += 1
		var tw := fresh_tween(control, "entrance")
		if tw == null:
			continue
		control.modulate.a = 0.0
		if from_scale < 0.999:
			control.scale = Vector2(from_scale, from_scale)
		tw.tween_callback(func() -> void:
			if is_instance_valid(control):
				control.pivot_offset = control.size * 0.5
		)
		if delay > 0.0:
			tw.tween_interval(delay)
		tw.tween_property(control, "modulate:a", 1.0, duration)
		if from_scale < 0.999:
			tw.parallel().tween_property(control, "scale", Vector2.ONE, duration)


## Fade and pop a panel in (small scale from 0.97 to 1.0). Use on inner
## panels, not on controls that carry the UI scale.
static func pop_in(control: Control, duration: float = 0.22, from_scale: float = 0.97, animate_scale: bool = true) -> void:
	if control == null or not is_instance_valid(control):
		return
	var tw := fresh_tween(control, "pop")
	if tw == null:
		return
	control.modulate.a = 0.0
	if animate_scale:
		control.scale = Vector2(from_scale, from_scale)
		tw.tween_callback(func() -> void:
			if is_instance_valid(control):
				control.pivot_offset = control.size * 0.5
		)
		tw.tween_property(control, "modulate:a", 1.0, duration)
		tw.parallel().tween_property(control, "scale", Vector2.ONE, duration)
	else:
		tw.tween_property(control, "modulate:a", 1.0, duration)


## Subtle lift on hover/focus (scale 1.03, 200 ms ease-out) that settles back
## on exit. Safe to call more than once on the same button.
static func add_focus_lift(button: Button, amount: float = 0.03, duration: float = 0.2) -> void:
	if button == null or not is_instance_valid(button) or button.has_meta("_menu_lift"):
		return
	button.set_meta("_menu_lift", true)
	var settle := func() -> void:
		if not is_instance_valid(button):
			return
		button.pivot_offset = button.size * 0.5
		var lifted := button.has_focus() or button.is_hovered()
		var tw := fresh_tween(button, "lift")
		if tw == null:
			return
		var target := Vector2.ONE * (1.0 + amount) if lifted else Vector2.ONE
		tw.tween_property(button, "scale", target, duration)
	button.resized.connect(func() -> void:
		if is_instance_valid(button):
			button.pivot_offset = button.size * 0.5
	)
	button.focus_entered.connect(settle)
	button.focus_exited.connect(settle)
	button.mouse_entered.connect(settle)
	button.mouse_exited.connect(settle)


static func label(text: String, font_size: int, color: Color, outline_color: Color = NAVY, outline: int = 5, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline_color)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel_style(bg: Color, border: Color, border_w: int, radius: int, shadow: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if shadow > 0:
		sb.shadow_color = Color(0.0, 0.03, 0.1, 0.42)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


static func panel(bg: Color, border: Color, border_w: int = 4, radius: int = 24, shadow: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg, border, border_w, radius, shadow))
	return p


static func margin(child: Control, px: int, py: int = -1) -> MarginContainer:
	var v := py if py >= 0 else px
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", px)
	m.add_theme_constant_override("margin_right", px)
	m.add_theme_constant_override("margin_top", v)
	m.add_theme_constant_override("margin_bottom", v)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if child != null:
		m.add_child(child)
	return m


static func style_button(button: Button, accent: Color, base_bg: Color, font_size: int = 24) -> void:
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 20.0
		sb.content_margin_right = 20.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		sb.bg_color = base_bg
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.4)
		sb.set_border_width_all(2)
		if state == "hover":
			sb.bg_color = base_bg.lightened(0.12)
			sb.border_color = accent
		elif state == "pressed":
			sb.bg_color = base_bg.darkened(0.16)
			sb.border_color = accent
		elif state == "focus":
			sb.bg_color = base_bg.lightened(0.14)
			sb.border_color = SUNNY
			sb.set_border_width_all(4)
		elif state == "disabled":
			sb.bg_color = Color(base_bg.r, base_bg.g, base_bg.b, 0.45)
			sb.border_color = Color(0.6, 0.7, 0.85, 0.2)
		button.add_theme_stylebox_override(state, sb)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.72, 0.8, 0.92, 0.55))


static func button(text: String, accent: Color, base_bg: Color, min_size: Vector2 = Vector2(340.0, 54.0), font_size: int = 24) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	style_button(b, accent, base_bg, font_size)
	return b


static func style_line_edit(edit: LineEdit, min_width: float = 0.0) -> void:
	edit.custom_minimum_size = Vector2(min_width, 48.0)
	edit.add_theme_font_size_override("font_size", 22)
	edit.add_theme_color_override("font_color", WHITE)
	edit.add_theme_color_override("font_placeholder_color", Color(0.7, 0.8, 0.93, 0.55))
	edit.add_theme_color_override("font_selected_color", NAVY)
	edit.add_theme_color_override("font_uneditable_color", Color(0.8, 0.86, 0.95, 0.7))
	edit.add_theme_color_override("caret_color", SUNNY)
	edit.add_theme_color_override("selection_color", Color(0.62, 0.85, 1.0, 0.4))
	for state: String in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		sb.bg_color = Color(0.04, 0.08, 0.19, 0.95)
		sb.border_color = Color(0.62, 0.85, 1.0, 0.35)
		sb.set_border_width_all(2)
		if state == "focus":
			sb.border_color = SUNNY
			sb.set_border_width_all(3)
		elif state == "read_only":
			sb.bg_color = Color(0.04, 0.08, 0.19, 0.6)
		edit.add_theme_stylebox_override(state, sb)
