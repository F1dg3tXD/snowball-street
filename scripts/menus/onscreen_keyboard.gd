class_name OnscreenKeyboard
extends Control
## Controller-friendly on-screen keyboard for the multiplayer name and session
## ID fields. Works with the D-pad / stick / A / B through MenuInput, and with
## the mouse. It writes straight into the LineEdit it was opened for.

signal closed
signal submitted(text: String)

const KEY_W := 96.0
const KEY_H := 44.0
const COLS := 8

var _edit: LineEdit
var _mode := "name"
var _max_len := 16
var _title := ""
var _text := ""
var _buttons: Array[Button] = []
var _grid: GridContainer
var _preview: Label
var _title_label: Label
var _nav: MenuInput
var _built := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false
	_nav = MenuInput.new()
	_nav.name = "KeyboardNav"
	add_child(_nav)
	_nav.get_ring = func() -> Array: return _buttons
	_nav.custom_move = Callable(self, "_move_grid")
	_nav.on_back = Callable(self, "close_keyboard")
	_nav.enabled = false
	UiScale.scale_screen_root(self)


## Open the keyboard for `edit`. mode "session" allows A-Z and 1-9 only and
## upper-cases the text; mode "seed" allows digits 0-9 only; mode "name"
## allows letters, digits, space, _ - . '
func open_for(edit: LineEdit, title: String, mode: String = "name", max_len: int = 16) -> void:
	_edit = edit
	_title = title
	_mode = mode if mode == "session" or mode == "seed" else "name"
	_max_len = clampi(max_len, 1, 32)
	_text = _sanitize(str(edit.text) if edit != null else "")
	_title_label.text = title
	_rebuild_keys()
	_refresh_preview()
	visible = true
	move_to_front()
	UiModal.push(self)
	if _nav != null:
		_nav.set_enabled(true)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func is_open() -> bool:
	return visible


## D-pad / stick move like a grid: left/right stay in the key row, up/down
## jump one full row (8 columns). MenuInput calls this instead of the linear
## ring step.
func _move_grid(step: int, horizontal: bool) -> void:
	if _buttons.is_empty():
		return
	var count := _buttons.size()
	var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var idx := _buttons.find(focus_owner as Button)
	if idx < 0:
		_buttons[0].grab_focus()
		return
	var target := idx
	if horizontal:
		var row_start := (idx / COLS) * COLS
		var row_end := mini(count, row_start + COLS) - 1
		target = clampi(idx + step, row_start, row_end)
	else:
		target = idx + step * COLS
		if target < 0 or target >= count:
			return
	if target != idx:
		_buttons[target].grab_focus()


func close_keyboard() -> void:
	if not visible:
		return
	visible = false
	UiModal.pop(self)
	if _nav != null:
		_nav.set_enabled(false)
	if _edit != null and is_instance_valid(_edit):
		_edit.text = _text
		_edit.caret_column = _text.length()
		_edit.emit_signal("text_changed", _text)
	closed.emit()
	queue_free()


func current_text() -> String:
	return _text


func _exit_tree() -> void:
	UiModal.pop(self)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_keyboard()


func _build() -> void:
	if _built:
		return
	_built = true
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.05, 0.14, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 26)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(MenuStyle.margin(vbox, 26, 18))

	_title_label = MenuStyle.label("TYPE", 28, MenuStyle.SUNNY, MenuStyle.NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_title_label)

	var preview_panel := MenuStyle.panel(Color(0.04, 0.08, 0.19, 0.95), Color(0.62, 0.85, 1.0, 0.45), 2, 12, 0)
	vbox.add_child(preview_panel)
	_preview = MenuStyle.label("", 26, MenuStyle.WHITE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_LEFT)
	_preview.custom_minimum_size = Vector2(0.0, 40.0)
	_preview.clip_text = true
	preview_panel.add_child(MenuStyle.margin(_preview, 16, 6))

	_grid = GridContainer.new()
	_grid.name = "Keys"
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_grid)

	vbox.add_child(MenuStyle.label("D-pad / stick: move    •    A / Enter: pick    •    B / Esc: close", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))


func _key_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	if _mode == "seed":
		for i in range(0, 10):
			var seed_digit := str(i)
			specs.append({"label": seed_digit, "action": "char", "value": seed_digit})
		specs.append({"label": "DEL", "action": "del", "value": ""})
		specs.append({"label": "CLEAR", "action": "clear", "value": ""})
		specs.append({"label": "DONE", "action": "done", "value": ""})
		return specs
	for i in 26:
		var letter := char(65 + i)
		specs.append({"label": letter, "action": "char", "value": letter})
	if _mode == "session":
		for i in range(1, 10):
			var digit := str(i)
			specs.append({"label": digit, "action": "char", "value": digit})
	else:
		for i in range(0, 10):
			var digit := str(i)
			specs.append({"label": digit, "action": "char", "value": digit})
		for extra: String in ["SPACE", "_", "-", "."]:
			specs.append({"label": extra, "action": "char", "value": " " if extra == "SPACE" else extra})
	specs.append({"label": "DEL", "action": "del", "value": ""})
	specs.append({"label": "CLEAR", "action": "clear", "value": ""})
	specs.append({"label": "DONE", "action": "done", "value": ""})
	return specs


func _rebuild_keys() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	for spec: Dictionary in _key_specs():
		var action := str(spec.get("action", "char"))
		var accent := MenuStyle.ICE
		var bg := Color(0.10, 0.20, 0.40, 0.95)
		if action == "done":
			accent = MenuStyle.SUNNY
			bg = Color(0.15, 0.36, 0.74, 0.96)
		elif action == "del" or action == "clear":
			accent = MenuStyle.ROSE
			bg = Color(0.22, 0.11, 0.20, 0.95)
		var key := Button.new()
		key.text = str(spec.get("label", ""))
		key.custom_minimum_size = Vector2(KEY_W, KEY_H)
		key.focus_mode = Control.FOCUS_ALL
		MenuStyle.style_button(key, accent, bg, 17 if action != "char" else 22)
		key.name = "Key_" + key.text
		key.pressed.connect(_on_key_pressed.bind(spec))
		_grid.add_child(key)
		_buttons.append(key)


func _on_key_pressed(spec: Dictionary) -> void:
	match str(spec.get("action", "char")):
		"char":
			_append(str(spec.get("value", "")))
		"del":
			_backspace()
		"clear":
			_set_text("")
		"done":
			_submit()


func _sanitize(raw: String) -> String:
	var out := ""
	# Session IDs use upper-case letters and digits only, so typed lower-case
	# letters are accepted and turned into their upper-case form.
	var source := raw.to_upper() if _mode == "session" else raw
	for i in source.length():
		var c := source[i]
		if _allowed(c):
			out += c
		if out.length() >= _max_len:
			break
	return out


func _allowed(c: String) -> bool:
	if _mode == "seed":
		return c >= "0" and c <= "9"
	if _mode == "session":
		return (c >= "A" and c <= "Z") or (c >= "1" and c <= "9")
	var lower := c.to_lower()
	if lower >= "a" and lower <= "z":
		return true
	if c >= "0" and c <= "9":
		return true
	return c == " " or c == "_" or c == "-" or c == "." or c == "'"


func _append(ch: String) -> void:
	if ch == "":
		return
	if _text.length() >= _max_len:
		return
	_set_text(_text + ch)


func _backspace() -> void:
	if _text.is_empty():
		return
	_set_text(_text.substr(0, _text.length() - 1))


func _set_text(value: String) -> void:
	_text = _sanitize(value)
	if _edit != null and is_instance_valid(_edit):
		_edit.text = _text
		_edit.caret_column = _text.length()
		_edit.emit_signal("text_changed", _text)
	_refresh_preview()


func _refresh_preview() -> void:
	if _preview == null:
		return
	if _text.is_empty():
		_preview.text = "_"
	else:
		_preview.text = _text + "_"


func _submit() -> void:
	if _edit != null and is_instance_valid(_edit):
		_edit.text = _text
		_edit.caret_column = _text.length()
		_edit.emit_signal("text_changed", _text)
	submitted.emit(_text)
	close_keyboard()
