extends Node
## Windowed screenshot tour for the new menus and gameplay features. Run with:
##   DISPLAY=:0 godot --path . res://tests/visual_tour.tscn
## PNGs are saved to /tmp/snowball_shots (or $SNOWBALL_SHOT_DIR). The script
## stays as a small driver node under /root so scene changes do not free it.

func _ready() -> void:
	var driver := VisualTour.new()
	driver.name = "VisualTourDriver"
	var env_dir := OS.get_environment("SNOWBALL_SHOT_DIR")
	driver.out_dir = env_dir if env_dir != "" else "/tmp/snowball_shots"
	get_tree().root.add_child.call_deferred(driver)


class VisualTour extends Node:
	var out_dir := "/tmp/snowball_shots"
	var _index := 0
	var _fails := 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		DirAccess.make_dir_recursive_absolute(out_dir)
		_run.call_deferred()

	func _wait(seconds: float) -> void:
		await get_tree().create_timer(seconds, true).timeout

	func _frames(count: int) -> void:
		for i in count:
			await get_tree().process_frame

	func _send_key(keycode: Key, pressed: bool) -> void:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)

	func _send_pad(button: int, pressed: bool) -> void:
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)

	func _tap_key(keycode: Key) -> void:
		_send_key(keycode, true)
		await _wait(0.08)
		_send_key(keycode, false)
		await _wait(0.28)

	func _tap_pad(button: int) -> void:
		_send_pad(button, true)
		await _wait(0.08)
		_send_pad(button, false)
		await _wait(0.28)

	func _shot(label: String) -> void:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%02d_%s.png" % [out_dir, _index, label]
		_index += 1
		var err := img.save_png(path)
		print("TOUR shot ", path, " err=", err, " size=", img.get_size())

	func _expect(cond: bool, msg: String) -> void:
		if cond:
			print("TOUR ok: ", msg)
		else:
			_fails += 1
			printerr("TOUR FAIL: ", msg)

	func _wait_scene(scene_name: String, timeout: float = 14.0) -> Node:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			var cs := get_tree().current_scene
			if cs != null and cs.name == scene_name and not get_tree().paused:
				return cs
			await get_tree().process_frame
		return get_tree().current_scene

	func _wait_until(cond: Callable, timeout: float = 20.0) -> bool:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if bool(cond.call()):
				return true
			await get_tree().process_frame
		return bool(cond.call())

	func _open_picker_and_choose(menu: Node, card_id: String) -> void:
		menu.call("new_game")
		await _wait(0.6)
		var picker := menu.get_node_or_null("MapPicker")
		_expect(picker != null, "map picker open for " + card_id)
		if picker == null:
			return
		var card := picker.find_child("Card_" + card_id, true, false) as Button
		_expect(card != null, "map card exists: " + card_id)
		if card != null:
			card.pressed.emit()
		await _wait(0.4)
		await _shot("loading_" + card_id)

	func _open_pause(main: Node) -> PauseMenu:
		await _tap_key(KEY_ENTER)
		await _wait(0.1)
		return main.get("pause_menu") as PauseMenu

	func _pause_to_menu(main: Node) -> void:
		var pause: PauseMenu = await _open_pause(main)
		_expect(pause.is_open(), "pause menu open before leaving match")
		var main_btn := pause.get("_main_button") as Button
		main_btn.pressed.emit()
		await _wait(3.5)

	func _make_tour_replay() -> String:
		var now := int(Time.get_unix_time_from_system())
		var rec := ReplayRecorder.new()
		rec.begin({"created_unix": now, "replay_id": "tour_sample", "players": [
			{"peer": 1, "name": "Snow Kid", "color": 0, "team": -1, "is_local": true},
			{"peer": 2, "name": "Rival", "color": 1, "team": -1, "is_local": false},
		]})
		for i in 120:
			var t := float(i) * 0.05
			var p1 := Vector3(sin(t * 1.3) * 2.0, 0.0, -t * 1.8)
			var p2 := Vector3(cos(t * 0.9) * 2.4, 0.0, -t * 1.2 - 2.0)
			rec.tick(0.05, [
				{"pos": p1, "yaw": sin(t) * 0.6, "jump_t": 0.0, "input": ReplayData.INPUT_A if i > 30 and i < 60 else ReplayData.INPUT_RIGHT, "hearts": 5, "flags": 0, "score": i * 2},
				{"pos": p2, "yaw": PI + cos(t) * 0.5, "jump_t": 0.0, "input": ReplayData.INPUT_LEFT, "hearts": 5, "flags": 0, "score": i},
			], [])
			if i == 40:
				rec.add_event("throw", {"peer": 1, "v": p1 + Vector3(0.0, 1.0, 0.0), "v2": Vector3(0.0, 0.0, -1.0), "mode": "normal", "speed": 14.0})
			elif i == 48:
				rec.add_event("hit", {"peer": 1, "victim": 2, "v": p2 + Vector3(0.0, 1.0, 0.0), "value": 2})
			elif i == 70:
				rec.add_event("throw", {"peer": 2, "v": p2 + Vector3(0.0, 1.0, 0.0), "v2": Vector3(0.0, 0.0, 1.0), "mode": "normal", "speed": 14.0})
			elif i == 78:
				rec.add_event("hit", {"peer": 2, "victim": 1, "v": p1 + Vector3(0.0, 1.0, 0.0), "value": 1})
		var data := rec.finalize({"map_id": "street", "map_name": "Snowball Street", "game_mode": "arena", "is_multiplayer": true, "result_title": "TOUR MATCH", "winner_peer": 1, "win": true, "score": 240, "kos": 2})
		var saved := ReplayStore.save_replay(data)
		return str(saved.get("path", ""))

	func _run() -> void:
		# Keep the tour's sample replay out of the real player replays folder.
		ReplayStore.dir_override = out_dir.path_join("tour_replays")
		ReplayStore.highlights_dir_override = out_dir.path_join("tour_highlights")
		DirAccess.make_dir_recursive_absolute(ReplayStore.dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.highlights_dir_override)
		var sample_path := _make_tour_replay()
		# ---- Opening splash (main scene) -> main menu ------------------------
		get_tree().change_scene_to_file("res://menuExamples/scenes/opening/opening.tscn")
		var opening: Node = await _wait_scene("Opening", 8.0)
		_expect(opening != null and opening.name == "Opening", "game starts on the opening intro scene")
		await _wait(0.95)
		if opening != null and opening.name == "Opening":
			await _shot("opening_godot_logo")
			await _tap_key(KEY_ENTER)
			await _wait(0.35)
			await _shot("opening_webrtc_logo")
		var menu: Node = await _wait_scene("MainMenu", 12.0)
		_expect(menu != null and menu.name == "MainMenu", "opening intro leads to the main menu")
		if menu == null:
			_finish()
			return
		await _wait(1.0)
		var bg := menu.get_node_or_null("BackgroundTextureRect") as TextureRect
		_expect(bg != null and not bg.visible, "template BackgroundTextureRect is hidden")
		var battle := menu.get_node_or_null("BattleBackdrop/BattleViewport/MenuBattle")
		var kids := 0
		var swings := 0
		if battle != null:
			kids = int(battle.call("get_kid_count"))
			swings = int(battle.call("get_throw_count"))
		_expect(kids == 6, "menu battle has 6 kids (2 teams of 3): %d" % kids)
		_expect(swings > 0, "menu battle AI is throwing snowballs: %d swings" % swings)
		var new_game_btn := menu.find_child("NewGameButton", true, false) as Button
		var multi_btn := menu.find_child("MultiplayerButton", true, false) as Button
		_expect(new_game_btn != null and multi_btn != null, "Play Solo and Multiplayer buttons exist")
		menu.call("intro_done")
		await _wait(0.4)
		await _shot("main_menu")
		var replays_btn := menu.find_child("ReplaysButton", true, false) as Button
		_expect(replays_btn != null, "Replays button exists on the main menu")

		# ---- Replays library + Overwatch-style replay viewer -----------------
		if replays_btn != null:
			replays_btn.grab_focus()
			await _wait(0.25)
			replays_btn.pressed.emit()
			await _wait(0.9)
			var rm := menu.get("sub_menu") as ReplaysMenu
			_expect(rm != null and rm.is_visible_in_tree(), "Replays menu opened from the main menu")
			if rm != null:
				await _wait(0.3)
				await _shot("replays_menu")
				rm.select_path(sample_path)
				await _wait(0.4)
				_expect(rm.selected_data() != null, "Replays menu selects the tour replay")
				var folder_btn := rm.find_child("OpenReplaysFolderButton", true, false) as Button
				var rm_hint := rm.find_child("HintLabel", true, false) as Label
				_expect(folder_btn != null and folder_btn.get_global_rect().end.x <= 1280.0 and folder_btn.get_global_rect().end.y <= 720.0, "Replays menu fits 1280x720 (folder button ends at %s)" % (str(folder_btn.get_global_rect().end) if folder_btn != null else "none"))
				_expect(rm_hint != null and rm_hint.get_global_rect().end.y <= 720.0, "Replays menu hint stays on screen")
				await _shot("replays_menu_selected")
				await _tap_pad(JOY_BUTTON_B)
				await _wait(0.6)
				_expect(menu.get("sub_menu") == null, "controller B closed the Replays menu")
		Game.replay_path = sample_path
		Game.goto_replay_viewer()
		var viewer: Node = await _wait_scene("ReplayViewer", 12.0)
		_expect(viewer != null and viewer.name == "ReplayViewer", "replay viewer scene loaded")
		if viewer != null and viewer.name == "ReplayViewer":
			await _wait(1.0)
			var v_top := viewer.find_child("TopBar", true, false) as Control
			var v_hint := viewer.find_child("HintLabel", true, false) as Label
			_expect(v_top != null and v_hint != null and v_hint.get_global_rect().position.y >= v_top.get_global_rect().end.y - 1.0, "replay viewer hint sits below the top bar (%s vs %s)" % [str(v_hint.get_global_rect().position.y) if v_hint != null else "none", str(v_top.get_global_rect().end.y) if v_top != null else "none"])
			await _shot("replay_viewer")
			viewer.call("_on_play_highlight_pressed")
			await _wait(0.8)
			await _shot("replay_viewer_highlight")
			var pb := viewer.call("playback") as ReplayPlayback
			if pb != null:
				pb.set_camera_mode(ReplayPlayback.CamMode.FLY, true)
				pb.fly_snap_to_focus()
				pb.fly_move(Vector3(-0.5, 0.8, -1.4), Vector2(-1.2, 0.0), 0.35)
				await _wait(0.35)
				await _shot("replay_viewer_fly_cam")
		Game.replay_path = ""
		Game.goto_menu()
		await _wait(3.4)
		menu = get_tree().current_scene
		_expect(menu != null and menu.name == "MainMenu", "back on the main menu after watching the replay")
		if menu == null:
			_finish()
			return

		# ---- Map picker ------------------------------------------------------
		menu.call("new_game")
		await _wait(0.6)
		var picker := menu.get_node_or_null("MapPicker")
		_expect(picker != null, "map picker opened from Play Solo")
		await _shot("map_picker")
		if picker != null:
			var next_mode := picker.find_child("NextModeButton", true, false) as Button
			var prev_mode := picker.find_child("PrevModeButton", true, false) as Button
			var mode_label := picker.find_child("ModeLabel", true, false) as Label
			_expect(next_mode != null and prev_mode != null and mode_label != null, "picker has the solo mode row")
			_expect(mode_label != null and mode_label.text.contains("INFINITE RUN"), "picker solo mode starts at Infinite Run")
			if next_mode != null:
				next_mode.pressed.emit()
			await _wait(0.35)
			_expect(mode_label != null and mode_label.text.contains("ARENA SURVIVAL"), "Next Mode switches the picker to Arena Survival")
			await _shot("map_picker_arena_mode")
			if prev_mode != null:
				prev_mode.pressed.emit()
			await _wait(0.3)
			var back := picker.find_child("BackButton", true, false) as Button
			_expect(back != null, "picker has a Back button")
			if back != null:
				back.pressed.emit()
		await _wait(0.5)
		_expect(menu.get_node_or_null("MapPicker") == null, "picker closed with Back")

		# ---- Multiplayer menu + lobby ---------------------------------------
		Game.goto_multiplayer_menu()
		await _wait(0.9)
		var mp_menu := get_tree().current_scene
		_expect(mp_menu != null and mp_menu.name == "MultiplayerMenu", "multiplayer menu loaded")
		if mp_menu != null:
			var session_edit := mp_menu.find_child("JoinSessionEdit", true, false) as LineEdit
			_expect(session_edit != null and session_edit.max_length == 5, "session ID field exists")
			var turn_toggle := mp_menu.find_child("TurnToggle", true, false) as CheckButton
			_expect(turn_toggle != null, "TURN relay toggle exists")
			await _shot("multiplayer_setup")
			var user_edit := mp_menu.find_child("UsernameEdit", true, false) as LineEdit
			_expect(user_edit != null and user_edit.text == Game.username, "username field prefilled")
			var host_btn := mp_menu.find_child("HostButton", true, false) as Button
			_expect(host_btn != null, "Create Session button exists")
			if host_btn != null:
				host_btn.pressed.emit()
			var hosted := await _wait_until(func() -> bool: return Net.in_lobby and Net.is_host, 20.0)
			_expect(hosted, "Create Session opened a WebRTC lobby (session %s)" % Net.session_id)
			await _wait(0.5)
			await _shot("multiplayer_lobby")
			var session_label := mp_menu.find_child("SessionIdLabel", true, false) as Label
			_expect(session_label != null and session_label.text == Net.session_id, "lobby shows the session ID")
			var players_box := mp_menu.find_child("PlayersBox", true, false)
			_expect(players_box != null and players_box.get_child_count() == 1, "lobby roster lists the host")
			var start_btn := mp_menu.find_child("StartMatchButton", true, false) as Button
			_expect(start_btn != null and start_btn.disabled, "Start Match disabled with one player")
			var lobby_next := mp_menu.find_child("NextModeButton", true, false) as Button
			var lobby_prev := mp_menu.find_child("PrevModeButton", true, false) as Button
			var lobby_mode_label := mp_menu.find_child("LobbyModeLabel", true, false) as Label
			_expect(lobby_next != null and lobby_prev != null and lobby_mode_label != null, "lobby has the multiplayer mode row")
			_expect(lobby_mode_label != null and lobby_mode_label.text.contains("FREE FOR ALL"), "lobby mode starts at Free For All")
			if lobby_next != null:
				lobby_next.pressed.emit()
			await _wait(0.45)
			_expect(Net.mode_id == "tdm" and lobby_mode_label != null and lobby_mode_label.text.contains("TEAM DEATHMATCH"), "lobby mode switches to Team Deathmatch")
			await _shot("multiplayer_lobby_tdm")
			if lobby_prev != null:
				lobby_prev.pressed.emit()
			await _wait(0.35)
			Net.leave_game()
			await _wait(0.35)

		# ---- Back to menu, then Frozen Park solo -----------------------------
		Game.goto_menu()
		await _wait(3.4)
		menu = get_tree().current_scene
		_expect(menu != null and menu.name == "MainMenu", "back on the main menu")
		MobileControls.force_for_tests = true
		await _open_picker_and_choose(menu, "park")
		var main: Node = await _wait_scene("Main")
		_expect(main != null and main.name == "Main", "solo game scene loaded")
		if main == null:
			_finish()
			return
		_expect(str(main.get("map_id")) == "park", "park map selected")
		await _wait(0.8)
		await _shot("park_mobile_controls")
		var tour_mc := main.get("_mobile_controls") as MobileControls
		_expect(tour_mc != null and tour_mc.visible and tour_mc.is_active(), "mobile touch controls show while playing (forced mobile device)")
		MobileControls.force_for_tests = false
		if tour_mc != null:
			tour_mc.queue_free()
			main.set("_mobile_controls", null)
		await _wait(0.2)
		await _shot("park_gameplay")

		# ---- Over-the-shoulder aim (hold B) + look stick ramp ----------------
		var cam := main.get_node_or_null("MainCamera") as FollowCamera
		Input.action_press("button_b")
		await _wait(0.7)
		_expect(cam != null and cam.is_aiming_view(), "holding B enters the aim view")
		_expect(cam != null and cam.get_aim_blend() >= 0.99, "over-the-shoulder blend reaches full")
		await _shot("park_ots_aim")
		Input.action_press("dpad_right")
		await _wait(0.4)
		var speed_early: float = cam.get_look_speed() if cam != null else 0.0
		await _wait(0.5)
		var speed_late: float = cam.get_look_speed() if cam != null else 0.0
		_expect(cam != null and cam.get_look_ramp() >= 0.99, "look stick ramp full after 0.8 s hold")
		_expect(speed_late > speed_early * 1.5, "look turn speed ramps up (%.2f -> %.2f rad/s)" % [speed_early, speed_late])
		await _shot("park_ots_aim_turned")
		Input.action_release("dpad_right")
		Input.action_release("button_b")
		await _wait(0.7)
		_expect(cam != null and not cam.is_aiming_view(), "releasing B leaves the aim view")
		var player := main.get("player") as Player
		_expect(player != null and player.last_throw_mode == "aimed", "releasing the aim throws an aimed snowball")
		_expect(player != null and main.get("snowballs") != null, "snowballs list exists")

		# ---- Double-tap B: homing snowball + cooldown gauge ------------------
		await _wait(0.25)
		Input.action_press("button_b")
		await _wait(0.08)
		Input.action_release("button_b")
		await _wait(0.06)
		Input.action_press("button_b")
		await _wait(0.06)
		Input.action_release("button_b")
		await _wait(0.24)
		_expect(player != null and player.last_throw_mode == "homing", "double-tap B throws a homing snowball")
		_expect(player != null and player.homing_cooldown > 0.0, "homing cooldown is running")
		var homing_balls := 0
		var outlined_balls := 0
		for node: Node in main.get("snowballs"):
			if is_instance_valid(node) and node is Snowball:
				var ball := node as Snowball
				if ball.mode == Snowball.Mode.HOMING:
					homing_balls += 1
				if ball.find_child("Outline", true, false) != null:
					outlined_balls += 1
		_expect(homing_balls >= 1, "a homing snowball is in flight")
		_expect(outlined_balls >= 1, "snowballs have outline meshes")
		await _shot("park_homing_shot")

		# ---- Pause menu + options window -------------------------------------
		var pause: PauseMenu = await _open_pause(main)
		_expect(pause.is_open(), "Enter / Start opens the pause menu")
		_expect(get_tree().paused, "solo pause menu pauses the tree")
		await _shot("pause_menu")
		pause.call("_open_options")
		await _wait(0.8)
		var opts: Variant = pause.get("_options_window")
		_expect(opts != null and is_instance_valid(opts) and (opts as Control).visible, "options window opened from the pause menu")
		await _shot("pause_options")
		if opts != null and is_instance_valid(opts):
			opts.call("close")
			await _wait(0.5)
		await _tap_pad(JOY_BUTTON_START)
		await _wait(0.15)
		_expect(not pause.is_open() and not get_tree().paused, "gamepad Start closes the pause menu and unpauses")

		# ---- Pause -> Main Menu, then Snowball Street solo -------------------
		await _pause_to_menu(main)
		menu = get_tree().current_scene
		_expect(menu != null and menu.name == "MainMenu", "pause menu Main Menu returns to the menu")
		if menu == null:
			_finish()
			return
		await _open_picker_and_choose(menu, "street")
		main = await _wait_scene("Main")
		_expect(main != null and str(main.get("map_id")) == "street", "street map selected")
		await _wait(0.8)
		Input.action_press("button_b")
		await _wait(0.08)
		Input.action_release("button_b")
		await _wait(0.16)
		await _shot("street_throw")
		await _wait(0.4)

		# ---- Pause -> Main Menu, then Festival Plaza solo --------------------
		await _pause_to_menu(main)
		menu = get_tree().current_scene
		if menu == null:
			_finish()
			return
		await _open_picker_and_choose(menu, "plaza")
		main = await _wait_scene("Main")
		_expect(main != null and str(main.get("map_id")) == "plaza", "plaza map selected")
		await _wait(0.8)
		await _shot("plaza_gameplay")

		# ---- Solo Arena Survival: picker mode, arena scene, upward arc, heart ---
		await _pause_to_menu(main)
		menu = get_tree().current_scene
		if menu != null and menu.name == "MainMenu":
			menu.call("new_game")
			await _wait(0.6)
			picker = menu.get_node_or_null("MapPicker")
			if picker != null:
				var arena_next := picker.find_child("NextModeButton", true, false) as Button
				if arena_next != null:
					arena_next.pressed.emit()
				await _wait(0.35)
				await _shot("map_picker_arena")
				var park_card := picker.find_child("Card_park", true, false) as Button
				if park_card != null and not park_card.disabled:
					park_card.pressed.emit()
		main = await _wait_scene("Main")
		_expect(main != null and main.name == "Main" and str(main.get("game_mode")) == "arena" and bool(main.get("is_arena")), "Arena Survival starts from the picker")
		if main != null and main.name == "Main" and bool(main.get("is_arena")):
			await _wait(2.2)
			await _shot("park_arena_survival")
			var arena_player := main.get("player") as Player
			Input.action_press("button_b")
			await _wait(0.5)
			Input.action_press("dpad_up")
			await _wait(0.45)
			Input.action_release("dpad_up")
			await _wait(0.15)
			_expect(arena_player != null and arena_player.aim_pitch > 0.1, "aiming tilts upward while holding B")
			await _shot("park_arena_aim_up")
			Input.action_release("button_b")
			await _wait(0.45)
			var heart: HeartPickup = null
			if arena_player != null:
				heart = main.call("_spawn_heart", arena_player.global_position + Vector3(1.9, 0.0, -0.4)) as HeartPickup
			_expect(heart != null, "health heart spawned in the arena")
			await _wait(0.35)
			await _shot("park_arena_heart")
			# ---- Solo game over -> result screen only (no replay, no recap) ---
			main.call("_trigger_game_over")
			await _wait(0.45)
			await _shot("solo_game_over_result")
			await _wait(2.05)
			var potg := main.get("_potg_overlay") as PotgOverlay
			_expect(potg == null, "no Play of the Game overlay opens after a solo game over")
			_expect(main.get("_replay_recorder") == null and main.get("_replay_data") == null and not bool(main.get("_replay_saved")), "a solo run records and saves no replay")
			get_tree().paused = false

		# ---- Highlight video render (small 640x360 30 fps clip) ---------------
		var render_replay := ReplayStore.load_replay(sample_path)
		if render_replay != null:
			var hr := HighlightRenderer.new()
			add_child(hr)
			var clip_out := out_dir.path_join("tour_highlight_clip.avi")
			var res: Dictionary = await hr.render(render_replay, 0.0, minf(1.5, render_replay.duration), 640, 360, 30, 1, clip_out)
			_expect(bool(res.get("ok", false)) and FileAccess.file_exists(clip_out), "highlight renderer wrote a 640x360 30 fps AVI clip (%s)" % str(res.get("error", "")))
			if FileAccess.file_exists(clip_out):
				var ab := FileAccess.get_file_as_bytes(clip_out)
				_expect(ab.size() > 500 and ab.slice(0, 4).get_string_from_ascii() == "RIFF" and ab.slice(8, 12).get_string_from_ascii() == "AVI ", "rendered highlight clip is a RIFF/AVI file (%d bytes)" % ab.size())
				print("TOUR clip bytes=", ab.size(), " frames=", int(res.get("frames", 0)))
			hr.queue_free()
		_expect(not ReplayStore.dir_override == "", "tour kept replays inside its own shot folder")

		if main != null:
			var audio := main.get("audio") as GameAudio
			if audio != null:
				audio.stop_all()
			await _wait(0.15)
		_finish()

	func _finish() -> void:
		print("TOUR done fails=", _fails)
		get_tree().quit(0 if _fails == 0 else 1)
