class_name UpgradeOverlay
extends CanvasLayer
## Modal card overlay: roguelike upgrades after every cleared wave (solo and
## co-op) and the versus modifier-card pick for the round losers. Also shows
## the "round won - no card for the winner" waiting panel.
##
## One, two, three / click / D-pad + A pick a card. The overlay is a modal
## (UiModal): the game behind it cannot be clicked or navigated until a card
## is chosen (or Main closes the waiting panel when the next round starts).

signal card_chosen(id: String)
signal closed

const CARD_SIZE := Vector2(310.0, 330.0)

var _root: Control
var _panel: Control
var _title_label: Label
var _subtitle_label: Label
var _cards_row: HBoxContainer
var _hint_label: RichTextLabel
var _buttons: Array[Button] = []
var _nav: MenuInput
var _offers: Array[String] = []
var _open := false
var _picking := false


func _ready() -> void:
	layer = 37
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	UiScale.wrap_layer(self, _root)
	visible = false


func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.name = "UpgradeRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.07, 0.18, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.12, 0.28, 0.97), Color(0.62, 0.9, 1.0, 0.8), 4, 28))
	center.add_child(panel)
	_panel = panel

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	_title_label = MenuStyle.label("CHOOSE AN UPGRADE", 44, MenuStyle.SUNNY, MenuStyle.NAVY, 10, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_title_label)
	_subtitle_label = MenuStyle.label("", 20, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.custom_minimum_size = Vector2(980.0, 0.0)
	col.add_child(_subtitle_label)

	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 20)
	col.add_child(_cards_row)

	_hint_label = RichTextLabel.new()
	_hint_label.name = "UpgradeHintLabel"
	_hint_label.bbcode_enabled = true
	_hint_label.fit_content = true
	_hint_label.scroll_active = false
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_label.add_theme_font_size_override("normal_font_size", 18)
	_hint_label.add_theme_color_override("default_color", MenuStyle.SOFT)
	col.add_child(_hint_label)
	_refresh_hint()
	var icons := get_tree().root.get_node_or_null("InputIcons") if is_inside_tree() else null
	if icons != null and icons.has_signal("icons_changed") and not icons.icons_changed.is_connected(_refresh_hint):
		icons.icons_changed.connect(_refresh_hint)

	_nav = MenuInput.new()
	_nav.name = "CardNav"
	add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.set_enabled(false)


func _refresh_hint() -> void:
	if _hint_label == null:
		return
	_hint_label.text = "[center]" + InputIconText.process("[input_dpad_left][input_dpad_right] Choose    [input_button_a] Pick a card", 20) + "[/center]"


func _nav_ring() -> Array:
	var out: Array = []
	for b: Button in _buttons:
		if is_instance_valid(b) and b.visible:
			out.append(b)
	return out


func _panel_style(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.03, 0.1, 0.45)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


func _clear_cards() -> void:
	for child: Node in _cards_row.get_children():
		child.queue_free()
	_buttons.clear()


func _make_card(id: String, index: int) -> Button:
	var b := Button.new()
	b.name = "Card_%s" % id
	b.custom_minimum_size = CARD_SIZE
	b.focus_mode = Control.FOCUS_ALL
	b.text = "%d\n\n%s\n\n%s" % [index + 1, Upgrades.card_name(id), Upgrades.card_desc(id)]
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 22)
	var accent := Upgrades.card_color(id)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(18)
		sb.content_margin_left = 20.0
		sb.content_margin_right = 20.0
		sb.content_margin_top = 18.0
		sb.content_margin_bottom = 18.0
		sb.bg_color = Color(0.10, 0.19, 0.38, 0.96)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
		sb.set_border_width_all(3)
		if state == "hover":
			sb.bg_color = Color(0.14, 0.25, 0.48, 0.98)
			sb.border_color = accent
		elif state == "pressed":
			sb.bg_color = Color(0.08, 0.15, 0.30, 0.98)
			sb.border_color = accent
		elif state == "focus":
			sb.bg_color = Color(0.15, 0.27, 0.52, 1.0)
			sb.border_color = MenuStyle.SUNNY
			sb.set_border_width_all(5)
		b.add_theme_stylebox_override(state, sb)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(color_name, MenuStyle.WHITE)
	b.pressed.connect(_on_card_pressed.bind(id))
	return b


## Show a pick-1-of-N card choice. `offers` are Upgrades card ids.
func start_pick(title_text: String, subtitle_text: String, offers: Array[String]) -> void:
	_build()
	_clear_cards()
	_offers = offers.duplicate()
	_picking = true
	_open = true
	_title_label.text = title_text
	_subtitle_label.text = subtitle_text
	for i in _offers.size():
		var b := _make_card(_offers[i], i)
		_cards_row.add_child(b)
		_buttons.append(b)
	if _hint_label != null:
		_hint_label.visible = true
	visible = true
	UiModal.push(_root)
	if _nav != null:
		_nav.set_enabled(true)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


## Show an informational panel with no cards (versus round winner waiting for
## the losers to pick their modifier cards).
func start_waiting(title_text: String, subtitle_text: String) -> void:
	_build()
	_clear_cards()
	_offers.clear()
	_picking = false
	_open = true
	_title_label.text = title_text
	_subtitle_label.text = subtitle_text
	if _hint_label != null:
		_hint_label.visible = false
	visible = true
	UiModal.push(_root)
	if _nav != null:
		_nav.set_enabled(false)


## Close the overlay (waiting panel or after a choice) and pop the modal.
func close() -> void:
	if not _open:
		return
	_open = false
	_picking = false
	visible = false
	UiModal.pop(_root)
	if _nav != null:
		_nav.set_enabled(false)
	closed.emit()


func is_open() -> bool:
	return _open


func is_picking() -> bool:
	return _open and _picking


func offers() -> Array[String]:
	return _offers.duplicate()


func card_buttons() -> Array[Button]:
	return _buttons.duplicate()


## Pick a card by id (tests and scripts). Does nothing when it is not offered.
func choose_card(id: String) -> bool:
	if not _picking or not _offers.has(id):
		return false
	_finish_pick(id)
	return true


func choose_index(index: int) -> bool:
	if not _picking or index < 0 or index >= _offers.size():
		return false
	_finish_pick(_offers[index])
	return true


func _on_card_pressed(id: String) -> void:
	if _picking:
		_finish_pick(id)


func _finish_pick(id: String) -> void:
	_picking = false
	_open = false
	visible = false
	UiModal.pop(_root)
	if _nav != null:
		_nav.set_enabled(false)
	card_chosen.emit(id)
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not UiModal.is_top(_root) or not _open or not _picking:
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		# A card must be picked: keep the focus on the cards.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed:
			var idx := -1
			match key.keycode:
				KEY_1, KEY_KP_1:
					idx = 0
				KEY_2, KEY_KP_2:
					idx = 1
				KEY_3, KEY_KP_3:
					idx = 2
			if idx >= 0 and idx < _offers.size():
				get_viewport().set_input_as_handled()
				_finish_pick(_offers[idx])


func _exit_tree() -> void:
	if _root != null:
		UiModal.pop(_root)
