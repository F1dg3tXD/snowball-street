class_name ReplaysMenu
extends Control
## Replays library opened from the main menu.
##
## Lists the replay Resources in the user folder under "replays"
## (user://replays -> <user data>/replays). Expired files (older than 30 days)
## are deleted when the list opens. Each replay shows its map, mode, date,
## duration, result and auto-generated highlights. From here the player can:
##   - Watch Replay: open the Overwatch-style replay viewer
##   - Save Replay Copy: copy the replay file to a folder they choose (desktop)
##     or download the file (web), so the copy never expires
##   - Delete Replay
##   - Open Replays Folder (desktop only)
## Built as a main-menu sub-menu: hide() closes it back to the main menu.
## Fully traversable with controller inputs through MenuInput.

var _replays: Array[Dictionary] = []
var _selected_path := ""
var _selected_data: ReplayData = null
var _chosen := false
var _rows: Array[Button] = []
var _list_box: VBoxContainer
var _empty_label: Label
var _status_label: Label
var _detail_title: Label
var _detail_meta: Label
var _detail_highlights: Label
var _detail_note: Label
var _watch_button: Button
var _save_button: Button
var _delete_button: Button
var _open_folder_button: Button
var _back_button: Button
var _file_dialog: FileDialog
var _nav: MenuInput


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().auto_accept_quit = true
	Game.mode = Game.Mode.SOLO

	MenuBackdrop.create(self, 2)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.03, 0.07, 0.17, 0.70)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	move_child(dim, 1)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build()
	_build_file_dialog()
	_nav = MenuInput.new()
	_nav.name = "ReplaysNav"
	add_child(_nav)
	_nav.get_ring = func() -> Array: return _ring_controls()
	_nav.on_back = Callable(self, "_cancel")
	_nav.set_enabled(true)
	_refresh_list()


func _ring_controls() -> Array:
	var out: Array = []
	for b: Button in _rows:
		out.append(b)
	out.append_array([_watch_button, _save_button, _delete_button])
	if _open_folder_button.visible:
		out.append(_open_folder_button)
	out.append(_back_button)
	return out


func _build() -> void:
	var root_margin := MarginContainer.new()
	add_child(root_margin)
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 44)
	root_margin.add_theme_constant_override("margin_right", 44)
	root_margin.add_theme_constant_override("margin_top", 10)
	root_margin.add_theme_constant_override("margin_bottom", 8)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	root_margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var title := MenuStyle.label("REPLAYS", 36, MenuStyle.WHITE, Color("1d4fae"), 9)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)
	_back_button = MenuStyle.button("Back to Menu", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(190.0, 38.0), 17)
	_back_button.name = "BackToMenuButton"
	_back_button.pressed.connect(_on_back_pressed)
	header.add_child(_back_button)

	var panel := MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 26)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(panel)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	panel.add_child(MenuStyle.margin(body, 22, 10))

	# Left: replay list.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.custom_minimum_size = Vector2(430.0, 0.0)
	body.add_child(left)
	left.add_child(MenuStyle.label("SAVED REPLAYS", 21, MenuStyle.SUNNY, MenuStyle.NAVY, 5))
	var expiry_note := MenuStyle.label("Replays expire and are deleted automatically after 30 days. Use Save Replay Copy to keep one.", 13, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	expiry_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	expiry_note.custom_minimum_size = Vector2(430.0, 0.0)
	left.add_child(expiry_note)
	var list_panel := MenuStyle.panel(Color(0.07, 0.14, 0.31, 0.82), Color(0.62, 0.85, 1.0, 0.25), 2, 14, 0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.custom_minimum_size = Vector2(0.0, 200.0)
	left.add_child(list_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_child(MenuStyle.margin(scroll, 8, 8))
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)
	_empty_label = MenuStyle.label("No replays yet.\nFinish a solo run or a multiplayer match and its replay is saved here automatically.", 17, MenuStyle.ICE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size = Vector2(360.0, 0.0)
	_empty_label.visible = false
	_list_box.add_child(_empty_label)

	# Right: details + actions.
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_detail_title = MenuStyle.label("NO REPLAY SELECTED", 24, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	_detail_title.name = "ReplayTitleLabel"
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.custom_minimum_size = Vector2(0.0, 30.0)
	right.add_child(_detail_title)
	_detail_meta = MenuStyle.label("", 16, MenuStyle.ICE, MenuStyle.NAVY, 4)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_detail_meta)
	var highlights_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 14, 0)
	highlights_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(highlights_panel)
	_detail_highlights = MenuStyle.label("", 15, MenuStyle.WHITE, MenuStyle.NAVY, 4)
	_detail_highlights.name = "ReplayHighlightsLabel"
	_detail_highlights.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_highlights.custom_minimum_size = Vector2(0.0, 96.0)
	highlights_panel.add_child(MenuStyle.margin(_detail_highlights, 12, 8))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(actions)
	_watch_button = MenuStyle.button("Watch Replay", MenuStyle.SUNNY, Color(0.15, 0.36, 0.74, 0.96), Vector2(180.0, 40.0), 18)
	_watch_button.name = "WatchReplayButton"
	_watch_button.pressed.connect(_on_watch_pressed)
	actions.add_child(_watch_button)
	_save_button = MenuStyle.button("Save Replay Copy", Color("2ec4b6"), Color(0.08, 0.42, 0.40, 0.96), Vector2(200.0, 40.0), 18)
	_save_button.name = "SaveReplayCopyButton"
	_save_button.pressed.connect(_on_save_copy_pressed)
	actions.add_child(_save_button)
	_delete_button = MenuStyle.button("Delete", MenuStyle.ROSE, Color(0.24, 0.11, 0.19, 0.95), Vector2(100.0, 40.0), 18)
	_delete_button.pressed.connect(_on_delete_pressed)
	actions.add_child(_delete_button)

	_detail_note = MenuStyle.label("", 13, MenuStyle.SOFT, MenuStyle.NAVY, 3)
	_detail_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_detail_note)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	page.add_child(footer)
	_status_label = MenuStyle.label("", 15, MenuStyle.SUNNY, MenuStyle.NAVY, 4)
	_status_label.name = "ReplaysStatusLabel"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	footer.add_child(_status_label)
	_open_folder_button = MenuStyle.button("Open Replays Folder", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(230.0, 38.0), 16)
	_open_folder_button.name = "OpenReplaysFolderButton"
	_open_folder_button.pressed.connect(_on_open_folder_pressed)
	footer.add_child(_open_folder_button)
	if OS.has_feature("web") and not ReplayStore.dir_override.begins_with("/"):
		_open_folder_button.visible = false
	var hint := MenuStyle.label("D-pad: move    •    A / Enter: confirm    •    B / Esc: back", 14, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
	hint.name = "HintLabel"
	page.add_child(hint)


func _build_file_dialog() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.name = "SaveReplayCopyDialog"
	_file_dialog.title = "Save Replay Copy"
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.filters = PackedStringArray(["*.res ; Snowball Street replay (*.res)"])
	_file_dialog.use_native_dialog = false
	_file_dialog.min_size = Vector2i(900, 600)
	_file_dialog.file_selected.connect(_on_save_path_chosen)
	_file_dialog.canceled.connect(_on_save_dialog_canceled)
	add_child(_file_dialog)
	# Pad B / Esc on the open dialog close it and keep the menu open.
	DialogBack.attach(_file_dialog, Callable(self, "_close_save_dialog"))


# -- List / selection ----------------------------------------------------------

func _refresh_list(keep_path: String = "") -> void:
	var removed := ReplayStore.purge_expired()
	_replays = ReplayStore.list_replays()
	for child: Node in _list_box.get_children():
		if child != _empty_label:
			_list_box.remove_child(child)
			child.queue_free()
	_rows.clear()
	for entry_variant: Variant in _replays:
		var entry: Dictionary = entry_variant
		var path := str(entry.get("path", ""))
		var data := ReplayStore.load_replay(path)
		var label := str(entry.get("file", "replay.res"))
		if data != null:
			var map_title := data.map_name if data.map_name != "" else GameMaps.display_name(data.map_id)
			label = "%s  •  %s\n%s  •  %.1fs  •  %s" % [map_title, GameModes.display_name(data.game_mode), Time.get_datetime_string_from_unix_time(data.created_unix, true), data.duration, "MP" if data.is_multiplayer else "Solo"]
			entry["data"] = data
		var row := Button.new()
		row.name = "ReplayRow"
		row.text = label
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(0.0, 52.0)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuStyle.style_button(row, MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.92), 16)
		row.pressed.connect(_select_by_path.bind(path))
		_list_box.add_child(row)
		_rows.append(row)
	_empty_label.visible = _replays.is_empty()
	if _replays.is_empty():
		_selected_path = ""
		_selected_data = null
		_show_details(null)
		_update_buttons()
		_focus_first.call_deferred()
		return
	var wanted := keep_path if keep_path != "" else _selected_path
	if wanted == "" or not _has_path(wanted):
		wanted = str(_replays[0].get("path", ""))
	_select_by_path(wanted)
	if removed > 0:
		_set_status("%d expired replay%s removed (older than 30 days)." % [removed, "" if removed == 1 else "s"])


func _has_path(path: String) -> bool:
	for entry_variant: Variant in _replays:
		if str((entry_variant as Dictionary).get("path", "")) == path:
			return true
	return false


func _data_for_path(path: String) -> ReplayData:
	for entry_variant: Variant in _replays:
		var entry: Dictionary = entry_variant
		if str(entry.get("path", "")) == path:
			if entry.has("data") and entry["data"] is ReplayData:
				return entry["data"] as ReplayData
			return ReplayStore.load_replay(path)
	return null


func _select_by_path(path: String) -> void:
	if path == "" or not _has_path(path):
		return
	_selected_path = path
	_selected_data = _data_for_path(path)
	_show_details(_selected_data)
	_update_buttons()
	var idx := _index_of_row(path)
	if idx >= 0 and idx < _rows.size() and is_inside_tree():
		_rows[idx].grab_focus.call_deferred()


func _index_of_row(path: String) -> int:
	for i in _replays.size():
		if str((_replays[i] as Dictionary).get("path", "")) == path:
			return i
	return -1


func _show_details(data: ReplayData) -> void:
	if data == null:
		_detail_title.text = "NO REPLAY SELECTED"
		_detail_meta.text = ""
		_detail_highlights.text = ""
		_detail_note.text = ""
		return
	var map_title := data.map_name if data.map_name != "" else GameMaps.display_name(data.map_id)
	_detail_title.text = "%s  •  %s" % [map_title.to_upper(), GameModes.display_name(data.game_mode).to_upper()]
	var result := data.result_title
	var lines: Array[String] = []
	lines.append("Recorded: %s" % Time.get_datetime_string_from_unix_time(data.created_unix, true))
	lines.append("Duration: %.1f s    Players: %d    %s" % [data.duration, maxi(1, data.players.size()), "Multiplayer" if data.is_multiplayer else "Solo"])
	if result != "":
		lines.append("Result: %s%s" % [result, ("  •  " + data.result_detail) if data.result_detail != "" else ""])
	lines.append("Auto-deletes: %s (30 days after recording)" % Time.get_datetime_string_from_unix_time(data.expires_unix, true))
	_detail_meta.text = "\n".join(PackedStringArray(lines))
	var hl_lines: Array[String] = ["HIGHLIGHTS (auto-generated, render up to 1080p 60 fps):"]
	var highlights: Array = data.highlights
	if highlights.is_empty():
		hl_lines.append("No highlights stored in this replay.")
	for i in highlights.size():
		var h: Dictionary = highlights[i]
		hl_lines.append("%d. %s — %s  (%s - %s, %.1f s)" % [i + 1, str(h.get("title", "HIGHLIGHT")), str(h.get("focus_name", "Player")), _fmt(float(h.get("start", 0.0))), _fmt(float(h.get("end", 0.0))), float(h.get("end", 0.0)) - float(h.get("start", 0.0))])
	_detail_highlights.text = "\n".join(PackedStringArray(hl_lines))
	if OS.has_feature("web"):
		_detail_note.text = "Web version: use Save Replay Copy to download this replay file. Video rendering is not available on the web."
	else:
		_detail_note.text = "Replay file: %s\nSave Replay Copy keeps a copy in a folder you choose, so it will not be deleted after 30 days." % str(_selected_path)


func _fmt(seconds: float) -> String:
	var whole := maxi(0, int(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]


func _update_buttons() -> void:
	var has := _selected_data != null and _selected_path != ""
	_watch_button.disabled = not has
	_save_button.disabled = not has
	_delete_button.disabled = not has


func _focus_first() -> void:
	if not is_inside_tree():
		return
	if not _rows.is_empty():
		var idx := _index_of_row(_selected_path)
		_rows[idx if idx >= 0 else 0].grab_focus()
	else:
		_back_button.grab_focus()


func _set_status(text: String, is_error: bool = false) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", MenuStyle.ROSE if is_error else MenuStyle.SUNNY)


# -- Actions -------------------------------------------------------------------

func _on_watch_pressed() -> void:
	if _selected_path == "" or _selected_data == null or _chosen:
		return
	_chosen = true
	_nav.set_enabled(false)
	Game.goto_replay_viewer(_selected_path)


func _on_save_copy_pressed() -> void:
	if _selected_path == "" or _selected_data == null:
		return
	if OS.has_feature("web"):
		var bytes := ReplayStore.export_bytes_to_path(_selected_path)
		if bytes.is_empty():
			_set_status("Could not read the replay file.", true)
			return
		var fname := ReplayStore.default_export_name(_selected_data, "")
		JavaScriptBridge.download_buffer(bytes, fname, "application/octet-stream")
		_set_status("Downloading %s..." % fname)
		return
	_file_dialog.current_file = ReplayStore.default_export_name(_selected_data, _selected_path)
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs != "":
		_file_dialog.current_dir = docs
	_nav.set_enabled(false)
	_file_dialog.popup_centered(Vector2i(920, 600))


func _on_save_path_chosen(path: String) -> void:
	_nav.set_enabled(true)
	if _selected_path == "":
		return
	var result := ReplayStore.copy_replay(_selected_path, path)
	if bool(result.get("ok", false)):
		_set_status("Saved a copy to %s (it will not expire)." % str(result.get("path", path)))
	else:
		_set_status("Save failed: %s" % str(result.get("error", "Unknown error")), true)
	if _save_button != null and is_inside_tree():
		_save_button.grab_focus.call_deferred()


func _on_save_dialog_canceled() -> void:
	_nav.set_enabled(true)
	if _save_button != null and is_inside_tree():
		_save_button.grab_focus.call_deferred()


func _close_save_dialog() -> void:
	if _file_dialog != null and _file_dialog.visible:
		_file_dialog.hide()
	_on_save_dialog_canceled()


func _on_delete_pressed() -> void:
	if _selected_path == "" or _selected_data == null:
		return
	var deleted_path := _selected_path
	if ReplayStore.delete_replay(deleted_path):
		_set_status("Replay deleted.")
		_selected_path = ""
		_refresh_list()
	else:
		_set_status("Could not delete the replay file.", true)


func _on_open_folder_pressed() -> void:
	var dir_path := ReplayStore.replays_dir_absolute()
	ReplayStore.ensure_dir(ReplayStore.replays_dir())
	OS.shell_open(dir_path)
	_set_status("Replays folder: " + dir_path)


func _on_back_pressed() -> void:
	_nav.set_enabled(false)
	_cancel()


func _cancel() -> void:
	if _chosen:
		return
	_chosen = true
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if _chosen or (_file_dialog != null and _file_dialog.visible):
		# While the Save Replay Copy dialog is open, DialogBack closes it on
		# pad B / Esc; nothing else in the menu reacts.
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


# -- Tests / helpers -----------------------------------------------------------

func selected_path() -> String:
	return _selected_path


func selected_data() -> ReplayData:
	return _selected_data


func row_count() -> int:
	return _rows.size()


func select_path(path: String) -> void:
	_select_by_path(path)


func refresh_now() -> void:
	_refresh_list()


func save_copy_to(path: String) -> void:
	_on_save_path_chosen(path)
