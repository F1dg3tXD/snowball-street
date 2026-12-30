extends MarginContainer
## Options tab: controller face-button layout (Xbox vs Nintendo A/B).
## Auto-detect swaps A/B for connected Nintendo-named pads; the player can
## also force one layout. The choice is applied live to InputMap through
## ControllerLayout, so menus and gameplay react at once.

const LAYOUTS: Array[Array] = [
	["auto", "Auto-detect"],
	["xbox", "Xbox style"],
	["nintendo", "Nintendo style"],
]

var _buttons: Dictionary = {}
var _note: Label
var _detected: Label
var _built := false


func _ready() -> void:
	_build()
	_refresh()
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_refresh()
		var first := _buttons.get(ControllerLayout.get_layout()) as Button
		if first != null:
			first.grab_focus.call_deferred()


func _build() -> void:
	if _built:
		return
	_built = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.custom_minimum_size = Vector2(760.0, 0.0)
	center.add_child(col)

	var title := Label.new()
	title.text = "Controller Face Buttons"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	col.add_child(title)

	var desc := Label.new()
	desc.text = "Xbox pads put A on the bottom button and B on the right. Nintendo Switch pads (Switch Pro, Joy-Con) have B on the bottom and A on the right. Pick a layout, or leave Auto-detect on to swap A and B by itself when a Nintendo pad is connected. The choice is saved and also applies to the menus."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 18)
	# Fixed wrap width: a wrapped label in a CenterContainer otherwise reports
	# its height for width 0 during min-size calculation (thousands of px).
	desc.custom_minimum_size = Vector2(760.0, 0.0)
	col.add_child(desc)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var group := ButtonGroup.new()
	for entry: Array in LAYOUTS:
		var value := str(entry[0])
		var button := Button.new()
		button.name = "Layout_" + value
		button.text = str(entry[1])
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = Vector2(220.0, 52.0)
		button.add_theme_font_size_override("font_size", 21)
		button.pressed.connect(_on_layout_pressed.bind(value))
		row.add_child(button)
		_buttons[value] = button

	_note = Label.new()
	_note.name = "LayoutNote"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", 18)
	_note.custom_minimum_size = Vector2(760.0, 0.0)
	col.add_child(_note)

	_detected = Label.new()
	_detected.name = "DetectedPads"
	_detected.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detected.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detected.add_theme_font_size_override("font_size", 16)
	_detected.custom_minimum_size = Vector2(760.0, 0.0)
	col.add_child(_detected)

	var hint := Label.new()
	hint.text = "D-pad / stick: select    •    A / Enter: choose    •    Select: change tab"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	col.add_child(hint)


func _on_layout_pressed(value: String) -> void:
	ControllerLayout.set_layout(value)
	_refresh()


func _refresh() -> void:
	if not _built:
		return
	var current := ControllerLayout.get_layout()
	for value_variant: Variant in _buttons.keys():
		var value := str(value_variant)
		var button := _buttons[value] as Button
		if button != null:
			button.button_pressed = value == current
	var pads := ControllerLayout.connected_pad_names()
	if pads.is_empty():
		_detected.text = "Connected controllers: none detected (the layout still works as soon as one is plugged in)."
	else:
		_detected.text = "Connected controllers: " + ", ".join(PackedStringArray(pads))
	var swapped := ControllerLayout.is_swapped()
	if swapped:
		_note.text = "Active now: A and B are swapped for Nintendo style (bottom button = A, right button = B)."
	else:
		_note.text = "Active now: Xbox style (bottom button = A, right button = B)."
