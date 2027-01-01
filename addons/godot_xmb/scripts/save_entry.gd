extends PanelContainer

## One PSP-style XMB save slot row: screenshot icon, game title (or Empty) and
## the save type / playtime / timestamp line. Built in code so the addon needs
## no external theme.

const FONT_PATH := "res://addons/godot_xmb/assets/fonts/SCE-PS3 Rodin LATIN Regular/SCE-PS3 Rodin LATIN Regular.ttf"
const PLACEHOLDER_ICON_PATH := "res://addons/godot_xmb/assets/placeholder_icon.png"

const COLOR_WHITE := Color(0.96, 0.98, 1.0, 0.98)
const COLOR_ICE := Color(0.74, 0.87, 1.0, 0.92)
const COLOR_SOFT := Color(0.60, 0.72, 0.90, 0.80)
const COLOR_CYAN := Color(0.55, 0.86, 1.0, 0.95)

var icon: TextureRect = null
var title: Label = null
var time: Label = null
var data: Dictionary = {}
var save_id := ""
var is_empty := false
var is_disabled := false

var _font: Font = null
var _placeholder: Texture2D = null
var _arrow: Label = null
var _selected := false
var _built := false


func _ready() -> void:
	_build()


func setup(p_data: Dictionary, empty := false, disabled := false):
	_build()
	if not is_node_ready():
		await ready

	data = p_data.duplicate(true)
	is_empty = empty
	is_disabled = disabled
	save_id = str(data.get("id", ""))

	if is_disabled:
		title.text = str(data.get("title", "Unavailable"))
		time.text = ""
		icon.texture = _placeholder
		icon.modulate = Color(1, 1, 1, 0.5)
	else:
		icon.modulate = Color(1, 1, 1, 1)
		if is_empty:
			title.text = "Empty"
			time.text = "Free slot"
			icon.texture = _placeholder
			icon.modulate = Color(1, 1, 1, 0.45)
		else:
			var game_title = str(data.get("game_title", str(ProjectSettings.get_setting("application/config/name", "Untitled Game"))))
			var save_type = "Autosave" if str(data.get("save_type", "manual")) == "autosave" else "Manual Save"
			title.text = game_title
			var timestamp = str(data.get("timestamp", ""))
			var playtime = str(data.get("playtime_text", XMBSave.format_playtime(float(data.get("playtime_seconds", 0.0)))))
			if timestamp != "":
				time.text = "%s  •  %s  •  %s" % [save_type, playtime, timestamp]
			else:
				time.text = "%s  •  %s" % [save_type, playtime]

			var icon_path = "user://saves/%s/icon.png" % save_id
			if FileAccess.file_exists(icon_path):
				var image := Image.load_from_file(icon_path)
				if image != null and not image.is_empty():
					icon.texture = ImageTexture.create_from_image(image)
				else:
					icon.texture = _placeholder
			else:
				icon.texture = _placeholder

	_apply_style(false)


## Highlight look for the currently selected row (XMB shelf pop).
func set_selected_look(selected: bool) -> void:
	_selected = selected
	_apply_style(selected)


func is_selected_look() -> bool:
	return _selected


func _build() -> void:
	if _built:
		return
	_built = true
	_font = load(FONT_PATH) as Font
	if _font == null:
		_font = ThemeDB.fallback_font
	_placeholder = load(PLACEHOLDER_ICON_PATH) as Texture2D
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(566.0, 82.0)
	size = Vector2(566.0, 82.0)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	icon = TextureRect.new()
	icon.name = "Icon"
	icon.unique_name_in_owner = true
	icon.custom_minimum_size = Vector2(128.0, 72.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon)

	var col := VBoxContainer.new()
	col.name = "VBoxContainer"
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(col)

	title = Label.new()
	title.name = "titleLabel"
	title.unique_name_in_owner = true
	title.add_theme_font_override("font", _font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.08, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)

	time = Label.new()
	time.name = "timeLabel"
	time.unique_name_in_owner = true
	time.add_theme_font_override("font", _font)
	time.add_theme_font_size_override("font_size", 13)
	time.add_theme_color_override("font_color", COLOR_SOFT)
	time.clip_text = true
	time.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(time)

	_arrow = Label.new()
	_arrow.name = "Arrow"
	_arrow.text = "›"
	_arrow.add_theme_font_override("font", _font)
	_arrow.add_theme_font_size_override("font_size", 30)
	_arrow.add_theme_color_override("font_color", COLOR_CYAN)
	_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.visible = false
	hbox.add_child(_arrow)

	_apply_style(false)


func _apply_style(selected: bool) -> void:
	if title == null or time == null:
		return
	title.add_theme_color_override("font_color", COLOR_WHITE if selected else COLOR_ICE)
	if time != null:
		time.add_theme_color_override("font_color", COLOR_SOFT if not selected else Color(0.82, 0.92, 1.0, 0.92))
	if _arrow != null:
		_arrow.visible = selected

	var sb := StyleBoxFlat.new()
	if selected:
		sb.bg_color = Color(0.15, 0.32, 0.67, 0.72)
		sb.border_color = Color(0.78, 0.94, 1.0, 0.92)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(12)
		sb.shadow_color = Color(0.30, 0.62, 1.0, 0.28)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0.0, 2.0)
	else:
		sb.bg_color = Color(0.05, 0.10, 0.21, 0.52)
		sb.border_color = Color(0.62, 0.80, 1.0, 0.20)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
	add_theme_stylebox_override("panel", sb)
