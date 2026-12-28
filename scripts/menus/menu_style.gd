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
