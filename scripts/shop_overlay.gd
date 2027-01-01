class_name ShopOverlay
extends CanvasLayer
## Mall upgrade-card shop overlay. The shop keeper in the mall's upgrade shop
## opens this panel with three cards priced in the money rivals drop. Cards are
## bought once each and the player can pay to reroll the whole stock when they
## do not like the current offers. The overlay is compact-scaled like every
## other menu; Main owns the money, the offers and the reroll price.

signal buy_requested(index: int)
signal reroll_requested
signal closed

const PANEL_W := 660.0
var _root: Control
var _panel: PanelContainer
var _money_label: Label
var _cards_box: VBoxContainer
var _buy_buttons: Array[Button] = []
var _offer_labels: Array[Label] = []
var _reroll_button: Button
var _hint_label: RichTextLabel
var _close_button: Button
var _nav: MenuInput
var _offers: Array[String] = []
var _prices: Array[int] = []
var _sold: Array[bool] = []
var _money := 0
var _reroll_cost := 0
var _open := false


func _ready() -> void:
	layer = 36
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func _build() -> void:
	_root = Control.new()
	_root.name = "ShopRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.07, 0.18, 0.76)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = PanelContainer.new()
	_panel.name = "ShopPanel"
	_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.13, 0.28, 0.98), Color(1.0, 0.82, 0.4, 0.85), 3, 24))
	center.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var title := _label("MALL UPGRADE SHOP", 26, Color("ffd166"), Color("0b1730"), 6)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_money_label = _label("MONEY $0", 20, Color("8dffb8"), Color("0b1730"), 5, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_money_label)
	col.add_child(_label("Trade the money rivals drop for upgrade cards.", 14, Color("cfe3ff"), Color("0b1730"), 4))

	_cards_box = VBoxContainer.new()
	_cards_box.name = "CardsBox"
	_cards_box.add_theme_constant_override("separation", 7)
	col.add_child(_cards_box)

	# Reroll row: pay the reroll price for three fresh offers (Main rolls them
	# with the run RNG and calls refresh_shop()).
	var reroll_panel := PanelContainer.new()
	reroll_panel.name = "RerollRow"
	reroll_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.17, 0.35, 0.95), Color(1.0, 0.82, 0.4, 0.35), 2, 12))
	col.add_child(reroll_panel)
	var reroll_margin := MarginContainer.new()
	for side2: String in ["left", "right", "top", "bottom"]:
		reroll_margin.add_theme_constant_override("margin_" + side2, 10)
	reroll_panel.add_child(reroll_margin)
	var reroll_row := HBoxContainer.new()
	reroll_row.add_theme_constant_override("separation", 10)
	reroll_margin.add_child(reroll_row)
	var reroll_note := _label("Not happy with these cards? Reroll the stock for three new offers.", 13, Color("cfe3ff"), Color("0b1730"), 3)
	reroll_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reroll_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reroll_row.add_child(reroll_note)
	_reroll_button = Button.new()
	_reroll_button.name = "RerollButton"
	_reroll_button.text = "REROLL  $0"
	_reroll_button.tooltip_text = "Pay to replace the three cards with three new offers."
	_reroll_button.custom_minimum_size = Vector2(150.0, 40.0)
	_reroll_button.focus_mode = Control.FOCUS_ALL
	_reroll_button.add_theme_font_size_override("font_size", 15)
	_reroll_button.pressed.connect(_on_reroll_pressed)
	reroll_row.add_child(_reroll_button)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "LEAVE SHOP"
	_close_button.custom_minimum_size = Vector2(170.0, 38.0)
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.pressed.connect(close)
	col.add_child(_close_button)

	_hint_label = RichTextLabel.new()
	_hint_label.name = "ShopHintLabel"
	_hint_label.bbcode_enabled = true
	_hint_label.fit_content = true
	_hint_label.scroll_active = false
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_label.add_theme_font_size_override("normal_font_size", 16)
	_hint_label.add_theme_color_override("default_color", Color("cfe3ff"))
	col.add_child(_hint_label)
	_refresh_hint()
	if is_inside_tree():
		var icons := get_tree().root.get_node_or_null("InputIcons")
		if icons != null and icons.has_signal("icons_changed") and not icons.icons_changed.is_connected(_refresh_hint):
			icons.icons_changed.connect(_refresh_hint)

	_nav = MenuInput.new()
	_nav.name = "ShopNav"
	_root.add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.on_back = Callable(self, "close")
	_nav.set_enabled(false)
	UiScale.wrap_layer(self, _root)
	_update_reroll_button()


func _refresh_hint() -> void:
	if _hint_label == null:
		return
	_hint_label.text = InputIconText.process("[input_dpad_up][input_dpad_down] Choose    [input_button_a] Select    [input_button_b] Leave", 16)


func _label(text: String, font_size: int, color: Color, outline: Color, outline_size: int, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_style(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.03, 0.1, 0.42)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


## Open the shop. `reroll_cost` is the price of one reroll (0 = free).
func open_shop(offers: Array[String], prices: Array[int], money: int, sold: Array[bool] = [], reroll_cost: int = 0) -> void:
	_offers = offers.duplicate()
	_prices.clear()
	for i in _offers.size():
		_prices.append(prices[i] if i < prices.size() else 25)
	_sold.clear()
	for i in _offers.size():
		_sold.append(bool(sold[i]) if i < sold.size() else false)
	_money = money
	_reroll_cost = maxi(0, reroll_cost)
	_rebuild_rows()
	_open = true
	visible = true
	UiModal.push(_root)
	if _nav != null:
		_nav.set_enabled(true)
	focus_default()


## Update money and sold flags without changing the offers (shop purchase).
func refresh(money: int, sold: Array[bool]) -> void:
	_money = money
	for i in _sold.size():
		if i < sold.size():
			_sold[i] = bool(sold[i])
	_after_refresh()


## Replace the whole stock (after a reroll) and refresh money / reroll price.
## A negative `reroll_cost` keeps the current price.
func refresh_shop(offers: Array[String], prices: Array[int], money: int, sold: Array[bool] = [], reroll_cost: int = -1) -> void:
	_offers = offers.duplicate()
	_prices.clear()
	for i in _offers.size():
		_prices.append(prices[i] if i < prices.size() else 25)
	_sold.clear()
	for i in _offers.size():
		_sold.append(bool(sold[i]) if i < sold.size() else false)
	_money = money
	if reroll_cost >= 0:
		_reroll_cost = reroll_cost
	_after_refresh()


func _after_refresh() -> void:
	_rebuild_rows()
	if not _open or _nav == null or not is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not _nav_ring().has(focused):
		focus_default.call_deferred()


func is_open() -> bool:
	return _open


func offers() -> Array[String]:
	return _offers.duplicate()


func prices() -> Array[int]:
	return _prices.duplicate()


func is_sold(index: int) -> bool:
	return index >= 0 and index < _sold.size() and _sold[index]


func money() -> int:
	return _money


func reroll_cost() -> int:
	return _reroll_cost


func buy_button(index: int) -> Button:
	return _buy_buttons[index] if index >= 0 and index < _buy_buttons.size() else null


func reroll_button() -> Button:
	return _reroll_button


func _update_reroll_button() -> void:
	if _reroll_button == null:
		return
	if _reroll_cost <= 0:
		_reroll_button.text = "REROLL  FREE"
	else:
		_reroll_button.text = "REROLL  $%d" % _reroll_cost
	_reroll_button.disabled = _reroll_cost > _money


func _rebuild_rows() -> void:
	_money_label.text = "MONEY $%d" % _money
	for child: Node in _cards_box.get_children():
		child.queue_free()
	_buy_buttons.clear()
	_offer_labels.clear()
	for i in _offers.size():
		var id := _offers[i]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.17, 0.35, 0.95), Color(0.55, 0.75, 1.0, 0.35), 2, 12))
		_cards_box.add_child(row)
		var row_margin := MarginContainer.new()
		for side2: String in ["left", "right", "top", "bottom"]:
			row_margin.add_theme_constant_override("margin_" + side2, 10)
		row.add_child(row_margin)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_margin.add_child(hbox)
		var text_col := VBoxContainer.new()
		text_col.add_theme_constant_override("separation", 0)
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(text_col)
		var name_label := _label(Upgrades.card_name(id), 18, Upgrades.card_color(id), Color("0b1730"), 5)
		text_col.add_child(name_label)
		var desc_label := _label(Upgrades.card_desc(id), 12, Color("cfe3ff"), Color("0b1730"), 3)
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.custom_minimum_size = Vector2(390.0, 0.0)
		text_col.add_child(desc_label)
		_offer_labels.append(desc_label)
		var price := _prices[i]
		var btn := Button.new()
		btn.name = "BuyButton%d" % i
		btn.custom_minimum_size = Vector2(120.0, 40.0)
		btn.focus_mode = Control.FOCUS_ALL
		btn.add_theme_font_size_override("font_size", 15)
		var sold := _sold[i]
		if sold:
			btn.text = "SOLD"
			btn.disabled = true
		else:
			btn.text = "BUY $%d" % price
			btn.disabled = price > _money
		btn.pressed.connect(func() -> void:
			buy_requested.emit(i)
		)
		hbox.add_child(btn)
		_buy_buttons.append(btn)
	_update_reroll_button()


func _on_reroll_pressed() -> void:
	if not _open:
		return
	if _reroll_cost > _money:
		return
	reroll_requested.emit()


func _nav_ring() -> Array:
	var out: Array = []
	for button: Button in _buy_buttons:
		if is_instance_valid(button) and not button.disabled:
			out.append(button)
	if _reroll_button != null and is_instance_valid(_reroll_button) and not _reroll_button.disabled:
		out.append(_reroll_button)
	out.append(_close_button)
	return out


func focus_default() -> void:
	for button: Button in _buy_buttons:
		if is_instance_valid(button) and not button.disabled:
			button.grab_focus()
			return
	if _reroll_button != null and is_instance_valid(_reroll_button) and not _reroll_button.disabled:
		_reroll_button.grab_focus()
		return
	if _close_button != null and is_instance_valid(_close_button):
		_close_button.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	UiModal.pop(_root)
	if _nav != null:
		_nav.set_enabled(false)
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		close()
