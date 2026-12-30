class_name DialogueIconLabel
extends DialogueLabel
## DialogueLabel that turns [input_<action>] tokens into the icon for the
## player's current device (the GunSword DialogueIconLabel pattern).

var _icons_connected := false


func _update_text() -> void:
	_ensure_icons_listener()
	if Engine.is_editor_hint():
		super._update_text()
		return
	if is_instance_valid(dialogue_line):
		var font_size := get_theme_font_size("normal_font_size")
		if font_size <= 0:
			font_size = 16
		text = InputIconText.process(str(dialogue_line.text), int(round(float(font_size) * 1.5)))
	else:
		text = ""


func _ensure_icons_listener() -> void:
	if _icons_connected or not is_inside_tree():
		return
	var icons := get_tree().root.get_node_or_null("InputIcons")
	if icons != null and icons.has_signal("icons_changed"):
		_icons_connected = true
		icons.icons_changed.connect(_on_icons_changed)


func _on_icons_changed() -> void:
	_update_text()
