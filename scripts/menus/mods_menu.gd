extends Control
## Mods menu overlay for the main menu (opened as a template sub-menu). Lists
## the single-map mods found by GameMaps: mods in the user's mods folder
## (<user data>/mods, where the user data folder is snowball_street: shared
## .pck files or plain folders) and mods in the project's res://mods folder.
## Shows the mod's preview image,
## author, description and the modes it can play.
## Buttons: Play (solo Arena Survival on that map), Export .pck (packs a
## project mod into the user's mods folder so it can be shared), Open Mods
## Folder and Back. Back hides this overlay, which emits CanvasItem's native
## "hidden" signal; the animated main menu listens for it (template sub-menu
## contract) and restores its buttons.

signal play_requested(map_id: String, mode_id: String)

const LIST_W := 330.0
const BODY_H := 344.0
const PREVIEW_H := 150.0

var _mod_ids: Array[String] = []
var _selected := ""
var _chosen := false
var _nav: MenuInput = null
var _buttons: Dictionary = {}
var _list_box: VBoxContainer
var _empty_label: Label
var _preview_rect: TextureRect
var _no_preview_label: Label
var _name_label: Label
var _author_label: Label
var _desc_label: Label
var _modes_label: Label
var _source_label: Label
var _status_label: Label
var _play_button: Button
var _export_button: Button
var _open_button: Button
var _back_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh_list("")
	_nav = MenuInput.new()
	_nav.name = "ModsNav"
	add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.on_back = Callable(self, "_cancel")
	_focus_selected.call_deferred()
	UiScale.scale_screen_root(self)


## Controller ring: every mod row, the footer actions and Back.
func _nav_ring() -> Array:
	var out: Array = []
	for id: String in _mod_ids:
		if _buttons.has(id):
			out.append(_buttons[id])
	out.append_array([_play_button, _export_button, _open_button, _back_button])
	return out

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.14, 0.60)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 28)
	panel.custom_minimum_size = Vector2(1140.0, 0.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(MenuStyle.margin(vbox, 28, 18))
	vbox.add_child(MenuStyle.label("MODS", 44, MenuStyle.WHITE, Color("1d4fae"), 10, HORIZONTAL_ALIGNMENT_CENTER))
	vbox.add_child(MenuStyle.label("Single-map mods made by you and other players. Copy the example mod in res://mods to make one, then export it as a .pck file to share.", 16, MenuStyle.ICE, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.custom_minimum_size = Vector2(0.0, BODY_H)
	vbox.add_child(body)

	# Left: the mod list.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.custom_minimum_size = Vector2(LIST_W, 0.0)
	body.add_child(left)
	left.add_child(MenuStyle.label("LOADED MODS", 15, MenuStyle.SUNNY, MenuStyle.NAVY, 4))
	var scroll := ScrollContainer.new()
	scroll.name = "ModListScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	left.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.name = "ModList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)
	_empty_label = MenuStyle.label("No mods loaded yet.\nOpen the mods folder and drop a .pck file in it, or use a mod from res://mods.", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size = Vector2(LIST_W - 16.0, 0.0)
	_empty_label.visible = false
	_list_box.add_child(_empty_label)

	# Right: details of the selected mod.
	var card := MenuStyle.panel(Color(0.08, 0.16, 0.34, 0.82), Color(0.62, 0.85, 1.0, 0.28), 2, 18, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(card)
	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 6)
	card.add_child(MenuStyle.margin(detail, 18, 14))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	detail.add_child(name_row)
	_name_label = MenuStyle.label("", 28, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	_name_label.name = "ModNameLabel"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(_name_label)
	_source_label = MenuStyle.label("", 14, MenuStyle.ICE, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_RIGHT)
	_source_label.name = "ModSourceLabel"
	_source_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(_source_label)
	_author_label = MenuStyle.label("", 16, Color("9fd8ff"), MenuStyle.NAVY, 3)
	_author_label.name = "ModAuthorLabel"
	detail.add_child(_author_label)

	_preview_rect = TextureRect.new()
	_preview_rect.name = "ModPreview"
	_preview_rect.custom_minimum_size = Vector2(0.0, PREVIEW_H)
	_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_rect.visible = false
	detail.add_child(_preview_rect)
	_no_preview_label = MenuStyle.label("NO PREVIEW IMAGE  —  add preview.png next to map.gd", 14, MenuStyle.SOFT, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_no_preview_label.custom_minimum_size = Vector2(0.0, 36.0)
	_no_preview_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	detail.add_child(_no_preview_label)

	_desc_label = MenuStyle.label("", 16, MenuStyle.WHITE, MenuStyle.NAVY, 3)
	_desc_label.name = "ModDescriptionLabel"
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(0.0, 44.0)
	_desc_label.max_lines_visible = 3
	_desc_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_child(_desc_label)
	_modes_label = MenuStyle.label("", 16, MenuStyle.SUNNY, MenuStyle.NAVY, 4)
	_modes_label.name = "ModModesLabel"
	_modes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_modes_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(spacer)
	_status_label = MenuStyle.label("", 15, MenuStyle.ICE, MenuStyle.NAVY, 3)
	_status_label.name = "ModStatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 22.0)
	detail.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)
	_play_button = MenuStyle.button("Play", MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), Vector2(170.0, 44.0), 21)
	_play_button.name = "PlayModButton"
	_play_button.pressed.connect(_on_play_pressed)
	footer.add_child(_play_button)
	_export_button = MenuStyle.button("Export .pck", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(180.0, 44.0), 21)
	_export_button.name = "ExportModButton"
	_export_button.pressed.connect(_on_export_pressed)
	footer.add_child(_export_button)
	_open_button = MenuStyle.button("Open Mods Folder", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(220.0, 44.0), 21)
	_open_button.name = "OpenModsFolderButton"
	_open_button.pressed.connect(_on_open_folder_pressed)
	footer.add_child(_open_button)
	_back_button = MenuStyle.button("Back", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(150.0, 44.0), 21)
	_back_button.name = "BackButton"
	_back_button.pressed.connect(_cancel)
	footer.add_child(_back_button)
	vbox.add_child(MenuStyle.label("Play runs Arena Survival on the mod map  •  Export packs a res://mods project mod for sharing  •  B / Esc: back", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER))
	_status_label.text = "Mods folder: " + GameMaps.user_mods_dir()


# -- List + details -----------------------------------------------------------

func _refresh_list(keep_id: String) -> void:
	GameMaps.reload_mods()
	for child: Node in _list_box.get_children():
		if child != _empty_label:
			child.queue_free()
	_mod_ids.clear()
	_buttons.clear()
	for id: String in GameMaps.ids():
		if GameMaps.is_mod(id):
			_mod_ids.append(id)
	_empty_label.visible = _mod_ids.is_empty()
	for id: String in _mod_ids:
		var button := Button.new()
		button.name = "ModButton_" + id
		button.text = GameMaps.display_name(id)
		button.custom_minimum_size = Vector2(0.0, 42.0)
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = "by %s" % GameMaps.author_of(id)
		MenuStyle.style_button(button, MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), 19)
		button.pressed.connect(_select.bind(id))
		button.focus_entered.connect(_select.bind(id))
		_list_box.add_child(button)
		_buttons[id] = button
	var target := keep_id
	if target == "" or not _buttons.has(target):
		target = _mod_ids[0] if not _mod_ids.is_empty() else ""
	_select(target)
	_focus_selected.call_deferred()


func _select(id: String) -> void:
	if id != _selected:
		_status_label.text = "Mods folder: " + GameMaps.user_mods_dir()
		_status_label.add_theme_color_override("font_color", MenuStyle.ICE)
	_selected = id
	var has_mod := id != "" and _buttons.has(id)
	_play_button.disabled = not has_mod or not GameMaps.supports_mode(id, GameModes.ARENA)
	_export_button.disabled = not has_mod or not GameMaps.can_export(id)
	_export_button.tooltip_text = "No mod selected."
	if not has_mod:
		_name_label.text = "NO MODS LOADED"
		_author_label.text = ""
		_desc_label.text = "Copy the example mod in res://mods to a new folder, edit map.gd and build your scene, then press Export .pck. Shared .pck files go in the mods folder."
		_modes_label.text = ""
		_source_label.text = ""
		_preview_rect.visible = false
		_preview_rect.texture = null
		_no_preview_label.visible = false
		return
	var config := GameMaps.get_map(id)
	_name_label.text = GameMaps.display_name(id)
	_author_label.text = "BY " + GameMaps.author_of(id).to_upper()
	_desc_label.text = GameMaps.description_of(id)
	var modes: Array[String] = GameMaps.modes_for_map(id)
	var mode_names: PackedStringArray = []
	for mode_id: String in modes:
		mode_names.append(GameModes.display_name(mode_id))
	_modes_label.text = "MODES:  " + ("  •  ".join(mode_names).to_upper() if not mode_names.is_empty() else "NONE (add the right entities to the scene)")
	var source := GameMaps.source_of(id)
	if source == "project":
		_source_label.text = "PROJECT MOD  •  res://mods/" + str(config.get("folder_name", id))
	elif source == "pck":
		_source_label.text = "SHARED .pck  •  " + str(config.get("pck_path", ""))
	else:
		_source_label.text = "USER FOLDER MOD"
	var texture := GameMaps.preview_texture(id)
	_preview_rect.texture = texture
	_preview_rect.visible = texture != null
	_no_preview_label.visible = texture == null
	if not _play_button.disabled:
		_play_button.tooltip_text = "Play solo Arena Survival on this mod map."
	else:
		_play_button.tooltip_text = "This mod has no Arena Survival mode (the scene needs at least one FfaSpawn)."
	var export_reason := GameMaps.export_block_reason(id)
	if GameMaps.is_web():
		_export_button.disabled = true
		_export_button.tooltip_text = "Exporting mods is not available in the web version."
		_open_button.disabled = true
		_open_button.tooltip_text = "Mods folders are not available in the web version."
	elif export_reason != "":
		_export_button.tooltip_text = export_reason
	else:
		_export_button.tooltip_text = "Pack this mod into a .pck file in the mods folder to share it."


func _focus_selected() -> void:
	if not is_inside_tree():
		return
	var button := _buttons.get(_selected) as Button
	if button != null:
		button.grab_focus()
		return
	if _back_button != null:
		_back_button.grab_focus()


# -- Actions ------------------------------------------------------------------

func _on_play_pressed() -> void:
	if _chosen or _selected == "" or _play_button.disabled:
		return
	_chosen = true
	play_requested.emit(_selected, GameModes.ARENA)


func _on_export_pressed() -> void:
	if _selected == "" or _export_button.disabled:
		return
	if GameMaps.is_web():
		_status_label.add_theme_color_override("font_color", MenuStyle.ROSE)
		_status_label.text = "Exporting mods is not available in the web version."
		return
	var result := GameMaps.export_mod_pck(_selected)
	if bool(result.get("ok", false)):
		_status_label.add_theme_color_override("font_color", MenuStyle.SUNNY)
		_status_label.text = "Exported %d files to %s" % [int(result.get("files", 0)), str(result.get("path", ""))]
		_refresh_list(_selected)
	else:
		_status_label.add_theme_color_override("font_color", MenuStyle.ROSE)
		_status_label.text = str(result.get("error", "Export failed."))


func _on_open_folder_pressed() -> void:
	if GameMaps.is_web():
		_status_label.add_theme_color_override("font_color", MenuStyle.ROSE)
		_status_label.text = "Mods folders are not available in the web version."
		return
	GameMaps.open_user_mods_folder()
	_status_label.add_theme_color_override("font_color", MenuStyle.ICE)
	_status_label.text = "Mods folder: " + GameMaps.user_mods_dir()


func _cancel() -> void:
	if _chosen:
		return
	_chosen = true
	# Hiding emits the native CanvasItem "hidden" signal.
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if _chosen:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_cancel()
