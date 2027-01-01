extends SceneTree
## Headless checks for the Godot XMB save system (PSP-style menu, device
## prompts, fade-in / music fade, layer contract, user://saves storage, pending
## save helpers).
## Run: godot --headless --path . -s tests/xmb_check.gd

var _checks := 0
var _fails := 0


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("XMB_CHECK FAIL ", msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var xmb: Node = root.get_node_or_null("XMBSave")
	check(xmb != null, "XMBSave autoload is present")
	if xmb == null:
		_finish()
		return

	# -- Layer contract -------------------------------------------------------
	check(int(xmb.GAME_UI_LAYER) == 16, "GAME_UI_LAYER is the dedicated game UI layer (16)")
	check(int(xmb.XMB_MENU_LAYER) == 200 and int(xmb.XMB_MENU_LAYER) != int(xmb.GAME_UI_LAYER), "XMB menu layer is separate from the game UI layer")
	check(str(xmb._manager.SAVE_DIR) == "user://saves/", "saves live in user://saves/")
	check(ProjectSettings.globalize_path("user://saves/").ends_with("saves/"), "user://saves/ maps to the user folder saves directory")

	# -- Scenes load with no missing theme / ext resources ---------------------
	for path: String in [
		"res://addons/godot_xmb/scenes/save_menu.tscn",
		"res://addons/godot_xmb/scenes/save_entry.tscn",
		"res://addons/godot_xmb/scenes/autosave_prompt.tscn",
	]:
		var packed := load(path) as PackedScene
		check(packed != null, "scene loads: " + path)

	# -- Real device prompts ----------------------------------------------------
	var icons: Node = root.get_node_or_null("InputIcons")
	check(icons != null, "InputIcons autoload is present")
	if icons != null:
		icons.call("set_pad_for_tests", false)
	var prompt_probe = load("res://addons/godot_xmb/scenes/save_menu.tscn").instantiate()
	root.add_child(prompt_probe)
	await process_frame
	prompt_probe.refresh()
	var kb_items: Array = prompt_probe.prompt_items()
	check(kb_items.size() == 3, "keyboard shows 3 browse prompts")
	check(str(kb_items[0].get("device", "")) == "keyboard" and str(kb_items[0].get("icon", "x")) == "" and str(kb_items[0].get("key", "")) == "\u2191\u2193", "keyboard browse prompt is an up/down arrow key cap (%s)" % str(kb_items[0].get("key", "")))
	check(str(kb_items[1].get("action", "")) == "button_a" and str(kb_items[1].get("key", "")) == "Enter" and str(kb_items[1].get("text", "")) == "Select", "keyboard confirm prompt is the Enter key cap")
	check(str(kb_items[2].get("action", "")) == "button_b" and str(kb_items[2].get("key", "")) == "Esc" and str(kb_items[2].get("text", "")) == "Back", "keyboard back prompt is the Esc key cap")
	check(not prompt_probe.prompt_text().contains("Delete") and not prompt_probe.prompt_text().contains("Copy"), "browse prompts have no fake triangle/square actions")
	if icons != null:
		# Xbox prompts.
		var prev_layout := ControllerLayout.get_layout()
		icons.call("set_pad_for_tests", true)
		ControllerLayout.set_layout("xbox")
		icons.call("set_pad_for_tests", true)
		await process_frame
		var xb_items: Array = prompt_probe.prompt_items()
		check(str(xb_items[0].get("device", "")) == "xbox" and str(xb_items[0].get("icon", "")).contains("xbox_dpad_vertical") and ResourceLoader.exists(str(xb_items[0].get("icon", ""))), "Xbox browse prompt uses the Xbox d-pad icon (%s)" % str(xb_items[0].get("icon", "")))
		check(str(xb_items[1].get("icon", "")).contains("xbox_button_a") and str(xb_items[1].get("key", "")) == "A" and str(xb_items[1].get("text", "")) == "Select", "Xbox confirm prompt uses the Xbox A icon")
		check(str(xb_items[2].get("icon", "")).contains("xbox_button_b") and str(xb_items[2].get("key", "")) == "B" and str(xb_items[2].get("text", "")) == "Back", "Xbox back prompt uses the Xbox B icon")
		check(not str(xb_items[1].get("icon", "")).contains("xbox_button_b") and not str(xb_items[2].get("icon", "")).contains("xbox_button_a"), "Xbox A/B prompts are not swapped")
		# Nintendo prompts.
		ControllerLayout.set_layout("nintendo")
		icons.call("set_pad_for_tests", true)
		await process_frame
		var sw_items: Array = prompt_probe.prompt_items()
		check(str(sw_items[0].get("device", "")) == "switch" and str(sw_items[0].get("icon", "")).contains("switch_dpad_vertical") and ResourceLoader.exists(str(sw_items[0].get("icon", ""))), "Switch browse prompt uses the Switch d-pad icon (%s)" % str(sw_items[0].get("icon", "")))
		check(str(sw_items[1].get("icon", "")).contains("switch_button_a") and str(sw_items[1].get("key", "")) == "A", "Switch confirm prompt uses the Switch A icon")
		check(str(sw_items[2].get("icon", "")).contains("switch_button_b") and str(sw_items[2].get("key", "")) == "B", "Switch back prompt uses the Switch B icon")
		check(str(sw_items[1].get("icon", "")) != str(xb_items[1].get("icon", "")), "Xbox and Switch prompts differ for the same action")
		check(prompt_probe.prompt_bar()._textures.size() >= 3, "prompt bar loads the pad icon textures")
		# Back to keyboard prompts.
		icons.call("set_pad_for_tests", false)
		await process_frame
		var kb_again: Array = prompt_probe.prompt_items()
		check(str(kb_again[1].get("device", "")) == "keyboard" and str(kb_again[1].get("key", "")) == "Enter" and str(kb_again[1].get("icon", "x")) == "", "switching back to keyboard restores key caps")
		ControllerLayout.set_layout(prev_layout)
		icons.call("set_pad_for_tests", false)
	prompt_probe.queue_free()
	await process_frame

	# -- Menus mount in every mode and show the real device prompts -------------
	for mode_i: int in [xmb.MenuMode.LOAD, xmb.MenuMode.SAVE, xmb.MenuMode.CREATE]:
		var menu = load("res://addons/godot_xmb/scenes/save_menu.tscn").instantiate()
		menu.mode = mode_i
		root.add_child(menu)
		await process_frame
		await process_frame
		check(menu is CanvasLayer and int((menu as CanvasLayer).layer) == 200, "save menu mounts on layer 200 (mode %d)" % mode_i)
		check(menu.entries.size() == int(xmb.MAX_SAVE_SLOTS), "save menu fills %d slots (mode %d)" % [int(xmb.MAX_SAVE_SLOTS), mode_i])
		var browse_prompts: String = menu.prompt_text()
		check(browse_prompts.contains("Browse") and browse_prompts.contains("Select") and browse_prompts.contains("Back"), "browse prompts list Browse/Select/Back (mode %d): %s" % [mode_i, browse_prompts])
		var browse_items: Array = menu.prompt_items()
		check(browse_items.size() == 3 and str(browse_items[0].get("action", "")) == "dpad_vertical" and str(browse_items[1].get("action", "")) == "button_a" and str(browse_items[2].get("action", "")) == "button_b", "browse prompts are d-pad/A/B actions (mode %d)" % mode_i)
		check(str(browse_items[1].get("key", "")) == "Enter" and str(browse_items[2].get("key", "")) == "Esc" and str(browse_items[0].get("key", "")) == "\u2191\u2193", "keyboard key caps are arrows/Enter/Esc (mode %d)" % mode_i)
		var legacy_hits := 0
		for it: Dictionary in browse_items:
			if str(it.get("button", "")) in ["cross", "circle", "triangle", "square"]:
				legacy_hits += 1
		check(legacy_hits == 0, "no PlayStation glyph names in prompt items (mode %d)" % mode_i)
		check(menu.prompt_bar() != null and menu.prompt_bar().font != null, "prompt bar has the XMB font (mode %d)" % mode_i)
		check(menu.find_child("XmbBackdrop", true, false) != null, "XMB wave backdrop exists (mode %d)" % mode_i)
		check(menu.find_child("DetailPanel", true, false) != null and menu.find_child("DetailIcon", true, false) != null, "save details preview panel exists (mode %d)" % mode_i)
		check(menu.find_child("ClockLabel", true, false) != null and menu._clock_label.text.length() == 5, "clock label shows HH:MM (mode %d)" % mode_i)
		check(menu._detail_slot.text.begins_with("SLOT 01"), "details panel shows the selected slot number (mode %d)" % mode_i)

		var first = menu.entries[0]
		var opened: bool = menu.confirm()
		check(opened == (not first.is_disabled), "confirm opens an enabled slot and ignores an empty LOAD slot (mode %d)" % mode_i)
		if opened:
			await process_frame
			check(menu.ui_state == 1, "confirm enters SLOT_SELECTED (mode %d)" % mode_i)
			var expected_label: String = "Load" if mode_i == xmb.MenuMode.LOAD else ("Create" if first.save_id == "" else "Overwrite")
			check(menu.confirm_save.text == expected_label, "confirm button text is %s (mode %d)" % [expected_label, mode_i])
			var slot_prompts: String = menu.prompt_text()
			check(slot_prompts.contains("Choose") and slot_prompts.contains(expected_label) and slot_prompts.contains("Back"), "slot prompts show Choose/%s/Back (mode %d): %s" % [expected_label, mode_i, slot_prompts])
			check(not slot_prompts.contains("Delete") and not slot_prompts.contains("Copy"), "slot prompts have no fake triangle/square actions (mode %d)" % mode_i)
			check(menu.prompt_items().size() == 3, "slot prompt count is Choose/Confirm/Back (mode %d)" % mode_i)
			var slot_items: Array = menu.prompt_items()
			check(str(slot_items[0].get("action", "")) == "dpad_horizontal" and str(slot_items[1].get("text", "")) == expected_label and str(slot_items[2].get("action", "")) == "button_b", "slot prompts use horizontal d-pad and A/B (mode %d)" % mode_i)
			menu.exit_slot_selected()
			await process_frame
			check(menu.ui_state == 0 and menu.prompt_text().contains("Select"), "back returns to BROWSE prompts (mode %d)" % mode_i)
			check(not menu.on_slot_selected.visible, "action bar hides after leaving the slot (mode %d)" % mode_i)
		root.remove_child(menu)
		menu.queue_free()
		await process_frame

	# -- Fade-in and Music bus fade --------------------------------------------
	var music_bus := AudioServer.get_bus_index("Music")
	check(music_bus >= 0, "Music bus exists")
	var music_original_db := AudioServer.get_bus_volume_db(music_bus) if music_bus >= 0 else 0.0
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, -4.0)
	var fade_menu = load("res://addons/godot_xmb/scenes/save_menu.tscn").instantiate()
	root.add_child(fade_menu)
	await process_frame
	check(fade_menu._music_faded, "opening the menu starts the Music bus fade")
	var alpha_start: float = fade_menu.root_control.modulate.a
	check(alpha_start < 0.99, "save menu fades in from transparent (alpha %.2f)" % alpha_start)
	await create_timer(0.5).timeout
	check(fade_menu.root_control.modulate.a > 0.99, "save menu reaches full opacity after the fade (alpha %.2f)" % fade_menu.root_control.modulate.a)
	if music_bus >= 0:
		var open_db := AudioServer.get_bus_volume_db(music_bus)
		check(open_db < -40.0 and open_db <= -4.0, "Music bus lerps toward silence while the menu is open (%.1f dB)" % open_db)
		check(absf(open_db - (-80.0)) < 0.5, "Music bus reaches the silence target (%.1f dB)" % open_db)
	fade_menu.close_menu()
	await process_frame
	await process_frame
	check(not is_instance_valid(fade_menu), "close_menu frees the menu")
	if music_bus >= 0:
		check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), -4.0), "closing the menu restores the Music bus volume (%.1f dB)" % AudioServer.get_bus_volume_db(music_bus))

	# -- Open/close API --------------------------------------------------------
	for opener: String in ["open_load_menu", "open_save_menu", "open_create_menu"]:
		if music_bus >= 0:
			AudioServer.set_bus_volume_db(music_bus, -6.0)
		if opener == "open_create_menu":
			xmb.call(opener, "res://main.tscn")
		else:
			xmb.call(opener)
		await process_frame
		check(xmb.is_menu_open(), "%s mounts a save menu" % opener)
		if music_bus >= 0:
			check(AudioServer.get_bus_volume_db(music_bus) < -6.0, "%s fades the Music bus down" % opener)
		xmb.close_all_menus()
		await process_frame
		await process_frame
		check(not xmb.is_menu_open(), "%s menu closes again" % opener)
		if music_bus >= 0:
			check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), -6.0), "%s restores the Music bus on close (%.1f dB)" % [opener, AudioServer.get_bus_volume_db(music_bus)])
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, music_original_db)

	# -- Adapter + save file pipeline -----------------------------------------
	var adapter := XmbTestAdapter.new()
	root.add_child(adapter)
	xmb.register_save_adapter(adapter, "capture_save_state", "apply_save_state")
	var test_id := "xmb_check_%d" % Time.get_ticks_msec()
	var saved: bool = xmb.save_to_slot(test_id, {"save_type": "manual"})
	check(saved, "save_to_slot writes a save")
	var slot_dir := ProjectSettings.globalize_path("user://saves/" + test_id)
	check(DirAccess.dir_exists_absolute(slot_dir), "save folder is created under user://saves/")
	check(FileAccess.file_exists("user://saves/" + test_id + "/meta.json"), "save has meta.json")
	check(FileAccess.file_exists("user://saves/" + test_id + "/data.save"), "save has data.save")
	var meta: Dictionary = xmb._manager.load_save_meta(test_id)
	check(str(meta.get("id", "")) == test_id and str(meta.get("save_type", "")) == "manual", "meta.json records id and save_type")
	check(str(meta.get("game_title", "")) == xmb.get_project_title(), "meta.json records the project title")
	var payload: Dictionary = xmb._manager.load_game(test_id)
	var state: Dictionary = payload.get("state", {}) as Dictionary
	check(int(state.get("hearts", 0)) == 3 and int(state.get("seed", 0)) == 4242 and str(state.get("game_mode", "")) == "dungeon", "data.save stores the adapter state")
	check(FileAccess.file_exists("user://saves/" + test_id + "/icon.png") == false, "headless save has no icon.png (no viewport capture in headless)")

	# -- Save menu overwrite path (hide UI -> wait frames -> write) -------------
	var save_menu = load("res://addons/godot_xmb/scenes/save_menu.tscn").instantiate()
	save_menu.mode = xmb.MenuMode.SAVE
	root.add_child(save_menu)
	await process_frame
	await process_frame
	var target_entry = null
	for entry in save_menu.entries:
		if str(entry.save_id) == test_id:
			target_entry = entry
			break
	check(target_entry != null, "fresh save shows up in the save menu slot list")
	if target_entry != null:
		save_menu.enter_slot_selected(target_entry)
		await process_frame
		check(save_menu.confirm_save.text == "Overwrite", "existing slot offers Overwrite")
		adapter.hearts = 4
		save_menu._on_confirm_save_pressed()
		for i in 6:
			await process_frame
		var overwritten: Dictionary = xmb._manager.load_game(test_id)
		var state2: Dictionary = overwritten.get("state", {}) as Dictionary
		check(int(state2.get("hearts", 0)) == 4, "Overwrite re-captures the adapter state")
		check(not is_instance_valid(save_menu) or save_menu.is_queued_for_deletion(), "save menu closes after a successful overwrite")

	# -- Pending save helpers --------------------------------------------------
	xmb._pending_loaded_save = {"id": "pending_test", "state": {"seed": 777, "game_mode": "dungeon", "saved_house": 1}}
	check(xmb.has_pending_save(), "has_pending_save sees a pending payload")
	var peek: Dictionary = xmb.peek_pending_save()
	check(int((peek.get("state", {}) as Dictionary).get("seed", 0)) == 777, "peek_pending_save returns the payload")
	check(xmb.has_pending_save(), "peek_pending_save does not consume the payload")
	var consumed: Dictionary = xmb.consume_pending_save()
	check(str(consumed.get("id", "")) == "pending_test" and not xmb.has_pending_save(), "consume_pending_save returns and clears the payload")

	# -- Thumbnail capture hides the game UI layer and XMB menus ----------------
	var game_ui := CanvasLayer.new()
	game_ui.name = "XmbTestGameUI"
	game_ui.layer = int(xmb.GAME_UI_LAYER)
	root.add_child(game_ui)
	var other_ui := CanvasLayer.new()
	other_ui.name = "XmbTestOtherUI"
	other_ui.layer = 5
	root.add_child(other_ui)
	var menu2 = load("res://addons/godot_xmb/scenes/save_menu.tscn").instantiate()
	root.add_child(menu2)
	await process_frame
	var hidden: Array = xmb.hide_for_capture()
	check(not game_ui.visible, "hide_for_capture hides CanvasLayers on the game UI layer")
	check(not menu2.visible, "hide_for_capture hides open XMB menus")
	check(other_ui.visible, "hide_for_capture leaves layers outside the game UI band (16..199) alone")
	xmb.restore_after_capture(hidden)
	check(game_ui.visible and menu2.visible, "restore_after_capture brings hidden layers back")
	check(xmb._resolve_save_icon(null) == null, "_resolve_save_icon is safe headless")
	other_ui.visible = false
	var clean_result: Variant = await xmb.run_with_clean_capture(func() -> int: return 42)
	check(int(clean_result) == 42, "run_with_clean_capture returns the work result")
	check(game_ui.visible and menu2.visible, "run_with_clean_capture restores the UI afterwards")
	other_ui.visible = true
	menu2.queue_free()
	game_ui.queue_free()
	other_ui.queue_free()
	await process_frame

	# -- Cleanup ---------------------------------------------------------------
	xmb.delete_save(test_id)
	check(not DirAccess.dir_exists_absolute(slot_dir), "delete_save removes the save folder")
	check(xmb._manager.load_save_meta(test_id).is_empty(), "deleted save meta is gone")
	xmb.unregister_save_adapter(adapter)
	adapter.queue_free()
	await process_frame

	_finish()


func _finish() -> void:
	print("XMB_CHECK checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


class XmbTestAdapter extends Node:
	var hearts := 3
	var applied: Dictionary = {}

	func capture_save_state() -> Dictionary:
		return {"hearts": hearts, "seed": 4242, "game_mode": "dungeon"}

	func apply_save_state(payload: Dictionary) -> void:
		applied = payload
