extends CanvasLayer

## PSP / PS3 XMB style save-data menu.
##
## The whole interface is built in code so the addon has no theme dependency:
##   - animated XMB wave backdrop (XmbBackdrop) with a glossy vertical column
##   - header with the mode title and a live clock / date
##   - vertical icon list of save slots with depth scaling and tweened scroll
##   - right-hand details panel with the slot's screenshot, title and metadata
##   - bottom button prompt bar (XmbPrompts) with the real device prompts: the
##     InputIcons autoload supplies Xbox / Nintendo pad icons (following
##     ControllerLayout) and the keyboard shows key caps (Enter / Esc / arrows)
##   - slot action bar (Load / Overwrite / Create / Delete / Copy / Back)
##
## Opening the menu fades it in and lerps the Music bus volume to silence;
## closing it restores the Music bus volume.
##
## The public surface of the original menu is kept: `mode`, `selected`,
## `entries`, `refresh()`, `confirm()`, `enter_slot_selected()`,
## `exit_slot_selected()`, `prompt_text()`, sound players and menu input.

@onready var list: Control = null
@onready var modeLabel: Label = null

@onready var cursor_sfx: AudioStreamPlayer = null
@onready var confirm_sfx: AudioStreamPlayer = null
@onready var cancel_sfx: AudioStreamPlayer = null

@onready var on_slot_selected: Control = null
@onready var confirm_save: Button = null
@onready var delete_save: Button = null
@onready var copy_save: Button = null
@onready var cancel: Button = null

@onready var root_control: Control = null

enum UIState {
	BROWSE,
	SLOT_SELECTED
}

const FONT_PATH := "res://addons/godot_xmb/assets/fonts/SCE-PS3 Rodin LATIN Regular/SCE-PS3 Rodin LATIN Regular.ttf"
const CURSOR_SFX_PATH := "res://addons/godot_xmb/assets/sounds/Cursor.mp3"
const CONFIRM_SFX_PATH := "res://addons/godot_xmb/assets/sounds/Confirm.mp3"
const CANCEL_SFX_PATH := "res://addons/godot_xmb/assets/sounds/Cancel.mp3"
const PLACEHOLDER_ICON_PATH := "res://addons/godot_xmb/assets/placeholder_icon.png"

const VISIBLE_RANGE := 2
const SPACING := 96.0
const ENTRY_SIZE := Vector2(566.0, 82.0)
const LIST_LEFT := 88.0
const LIST_CENTER_Y := 344.0
## Seconds the menu takes to fade in; the Music bus fades out over the same time.
const FADE_TIME := 0.3
## Music bus volume (dB) reached while the save menu is open.
const MUSIC_SILENCE_DB := -80.0
## Actions used by the prompt bar, in the InputIcons naming.
const PROMPT_DPAD_VERTICAL := "dpad_vertical"
const PROMPT_DPAD_HORIZONTAL := "dpad_horizontal"
const PROMPT_CONFIRM := "button_a"
const PROMPT_BACK := "button_b"

const COLOR_WHITE := Color(0.96, 0.98, 1.0, 0.98)
const COLOR_ICE := Color(0.74, 0.87, 1.0, 0.94)
const COLOR_SOFT := Color(0.62, 0.74, 0.92, 0.82)
const COLOR_CYAN := Color(0.55, 0.86, 1.0, 0.95)
const COLOR_SUNNY := Color(1.0, 0.84, 0.45, 1.0)

var previous_focus_control: Control = null
var ui_state: UIState = UIState.BROWSE
var selected := 0
var entries := []
var selected_entry = null
var _scene_changing := false

var mode: int = XMBSave.MenuMode.LOAD

var _font: Font = null
var _backdrop: XmbBackdrop = null
var _prompts: XmbPrompts = null
var _detail_panel: PanelContainer = null
var _detail_icon: TextureRect = null
var _detail_title: Label = null
var _detail_type: Label = null
var _detail_meta: Label = null
var _detail_playtime: Label = null
var _detail_slot: Label = null
var _clock_label: Label = null
var _date_label: Label = null
var _category_label: Label = null
var _placeholder: Texture2D = null
var _tweens: Array[Tween] = []
var _clock_accum := 0.0
var _last_clock_text := ""
var _drag_accumulator := 0.0
var _fade_tween: Tween = null
var _music_tween: Tween = null
var _music_bus := -1
var _music_saved_db := 0.0
var _music_faded := false


func _ready() -> void:
	layer = XMBSave.XMB_MENU_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	if XMBSave.ui_protection:
		previous_focus_control = get_viewport().gui_get_focus_owner()
		if previous_focus_control:
			previous_focus_control.release_focus()
	_font = load(FONT_PATH) as Font
	if _font == null:
		_font = ThemeDB.fallback_font
	_placeholder = load(PLACEHOLDER_ICON_PATH) as Texture2D
	_build_ui()
	var icons := get_node_or_null("/root/InputIcons")
	if icons != null and icons.has_signal("icons_changed") and not icons.icons_changed.is_connected(_on_icons_changed):
		icons.icons_changed.connect(_on_icons_changed)
	_refresh_clock()
	refresh()
	_begin_open_transition()


func _exit_tree() -> void:
	_restore_music()
	if _scene_changing:
		return
	if XMBSave.ui_protection and is_instance_valid(previous_focus_control) and previous_focus_control.is_inside_tree():
		previous_focus_control.grab_focus()


## Fades the menu content in while the Music bus lerps down to silence.
func _begin_open_transition() -> void:
	if root_control != null:
		root_control.modulate = Color(1.0, 1.0, 1.0, 0.0)
		if _fade_tween != null and _fade_tween.is_valid():
			_fade_tween.kill()
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.set_ease(Tween.EASE_OUT)
		_fade_tween.set_trans(Tween.TRANS_CUBIC)
		_fade_tween.tween_property(root_control, "modulate:a", 1.0, FADE_TIME)
	_fade_out_music()


## Lerps the Music bus volume to silence over the fade-in time.
func _fade_out_music() -> void:
	_music_bus = AudioServer.get_bus_index("Music")
	if _music_bus < 0 or _music_faded:
		return
	_music_saved_db = AudioServer.get_bus_volume_db(_music_bus)
	_music_faded = true
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_tween.tween_method(_set_music_db, _music_saved_db, MUSIC_SILENCE_DB, FADE_TIME)


func _set_music_db(value_db: float) -> void:
	if _music_bus >= 0:
		AudioServer.set_bus_volume_db(_music_bus, value_db)


## Restores the Music bus to the volume it had before the menu opened.
func _restore_music() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null
	if _music_faded and _music_bus >= 0:
		AudioServer.set_bus_volume_db(_music_bus, _music_saved_db)
	_music_faded = false


func _on_icons_changed() -> void:
	_refresh_prompts()


# -- UI construction ----------------------------------------------------------

func _build_ui() -> void:
	root_control = Control.new()
	root_control.name = "root"
	add_child(root_control)
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_backdrop = XmbBackdrop.new()
	_backdrop.name = "XmbBackdrop"
	root_control.add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_category_label = _make_label("SAVE DATA  /  MEMORY STICK", 12, COLOR_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_category_label.name = "CategoryLabel"
	root_control.add_child(_category_label)
	_category_label.position = Vector2(LIST_LEFT + 2.0, 22.0)
	_category_label.size = Vector2(520.0, 18.0)

	modeLabel = _make_label("Load", 36, COLOR_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	modeLabel.name = "mode"
	modeLabel.unique_name_in_owner = true
	root_control.add_child(modeLabel)
	modeLabel.position = Vector2(LIST_LEFT, 42.0)
	modeLabel.size = Vector2(560.0, 48.0)

	_clock_label = _make_label("00:00", 26, COLOR_WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_clock_label.name = "ClockLabel"
	root_control.add_child(_clock_label)
	_clock_label.anchor_left = 1.0
	_clock_label.anchor_right = 1.0
	_clock_label.offset_left = -340.0
	_clock_label.offset_right = -80.0
	_clock_label.offset_top = 26.0
	_clock_label.offset_bottom = 58.0

	_date_label = _make_label("", 13, COLOR_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	_date_label.name = "DateLabel"
	root_control.add_child(_date_label)
	_date_label.anchor_left = 1.0
	_date_label.anchor_right = 1.0
	_date_label.offset_left = -340.0
	_date_label.offset_right = -80.0
	_date_label.offset_top = 60.0
	_date_label.offset_bottom = 80.0

	list = Control.new()
	list.name = "saveList"
	list.unique_name_in_owner = true
	root_control.add_child(list)
	list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_detail_panel()
	_build_action_bar()
	_build_prompts()

	cursor_sfx = AudioStreamPlayer.new()
	cursor_sfx.name = "CursorSound"
	cursor_sfx.unique_name_in_owner = true
	cursor_sfx.stream = load(CURSOR_SFX_PATH)
	add_child(cursor_sfx)
	confirm_sfx = AudioStreamPlayer.new()
	confirm_sfx.name = "ConfirmSound"
	confirm_sfx.unique_name_in_owner = true
	confirm_sfx.stream = load(CONFIRM_SFX_PATH)
	add_child(confirm_sfx)
	cancel_sfx = AudioStreamPlayer.new()
	cancel_sfx.name = "CancelSound"
	cancel_sfx.unique_name_in_owner = true
	cancel_sfx.stream = load(CANCEL_SFX_PATH)
	add_child(cancel_sfx)


func _build_detail_panel() -> void:
	_detail_panel = PanelContainer.new()
	_detail_panel.name = "DetailPanel"
	root_control.add_child(_detail_panel)
	_detail_panel.anchor_left = 1.0
	_detail_panel.anchor_right = 1.0
	_detail_panel.anchor_top = 0.0
	_detail_panel.anchor_bottom = 0.0
	_detail_panel.offset_left = -556.0
	_detail_panel.offset_right = -76.0
	_detail_panel.offset_top = 118.0
	_detail_panel.offset_bottom = 576.0
	_detail_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.22, 0.74), Color(0.62, 0.84, 1.0, 0.38), 1, 14, 14))
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_detail_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	_detail_icon = TextureRect.new()
	_detail_icon.name = "DetailIcon"
	_detail_icon.custom_minimum_size = Vector2(444.0, 250.0)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_icon.texture = _placeholder
	col.add_child(_detail_icon)

	_detail_title = _make_label("", 26, COLOR_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.custom_minimum_size = Vector2(444.0, 0.0)
	_detail_title.max_lines_visible = 2
	col.add_child(_detail_title)

	_detail_type = _make_label("", 14, COLOR_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	col.add_child(_detail_type)

	_detail_meta = _make_label("", 14, COLOR_ICE, HORIZONTAL_ALIGNMENT_LEFT)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.custom_minimum_size = Vector2(444.0, 0.0)
	col.add_child(_detail_meta)

	_detail_playtime = _make_label("", 17, COLOR_SUNNY, HORIZONTAL_ALIGNMENT_LEFT)
	col.add_child(_detail_playtime)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	_detail_slot = _make_label("", 12, COLOR_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	col.add_child(_detail_slot)


func _build_action_bar() -> void:
	on_slot_selected = Control.new()
	on_slot_selected.name = "onSlotSelected"
	on_slot_selected.unique_name_in_owner = true
	root_control.add_child(on_slot_selected)
	on_slot_selected.anchor_left = 0.0
	on_slot_selected.anchor_right = 1.0
	on_slot_selected.anchor_top = 1.0
	on_slot_selected.anchor_bottom = 1.0
	on_slot_selected.offset_top = -130.0
	on_slot_selected.offset_bottom = -66.0
	on_slot_selected.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_slot_selected.visible = false

	var row := HBoxContainer.new()
	row.name = "HBoxContainer"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_slot_selected.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	confirm_save = _make_action_button("confirmSave", "Load", Color(0.35, 0.66, 1.0), _on_confirm_save_pressed)
	delete_save = _make_action_button("deleteSave", "Delete", Color(1.0, 0.42, 0.45), _on_delete_save_pressed)
	copy_save = _make_action_button("copySave", "Copy", Color(0.40, 0.90, 0.78), _on_copy_save_pressed)
	cancel = _make_action_button("cancel", "Back", Color(0.72, 0.82, 0.96), _on_cancel_pressed)
	for button: Button in [confirm_save, delete_save, copy_save, cancel]:
		row.add_child(button)


func _make_action_button(node_name: String, text: String, accent: Color, handler: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.unique_name_in_owner = true
	button.text = text
	button.custom_minimum_size = Vector2(182.0, 44.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_color_override("font_color", COLOR_ICE)
	button.add_theme_color_override("font_hover_color", COLOR_WHITE)
	button.add_theme_color_override("font_focus_color", COLOR_WHITE)
	button.add_theme_color_override("font_pressed_color", COLOR_WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.62, 0.74, 0.5))
	button.add_theme_stylebox_override("normal", _panel_style(Color(0.07, 0.13, 0.27, 0.86), Color(accent.r, accent.g, accent.b, 0.45), 1, 12, 0))
	button.add_theme_stylebox_override("hover", _panel_style(Color(0.12, 0.22, 0.44, 0.95), Color(accent.r, accent.g, accent.b, 0.85), 2, 12, 0))
	button.add_theme_stylebox_override("pressed", _panel_style(Color(0.09, 0.17, 0.36, 0.98), accent, 2, 12, 0))
	var focus_style := _panel_style(Color(0.16, 0.30, 0.58, 0.98), accent, 3, 12, 10)
	focus_style.shadow_color = Color(accent.r, accent.g, accent.b, 0.32)
	button.add_theme_stylebox_override("focus", focus_style)
	button.add_theme_stylebox_override("disabled", _panel_style(Color(0.06, 0.10, 0.20, 0.6), Color(0.4, 0.5, 0.65, 0.25), 1, 12, 0))
	button.pressed.connect(handler)
	return button


func _build_prompts() -> void:
	_prompts = XmbPrompts.new()
	_prompts.name = "PromptBar"
	_prompts.font = _font
	root_control.add_child(_prompts)
	_prompts.anchor_left = 0.0
	_prompts.anchor_right = 1.0
	_prompts.anchor_top = 1.0
	_prompts.anchor_bottom = 1.0
	_prompts.offset_top = -56.0
	_prompts.offset_bottom = -8.0
	_prompts.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _make_label(text: String, font_size: int, color: Color, align: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.08, 0.62))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel_style(bg: Color, border: Color, border_w: int, radius: int, shadow_size: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if shadow_size > 0:
		sb.shadow_color = Color(0.0, 0.03, 0.1, 0.45)
		sb.shadow_size = shadow_size
		sb.shadow_offset = Vector2(0.0, 4.0)
	return sb


# -- Public helpers for tests / integration -----------------------------------

## Text of the bottom prompt bar, e.g. "Browse   Select   Back".
func prompt_text() -> String:
	return _prompts.text() if _prompts != null else ""


## Prompt entries as [{action, button, text, key, icon, device}, ...]. The
## action is an InputIcons action (dpad_vertical / dpad_horizontal / button_a /
## button_b); icon is the device icon path for pad prompts and empty for
## keyboard key caps; key is the pad button name or the keyboard key label.
func prompt_items() -> Array:
	return _prompts.items() if _prompts != null else []


func prompt_bar() -> Control:
	return _prompts


func detail_title_text() -> String:
	return _detail_title.text if _detail_title != null else ""


func detail_type_text() -> String:
	return _detail_type.text if _detail_type != null else ""


func detail_playtime_text() -> String:
	return _detail_playtime.text if _detail_playtime != null else ""


# -- Menu data ----------------------------------------------------------------

func add_entry(data: Dictionary, is_empty := false, disabled := false):
	var entry = preload("res://addons/godot_xmb/scenes/save_entry.tscn").instantiate()
	list.add_child(entry)
	entry.size = ENTRY_SIZE
	entries.append(entry)
	var idx = entries.size() - 1
	entry.gui_input.connect(_on_entry_gui_input.bind(idx))
	entry.mouse_entered.connect(_on_entry_hover.bind(idx))
	entry.setup(data, is_empty, disabled)
	return entry


func _on_entry_gui_input(event: InputEvent, index: int):
	if ui_state == UIState.BROWSE and visible:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			selected = index
			update_selection()
			if confirm():
				confirm_sfx.play()
			get_viewport().set_input_as_handled()


func _on_entry_hover(index: int) -> void:
	if ui_state != UIState.BROWSE or not visible:
		return
	if selected == index:
		return
	if index < 0 or index >= entries.size():
		return
	var entry = entries[index]
	if entry == null or not entry.visible:
		return
	selected = index
	cursor_sfx.play()
	update_selection()


func refresh():
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()

	entries.clear()

	var saves = XMBSave._manager.get_saves()

	match mode:
		XMBSave.MenuMode.LOAD:
			modeLabel.text = "Load"
			_category_label.text = "SAVE DATA  /  MEMORY STICK"
			for i in range(XMBSave.MAX_SAVE_SLOTS):
				if i < saves.size():
					add_entry(saves[i])
				else:
					var text = "No Save Data" if saves.is_empty() and i == 0 else "Empty"
					add_entry({ "title": text, "timestamp": "" }, true, true)

		XMBSave.MenuMode.SAVE, XMBSave.MenuMode.CREATE:
			modeLabel.text = "Save" if mode == XMBSave.MenuMode.SAVE else "New Save"
			_category_label.text = "SAVE DATA  /  MEMORY STICK"
			for i in range(XMBSave.MAX_SAVE_SLOTS):
				if i < saves.size():
					add_entry(saves[i])
				else:
					add_entry({ "title": "Empty", "timestamp": "" }, true, false)

	selected = _get_default_selection()
	selected_entry = null
	update_selection()


func update_selection():
	for tw in _tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tweens.clear()

	for i in range(entries.size()):
		var entry = entries[i]
		var offset: int = i - selected
		var depth: int = absi(offset)

		# PSP-style windowing: only the slots around the selection are shown.
		if depth > VISIBLE_RANGE:
			entry.visible = false
			continue
		entry.visible = true

		var is_selected := i == selected
		var target_pos := Vector2(
			LIST_LEFT + (0.0 if is_selected else 18.0 + float(depth - 1) * 8.0),
			LIST_CENTER_Y + float(offset) * SPACING - ENTRY_SIZE.y * 0.5
		)
		var scale_factor := 1.0 if is_selected else maxf(0.72, 0.88 - float(depth - 1) * 0.04)
		var alpha := 1.0 if is_selected else maxf(0.30, 0.68 - float(depth - 1) * 0.10)
		if entry.is_disabled:
			alpha *= 0.55
		entry.pivot_offset = ENTRY_SIZE * 0.5
		entry.set_selected_look(is_selected)

		if not entry.has_meta("xmb_placed"):
			entry.set_meta("xmb_placed", true)
			entry.position = target_pos
			entry.scale = Vector2.ONE * scale_factor
			entry.modulate.a = alpha
			continue

		if not entry.visible:
			continue
		var tween = create_tween()
		tween.set_parallel(true)
		tween.set_ease(Tween.EASE_OUT)
		tween.set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(entry, "position", target_pos, 0.16)
		tween.tween_property(entry, "scale", Vector2.ONE * scale_factor, 0.16)
		tween.tween_property(entry, "modulate:a", alpha, 0.16)
		_tweens.append(tween)

	_refresh_details()
	_refresh_prompts()


func _refresh_details() -> void:
	if _detail_icon == null:
		return
	if entries.is_empty() or selected < 0 or selected >= entries.size():
		_detail_icon.texture = _placeholder
		_detail_title.text = "No Save Data"
		_detail_type.text = ""
		_detail_meta.text = ""
		_detail_playtime.text = ""
		_detail_slot.text = ""
		return
	var entry = entries[selected]
	_detail_slot.text = "SLOT %02d / %02d" % [selected + 1, maxi(entries.size(), 1)]
	var data: Dictionary = entry.data if entry.data is Dictionary else {}
	if entry.is_disabled:
		_detail_icon.texture = _placeholder
		var raw_title := str(data.get("title", ""))
		_detail_title.text = "No Save Data" if raw_title.to_lower().contains("no save") else "Empty Slot"
		_detail_type.text = "This slot has no save data."
		_detail_meta.text = ""
		_detail_playtime.text = ""
	elif entry.is_empty:
		_detail_icon.texture = _placeholder
		_detail_title.text = "Empty Slot"
		_detail_type.text = "Ready for new save data"
		_detail_meta.text = "Select this slot to create a save." if mode != XMBSave.MenuMode.LOAD else "This slot is free."
		_detail_playtime.text = ""
	else:
		_detail_icon.texture = entry.icon.texture if entry.icon != null and entry.icon.texture != null else _placeholder
		_detail_title.text = str(data.get("game_title", XMBSave.get_project_title()))
		_detail_type.text = "Autosave Data" if str(data.get("save_type", "manual")) == "autosave" else "Saved Data"
		_detail_meta.text = str(data.get("timestamp", ""))
		_detail_playtime.text = "Playtime   " + str(data.get("playtime_text", XMBSave.format_playtime(float(data.get("playtime_seconds", 0.0)))))


func _refresh_prompts() -> void:
	if _prompts == null:
		return
	var items: Array = []
	if ui_state == UIState.BROWSE:
		items.append(_make_prompt(PROMPT_DPAD_VERTICAL, "Browse"))
		items.append(_make_prompt(PROMPT_CONFIRM, "Select"))
		items.append(_make_prompt(PROMPT_BACK, "Back"))
	else:
		items.append(_make_prompt(PROMPT_DPAD_HORIZONTAL, "Choose"))
		items.append(_make_prompt(PROMPT_CONFIRM, _confirm_label()))
		items.append(_make_prompt(PROMPT_BACK, "Back"))
	_prompts.set_prompts(items)


## Builds one prompt entry for the active device. Pad prompts use the
## InputIcons icon for the pad layout (Xbox or Nintendo); keyboard prompts use
## key caps for the keys the menu actually listens to (Enter / Esc / arrows).
func _make_prompt(action: String, text: String) -> Dictionary:
	var icons := get_node_or_null("/root/InputIcons")
	var pad := false
	if icons != null and icons.has_method("using_pad"):
		pad = bool(icons.call("using_pad"))
	var device := "keyboard"
	var key := _keyboard_key_for(action)
	var icon_path := ""
	if pad:
		var nintendo := ControllerLayout.is_swapped()
		device = "switch" if nintendo else "xbox"
		if icons != null and icons.has_method("icon_path"):
			icon_path = str(icons.call("icon_path", action))
		match action:
			PROMPT_CONFIRM:
				key = "A"
			PROMPT_BACK:
				key = "B"
			_:
				key = "D-pad"
	return {
		"action": action,
		"button": action,
		"text": text,
		"key": key,
		"icon": icon_path,
		"device": device,
	}


func _keyboard_key_for(action: String) -> String:
	match action:
		PROMPT_CONFIRM:
			return "Enter"
		PROMPT_BACK:
			return "Esc"
		PROMPT_DPAD_VERTICAL:
			return "\u2191\u2193"
		PROMPT_DPAD_HORIZONTAL:
			return "\u2190\u2192"
	return "?" 


func _confirm_label() -> String:
	if selected_entry == null:
		return "Confirm"
	match mode:
		XMBSave.MenuMode.LOAD:
			return "Load"
		_:
			return "Create" if selected_entry.save_id == "" else "Overwrite"


func _get_default_selection() -> int:
	if entries.is_empty():
		return 0

	if mode == XMBSave.MenuMode.SAVE and XMBSave.current_save_id != "":
		for i in range(entries.size()):
			if entries[i].save_id == XMBSave.current_save_id:
				return i

	return 0


# -- Input --------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock_accum += delta
	if _clock_accum >= 0.5:
		_clock_accum = 0.0
		_refresh_clock()


func _refresh_clock() -> void:
	if _clock_label != null:
		var time_text := Time.get_time_string_from_system()
		if time_text.length() > 5:
			time_text = time_text.substr(0, 5)
		_clock_label.text = time_text
	if _date_label != null:
		var d := Time.get_datetime_dict_from_system()
		var months: Array[String] = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
		var month_name: String = months[clampi(int(d.get("month", 1)) - 1, 0, 11)]
		_date_label.text = "%02d %s %04d" % [int(d.get("day", 1)), month_name, int(d.get("year", 2026))]


func _input(event: InputEvent):
	if not visible:
		return
	if ui_state == UIState.BROWSE:
		# Handle ui_cancel in _input (not _unhandled_input) so other menus
		# cannot steal it first.
		if event.is_action_pressed("ui_cancel"):
			cancel_sfx.play()
			close_menu()
			get_viewport().set_input_as_handled()
			return

		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_scroll_up()
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_down()
				get_viewport().set_input_as_handled()

		# Handle dragging / swiping through the slot list.
		elif event is InputEventScreenDrag or (event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0):
			_drag_accumulator += event.relative.y
			if _drag_accumulator > SPACING / 2.0:
				_scroll_up()
				_drag_accumulator = 0.0
				get_viewport().set_input_as_handled()
			elif _drag_accumulator < -SPACING / 2.0:
				_scroll_down()
				_drag_accumulator = 0.0
				get_viewport().set_input_as_handled()

	elif ui_state == UIState.SLOT_SELECTED:
		if event.is_action_pressed("ui_cancel"):
			cancel_sfx.play()
			exit_slot_selected()
			get_viewport().set_input_as_handled()
			return

		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var clicked_button := false
			for b in [confirm_save, delete_save, copy_save, cancel]:
				if b != null and b.visible and b.get_global_rect().has_point(event.position):
					clicked_button = true
					break
			if not clicked_button:
				cancel_sfx.play()
				exit_slot_selected()
				get_viewport().set_input_as_handled()


func _unhandled_input(event):
	if not visible:
		return
	if ui_state == UIState.BROWSE:
		if event.is_action_pressed("ui_down"):
			_scroll_down()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_up"):
			_scroll_up()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_accept"):
			if confirm():
				confirm_sfx.play()
				get_viewport().set_input_as_handled()
	elif ui_state == UIState.SLOT_SELECTED:
		# The action buttons own focus: left / right / accept move between them.
		pass


func _scroll_up():
	if entries.is_empty():
		return
	if selected <= 0:
		return
	selected = max(selected - 1, 0)
	cursor_sfx.play()
	update_selection()


func _scroll_down():
	if entries.is_empty():
		return
	if selected >= entries.size() - 1:
		return
	selected = min(selected + 1, entries.size() - 1)
	cursor_sfx.play()
	update_selection()


func confirm():
	if entries.is_empty() or selected < 0 or selected >= entries.size():
		return false

	var entry = entries[selected]
	if entry.is_disabled:
		return false

	enter_slot_selected(entry)
	return true


func enter_slot_selected(entry):
	selected_entry = entry
	ui_state = UIState.SLOT_SELECTED

	on_slot_selected.visible = true
	on_slot_selected.modulate.a = 1.0

	match mode:
		XMBSave.MenuMode.LOAD:
			confirm_save.text = "Load"
			delete_save.visible = selected_entry.save_id != ""
			copy_save.visible = selected_entry.save_id != ""
		XMBSave.MenuMode.SAVE, XMBSave.MenuMode.CREATE:
			confirm_save.text = "Create" if selected_entry.save_id == "" else "Overwrite"
			delete_save.visible = selected_entry.save_id != ""
			copy_save.visible = selected_entry.save_id != ""

	_refresh_prompts()
	confirm_save.call_deferred("grab_focus")


func exit_slot_selected():
	ui_state = UIState.BROWSE
	selected_entry = null
	on_slot_selected.visible = false
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()
	_refresh_prompts()


func close_menu() -> void:
	_restore_music()
	queue_free()


# -- Slot actions -------------------------------------------------------------

func _on_confirm_save_pressed() -> void:
	if selected_entry == null:
		return

	confirm_sfx.play()

	if mode == XMBSave.MenuMode.LOAD:
		if selected_entry.save_id == "":
			return
		# The menu can be opened from a paused game: unpause before loading.
		get_tree().paused = false
		_scene_changing = true
		XMBSave._load(selected_entry.save_id)
		return

	# Save / Create / Overwrite: hide the menu and the game UI layer, wait two
	# frames so the thumbnail captures only the game world, then write.
	visible = false
	var hidden := XMBSave.hide_game_ui_for_capture()
	await get_tree().process_frame
	await get_tree().process_frame

	var ok := true
	var changed_scene := false
	if selected_entry.save_id == "":
		if mode == XMBSave.MenuMode.CREATE:
			ok = XMBSave.save_new()
			changed_scene = ok and XMBSave.has_pending_create_save()
		else:
			ok = XMBSave.save_current_as_new()
	else:
		ok = XMBSave._save_overwrite(selected_entry.save_id)
		if ok and mode == XMBSave.MenuMode.CREATE:
			var target_scene: String = XMBSave._pending_create_scene_path if XMBSave._pending_create_scene_path != "" else XMBSave.default_game_scene_path
			if target_scene != "":
				get_tree().paused = false
				_scene_changing = true
				XMBSave.close_all_menus()
				get_tree().change_scene_to_file(target_scene)
				changed_scene = true

	XMBSave.restore_game_ui_after_capture(hidden)

	if not ok:
		visible = true
		_scene_changing = false
		return
	if changed_scene:
		_scene_changing = true
		return

	_scene_changing = false
	exit_slot_selected()
	queue_free()


func _on_delete_save_pressed() -> void:
	if selected_entry == null:
		return

	confirm_sfx.play()
	if selected_entry.save_id != "":
		XMBSave.delete_save(selected_entry.save_id)

	selected_entry = null
	ui_state = UIState.BROWSE
	on_slot_selected.visible = false
	refresh()


func _on_cancel_pressed() -> void:
	cancel_sfx.play()
	exit_slot_selected()


func _on_copy_save_pressed() -> void:
	if selected_entry == null:
		return

	confirm_sfx.play()
	if selected_entry.save_id != "":
		XMBSave.copy_save(selected_entry.save_id)

	selected_entry = null
	ui_state = UIState.BROWSE
	on_slot_selected.visible = false
	refresh()


func _on_back_pressed() -> void:
	cancel_sfx.play()
	if ui_state == UIState.SLOT_SELECTED:
		exit_slot_selected()
	else:
		close_menu()


# -- XMB look: animated wave backdrop -----------------------------------------

class XmbBackdrop extends Control:
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(true)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 16.0 or h < 16.0:
			return
		# Deep navy base with a soft vertical gradient.
		var rows := 26
		for i in rows:
			var f := float(i) / float(rows - 1)
			var top := Color(0.015, 0.03, 0.085)
			var bottom := Color(0.035, 0.075, 0.17)
			draw_rect(Rect2(0.0, h * float(i) / float(rows), w, h / float(rows) + 1.0), top.lerp(bottom, f))
		# Bright XMB column gradient in the middle-left behind the slot list.
		var col_x := w * 0.12
		var col_w := w * 0.66
		var strips := 26
		for i in strips:
			var f2 := float(i) / float(strips - 1)
			var a := pow(sin(f2 * PI), 1.35) * 0.20
			draw_rect(Rect2(col_x + col_w * f2 - 1.0, 0.0, col_w / float(strips) + 2.0, h), Color(0.24, 0.48, 0.95, a))
		# Flowing translucent wave ribbons across the lower half.
		for layer_i in 6:
			var base_y := h * (0.60 + float(layer_i) * 0.052)
			var amp := 22.0 + float(layer_i) * 9.0
			var phase := _t * (0.30 + float(layer_i) * 0.08) + float(layer_i) * 1.25
			var freq := 0.0042 + float(layer_i) * 0.00065
			var top_pts := PackedVector2Array()
			var bottom_pts := PackedVector2Array()
			var steps := 44
			for s in steps + 1:
				var fx := w * float(s) / float(steps)
				var wy := base_y + sin(fx * freq + phase) * amp + sin(fx * freq * 2.15 - phase * 1.3) * amp * 0.35
				top_pts.append(Vector2(fx, wy - 10.0 - float(layer_i) * 2.0))
				bottom_pts.append(Vector2(fx, wy + 30.0 + float(layer_i) * 4.0))
			bottom_pts.reverse()
			top_pts.append_array(bottom_pts)
			var wave_col := Color(
				clampf(0.18 + float(layer_i) * 0.05, 0.0, 1.0),
				clampf(0.48 + float(layer_i) * 0.045, 0.0, 1.0),
				0.96,
				0.070 + float(layer_i) * 0.017
			)
			draw_colored_polygon(top_pts, wave_col)
		# Another stack of thin bright crest lines for the glossy XMB sheen.
		for crest_i in 3:
			var crest_y := h * (0.30 + float(crest_i) * 0.055)
			var pts := PackedVector2Array()
			for s2 in 41:
				var fx2 := w * float(s2) / 40.0
				pts.append(Vector2(fx2, crest_y + sin(fx2 * 0.006 + _t * (0.55 + crest_i * 0.12) + crest_i) * 18.0))
			draw_polyline(pts, Color(0.58, 0.82, 1.0, 0.10 - float(crest_i) * 0.02), 1.6, true)

		# Header and footer scrims with thin glowing separators.
		draw_rect(Rect2(0.0, 0.0, w, 100.0), Color(0.01, 0.025, 0.065, 0.62))
		draw_rect(Rect2(0.0, h - 148.0, w, 148.0), Color(0.01, 0.025, 0.065, 0.58))
		draw_rect(Rect2(0.0, 100.0, w, 1.0), Color(0.58, 0.82, 1.0, 0.28))
		draw_rect(Rect2(0.0, h - 148.0, w, 1.0), Color(0.58, 0.82, 1.0, 0.22))
		draw_rect(Rect2(0.0, h - 58.0, w, 1.0), Color(0.58, 0.82, 1.0, 0.18))
		# Light shelf behind the selected slot position.
		var shelf_y := 344.0 - 46.0
		for side_i in 12:
			var fs := float(side_i) / 11.0
			var sw := w * 0.44
			var sx := w * 0.06 + sw * fs
			var sa := pow(sin(fs * PI), 1.2) * 0.16
			draw_rect(Rect2(sx, shelf_y - 10.0, sw / 12.0 + 1.0, 96.0), Color(0.55, 0.80, 1.0, sa))
		# Vignette edges.
		draw_rect(Rect2(0.0, 0.0, 46.0, h), Color(0.0, 0.0, 0.02, 0.30))
		draw_rect(Rect2(w - 46.0, 0.0, 46.0, h), Color(0.0, 0.0, 0.02, 0.30))


# -- XMB look: device button prompts ------------------------------------------

class XmbPrompts extends Control:
	const ICON_SIZE := 26.0
	const KEY_FONT_SIZE := 13
	const TEXT_GAP := 8.0
	var font: Font = null
	var _items: Array = []
	var _textures: Dictionary = {}

	func set_prompts(new_items: Array) -> void:
		_items = new_items.duplicate(true)
		_textures.clear()
		for it_v: Variant in _items:
			if not (it_v is Dictionary):
				continue
			var path := str((it_v as Dictionary).get("icon", ""))
			if path == "" or _textures.has(path):
				continue
			if ResourceLoader.exists(path):
				var tex := load(path) as Texture2D
				if tex != null:
					_textures[path] = tex
		queue_redraw()

	func items() -> Array:
		return _items.duplicate(true)

	func text() -> String:
		var parts: Array[String] = []
		for it: Variant in _items:
			if it is Dictionary:
				parts.append(str((it as Dictionary).get("text", "")))
		return "   ".join(PackedStringArray(parts))

	func _icon_width(it: Dictionary) -> float:
		if _textures.has(str(it.get("icon", ""))):
			return ICON_SIZE
		var key := str(it.get("key", ""))
		if font == null:
			return ICON_SIZE
		var tw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE).x
		return maxf(ICON_SIZE, tw + 14.0)

	func _draw() -> void:
		if font == null or _items.is_empty() or size.x < 16.0:
			return
		var fs := 16
		var gap := 28.0
		var widths: Array[float] = []
		var total := 0.0
		for it_v: Variant in _items:
			var it := it_v as Dictionary
			var label := str(it.get("text", ""))
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var iw := _icon_width(it)
			var item_w := iw + TEXT_GAP + tw
			widths.append(item_w)
			total += item_w
		total += gap * float(maxi(0, _items.size() - 1))
		var x := maxf(12.0, (size.x - total) * 0.5)
		var cy := size.y * 0.5
		for i in _items.size():
			var it2 := _items[i] as Dictionary
			var iw2 := _icon_width(it2)
			var icon_path := str(it2.get("icon", ""))
			if _textures.has(icon_path):
				var tex: Texture2D = _textures[icon_path]
				draw_texture_rect(tex, Rect2(Vector2(x, cy - ICON_SIZE * 0.5), Vector2(ICON_SIZE, ICON_SIZE)), false, Color(1.0, 1.0, 1.0, 0.96))
			else:
				_draw_keycap(str(it2.get("key", "?")), x, cy - ICON_SIZE * 0.5, iw2)
			draw_string(font, Vector2(x + iw2 + TEXT_GAP, cy + 6.0), str(it2.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.93, 0.96, 1.0, 0.94))
			x += widths[i] + gap

	## Keyboard prompt: a key cap box with the key name inside (Enter / Esc / arrows).
	func _draw_keycap(label: String, x: float, y: float, w: float) -> void:
		var rect := Rect2(Vector2(x, y + 1.0), Vector2(w, ICON_SIZE - 2.0))
		draw_rect(rect, Color(0.10, 0.17, 0.32, 0.96), true)
		draw_rect(rect, Color(0.74, 0.86, 1.0, 0.72), false, 1.4)
		if font == null:
			return
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE).x
		draw_string(font, Vector2(rect.position.x + (w - tw) * 0.5, y + ICON_SIZE * 0.5 + 4.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE, Color(0.94, 0.97, 1.0, 0.97))
