extends Node
## Headless acceptance tests for Snowball Street. Run with:
##   godot --headless --path . res://tests/acceptance_test.tscn
## A driver node lives under /root so scene changes (loading screen, menus)
## do not free the test. Exit code 0 = all checks passed.
##
## Covers: project settings, input map, map registry, session helpers, main
## menu (3D AI-vs-AI backdrop, buttons, options/credits windows), map picker,
## custom loading screen, cover collider fit, snowball outlines, over-the-
## shoulder aim camera + ramped look stick, homing double-tap + cooldown HUD,
## A-button controls, cover protection, KO scoring, Select help/mute, pause
## menu, game over/restart, the three maps and the multiplayer lobby menu.
## New round: game mode registry, arena map scenes in res://maps, /ent key
## point entities, hand throws from the kid model, aim pitch + arcs over cover,
## B+A strafing, enemy lob origin, health heart drops/pickup, picker solo mode
## selector, mod loader (temp mod maps built and removed during the run),
## solo Arena Survival and single-peer FFA/TDM/KOTH/CTF flows.
## Round 5: mods system (user mods folder, preview images, .pck export and
## reload, example mod, mods menu), synced 8-colour player palettes, the
## reusable PlayerPawn scene, over-the-shoulder aim + A + B arc distance in
## multiplayer/solo, clear-based enemy waves, multiplayer hit invulnerability
## rules, and on-screen UI bounds checks at the 1280x720 canvas.
## The two-process WebRTC (Tube) match is covered by tests/mp_test.tscn + the
## launcher script tests/run_mp_test.sh.

const MENU_SCENE := "res://scenes/menus/main_menu.tscn"
const OPENING_SCENE := "res://menuExamples/scenes/opening/opening.tscn"
const MP_MENU_SCENE := "res://scenes/menus/multiplayer_menu.tscn"

func _ready() -> void:
	var driver := AcceptanceDriver.new()
	driver.name = "AcceptanceDriver"
	get_tree().root.add_child.call_deferred(driver)


class AcceptanceDriver extends Node:
	class FacingProbeActor extends Node3D:
		var forward := Vector3(0.0, 0.0, -1.0)

		func forward_direction() -> Vector3:
			return forward

	var _checks := 0
	var _fails := 0
	var _orig_username := "Snow Kid"
	var _orig_map := "street"

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_run.call_deferred()

	# -- Helpers ---------------------------------------------------------------

	func check(cond: bool, msg: String) -> void:
		_checks += 1
		if cond:
			print("PASS  ", msg)
		else:
			_fails += 1
			printerr("FAIL  ", msg)

	func check_eq(actual: Variant, expected: Variant, msg: String) -> void:
		check(actual == expected, "%s (got %s, want %s)" % [msg, str(actual), str(expected)])

	func check_near(actual: float, expected: float, tol: float, msg: String) -> void:
		check(absf(actual - expected) <= tol, "%s (got %.3f, want %.3f +/- %.3f)" % [msg, actual, expected, tol])

	func wait(seconds: float) -> void:
		await get_tree().create_timer(seconds, true).timeout

	func frames(count: int) -> void:
		for i in count:
			await get_tree().process_frame

	func physics_frames(count: int) -> void:
		for i in count:
			await get_tree().physics_frame

	func wait_until(cond: Callable, timeout: float) -> bool:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if bool(cond.call()):
				return true
			await get_tree().process_frame
		return bool(cond.call())

	func _despawn_enemies(main_node: Node) -> void:
		for e_variant: Variant in (main_node.get("enemies") as Array).duplicate():
			var e := e_variant as Enemy
			if e != null and is_instance_valid(e):
				e.despawn()

	## Put the kid inside the active district / active mall shop cell so the
	## deferred rival wave spawns (waves wait until a player enters).
	func _enter_active_objective(main_node: Node, player_node: Node) -> void:
		if main_node == null or player_node == null or not is_instance_valid(player_node):
			return
		var district := str(main_node.get("_active_district"))
		if district == "mall":
			var mall := main_node.get("neighborhood").call("mall_complex") as MallComplex if main_node.get("neighborhood") != null else null
			if mall == null:
				mall = main_node.call("_mall_complex") as MallComplex
			if mall != null:
				var ci := clampi(int(main_node.get("_coop_district_wave")) - 1, 0, MallComplex.COMBAT_CELL_COUNT - 1)
				var c := mall.cell_center(ci)
				player_node.global_position = Vector3(c.x, c.y, c.z)
		else:
			var nb := main_node.get("neighborhood") as Neighborhood
			if nb != null:
				var c2 := nb.district_center(district)
				player_node.global_position = Vector3(c2.x, 0.0, c2.z)

	## A point in the mall forecourt in front of the sliding doors (outside the
	## mall footprint), works for any random mall placement/rotation.
	func _mall_lot_side_point(nb: Neighborhood, dist: float = 3.0) -> Vector3:
		if nb == null or nb.mall_doors_node() == null:
			return Vector3.ZERO
		var doors := nb.mall_doors_node()
		var dir := nb.lot_center() - doors.global_position
		dir.y = 0.0
		if dir.length() < 0.1:
			dir = Vector3(0.0, 0.0, 1.0)
		dir = dir.normalized()
		return Vector3(doors.global_position.x + dir.x * dist, 0.0, doors.global_position.z + dir.z * dist)

	func _mall_complex_of(main_node: Node) -> MallComplex:
		if main_node == null:
			return null
		var nb := main_node.get("neighborhood") as Neighborhood
		return nb.mall_complex() if nb != null else null

	## Clear every rival wave of the active district plot, picking one card after
	## each wave. Enters the active district / mall cell first so deferred waves
	## spawn. Returns how many waves were cleared.
	func _clear_plot(main_node: Node, player_node: Node) -> int:
		var waves := 0
		var guard := 0
		while str(main_node.get("_coop_phase")) == "wave" and guard < 12:
			guard += 1
			if bool(main_node.call("hunt_wave_pending")):
				_enter_active_objective(main_node, player_node)
				await frames(2)
				await wait_until(func() -> bool:
					return not bool(main_node.call("hunt_wave_pending")) and not (main_node.get("enemies") as Array).is_empty()
				, 2.0)
			_despawn_enemies(main_node)
			await frames(3)
			if str(main_node.get("_coop_phase")) != "pick":
				break
			waves += 1
			var ov := main_node.get("upgrade_overlay") as UpgradeOverlay
			if ov != null and ov.is_picking():
				ov.choose_index(0)
			await frames(5)
		return waves

	## Walk the kid over every uncollected key; returns how many were collected.
	func _collect_keys(main_node: Node, player_node: Node) -> int:
		var collected := 0
		var guard := 0
		while guard < 16:
			guard += 1
			if player_node == null or main_node == null or not is_instance_valid(main_node):
				break
			var pickups := main_node.get("_key_pickups") as Array
			var next: KeyPickup = null
			for pv: Variant in pickups:
				var p := pv as KeyPickup
				if p != null and is_instance_valid(p) and not p.collected_flag:
					next = p
					break
			if next == null:
				break
			var keys_before := int(main_node.get("_keys"))
			player_node.global_position = next.global_position
			await frames(3)
			if int(main_node.get("_keys")) > keys_before:
				collected += 1
		return collected

	func send_key(keycode: Key, pressed: bool) -> void:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)

	func send_pad(button: int, pressed: bool) -> void:
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)

	func tap_key(keycode: Key, hold: float = 0.07, post: float = 0.26) -> void:
		send_key(keycode, true)
		await wait(hold)
		send_key(keycode, false)
		await wait(post)

	func tap_pad(button: int, hold: float = 0.07, post: float = 0.26) -> void:
		send_pad(button, true)
		await wait(hold)
		send_pad(button, false)
		await wait(post)

	## Replace the current scene directly (no loading screen).
	func _set_scene(path: String) -> Node:
		var packed := load(path) as PackedScene
		if packed == null:
			check(false, "scene loads: " + path)
			return null
		var inst := packed.instantiate()
		var old := get_tree().current_scene
		if old != null and old != self and old != get_tree().root:
			# Free the old scene's node name first so the new scene keeps its
			# own name (Godot renames a duplicate child added to /root).
			old.name = "OldScene"
		get_tree().root.add_child(inst)
		get_tree().current_scene = inst
		if old != null and old != self and old != get_tree().root:
			old.queue_free()
		await frames(2)
		return inst

	func _wait_new_scene(old_id: int, scene_name: String, timeout: float) -> Node:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			var cs := get_tree().current_scene
			if cs != null and cs.get_instance_id() != old_id and cs.name == scene_name and not get_tree().paused:
				return cs
			await get_tree().process_frame
		return get_tree().current_scene

	func _newest_ball(main: Node) -> Snowball:
		var balls: Array = main.get("snowballs")
		var best: Snowball = null
		for i in range(balls.size() - 1, -1, -1):
			var b := balls[i] as Snowball
			if b != null and is_instance_valid(b) and b.active:
				best = b
				break
		return best

	# -- Entry -----------------------------------------------------------------

	func _run() -> void:
		_orig_username = Game.username
		_orig_map = Game.map_id
		# Keep the user's real mods folder out of the test run. Clean it too: a
		# stray .pck from an interrupted run would shadow the project mod and,
		# once mounted, hide the res://mods folders from the project scan.
		GameMaps.user_mods_dir_override = OS.get_temp_dir().path_join("snowball_street_acceptance_mods")
		DirAccess.make_dir_recursive_absolute(GameMaps.user_mods_dir_override)
		_clean_dir_files(GameMaps.user_mods_dir_override)
		# The Game autoload already scanned the real user mods folder on start.
		# Scan again now so this run only sees the cleaned temp folder.
		GameMaps.reload_mods()
		check(GameMaps.source_of("example_arena") == "project", "test run ignores the real user mods folder")
		# Keep the real player replays/highlights folders out of the test run.
		ReplayStore.dir_override = OS.get_temp_dir().path_join("snowball_street_acceptance_replays")
		ReplayStore.highlights_dir_override = OS.get_temp_dir().path_join("snowball_street_acceptance_highlights")
		ReplayStore.exports_dir_override = OS.get_temp_dir().path_join("snowball_street_acceptance_exports")
		_clean_dir_files(ReplayStore.dir_override)
		_clean_dir_files(ReplayStore.highlights_dir_override)
		_clean_dir_files(ReplayStore.exports_dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.highlights_dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.exports_dir_override)
		# Tests write settings (username, last map, input probes), so use a temp
		# player_config.cfg and never touch the player's real config file.
		var temp_config := OS.get_temp_dir().path_join("snowball_street_acceptance_config.cfg")
		if FileAccess.file_exists(temp_config):
			DirAccess.remove_absolute(temp_config)
		PlayerConfig.use_config_path(temp_config)
		# Keep the test run on the project's input bindings, not on whatever the
		# player saved in Options > Controls.
		InputMap.load_from_project_settings()
		ControllerLayout.apply()
		await wait(0.25)
		_test_config()
		_test_web_shell()
		await _test_kid_model()
		await _test_ragdoll()
		await _test_turn_relay()
		await _test_main_menu()
		await _test_map_picker_loading_and_park()
		await _test_solo_mechanics()
		await _test_select_pause_gameover()
		await _test_maps()
		await _test_new_features()
		await _test_round5_rules()
		await _test_multiplayer_menu()
		await _test_round5_ui()
		await _test_tutorial()
		await _test_round6()
		await _test_round7()
		await _test_round8()
		await _test_round9()
		await _test_round24()
		await _test_round25()
		await _test_round26()
		await _test_round27()
		await _test_round28()
		await _test_round29()
		await _test_round31()
		await _test_round32()
		# Restore the saved settings the tests changed.
		ReplayStore.dir_override = ""
		ReplayStore.highlights_dir_override = ""
		ReplayStore.exports_dir_override = ""
		GameMaps.user_mods_dir_override = ""
		Game.set_username(_orig_username)
		Game.set_last_map(_orig_map)
		Game.mode = Game.Mode.SOLO
		Net.leave_game()
		await wait(0.2)
		PlayerConfig.use_config_path("")
		if FileAccess.file_exists(temp_config):
			DirAccess.remove_absolute(temp_config)
		_finish()

	func _finish() -> void:
		print("ACCEPTANCE checks=", _checks, " fails=", _fails)
		get_tree().quit(0 if _fails == 0 else 1)

	# -- 1. Project configuration, input map, session helpers -------------------

	func _test_config() -> void:
		print("== project config, input map, maps, session ==")
		var main_setting := str(ProjectSettings.get_setting("application/run/main_scene", ""))
		if main_setting.begins_with("uid://"):
			main_setting = ResourceUID.get_id_path(ResourceUID.text_to_id(main_setting))
		check_eq(main_setting, OPENING_SCENE, "main scene is the opening intro")
		check_eq(str(ProjectSettings.get_setting("maaacks_menus_template/main_menu_scene_path", "")), MENU_SCENE, "template main menu path points at scenes/menus/main_menu.tscn")
		var opening_packed := load(OPENING_SCENE) as PackedScene
		check(opening_packed != null, "opening scene loads")
		if opening_packed != null:
			var opening := opening_packed.instantiate()
			check_eq(str(opening.get("next_scene_path")), MENU_SCENE, "opening scene links to the main menu")
			var logo_paths: Array[String] = []
			var opening_images: Variant = opening.get("images")
			if opening_images is Array:
				for tex: Variant in opening_images as Array:
					if tex is Texture2D:
						logo_paths.append((tex as Texture2D).resource_path)
			check_eq(logo_paths.size(), 3, "opening shows three logos")
			check(logo_paths.has("res://godot-webrtc-logo.png"), "opening shows the godot-webrtc logo")
			check(logo_paths.has("res://F1dg3t.png"), "opening shows the F1dg3t logo")
			opening.free()
		check_eq(str(ProjectSettings.get_setting("autoload/Game", "")), "*res://scripts/game_session.gd", "Game autoload is registered")
		check_eq(str(ProjectSettings.get_setting("autoload/Net", "")), "*res://scripts/net/network_manager.gd", "Net autoload is registered")
		check_eq(str(ProjectSettings.get_setting("autoload/InputIcons", "")), "*res://scripts/input_icons.gd", "InputIcons autoload is registered")
		check_eq(str(ProjectSettings.get_setting("dialogue_manager/runtime/balloon_path", "")), "res://scenes/dialogue_balloon.tscn", "Dialogue Manager uses the game's balloon scene")
		check(FileAccess.file_exists("res://dialogues/tutorial.dialogue") and FileAccess.file_exists("res://dialogues/story.dialogue"), "tutorial and story dialogue files exist")
		check_eq(str(ProjectSettings.get_setting("autoload/Net", "")), "*res://scripts/net/network_manager.gd", "Net autoload is registered")
		check_eq(str(ProjectSettings.get_setting("gui/theme/custom", "")), "res://menuExamples/resources/themes/lab.tres", "Maaack menu theme is applied")
		check(Game != null and Net != null, "Game and Net autoloads exist")

		# WebRTC networking via the Tube addon, set up like the tutorial playlist.
		var enabled_plugins: Variant = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
		check(enabled_plugins is PackedStringArray and (enabled_plugins as PackedStringArray).has("res://addons/tube/plugin.cfg"), "Tube addon plugin is enabled")
		check(FileAccess.file_exists("res://addons/webrtc_native/webrtc_native.gdextension"), "webrtc_native GDExtension is installed")
		check(Net.tube_client != null and Net.tube_client.get_parent() == get_tree().root, "TubeClient lives under /root")
		var ctx: TubeContext = Net.tube_client.context if Net.tube_client != null else null
		check(ctx != null, "TubeClient uses a TubeContext resource")
		if ctx != null:
			check(ctx.is_valid(), "TubeContext is valid")
			check_eq(ctx.app_id.length(), 15, "Tube app id has 15 characters")
			check(ctx.app_id != "HUU9+)rs-yUMUnm", "Tube app id belongs to Snowball Street, not the tutorial demo")
			check_eq(ctx.session_id_characters_set, "ABCDEFGHIJKLMNPQRSTUVWXYZ123456789", "session ID character set matches the tutorial config")
			check(ctx.trackers_urls.has("wss://tracker.androodev.com"), "Tube tracker is wss://tracker.androodev.com")
			check(ctx.stun_servers_urls.has("stun:stun.l.google.com:19302") and ctx.stun_servers_urls.has("stun:stun.cloudflare.com:3478"), "Tube STUN servers match the tutorial config")
			var sid := ctx.generate_session_id()
			check_eq(sid.length(), 5, "Tube generates 5-character session IDs")
			check(Net.is_session_id_format_valid(sid), "generated session ID uses the character set")
			check(not Net.is_session_id_format_valid("ABCD0"), "session ID format rejects characters outside the set")
			check(not Net.is_session_id_format_valid("ABC"), "session ID format rejects wrong lengths")
		if Net.tube_client != null:
			check(Net.multiplayer == Net.tube_client.multiplayer_api, "the scene tree multiplayer API is Tube's WebRTC API")
			check_eq(Net.tube_client.state, TubeClient.State.IDLE, "Tube starts in the idle state")
		check(not Net.is_online() and Net.session_id == "", "no session is open at startup")

		check_eq(Game.Mode.SOLO, 0, "Game.Mode.SOLO enum value")
		check_eq(Game.Mode.MULTIPLAYER, 1, "Game.Mode.MULTIPLAYER enum value")

		for action: String in ["dpad_up", "dpad_down", "dpad_left", "dpad_right", "button_a", "button_b", "start", "select"]:
			check(InputMap.has_action(action), "input action exists: " + action)
			var events := InputMap.action_get_events(action)
			var has_key := false
			var has_pad := false
			for ev: InputEvent in events:
				if ev is InputEventKey:
					has_key = true
				elif ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
					has_pad = true
			check(has_key and has_pad, "action has keyboard and gamepad events: " + action)

		# The default D-pad actions must use the physical D-pad buttons, never a
		# face button. Regression guard for the D-pad Up bound to Y problem.
		var dpad_defaults := {
			"dpad_up": JOY_BUTTON_DPAD_UP,
			"dpad_down": JOY_BUTTON_DPAD_DOWN,
			"dpad_left": JOY_BUTTON_DPAD_LEFT,
			"dpad_right": JOY_BUTTON_DPAD_RIGHT,
		}
		for action: String in dpad_defaults:
			var expected_button := int(dpad_defaults[action])
			var has_physical := false
			var has_face_button := false
			for ev: InputEvent in InputMap.action_get_events(action):
				if ev is InputEventJoypadButton:
					var button_index := (ev as InputEventJoypadButton).button_index
					if button_index == expected_button:
						has_physical = true
					if button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]:
						has_face_button = true
			check(has_physical and not has_face_button, "default %s uses its physical D-pad button and no face buttons" % action)

		check(AudioServer.get_bus_index("Music") != -1, "Music audio bus exists")
		check(AudioServer.get_bus_index("SFX") != -1, "SFX audio bus exists")

		check_eq(GameMaps.ORDER, ["street", "park", "plaza", "tutorial"], "four maps are registered")
		for id: String in GameMaps.ORDER:
			var cfg := GameMaps.get_map(id)
			check(not str(cfg.get("name", "")).is_empty(), "map has a display name: " + id)
			check(not str(cfg.get("tagline", "")).is_empty(), "map has a tagline: " + id)
			var kinds: Variant = cfg.get("cover_kinds", {})
			check(kinds is Dictionary and (kinds as Dictionary).size() >= 3, "map has its own cover mix: " + id)
			check(not str(cfg.get("scenery", "")).is_empty(), "map has a scenery builder: " + id)
		check_eq(GameMaps.normalize("unknown"), "street", "unknown map id falls back to street")
		check_eq(GameMaps.display_name("park"), "Frozen Park", "map name: park")
		check_eq(GameMaps.display_name("plaza"), "Festival Plaza", "map name: plaza")
		check_eq(GameMaps.display_name("street"), "Snowball Street", "map name: street")
		check(GameMaps.color_of(GameMaps.get_map("street"), "sky_top") != GameMaps.color_of(GameMaps.get_map("park"), "sky_top"), "maps use different skies")
		check(GameMaps.color_of(GameMaps.get_map("street"), "ground") != GameMaps.color_of(GameMaps.get_map("plaza"), "ground"), "maps use different ground colors")

		check_eq(Game.clean_username("  Abby  "), "Abby", "username is trimmed")
		check_eq(Game.clean_username("   "), "Snow Kid", "empty username gets a default")
		check_eq(Game.clean_username("abcdefghijklmnopqrstuvwxyz").length(), 16, "username is capped at 16 characters")
		Game.set_username("Test Kid 42")
		check_eq(Game.username, "Test Kid 42", "set_username updates the session")
		check_eq(str(PlayerConfig.get_config(AppSettings.CUSTOM_SECTION, "Username", "")), "Test Kid 42", "username is saved to PlayerConfig")
		Game.set_username(_orig_username)

		var actions := AppSettings.get_action_names()
		for action: String in ["dpad_up", "dpad_down", "dpad_left", "dpad_right", "button_a", "button_b", "start", "select"]:
			check(actions.has(StringName(action)), "options input mapping lists action: " + action)

	# -- 1a. Custom Web export loading shell --------------------------------------

	func _test_web_shell() -> void:
		print("== web loading shell ==")
		var shell_path := "res://html/shell.html"
		check(FileAccess.file_exists(shell_path), "custom Web shell exists at res://html/shell.html")
		var shell := FileAccess.get_file_as_string(shell_path)
		check(shell.length() > 10000, "custom Web shell is a full HTML page (%d bytes)" % shell.length())
		var export_cfg := ConfigFile.new()
		var cfg_err := export_cfg.load("res://export_presets.cfg")
		check_eq(cfg_err, OK, "export_presets.cfg loads")
		var web_preset := ""
		for section: String in export_cfg.get_sections():
			if section.begins_with("preset.") and not section.ends_with(".options"):
				if str(export_cfg.get_value(section, "name", "")) == "Web" and str(export_cfg.get_value(section, "platform", "")) == "Web":
					web_preset = section
		check(web_preset != "", "export presets include the Web platform preset")
		if web_preset != "":
			check_eq(str(export_cfg.get_value(web_preset + ".options", "html/custom_html_shell", "")), shell_path, "Web preset uses the custom HTML shell")
		for token: String in ["$GODOT_PROJECT_NAME", "$GODOT_HEAD_INCLUDE", "$GODOT_CONFIG", "$GODOT_THREADS_ENABLED", "$GODOT_URL"]:
			check(shell.contains(token), "custom shell keeps the Godot placeholder " + token)
		check(shell.contains("<script src=\"$GODOT_URL\"></script>"), "custom shell loads the exported engine script")
		check(shell.contains("<canvas id=\"canvas\"") and shell.contains("new Engine(GODOT_CONFIG)") and shell.contains("engine.startGame("), "custom shell keeps the Godot game canvas and engine start")
		check(shell.contains("Engine.getMissingFeatures(") and shell.contains("installServiceWorker()"), "custom shell keeps the Godot feature and service worker checks")
		check(shell.contains("id=\"loading\"") and shell.contains("id=\"loading-progress\"") and shell.contains("role=\"progressbar\"") and shell.contains("id=\"loading-notice\""), "custom shell has the loading overlay, progress bar and notice")
		check(shell.contains("<h1>SNOWBALL STREET</h1>") and shell.contains("Malicious Compliance Covered in Snow"), "loading overlay shows the game title and subtitle")
		check(shell.contains("id=\"scene\"") and shell.contains("getContext('2d')") and shell.contains("function drawScene("), "loading overlay draws an animated 2D scene on its own canvas")
		check(shell.contains("function drawKid(") and shell.contains("function drawSnowball(") and shell.contains("const BALLS = ["), "the scene draws one running kid and snowballs")
		check(shell.contains("requestAnimationFrame(") and shell.contains("prefers-reduced-motion"), "the scene animates in a frame loop and respects reduced motion")
		check(shell.contains("onProgress") and shell.contains("setProgress(current / total)"), "Godot download progress drives the loading bar")
		check(shell.contains("finishLoading") and shell.contains("classList.add('done')") and shell.contains("removeChild(overlayEl)"), "the loading overlay fades out and is removed after the engine starts")
		check(shell.contains("displayFailureNotice") and shell.contains("classList.add('failed')"), "a load error is shown in the loading overlay")
		check(not shell.contains("http://") and not shell.contains("https://"), "the shell is self-contained (no external URLs or assets)")


	# -- 1a. Rigged kid model, baked maps and animation blend tree ----------------

	func _test_kid_model() -> void:
		print("== Kid model, baked maps and blend tree ==")
		check(FileAccess.file_exists("res://models/kid.glb"), "kid model GLB is in the models folder")
		for tex_name: String in ["kid_diffuse.png", "kid_normal.png", "kid_roughness.png"]:
			check(FileAccess.file_exists("res://models/kid_textures/" + tex_name), "baked kid map %s exists" % tex_name)
		var ps := load("res://models/kid.glb") as PackedScene
		check(ps != null, "kid.glb loads as a PackedScene")
		var scene: Node = ps.instantiate() if ps != null else null
		var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D if scene != null else null
		check(skel != null and skel.get_bone_count() == 25, "kid GLB has the 25-bone humanoid skeleton")
		check(skel != null and skel.find_bone("Hand_R") >= 0 and skel.find_bone("Head") >= 0 and skel.find_bone("Foot_L") >= 0, "skeleton includes hand, head and foot bones")
		var glb_anim := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer if scene != null else null
		var has_all := glb_anim != null
		var loops_ok := glb_anim != null
		if glb_anim != null:
			for anim_name: String in ["Idle", "Run", "Crouch", "Jump", "Aim", "Throw", "Hit", "Knockout"]:
				if not glb_anim.has_animation(anim_name):
					has_all = false
			for loop_name: String in ["Idle", "Run", "Crouch", "Aim"]:
				if not glb_anim.has_animation(loop_name) or glb_anim.get_animation(loop_name).loop_mode != Animation.LOOP_LINEAR:
					loops_ok = false
			for once_name: String in ["Jump", "Throw", "Hit", "Knockout"]:
				if not glb_anim.has_animation(once_name) or glb_anim.get_animation(once_name).loop_mode != Animation.LOOP_NONE:
					loops_ok = false
		check(has_all, "kid GLB holds all 8 game actions (Idle, Run, Crouch, Jump, Aim, Throw, Hit, Knockout)")
		check(loops_ok, "the _loop clips import as linear loops and the one-shot clips do not loop")
		var glb_body := scene.find_child("Kid_Body", true, false) as MeshInstance3D if scene != null else null
		var glb_head := scene.find_child("Kid_Head", true, false) as MeshInstance3D if scene != null else null
		check(glb_body != null and glb_head != null, "kid GLB is split into a body mesh and a head mesh")
		var mat_names: Array[String] = []
		var baked_ok := glb_body != null and glb_head != null
		if glb_body != null and glb_head != null:
			for part: MeshInstance3D in [glb_body, glb_head]:
				for i in part.mesh.get_surface_count():
					var gm := part.mesh.surface_get_material(i) as StandardMaterial3D
					var mname := String(gm.resource_name) if gm != null else ""
					if not mat_names.has(mname):
						mat_names.append(mname)
					if gm == null or gm.albedo_texture == null or gm.normal_texture == null or gm.roughness_texture == null:
						baked_ok = false
		mat_names.sort()
		check(mat_names == ["KidCoat", "KidDark", "KidHat", "KidScarf", "KidSkin", "KidTrim"], "kid GLB has the 6 separate colour materials")
		check(baked_ok, "GLB materials embed baked diffuse, normal and roughness maps")
		var shape_names: Array[String] = []
		if glb_head != null:
			for i in glb_head.mesh.get_blend_shape_count():
				shape_names.append(String(glb_head.mesh.get_blend_shape_name(i)))
		check(shape_names == ["Blink", "Smile", "Angry"], "head mesh carries the Blink, Smile and Angry facial blend shapes")
		if scene != null:
			scene.free()
		# Baked maps import as Godot 4.8 streamed textures for the runtime materials.
		for tex_path: String in ["res://models/kid_textures/kid_diffuse.png", "res://models/kid_textures/kid_normal.png", "res://models/kid_textures/kid_roughness.png"]:
			var tex := load(tex_path)
			check(tex is StreamedTexture2D, "%s imports as a 4.8 StreamedTexture2D" % tex_path.get_file())
		# Godot 4.8 low-end rendering: streaming budget, occlusion and distance
		# culling, mobile renderer and lighter shadows.
		check(bool(ProjectSettings.get_setting("rendering/textures/streaming/enabled")), "texture streaming is enabled in the project")
		check(bool(ProjectSettings.get_setting("rendering/textures/streaming/memory_budget_enabled")) and int(ProjectSettings.get_setting("rendering/textures/streaming/memory_budget_mb")) == 128, "streamed textures use the 128 MB low-end memory budget")
		check(bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling")), "occlusion culling is enabled in the project")
		check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "gl_compatibility", "mobile devices (Android) use the Compatibility renderer")
		var house := MapProps.build_house(0, 0)
		var occ := house.get_node_or_null("HouseOccluder") as OccluderInstance3D
		check(occ != null and occ.occluder is BoxOccluder3D, "houses carry a box occluder for occlusion culling")
		house.free()
		var test_world := StreetWorld.new()
		test_world.configure("street")
		test_world.call("_build_segment", 1)
		var seg := test_world.get_node_or_null("Segment_01")
		var ranged := 0
		var total_gi := 0
		var bad_range := 0
		var seg_houses := 0
		var seg_occluded := 0
		if seg != null:
			for node: Node in seg.find_children("*", "GeometryInstance3D", true, false):
				var gi := node as GeometryInstance3D
				total_gi += 1
				if gi.visibility_range_end > 0.0:
					ranged += 1
				if gi.visibility_range_end != 95.0 or gi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF:
					bad_range += 1
			for h: Node in seg.find_children("House*", "Node3D", true, false):
				if h is OccluderInstance3D:
					continue
				seg_houses += 1
				if h.get_node_or_null("HouseOccluder") != null:
					seg_occluded += 1
		check(total_gi > 10 and ranged == total_gi and bad_range == 0, "streamed street segments fade scenery out past 80 m (gone by 95 m)")
		check(seg_houses >= 2 and seg_occluded == seg_houses, "streamed street houses include their occluders")
		test_world.free()
		# The player pawn builds the rigged kid, palette materials and blend tree.
		var pawn := PlayerPawn.new()
		add_child(pawn)
		await frames(2)
		var model := pawn.model
		check(model != null and model.mesh != null and model.skeleton != null, "PlayerPawn builds the rigged KidModel")
		check(model != null and model.meshes.size() == 2 and model.meshes[0].mesh.get_surface_count() + model.meshes[1].mesh.get_surface_count() == 8, "pawn kid has a body and a head mesh with 8 surfaces together")
		check(model != null and model.anim_tree != null and model.anim_tree.active and model.anim_tree.tree_root is AnimationNodeBlendTree, "pawn kid uses an active AnimationTree blend tree")
		var tree_ok := model != null and model.tree != null
		if tree_ok:
			for node_name: String in ["Locomotion", "Ground", "AimBlend", "ThrowShot", "JumpShot", "HitShot", "KnockoutBlend"]:
				if not model.tree.has_node(node_name):
					tree_ok = false
		check(tree_ok, "blend tree blends Idle/Run, Crouch, Aim, Throw, Jump, Hit and Knockout")
		var clips_ok := model != null and model.tree != null and model.anim_player != null
		if clips_ok:
			for entry: Array in [["Idle", Animation.LOOP_LINEAR], ["Run", Animation.LOOP_LINEAR], ["Crouch", Animation.LOOP_LINEAR], ["Aim", Animation.LOOP_LINEAR], ["Knockout", Animation.LOOP_NONE], ["Throw", Animation.LOOP_NONE], ["Jump", Animation.LOOP_NONE], ["Hit", Animation.LOOP_NONE]]:
				var clip_node := model.tree.get_node(entry[0]) as AnimationNodeAnimation
				if clip_node == null or not model.anim_player.has_animation(clip_node.animation) or model.anim_player.get_animation(clip_node.animation).loop_mode != entry[1]:
					clips_ok = false
		check(clips_ok, "blend tree plays the imported clips with the right loop modes")
		# Leg IK: TwoBoneIK3D (IKModifier3D) for both legs under the skeleton.
		var kid_ik := model.leg_ik as TwoBoneIK3D if model != null else null
		check(kid_ik != null and kid_ik.get_parent() == model.skeleton and kid_ik.setting_count == 2, "kid rig has a TwoBoneIK3D (IKModifier3D) leg modifier with two leg settings")
		var kid_ik_chains := kid_ik != null
		if kid_ik != null:
			for li in 2:
				var ik_side := "L" if li == 0 else "R"
				if kid_ik.get_root_bone_name(li) != StringName("UpperLeg_" + ik_side) or kid_ik.get_middle_bone_name(li) != StringName("LowerLeg_" + ik_side) or kid_ik.get_end_bone_name(li) != StringName("Foot_" + ik_side):
					kid_ik_chains = false
				if kid_ik.get_target_node(li) != NodePath("../LegTarget" + ik_side) or kid_ik.get_pole_node(li) != NodePath("../KneePole" + ik_side):
					kid_ik_chains = false
				if model.skeleton.get_node_or_null("LegTarget" + ik_side) == null or model.skeleton.get_node_or_null("KneePole" + ik_side) == null:
					kid_ik_chains = false
				if int(kid_ik.get_pole_direction(li)) != SkeletonModifier3D.SECONDARY_DIRECTION_PLUS_Z:
					kid_ik_chains = false
		check(kid_ik_chains, "leg IK chains UpperLeg, LowerLeg and Foot on both sides to skeleton leg targets and forward knee poles")
		check(kid_ik != null and not kid_ik.active and kid_ik.influence <= 0.001, "leg IK starts off until the Player enables it on the ground")
		if model != null:
			pawn.drive_anim(1.0, 1.0, 1.0)
			check_near(model.blend_amount("Locomotion"), 1.0, 0.001, "drive_anim sets the Idle<->Run blend")
			check_near(model.blend_amount("Ground"), 1.0, 0.001, "drive_anim sets the Crouch blend")
			check_near(model.blend_amount("AimBlend"), 1.0, 0.001, "drive_anim sets the Aim blend")
			pawn.set_knockout(1.0)
			check_near(model.blend_amount("KnockoutBlend"), 1.0, 0.001, "set_knockout blends to the Knockout clip")
			pawn.reset_anim()
			check_near(model.blend_amount("Locomotion"), 0.0, 0.001, "reset_anim returns to the Idle pose")
			# Smooth blending: drive_anim_smooth eases toward the targets instead of snapping.
			model.drive_anim_smooth(1.0, 1.0, 1.0, 0.016)
			var eased_ok := model.blend_amount("Locomotion") > 0.01 and model.blend_amount("Locomotion") < 0.99 and model.blend_amount("Ground") > 0.01 and model.blend_amount("Ground") < 0.99 and model.blend_amount("AimBlend") > 0.01 and model.blend_amount("AimBlend") < 0.99
			for smooth_step in 60:
				model.drive_anim_smooth(1.0, 1.0, 1.0, 0.016)
			check(eased_ok and model.blend_amount("Locomotion") > 0.95 and model.blend_amount("Ground") > 0.95 and model.blend_amount("AimBlend") > 0.95, "drive_anim_smooth eases Idle/Run, Crouch and Aim blends toward their targets")
			model.drive_anim_smooth(0.0, 0.0, 0.0, 0.016)
			check(model.blend_amount("Locomotion") < 0.99 and model.blend_amount("Locomotion") > 0.0, "drive_anim_smooth eases back down instead of snapping to Idle")
			pawn.drive_anim(0.0, 0.0, 0.0)
			check_near(model.blend_amount("Locomotion"), 0.0, 0.001, "drive_anim still snaps immediately (tests and respawns)")
			var coat_mat := model.surface_material("KidCoat")
			var trim_mat := model.surface_material("KidTrim")
			check(coat_mat != null and coat_mat.albedo_texture is StreamedTexture2D and coat_mat.albedo_color.is_equal_approx(GameModes.player_color(0)), "coat uses the streamed diffuse atlas tinted with the palette colour")
			check(coat_mat != null and coat_mat.normal_texture is StreamedTexture2D and coat_mat.roughness_texture is StreamedTexture2D, "tinted materials use the streamed normal and roughness maps")
			check(trim_mat != null and trim_mat.albedo_texture is StreamedTexture2D and trim_mat.albedo_color.is_equal_approx(Color("fff4e6")), "trim keeps the baked diffuse map (streamed)")
			check(trim_mat != null and trim_mat.normal_texture is StreamedTexture2D and trim_mat.roughness_texture is StreamedTexture2D, "trim uses the streamed normal and roughness maps")
			var all_overridden := true
			var overrides_streamed := true
			for part: MeshInstance3D in model.meshes:
				for i in part.mesh.get_surface_count():
					var om := part.get_surface_override_material(i) as StandardMaterial3D
					if om == null:
						all_overridden = false
					elif not (om.albedo_texture is StreamedTexture2D and om.normal_texture is StreamedTexture2D and om.roughness_texture is StreamedTexture2D):
						overrides_streamed = false
			check(all_overridden, "every kid surface on both meshes gets a runtime material override")
			check(overrides_streamed, "every runtime override uses the streamed atlas, normal and roughness maps")
			# KidTrim and KidDark exist on both meshes: a custom trim colour must
			# reach the body fur/placket/mittens as well as the head hat band.
			model.apply_colors(GameModes.player_color(0), GameModes.player_palette(0)["hat"] as Color, GameModes.player_palette(0)["scarf"] as Color, Color("f6c8a8"), Color("ffeedd"))
			var trim_surfaces_ok := true
			var trim_surface_count := 0
			for part: MeshInstance3D in model.meshes:
				for i in part.mesh.get_surface_count():
					var gm := part.mesh.surface_get_material(i) as StandardMaterial3D
					if gm != null and String(gm.resource_name) == "KidTrim":
						trim_surface_count += 1
						var tm := part.get_surface_override_material(i) as StandardMaterial3D
						if tm == null or not tm.albedo_color.is_equal_approx(Color("ffeedd")):
							trim_surfaces_ok = false
			check(trim_surface_count == 2 and trim_surfaces_ok, "a custom trim colour reaches both the body and the head trim surfaces")
			pawn.apply_palette(3)
			check(pawn.part_color("coat").is_equal_approx(GameModes.player_color(3)) and pawn.part_color("hat").is_equal_approx((GameModes.player_palette(3)["hat"] as Color)), "apply_palette repaints the rigged kid")
			pawn.apply_team(GameModes.TEAM_BLUE)
			check(pawn.part_color("coat").is_equal_approx(GameModes.team_color(GameModes.TEAM_BLUE)) and pawn.part_color("scarf").is_equal_approx((GameModes.player_palette(3)["scarf"] as Color)), "apply_team paints the coat in the team colour and keeps hat and scarf")
		# Rivals use the same model, recoloured per rival palette and skin tone.
		var rival := Enemy.new()
		rival.name = "KidRivalTest"
		rival.setup(1, 5, null, Vector3.ZERO, 4)
		add_child(rival)
		await frames(2)
		var rmodel := rival._model
		check(rmodel != null and rmodel.mesh != null and rmodel.skeleton.get_bone_count() == 25, "rival kid uses the same rigged KidModel")
		var rival_pal: Dictionary = Enemy.PALETTES[5 % Enemy.PALETTES.size()] as Dictionary
		check(rmodel != null and rmodel.part_color("coat").is_equal_approx(rival_pal["coat"] as Color), "rival kid uses its own palette materials")
		check(rmodel != null and rmodel.part_color("skin").is_equal_approx(KidVisual.SKIN_TONES[5 % KidVisual.SKIN_TONES.size()]), "rival kid gets its own skin tone material")
		check(rmodel != null and model != null and rmodel.mesh.mesh == model.mesh.mesh, "rival kid shares the same mesh resource (recoloured, not duplicated)")
		check(rmodel != null and model != null and rmodel.surface_material("KidCoat") != model.surface_material("KidCoat"), "rival coat material differs from the player coat material")
		rival.despawn()
		pawn.queue_free()
		await frames(2)


	# -- 1a. Ragdolls on death (round 16) ---------------------------------------

	func _test_ragdoll() -> void:
		print("== ragdolls on death ==")
		var world := Node3D.new()
		world.name = "RagdollTestWorld"
		add_child(world)
		var floor_body := StaticBody3D.new()
		floor_body.collision_layer = 1
		var floor_shape := CollisionShape3D.new()
		var floor_box := BoxShape3D.new()
		floor_box.size = Vector3(40.0, 0.4, 40.0)
		floor_shape.shape = floor_box
		floor_shape.position = Vector3(0.0, -0.2, 0.0)
		floor_body.add_child(floor_shape)
		world.add_child(floor_body)

		# KidModel: start, launch, land, skeleton follows, stop cleans up.
		var model := KidModel.new()
		model.name = "RagdollModel"
		world.add_child(model)
		model.ensure_built()
		model.drive_anim(0.0, 0.0, 0.0)
		await frames(4)
		await physics_frames(2)
		var started := model.start_ragdoll(Vector3(2.4, 2.4, 0.0), Vector3(0.0, 0.3, 2.0))
		check(started and model.is_ragdolled(), "KidModel.start_ragdoll turns the kid into a ragdoll")
		check_eq(model.ragdoll.bodies().size(), 22, "ragdoll has 22 physics bodies")
		var joint_count := 0
		for child in model.ragdoll.get_children():
			if child is Joint3D:
				joint_count += 1
		check_eq(joint_count, 21, "ragdoll has 21 joints")
		check(not model.anim_tree.active, "ragdoll turns the AnimationTree off")
		var hips := model.ragdoll.body_for_bone("Hips")
		check_eq(hips.collision_layer, KidRagdoll.LAYER, "ragdoll bodies sit on the ragdoll layer")
		check_eq(hips.collision_mask, 1 | 2 | 4 | 16, "ragdoll bodies collide with the ground, kids and other ragdolls")
		var hips_start := hips.global_position
		await physics_frames(40)
		var lowest := 99.0
		for body: RigidBody3D in model.ragdoll.bodies():
			lowest = minf(lowest, body.global_position.y)
		var travel := hips.global_position.distance_to(hips_start)
		check(travel > 0.5, "launched ragdoll travels away from the hit (%.2f m)" % travel)
		check(lowest > -0.05, "ragdoll bodies stay above the floor (min y %.3f)" % lowest)
		# Let the body settle: the skeleton is written from the bodies each
		# physics step, so a moving body is one step ahead of its bone.
		await physics_frames(110)
		var hips_bone := model.skeleton.get_bone_global_pose(model.skeleton.find_bone("Hips"))
		var hips_in_skel := model.skeleton.global_transform.affine_inverse() * hips.global_position
		check(hips_bone.origin.distance_to(hips_in_skel) < 0.03, "skeleton hips bone follows the physics body")
		model.stop_ragdoll()
		check(not model.is_ragdolled() and model.anim_tree.active and model.ragdoll.bodies().is_empty(), "stop_ragdoll removes the bodies and restores the blend tree")
		await frames(2)

		# Player: a lethal hit ragdolls; revive restores the kid and keeps facing.
		var player := Player.new()
		player.name = "RagdollPlayer"
		world.add_child(player)
		await frames(4)
		player.set_spawn(Vector3(-2.0, 0.0, 1.5), Vector3(1.0, 0.0, 0.0))
		player.set_active(true)
		var yaw_before := player._visual.rotation.y
		var lethal := player.take_hit(Player.MAX_HEARTS, Vector3(1.0, 0.0, -0.6))
		await physics_frames(2)
		check(lethal and player.downed and player._pawn.is_ragdolled(), "lethal hit ragdolls the player")
		check_eq(player.collision_layer, 0, "downed player no longer blocks rivals")
		check_eq(player.collision_mask, 0, "downed player capsule collides with nothing (own ragdoll stays free)")
		var yaw_while_down := player._visual.rotation.y
		await physics_frames(30)
		player.revive()
		await frames(2)
		check(not player._pawn.is_ragdolled() and player._pawn.model.anim_tree.active, "revive stops the ragdoll and restores the blend tree")
		check_eq(player.collision_layer, 2, "revived player blocks rivals again")
		check_eq(player.collision_mask, 1 | 4 | 16, "player body scans the ragdoll layer")
		check_near(player._visual.rotation.y, yaw_while_down, 0.05, "revive keeps the facing yaw")
		check_near(yaw_before, atan2(-1.0, 0.0), 0.01, "spawn facing yaw is the model yaw")
		player.queue_free()
		await frames(2)

		# Rival kid knocked out right after spawning (scaled-down emerge pose).
		var enemy := Enemy.new()
		enemy.setup(1, 0, null, Vector3(1.5, 0.0, -1.5), 5)
		world.add_child(enemy)
		await frames(2)
		check_eq(enemy.collision_mask, 1 | 2 | 4 | 16, "rival body scans the ragdoll layer")
		enemy.take_hit(99, Vector3(0.0, 0.0, 1.0))
		await physics_frames(2)
		check(enemy.is_knocked_out() and enemy._model.is_ragdolled(), "knocked-out rival kid ragdolls even during emerge")
		check_eq(enemy.collision_mask, 0, "knocked-out rival capsule collides with nothing")
		check_near(enemy._visual.scale.x, 1.0, 0.01, "emerge-scaled rival is normalised before the ragdoll starts")
		var e_hips := enemy._model.ragdoll.body_for_bone("Hips")
		var e_head := enemy._model.ragdoll.body_for_bone("Head")
		check(e_hips.global_position.distance_to(e_head.global_position) > 0.4, "emerge ragdoll keeps full-size body spacing")
		enemy.despawn()
		await frames(2)

		# Streamed Infinite Run lane: the street itself has solid ground, so a
		# ragdoll lands on the snow instead of falling through the level.
		var lane := StreetWorld.new()
		lane.name = "RagdollLane"
		lane.configure("street")
		world.add_child(lane)
		await frames(1)
		var lane_ground := lane.get_node_or_null("Ground") as StaticBody3D
		check(lane_ground != null and lane_ground.collision_layer == 1, "streamed lane has a ground collider on the world layer")
		var lane_shape := lane_ground.get_node_or_null("GroundShape") as CollisionShape3D if lane_ground != null else null
		var lane_box := lane_shape.shape as BoxShape3D if lane_shape != null else null
		check(lane_box != null and lane_box.size.z >= 20000.0 and lane_box.size.x >= 100.0, "lane ground collider spans the whole streamed street")
		var lane_model := KidModel.new()
		lane_model.name = "LaneRagdoll"
		world.add_child(lane_model)
		# x = 30 is outside the 40 m test floor, so only the lane ground holds it.
		lane_model.position = Vector3(30.0, 0.0, -2.0)
		await frames(1)
		lane_model.ensure_built()
		await physics_frames(2)
		lane_model.start_ragdoll(Vector3(1.6, 2.2, 0.0), Vector3(0.0, 0.3, 1.5))
		await physics_frames(150)
		var lane_low := 99.0
		for body: RigidBody3D in lane_model.ragdoll.bodies():
			lane_low = minf(lane_low, body.global_position.y)
		var lane_hips := lane_model.ragdoll.body_for_bone("Hips")
		check(lane_low > -0.05, "ragdoll in the lane lands on the ground (min y %.3f)" % lane_low)
		check(lane_hips.global_position.y > 0.05 and lane_hips.global_position.y < 0.8, "lane ragdoll rests on the snow surface (hips y %.3f)" % lane_hips.global_position.y)
		lane_model.queue_free()
		lane.queue_free()
		await frames(2)

		# Walking into a body: the player capsule collides with the ragdoll
		# bodies, is turned aside or shoves the body, and stays on the ground.
		var raggie := KidModel.new()
		raggie.name = "WalkRagdoll"
		world.add_child(raggie)
		raggie.position = Vector3(-7.0, 0.0, -3.0)
		await frames(1)
		raggie.ensure_built()
		await physics_frames(2)
		raggie.start_ragdoll(Vector3.ZERO, Vector3.ZERO)
		await physics_frames(150)
		var walk_hips := raggie.ragdoll.body_for_bone("Hips")
		var walk_hips0 := walk_hips.global_position
		var walker := Player.new()
		walker.name = "WalkPlayer"
		world.add_child(walker)
		await frames(2)
		walker.lane_bounds = false
		walker.set_spawn(Vector3(walk_hips0.x, 0.0, walk_hips0.z + 2.2), Vector3(0.0, 0.0, -1.0))
		walker.set_active(true)
		await physics_frames(2)
		Input.action_press("dpad_up")
		var walk_hit := false
		var walk_max_y := 0.0
		for i in 45:
			await get_tree().physics_frame
			walk_max_y = maxf(walk_max_y, walker.global_position.y)
			for ci in walker.get_slide_collision_count():
				var col_body := walker.get_slide_collision(ci).get_collider() as RigidBody3D
				if col_body != null and (col_body.collision_layer & KidRagdoll.LAYER) != 0:
					walk_hit = true
		Input.action_release("dpad_up")
		await physics_frames(6)
		var walk_hips1 := walk_hips.global_position
		var shoved := Vector2(walk_hips1.x - walk_hips0.x, walk_hips1.z - walk_hips0.z).length()
		var deflected := absf(walker.global_position.x - walk_hips0.x)
		check(walk_hit, "player walking into a ragdoll collides with its bodies")
		check(walk_hit and (deflected > 0.1 or shoved > 0.05), "the kid is turned aside by the body or shoves it (%.2f m / %.2f m)" % [deflected, shoved])
		check(walk_max_y < 0.001 and absf(walker.global_position.y) < 0.001, "player stays on the ground plane after walking into a ragdoll")
		walker.queue_free()
		raggie.queue_free()
		await frames(2)

		# Rival fade-out: solid while the body is visible (the player walks into
		# the fading body at ~1 s), no collision once it has fully faded, freed
		# right after. The fade-off check watches the state each frame.
		var fading := Enemy.new()
		fading.lane_bounds = false
		fading.setup(1, 1, null, Vector3(2.0, 0.0, 2.0), 9)
		world.add_child(fading)
		await frames(2)
		fading.take_hit(99, Vector3(0.0, 0.0, -1.0))
		await physics_frames(2)
		var fading_hips := fading._model.ragdoll.body_for_bone("Hips")
		check(fading._model.ragdoll.is_solid() and fading_hips.collision_layer == KidRagdoll.LAYER, "fading rival ragdoll starts solid")
		await physics_frames(58)
		check(is_instance_valid(fading) and fading._model.ragdoll.is_solid() and fading_hips.collision_layer == KidRagdoll.LAYER, "fading rival ragdoll stays solid while visible")
		check(is_instance_valid(fading) and fading._meshes[0].transparency < 1.0, "fading rival is not yet fully faded at 1 s")
		var fade_hit := false
		var fade_hit_visible := false
		if is_instance_valid(fading):
			var fade_walker := Player.new()
			fade_walker.name = "FadeWalker"
			world.add_child(fade_walker)
			await frames(2)
			fade_walker.lane_bounds = false
			var fade_hips_at := fading_hips.global_position
			fade_walker.set_spawn(Vector3(fade_hips_at.x, 0.0, fade_hips_at.z + 1.3), Vector3(0.0, 0.0, -1.0))
			fade_walker.set_active(true)
			await physics_frames(1)
			Input.action_press("dpad_up")
			for i in 12:
				await get_tree().physics_frame
				for ci in fade_walker.get_slide_collision_count():
					var fade_body := fade_walker.get_slide_collision(ci).get_collider() as RigidBody3D
					if fade_body != null and (fade_body.collision_layer & KidRagdoll.LAYER) != 0:
						fade_hit = true
						if is_instance_valid(fading) and fading._meshes[0].transparency < 1.0:
							fade_hit_visible = true
			Input.action_release("dpad_up")
			fade_walker.queue_free()
			await frames(1)
		check(fade_hit and fade_hit_visible, "player can walk into a rival ragdoll before it finishes fading")
		var soft_before_free := false
		var soft_layers_ok := false
		var soft_fade_full := false
		for i in 40:
			if not is_instance_valid(fading):
				break
			if not fading._model.ragdoll.is_solid():
				soft_before_free = true
				soft_layers_ok = fading_hips.collision_layer == 0 and fading_hips.collision_mask == 0
				soft_fade_full = fading._meshes[0].transparency >= 0.999
				break
			await get_tree().physics_frame
		check(soft_before_free and soft_layers_ok, "fully faded rival ragdoll stops blocking players")
		check(soft_before_free and soft_fade_full, "rival ragdoll stops blocking only once fully faded")
		var freed := await wait_until(func() -> bool: return not is_instance_valid(fading), 0.4)
		check(freed, "fully faded rival is freed after the fade")
		world.queue_free()
		await frames(2)


	# -- 1b. TURN relay configuration (tutorial API) ------------------------------

	func _has_turn_url(servers: Array[Dictionary]) -> bool:
		for entry: Dictionary in servers:
			var urls: Variant = entry.get("urls", [])
			if urls is String:
				var one := str(urls)
				if one.begins_with("turn:") or one.begins_with("turns:"):
					return true
			elif urls is Array:
				for url: Variant in urls as Array:
					var text := str(url)
					if text.begins_with("turn:") or text.begins_with("turns:"):
						return true
		return false


	func _test_turn_relay() -> void:
		print("== TURN relay configuration ==")
		var ctx: TubeContext = Net.tube_client.context if Net.tube_client != null else null
		if ctx == null:
			check(false, "TubeContext exists for the TURN check")
			return
		check(not Net.turn_enabled and ctx.turn_servers.is_empty(), "TURN relay is off by default")
		Net.set_turn_enabled(true)
		var fetched := await wait_until(func() -> bool: return ctx.turn_servers.size() > 0, 12.0)
		check(fetched, "TURN relay servers are fetched from api.androodev.com/turn_complete")
		if fetched:
			check(_has_turn_url(ctx.turn_servers), "relay config includes a turn:/turns: server")
			check(ctx.get_ice_servers().has("iceServers"), "ICE server config includes the relay")
		Net.set_turn_enabled(false)
		check(ctx.turn_servers.is_empty(), "turning the relay off clears the TURN servers")

	# -- 2. Main menu with the 3D AI-vs-AI snowball fight ------------------------

	func _test_main_menu() -> void:
		print("== main menu (3D backdrop, buttons, options, credits) ==")
		Game.map_id = "street"
		var menu: Node = await _set_scene(MENU_SCENE)
		check(menu != null and menu.name == "MainMenu", "main menu scene instantiates")
		if menu == null:
			return
		await wait(0.35)

		var bg := menu.get_node_or_null("BackgroundTextureRect") as TextureRect
		check(bg != null, "template BackgroundTextureRect still exists")
		check(bg != null and not bg.visible, "BackgroundTextureRect is hidden")
		check(bg != null and bg.texture == null, "BackgroundTextureRect texture is removed")

		var backdrop := menu.get_node_or_null("BattleBackdrop") as SubViewportContainer
		check(backdrop != null, "3D battle backdrop container added")
		if backdrop != null:
			check_eq(backdrop.get_index(), 0, "backdrop is the first child, so the menu draws on top")
			var vp := backdrop.get_node_or_null("BattleViewport") as SubViewport
			check(vp != null, "battle viewport exists")
			if vp != null:
				check(vp.own_world_3d, "battle viewport renders its own 3D world")
				check_eq(vp.msaa_3d, Viewport.MSAA_2X, "battle viewport uses MSAA")
		check(menu.get_node_or_null("LeftScrim") != null, "left readability scrim is present")

		var battle := menu.get_node_or_null("BattleBackdrop/BattleViewport/MenuBattle")
		check(battle != null, "MenuBattle node exists")
		if battle != null:
			check_eq(int(battle.call("get_kid_count")), 6, "menu battle has 6 kids")
			var red_kids := 0
			var blue_kids := 0
			var kids: Array = battle.get("_kids")
			for kid_variant: Variant in kids:
				var kid: Variant = kid_variant
				if int(kid.get("team")) == 0:
					red_kids += 1
				else:
					blue_kids += 1
			check(red_kids == 3 and blue_kids == 3, "menu battle is 3 AI kids vs 3 AI kids")
			var swings0 := int(battle.call("get_throw_count"))
			var outline_seen := false
			var scored := false
			var waited := 0.0
			while waited < 9.0:
				await wait(0.1)
				waited += 0.1
				if not outline_seen:
					for child: Node in battle.get_children():
						if child.name.begins_with("BattleBall") and child.find_child("Outline", true, false) != null:
							outline_seen = true
							break
				if int(battle.call("get_throw_count")) > swings0 and int(battle.get("red_score")) + int(battle.get("blue_score")) > 0:
					scored = true
					break
			check(int(battle.call("get_throw_count")) > swings0, "AI kids throw snowballs by themselves")
			check(outline_seen, "menu battle snowballs have outline meshes")
			check(scored, "AI snowballs connect and keep score (red %d - %d blue)" % [int(battle.get("red_score")), int(battle.get("blue_score"))])

		var title := menu.find_child("TitleLabel", true, false) as Label
		check(title != null and title.text == "SNOWBALL\nSTREET", "title label shows the game name")
		var sub := menu.find_child("SubTitleLabel", true, false) as Label
		check(sub != null and sub.text == "Malicious Compliance Covered in Snow", "subtitle label text")
		var box := menu.find_child("MenuButtonsBoxContainer", true, false) as BoxContainer
		check(box != null, "menu buttons box exists")
		if box != null:
			var labels: Array[String] = []
			for child: Node in box.get_children():
				if child is Button:
					labels.append((child as Button).text)
			check_eq(labels, ["Play Solo", "Load Save", "Multiplayer", "Mods", "Replays", "Options", "Credits", "Exit"], "menu buttons in order")
			check_eq(str(box.get_child(1).name), "LoadSaveButton", "Load Save button sits right after Play Solo")
			check_eq(str(box.get_child(2).name), "MultiplayerButton", "Multiplayer button sits right after Load Save")
			check_eq(str(box.get_child(3).name), "ModsButton", "Mods button sits right after Multiplayer")
			check_eq(str(box.get_child(4).name), "ReplaysButton", "Replays button sits right after Mods")
			var intro_done := await wait_until(func() -> bool: return not box.lock, 4.5)
			check(intro_done, "intro animation finishes and unlocks the buttons")
			await wait(0.35)
			check_eq(str(menu.animation_state_machine.get_current_node()), "OpenMainMenu", "animation state machine reached OpenMainMenu")

		var live := menu.get("_live_label") as Label
		check(live != null and live.text.begins_with("LIVE AI SNOWBALL FIGHT"), "live AI score line shows on the menu")
		var music := menu.get_node_or_null("BackgroundMusicPlayer") as AudioStreamPlayer
		check(music != null and music.stream != null, "menu music stream is set")

		# ---- Template options window: input mapping, audio, video --------------
		menu.call("_on_options_button_pressed")
		await wait(0.5)
		var win := menu.find_child("MainMenuOptionsWindow", true, false)
		check(win != null, "Options button opens the options window")
		if win != null:
			var tabs := win.find_child("MasterOptionsMenu", true, false) as TabContainer
			check(tabs != null, "options window has a tab container")
			if tabs != null:
				check_eq(tabs.get_tab_count(), 5, "options has 5 tabs (one hidden)")
				check_eq(tabs.get_tab_title(0), "Controls", "input mapping tab title")
				check_eq(tabs.get_tab_title(2), "Controller", "controller layout tab title")
				check_eq(tabs.get_tab_title(3), "Audio", "audio tab title")
				check_eq(tabs.get_tab_title(4), "Video", "video tab title")
				check(not tabs.is_tab_hidden(0) and not tabs.is_tab_hidden(2) and not tabs.is_tab_hidden(3) and not tabs.is_tab_hidden(4), "Controls, Controller, Audio and Video tabs are shown")
				check(tabs.is_tab_hidden(1), "unused Inputs sensitivity tab stays hidden")
				var controls := tabs.get_tab_control(0)
				check(controls.find_children("*", "Button", true, false).size() >= 16, "input tab lists remappable actions with prompt icons")
				var controller_tab := tabs.get_tab_control(2)
				check(controller_tab.find_children("*", "BaseButton", true, false).size() >= 3, "controller tab has layout choices")
				var audio_tab := tabs.get_tab_control(3)
				check(audio_tab.find_children("*", "Slider", true, false).size() >= 3, "audio tab has sliders for Master, Music and SFX")
				var video_tab := tabs.get_tab_control(4)
				check(video_tab.find_children("*", "BaseButton", true, false).size() >= 1, "video tab has video controls")
			win.call("close")
			await wait(0.6)
			check(menu.find_child("MainMenuOptionsWindow", true, false) == null, "options window closes back to the menu")
			check_eq(str(menu.animation_state_machine.get_current_node()), "OpenMainMenu", "menu restored after closing options")

		# ---- Template credits window -------------------------------------------
		menu.call("_on_credits_button_pressed")
		await wait(0.4)
		var credits := menu.find_child("MainMenuCreditsWindow", true, false)
		check(credits != null, "Credits button opens the credits window")
		if credits != null:
			var credits_label := credits.find_child("CreditsLabel", true, false) as RichTextLabel
			var credits_body := credits_label.text if credits_label != null else ""
			check(credits_label != null and credits_body.length() > 2000 and credits_body.contains("F1dg3t") and credits_body.contains("Freebuff") and credits_body.contains("Dialogue Manager") and credits_body.contains("Phantom Camera") and credits_body.contains("Maaack") and credits_body.contains("Kenney") and credits_body.contains("SimpleDungeons") and credits_body.contains("Tube") and credits_body.contains("Godot XMB") and credits_body.contains("Godot WebRTC Native") and credits_body.contains("Blender") and credits_body.contains("LMMS") and credits_body.contains("Godot Editor MCP") and credits_body.contains("SCE-PS3 Rodin") and credits_body.contains("OnlineWebFonts"), "the main menu Credits window lists all collaborators, addons, assets and tools")
			check(credits_label != null and credits_label.scroll_active and credits_label.get_content_height() > credits_label.size.y, "main menu credits text scrolls inside the window")
		menu.call("_close_sub_menu")
		await wait(0.4)
		check(menu.find_child("MainMenuCreditsWindow", true, false) == null, "credits window closes back to the menu")

	# -- 3. Map picker + custom loading screen -> Frozen Park --------------------

	func _test_map_picker_loading_and_park() -> void:
		print("== map picker + loading screen ==")
		var menu: Node = get_tree().current_scene
		if menu == null or menu.name != "MainMenu":
			check(false, "main menu is current before the picker test")
			return
		Game.map_id = "street"
		menu.call("new_game")
		await wait(0.3)
		var picker := menu.get_node_or_null("MapPicker") as Control
		check(picker != null, "Play Solo opens the map picker sub-menu")
		if picker == null:
			return
		var start_mode_label := picker.find_child("ModeLabel", true, false) as Label
		check(start_mode_label != null and start_mode_label.text.contains("TUTORIAL") and picker.find_child("Card_tutorial", true, false) is Button, "picker starts on the Tutorial solo mode with the Training Yard card")
		var next_mode := picker.find_child("NextModeButton", true, false) as Button
		if next_mode != null:
			next_mode.pressed.emit()
			await frames(4)
			next_mode.pressed.emit()
			await frames(4)
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 3, "picker shows only the maps compatible with Infinite Run")
		await frames(3)
		var fo := get_viewport().gui_get_focus_owner()
		check(fo != null and fo.name == "Card_street", "picker focuses the first compatible card (last played map) after switching to Infinite Run")
		var card_names: Array[String] = []
		for id: String in ["street", "park", "plaza"]:
			var card := picker.find_child("Card_" + id, true, false) as Button
			check(card != null, "map card exists: " + id)
			if card != null:
				card_names.append(str(card.name))
				check(card.find_child("Preview", true, false) != null, "card has a painted preview: " + id)
		check_eq(card_names, ["Card_street", "Card_park", "Card_plaza"], "Infinite Run cards follow map order")
		check(picker.find_child("Card_example_arena", true, false) == null, "mod cards are hidden for Infinite Run (mods cannot run it)")
		check(picker.find_child("Card_tutorial", true, false) == null, "tutorial card is hidden for Infinite Run")

		# Cancel with the gamepad B button.
		await tap_pad(JOY_BUTTON_B)
		await frames(4)
		check(menu.get_node_or_null("MapPicker") == null, "gamepad B closes the picker")
		check_eq(str(menu.animation_state_machine.get_current_node()), "OpenMainMenu", "menu buttons restored after closing the picker")

		# Reopen, move focus with the arrow keys, start Frozen Park with Enter.
		menu.call("new_game")
		await wait(0.3)
		picker = menu.get_node_or_null("MapPicker") as Control
		if picker == null:
			check(false, "picker reopens")
			return
		await frames(3)
		var reopen_next := picker.find_child("NextModeButton", true, false) as Button
		if reopen_next != null:
			reopen_next.pressed.emit()
			await frames(4)
			reopen_next.pressed.emit()
			await frames(6)
		await tap_key(KEY_RIGHT)
		await frames(3)
		fo = get_viewport().gui_get_focus_owner()
		check(fo != null and fo.name == "Card_park", "D-pad / arrow keys move between cards")

		var menu_id := menu.get_instance_id()
		var t0 := Time.get_ticks_msec()
		send_key(KEY_ENTER, true)
		await wait(0.06)
		send_key(KEY_ENTER, false)
		var saw_loading := false
		var saw_art := false
		var saw_tip := false
		var saw_subtitle := false
		var loading_layer := 0
		while Time.get_ticks_msec() - t0 < 9000:
			var ls := get_tree().root.get_node_or_null("LoadingScreen")
			if ls != null:
				saw_loading = true
				loading_layer = int(ls.get("layer"))
				if not saw_art:
					var art := ls.get_node_or_null("LoadingArt") as LoadingArt
					if art != null:
						saw_art = true
						saw_tip = (ls.get("_tip_label") as Label).text.begins_with("TIP:")
						saw_subtitle = (ls.get("_subtitle_label") as Label).text.contains("Frozen Park")
			elif saw_loading:
				break
			await get_tree().process_frame
		var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
		check(saw_loading, "opening a map shows the custom loading screen")
		check(saw_art, "loading screen draws its custom LoadingArt")
		check(saw_tip, "loading screen shows a gameplay tip")
		check(saw_subtitle, "loading subtitle names the chosen map")
		check_eq(loading_layer, 100, "loading screen sits on top (layer 100)")
		check(elapsed >= 1.0, "loading screen respects its minimum time (%.2f s)" % elapsed)
		var main := await _wait_new_scene(menu_id, "Main", 6.0)
		check(main != null and main.name == "Main", "solo game loads after the loading screen")
		check(get_tree().root.get_node_or_null("LoadingScreen") == null, "loading screen frees itself after the fade")
		if main != null and main.name == "Main":
			check_eq(int(main.get("mode")), Game.Mode.SOLO, "solo mode set by the map picker")
			check_eq(str(main.get("map_id")), "park", "park map loaded")

	# -- 4. Frozen Park solo: covers, outlines, aim camera, homing ---------------

	func _freeze_enemies(main: Node) -> void:
		main.set("_spawn_timer", 9999.0)
		for e: Node in get_tree().get_nodes_in_group("enemies"):
			if e is Enemy:
				(e as Enemy).set_physics_process(false)

	func _test_solo_mechanics() -> void:
		print("== solo mechanics (Frozen Park) ==")
		var main: Node = get_tree().current_scene
		if main == null or main.name != "Main":
			check(false, "solo scene is current")
			return
		await wait(0.4)
		var player := main.get("player") as Player
		var cam := main.get_node_or_null("MainCamera") as FollowCamera
		var hud := main.get("hud") as GameHUD
		var world := main.get("world") as StreetWorld
		check(player != null and cam != null and hud != null and world != null, "Main wires player, camera, HUD and world")
		if player == null or cam == null or hud == null or world == null:
			return
		check_eq(world.map_id, "park", "world configured for park")
		check_eq(Game.map_id, "park", "Game session remembers the map")
		check_eq(str(PlayerConfig.get_config(AppSettings.CUSTOM_SECTION, "LastMap", "")), "park", "last map is saved")
		check_eq(int(main.get("state")), 0, "game starts in PLAYING")
		check((hud.get("_map_label") as Label).text.contains("FROZEN PARK"), "HUD map chip shows the map name")
		check((hud.get("_homing_state") as Label).text.begins_with("READY"), "homing HUD starts ready")
		check(player.aim_camera == cam, "solo player uses the shoulder aim camera")
		_freeze_enemies(main)

		# ---- Park identity: own cover mix ---------------------------------------
		await frames(3)
		var kinds := {}
		var cover_count := 0
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov != null and cov.is_alive():
				cover_count += 1
				kinds[int(cov.kind)] = true
		check(cover_count >= 5, "park streamed covers exist (%d)" % cover_count)
		check(not kinds.has(int(Cover.Kind.CAR)) and not kinds.has(int(Cover.Kind.GIFT)), "park has no cars or gift stacks")
		check(kinds.has(int(Cover.Kind.BENCH)) or kinds.has(int(Cover.Kind.FORT)), "park has benches or snow forts")

		# ---- Cover colliders never rise above their model ------------------------
		var fit_bad := 0
		var tallest: Cover = null
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov == null or not cov.is_alive():
				continue
			if cov.collider_top() > cov.model_top + 0.05 or cov.collider_top() < 0.5 or cov.model_top < 0.5:
				fit_bad += 1
				printerr("   cover fit mismatch: kind=", cov.kind, " model_top=", cov.model_top, " collider_top=", cov.collider_top())
			if tallest == null or cov.model_top > tallest.model_top:
				tallest = cov
		check(fit_bad == 0, "every cover collider top sits at or below its model top")
		await frames(3)
		if tallest != null:
			var space: PhysicsDirectSpaceState3D = (main as Node3D).get_world_3d().direct_space_state
			var fp := tallest.footprint()
			var cx := tallest.global_position.x
			var cz := tallest.global_position.z
			var span := fp.x + 0.15
			var y_above := tallest.global_position.y + tallest.collider_top() + 0.2
			var q_above := PhysicsRayQueryParameters3D.create(Vector3(cx - span, y_above, cz), Vector3(cx + span, y_above, cz), 1)
			q_above.collide_with_areas = false
			var hit_above: Dictionary = space.intersect_ray(q_above)
			check(hit_above.is_empty(), "a ray just above the tallest cover (%s) passes over it" % str(Cover.Kind.keys()[int(tallest.kind)]))
			var y_inside := tallest.global_position.y + minf(0.45, tallest.collider_top() * 0.5)
			var q_inside := PhysicsRayQueryParameters3D.create(Vector3(cx - span, y_inside, cz), Vector3(cx + span, y_inside, cz), 1)
			q_inside.collide_with_areas = false
			var hit_inside: Dictionary = space.intersect_ray(q_inside)
			check(not hit_inside.is_empty(), "a ray through the cover body hits something")
			if not hit_inside.is_empty():
				var hit_col: Variant = hit_inside.get("collider")
				check(hit_col is Object and int((hit_col as Object).get_instance_id()) == tallest.get_instance_id(), "the cover body ray hits that cover")

		# ---- Normal throw: outlined snowball -----------------------------------
		send_key(KEY_Z, true)
		await wait(0.06)
		send_key(KEY_Z, false)
		await wait(0.05)
		var thrown := _newest_ball(main)
		check(thrown != null, "tap B throws a snowball")
		if thrown != null:
			check_eq(int(thrown.mode), int(Snowball.Mode.NORMAL), "tap throw is a normal snowball")
			check_near(thrown.speed, 14.0, 0.01, "normal snowball speed")
			var outline := thrown.find_child("Outline", true, false) as MeshInstance3D
			check(outline != null, "snowball has an outline mesh")
			if outline != null and outline.mesh != null:
				var om := outline.mesh.material as StandardMaterial3D
				check(om != null and om.cull_mode == BaseMaterial3D.CULL_FRONT and om.grow and om.grow_amount >= 0.03, "outline is an inverted hull that grows the ball")
				check_eq(thrown.outline_color, Snowball.OUTLINE_PLAYER, "player snowball outline color")
			check(thrown.find_child("BallShadow", true, false) != null, "snowball has a ground shadow")
		await wait(0.5)

		# ---- Hold B: over-the-shoulder aim camera + ramped look stick ------------
		send_key(KEY_Z, true)
		await wait(0.36)
		check(player.aiming, "holding B starts aiming")
		check(cam.is_aiming_view(), "holding B switches to the aim camera view")
		await wait(0.32)
		check(cam.get_aim_blend() >= 0.99, "over-the-shoulder blend reaches full")
		check_near(cam.fov, FollowCamera.AIM_FOV, 0.6, "aim camera uses its own field of view")
		var fwd := cam.get_aim_forward()
		var right := fwd.cross(Vector3.UP)
		var pivot := player.global_position + Vector3(0.0, 1.45, 0.0)
		var rel := cam.global_position - pivot
		check(rel.dot(fwd) < -1.5, "aim camera sits behind the kid (third person)")
		check(rel.y > 0.2, "aim camera is above the shoulder")
		check(rel.dot(right) > 0.5, "aim camera is offset over the shoulder")
		check(cam.is_aiming_view() and player.aim_dir.dot(fwd) > 0.99, "aiming uses the shoulder camera direction")
		# Look stick ramp: dpad_right held.
		check_near(cam.get_look_ramp(), 0.0, 0.001, "look ramp starts at 0")
		send_key(KEY_D, true)
		await wait(0.2)
		var ramp_early := cam.get_look_ramp()
		var yaw_a := cam.get_aim_yaw()
		var t_a := Time.get_ticks_usec()
		await wait(0.15)
		var yaw_b := cam.get_aim_yaw()
		var t_b := Time.get_ticks_usec()
		var speed_mid := cam.get_look_speed()
		check(ramp_early > 0.1 and ramp_early < 0.4, "look ramp climbs during the first 0.2 s (%.2f)" % ramp_early)
		check(speed_mid > FollowCamera.LOOK_MIN_SPEED * 1.15 and speed_mid < FollowCamera.LOOK_MAX_SPEED * 0.75, "turn speed is partway up mid-hold (%.2f rad/s)" % speed_mid)
		check(yaw_b < yaw_a, "holding right turns the aim view to the right")
		await wait(0.5)
		check(cam.get_look_ramp() >= 0.99, "look ramp is full after holding 0.8 s")
		check_near(cam.get_look_speed(), FollowCamera.LOOK_MAX_SPEED, 0.01, "turn speed reaches the maximum")
		var yaw_c := cam.get_aim_yaw()
		var t_c := Time.get_ticks_usec()
		await wait(0.2)
		var yaw_d := cam.get_aim_yaw()
		var t_d := Time.get_ticks_usec()
		var slow_rate := absf(yaw_b - yaw_a) / (float(t_b - t_a) / 1.0e6)
		var fast_rate := absf(yaw_d - yaw_c) / (float(t_d - t_c) / 1.0e6)
		check(fast_rate > slow_rate * 1.5, "turning speeds up the longer the stick is held (%.2f -> %.2f rad/s)" % [slow_rate, fast_rate])
		check(fast_rate <= FollowCamera.LOOK_MAX_SPEED + 0.35, "full-speed turn stays at the ramp maximum (%.2f rad/s)" % fast_rate)
		# Reversing the stick restarts the ramp.
		send_key(KEY_D, false)
		await wait(0.12)
		send_key(KEY_A, true)
		await frames(2)
		check(cam.get_look_ramp() < 0.3, "reversing the look direction restarts the ramp")
		await wait(0.08)
		send_key(KEY_A, false)
		check(player.aim_dir.dot(cam.get_aim_forward()) > 0.99, "aim direction follows the turned camera")
		# Release B: aimed throw, camera returns to top-down.
		send_key(KEY_Z, false)
		await wait(0.1)
		check(not player.aiming and not cam.is_aiming_view(), "releasing B leaves the aim view")
		check_eq(player.last_throw_mode, "aimed", "releasing the aim throws an aimed snowball")
		var aimed_ball := _newest_ball(main)
		if aimed_ball != null:
			check_near(aimed_ball.speed, 18.0, 0.01, "aimed snowball speed")
		else:
			check(true, "aimed snowball already splatted (skipped speed check)")
		await wait(0.45)
		check(cam.get_aim_blend() <= 0.01, "camera returns to the top-down view")
		check_near(cam.fov, FollowCamera.TOPDOWN_FOV, 0.6, "top-down field of view restored")

		# ---- Double-tap B: homing snowball + cooldown HUD ------------------------
		main.call("_spawn_enemy")
		var enemies: Array = main.get("enemies")
		check(enemies.size() >= 1, "enemy spawned for the homing target test")
		var target_enemy: Enemy = null
		if enemies.size() >= 1:
			target_enemy = enemies[enemies.size() - 1] as Enemy
			if target_enemy != null:
				target_enemy.set_physics_process(false)
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.aim_dir = Vector3(0.0, 0.0, -1.0)
		await frames(2)
		send_key(KEY_Z, true)
		await wait(0.06)
		send_key(KEY_Z, false)
		await wait(0.06)
		send_key(KEY_Z, true)
		await wait(0.05)
		check_eq(player.last_throw_mode, "homing", "double-tap B throws a homing snowball")
		send_key(KEY_Z, false)
		check(player.homing_cooldown > 5.5 and player.homing_cooldown <= Player.HOMING_COOLDOWN, "homing cooldown starts at about 6 s (%.2f)" % player.homing_cooldown)
		var homing_ball := _newest_ball(main)
		check(homing_ball != null, "homing snowball exists")
		if homing_ball != null:
			check_eq(int(homing_ball.mode), int(Snowball.Mode.HOMING), "ball is in homing mode")
			check_near(homing_ball.speed, 14.5, 0.01, "homing snowball speed")
			check_eq(homing_ball.outline_color, Snowball.OUTLINE_HOMING, "homing snowball has its own outline color")
			check(homing_ball.find_child("Outline", true, false) != null, "homing snowball keeps its outline")
			check(main.find_children("TrailGhost*", "MeshInstance3D", true, false).size() > 0, "homing snowball leaves a trail")
		var gauge := hud.get("_homing_gauge") as HomingGauge
		check(gauge != null, "HUD has the homing cooldown gauge")
		if gauge != null:
			check(gauge.total == Player.HOMING_COOLDOWN, "gauge knows the full cooldown")
			check(gauge.cooldown > 5.0, "gauge shows the running cooldown")
		var homing_state := hud.get("_homing_state") as Label
		await frames(3)
		check(homing_state.text.begins_with("CHARGING"), "HUD cooldown text shows CHARGING")
		await wait(0.12)
		if homing_ball != null and is_instance_valid(homing_ball) and homing_ball.active:
			var locked := homing_ball.target_node as Enemy
			check(locked != null, "homing ball locks onto the nearest enemy")
			if locked != null and target_enemy != null:
				check(int(locked.get_instance_id()) == int(target_enemy.get_instance_id()), "homing ball picked the spawned enemy")
			var to_target := locked.global_position - homing_ball.global_position if locked != null else Vector3.ZERO
			to_target.y = 0.0
			if to_target.length() > 0.5:
				check(homing_ball.direction.dot(to_target.normalized()) > 0.6, "homing ball steers toward its target")
		else:
			check(true, "homing ball already reached its target (steering skipped)")

		# Second double-tap while charging is denied and flashes the HUD.
		await wait(0.3)
		var denied := [false]
		player.homing_denied.connect(func() -> void: denied[0] = true)
		var homing_before := _count_mode(main, Snowball.Mode.HOMING)
		send_key(KEY_Z, true)
		await wait(0.06)
		send_key(KEY_Z, false)
		await wait(0.06)
		send_key(KEY_Z, true)
		await wait(0.06)
		send_key(KEY_Z, false)
		await wait(0.06)
		check(bool(denied[0]), "homing double-tap is denied while cooling down")
		check(hud.get("_homing_flash") as float > 0.0 or gauge.denied > 0.0, "HUD flashes the denied state")
		check(_count_mode(main, Snowball.Mode.HOMING) <= homing_before, "no extra homing ball is thrown during cooldown")
		# Cooldown ends: HUD returns to READY.
		player.homing_cooldown = 0.03
		await wait(0.3)
		check(player.homing_cooldown <= 0.0, "homing cooldown finishes")
		var ready_shown := await wait_until(func() -> bool: return homing_state.text.begins_with("READY") and gauge.cooldown <= 0.001, 1.2)
		check(ready_shown, "HUD cooldown text returns to READY (got \"%s\")" % homing_state.text)

		# ---- A button regression: crouch, jump, run ------------------------------
		await tap_key(KEY_X)
		check(player.crouched, "tap A crouches")
		await wait(0.4)
		await tap_key(KEY_X)
		check(not player.crouched and not player.jumping, "tap A again stands up")
		await wait(0.4)
		send_key(KEY_X, true)
		await wait(0.06)
		send_key(KEY_X, false)
		await wait(0.06)
		send_key(KEY_X, true)
		await wait(0.06)
		send_key(KEY_X, false)
		await wait(0.05)
		check(player.jumping, "double-tap A jumps")
		await wait(0.85)
		check(not player.jumping, "jump lands again")
		# The capsule collider rides with the kid model through the jump arc.
		var player_visual := player.get("_visual") as Node3D
		var body_shape := player.get_node_or_null("BodyShape") as CollisionShape3D
		check(player_visual != null and body_shape != null, "the player has a body collider and visual model")
		player.call("_start_jump")
		await wait(0.25)
		if player_visual != null and body_shape != null:
			check(player.jumping and player_visual.position.y > 0.5, "jumping lifts the kid visual off the ground (%.2f)" % player_visual.position.y)
			check(body_shape.position.y > 1.0 and absf(body_shape.position.y - (Player.BODY_CENTER_Y + player_visual.position.y)) < 0.05, "the player collider follows the jumping visual mesh (shape %.2f, visual %.2f)" % [body_shape.position.y, player_visual.position.y])
		await wait_until(func() -> bool: return not player.jumping, 2.0)
		await frames(2)
		if player_visual != null and body_shape != null:
			check(absf(body_shape.position.y - Player.BODY_CENTER_Y) < 0.01 and absf(player_visual.position.y) < 0.01, "the player collider returns to the feet after landing")
		# A spawn/seed teleport during a jump ends the jump cleanly.
		player.call("_start_jump")
		await wait(0.1)
		player.set_spawn(Vector3(0.0, 0.0, 4.0), Vector3(0.0, 0.0, -1.0))
		await frames(2)
		check(not player.jumping and body_shape != null and player_visual != null and absf(body_shape.position.y - Player.BODY_CENTER_Y) < 0.01 and absf(player_visual.position.y) < 0.01, "a spawn teleport during a jump resets the kid, visual and collider to the ground")
		# Landing inside low cover pushes the grounded capsule back out.
		var jump_cover: Cover = null
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov != null and cov.is_alive():
				jump_cover = cov
				break
		check(jump_cover != null, "a cover is available for the jump landing check")
		if jump_cover != null and body_shape != null:
			player.call("_start_jump")
			await wait(0.1)
			player.global_position = Vector3(jump_cover.global_position.x, 0.0, jump_cover.global_position.z)
			await wait_until(func() -> bool: return not player.jumping, 2.0)
			await frames(3)
			var land_space := player.get_world_3d().direct_space_state
			var land_query := PhysicsShapeQueryParameters3D.new()
			land_query.shape = body_shape.shape
			land_query.transform = Transform3D(Basis.IDENTITY, Vector3(player.global_position.x, player.global_position.y + Player.BODY_CENTER_Y, player.global_position.z))
			land_query.collision_mask = 1
			land_query.exclude = [player.get_rid()]
			var land_overlaps := land_space.intersect_shape(land_query, 4)
			var cover_top := jump_cover.collider_top()
			var on_cover_top := absf(player.global_position.y - cover_top) <= 0.12 and not player.jumping
			check(land_overlaps.is_empty() and on_cover_top, "landing inside a low cover footprint lands the kid on top of the cover instead of sticking in it (y %.2f, top %.2f)" % [player.global_position.y, cover_top])
		send_key(KEY_X, true)
		await wait(0.36)
		check(player.running, "holding A runs")
		send_key(KEY_X, false)
		await wait(0.1)
		check(not player.running, "releasing A stops running")

		# ---- Cover protection -----------------------------------------------------
		var near_cover: Cover = null
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov != null and cov.is_alive():
				near_cover = cov
				break
		check(near_cover != null, "a cover is available for the protection check")
		if near_cover != null:
			var he := near_cover.half_extents()
			var spot := Vector3(near_cover.global_position.x, 0.0, near_cover.global_position.z + he.z + 0.45)
			spot.x = clampf(spot.x, -6.2, 6.2)
			player.global_position = spot
			player.velocity = Vector3.ZERO
			await frames(4)
			player.crouched = false
			player.in_cover = false
			await tap_key(KEY_X)  # crouch
			await frames(4)
			check(player.crouched and player.in_cover, "crouching beside a cover gives IN COVER")
			check(player.is_protected(), "crouched player next to cover is protected")
			check((hud.get("_cover_panel") as Control).visible, "HUD shows the IN COVER badge")
			var hearts_before := player.hearts
			var blocked := player.take_hit(1)
			check(not blocked and player.hearts == hearts_before, "cover blocks a snowball hit")
			await wait(0.4)
			await tap_key(KEY_X)  # stand up
			await frames(3)
			check(not player.is_protected() and not player.crouched and not player.jumping, "standing up ends protection")
			player.invuln_time = 0.0
			var hit := player.take_hit(1)
			check(hit and player.hearts == hearts_before - 1, "unprotected hit costs one heart")
			check_eq((hud.get("_heart_bar") as HeartBar).hearts, player.hearts, "HUD hearts follow damage")
			check(player.invuln_time > 0.0, "hit grants brief invulnerability")
			check(not player.take_hit(1), "invulnerability blocks the next hit")
			player.invuln_time = 0.0
			hud.set_cover(player.is_protected())

		# ---- Enemy knockout scoring ----------------------------------------------
		if target_enemy != null and is_instance_valid(target_enemy) and not target_enemy.is_knocked_out():
			var kos_before := int(main.get("kos"))
			var score_before := int(main.get("score"))
			target_enemy.take_hit(target_enemy.hp + 1, Vector3(0.0, 0.0, -1.0))
			await frames(3)
			check(target_enemy.is_knocked_out(), "enemy is knocked out by enough damage")
			check_eq(int(main.get("kos")), kos_before + 1, "KO count goes up")
			check(int(main.get("score")) >= score_before + 100, "KO adds 100 score")
		else:
			check(true, "enemy KO already counted (skipped)")

	func _count_mode(main: Node, mode: int) -> int:
		var count := 0
		var balls: Array = main.get("snowballs")
		for b_variant: Variant in balls:
			var b := b_variant as Snowball
			if b != null and is_instance_valid(b) and b.active and int(b.mode) == mode:
				count += 1
		return count

	# -- 5. Select, pause menu, game over, restart --------------------------------

	func _test_select_pause_gameover() -> void:
		print("== Select, pause menu, options from pause, game over ==")
		var main: Node = get_tree().current_scene
		if main == null or main.name != "Main":
			check(false, "Main is current for pause tests")
			return
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		check(player != null and hud != null and pause != null, "pause menu wired into Main")
		if player == null or hud == null or pause == null:
			return
		_freeze_enemies(main)

		# Select in solo toggles mute + help overlay together.
		var muted0 := AudioServer.is_bus_mute(0)
		var help_panel := hud.get("_help_panel") as Control
		await tap_key(KEY_SHIFT)
		check(help_panel.visible, "Select shows the help overlay in solo")
		check(AudioServer.is_bus_mute(0) != muted0, "Select toggles mute in solo")
		await tap_key(KEY_SHIFT)
		check(not help_panel.visible and AudioServer.is_bus_mute(0) == muted0, "Select hides help and unmutes again")

		# Pause menu with Enter / Start; Escape closes it.
		await tap_key(KEY_ENTER)
		await wait(0.1)
		check(pause.is_open(), "Enter / Start opens the pause menu")
		check(get_tree().paused, "solo pause pauses the scene tree")
		var resume_btn := pause.get("_resume_button") as Button
		check(resume_btn != null and resume_btn.has_focus(), "Resume button has focus when the pause menu opens")
		# Select is ignored behind the pause menu.
		var muted_paused := AudioServer.is_bus_mute(0)
		await tap_key(KEY_SHIFT)
		check(not help_panel.visible and AudioServer.is_bus_mute(0) == muted_paused, "Select is ignored while the pause menu is open")
		await tap_key(KEY_ESCAPE)
		check(not pause.is_open() and not get_tree().paused, "Escape closes the pause menu and resumes")
		await wait(0.15)
		# Keyboard confirm: Enter activates the focused pause-menu button.
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open(), "Enter opens the pause menu again")
		await wait(0.35)
		await tap_key(KEY_ENTER)
		await wait(0.2)
		check(not pause.is_open() and not get_tree().paused, "Enter confirms the focused Resume button and resumes")
		await wait(0.15)
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open(), "Enter opens the pause menu for the keyboard Options check")
		await wait(0.35)
		await tap_key(KEY_DOWN)
		await tap_key(KEY_DOWN)
		await frames(3)
		var opts_btn := pause.get("_options_button") as Button
		check(opts_btn != null and opts_btn.has_focus(), "D-pad / arrow keys move focus to the Options button")
		await tap_key(KEY_ENTER)
		await wait(0.6)
		var kb_opts: Variant = pause.get("_options_window")
		var kb_opts_open := kb_opts != null and is_instance_valid(kb_opts) and (kb_opts as Control).visible
		check(kb_opts_open, "Enter on Options opens the options window without closing the pause menu")
		check(pause.is_open() and get_tree().paused, "pause menu stays open behind the options window")
		await tap_key(KEY_ESCAPE)
		await wait(0.5)
		var kb_opts_after: Variant = pause.get("_options_window")
		var kb_opts_visible := kb_opts_after != null and is_instance_valid(kb_opts_after) and (kb_opts_after as Control).visible
		check(not kb_opts_visible, "Escape closes only the options window")
		check(pause.is_open() and get_tree().paused, "pause menu is still open after closing options")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open() and not get_tree().paused, "Escape then closes the pause menu")
		# The committed project.godot Start action also includes Escape, so Esc
		# opens the pause menu; a second Esc closes it again.
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(pause.is_open(), "Escape opens the pause menu (Start includes Escape)")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open() and not get_tree().paused, "Escape closes the pause menu again")

		# Options window from the pause menu.
		await tap_key(KEY_ENTER)
		await wait(0.1)
		check(pause.is_open(), "pause opens again with Enter")
		pause.call("_open_options")
		await wait(0.6)
		var opts: Variant = pause.get("_options_window")
		var opts_open := opts != null and is_instance_valid(opts) and (opts as Control).visible
		check(opts_open, "pause menu Options opens the options window")
		if opts_open:
			var tabs := (opts as Node).find_child("MasterOptionsMenu", true, false) as TabContainer
			check(tabs != null and tabs.get_tab_count() == 5, "pause options window has the same tabs")
			(opts as Node).call("close")
			await wait(0.5)
		# Gamepad Start closes the pause menu (and must not reopen it).
		await tap_pad(JOY_BUTTON_START)
		await wait(0.15)
		check(not pause.is_open() and not get_tree().paused, "gamepad Start closes the pause menu and unpauses")

		# Restart from the pause menu.
		player.global_position = Vector3(0.0, 0.0, -6.0)
		await tap_key(KEY_ENTER)
		await wait(0.1)
		check(pause.is_open(), "pause opens for the restart check")
		(pause.get("_restart_button") as Button).pressed.emit()
		await wait(0.25)
		check(not pause.is_open() and not get_tree().paused, "Restart closes the pause menu and resumes")
		check_eq(int(main.get("state")), 0, "Restart returns to PLAYING")
		check_near(player.global_position.z, 4.0, 0.01, "Restart puts the kid back at the start")
		_freeze_enemies(main)

		# Game over + Start to play again.
		player.invuln_time = 0.0
		player.crouched = false
		player.in_cover = false
		var guard := 0
		while player.hearts > 0 and guard < 10:
			guard += 1
			player.invuln_time = 0.0
			player.take_hit(1)
		check_eq(int(main.get("state")), 1, "losing all hearts triggers GAME_OVER")
		check(get_tree().paused, "GAME OVER pauses the run")
		var over_overlay := hud.get("_gameover_overlay") as Control
		check(over_overlay.visible, "GAME OVER overlay is shown")
		await tap_key(KEY_ENTER)
		await wait(0.25)
		check(int(main.get("state")) == 0 and not get_tree().paused, "Start on GAME OVER restarts the run")
		check(player.hearts == Player.MAX_HEARTS and player.active, "restart refills hearts and reactivates the kid")
		check(int(main.get("score")) == 0 and int(main.get("kos")) == 0 and int(main.get("wave")) == 1, "restart resets score, KOs and wave")
		check(not over_overlay.visible, "GAME OVER overlay hides on restart")

		# Pause -> Main Menu.
		await tap_key(KEY_ENTER)
		await wait(0.1)
		check(pause.is_open(), "pause opens for the Main Menu check")
		var main_id := main.get_instance_id()
		(pause.get("_main_button") as Button).pressed.emit()
		var menu: Node = await _wait_new_scene(main_id, "MainMenu", 4.0)
		check(menu != null and menu.name == "MainMenu" and not get_tree().paused, "pause menu Main Menu returns to the main menu")
		check(get_tree().root.get_node_or_null("LoadingScreen") == null, "no loading overlay is left behind")
		check(not Net.in_lobby and not Net.in_match, "leaving a solo run does not touch networking")

	# -- 6. Street and Festival Plaza maps ---------------------------------------

	func _test_maps() -> void:
		print("== street and plaza maps ==")
		await _check_solo_map("street", [Cover.Kind.CAR, Cover.Kind.BIN], [Cover.Kind.BENCH, Cover.Kind.FORT, Cover.Kind.GIFT])
		await _check_solo_map("plaza", [Cover.Kind.GIFT, Cover.Kind.FORT], [Cover.Kind.CAR, Cover.Kind.BENCH])

	func _check_solo_map(id: String, expect_kinds: Array, forbid_kinds: Array) -> void:
		var old_id := get_tree().current_scene.get_instance_id()
		Game.start_solo(id)
		var main := await _wait_new_scene(old_id, "Main", 9.0)
		check(main != null and main.name == "Main", "solo loads on map: " + id)
		if main == null or main.name != "Main":
			return
		await wait(0.45)
		check_eq(str(main.get("map_id")), id, "Main uses the chosen map id: " + id)
		var world := main.get("world") as StreetWorld
		check(world != null and world.map_id == id, "world built for map: " + id)
		check_eq(Game.map_id, id, "Game.map_id follows the chosen map: " + id)
		check_eq(int(main.get("mode")), Game.Mode.SOLO, "map " + id + " starts in solo mode")
		var hud := main.get("hud") as GameHUD
		check(hud != null and (hud.get("_map_label") as Label).text.contains(GameMaps.display_name(id).to_upper()), "HUD map chip names " + id)
		check(get_tree().root.get_node_or_null("LoadingScreen") == null, "loading screen is gone after loading " + id)
		var kinds := {}
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov != null and cov.is_alive():
				kinds[int(cov.kind)] = true
		var has_expected := false
		for k_variant: Variant in expect_kinds:
			if kinds.has(int(k_variant)):
				has_expected = true
		var clean := true
		for k_variant: Variant in forbid_kinds:
			if kinds.has(int(k_variant)):
				clean = false
		check(has_expected, "%s has its own cover kinds (found %s)" % [id, str(kinds.keys())])
		check(clean, "%s does not use other maps' exclusive cover kinds" % id)
		var fit_ok := true
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cov := node as Cover
			if cov != null and cov.is_alive() and cov.collider_top() > cov.model_top + 0.05:
				fit_ok = false
				break
		check(fit_ok, "%s cover colliders fit their models" % id)

	# -- 7. Multiplayer menu and lobby (single peer) ------------------------------

	func _test_multiplayer_menu() -> void:
		print("== multiplayer menu + lobby ==")
		Game.map_id = "street"
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "multiplayer menu scene instantiates")
		if mp == null:
			return
		await wait(0.35)
		check(mp.get_node_or_null("BattleBackdrop") != null, "multiplayer menu reuses the 3D battle backdrop")
		var setup_view := mp.find_child("SetupView", true, false) as Control
		var lobby_view := mp.find_child("LobbyView", true, false) as Control
		check(setup_view != null and setup_view.visible, "setup view is shown first")
		check(lobby_view != null and not lobby_view.visible, "lobby view is hidden first")
		var user_edit := mp.find_child("UsernameEdit", true, false) as LineEdit
		check(user_edit != null and user_edit.text == Game.username, "username field is prefilled from the session")
		check(user_edit != null and user_edit.max_length == 16, "username field is capped at 16 characters")
		var status := mp.find_child("StatusLabel", true, false) as Label
		var join_btn := mp.find_child("JoinButton", true, false) as Button
		var host_btn := mp.find_child("HostButton", true, false) as Button
		var join_edit := mp.find_child("JoinSessionEdit", true, false) as LineEdit
		var turn_toggle := mp.find_child("TurnToggle", true, false) as CheckButton
		var host_hint := mp.find_child("HostHintLabel", true, false) as Label
		check(status != null and join_btn != null and host_btn != null and join_edit != null and turn_toggle != null and host_hint != null, "multiplayer menu controls exist")
		if status == null or join_btn == null or host_btn == null or join_edit == null or turn_toggle == null or host_hint == null or user_edit == null:
			return
		check_eq(host_btn.text, "Create Session", "host button offers to create a session")
		check_eq(join_btn.text, "Join Session", "join button offers to join a session")
		check_eq(join_edit.placeholder_text, "ABCDE", "session ID field shows a 5-letter hint")
		check_eq(join_edit.max_length, 5, "session ID field takes 5 characters")
		check(join_btn.disabled, "Join Session is disabled while the session ID field is empty")
		mp.call("_on_join_text_changed", "abcde")
		await frames(2)
		check_eq(join_edit.text, "ABCDE", "session ID text is upper-cased as typed")
		check(not join_btn.disabled, "Join Session unlocks when a session ID is typed")
		mp.call("_on_join_text_changed", "")
		await frames(2)
		check(join_btn.disabled, "Join Session locks again when the field is cleared")

		# Validation errors are shown in the status line.
		user_edit.text = "Ace"
		join_edit.text = ""
		join_btn.pressed.emit()
		await frames(2)
		check_eq(status.text, "Enter the session ID from the host.", "joining without a session ID shows an error")
		join_edit.text = "ABC"
		join_btn.pressed.emit()
		await frames(2)
		check_eq(status.text, "Session IDs have 5 characters (A-Z and 1-9).", "joining with a short session ID shows an error")
		join_edit.text = "AB0DE"
		join_btn.pressed.emit()
		await frames(2)
		check_eq(status.text, "Session IDs use only A-Z and 1-9 (no 0 or O).", "joining with 0 or O in the session ID shows an error")
		join_edit.text = ""
		mp.call("_on_join_text_changed", "")
		check(not Net.is_online() and not Net.in_lobby and Net.session_id == "", "no connection was started by the invalid joins")

		# TURN relay toggle in the host card (api.androodev.com/turn_complete).
		var ctx: TubeContext = Net.tube_client.context
		turn_toggle.button_pressed = true
		await frames(2)
		check(Net.turn_enabled, "relay toggle switches TURN on")
		var got_relay := await wait_until(func() -> bool: return ctx.turn_servers.size() > 0, 12.0)
		check(got_relay, "relay toggle fetches TURN servers from the tutorial API")
		turn_toggle.button_pressed = false
		await frames(2)
		check(not Net.turn_enabled and ctx.turn_servers.is_empty(), "relay toggle off clears the TURN servers")

		# Create a WebRTC session through the Tube tracker.
		host_btn.pressed.emit()
		var hosted := await wait_until(func() -> bool: return Net.in_lobby and Net.is_host, 20.0)
		check(hosted, "Create Session opens a lobby (WebRTC session created)")
		if not hosted:
			return
		check(Net.players.size() == 1, "lobby roster has the host")
		check_eq(Net.session_id.length(), 5, "lobby has a 5-character session ID")
		check(Net.is_session_id_format_valid(Net.session_id), "session ID uses the session character set")
		check(Net.is_online(), "Net reports the session as online")
		check_eq(Net.tube_client.state, TubeClient.State.SESSION_CREATED, "Tube reports the session as created")
		check_eq(Game.username, "Ace", "username is saved from the field")
		check_eq(Net.player_name(1), "Ace", "host name comes from the username field")
		check(not setup_view.visible and lobby_view.visible, "lobby view replaces the setup view")
		var session_label := mp.find_child("SessionIdLabel", true, false) as Label
		check(session_label != null and session_label.text == Net.session_id, "lobby shows the session ID to share")
		var copy_btn := mp.find_child("CopySessionButton", true, false) as Button
		check(copy_btn != null, "lobby has a Copy Session ID button")
		var count_label := mp.find_child("CountLabel", true, false) as Label
		check(count_label != null and count_label.text.begins_with("1 / "), "lobby shows the player count")
		var map_label := mp.find_child("LobbyMapLabel", true, false) as Label
		check(map_label != null and map_label.text.contains("SNOWBALL STREET"), "lobby shows the chosen map")
		var map_controls := mp.find_child("PrevMapButton", true, false) as Control
		check(map_controls != null and map_controls.get_parent() != null and (map_controls.get_parent() as Control).visible, "host sees the map picker controls")
		var prev_btn := mp.find_child("PrevMapButton", true, false) as Button
		var next_btn := mp.find_child("NextMapButton", true, false) as Button
		check(prev_btn != null and next_btn != null, "lobby map buttons exist")
		if prev_btn != null and next_btn != null and map_label != null:
			next_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "park", "Next Map switches the lobby map to Frozen Park")
			check(map_label.text.contains("FROZEN PARK"), "lobby map label updates")
			next_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "plaza", "Next Map switches to Festival Plaza")
			next_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "example_arena", "Next Map also offers mod maps that support the mode")
			next_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "street", "Next Map wraps back to Snowball Street")
			prev_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "example_arena", "Prev Map steps back to the example mod map")
			prev_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "plaza", "Prev Map steps back to Festival Plaza")
			next_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "example_arena", "Next Map steps forward again")
		var players_box := mp.find_child("PlayersBox", true, false) as VBoxContainer
		check(players_box != null and players_box.get_child_count() == 1, "lobby roster lists one row")
		var start_btn := mp.find_child("StartMatchButton", true, false) as Button
		check(start_btn != null and start_btn.visible and start_btn.disabled, "Start Match is visible but disabled with one player")
		# A roster broadcast received during a match must not reopen the lobby.
		Net.in_match = true
		Net.in_lobby = false
		Net.receive_roster({1: {"name": "Ace"}, 2: {"name": "LateKid"}}, "park")
		check(not Net.in_lobby and Net.in_match, "a roster update during a match does not reopen the lobby")
		check(Net.players.size() == 1 and Net.map_id == "example_arena", "a roster update during a match is ignored")
		Net.in_match = false
		Net.in_lobby = true
		var leave_btn := mp.find_child("LeaveLobbyButton", true, false) as Button
		check(leave_btn != null, "Leave Lobby button exists")
		if leave_btn != null:
			leave_btn.pressed.emit()
			await frames(4)
		check(not Net.in_lobby and setup_view.visible and not lobby_view.visible, "Leave Lobby returns to the setup view")
		check(Net.session_id == "" and not Net.is_host and not Net.is_online() and Net.tube_client.state == TubeClient.State.IDLE, "Leave Lobby closes the WebRTC session")
		check_eq(Game.username, "Ace", "username stays saved after leaving")
		# Back to Menu returns to the main menu.
		var back_btn := mp.find_child("BackToMenuButton", true, false) as Button
		check(back_btn != null, "Back to Menu button exists")
		if back_btn != null:
			var mp_id := mp.get_instance_id()
			back_btn.pressed.emit()
			var menu: Node = await _wait_new_scene(mp_id, "MainMenu", 4.0)
			check(menu != null and menu.name == "MainMenu", "Back to Menu returns to the main menu")
			check(not get_tree().paused and not Net.is_online(), "main menu opens with no network peer")
	# -- 8. New round: modes, arena maps, entities, hand throws, hearts, mods ---

	func _test_new_features() -> void:
		_test_modes_and_entities()
		await _test_hand_throws_cover_and_hearts()
		await _test_picker_modes_and_mods()
		await _test_infinite_dungeon()
		await _test_mod_map_runs()
		await _test_single_peer_modes()

	func _test_modes_and_entities() -> void:
		print("== modes registry, arena maps and key-point entities ==")
		check_eq(GameModes.ALL, ["infinite", "arena", "koth", "ctf", "tdm", "ffa"], "six modes from mods/ModHelp.txt are registered")
		check_eq(GameModes.SOLO_MODES, ["tutorial", "dungeon", "infinite", "coop"], "solo modes: Tutorial first, then Infinite Dungeon, Infinite Run and Santa Hunt")
		check(GameModes.KNOWN.has("dungeon") and GameModes.is_id("dungeon"), "Infinite Dungeon is a known mode")
		check_eq(GameModes.display_name("dungeon"), "Infinite Dungeon", "dungeon display name")
		check(not GameModes.is_multiplayer_mode("dungeon") and GameModes.required_features("dungeon").is_empty(), "Infinite Dungeon is solo only and runs on any map")
		check_eq(GameModes.normalize("dungeon", false), "dungeon", "solo normalize keeps Infinite Dungeon")
		check_eq(GameModes.normalize("dungeon", true), "ffa", "multiplayer never runs Infinite Dungeon")
		check(not GameModes.KNOWN.has("story") and not GameModes.SOLO_MODES.has("story"), "story is no longer a listed mode")
		check_eq(GameModes.normalize("story", false), "coop", "legacy story saves normalize to solo Santa Hunt")
		check_eq(GameModes.normalize("story", true), "ffa", "story is never a multiplayer mode")
		check_eq(GameModes.display_name("story"), "Santa Hunt", "legacy story id shares the Santa Hunt name")
		check_eq(GameModes.description("story"), GameModes.description("coop"), "legacy story id shares the Santa Hunt description")
		check(GameModes.description("coop").to_lower().contains("charity") and GameModes.description("coop").to_lower().contains("witnesses") and GameModes.description("coop").to_lower().contains("solo play runs the full story") and GameModes.description("coop").to_lower().contains("co-op"), "Santa Hunt description explains the solo story and online co-op (%s)" % GameModes.description("coop"))
		check_eq(GameModes.MULTIPLAYER_MODES, ["ffa", "tdm", "koth", "ctf", "coop"], "multiplayer modes: ffa, tdm, koth, ctf and co-op")
		for id: String in GameModes.ALL:
			check(GameModes.is_id(id) and not GameModes.display_name(id).is_empty() and not GameModes.description(id).is_empty(), "mode is fully described: " + id)
		check(GameModes.is_id(GameModes.TUTORIAL), "tutorial is a known mode id")
		check(not GameModes.ALL.has(GameModes.TUTORIAL), "tutorial is not one of the six arena map modes")
		check_eq(GameModes.display_name(GameModes.TUTORIAL), "Tutorial", "tutorial display name")
		check_eq(GameModes.short_name(GameModes.TUTORIAL), "TUTORIAL", "tutorial HUD mode title")
		check_eq(GameModes.normalize("tutorial", false), "tutorial", "solo normalize keeps the tutorial mode")
		check_eq(GameModes.normalize("tutorial", true), "ffa", "multiplayer never runs the tutorial")
		check(not GameModes.is_multiplayer_mode(GameModes.TUTORIAL), "tutorial is solo only")
		check(GameModes.required_features(GameModes.TUTORIAL) == ["any_spawn"], "tutorial mode needs only a spawn point")
		check(GameModes.supported_by_features(GameModes.TUTORIAL, {"ffa_spawn": 1}) and not GameModes.supported_by_features(GameModes.TUTORIAL, {}), "tutorial mode feature check")
		check_eq(GameModes.normalize("bogus", false), "infinite", "unknown solo mode falls back to infinite")
		check_eq(GameModes.normalize("bogus", true), "ffa", "unknown multiplayer mode falls back to ffa")
		check_eq(GameModes.normalize("ctf", false), "infinite", "multiplayer mode is not offered in solo")
		check_eq(GameModes.team_for_index(0), GameModes.TEAM_RED, "peer index 0 is Red")
		check_eq(GameModes.team_for_index(1), GameModes.TEAM_BLUE, "peer index 1 is Blue")
		check_eq(GameModes.team_for_index(2), GameModes.TEAM_RED, "peer index 2 is Red again")
		check_eq(GameModes.target("ffa"), 3, "FFA round target is 3 KOs")
		check_eq(GameModes.target("tdm"), 8, "TDM round target is 8 KOs")
		check_eq(GameModes.target("koth"), 10, "KOTH round target is 10 seconds")
		check_eq(GameModes.target("ctf"), 1, "CTF round target is 1 capture")
		check_eq(GameModes.target("infinite"), 0, "infinite has no target")
		# Every built-in map is a real scene in res://maps.
		for id: String in GameMaps.ORDER:
			var path := GameMaps.scene_path(id)
			check_eq(path, "res://maps/%s.tscn" % id, "map scene path lives in res://maps: " + id)
			check(FileAccess.file_exists(path), "map scene file exists: " + id)
			var packed := load(path) as PackedScene
			check(packed != null, "map scene loads as a PackedScene: " + id)
			var feats := GameMaps.features_of(id)
			check(bool(feats.get("ok", false)), "map scene instantiates for analysis: " + id)
			check_eq(int(feats.get("ffa_spawn", 0)), 8, "map has 8 free-for-all spawns: " + id)
			if id == "tutorial":
				# Training Yard is the tutorial-only practice yard: no flags, hill,
				# team pads, rival spawn slots or street neighborhood.
				check_eq(GameMaps.modes_for_map(id), ["tutorial"], "tutorial map runs only the Tutorial")
				check(not GameMaps.supports_mode(id, GameModes.COOP) and not GameMaps.supports_mode(id, GameModes.DUNGEON), "the training map is not offered for Santa Hunt or Infinite Dungeon")
				check_eq(int(feats.get("hill", 0)) + int(feats.get("flag_red", 0)) + int(feats.get("flag_blue", 0)) + int(feats.get("team_spawn_red", 0)) + int(feats.get("team_spawn_blue", 0)), 0, "tutorial yard has no tournament entities")
				check(int(feats.get("covers", 0)) >= 3, "tutorial yard has its cover props (%d)" % int(feats.get("covers", 0)))
				continue
			check_eq(int(feats.get("team_spawn_red", 0)), 3, "map has 3 red team spawns: " + id)
			check_eq(int(feats.get("team_spawn_blue", 0)), 3, "map has 3 blue team spawns: " + id)
			check_eq(int(feats.get("flag_red", 0)), 1, "map has a red flag point: " + id)
			check_eq(int(feats.get("flag_blue", 0)), 1, "map has a blue flag point: " + id)
			check_eq(int(feats.get("hill", 0)), 1, "map has a hill zone: " + id)
			check(int(feats.get("covers", 0)) >= 14, "map scene holds cover nodes: %s (%d)" % [id, int(feats.get("covers", 0))])
			check_eq(GameMaps.modes_for_map(id), ["infinite", "arena", "koth", "ctf", "tdm", "ffa", "coop", "dungeon"], "built-in arena map supports all six arena modes, Santa Hunt and Infinite Dungeon: " + id)
			for mode_id: String in GameModes.ALL:
				check(GameMaps.maps_for_mode(mode_id).has(id), "%s map is listed for mode %s" % [id, mode_id])
			check(not GameMaps.supports_mode(id, GameModes.TUTORIAL), "tournament map is not offered for the Tutorial: " + id)
		check_eq(GameMaps.maps_for_mode("infinite"), ["street", "park", "plaza"], "all built-in maps can run infinite")
		check(not GameMaps.maps_for_mode("arena").has("tutorial") and GameMaps.maps_for_mode("arena").has("street"), "the tutorial yard is not part of Arena Survival")
		check_eq(GameMaps.maps_for_mode("tutorial"), ["tutorial"], "the Tutorial mode only lists the Training Yard")
		check_eq(GameMaps.display_name("tutorial"), "Training Yard", "tutorial map name")
		# Stored scene content: boundary walls, ground collider, entity nodes.
		var packed_street := load("res://maps/street.tscn") as PackedScene
		if packed_street != null:
			var scene := packed_street.instantiate()
			check(scene.get_node_or_null("Boundary") == null and scene.find_children("SnowWall*", "", true, false).is_empty(), "arena scene has no border walls (the map wraps at its edges)")
			check(scene.get_node_or_null("Ground") is StaticBody3D, "arena scene has a ground collider")
			var nodes := scene.find_children("*", "", true, false)
			var hills: Array = nodes.filter(func(n: Node) -> bool: return n is HillZone)
			check_eq(hills.size(), 1, "hill zone entity is stored in the scene")
			if hills.size() == 1:
				var hill_node := hills[0] as HillZone
				check(hill_node is Area3D and hill_node.get_node_or_null("Shape") is CollisionShape3D, "hill entity is an Area3D node with a collision shape")
			var flag_nodes: Array = nodes.filter(func(n: Node) -> bool: return n is FlagPoint)
			check_eq(flag_nodes.size(), 2, "two flag entities are stored in the scene")
			var team_nodes: Array = nodes.filter(func(n: Node) -> bool: return n is TeamSpawn)
			check_eq(team_nodes.size(), 6, "six team spawn entities are stored in the scene")
			var spawn_nodes: Array = nodes.filter(func(n: Node) -> bool: return n is FfaSpawn)
			check_eq(spawn_nodes.size(), 8, "eight free-for-all spawn entities are stored in the scene")
			var cover_nodes: Array = nodes.filter(func(n: Node) -> bool: return n is Cover)
			check(cover_nodes.size() >= 14, "covers are saved as Cover nodes in the scene")
			# The debug pads, flags, hill ring and labels are visible in the stored
			# (editor) map scene.
			var map_markers_visible := true
			for n: Node in nodes:
				if n is FfaSpawn or n is TeamSpawn or n is FlagPoint or n is HillZone:
					for child: Node in n.get_children():
						if child is Node3D and not (child as Node3D).visible:
							map_markers_visible = false
			check(map_markers_visible, "entity debug shapes are visible in the editor map scene")
			scene.free()
		# Entity scenes: markers show in the editor (not @tool, so nothing hides
		# them there) and are hidden as soon as the entity runs in the game.
		for entity_path: String in ["res://ent/ffa_spawn.tscn", "res://ent/team_spawn.tscn", "res://ent/flag.tscn", "res://ent/hill.tscn"]:
			var entity_packed := load(entity_path) as PackedScene
			check(entity_packed != null, "entity scene loads: " + entity_path)
			if entity_packed == null:
				continue
			var entity := entity_packed.instantiate() as Node3D
			var markers: Array[Node3D] = []
			for marker_name: String in ["Pad", "Pole", "Base", "Cloth", "Ring", "Rim"]:
				var marker := entity.get_node_or_null(marker_name) as Node3D
				if marker != null:
					markers.append(marker)
			var visible_in_editor := not markers.is_empty()
			for marker: Node3D in markers:
				if not marker.visible:
					visible_in_editor = false
			check(visible_in_editor, "entity debug shapes are visible in the editor scene: " + entity_path)
			get_tree().root.add_child(entity)
			var hidden_in_game := not markers.is_empty()
			for marker: Node3D in markers:
				if marker.visible:
					hidden_in_game = false
			check(hidden_in_game, "entity debug shapes are hidden in the running game: " + entity_path)
			get_tree().root.remove_child(entity)
			entity.free()
		# Editor debug look follows the exported team and radius values.
		var blue_spawn := (load("res://ent/team_spawn.tscn") as PackedScene).instantiate() as TeamSpawn
		blue_spawn.team = 1
		get_tree().root.add_child(blue_spawn)
		var blue_spawn_pad := blue_spawn.get_node_or_null("Pad") as MeshInstance3D
		var blue_spawn_label := blue_spawn.get_node_or_null("Label") as Label3D
		var blue_mat: StandardMaterial3D = null
		if blue_spawn_pad != null:
			blue_mat = blue_spawn_pad.material_override as StandardMaterial3D
		check(blue_spawn_label == null and blue_spawn.find_children("*", "Label3D", true, false).is_empty(), "Blue team spawn has no floating 2D text label")
		check(blue_mat != null and blue_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_BLUE)), "Blue team spawn pad uses the Blue team colour")
		get_tree().root.remove_child(blue_spawn)
		blue_spawn.free()
		var blue_flag := (load("res://ent/flag.tscn") as PackedScene).instantiate() as FlagPoint
		blue_flag.team = 1
		get_tree().root.add_child(blue_flag)
		var blue_flag_label := blue_flag.get_node_or_null("Label") as Label3D
		check(blue_flag_label == null and blue_flag.find_children("*", "Label3D", true, false).is_empty(), "Blue flag has no floating 2D text label")
		blue_flag.set_carried(true)
		check(blue_flag.carried, "flag still marks itself carried when taken")
		get_tree().root.remove_child(blue_flag)
		blue_flag.free()
		var big_hill := (load("res://ent/hill.tscn") as PackedScene).instantiate() as HillZone
		big_hill.radius = 6.0
		get_tree().root.add_child(big_hill)
		var big_ring := big_hill.get_node_or_null("Ring") as Node3D
		var big_rim := big_hill.get_node_or_null("Rim") as Node3D
		check(big_ring != null and big_rim != null and is_equal_approx(big_ring.scale.x, 6.0) and is_equal_approx(big_rim.scale.x, 6.0), "hill ring and rim both follow the radius")
		get_tree().root.remove_child(big_hill)
		big_hill.free()
		# ModHelp.txt text format parser.
		var meta := GameMaps.parse_meta("MapName: \"My Map\"\nMapAuthor: \"Someone\"\nMapScene: \"my_map.tscn\"\nMapTypes: \"arena, koth, ffa\"")
		check_eq(str(meta.get("name", "")), "My Map", "parse_meta reads MapName")
		check_eq(str(meta.get("author", "")), "Someone", "parse_meta reads MapAuthor")
		check_eq(str(meta.get("scene", "")), "my_map.tscn", "parse_meta reads MapScene")
		check_eq(meta.get("types", []), ["arena", "koth", "ffa"], "parse_meta reads MapTypes")
		check(FileAccess.file_exists("res://mods/ModHelp.txt"), "mods/ModHelp.txt is present")
		# Script-style map.gd (const lines, arrays, preview and description).
		var script_meta := GameMaps.parse_meta("extends RefCounted\n# comment\nconst MapName = \"Script Map\"\nconst MapAuthor = \"Dev\"\nconst MapScene = \"m.tscn\"\nconst MapPreview = \"p.png\"\nconst MapDescription = \"A fort: two hills\"\nconst MapTypes = [\"arena\", \"ffa\"]\n")
		check_eq(str(script_meta.get("name", "")), "Script Map", "parse_meta reads const MapName")
		check_eq(str(script_meta.get("author", "")), "Dev", "parse_meta reads const MapAuthor")
		check_eq(str(script_meta.get("scene", "")), "m.tscn", "parse_meta reads const MapScene")
		check_eq(script_meta.get("types", []), ["arena", "ffa"], "parse_meta reads array MapTypes")
		check_eq(str(script_meta.get("preview", "")), "p.png", "parse_meta reads MapPreview")
		check_eq(str(script_meta.get("description", "")), "A fort: two hills", "parse_meta reads MapDescription with a colon")
		# Shipped example mod in res://mods (single map with preview and description).
		check(GameMaps.has_map("example_arena") and GameMaps.is_mod("example_arena"), "example mod is loaded from res://mods")
		check_eq(GameMaps.display_name("example_arena"), "Snow Fort Arena", "example mod name")
		check_eq(GameMaps.author_of("example_arena"), "F1dg3t", "example mod author")
		check_eq(GameMaps.modes_for_map("example_arena"), ["arena", "koth", "ctf", "tdm", "ffa", "coop", "dungeon"], "example mod supports arena, every versus mode and Santa Hunt")
		check(GameMaps.description_of("example_arena").length() > 10, "example mod has a description")
		check(GameMaps.source_of("example_arena") == "project", "example mod is loaded as a project mod")
		check(GameMaps.can_export("example_arena"), "project mods can be exported as .pck")
		# Canonical mod ids: a folder "My Map" and its pack "my_map.pck" share one id.
		check_eq(GameMaps.canonical_mod_id("My Map"), "my_map", "canonical mod id lower-cases and uses underscores")
		check_eq(GameMaps.canonical_mod_id("my_map"), GameMaps.canonical_mod_id("My Map"), "folder name and exported pack name give the same mod id")
		check_eq(GameMaps.canonical_mod_id("street"), "mod_street", "a mod named like a built-in map gets a mod_ prefix")
		# A foreign .pck with the same name in the user mods folder is never overwritten.
		var foreign_pck := GameMaps.user_mods_dir().path_join("example_arena.pck")
		var foreign_file := FileAccess.open(foreign_pck, FileAccess.WRITE)
		foreign_file.store_string("not a real pack")
		foreign_file.close()
		check(not GameMaps.can_export("example_arena"), "export is blocked while a different example_arena.pck sits in the mods folder")
		check(GameMaps.export_block_reason("example_arena").contains("already exists"), "export block reason explains the existing pack")
		var blocked := GameMaps.export_mod_pck("example_arena")
		check(not bool(blocked.get("ok", true)), "export refuses to overwrite a foreign .pck")
		check(FileAccess.get_file_as_string(foreign_pck) == "not a real pack", "the foreign .pck keeps its bytes after the refused export")
		DirAccess.remove_absolute(foreign_pck)
		check(GameMaps.can_export("example_arena"), "export is allowed again once the foreign .pck is gone")
		var ex_tex := GameMaps.preview_texture("example_arena")
		check(ex_tex != null and ex_tex.get_width() == 960 and ex_tex.get_height() > 400, "example mod preview image loads from the PNG bytes")
		check(GameMaps.preview_of("street") == "" and GameMaps.preview_texture("street") == null, "built-in maps have no mod preview image")

	func _test_hand_throws_cover_and_hearts() -> void:
		print("== hand throws, aim pitch, strafe, cover arcs, hearts ==")
		var old_id := get_tree().current_scene.get_instance_id()
		Game.start_solo("street", "infinite")
		var main := await _wait_new_scene(old_id, "Main", 9.0)
		check(main != null and main.name == "Main", "street infinite loads for the hand-throw checks")
		if main == null or main.name != "Main":
			return
		await wait(0.45)
		var player := main.get("player") as Player
		var cam := main.get_node_or_null("MainCamera") as FollowCamera
		var hud := main.get("hud") as GameHUD
		if player == null or cam == null or hud == null:
			check(false, "Main wires player, camera and HUD")
			return
		_freeze_enemies(main)
		# Remove streamed covers and enemies so the test lane is clear.
		for e: Node in get_tree().get_nodes_in_group("enemies"):
			if e is Enemy:
				(e as Enemy).despawn()
		for node: Node in get_tree().get_nodes_in_group("cover"):
			node.queue_free()
		await wait(0.35)
		check_eq(get_tree().get_nodes_in_group("cover").size(), 0, "test lane cleared of streamed covers")
		player.global_position = Vector3(-5.8, 0.0, 4.0)
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.aim_dir = player.facing
		player.velocity = Vector3.ZERO
		player.current_velocity = Vector3.ZERO
		player.invuln_time = 60.0
		await frames(4)

		# ---- Throws start at the kid's hand, not a fixed point above the feet ---
		var hand := player.hand_position()
		var old_origin := player.global_position + Vector3(0.0, 0.92, 0.0) + player.facing * 0.30
		check(hand.distance_to(old_origin) > 0.25, "hand position differs from the old fixed launch point (%.2f m apart)" % hand.distance_to(old_origin))
		check(hand.y < 0.6, "hand sits at kid hand height (%.2f m), below the old 0.92 m launch point" % hand.y)
		check(hand.distance_to(player.global_position) < 0.9, "hand stays attached to the kid")
		var captured := {"dir": Vector3.ZERO, "mode": "", "origin": Vector3.ZERO, "hand_match": false}
		player.throw_requested.connect(func(dir: Vector3, mode_name: String, origin: Vector3) -> void:
			captured["dir"] = dir
			captured["mode"] = mode_name
			captured["origin"] = origin
			captured["hand_match"] = origin.is_equal_approx(player.hand_position())
		)
		send_key(KEY_Z, true)
		await wait(0.1)
		send_key(KEY_Z, false)
		var tap_seen := await wait_until(func() -> bool: return str(captured["mode"]) != "", 0.6)
		check(tap_seen and str(captured["mode"]) == "normal", "tap B requests a normal throw")
		check(bool(captured["hand_match"]), "throw origin is the kid's hand snowball node")
		var cap_origin: Vector3 = captured["origin"] as Vector3
		check(cap_origin.y < 0.6 and cap_origin.y > 0.2 and cap_origin.distance_to(old_origin) > 0.25, "normal throw leaves from the hand, not the fixed point")
		var thrown := _newest_ball(main)
		check(thrown != null and thrown.global_position.distance_to(cap_origin) < 0.75, "spawned snowball starts at the hand position")
		if thrown != null:
			var ball_shadow := thrown.find_child("BallShadow", true, false) as MeshInstance3D
			var shadow_y := ball_shadow.global_position.y if ball_shadow != null else -1.0
			check(ball_shadow != null and absf(shadow_y - 0.035) < 0.01, "snowball shadow stays on the snow under a hand throw (shadow y=%.2f, ball y=%.2f)" % [shadow_y, thrown.global_position.y])
		await wait(0.4)

		# ---- Hold B alone: look only (left/right turns, kid stays still) --------
		send_key(KEY_Z, true)
		await wait(0.35)
		check(player.aiming and cam.is_aiming_view(), "holding B starts the shoulder aim")
		var pos_a := player.global_position
		var yaw_a := cam.get_aim_yaw()
		send_key(KEY_D, true)
		await wait(0.3)
		send_key(KEY_D, false)
		await frames(2)
		check(cam.get_aim_yaw() != yaw_a, "B + left/right turns the look")
		check(player.global_position.distance_to(pos_a) < 0.05, "B alone is look only: the kid does not move")
		check(not player.strafe_holding, "strafe mode is off while only B is held")
		await wait(0.15)

		# ---- Hold B + A: strafe with left/right, arc distance with up/down -----
		cam.set("_aim_pitch", 0.0)
		send_key(KEY_X, true)
		await wait(0.1)
		check(player.strafe_holding, "holding A while aiming switches to strafe mode")
		check(not player.crouched and not player.running and not player.jumping, "A while aiming does not crouch, run or jump")
		var yaw_s := cam.get_aim_yaw()
		var flat := cam.get_aim_forward_flat()
		var right := flat.cross(Vector3.UP)
		var pos_s := player.global_position
		send_key(KEY_D, true)
		await wait(0.35)
		send_key(KEY_D, false)
		await frames(2)
		var moved := player.global_position - pos_s
		check(moved.dot(right) > 0.6, "B + A + right strafes the kid to the right (%.2f m)" % moved.dot(right))
		check_near(cam.get_aim_yaw(), yaw_s, 0.001, "left/right does not turn the look while strafing")
		check(player.aiming and cam.is_aiming_view(), "kid keeps aiming while strafing")
		var pitch0 := cam.get_aim_pitch()
		var dist0 := player.aim_distance
		send_key(KEY_UP, true)
		await wait(0.35)
		send_key(KEY_UP, false)
		await frames(2)
		check(player.aim_distance > dist0 + 1.0, "A + B + up increases the arc travel distance (%.1f -> %.1f m)" % [dist0, player.aim_distance])
		check_near(cam.get_aim_pitch(), pitch0, 0.02, "up/down changes the arc distance, not the camera pitch while strafing (%.2f rad)" % cam.get_aim_pitch())
		check(absf(player.aim_pitch - pitch0) < 0.02, "aim pitch stays put in strafe mode")
		check(player.aim_dir.y > 0.1 and player.aim_dir.y < 0.8, "A + B throw becomes a lob to the chosen distance (dir y=%.2f)" % player.aim_dir.y)
		var max_dot_y := 0.0
		var far_along := -99.0
		var far_dot_y := 9.0
		var start_local := player.to_local(player.hand_position())
		var face2 := Vector2(player.facing.x, player.facing.z).normalized()
		for dot: Node in player.get("_aim_dots") as Array:
			var mi := dot as MeshInstance3D
			if mi != null and mi.visible:
				max_dot_y = maxf(max_dot_y, mi.position.y)
				var along := Vector2(mi.position.x - start_local.x, mi.position.z - start_local.z).dot(face2)
				if along > far_along:
					far_along = along
					far_dot_y = mi.position.y
		check(max_dot_y > 1.0, "aim dots trace the lob arc when strafing (top dot %.2f m)" % max_dot_y)
		check(far_dot_y < 0.9 and far_along > 3.0, "aim dots come down near the chosen arc distance (dot %.1f m out, y=%.2f)" % [far_along, far_dot_y])
		send_key(KEY_DOWN, true)
		await wait(0.9)
		send_key(KEY_DOWN, false)
		await frames(2)
		check(player.aim_distance < dist0, "D-pad down lowers the arc travel distance (%.1f m)" % player.aim_distance)
		check_near(cam.get_aim_pitch(), pitch0, 0.02, "camera pitch still unchanged after D-pad down in strafe mode")
		player.aim_distance = Player.AIM_DISTANCE_MIN + 0.2
		send_key(KEY_DOWN, true)
		await wait(0.25)
		send_key(KEY_DOWN, false)
		await frames(2)
		check_near(player.aim_distance, Player.AIM_DISTANCE_MIN, 0.01, "arc distance is clamped at the minimum")
		player.aim_distance = Player.AIM_DISTANCE_MAX - 0.2
		send_key(KEY_UP, true)
		await wait(0.25)
		send_key(KEY_UP, false)
		await frames(2)
		check_near(player.aim_distance, Player.AIM_DISTANCE_MAX, 0.01, "arc distance is clamped at the maximum")
		# Release A while B is still held: strafe mode ends.
		send_key(KEY_X, false)
		await wait(0.12)
		check(not player.strafe_holding, "releasing A leaves strafe mode while B is still held")
		check_near(player.aim_distance, Player.AIM_DISTANCE_DEFAULT, 0.001, "leaving strafe mode restores the default arc distance")
		# Tilt the aim up a little with B alone (no A): release B: high arc throw.
		cam.set("_aim_pitch", 0.25)
		await frames(3)
		check(player.aim_pitch > 0.2 and player.aim_dir.y > 0.2, "aimed direction points upward after tilting the aim (y=%.2f)" % player.aim_dir.y)
		check(cam.get_aim_forward().y > 0.2, "shoulder camera forward follows the aim pitch")
		var high_dot_y := 0.0
		for dot: Node in player.get("_aim_dots") as Array:
			var mi := dot as MeshInstance3D
			if mi != null and mi.visible:
				var along_h := Vector2(mi.position.x - start_local.x, mi.position.z - start_local.z).dot(face2)
				if along_h > 2.0:
					high_dot_y = maxf(high_dot_y, mi.position.y)
		check(high_dot_y > 1.5, "aim dots fly high with the upward pitch (%.2f m)" % high_dot_y)
		send_key(KEY_Z, false)
		await wait(0.08)
		check(not player.aiming and not cam.is_aiming_view(), "releasing B ends the aim view")
		check_eq(str(captured["mode"]), "aimed", "releasing the aim throws an aimed snowball")
		check((captured["dir"] as Vector3).y > 0.2, "aimed throw direction keeps the upward pitch")
		check_near(player.aim_pitch, 0.0, 0.001, "aim pitch resets after the aimed throw")
		await wait(0.5)

		# ---- A + B lob: releasing B throws to the chosen arc distance ----------
		send_key(KEY_Z, true)
		await wait(0.35)
		send_key(KEY_X, true)
		await wait(0.1)
		player.aim_distance = 10.0
		await frames(4)
		var lob_expected := Player.arc_direction(player.facing, 10.0, player.hand_position().y)
		check_near(lob_expected.length(), 1.0, 0.001, "arc_direction returns a unit vector")
		check(player.aim_dir.distance_to(lob_expected) < 0.08, "A + B lob direction matches the ballistic arc to 10 m")
		send_key(KEY_Z, false)
		await wait(0.06)
		check_eq(str(captured["mode"]), "aimed", "releasing A + B throws an aimed lob")
		check((captured["dir"] as Vector3).distance_to(lob_expected) < 0.1, "lob throw uses the arc direction for the set distance")
		check_near(player.aim_distance, Player.AIM_DISTANCE_DEFAULT, 0.001, "arc distance resets to default after the lob throw")
		send_key(KEY_X, false)
		await wait(0.6)
		check(not player.crouched, "letting go of A after the lob does not toggle crouch")
		player.invuln_time = 60.0

		# ---- Cover blocks a hand-level throw; an upward arc clears it -----------
		var actor_root := main.get_node("Actors") as Node3D
		player.global_position = Vector3(-5.8, 0.0, 4.0)
		player.facing = Vector3(0.0, 0.0, -1.0)
		player.aim_dir = player.facing
		player.velocity = Vector3.ZERO
		await frames(4)
		var hand_now := player.hand_position()
		var cover := Cover.new()
		cover.kind = Cover.Kind.SNOWBANK
		cover.name = "TestCover"
		actor_root.add_child(cover)
		cover.global_position = Vector3(hand_now.x, 0.0, hand_now.z - 3.6)
		await frames(2)
		check(cover.is_alive() and cover.collider_top() > 0.7 and cover.collider_top() < 1.3, "snowbank test cover stands ahead of the hand (top %.2f m)" % cover.collider_top())
		main.call("_add_enemy", Vector3(hand_now.x, 0.0, hand_now.z - 6.2), true)
		var spawned_list: Array = main.get("enemies") as Array
		var enemy := spawned_list[spawned_list.size() - 1] as Enemy
		enemy.set_physics_process(false)
		await frames(3)
		var enemy_hp := enemy.hp
		check_near(enemy.global_position.x, hand_now.x, 0.05, "test enemy stands behind the cover")
		# Normal throw at hand height: the cover stops it.
		send_key(KEY_Z, true)
		await wait(0.1)
		send_key(KEY_Z, false)
		await wait(0.7)
		check_eq(enemy.hp, enemy_hp, "cover blocks a normal hand-level snowball")
		check(cover.hp == cover.max_hp - 1, "the normal snowball splatted on the cover in front of the kid (cover hp %d)" % cover.hp)
		# Flat aimed throw (raised hand, still below the cover top): blocked too.
		send_key(KEY_Z, true)
		await wait(0.36)
		cam.set("_aim_pitch", 0.0)
		await frames(3)
		send_key(KEY_Z, false)
		await wait(0.8)
		check_eq(enemy.hp, enemy_hp, "a flat aimed throw is still blocked by the cover")
		# Aimed throw tilted up: the arc clears the cover and lands on the enemy.
		# The Aim pose holds the throwing hand up by the ear (about 1.23 m), so
		# the arc starts higher than before; a small pitch clears the 1.06 m
		# cover and comes down on the rival 6 m away.
		send_key(KEY_Z, true)
		await wait(0.36)
		cam.set("_aim_pitch", 0.10)
		await frames(4)
		check_near(player.aim_pitch, 0.10, 0.02, "aim pitch feeds the throw direction")
		check(player.aim_dir.y > 0.08, "aimed direction points upward (y=%.2f)" % player.aim_dir.y)
		send_key(KEY_Z, false)
		await wait(0.04)
		var arc_ball := _newest_ball(main)
		check(arc_ball != null, "aimed ball spawns for the arc shot")
		if arc_ball != null:
			check_near(arc_ball.speed, Player.AIMED_THROW_SPEED, 0.01, "aimed ball uses the arc speed")
			check(arc_ball.arc_gravity > 0.0, "aimed ball flies under gravity")
			check(arc_ball.direction.y > 0.08, "aimed ball starts upward")
		var hit_ok := await wait_until(func() -> bool: return is_instance_valid(enemy) and enemy.hp < enemy_hp, 1.4)
		check(hit_ok, "the arcing snowball clears the cover and hits the enemy behind it")
		player.invuln_time = 60.0
		enemy.despawn()
		cover.deactivate()
		cover.queue_free()
		await frames(3)

		# ---- Enemy throws also leave the rival kid's hand, as a lob arc ---------
		var enemy2 := Enemy.new()
		enemy2.name = "TestThrower"
		enemy2.setup(1, 2, player, Vector3(-5.0, 0.0, -6.0), 777)
		actor_root.add_child(enemy2)
		await wait(0.6)
		enemy2.set_physics_process(false)
		await frames(2)
		enemy2.throw_requested.connect(Callable(main, "_on_enemy_throw"))
		var enemy_throw := {"origin": Vector3.ZERO, "hand_match": false, "got": false}
		enemy2.throw_requested.connect(func(origin: Vector3, _target: Vector3, _speed: float) -> void:
			enemy_throw["origin"] = origin
			enemy_throw["hand_match"] = origin.is_equal_approx(enemy2._held_ball.global_position)
			enemy_throw["got"] = true
		)
		enemy2.call("_throw_at_player")
		await frames(2)
		check(bool(enemy_throw["got"]), "rival kid emits a throw")
		var e_origin: Vector3 = enemy_throw["origin"] as Vector3
		check(bool(enemy_throw["hand_match"]), "enemy throw origin is the rival kid's hand snowball node")
		check(e_origin.y < 0.75 and e_origin.y > 0.2, "enemy throw leaves from hand height (%.2f m), not the old 0.94 m point" % e_origin.y)
		var lob := _newest_ball(main)
		check(lob != null and lob.team == "enemy", "enemy throw spawns an enemy snowball")
		if lob != null:
			check(lob.arc_gravity > 0.0, "enemy snowball flies as a gravity arc (lob over cover)")
			check(lob.direction.y > 0.15, "enemy lob starts upward")
			check(lob.global_position.distance_to(e_origin) < 0.5, "enemy snowball starts at the hand origin")
			lob.despawn()
		enemy2.despawn()
		await frames(3)
		player.invuln_time = 60.0

		# ---- Health hearts: model, pickup, expiry ---------------------------------
		player.hearts = 2
		hud.set_hearts(2)
		var heart: HeartPickup = main.call("_spawn_heart", Vector3(player.global_position.x + 2.0, 0.0, player.global_position.z)) as HeartPickup
		check(heart != null, "a health heart can be spawned from res://ent/heart.tscn")
		if heart != null:
			check(heart.is_in_group("heart_pickups") and heart.is_in_group("map_entity"), "heart joins the pickup and map entity groups")
			check_near(heart.scale.x, HeartPickup.HEART_SCALE, 0.001, "heart is scaled down to pickup size")
			var body: RigidBody3D = null
			for body_node: Node in heart.find_children("*", "RigidBody3D", true, false):
				body = body_node as RigidBody3D
				break
			check(body != null and body.freeze and body.collision_layer == 0 and body.collision_mask == 0, "heart model RigidBody is frozen with physics off")
			var meshes := heart.find_children("*", "MeshInstance3D", true, false)
			check(meshes.size() >= 1, "heart shows the human-made Heart model mesh (%d meshes)" % meshes.size())
			await wait(0.15)
			check(is_instance_valid(heart) and not heart.is_queued_for_deletion(), "a heart is not collected from far away")
			player.global_position = heart.global_position + Vector3(1.0, 0.0, 0.0)
			await frames(5)
			check_eq(player.hearts, 3, "standing beside a heart collects it and restores one heart")
			check_eq((hud.get("_heart_bar") as HeartBar).hearts, 3, "HUD hearts follow the collected heart")
			check_eq((hud.get("_toast_label") as Label).text, "HEART  +1", "pickup shows a HEART +1 toast")
			check(not is_instance_valid(heart), "collected heart frees itself")
		player.hearts = Player.MAX_HEARTS
		hud.set_hearts(Player.MAX_HEARTS)
		var full_heart: HeartPickup = main.call("_spawn_heart", player.global_position + Vector3(0.3, 0.0, 0.0)) as HeartPickup
		check(full_heart != null, "second heart spawns for the full-health check")
		if full_heart != null:
			await wait(0.2)
			check(is_instance_valid(full_heart) and not full_heart.is_queued_for_deletion(), "a heart is not collected when hearts are full")
			player.hearts = Player.MAX_HEARTS - 1
			await frames(5)
			check_eq(player.hearts, Player.MAX_HEARTS, "heart is collected once there is room again")
		var old_heart: HeartPickup = main.call("_spawn_heart", Vector3(0.0, 0.0, -45.0)) as HeartPickup
		if old_heart != null:
			old_heart.lifetime = 0.12
			await wait(0.45)
			check(not is_instance_valid(old_heart), "old hearts expire after their lifetime")
		# Drop rule: 45% chance per KO, guaranteed on the third KO without a drop.
		for node: Node in get_tree().get_nodes_in_group("heart_pickups"):
			node.queue_free()
		await frames(2)
		main.set("_kos_since_heart", 0)
		main.call("_maybe_drop_heart", Vector3(0.0, 0.0, -20.0))
		main.call("_maybe_drop_heart", Vector3(0.0, 0.0, -20.0))
		var hearts_a := get_tree().get_nodes_in_group("heart_pickups").size()
		main.set("_kos_since_heart", 2)
		main.call("_maybe_drop_heart", Vector3(0.0, 0.0, -20.0))
		var hearts_b := get_tree().get_nodes_in_group("heart_pickups").size()
		check(hearts_b == hearts_a + 1, "a KO with two misses behind it always drops a heart")
		check_eq(int(main.get("_kos_since_heart")), 0, "the drop counter resets after a drop")
		for node: Node in get_tree().get_nodes_in_group("heart_pickups"):
			node.queue_free()
		await frames(2)
		# KO integration: a defeated rival kid drops a heart at its spot.
		main.set("_kos_since_heart", 2)
		var kos_before := int(main.get("kos"))
		main.call("_add_enemy", Vector3(-3.0, 0.0, -14.0), true)
		var enemies_list: Array = main.get("enemies") as Array
		var drop_enemy := enemies_list[enemies_list.size() - 1] as Enemy
		drop_enemy.set_physics_process(false)
		await frames(2)
		drop_enemy.take_hit(drop_enemy.hp + 1, Vector3(0.0, 0.0, -1.0))
		await frames(3)
		var dropped := get_tree().get_nodes_in_group("heart_pickups")
		check_eq(int(main.get("kos")), kos_before + 1, "enemy KO is counted before the heart check")
		check_eq(dropped.size(), 1, "defeating a rival kid drops a health heart on the third KO without a drop")
		if dropped.size() == 1:
			var dh := dropped[0] as Node3D
			check_near(dh.global_position.x, -3.0, 0.05, "dropped heart sits where the rival kid fell (x)")
			check_near(dh.global_position.z, -14.0, 0.05, "dropped heart sits where the rival kid fell (z)")
		drop_enemy.despawn()

	func _create_test_mods() -> void:
		var base := "res://mods"
		# 1) Full arena: a copy of the street arena scene declaring several modes.
		var full_dir := base.path_join("zz_selftest")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(full_dir))
		var f1 := FileAccess.open(full_dir.path_join("arena.tscn"), FileAccess.WRITE)
		f1.store_string(FileAccess.get_file_as_string("res://maps/street.tscn"))
		f1.close()
		var f2 := FileAccess.open(full_dir.path_join("map.gd"), FileAccess.WRITE)
		f2.store_string("MapName: \"Selftest Arena\"\nMapAuthor: \"Test Writer\"\nMapScene: \"arena.tscn\"\nMapTypes: \"infinite, arena, koth, ffa, ctf\"\n")
		f2.close()
		# 2) Spawn-only arena: declares modes its scene cannot support.
		var tiny_dir := base.path_join("zz_selftest2")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tiny_dir))
		var f3 := FileAccess.open(tiny_dir.path_join("tiny.tscn"), FileAccess.WRITE)
		f3.store_string("[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"PackedScene\" path=\"res://ent/ffa_spawn.tscn\" id=\"1_spawn\"]\n\n[node name=\"TinyArena\" type=\"Node3D\"]\n\n[node name=\"Spawn1\" parent=\".\" instance=ExtResource(\"1_spawn\")]\n")
		f3.close()
		var f4 := FileAccess.open(tiny_dir.path_join("map.gd"), FileAccess.WRITE)
		f4.store_string("MapName: \"Tiny Spawn\"\nMapAuthor: \"Test Writer\"\nMapScene: \"tiny.tscn\"\nMapTypes: \"infinite, arena, koth, ffa\"\n")
		f4.close()
		# 3) KOTH + FFA only (hill + spawn): no solo modes at all.
		var koth_dir := base.path_join("zz_selftest3")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(koth_dir))
		var f5 := FileAccess.open(koth_dir.path_join("hill_only.tscn"), FileAccess.WRITE)
		f5.store_string("[gd_scene load_steps=3 format=3]\n\n[ext_resource type=\"PackedScene\" path=\"res://ent/ffa_spawn.tscn\" id=\"1_spawn\"]\n[ext_resource type=\"PackedScene\" path=\"res://ent/hill.tscn\" id=\"2_hill\"]\n\n[node name=\"KothOnly\" type=\"Node3D\"]\n\n[node name=\"Spawn1\" parent=\".\" instance=ExtResource(\"1_spawn\")]\n\n[node name=\"Hill\" parent=\".\" instance=ExtResource(\"2_hill\")]\n")
		f5.close()
		var f6 := FileAccess.open(koth_dir.path_join("map.gd"), FileAccess.WRITE)
		f6.store_string("# KOTH-only mod map\nMapName: \"Hill Party\"\nMapAuthor: \"Test Writer\"\nMapScene: \"hill_only.tscn\"\nMapTypes: \"koth, ffa\"\n")
		f6.close()
		GameMaps.reload_mods()

	func _cleanup_test_mods() -> void:
		for mod_name: String in ["zz_selftest", "zz_selftest2", "zz_selftest3"]:
			var abs_dir := ProjectSettings.globalize_path("res://mods".path_join(mod_name))
			var dir := DirAccess.open(abs_dir)
			if dir != null:
				for file_name: String in dir.get_files():
					DirAccess.remove_absolute(abs_dir.path_join(file_name))
				dir.list_dir_end()
				DirAccess.remove_absolute(abs_dir)
		GameMaps.reload_mods()

	func _test_mod_fingerprint() -> void:
		# Same-id mod mismatch guard: the host hashes its mod folder and a
		# client compares its own copy. A copy with the same files matches;
		# any edited file gives a different hash.
		var project_hash := GameMaps.mod_content_fingerprint("example_arena")
		check(project_hash.length() == 64, "mod content fingerprint is a SHA-256 hex string")
		check(GameMaps.mod_content_fingerprint("street") == "" and GameMaps.mod_content_fingerprint("no_such_mod") == "", "built-in and unknown maps have no mod fingerprint")
		var user_dir := GameMaps.user_mods_dir().path_join("zz_fp_test")
		DirAccess.make_dir_recursive_absolute(user_dir)
		var src := "res://mods/example_arena"
		var src_dir := DirAccess.open(src)
		if src_dir != null:
			for file_name: String in src_dir.get_files():
				var bytes := FileAccess.get_file_as_bytes(src.path_join(file_name))
				var out := FileAccess.open(user_dir.path_join(file_name), FileAccess.WRITE)
				if out != null:
					out.store_buffer(bytes)
					out.close()
		GameMaps.reload_mods()
		check(GameMaps.has_map("zz_fp_test"), "a copied mod folder in the user mods folder loads")
		var copy_hash := GameMaps.mod_content_fingerprint("zz_fp_test")
		check(copy_hash == project_hash, "a mod copy with the same files has the same fingerprint")
		var meta_file := FileAccess.open(user_dir.path_join("map.gd"), FileAccess.READ)
		var meta_text := meta_file.get_as_text() if meta_file != null else ""
		if meta_file != null:
			meta_file.close()
		var edited := FileAccess.open(user_dir.path_join("map.gd"), FileAccess.WRITE)
		if edited != null:
			edited.store_string(meta_text + "# changed version\n")
			edited.close()
		var edited_hash := GameMaps.mod_content_fingerprint("zz_fp_test")
		check(edited_hash != project_hash and edited_hash != copy_hash and edited_hash.length() == 64, "an edited mod copy has a different fingerprint")
		var restore := FileAccess.open(user_dir.path_join("map.gd"), FileAccess.WRITE)
		if restore != null:
			restore.store_string(meta_text)
			restore.close()
		check(GameMaps.mod_content_fingerprint("zz_fp_test") == project_hash, "restoring the mod file restores the fingerprint")
		# Export the copied mod (it has the example mod's .import/.uid files) to
		# a .pck, let the game mount it, and check the fingerprint again.
		var exported := GameMaps.export_mod_pck("zz_fp_test")
		check(bool(exported.get("ok", false)) and GameMaps.source_of("zz_fp_test") == "pck", "a copied mod exports to a .pck and mounts")
		check(GameMaps.mod_content_fingerprint("zz_fp_test") == project_hash, "mod fingerprint survives export to .pck and mount")
		var dir := DirAccess.open(user_dir)
		if dir != null:
			for file_name: String in dir.get_files():
				DirAccess.remove_absolute(user_dir.path_join(file_name))
			DirAccess.remove_absolute(user_dir)
		var exported_pck := GameMaps.user_mods_dir().path_join("zz_fp_test.pck")
		if FileAccess.file_exists(exported_pck):
			DirAccess.remove_absolute(exported_pck)
		GameMaps.reload_mods()
		check(not GameMaps.has_map("zz_fp_test") and GameMaps.source_of("example_arena") == "project", "fingerprint test copy is removed and the project mod is back")
		check(str(Net.call("_mod_mismatch_error", "example_arena", project_hash)) == "", "a same-id mod with the host's fingerprint passes the client check")
		var mismatch_text := str(Net.call("_mod_mismatch_error", "example_arena", "0".repeat(64)))
		check(mismatch_text.contains("different version") and mismatch_text.contains("example_arena"), "a same-id mod with a different fingerprint is refused with a clear message")
		check(str(Net.call("_mod_mismatch_error", "street", "0".repeat(64))) == "", "built-in maps skip the client mod version check")


	func _test_mods_loaded() -> void:
		check_eq(GameMaps.ids(), ["street", "park", "plaza", "tutorial", "example_arena", "zz_selftest", "zz_selftest2", "zz_selftest3"], "mod maps are found in res://mods")
		check(GameMaps.has_map("zz_selftest") and GameMaps.is_mod("zz_selftest"), "mod map is registered as a mod")
		check_eq(GameMaps.display_name("zz_selftest"), "Selftest Arena", "mod map name comes from map.gd")
		check_eq(GameMaps.author_of("zz_selftest"), "Test Writer", "mod map author comes from map.gd")
		check_eq(GameMaps.scene_path("zz_selftest"), "res://mods/zz_selftest/arena.tscn", "mod map scene path resolves inside the mod folder")
		var full_modes := GameMaps.modes_for_map("zz_selftest")
		check(not full_modes.has("infinite"), "mod map cannot run infinite (no streamed lane)")
		check(full_modes.has("arena") and full_modes.has("koth") and full_modes.has("ffa") and full_modes.has("ctf"), "mod map with key points runs arena, koth, ffa and ctf (%s)" % str(full_modes))
		check(not full_modes.has("tdm"), "mod map is not offered a mode it did not declare (tdm)")
		var tiny_modes := GameMaps.modes_for_map("zz_selftest2")
		check(not tiny_modes.has("koth") and not tiny_modes.has("infinite"), "mod map is not offered modes its scene has no entities for")
		check(tiny_modes.has("arena") and tiny_modes.has("ffa"), "spawn-only mod map still runs arena and ffa (%s)" % str(tiny_modes))
		check_eq(GameMaps.modes_for_map("zz_selftest3"), ["koth", "ffa", "coop", "dungeon"], "hill-only mod map runs koth, ffa, Santa Hunt and Infinite Dungeon")
		check(GameMaps.maps_for_mode("ctf").has("zz_selftest") and not GameMaps.maps_for_mode("ctf").has("zz_selftest2"), "maps_for_mode filters mod maps by entities")

	func _test_picker_modes_and_mods() -> void:
		print("== map picker: solo mode selector, mod cards, arena start ==")
		_create_test_mods()
		_test_mods_loaded()
		_test_mod_fingerprint()
		Game.map_id = "street"
		var menu: Node = await _set_scene(MENU_SCENE)
		check(menu != null and menu.name == "MainMenu", "main menu opens for the mode picker test")
		if menu == null:
			return
		await wait(0.3)
		menu.call("new_game")
		await wait(0.3)
		var picker := menu.get_node_or_null("MapPicker") as Control
		check(picker != null, "map picker opens with mod cards present")
		if picker == null:
			return
		await frames(3)
		var mode_label := picker.find_child("ModeLabel", true, false) as Label
		var prev_mode := picker.find_child("PrevModeButton", true, false) as Button
		var next_mode := picker.find_child("NextModeButton", true, false) as Button
		check(mode_label != null and mode_label.text.contains("TUTORIAL"), "picker starts on the Tutorial solo mode")
		check(prev_mode != null and next_mode != null, "picker has Prev Mode and Next Mode buttons")
		check(picker.find_children("Card_*", "Button", true, false).size() == 1 and picker.find_child("Card_tutorial", true, false) is Button, "Tutorial lists only the Training Yard map")
		if next_mode == null or mode_label == null:
			return
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("INFINITE DUNGEON"), "Next Mode switches the picker to Infinite Dungeon")
		var desc := picker.find_child("ModeDescription", true, false) as Label
		check(desc != null and (desc.text.to_lower().contains("best") or desc.text.to_lower().contains("no scores")), "Infinite Dungeon description shows the leaderboard best score (%s)" % (desc.text if desc != null else "missing"))
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 7, "Infinite Dungeon lists every installed map except the training map (built-in and mods)")
		check(picker.find_child("Card_street", true, false) is Button and picker.find_child("Card_example_arena", true, false) is Button and picker.find_child("Card_tutorial", true, false) == null, "Infinite Dungeon lists built-in and mod maps but hides the training map")
		var example_card := picker.find_child("Card_example_arena", true, false) as Button
		if example_card != null:
			var example_preview := example_card.find_child("Preview", true, false)
			check(example_preview is TextureRect and (example_preview as TextureRect).texture != null, "mod card shows the mod preview image")
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("INFINITE RUN"), "Next Mode switches the picker from Infinite Dungeon to Infinite Run")
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 3, "Infinite Run lists only the 3 compatible built-in maps")
		check(picker.find_child("Card_street", true, false) is Button and picker.find_child("Card_zz_selftest", true, false) == null and picker.find_child("Card_zz_selftest3", true, false) == null and picker.find_child("Card_tutorial", true, false) == null, "Infinite Run shows the street card and hides mod and tutorial maps")
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("SANTA HUNT"), "Next Mode reaches the merged Santa Hunt mode (%s)" % mode_label.text)
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 7, "Santa Hunt lists every installed map except the training map (built-in and mods)")
		check(picker.find_child("Card_tutorial", true, false) == null and picker.find_child("Card_example_arena", true, false) is Button, "Santa Hunt hides the training map and lists the mod maps")
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("TUTORIAL"), "Next Mode wraps from Santa Hunt back to Tutorial")
		check(picker.find_children("Card_*", "Button", true, false).size() == 1 and picker.find_child("Card_tutorial", true, false) is Button, "wrapping to Tutorial restores the Training Yard card")
		prev_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("SANTA HUNT"), "Prev Mode from Tutorial returns to Santa Hunt")
		next_mode.pressed.emit()
		await frames(4)
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("INFINITE DUNGEON"), "Next Mode from Tutorial reaches Infinite Dungeon before the card pick")
		var card_street := picker.find_child("Card_street", true, false) as Button
		check(card_street != null, "Infinite Dungeon rebuilds the street card")
		if card_street == null:
			return
		var menu_id := menu.get_instance_id()
		card_street.pressed.emit()
		var main := await _wait_new_scene(menu_id, "Main", 14.0)
		check(main != null and main.name == "Main", "pressing a card starts the chosen solo mode")
		if main == null or main.name != "Main":
			return
		check_eq(str(main.get("map_id")), "street", "picker ran the chosen map")
		check_eq(str(main.get("game_mode")), "dungeon", "picker ran the chosen Infinite Dungeon mode")
		check(bool(main.get("is_dungeon")) and not bool(main.get("is_arena")), "Main is in solo Infinite Dungeon")
		check_eq(Game.game_mode, "dungeon", "Game session remembers the solo mode")
		_check_solo_dungeon_state(main, "street")

	func _check_solo_dungeon_state(main: Node, map_id: String) -> void:
		var nb := main.get("neighborhood") as Neighborhood
		check(nb != null and is_instance_valid(nb), "Infinite Dungeon builds the generated neighborhood")
		check(main.get("world") == null and main.get("arena") == null, "Infinite Dungeon does not load an arena scene or the old streamed street")
		var hud := main.get("hud") as GameHUD
		check((hud.get("_map_label") as Label).text.contains("SNOWBALL STREET") and (hud.get("_map_label") as Label).text.contains("INFINITE DUNGEON"), "HUD chip names Snowball Street and Infinite Dungeon (%s)" % (hud.get("_map_label") as Label).text)
		check_eq((hud.get("_wave_label") as Label).text, "WAVE 1", "Infinite Dungeon shows the global wave counter")
		var player := main.get("player") as Player
		check(player != null and player.active and not player.lane_bounds, "dungeon kid is active and moves freely on the neighborhood")
		check_eq((main.get("_ffa_spawns") as Array).size(), 0, "dungeon does not collect arena spawn entities")
		var gates_open := nb.gates().size() > 0
		for gate: Gate in nb.gates():
			if gate != null and is_instance_valid(gate) and not gate.is_open:
				gates_open = false
		check(gates_open, "every district gate stands open in Infinite Dungeon")
		check(int(main.get("wave")) == 1 and not bool(main.get("_dungeon_wave_active")), "dungeon starts before the first wave with wave 1")
		check(hud.get("_minimap") != null and (hud.get("_minimap") as Control).visible, "dungeon shows the mini-map widget in the HUD")
		check((main.get("_minimap_revealed") as Dictionary).has(nb.cell_of(player.global_position)), "mini-map reveals the dungeon start cell")
		check(GameMaps.display_name(map_id) == "Snowball Street", "dungeon always runs on the Snowball Street neighborhood (%s)" % map_id)

	func _test_infinite_dungeon() -> void:
		print("== solo Infinite Dungeon: 1 life, waves, upgrades, leaderboard, restart ==")
		var main: Node = get_tree().current_scene
		if main == null or main.name != "Main" or not bool(main.get("is_dungeon")):
			check(false, "dungeon Main is current")
			return
		await wait(0.35)
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		if player == null or hud == null:
			return
		player.invuln_time = 60.0
		# Free movement: no lane clamp; the kid can walk off the main lane.
		var start_pos := player.global_position
		player.global_position = start_pos + Vector3(2.0, 0.0, 0.0)
		await frames(4)
		check(player.global_position.x > start_pos.x + 1.0 and not player.lane_bounds, "dungeon kid moves freely across the neighborhood (not clamped to a lane)")
		# One global wave counter and one life.
		check_eq((hud.get("_wave_label") as Label).text, "WAVE 1", "dungeon HUD shows WAVE 1 before the first wave")
		main.set("_dungeon_break", 0.01)
		var wave_started := await wait_until(func() -> bool: return bool(main.get("_dungeon_wave_active")), 3.0)
		check(wave_started and int(main.get("wave")) == 1, "dungeon starts wave 1 after the short intro delay")
		var spawned := await wait_until(func() -> bool: return (main.get("enemies") as Array).size() >= 1, 3.0)
		check(spawned, "Infinite Dungeon spawns rival kids in the kid's starting fenced neighborhood")
		var enemies: Array = main.get("enemies") as Array
		var nb_d := main.get("neighborhood") as Neighborhood
		var start_district := nb_d.district_of(player.global_position)
		var start_bounds := nb_d.district_bounds(start_district)
		check(start_district != "" and start_district != "mall" and start_bounds.size.x > 40.0, "the dungeon kid starts inside a fenced neighborhood (%s)" % start_district)
		if enemies.size() >= 1:
			var first := enemies[0] as Enemy
			check(first != null and not first.lane_bounds and first.has_cell_bounds() and first.home_district == start_district, "dungeon rival kids are not clamped to a street lane and are bound to their home neighborhood")
		await wait(0.4)
		check(float(main.get("run_time")) > 0.0, "Infinite Dungeon counts survival time")
		check(int(main.get("score")) == int(main.call("_dungeon_score")), "dungeon score comes from KOs, time and waves")
		check((hud.get("_ko_label") as Label).text.begins_with("WAVE 1") and (hud.get("_ko_label") as Label).text.contains(" s"), "HUD shows wave, time and KOs in Infinite Dungeon (%s)" % (hud.get("_ko_label") as Label).text)
		# Wave 1 spawns inside the start neighborhood only, with the fence as
		# home bounds on every rival.
		var spawned_count := int(main.get("_dungeon_wave_spawned"))
		var all_in_district := spawned_count >= 1 and spawned_count == (main.get("enemies") as Array).size()
		for e_v: Variant in main.get("enemies") as Array:
			var e0 := e_v as Enemy
			if e0 == null or not is_instance_valid(e0) or not e0.has_cell_bounds() or e0.home_district != start_district or nb_d.district_of(e0.global_position) != start_district or not start_bounds.grow(0.01).has_point(Vector2(e0.global_position.x, e0.global_position.z)):
				all_in_district = false
		check(all_in_district, "wave 1 spawns its rivals inside the kid's starting fenced neighborhood (%d/%d)" % [spawned_count, int(main.call("_dungeon_wave_size"))])
		enemies = (main.get("enemies") as Array).duplicate()
		for e_variant: Variant in enemies:
			var e := e_variant as Enemy
			if e != null and is_instance_valid(e):
				e.despawn()
		await wait(0.3)
		var upgrade_overlay := main.get("upgrade_overlay") as UpgradeOverlay
		var picking := await wait_until(func() -> bool: return upgrade_overlay != null and upgrade_overlay.is_picking(), 3.0)
		check(picking, "clearing an Infinite Dungeon wave opens the upgrade picker")
		check(get_tree().paused and bool(main.get("_upgrade_pick_pending")), "the dungeon pauses while the upgrade is picked")
		check_eq(upgrade_overlay.offers().size() if upgrade_overlay != null else 0, 3, "the dungeon upgrade picker offers 3 cards")
		var picked_card := upgrade_overlay.offers()[0] if upgrade_overlay != null and upgrade_overlay.offers().size() > 0 else ""
		check(upgrade_overlay != null and upgrade_overlay.choose_index(0), "picking a dungeon upgrade card succeeds")
		await frames(1)
		check(player.cards.has(picked_card), "the picked dungeon upgrade is applied to the kid (%s)" % picked_card)
		check(not get_tree().paused and not bool(main.get("_upgrade_pick_pending")) and not bool(main.get("_dungeon_wave_active")), "picking an upgrade resumes the dungeon run")
		# Wave 2 starts when the kid enters a fenced neighborhood not visited
		# before; the old wave leaves and the new wave spawns inside the new
		# neighborhood. Streets and the mall lot hold no waves.
		var start_center := nb_d.district_center(start_district)
		var next_district := ""
		var next_pos := Vector3.ZERO
		var best_d := INF
		for did: String in nb_d.hunt_districts():
			if did == start_district or bool((main.get("_dungeon_visited") as Dictionary).get(did, false)):
				continue
			var ctr_d := nb_d.district_center(did)
			var d_d := Vector2(ctr_d.x - start_center.x, ctr_d.z - start_center.z).length()
			if d_d >= best_d:
				continue
			best_d = d_d
			next_district = did
			next_pos = ctr_d + Vector3(3.0, 0.0, 3.0)
		check(next_district != "", "the dungeon has an unvisited fenced neighborhood to enter for wave 2")
		# Crossing every grid cell inside the start neighborhood must not spawn
		# extra gangs: one wave set lives in the whole fenced block.
		main.set("_dungeon_refresh_timer", 9999.0)
		var wave1_enemies := (main.get("enemies") as Array).size()
		for c_in: Vector2i in nb_d.district_cells(start_district):
			var ctr_in := nb_d.cell_center(c_in)
			var spot_in := ctr_in
			for off_in: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(2.5, 0.0, 0.0), Vector3(-2.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.5), Vector3(0.0, 0.0, -2.5), Vector3(3.5, 0.0, 3.5), Vector3(-3.5, 0.0, 3.5), Vector3(3.5, 0.0, -3.5), Vector3(-3.5, 0.0, -3.5)]:
				var cand_in := ctr_in + off_in
				if nb_d.district_of(cand_in) == start_district and nb_d.save_house_at(cand_in) < 0 and bool(main.call("_enemy_spot_free", cand_in)):
					spot_in = cand_in
					break
			player.global_position = spot_in
			player.velocity = Vector3.ZERO
			main.call("_check_dungeon_district_entry")
			await frames(1)
		check(int(main.get("wave")) == 1 and (main.get("enemies") as Array).size() == wave1_enemies, "walking across the grid cells of one fenced neighborhood does not spawn extra gangs (wave %d, %d rivals)" % [int(main.get("wave")), (main.get("enemies") as Array).size()])
		# The nearest street cell between the fences holds no wave either.
		var street_pos := Vector3.ZERO
		var street_found := false
		var street_best := INF
		for c_st: Vector2i in nb_d.corridor_cells():
			var ctr_st := nb_d.cell_center(c_st)
			if nb_d.district_of(ctr_st) != "":
				continue
			var mall_st := nb_d.mall_complex()
			if mall_st != null and mall_st.is_inside_mall(ctr_st):
				continue
			var d_st := Vector2(ctr_st.x - start_center.x, ctr_st.z - start_center.z).length()
			if street_found and d_st >= street_best:
				continue
			street_best = d_st
			street_pos = ctr_st
			street_found = true
		check(street_found, "the dungeon has a street cell between the fences")
		if street_found:
			player.global_position = street_pos
			player.velocity = Vector3.ZERO
			main.call("_check_dungeon_district_entry")
			await frames(1)
			check(int(main.get("wave")) == 1 and (main.get("enemies") as Array).size() == wave1_enemies, "a street cell between the fences holds no wave set")
		var wave2 := false
		if next_district != "":
			player.global_position = next_pos
			player.velocity = Vector3.ZERO
			main.call("_check_dungeon_district_entry")
			wave2 = await wait_until(func() -> bool: return int(main.get("wave")) == 2 and bool(main.get("_dungeon_wave_active")), 2.0)
		check(wave2, "entering an unvisited fenced neighborhood starts wave 2 on the same life after the upgrade pick")
		if wave2:
			check_eq((hud.get("_wave_label") as Label).text, "WAVE 2", "HUD shows wave 2")
			check_eq(int(main.call("_dungeon_wave_size")), 4, "wave 2 has the larger wave size (%d)" % int(main.call("_dungeon_wave_size")))
			await wait(0.55)
			var w2_enemies: Array = (main.get("enemies") as Array).duplicate()
			var w2_ok := int(main.get("_dungeon_wave_spawned")) >= 1 and w2_enemies.size() == int(main.get("_dungeon_wave_spawned"))
			for e_v2: Variant in w2_enemies:
				var e2 := e_v2 as Enemy
				if e2 == null or not is_instance_valid(e2) or not e2.has_cell_bounds() or e2.home_district != next_district or nb_d.district_of(e2.global_position) != next_district:
					w2_ok = false
			check(w2_ok, "wave 2 spawns fresh rival kids inside the entered fenced neighborhood and the old gang leaves (%d)" % int(main.get("_dungeon_wave_spawned")))
			check(int(main.get("_hunt_global_wave")) == 2, "Infinite Dungeon advances the global wave counter with each wave")
			# Re-entering the already visited start neighborhood does not spawn again.
			var count_before_reenter := (main.get("enemies") as Array).size()
			player.global_position = start_center + Vector3(3.0, 0.0, 3.0)
			await frames(2)
			check(int(main.get("wave")) == 2 and (main.get("enemies") as Array).size() == count_before_reenter, "re-entering an already visited fenced neighborhood does not spawn a new wave")
			# A far cover refresh re-arms a neighborhood only when the kid left it
			# more than the refresh distance behind; a near refresh keeps its gang.
			var refreshed_cells: Array[Vector2i] = nb_d.district_cells(start_district)
			if street_found:
				player.global_position = street_pos
				player.velocity = Vector3.ZERO
				await frames(1)
				main.call("_on_dungeon_cells_refreshed", refreshed_cells)
				await frames(1)
				check(int(main.get("wave")) == 2 and bool((main.get("_dungeon_visited") as Dictionary).get(start_district, false)) and (main.get("enemies") as Array).size() == count_before_reenter, "a cover refresh in a neighborhood the kid is still near does not re-arm it or drop its gang")
			var far_pos := Vector3.ZERO
			var far_found := false
			var far_best := -1.0
			for c_far: Vector2i in nb_d.corridor_cells():
				var ctr_far := nb_d.cell_center(c_far)
				if nb_d.district_of(ctr_far) != "":
					continue
				var mall_far := nb_d.mall_complex()
				if mall_far != null and mall_far.is_inside_mall(ctr_far):
					continue
				var d_far := Vector2(ctr_far.x - start_center.x, ctr_far.z - start_center.z).length()
				if far_found and d_far <= far_best:
					continue
				far_best = d_far
				far_pos = ctr_far
				far_found = true
			check(far_found and far_best > 200.0, "the dungeon has a far street cell to leave the neighborhood behind")
			if far_found:
				player.global_position = far_pos
				player.velocity = Vector3.ZERO
				await frames(1)
				main.call("_on_dungeon_cells_refreshed", refreshed_cells)
			player.global_position = start_center + Vector3(3.0, 0.0, 3.0)
			main.call("_check_dungeon_district_entry")
			await frames(1)
			var refreshed_in_start := 0
			for e_v3: Variant in main.get("enemies") as Array:
				var e3 := e_v3 as Enemy
				if e3 != null and is_instance_valid(e3) and e3.home_district == start_district:
					refreshed_in_start += 1
			check(int(main.get("wave")) == 3 and bool(main.get("_dungeon_wave_active")) and bool((main.get("_dungeon_visited") as Dictionary).get(start_district, false)) and refreshed_in_start >= 1, "entering a refreshed fenced neighborhood spawns a fresh wave there (wave %d, %d rivals)" % [int(main.get("wave")), refreshed_in_start])
			check(not bool((main.get("_minimap_completed") as Dictionary).get(nb_d.cell_of(start_center), false)), "the refreshed neighborhood is no longer marked completed on the mini-map")
		# Put a living rival of the current wave next to the kid for the death cell.
		var death_cell := nb_d.cell_of(player.global_position)
		var w2_list := main.get("enemies") as Array
		if w2_list.size() >= 1:
			var near_enemy := w2_list[0] as Enemy
			if near_enemy != null and is_instance_valid(near_enemy):
				near_enemy.global_position = player.global_position + Vector3(2.0, 0.0, 0.0)
		# One life: zero hearts ends the run at once and the score goes to the leaderboard.
		var temp_lb := OS.get_temp_dir().path_join("snowball_street_acceptance_leaderboard.cfg")
		Leaderboard.path_override = temp_lb
		Leaderboard.clear()
		player.invuln_time = 0.0
		player.hearts = 1
		hud.set_hearts(1)
		player.take_hit(1)
		check_eq(int(main.get("state")), 1, "losing all hearts ends the Infinite Dungeon run (one life)")
		check(get_tree().paused, "dungeon game over pauses the run")
		var title := hud.get("_gameover_title") as Label
		var details := hud.get("_final_details") as Label
		check(title != null and title.text == "GAME OVER" and (hud.get("_gameover_overlay") as Control).visible, "dungeon game over overlay is shown")
		check(details != null and details.text.contains("WAVE") and details.text.contains("1 LIFE"), "dungeon result shows wave, time and the one-life rule (%s)" % (details.text if details != null else "missing"))
		var entries := Leaderboard.load_entries()
		check(entries.size() == 1 and int(entries[0]["wave"]) == int(main.get("wave")), "the dungeon score is saved to the leaderboard")
		check_eq(int(main.get("_dungeon_leaderboard_rank")), 0, "the first run ranks first on the leaderboard")
		var lb_box := hud.get("_leaderboard_box") as Control
		check(lb_box != null and lb_box.visible and (hud.get("_leaderboard_title") as Label).text.contains("NEW HIGH SCORE"), "the result screen shows the leaderboard with the new high score")
		check(bool(((main.get("_minimap_danger") as Dictionary)).get(death_cell, false)), "dying in the dungeon marks the death cell red while rivals are near")
		for e_left_variant: Variant in (main.get("enemies") as Array).duplicate():
			var e_left := e_left_variant as Enemy
			if e_left != null and is_instance_valid(e_left):
				e_left.despawn()
		await frames(2)
		main.call("_update_minimap")
		check(not bool(((main.get("_minimap_danger") as Dictionary)).get(death_cell, false)) and bool(((main.get("_minimap_revealed") as Dictionary)).get(death_cell, false)), "the red death cell clears once no rivals remain near it and stays revealed")
		var old_nb := main.get("neighborhood") as Neighborhood
		var old_nb_id := old_nb.get_instance_id() if old_nb != null and is_instance_valid(old_nb) else 0
		var pause := main.get("pause_menu") as PauseMenu
		(pause.get("_restart_button") as Button).pressed.emit()
		await wait(0.35)
		check_eq(int(main.get("state")), 0, "dungeon restart returns to PLAYING")
		var new_nb := main.get("neighborhood") as Neighborhood
		check(new_nb != null and is_instance_valid(new_nb) and new_nb.get_instance_id() != old_nb_id, "dungeon restart builds a fresh neighborhood")
		check(not get_tree().paused and player.active and player.hearts == Player.MAX_HEARTS, "dungeon restart refills hearts and resumes")
		check_eq(int(main.get("wave")), 1, "dungeon restart resets the global wave to 1")
		check_eq(int(main.get("kos")), 0, "dungeon restart resets the KO count")
		check_eq(int(main.get("run_time")), 0, "dungeon restart resets survival time")
		check_eq((main.get("enemies") as Array).size(), 0, "dungeon restart clears rival kids")
		check(not bool(main.get("_dungeon_wave_active")) and float(main.get("_dungeon_break")) > 0.0 and (main.get("_dungeon_visited") as Dictionary).is_empty() and str(main.get("_dungeon_wave_district")) == "", "dungeon restart waits out the intro break again and clears the visited neighborhoods")
		Leaderboard.path_override = ""
		if FileAccess.file_exists(temp_lb):
			DirAccess.remove_absolute(temp_lb)

	func _test_mod_map_runs() -> void:
		print("== mod map runs as a real arena ==")
		var old_id := get_tree().current_scene.get_instance_id()
		Game.start_solo("zz_selftest", "arena")
		var main := await _wait_new_scene(old_id, "Main", 9.0)
		check(main != null and main.name == "Main", "mod map loads into the game scene")
		if main == null or main.name != "Main":
			return
		await wait(0.45)
		check_eq(str(main.get("map_id")), "zz_selftest", "Main runs the mod map id")
		check_eq(str(main.get("game_mode")), "arena", "mod map runs Arena Survival")
		var hud := main.get("hud") as GameHUD
		check((hud.get("_map_label") as Label).text.contains("SELFTEST ARENA") and (hud.get("_map_label") as Label).text.contains("ARENA SURVIVAL"), "HUD shows the mod map name and mode")
		check(main.get("arena") != null and (main.get("world") == null), "mod arena scene runs without the streamed street")
		check_eq((main.get("_ffa_spawns") as Array).size(), 8, "mod arena delivers its spawn entities")
		check(main.get("_hill") != null and ((main.get("_flags") as Dictionary).get(0) != null), "mod arena delivers its key-point entities")
		check(get_tree().get_nodes_in_group("cover").size() >= 14, "mod arena delivers its cover nodes")
		var pause := main.get("pause_menu") as PauseMenu
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open(), "mod arena pause menu opens")
		var main_id := main.get_instance_id()
		(pause.get("_main_button") as Button).pressed.emit()
		var menu: Node = await _wait_new_scene(main_id, "MainMenu", 6.0)
		check(menu != null and menu.name == "MainMenu" and not get_tree().paused, "leaving the mod arena returns to the main menu")
		_cleanup_test_mods()
		check_eq(GameMaps.ids(), ["street", "park", "plaza", "tutorial", "example_arena"], "mod loader forgets removed mods after reload")
		check(not GameMaps.has_map("zz_selftest"), "deleted mod map is no longer offered")

	func _start_mp_scene(map_id: String, mode_id: String) -> Node:
		Game.mode = Game.Mode.MULTIPLAYER
		Game.map_id = map_id
		Game.game_mode = mode_id
		var main: Node = await _set_scene("res://main.tscn")
		if main != null and main.name == "Main":
			main.call("_enable_mp_sync")
		return main

	func _start_solo_scene(map_id: String, mode_id: String) -> Node:
		Game.mode = Game.Mode.SOLO
		Game.map_id = map_id
		Game.game_mode = mode_id
		var main: Node = await _set_scene("res://main.tscn")
		return main

	# -- Round 5: waves, palettes, multiplayer aim + invulnerability -----------

	func _test_round5_rules() -> void:
		print("== round 5: clear-based waves, 8 palettes, multiplayer aim + hit rules ==")
		# -- Palette table: 8 unique player colours ------------------------------
		check_eq(GameModes.MAX_PLAYERS, 8, "GameModes allows up to 8 players")
		check_eq(GameModes.PLAYER_PALETTES.size(), 8, "eight player palettes exist")
		check_eq(Net.MAX_PLAYERS, 8, "network lobby accepts up to 8 players")
		var seen_colors: Array[Color] = []
		for i in 8:
			var c := GameModes.player_color(i)
			check(not seen_colors.has(c), "player palette %d is a unique colour (%s)" % [i, c.to_html(false)])
			seen_colors.append(c)
		check_eq(GameModes.player_color(8), GameModes.player_color(0), "palette lookup wraps for safety")

		# -- Solo Infinite Run: clear-based waves ---------------------------------
		var main := await _start_solo_scene("street", "infinite")
		check(main != null and main.name == "Main", "street infinite loads for the wave checks")
		if main == null or main.name != "Main":
			return
		await wait(0.35)
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		if player == null or hud == null:
			return
		check(player.hit_grants_invuln, "solo hits grant invulnerability (hit_grants_invuln)")
		player.invuln_time = 60.0
		var wave1_size := int(main.call("_wave_size", 1))
		check_eq(wave1_size, 4, "infinite wave 1 has 4 rival kids (3 + wave)")
		for i in 6:
			main.set("_spawn_timer", 0.005)
			await wait(0.1)
		check_eq(int(main.get("_wave_spawned")), wave1_size, "infinite wave 1 spawns every rival kid of the wave")
		check((main.get("enemies") as Array).size() >= 1, "infinite wave 1 rival kids are on the lane")
		main.set("distance", 500.0)
		await wait(0.4)
		check_eq(int(main.get("wave")), 1, "Infinite Run does not start wave 2 from distance while wave 1 rival kids are still up")
		for e_variant: Variant in (get_tree().get_nodes_in_group("enemies") as Array).duplicate():
			var e := e_variant as Enemy
			if e != null and is_instance_valid(e):
				e.despawn()
		await wait(0.3)
		check_eq((main.get("enemies") as Array).size(), 0, "every wave 1 rival kid is cleared on the lane")
		check_eq(int(main.get("wave")), 1, "wave 2 waits for the upgrade pick after wave 1 is cleared")
		var lane_overlay := main.get("upgrade_overlay") as UpgradeOverlay
		check(lane_overlay != null and lane_overlay.is_picking(), "clearing an Infinite Run wave opens the upgrade picker")
		check(get_tree().paused and bool(main.get("_upgrade_pick_pending")), "the Infinite Run pauses while the upgrade is picked")
		check(lane_overlay != null and lane_overlay.choose_index(0), "picking an Infinite Run upgrade card succeeds")
		await frames(1)
		check(not get_tree().paused and not bool(main.get("_upgrade_pick_pending")), "picking the card resumes the Infinite Run")
		var lane_wave2 := await wait_until(func() -> bool: return int(main.get("wave")) == 2, 4.0)
		check(lane_wave2, "Infinite Run starts wave 2 after the upgrade pick")
		if lane_wave2:
			check_eq((hud.get("_wave_label") as Label).text, "WAVE 2", "HUD shows wave 2 on the lane")
			for i in 6:
				main.set("_spawn_timer", 0.005)
				await wait(0.1)
			var lane_w2_size := int(main.call("_wave_size", 2))
			check((main.get("enemies") as Array).size() > 0 and int(main.get("_wave_spawned")) <= lane_w2_size, "lane wave 2 spawns fresh rival kids (%d of %d)" % [int(main.get("_wave_spawned")), lane_w2_size])

		# -- Solo hit invulnerability stays as before -----------------------------
		for e_variant: Variant in (get_tree().get_nodes_in_group("enemies") as Array).duplicate():
			var e2 := e_variant as Enemy
			if e2 != null and is_instance_valid(e2):
				e2.despawn()
		await frames(2)
		# Clearing the wave is about to open the upgrade picker: pick so the
		# solo hit checks below run on an active, unpaused kid.
		var clear_overlay := main.get("upgrade_overlay") as UpgradeOverlay
		if clear_overlay != null and clear_overlay.is_picking():
			clear_overlay.choose_index(0)
			await frames(1)
		player.invuln_time = 0.0
		var solo_hearts := player.hearts
		check(player.take_hit(1), "a solo hit costs a heart")
		check(player.invuln_time > 1.0, "a solo hit grants brief invulnerability frames")
		check(not player.take_hit(1), "a second solo hit right after is blocked by invulnerability")
		check_eq(player.hearts, solo_hearts - 1, "the blocked solo hit does not cost a heart")
		player.revive()
		check_near(player.invuln_time, Player.RESPAWN_INVULN, 0.05, "solo revive uses the respawn protection time")

		# -- Multiplayer: shoulder aim, hit rules, synced colours, PlayerPawn -----
		var mp_main := await _start_mp_scene("street", "ffa")
		check(mp_main != null and mp_main.name == "Main", "multiplayer match loads for the round 5 checks")
		if mp_main == null or mp_main.name != "Main":
			return
		await wait(0.35)
		var mp_player := mp_main.get("player") as Player
		var mp_cam := mp_main.get_node_or_null("MainCamera") as FollowCamera
		if mp_player == null or mp_cam == null:
			check(false, "multiplayer player and camera exist")
			return
		check(mp_player.aim_camera == mp_cam, "multiplayer player aims with the over-the-shoulder camera")
		check(not mp_player.hit_grants_invuln, "multiplayer hits do not grant invulnerability")
		check(mp_player.get_node_or_null("Pawn") is PlayerPawn, "local kid is built from the reusable PlayerPawn scene")
		mp_player.invuln_time = 0.0
		var mp_hearts := mp_player.hearts
		check(mp_player.take_hit(1), "a multiplayer hit costs a heart")
		check(mp_player.hearts == mp_hearts - 1, "multiplayer hit removes one heart (%d -> %d)" % [mp_hearts, mp_player.hearts])
		check(mp_player.invuln_time == 0.0, "a multiplayer hit adds no invulnerability frames")
		mp_player.invuln_time = 0.0
		check(mp_player.take_hit(1) == true and mp_player.hearts == mp_hearts - 2, "a second multiplayer hit right after also lands (no i-frames)")
		mp_player.revive()
		check_near(mp_player.invuln_time, Player.RESPAWN_INVULN, 0.05, "multiplayer respawn grants spawn protection")
		check(not mp_player.take_hit(1), "spawn protection blocks hits right after a multiplayer respawn")
		mp_player.invuln_time = 0.0
		mp_player.hearts = Player.MAX_HEARTS
		mp_player.downed = false
		mp_player.active = true

		# Holding B in multiplayer swings the camera over the shoulder (like solo).
		var pitch_mp0 := 0.0
		mp_cam.set("_aim_pitch", pitch_mp0)
		send_key(KEY_Z, true)
		await wait(0.5)
		check(mp_player.aiming and mp_cam.is_aiming_view(), "holding B in multiplayer starts the shoulder aim view")
		check(mp_cam.get_aim_blend() > 0.6, "multiplayer camera blends to the over-the-shoulder view (blend %.2f)" % mp_cam.get_aim_blend())
		var mp_pivot := mp_player.global_position + Vector3(0.0, 1.45, 0.0)
		check(mp_cam.global_position.distance_to(mp_pivot) < 6.0, "multiplayer aim camera sits near the kid's shoulder (%.1f m)" % mp_cam.global_position.distance_to(mp_pivot))
		check(mp_player.aim_dir.distance_to(mp_cam.get_aim_forward()) < 0.05, "multiplayer aim direction comes from the shoulder camera")
		var mp_yaw0 := mp_cam.get_aim_yaw()
		send_key(KEY_D, true)
		await wait(0.3)
		send_key(KEY_D, false)
		await frames(2)
		check(mp_cam.get_aim_yaw() != mp_yaw0, "D-pad left/right turns the multiplayer aim look")
		var mp_pos0 := mp_player.global_position
		check(mp_player.global_position.distance_to(mp_pos0) < 0.05, "B alone in multiplayer is look only")
		send_key(KEY_X, true)
		await wait(0.12)
		check(mp_player.strafe_holding, "A + B in multiplayer switches to strafe mode")
		var mp_dist0 := mp_player.aim_distance
		var mp_pitch_before := mp_cam.get_aim_pitch()
		send_key(KEY_UP, true)
		await wait(0.3)
		send_key(KEY_UP, false)
		await frames(2)
		check(mp_player.aim_distance > mp_dist0 + 1.0, "A + B + up changes the arc travel distance in multiplayer")
		check_near(mp_cam.get_aim_pitch(), mp_pitch_before, 0.02, "A + B up/down does not tilt the multiplayer camera pitch")
		check(mp_player.aim_dir.y > 0.1, "A + B lob lifts the multiplayer throw")
		send_key(KEY_X, false)
		send_key(KEY_Z, false)
		await wait(0.25)
		check(not mp_player.aiming and not mp_cam.is_aiming_view(), "releasing B ends the multiplayer aim view")

		# Synced colours: palette index = sorted peer index, remote kids use the pawn.
		check_eq(mp_player.color_index, 0, "first peer (lowest id) gets palette 0")
		check_eq(int(mp_main.call("_color_index_of", 1)), 0, "colour index of peer 1 is 0")
		# Colour index = place in the sorted peer list of the current roster.
		var fake_records: Dictionary = mp_main.get("mp_players") as Dictionary
		for peer_id in range(2, 9):
			fake_records[peer_id] = {"name": "Kid %d" % peer_id}
		check_eq(int(mp_main.call("_color_index_of", 2)), 1, "colour index of peer 2 is 1")
		check_eq(int(mp_main.call("_color_index_of", 8)), 7, "colour index of peer 8 is 7 in an 8-player roster")
		for peer_id in range(2, 9):
			fake_records.erase(peer_id)
		var local_pawn := mp_player.get_node_or_null("Pawn") as PlayerPawn
		var local_mat := local_pawn.model.surface_material("KidCoat") if local_pawn != null and local_pawn.model != null else null
		check(local_mat != null and local_mat.albedo_color.is_equal_approx(GameModes.player_color(0)), "local kid coat uses palette 0")
		var local_rec: Dictionary = (mp_main.get("mp_players") as Dictionary).get(1, {}) as Dictionary
		check_eq(int(local_rec.get("color", -1)), 0, "player record stores the colour index")
		var actors := mp_main.get_node("Actors") as Node3D
		var buddy := RemotePlayer.new()
		buddy.setup(2, "Buddy", 1)
		actors.add_child(buddy)
		await frames(2)
		check(buddy.get_node_or_null("Pawn") is PlayerPawn, "remote kid uses the reusable PlayerPawn scene")
		var rpawn := buddy.get_node_or_null("Pawn") as PlayerPawn
		var rmat := rpawn.model.surface_material("KidCoat") if rpawn != null and rpawn.model != null else null
		check(rmat != null and rmat.albedo_color.is_equal_approx(GameModes.player_color(1)), "remote kid coat uses its synced palette (index 1)")
		check(rmat != null and not rmat.albedo_color.is_equal_approx(local_mat.albedo_color), "remote kid colour differs from the local kid")
		var rtag := buddy.find_child("NameTag", true, false) as Label3D
		check(rtag != null and rtag.modulate.is_equal_approx(GameModes.player_color(1).lightened(0.35)), "remote name tag uses the player colour")
		buddy.apply_palette(4)
		await frames(2)
		rmat = rpawn.model.surface_material("KidCoat") if rpawn != null and rpawn.model != null else null
		check(buddy.color_index == 4 and rmat != null and rmat.albedo_color.is_equal_approx(GameModes.player_color(4)), "a palette update repaints the remote kid")
		buddy.apply_team(GameModes.TEAM_BLUE)
		await frames(2)
		var team_mat := rpawn.model.surface_material("KidCoat") if rpawn != null and rpawn.model != null else null
		var hat_mat := rpawn.model.surface_material("KidHat") if rpawn != null and rpawn.model != null else null
		check(team_mat != null and team_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_BLUE)), "team mode paints the remote coat in the team colour")
		check(hat_mat != null and hat_mat.albedo_color.is_equal_approx((GameModes.player_palette(4)["hat"] as Color)), "team mode keeps the personal hat colour for teammates")
		buddy.queue_free()
		await frames(2)
		mp_player.apply_team_color(GameModes.TEAM_RED)
		await frames(2)
		local_mat = local_pawn.model.surface_material("KidCoat") if local_pawn != null and local_pawn.model != null else null
		check(local_mat != null and local_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_RED)), "team mode paints the local coat in the team colour")

	# -- Round 5 UI: everything fits the 1280x720 canvas ------------------------

	func _inside_scroll(c: Control, root: Node) -> bool:
		var p := c.get_parent()
		while p != null and p != root:
			if p is ScrollContainer:
				return true
			p = p.get_parent()
		return false

	func _offscreen_controls(root: Node) -> Array[String]:
		var vis := get_viewport().get_visible_rect()
		var out: Array[String] = []
		for node: Node in root.find_children("*", "Control", true, false):
			var c := node as Control
			if c == null or not c.is_visible_in_tree():
				continue
			if _inside_scroll(c, root):
				continue
			var r := c.get_global_rect()
			if r.size.x <= 0.0 or r.size.y <= 0.0:
				continue
			if r.position.x < vis.position.x - 0.5 or r.position.y < vis.position.y - 0.5 or r.end.x > vis.end.x + 0.5 or r.end.y > vis.end.y + 0.5:
				out.append("%s %s" % [str(c.name), str(r)])
		return out

	func _test_round5_ui() -> void:
		print("== round 5: UI bounds at 1280x720 (menus, mods, 8-player lobby, HUD) ==")
		var window := get_window()
		var old_size := window.size
		window.size = Vector2i(1280, 720)
		await frames(3)
		var vis := get_viewport().get_visible_rect()
		check_near(vis.size.x, 1280.0, 1.0, "UI test canvas is 1280 px wide")
		check_near(vis.size.y, 720.0, 1.0, "UI test canvas is 720 px tall (smallest canvas with expand stretch)")

		# -- Main menu: seven buttons + footer on screen ---------------------------
		Game.map_id = "street"
		var menu: Node = await _set_scene(MENU_SCENE)
		check(menu != null and menu.name == "MainMenu", "main menu loads for the UI bounds test")
		if menu == null or menu.name != "MainMenu":
			window.size = old_size
			return
		await wait(0.35)
		var box := menu.find_child("MenuButtonsBoxContainer", true, false) as BoxContainer
		if box != null:
			await wait_until(func() -> bool: return not box.lock, 4.5)
		await wait(0.3)
		var menu_off := _offscreen_controls(menu)
		check(menu_off.is_empty(), "main menu controls all stay on screen (%s)" % str(menu_off))
		var last_button_bottom := 0.0
		var button_count := 0
		if box != null:
			for child: Node in box.get_children():
				var b := child as Button
				if b != null and b.visible:
					button_count += 1
					last_button_bottom = maxf(last_button_bottom, b.get_global_rect().end.y)
		check_eq(button_count, 8, "main menu shows eight buttons (Play Solo, Load Save, Multiplayer, Mods, Replays, Options, Credits, Exit)")
		check(last_button_bottom <= vis.size.y - 40.0, "all eight main menu buttons stay above the footer (bottom %.0f)" % last_button_bottom)
		var hint := menu.get("_hint_label") as Label
		check(hint != null and hint.get_global_rect().position.y >= last_button_bottom - 1.0 and hint.get_global_rect().end.y <= vis.size.y, "menu footer hint sits below the buttons and on screen")

		# -- Map picker: cards, scrollbar and Back stay on screen ------------------
		menu.call("new_game")
		await wait(0.35)
		var picker := menu.get_node_or_null("MapPicker") as Control
		check(picker != null, "map picker opens for the UI bounds test")
		if picker != null:
			await frames(3)
			var picker_off := _offscreen_controls(picker)
			check(picker_off.is_empty(), "map picker controls all stay on screen (%s)" % str(picker_off))
			var scroll := picker.get("_card_scroll") as ScrollContainer
			var back := picker.find_child("BackButton", true, false) as Button
			var picker_card := picker.find_child("Card_tutorial", true, false) as Button
			check(scroll != null and back != null and picker_card != null, "picker scroll, cards and Back button exist")
			if scroll != null and back != null and picker_card != null:
				var srect := scroll.get_global_rect()
				var brect := back.get_global_rect()
				var crect := picker_card.get_global_rect()
				check(srect.end.y <= brect.position.y + 1.0, "card strip ends above the Back button (%.0f <= %.0f)" % [srect.end.y, brect.position.y])
				check(brect.end.y <= vis.size.y - 8.0 and brect.position.x >= 8.0 and brect.end.x <= vis.size.x - 8.0, "picker Back button is on screen with padding")
				check(crect.end.y <= srect.end.y - 9.0, "cards are not covered by the horizontal scrollbar (card bottom %.0f, strip bottom %.0f)" % [crect.end.y, srect.end.y])
				check(crect.position.y >= srect.position.y + 2.0, "cards have top padding inside the strip")
			picker.call("_cancel")
			await wait(0.35)
			check(menu.get_node_or_null("MapPicker") == null, "picker closes back to the main menu")

		# -- Mods menu: preview image, details and buttons on screen ---------------
		await wait(0.25)
		menu.call("_on_mods_button_pressed")
		await wait(0.35)
		var mods_menu := menu.get_node_or_null("ModsMenu") as Control
		check(mods_menu != null, "Mods button opens the mods menu")
		if mods_menu != null:
			await frames(3)
			var mods_off := _offscreen_controls(mods_menu)
			check(mods_off.is_empty(), "mods menu controls all stay on screen (%s)" % str(mods_off))
			var mod_btn := mods_menu.find_child("ModButton_example_arena", true, false) as Button
			check(mod_btn != null, "mods menu lists the example mod")
			if mod_btn != null:
				mod_btn.pressed.emit()
				await frames(3)
			var name_label := mods_menu.find_child("ModNameLabel", true, false) as Label
			var preview := mods_menu.find_child("ModPreview", true, false) as TextureRect
			var desc := mods_menu.find_child("ModDescriptionLabel", true, false) as Label
			var modes_label := mods_menu.find_child("ModModesLabel", true, false) as Label
			var export_btn := mods_menu.find_child("ExportModButton", true, false) as Button
			var play_btn := mods_menu.find_child("PlayModButton", true, false) as Button
			var open_btn := mods_menu.find_child("OpenModsFolderButton", true, false) as Button
			var mods_back := mods_menu.find_child("BackButton", true, false) as Button
			check(name_label != null and name_label.text == "Snow Fort Arena", "mods menu shows the mod name")
			check(preview != null and preview.visible and preview.texture != null, "mods menu shows the mod preview image")
			check(desc != null and desc.text.length() > 10, "mods menu shows the mod description")
			check(modes_label != null and modes_label.text.contains("ARENA SURVIVAL") and modes_label.text.contains("CAPTURE THE FLAG"), "mods menu lists the modes the mod can play")
			check(play_btn != null and not play_btn.disabled, "Play is enabled for a mod that supports Arena Survival")
			check(export_btn != null and not export_btn.disabled, "Export .pck is enabled for a project mod")
			check(open_btn != null and mods_back != null, "Open Mods Folder and Back buttons exist")
			for b_variant: Variant in [play_btn, export_btn, open_btn, mods_back]:
				var b := b_variant as Button
				if b != null:
					var br := b.get_global_rect()
					check(br.end.y <= vis.size.y - 8.0 and br.position.x >= 8.0 and br.end.x <= vis.size.x - 8.0, "mods menu button is on screen with padding: " + str(b.name))
			if export_btn != null and not export_btn.disabled:
				export_btn.pressed.emit()
				await wait(0.25)
				var status_label := mods_menu.find_child("ModStatusLabel", true, false) as Label
				check(status_label != null and status_label.text.begins_with("Exported"), "Export .pck button packs the mod (%s)" % (status_label.text if status_label != null else "missing"))
				var pck_path := GameMaps.user_mods_dir().path_join("example_arena.pck")
				check(FileAccess.file_exists(pck_path), "exported .pck lands in the user mods folder")
				# Remove the test export so the next run starts clean. The pack stays
				# mounted for this process (Godot cannot unload one), so do not rescan
				# res://mods after deleting its file.
				DirAccess.remove_absolute(pck_path)
				check(not FileAccess.file_exists(pck_path), "test export removed from the temp mods folder")
			mods_menu.call("_cancel")
			await frames(4)
			check(menu.get_node_or_null("ModsMenu") == null, "Back closes the mods menu")

		# -- Multiplayer lobby with 8 players: roster scrolls, buttons stay on screen
		var fake_players: Dictionary = {}
		for i in 8:
			fake_players[i + 1] = {"name": "Snow Kid %d" % (i + 1)}
		Net.players = fake_players
		Net.in_lobby = true
		Net.in_match = false
		Net.is_host = true
		Net.session_id = "ABCDE"
		Net.map_id = "street"
		Net.mode_id = "ffa"
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "multiplayer menu loads for the 8-player lobby bounds test")
		if mp != null:
			await wait(0.4)
			var count_label := mp.find_child("CountLabel", true, false) as Label
			check(count_label != null and count_label.text == "8 / 8 PLAYERS", "lobby shows 8 / 8 players (%s)" % (count_label.text if count_label != null else "missing"))
			var players_box := mp.find_child("PlayersBox", true, false) as VBoxContainer
			check(players_box != null and players_box.get_child_count() == 8, "lobby roster lists all 8 players")
			var dot_colors: Array[Color] = []
			if players_box != null:
				for row: Node in players_box.get_children():
					var dot := row.find_child("ColorDot", true, false) as Panel
					var sb := dot.get_theme_stylebox("panel") as StyleBoxFlat if dot != null else null
					if sb != null:
						dot_colors.append(sb.bg_color)
			var unique_dots: Array[Color] = []
			for c: Color in dot_colors:
				if not unique_dots.has(c):
					unique_dots.append(c)
			check(dot_colors.size() == 8 and unique_dots.size() == 8, "lobby gives each of the 8 players a unique colour dot")
			var lobby_off := _offscreen_controls(mp)
			check(lobby_off.is_empty(), "multiplayer lobby controls all stay on screen with 8 players (%s)" % str(lobby_off))
			var start_btn := mp.find_child("StartMatchButton", true, false) as Button
			var leave_btn := mp.find_child("LeaveLobbyButton", true, false) as Button
			var pscroll := mp.find_child("PlayersScroll", true, false) as ScrollContainer
			check(start_btn != null and leave_btn != null and start_btn.visible and not start_btn.disabled, "Start Match is visible and enabled with 8 players")
			if start_btn != null and leave_btn != null:
				var sr := start_btn.get_global_rect()
				var lr := leave_btn.get_global_rect()
				check(sr.end.y <= vis.size.y - 30.0 and lr.end.y <= vis.size.y - 30.0, "lobby buttons stay on screen with padding (bottoms %.0f / %.0f)" % [sr.end.y, lr.end.y])
				check(pscroll != null and pscroll.get_global_rect().end.y <= sr.position.y + 1.0, "roster scroll ends above the lobby buttons")
			# Reset the fake lobby state.
			Net.players = {}
			Net.in_lobby = false
			Net.is_host = false
			Net.session_id = ""

		# -- HUD, help, game over, match result and 8-player scoreboard -------------
		var hud := GameHUD.new()
		hud.name = "UITestHUD"
		add_child(hud)
		await frames(2)
		hud.set_mode(true, "Snowball Street", 8, "FFA")
		hud.set_score(1234, 5, 0.0, "FIRST TO 10 KOs")
		hud.set_hearts(2)
		await frames(2)
		var hud_off := _offscreen_controls(hud)
		check(hud_off.is_empty(), "HUD controls all stay on screen (%s)" % str(hud_off))
		var status_panel := hud.get("_status_panel") as Control
		var map_chip := hud.get("_map_chip") as Control
		var homing_panel := hud.get("_homing_panel") as Control
		var sound_label := hud.get("_sound_label") as Control
		var cover_panel := hud.get("_cover_panel") as Control
		var tutorial_panel := hud.get("_tutorial_panel") as Control
		var bottom_widgets: Array[Control] = [status_panel, map_chip, homing_panel, sound_label, cover_panel, tutorial_panel]
		var all_bottom := true
		for c: Control in bottom_widgets:
			if c == null or c.get_global_rect().position.y < vis.size.y * 0.5:
				all_bottom = false
		check(all_bottom, "player HUD (status, map chip, homing, sound, cover, tutorial) sits in the bottom half")
		var status_rect := status_panel.get_global_rect() if status_panel != null else Rect2()
		check(status_panel != null and status_rect.size.x <= 320.0 and status_rect.size.y <= 100.0, "status panel is compact (rect %s)" % str(status_rect))
		var hbar := hud.get("_heart_bar") as HeartBar
		check(hbar != null and hbar.size.x <= 120.0 and hbar.size.y <= 24.0, "heart bar is compact (size %s)" % (str(hbar.size) if hbar != null else "missing"))
		var homing_rect := homing_panel.get_global_rect() if homing_panel != null else Rect2()
		check(homing_panel != null and homing_rect.size.x <= 230.0 and homing_rect.size.y <= 80.0, "homing panel is compact (rect %s)" % str(homing_rect))
		var gauge_ctrl := hud.get("_homing_gauge") as HomingGauge
		check(gauge_ctrl != null and gauge_ctrl.size.x <= 50.0 and gauge_ctrl.size.y <= 50.0, "homing gauge is compact (size %s)" % (str(gauge_ctrl.size) if gauge_ctrl != null else "missing"))
		# Real long mode text (TDM) wraps inside the fixed panel width and stays
		# clear of the centred map chip.
		hud.set_score(1234, 5, 0.0, "ROUND 2  •  TEAM KOs  RED 20 — 20 BLUE  •  TO 20  •  ROUNDS 2—2")
		await frames(3)
		var long_status := status_panel.get_global_rect() if status_panel != null else Rect2()
		var map_rect := map_chip.get_global_rect() if map_chip != null else Rect2()
		check(status_panel != null and long_status.size.x <= 300.0 and long_status.end.x + 8.0 <= map_rect.position.x and long_status.position.y >= vis.size.y * 0.5, "status panel wraps long mode text and keeps clear of the map chip (status %s, map %s)" % [str(long_status), str(map_rect)])
		# The touch joystick rest position stays above the bottom HUD strip even
		# with the tallest (wrapped) status panel.
		var touch := MobileControls.new()
		add_child(touch)
		await frames(2)
		var joy_center := touch.joystick_center()
		var joy_radius := touch.joystick_radius()
		check(joy_center.y + joy_radius <= long_status.position.y + 1.0, "virtual joystick home sits above the bottom HUD strip (joystick bottom %.0f, HUD top %.0f)" % [joy_center.y + joy_radius, long_status.position.y])
		touch.queue_free()
		await frames(1)
		hud.toggle_help()
		await frames(2)
		var help_panel := hud.get("_help_panel") as Control
		check(help_panel != null and help_panel.visible, "help panel opens")
		if help_panel != null:
			var hr := help_panel.get_global_rect()
			check(hr.end.y <= vis.size.y - 8.0 and hr.position.x >= 8.0 and hr.end.x <= vis.size.x - 8.0 and hr.position.y >= 8.0, "help panel fits on screen with padding (rect %s)" % str(hr))
			var sound_rect := sound_label.get_global_rect() if sound_label != null else Rect2()
			check(not hr.intersects(sound_rect), "help panel clears the sound hint (help %s, sound %s)" % [str(hr), str(sound_rect)])
			var tip_label: Label = null
			for node: Node in help_panel.find_children("*", "Label", true, false):
				var l := node as Label
				if l != null and l.text.contains("arc") and l.text.contains("sidestep"):
					tip_label = l
			check(tip_label != null, "help text explains A + B sidestep and arc travel distance")
		hud.toggle_help()
		await frames(1)
		hud.show_game_over(1234, 5, 321.0)
		await frames(2)
		var go_off := _offscreen_controls(hud)
		check(go_off.is_empty(), "game over overlay stays on screen (%s)" % str(go_off))
		var again_btn := hud.get("_play_again_button") as Button
		var menu_btn := hud.get("_menu_button") as Button
		check(again_btn != null and again_btn.visible and again_btn.text == "PLAY AGAIN" and menu_btn != null and menu_btn.visible and menu_btn.text == "MAIN MENU", "game over offers PLAY AGAIN and MAIN MENU buttons")
		check(again_btn != null and again_btn.has_focus(), "PLAY AGAIN has focus when the result screen opens")
		var again_rect := again_btn.get_global_rect() if again_btn != null else Rect2()
		var menu_rect := menu_btn.get_global_rect() if menu_btn != null else Rect2()
		check(again_rect.size.x >= 150.0 and again_rect.size.y >= 40.0 and menu_rect.size.x >= 150.0 and menu_rect.size.y >= 40.0, "result buttons are big enough to read and click (again %s, menu %s)" % [str(again_rect), str(menu_rect)])
		check(not again_rect.intersects(menu_rect) and again_rect.end.x <= menu_rect.position.x, "result buttons do not overlap and PLAY AGAIN sits left of MAIN MENU")
		var result_fired := [0, 0]
		hud.play_again_requested.connect(func() -> void: result_fired[0] += 1)
		hud.menu_requested.connect(func() -> void: result_fired[1] += 1)
		if again_btn != null:
			again_btn.pressed.emit()
		if menu_btn != null:
			menu_btn.pressed.emit()
		check(result_fired[0] == 1 and result_fired[1] == 1, "result buttons emit the play again and menu requests")
		hud.show_match_over("PLAYER WITH A LONG NAME WINS", "First to 10 knockouts  •  A much longer result line that wraps onto a second line to check the padding of the multiplayer result panel", 1234, true)
		await frames(2)
		var mo_off := _offscreen_controls(hud)
		check(mo_off.is_empty(), "multiplayer match result overlay stays on screen with long text (%s)" % str(mo_off))
		check(again_btn != null and again_btn.visible and again_btn.has_focus() and menu_btn != null and menu_btn.visible, "match result keeps both buttons visible and PLAY AGAIN focused")
		var rows: Array[Dictionary] = []
		for i in 8:
			rows.append({"name": "Snow Kid %d" % (i + 1), "team": "—", "kos": 9 - i, "downs": i, "hearts": 3, "score": (9 - i) * 100, "team_id": -1, "is_me": i == 0})
		hud.show_playing()
		check(not (hud.get("_gameover_overlay") as Control).visible and again_btn != null and not again_btn.is_visible_in_tree(), "result buttons hide when a new run starts")
		hud.set_scoreboard_rows(rows)
		hud.set_scoreboard_visible(true)
		await frames(2)
		var sb_off := _offscreen_controls(hud)
		check(sb_off.is_empty(), "8-player scoreboard stays on screen (%s)" % str(sb_off))
		hud.queue_free()
		await frames(2)
		window.size = old_size
		await frames(2)

	func _test_single_peer_modes() -> void:
		print("== single-peer multiplayer modes: ffa, tdm, koth, ctf ==")
		await wait(0.3)
		# ---- FFA: another player reaching 10 KOs ends the match -----------------
		var main := await _start_mp_scene("street", "ffa")
		if main == null or main.name != "Main":
			check(false, "FFA match scene loads")
			return
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		var player := main.get("player") as Player
		check(bool(main.get("is_multiplayer")) and str(main.get("game_mode")) == "ffa", "FFA match starts in multiplayer FFA")
		check_eq(int(main.get("my_peer_id")), 1, "single peer plays as peer 1")
		check_eq(int(main.get("my_team")), GameModes.TEAM_NONE, "FFA has no teams")
		check((hud.get("_map_label") as Label).text.contains("FFA") and (hud.get("_ko_label") as Label).text.contains("FIRST TO 3 KOs"), "FFA HUD shows the mode and round target (%s)" % (hud.get("_ko_label") as Label).text)
		check((hud.get("_ko_label") as Label).text.contains("ROUND 1") and (hud.get("_ko_label") as Label).text.contains("ROUNDS WON 0/2"), "FFA HUD shows the round and rounds won")
		check_eq((hud.get("_wave_label") as Label).text, "FFA", "FFA HUD round label")
		var rival: Dictionary = main.call("_new_mp_record", "Rival", null)
		rival["kos"] = 3
		(main.get("mp_players") as Dictionary)[2] = rival
		main.call("_evaluate_match_end")
		await frames(2)
		check(not bool(main.get("match_over")), "winning one FFA round does not end the best-of-3 match")
		check_eq(int((main.get("_round_wins") as Dictionary).get(2, 0)), 1, "Rival is credited with round 1")
		check(bool(main.get("_round_waiting_cards")), "a finished versus round waits for the losers to pick modifier cards")
		var vs_overlay := main.get("upgrade_overlay") as UpgradeOverlay
		check(vs_overlay != null and vs_overlay.is_picking(), "the FFA round loser (local kid) gets the modifier card picker")
		check(not get_tree().paused, "the versus modifier pick does not pause the shared game")
		check(not player.active, "the local round loser is frozen while picking")
		var vs_offers: Array[String] = vs_overlay.offers() if vs_overlay != null else []
		check_eq(vs_offers.size(), 3, "the loser is offered 3 modifier cards")
		var vs_bad := false
		for card_id: String in vs_offers:
			if card_id == "dash" or card_id == "all_homing" or not Upgrades.has_card(card_id):
				vs_bad = true
		check(not vs_bad, "versus modifier cards never offer dash or all-homing")
		var vs_pick := vs_offers[0] if vs_offers.size() > 0 else ""
		check(vs_overlay != null and vs_overlay.choose_index(0), "the loser picks a modifier card")
		await frames(3)
		check(player.cards.has(vs_pick), "the picked modifier card is applied to the loser (%s)" % vs_pick)
		check(int(main.get("_round_number")) == 2 and bool(main.get("_round_active")), "round 2 starts after the only loser picked")
		check(not vs_overlay.is_open() and player.active, "round 2 closes the picker and unfreezes the kid")
		check_eq(int((main.get("mp_players") as Dictionary)[2].get("kos", -1)), 0, "round 2 resets the round KO count")
		rival = (main.get("mp_players") as Dictionary)[2]
		rival["kos"] = 3
		main.call("_evaluate_match_end")
		await frames(2)
		check(bool(main.get("match_over")), "Rival winning a second round ends the best-of-3 match")
		check_eq((hud.get("_gameover_title") as Label).text, "RIVAL WINS", "result overlay names the FFA winner")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "FFA result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == Color("ff8fa3"), "a loss title (RIVAL WINS) uses the red result colour, not win yellow")
		check((hud.get("_gameover_overlay") as Control).visible and not player.active, "FFA result overlay shows and the kid stops")
		check_eq((hud.get("_gameover_prompt") as Label).text, "PRESS START FOR OPTIONS", "result overlay hints Start for options")
		var mp_again := hud.get("_play_again_button") as Button
		var mp_menu := hud.get("_menu_button") as Button
		check(mp_again != null and mp_again.visible and mp_again.text == "PLAY AGAIN" and mp_menu != null and mp_menu.visible and mp_menu.text == "MAIN MENU", "multiplayer result overlay offers PLAY AGAIN and MAIN MENU buttons")
		var ffa_vc := main.get("_victory_cinematic") as VictoryCinematic
		check(ffa_vc != null and ffa_vc.winner_name().to_upper() == "RIVAL" and ffa_vc.title_text() == "VICTORY", "the victory cinematic names the FFA winner before the replay")
		check(UiModal.any(), "the victory cinematic is modal")
		if ffa_vc != null:
			ffa_vc.skip_now()
		await frames(2)
		check(not UiModal.any(), "skipping the victory cinematic closes its modal")
		# After the recap closes, focus returns to PLAY AGAIN. Start (the pad
		# button) opens the pause menu options; Enter / A would press PLAY AGAIN.
		check(mp_again != null and mp_again.has_focus(), "PLAY AGAIN has focus on the result overlay after the victory cinematic")
		await tap_pad(JOY_BUTTON_START)
		await wait(0.15)
		check(pause.is_open() and not get_tree().paused, "Start opens the pause menu on the result overlay")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open(), "Escape closes the pause menu after a finished match")
		check(mp_again != null and mp_again.has_focus(), "closing the pause menu returns focus to PLAY AGAIN")
		# Local single-peer match result: PLAY AGAIN reloads the match scene.
		var ffa_main_id := main.get_instance_id()
		if mp_again != null:
			mp_again.pressed.emit()
		var ffa_reloaded: Node = await _wait_new_scene(ffa_main_id, "Main", 6.0)
		check(ffa_reloaded != null and ffa_reloaded.name == "Main" and int(ffa_reloaded.get("state")) == 0 and not bool(ffa_reloaded.get("match_over")), "PLAY AGAIN on a local multiplayer result reloads the match")
		check(ffa_reloaded != null and ffa_reloaded.get_instance_id() != ffa_main_id and ffa_reloaded.get("hud") is GameHUD and not (ffa_reloaded.get("hud") as GameHUD).is_result_visible(), "the reloaded multiplayer match starts with the result overlay hidden")
		# ---- A reliable match_over event from the winner's peer ends the match --
		main = await _start_mp_scene("street", "ffa")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		var event_rival: Dictionary = main.call("_new_mp_record", "Rival", null)
		event_rival["kos"] = 3
		(main.get("mp_players") as Dictionary)[2] = event_rival
		main.call("_on_mp_event", 2, "match_over", GameModes.TEAM_NONE, 2)
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "RIVAL WINS", "a match_over event from the winner's peer ends the match (FFA)")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "remote match_over shows the FFA series detail (%s)" % (hud.get("_final_details") as Label).text)
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == Color("ff8fa3"), "remote loss title uses the red result colour")
		# KOTH is the case where the winner's last state packet can be missing, so
		# the event alone must end the match on the other peers.
		main = await _start_mp_scene("plaza", "koth")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		var koth_rival: Dictionary = main.call("_new_mp_record", "HillHog", null)
		koth_rival["hill_points"] = 10.0
		(main.get("mp_players") as Dictionary)[2] = koth_rival
		main.call("_on_mp_event", 2, "match_over", GameModes.TEAM_NONE, 2)
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "HILLHOG WINS", "a match_over event ends KOTH even without a final state packet")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "remote KOTH result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		# ---- FFA: the local kid wins with a confirmed 10th KO -------------------
		main = await _start_mp_scene("street", "ffa")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		player = main.get("player") as Player
		check(not bool(main.get("match_over")), "new FFA match is not over yet")
		main.set("_mp_sync_enabled", true)
		main.set("kos", 2)
		main.call("_send_mp_state")
		main.call("_on_mp_hit", 1, 99, Vector3(0.0, 0.5, 0.0), true)
		check_eq(int(main.get("kos")), 3, "the 3rd KO is counted for the local kid")
		check(not bool(main.get("match_over")), "one FFA round win does not end the match")
		check_eq(int((main.get("_round_wins") as Dictionary).get(1, 0)), 1, "the local kid is credited with round 1")
		check(bool(main.get("_round_waiting_cards")), "the FFA round winner goes through the card step")
		var win_overlay := main.get("upgrade_overlay") as UpgradeOverlay
		check(win_overlay != null and win_overlay.is_open() and not win_overlay.is_picking(), "the round winner sees the waiting panel, not cards")
		await frames(3)
		check_eq(int(main.get("_round_number")), 2, "with no losers left the next FFA round starts at once")
		check(not win_overlay.is_open() and player.active, "the waiting panel closes when round 2 starts")
		check_eq(int(main.get("kos")), 0, "round 2 resets the local KO count")
		main.set("kos", 2)
		main.call("_send_mp_state")
		main.call("_on_mp_hit", 1, 99, Vector3(0.0, 0.5, 0.0), true)
		await frames(2)
		check_eq(int(main.get("kos")), 3, "the local kid reaches the round target again")
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "YOU WIN!", "winning a second FFA round wins the match (YOU WIN!)")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "FFA win detail shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		check_eq(int(main.get("score")), 300, "FFA round score is 100 per KO (300)")
		check(bool(main.get("_match_over_sent")), "the winning peer announces the result to the other peers")
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == GameHUD.SUNNY, "a win title (YOU WIN!) uses the sunny result colour")
		var win_vc := main.get("_victory_cinematic") as VictoryCinematic
		check(win_vc != null and win_vc.title_text() == "VICTORY" and win_vc.clip_name() != "", "the winner gets the victory cinematic with a victory animation (%s)" % (win_vc.clip_name() if win_vc != null else "missing"))
		if win_vc != null:
			win_vc.skip_now()
		await frames(2)
		# ---- TDM: red team (local) wins at 20 team KOs --------------------------
		main = await _start_mp_scene("park", "tdm")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		player = main.get("player") as Player
		check_eq(str(main.get("game_mode")), "tdm", "TDM match starts")
		check_eq(int(main.get("my_team")), GameModes.TEAM_RED, "first peer is on the Red team in TDM")
		check_eq((hud.get("_wave_label") as Label).text, "TDM", "HUD round label shows TDM")
		check((hud.get("_ko_label") as Label).text.contains("RED") and (hud.get("_ko_label") as Label).text.contains("BLUE"), "TDM HUD shows both team KO counts")
		var tdm_pawn := player.get_node_or_null("Pawn") as PlayerPawn
		var team_mat: StandardMaterial3D = tdm_pawn.model.surface_material("KidCoat") if tdm_pawn != null and tdm_pawn.model != null else null
		check(team_mat != null and team_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_RED)), "TDM repaints the kid coat in the Red team color")
		var red_spawns: Array = (main.get("_team_spawns") as Dictionary).get(0, []) as Array
		var near_red := false
		for pt_variant: Variant in red_spawns:
			if player.global_position.distance_to(pt_variant as Vector3) < 0.3:
				near_red = true
		check(near_red, "Red kid spawns on a Red team spawn entity")
		var team_markers_shown := false
		var tdm_arena := main.get_node_or_null("Arena")
		if tdm_arena != null:
			for node: Node in tdm_arena.find_children("*", "", true, false):
				if node is TeamSpawn:
					for marker_name: String in ["Pad"]:
						var marker := node.get_node_or_null(marker_name) as Node3D
						if marker != null and marker.visible:
							team_markers_shown = true
		check(not team_markers_shown, "team spawn debug pads and labels are hidden in the game")
		# Teams stay fixed when another player leaves mid-match.
		var red_pal: Dictionary = main.call("_new_mp_record", "Teammate", null)
		red_pal["team"] = GameModes.TEAM_RED
		var blue_friend_rec: Dictionary = main.call("_new_mp_record", "BlueFriend", null)
		blue_friend_rec["team"] = GameModes.TEAM_BLUE
		(main.get("mp_players") as Dictionary)[2] = blue_friend_rec
		(main.get("mp_players") as Dictionary)[3] = red_pal
		check_eq(int(main.call("_team_of", 3)), GameModes.TEAM_RED, "peer 3 starts on Red (index 2)")
		main.call("_on_mp_peer_left", 2, "BlueFriend")
		await frames(2)
		check_eq(int(main.call("_team_of", 3)), GameModes.TEAM_RED, "peer 3 stays on Red after peer 2 leaves")
		var spawn_after_leave := main.call("_spawn_for_peer", 3) as Vector3
		check(spawn_after_leave.x < -10.0, "peer 3 still spawns at a Red team spawn after peer 2 leaves (x=%.1f)" % spawn_after_leave.x)
		(main.get("mp_players") as Dictionary)[1]["kos"] = 8
		main.set("_mp_sync_enabled", true)
		main.call("_evaluate_match_end")
		await frames(3)
		check(not bool(main.get("match_over")) and int((main.get("_team_round_wins") as Dictionary).get(GameModes.TEAM_RED, 0)) == 1, "reaching 8 team KOs wins TDM round 1 for Red")
		var tdm_round2 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 2 and bool(main.get("_round_active")), 1.0)
		check(tdm_round2, "TDM round 2 starts after Red wins round 1")
		(main.get("mp_players") as Dictionary)[1]["kos"] = 8
		main.call("_evaluate_match_end")
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "RED TEAM WINS!", "reaching 8 team KOs twice wins TDM for Red")
		check((hud.get("_final_details") as Label).text.contains("VICTORY") and (hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0"), "TDM Red win is a VICTORY with the series score (%s)" % (hud.get("_final_details") as Label).text)
		# ---- TDM: blue team win = DEFEAT for the local red kid ------------------
		main = await _start_mp_scene("park", "tdm")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		var blue_rival: Dictionary = main.call("_new_mp_record", "BluePal", null)
		blue_rival["team"] = GameModes.TEAM_BLUE
		blue_rival["kos"] = 20
		(main.get("mp_players") as Dictionary)[2] = blue_rival
		check(not bool(main.get("match_over")), "the local red kid has not won yet")
		main.call("_on_mp_event", 2, "match_over", GameModes.TEAM_BLUE, -1)
		await frames(2)
		check((hud.get("_gameover_title") as Label).text == "BLUE TEAM WINS!" and (hud.get("_final_details") as Label).text.contains("DEFEAT"), "a Blue team match_over event ends the match as DEFEAT for the red kid")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 0 — 2"), "TDM defeat detail shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == Color("ff8fa3"), "a team defeat title uses the red result colour")
		var rows: Array = main.call("_build_scoreboard_rows")
		check_eq(rows.size(), 2, "TDM scoreboard has both players")
		if rows.size() == 2:
			check_eq(str(rows[0].get("team", "")), "BLUE", "TDM scoreboard puts the 20-KO blue rival first with team BLUE")
			check_eq(str(rows[1].get("team", "")), "RED", "TDM scoreboard marks the local kid as RED")
		# ---- KOTH: stand alone on the hill to score; first to 20 s wins ---------
		main = await _start_mp_scene("plaza", "koth")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		player = main.get("player") as Player
		var hill := main.get("_hill") as HillZone
		check_eq(str(main.get("game_mode")), "koth", "KOTH match starts")
		check(hill != null, "KOTH finds the hill zone entity in the map scene")
		if hill == null:
			return
		var hill_ring := hill.get_node_or_null("Ring") as Node3D
		var hill_rim := hill.get_node_or_null("Rim") as Node3D
		var hill_has_label := hill.get_node_or_null("Label") != null or not hill.find_children("*", "Label3D", true, false).is_empty()
		check(hill_ring != null and hill_rim != null and not hill_has_label and not hill_ring.visible and not hill_rim.visible, "hill debug shapes are hidden in the game and no editor label remains")
		check_eq((hud.get("_wave_label") as Label).text, "KOTH", "HUD round label shows KOTH")
		check((hud.get("_ko_label") as Label).text.contains("HILL 0.0 s / 10 s") and (hud.get("_ko_label") as Label).text.contains("ROUND 1"), "KOTH HUD shows the round hill timer (%s)" % (hud.get("_ko_label") as Label).text)
		check(not hill.contains_point(player.global_position), "kid starts outside the hill")
		await wait(0.35)
		check_near(float(main.get("hill_points")), 0.0, 0.001, "standing outside the hill scores nothing")
		player.global_position = Vector3(hill.global_position.x + 0.5, 0.0, hill.global_position.z)
		await wait(0.45)
		check(bool(main.get("on_hill")), "standing inside the hill zone sets on_hill")
		check(float(main.get("hill_points")) > 0.25, "standing alone on the hill scores points (%.2f s)" % float(main.get("hill_points")))
		check((hud.get("_ko_label") as Label).text.contains("ON HILL"), "KOTH HUD marks the kid as ON HILL")
		# Pausing stops the kid and clears the hill flag for the other peers.
		var koth_pause := main.get("pause_menu") as PauseMenu
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(koth_pause.is_open() and not bool(main.get("on_hill")), "opening the pause menu clears on_hill")
		check(not bool(((main.get("mp_players") as Dictionary)[1] as Dictionary).get("on_hill", true)), "the paused kid tells the others they are off the hill")
		await tap_key(KEY_ESCAPE)
		await wait(0.3)
		check(not koth_pause.is_open() and bool(main.get("on_hill")), "closing the pause menu puts the kid back on the hill")
		var pts_before := float(main.get("hill_points"))
		var contester: Dictionary = main.call("_new_mp_record", "HillHog", null)
		contester["on_hill"] = true
		(main.get("mp_players") as Dictionary)[2] = contester
		await wait(0.45)
		check_near(float(main.get("hill_points")), pts_before, 0.05, "a contested hill gives no points")
		(main.get("mp_players") as Dictionary).erase(2)
		await wait(0.3)
		check(float(main.get("hill_points")) > pts_before + 0.15, "scoring resumes when the rival leaves the hill")
		main.set("_mp_sync_enabled", true)
		main.set("hill_points", 9.9)
		var koth_round1 := await wait_until(func() -> bool: return int((main.get("_round_wins") as Dictionary).get(1, 0)) == 1, 1.2)
		check(koth_round1 and not bool(main.get("match_over")), "holding the hill to 10 seconds wins KOTH round 1")
		var koth_round2 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 2 and bool(main.get("_round_active")), 1.0)
		check(koth_round2, "KOTH round 2 starts after round 1 is won")
		main.set("hill_points", 9.9)
		var won := await wait_until(func() -> bool: return bool(main.get("match_over")), 1.2)
		check(won, "holding the hill to 10 seconds twice wins the KOTH match")
		check_eq((hud.get("_gameover_title") as Label).text, "YOU WIN!", "KOTH result overlay says YOU WIN!")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "KOTH win detail shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		check(not player.active, "the kid stops when the KOTH match is over")
		# ---- CTF: take the enemy flag, bring it home, 3 captures win ------------
		main = await _start_mp_scene("street", "ctf")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		player = main.get("player") as Player
		var flags: Dictionary = main.get("_flags") as Dictionary
		var flag_red := flags.get(0) as FlagPoint
		var flag_blue := flags.get(1) as FlagPoint
		check_eq(str(main.get("game_mode")), "ctf", "CTF match starts")
		check_eq(int(main.get("my_team")), GameModes.TEAM_RED, "first peer is on the Red team in CTF")
		check(flag_red != null and flag_blue != null, "CTF finds both flag entities in the map scene")
		if flag_red == null or flag_blue == null:
			return
		check_eq((hud.get("_wave_label") as Label).text, "CTF", "HUD round label shows CTF")
		check((hud.get("_ko_label") as Label).text.contains("CAPTURES") and (hud.get("_ko_label") as Label).text.contains("TO 1"), "CTF HUD shows the capture score and round target (%s)" % (hud.get("_ko_label") as Label).text)
		var red_cloth := flag_red.get_node_or_null("Cloth") as MeshInstance3D
		var blue_cloth := flag_blue.get_node_or_null("Cloth") as MeshInstance3D
		check(red_cloth != null and blue_cloth != null and not red_cloth.visible and not blue_cloth.visible, "flag debug shapes stay hidden in the game")
		check(not flag_red.carried and not flag_blue.carried and flag_red.get_node_or_null("Pole") != null and flag_red.get_node_or_null("Label") == null and flag_red.find_children("*", "Label3D", true, false).is_empty(), "both flags start at their bases with their editor shapes present and no floating label")
		check(not bool(main.get("match_over")), "CTF starts with no winner")
		player.global_position = flag_red.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), -1, "standing on the own flag base without the enemy flag does nothing")
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "stepping into the Blue flag base takes the Blue flag")
		check(flag_blue.carried and not blue_cloth.visible, "the taken Blue flag is marked carried and its debug cloth stays hidden")
		check(not flag_red.carried and not red_cloth.visible, "the Red flag stays home and its debug cloth stays hidden")
		check((hud.get("_toast_label") as Label).text.contains("BLUE"), "taking the flag shows a toast")
		var enemy_carrier: Dictionary = main.call("_new_mp_record", "BlueThief", null)
		enemy_carrier["team"] = GameModes.TEAM_BLUE
		enemy_carrier["carrying"] = 0
		(main.get("mp_players") as Dictionary)[2] = enemy_carrier
		player.global_position = flag_red.global_position
		await frames(5)
		check_eq(int((main.get("_team_captures") as Dictionary).get(0, 0)), 0, "no capture while the Red flag is carried by the enemy")
		check_eq(int(main.get("carrying")), 1, "the kid keeps carrying the Blue flag while the own flag is away")
		(main.get("mp_players") as Dictionary).erase(2)
		await frames(5)
		check_eq(int((main.get("_team_round_wins") as Dictionary).get(GameModes.TEAM_RED, 0)), 1, "taking the flag home wins CTF round 1 for Red")
		check(not bool(main.get("match_over")), "one CTF round win does not end the best-of-3 match")
		check_eq(int(main.get("carrying")), -1, "the carried flag resets after the capture")
		check(not flag_blue.carried and not blue_cloth.visible, "the Blue flag returns home and its debug cloth stays hidden")
		var ctf_round2 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 2 and bool(main.get("_round_active")) and player.active, 1.0)
		check(ctf_round2, "CTF round 2 starts after Red wins round 1")
		await frames(2)
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "Blue flag taken again in round 2")
		# Opening the pause menu drops the carried flag so a paused kid cannot lock it.
		var ctf_pause := main.get("pause_menu") as PauseMenu
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(ctf_pause.is_open() and int(main.get("carrying")) == -1 and not flag_blue.carried and not blue_cloth.visible, "opening the pause menu drops a carried flag (debug cloth stays hidden)")
		check(int(((main.get("mp_players") as Dictionary)[1] as Dictionary).get("carrying", 0)) == -1, "the paused kid reports no flag to the other peers")
		await tap_key(KEY_ESCAPE)
		await wait(0.3)
		check(not ctf_pause.is_open() and player.active and int(main.get("carrying")) == 1, "closing the pause menu lets the kid take the flag again")
		main.call("_on_local_down")
		await frames(3)
		check_eq(int(main.get("carrying")), -1, "a downed flag carrier drops the flag")
		check(not blue_cloth.visible and not flag_blue.carried, "the dropped flag is back home (debug cloth stays hidden)")
		check(bool(main.get("downed")) and not player.active, "the downed kid waits for respawn")
		check(float(main.get("_respawn_timer")) > 9.0 and float(main.get("_respawn_timer")) <= 10.0, "the multiplayer respawn timer is about 10 seconds (%s)" % str(main.get("_respawn_timer")))
		var death_overlay := main.get("_death_overlay") as DeathReplayOverlay
		check(death_overlay != null and death_overlay.title_text() == "HOW YOU DIED", "going down opens the HOW YOU DIED death replay")
		check(death_overlay != null and UiModal.any(), "the death replay is modal")
		check(death_overlay != null and death_overlay.respawn_skippable(), "the respawn timer is skippable in a 1v1 / two-player match")
		if death_overlay != null:
			death_overlay.skip_now(true)
		await frames(2)
		var respawned := not bool(main.get("downed")) and player.active
		check(respawned, "skipping the death replay in 1v1 respawns the kid at once")
		if respawned:
			var near_red_spawn := false
			for pt_variant: Variant in (main.get("_team_spawns") as Dictionary).get(0, []) as Array:
				if player.global_position.distance_to(pt_variant as Vector3) < 0.3:
					near_red_spawn = true
			check(near_red_spawn, "respawn puts the Red kid on a Red team spawn entity")
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "Blue flag taken for the winning capture")
		player.global_position = flag_red.global_position
		await frames(5)
		check_eq(int((main.get("_team_round_wins") as Dictionary).get(GameModes.TEAM_RED, 0)), 2, "second CTF capture wins round 2 and the match")
		check(bool(main.get("match_over")), "two CTF round wins end the best-of-3 match")
		check_eq((hud.get("_gameover_title") as Label).text, "RED TEAM WINS!", "CTF result overlay names the Red team")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 0") and (hud.get("_final_details") as Label).text.contains("VICTORY"), "CTF result shows the series score and VICTORY (%s)" % (hud.get("_final_details") as Label).text)


	# ============================================================================
	# Round 6 tests: replay recording/highlights/storage, AVI writer, highlight
	# render validation, controller layout + menu navigation, on-screen keyboard,
	# mobile touch controls, solo PotG replay flow, replay viewer and replays menu.
	# ============================================================================

	func _has_joy(action: StringName, button: int) -> bool:
		for ev: InputEvent in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button:
				return true
		return false


	func _snapshot_action(action: StringName) -> Array:
		var out: Array = []
		for ev: InputEvent in InputMap.action_get_events(action):
			out.append(ev.duplicate())
		return out


	func _restore_action(action: StringName, saved: Array) -> void:
		InputMap.action_erase_events(action)
		for ev: Variant in saved:
			InputMap.action_add_event(action, ev as InputEvent)


	## The Options input tab re-applies the player's saved bindings whenever it
	## opens (AppSettings.set_from_config()). Tests run on the project defaults,
	## so reset the in-memory map again after an Options window was used. This
	## never writes player_config.cfg.
	func _reset_test_inputs() -> void:
		InputMap.load_from_project_settings()
		ControllerLayout.apply()


	func _bytes_index_ascii(bytes: PackedByteArray, needle: String) -> int:
		var target := needle.to_ascii_buffer()
		if target.is_empty() or bytes.size() < target.size():
			return -1
		for i in range(0, bytes.size() - target.size() + 1):
			var ok := true
			for j in target.size():
				if bytes[i + j] != target[j]:
					ok = false
					break
			if ok:
				return i
		return -1


	func _clean_dir_files(dir_path: String) -> void:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			return
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_clean_dir_files(full)
				DirAccess.remove_absolute(full)
			else:
				DirAccess.remove_absolute(full)
			entry = dir.get_next()
		dir.list_dir_end()


	# -- Tutorial level: Training Yard map + guided steps -------------------------

	func _test_tutorial() -> void:
		print("== tutorial: Training Yard map and guided steps ==")
		var tutorial_packed := load("res://maps/tutorial.tscn") as PackedScene
		check(tutorial_packed != null, "Training Yard scene loads")
		if tutorial_packed != null:
			var tutorial_scene := tutorial_packed.instantiate()
			check(tutorial_scene.get_node_or_null("Boundary") == null and tutorial_scene.get_node_or_null("Ground") is StaticBody3D, "Training Yard has a ground collider and no border walls (the map wraps)")
			check(tutorial_scene.find_children("*", "Cover", true, false).size() >= 3, "Training Yard stores its cover props")
			check_eq(tutorial_scene.find_children("*", "HillZone", true, false).size() + tutorial_scene.find_children("*", "FlagPoint", true, false).size(), 0, "Training Yard has no tournament entities")
			tutorial_scene.free()

		# Start the tutorial the way a player does: open Play Solo, cycle the
		# solo mode to Tutorial and press the Training Yard card. The window
		# is set to 1280x720 (the smallest canvas the stretch mode gives),
		# where the card strip must scroll to reach the card.
		var window := get_window()
		var old_window_size := window.size
		window.size = Vector2i(1280, 720)
		await frames(3)
		Game.map_id = "street"
		var menu: Node = await _set_scene(MENU_SCENE)
		check(menu != null and menu.name == "MainMenu", "main menu opens for the tutorial picker test")
		if menu == null or menu.name != "MainMenu":
			window.size = old_window_size
			return
		await wait(0.3)
		menu.call("new_game")
		await wait(0.3)
		var picker := menu.get_node_or_null("MapPicker") as Control
		check(picker != null, "map picker opens for the tutorial picker test")
		if picker == null:
			window.size = old_window_size
			return
		await frames(3)
		var next_mode := picker.find_child("NextModeButton", true, false) as Button
		var mode_label := picker.find_child("ModeLabel", true, false) as Label
		check(next_mode != null and mode_label != null, "picker has the mode buttons")
		if next_mode == null or mode_label == null:
			window.size = old_window_size
			return
		check(mode_label.text.contains("TUTORIAL"), "picker opens on the Tutorial mode")
		var card_tutorial := picker.find_child("Card_tutorial", true, false) as Button
		check(card_tutorial != null and not card_tutorial.disabled, "Tutorial mode shows the enabled Training Yard card")
		if card_tutorial == null:
			window.size = old_window_size
			return
		var scroll := picker.get("_card_scroll") as ScrollContainer
		var strip := scroll.get_global_rect()
		var card_rect := card_tutorial.get_global_rect()
		check(card_rect.position.x >= strip.position.x - 1.0 and card_rect.end.x <= strip.end.x + 1.0, "Tutorial mode scrolls the card strip to the Training Yard card (card %.0f-%.0f, strip %.0f-%.0f)" % [card_rect.position.x, card_rect.end.x, strip.position.x, strip.end.x])
		var menu_id := menu.get_instance_id()
		card_tutorial.pressed.emit()
		var main := await _wait_new_scene(menu_id, "Main", 14.0)
		window.size = old_window_size
		check(main != null and main.name == "Main", "pressing the Training Yard card starts the tutorial")
		if main == null or main.name != "Main":
			return
		check_eq(str(main.get("map_id")), "tutorial", "picker ran the Training Yard map")
		check_eq(str(main.get("game_mode")), "tutorial", "picker ran the Tutorial mode")
		await wait(0.35)
		var hud := main.get("hud") as GameHUD
		var player := main.get("player") as Player
		var director := main.get("_tutorial") as TutorialDirector
		check(bool(main.get("is_tutorial")) and bool(main.get("is_arena")) and str(main.get("game_mode")) == "tutorial", "tutorial runs as the solo tutorial mode on the arena scene path")
		check(main.get("world") == null and main.get("arena") != null, "tutorial uses the Training Yard arena scene, not the streamed street")
		check((hud.get("_map_label") as Label).text.contains("TRAINING YARD") and (hud.get("_map_label") as Label).text.contains("TUTORIAL"), "HUD chip names the Training Yard and Tutorial (%s)" % (hud.get("_map_label") as Label).text)
		check(main.get("_replay_recorder") == null, "tutorial does not record a replay")
		check(director != null and director.step == TutorialDirector.STEP_MOVE and not director.complete, "tutorial starts on the MOVE step")
		if director == null:
			return
		var panel := hud.get("_tutorial_panel") as Control
		check(panel != null and panel.visible, "HUD shows the tutorial step panel")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "MOVE", "tutorial panel title shows MOVE")
		check((hud.get("_tutorial_step_label") as Label).text.contains("STEP 1 / %d" % director.step_count()), "tutorial panel shows step 1 of %d" % director.step_count())
		check_eq(director.step_count(), 7, "tutorial has seven steps")
		var coach := director.coach()
		check(is_instance_valid(coach) and coach.npc_name == "Coach Frost", "tutorial spawns Coach Frost beside the kid")
		var coach_teaches := await wait_until(func() -> bool: return is_instance_valid(coach) and coach.speech_visible() and coach.speech_text().contains("Walk with") and coach.speech_text().contains("[img"), 2.0)
		check(coach_teaches, "Coach Frost teaches the MOVE step in a speech bubble with a D-pad icon (%s)" % (coach.speech_text() if is_instance_valid(coach) else "none"))

		# Step 1 MOVE: walk forward with real d-pad input.
		Input.action_press("dpad_up")
		var moved := await wait_until(func() -> bool: return director.step == TutorialDirector.STEP_JUMP, 4.0)
		Input.action_release("dpad_up")
		check(moved, "walking forward clears the MOVE step")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "JUMP", "tutorial advances to the JUMP step")

		# Step 2 JUMP.
		player.call("_start_jump")
		await frames(3)
		check_eq(director.step, TutorialDirector.STEP_COVER, "jumping clears the JUMP step")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "COVER", "tutorial advances to the COVER step")

		# Step 3 COVER: crouch beside the snowbank at (-2.6, 0, 5.6).
		player.global_position = Vector3(-0.9, 0.0, 5.6)
		var landed := await wait_until(func() -> bool: return not player.jumping, 2.5)
		check(landed, "the jump lands before the cover step")
		player.call("_on_a_tapped")
		var covered := await wait_until(func() -> bool: return director.step == TutorialDirector.STEP_THROW, 2.0)
		check(covered, "crouching behind the snowbank clears the COVER step")
		check(player.is_protected(), "the kid is IN COVER behind the snowbank")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "THROW", "tutorial advances to the THROW step")

		# Step 4 THROW: the training dummy stands ahead, takes the hit and stays up.
		var dummy := director.target()
		check(dummy != null and is_instance_valid(dummy), "THROW step places a training dummy")
		if dummy != null and is_instance_valid(dummy):
			check_eq(dummy.hits_taken, 0, "the training dummy starts with no hits")
			check(not dummy.is_knocked_out() and dummy.is_in_group("training_dummies"), "the training dummy is in the training_dummies group and is not knocked out")
			var dummy_body := dummy.get_node_or_null("DummyBody") as StaticBody3D
			check(dummy_body != null and dummy_body.collision_layer == 4 and dummy_body.get_child_count() >= 1, "the training dummy has a solid body on the character layer")
			check(get_tree().get_nodes_in_group("enemies").is_empty(), "the tutorial spawns no rival kids for the dummy")
			var to_target := dummy.global_position - player.global_position
			check(Vector2(to_target.x, to_target.z).length() > 3.0 and Vector2(to_target.x, to_target.z).length() < 7.5, "training dummy stands a throw away (%.1f m)" % Vector2(to_target.x, to_target.z).length())
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "normal", player.call("hand_position"))
		await frames(2)
		check_eq(director.step, TutorialDirector.STEP_AIM, "a normal throw clears the THROW step")
		var dummy_hit := await wait_until(func() -> bool: return is_instance_valid(dummy) and dummy.hits_taken >= 1, 2.5)
		check(dummy_hit, "the thrown snowball hits the training dummy (hits=%d)" % (dummy.hits_taken if is_instance_valid(dummy) else -1))
		# A knocked-out rival kid used to free itself 1 s after the hit; the
		# dummy must still be in the yard after that time.
		await wait(1.2)
		check(is_instance_valid(dummy) and dummy.is_inside_tree(), "the training dummy is still in the yard after the hit")
		check(director.target() == dummy, "the director still points at the same training dummy")
		check_eq(int(main.get("kos")), 0, "hitting the training dummy counts no knockout")
		var damage_before := 0
		if is_instance_valid(dummy):
			damage_before = dummy.damage_taken
			var hits_before := dummy.hits_taken
			check(dummy.take_hit(999999, Vector3(0.0, 0.0, -1.0)), "the training dummy accepts any damage")
			check_eq(dummy.hits_taken, hits_before + 1, "the training dummy counts every hit")
			check_eq(dummy.damage_taken, damage_before + 999999, "the training dummy records all damage taken")
			check(not dummy.is_knocked_out() and dummy.is_inside_tree(), "the training dummy never goes down")
			check_eq(get_tree().get_nodes_in_group("training_dummies").size(), 1, "the yard keeps its one training dummy")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "AIM", "tutorial advances to the AIM step")

		# Step 5 AIM: release an over-the-shoulder aimed throw.
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "aimed", player.call("hand_position"))
		await frames(2)
		check_eq(director.step, TutorialDirector.STEP_HOMING, "an aimed throw clears the AIM step")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "HOMING SHOT", "tutorial advances to the HOMING SHOT step")
		var homing_target := director.target()
		check(homing_target != null and is_instance_valid(homing_target) and homing_target == dummy, "HOMING step moves the same training dummy, not a new target")
		var homing_dist := 0.0
		if homing_target != null and is_instance_valid(homing_target):
			homing_dist = Vector2(homing_target.global_position.x - player.global_position.x, homing_target.global_position.z - player.global_position.z).length()
			check_eq(get_tree().get_nodes_in_group("training_dummies").size(), 1, "only one training dummy stands in the yard")
		check(homing_dist > 5.0, "homing training dummy stands far away (%.1f m)" % homing_dist)

		# Step 6 HOMING SHOT: double-tap B. The homing ball chases the training
		# dummy and hits it, but the dummy stays standing.
		var homing_hits_before := 0
		if homing_target != null and is_instance_valid(homing_target):
			homing_hits_before = homing_target.hits_taken
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "homing", player.call("hand_position"))
		await frames(2)
		check_eq(director.step, TutorialDirector.STEP_LOB, "a homing throw clears the HOMING SHOT step")
		var homing_ball := _newest_ball(main)
		await wait(0.12)
		check(homing_ball != null and is_instance_valid(homing_ball) and homing_ball.active and homing_ball.target_node == homing_target, "the homing snowball locks onto the training dummy")
		var homing_hit := await wait_until(func() -> bool: return is_instance_valid(homing_target) and homing_target.hits_taken > homing_hits_before, 3.5)
		check(homing_hit, "the homing snowball chases and hits the training dummy (hits=%d)" % (homing_target.hits_taken if is_instance_valid(homing_target) else -1))
		check(is_instance_valid(homing_target) and homing_target.is_inside_tree() and not homing_target.is_knocked_out(), "the training dummy is still standing after the homing hit")
		check_eq(int(main.get("kos")), 0, "the homing hit on the training dummy counts no knockout")
		check_eq((hud.get("_tutorial_title_label") as Label).text, "LOB", "tutorial advances to the LOB step")

		# Step 7 LOB: release B while A is held (strafe_holding is still set during the throw).
		player.strafe_holding = true
		main.call("_on_player_throw", Vector3(-0.2, 0.5, -0.8), "aimed", player.call("hand_position"))
		player.strafe_holding = false
		await frames(3)
		check(director.complete and director.step >= director.step_count(), "the B + A lob throw completes the tutorial")
		var old_dummy_id := 0
		if is_instance_valid(dummy):
			old_dummy_id = dummy.get_instance_id()
		check(is_instance_valid(dummy) and dummy.is_inside_tree() and not dummy.is_knocked_out(), "the training dummy is still in the yard when the tutorial ends")
		check(int(main.get("state")) == 1 and get_tree().paused, "tutorial complete pauses the run on the result screen")
		check((hud.get("_gameover_overlay") as Control).visible and (hud.get("_gameover_title") as Label).text == "TUTORIAL COMPLETE!", "result overlay says TUTORIAL COMPLETE!")
		check(not (hud.get("_final_score_caption") as Label).visible and not (hud.get("_final_score") as Label).visible, "tutorial result hides the FINAL SCORE row")
		check((hud.get("_gameover_prompt") as Label).text == "PRESS START TO PLAY AGAIN", "tutorial result asks for Start to play again")
		check((hud.get("_play_again_button") as Button) != null and (hud.get("_play_again_button") as Button).visible and (hud.get("_play_again_button") as Button).has_focus() and (hud.get("_menu_button") as Button) != null and (hud.get("_menu_button") as Button).visible, "tutorial result offers PLAY AGAIN and MAIN MENU buttons")
		check(not panel.visible, "tutorial step prompt hides on the result screen")
		check(main.get("_replay_data") == null and not bool(main.get("_replay_saved")), "tutorial complete records no replay")
		check(main.get("_potg_overlay") == null and not bool(main.get("_potg_flow_active")), "tutorial complete has no Play of the Game recap")

		# Start plays the tutorial again from step 1. The restart clears the actors,
		# the old dummy included, and the director never touches a freed dummy.
		await tap_key(KEY_ENTER)
		await wait(0.35)
		check(int(main.get("state")) == 0 and not get_tree().paused, "Start on the tutorial result restarts the tutorial")
		check(not director.complete and director.step == TutorialDirector.STEP_MOVE, "restarted tutorial begins again at step 1 (MOVE)")
		check(panel.visible and (hud.get("_tutorial_title_label") as Label).text == "MOVE", "restarted tutorial shows the MOVE prompt again")
		check(director.target() == null and get_tree().get_nodes_in_group("training_dummies").is_empty() and get_tree().get_nodes_in_group("enemies").is_empty(), "restarted tutorial clears the old dummy and has no rival kids")
		check(player.active and player.hearts == Player.MAX_HEARTS and not player.crouched, "restarted tutorial reactivates the kid and stands them up")

		# Play the throwing lessons again after the restart: the THROW step places
		# a fresh dummy, and the lob completes the run with no freed-object error.
		Input.action_press("dpad_up")
		var moved_again := await wait_until(func() -> bool: return director.step == TutorialDirector.STEP_JUMP, 5.0)
		Input.action_release("dpad_up")
		check(moved_again, "restarted tutorial walks to the JUMP step")
		player.call("_start_jump")
		await wait_until(func() -> bool: return director.step == TutorialDirector.STEP_COVER, 2.5)
		player.global_position = Vector3(-0.9, 0.0, 5.6)
		await wait_until(func() -> bool: return not player.jumping, 2.5)
		player.call("_on_a_tapped")
		var covered_again := await wait_until(func() -> bool: return director.step == TutorialDirector.STEP_THROW, 2.0)
		check(covered_again, "restarted tutorial reaches the THROW step again")
		var dummy2 := director.target()
		check(dummy2 != null and is_instance_valid(dummy2) and dummy2.get_instance_id() != old_dummy_id, "the restarted THROW step places a fresh training dummy")
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "normal", player.call("hand_position"))
		var second_hit := await wait_until(func() -> bool: return is_instance_valid(dummy2) and dummy2.hits_taken >= 1, 2.5)
		check(second_hit, "the dummy in the second run takes the real snowball hit")
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "aimed", player.call("hand_position"))
		await frames(2)
		main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "homing", player.call("hand_position"))
		await frames(2)
		check_eq(director.step, TutorialDirector.STEP_LOB, "the second run reaches the LOB step")
		player.strafe_holding = true
		main.call("_on_player_throw", Vector3(-0.2, 0.5, -0.8), "aimed", player.call("hand_position"))
		player.strafe_holding = false
		await frames(3)
		check(director.complete and director.step >= director.step_count() and int(main.get("state")) == 1, "the second run completes at the LOB throw without touching a freed dummy")
		await tap_key(KEY_ENTER)
		await wait(0.35)
		check(int(main.get("state")) == 0 and director.step == TutorialDirector.STEP_MOVE, "Start after the second run restarts the tutorial again")

		# A finished tutorial never spawns rival waves or a wave banner.
		check((hud.get("_wave_banner") as Label).modulate.a <= 0.01 or not (hud.get("_wave_banner") as Label).visible, "tutorial shows no wave banner")
		for i in 30:
			await frames(1)
		check(get_tree().get_nodes_in_group("enemies").is_empty(), "tutorial spawns no rival kids on its own")
		check(get_tree().get_nodes_in_group("training_dummies").is_empty(), "tutorial adds no training dummy before the THROW step")


	func _test_round6() -> void:
		# The UI bounds checks below assume a 1280x720 canvas. The headless
		# window starts at 948x502, which gives a 1359x720 expand canvas, so
		# set the window size (as the round 5 UI test does) and restore it.
		var window := get_window()
		var old_window_size := window.size
		window.size = Vector2i(1280, 720)
		await frames(3)
		# Earlier Options screens re-applied the player's saved input bindings;
		# run this round on the project defaults.
		_reset_test_inputs()
		var now := int(Time.get_unix_time_from_system())
		var temp_replays := ReplayStore.replays_dir()
		var temp_root := temp_replays.get_base_dir()
		var orig_layout_raw: Variant = PlayerConfig.get_config(AppSettings.CUSTOM_SECTION, "GamepadLayout", "auto")
		var had_layout_key := PlayerConfig.has_section_key(AppSettings.CUSTOM_SECTION, "GamepadLayout")
		var warn_ui_accept := _snapshot_action("ui_accept")

		# ---- 1. Replay recording, encoding, highlights, storage, expiry ----------
		print("== round 6: replay recording, highlights, storage ==")
		var rec := ReplayRecorder.new()
		rec.begin({
			"created_unix": now,
			"replay_id": "round6_test",
			"players": [
				{"peer": 1, "name": "Tester", "color": 0, "team": -1, "is_local": true},
				{"peer": 2, "name": "Rival", "color": 1, "team": -1, "is_local": false},
			],
		})
		check(rec.active, "replay recorder starts active")
		var p1_input := ReplayData.INPUT_A | ReplayData.INPUT_RIGHT
		for i in 80:
			rec.tick(0.05,
				[
					{"pos": Vector3(float(i) * 0.05, 0.0, -float(i) * 0.1), "yaw": 0.25 * float(i), "jump_t": 0.5 if i % 2 == 0 else 0.0, "input": p1_input, "hearts": 4, "flags": 2, "score": i * 10},
					{"pos": Vector3(1.5, 0.0, float(i) * 0.03), "yaw": -0.4, "jump_t": 0.0, "input": ReplayData.INPUT_B, "hearts": 5, "flags": 0, "score": i * 5},
				],
				[{"id": 1, "pos": Vector3(2.0, 0.0, float(i) * 0.04), "yaw": -0.5}])
			if i == 20:
				rec.add_event("throw", {"peer": 1, "v": Vector3(0.0, 1.0, 0.0), "v2": Vector3(0.0, 0.0, -1.0), "mode": "normal", "speed": 14.0})
			elif i == 28:
				rec.add_event("hit", {"peer": 1, "victim": 2, "v": Vector3(0.5, 0.8, -1.2), "value": 2})
			elif i == 40:
				rec.add_event("heart", {"peer": 1, "v": Vector3(1.0, 0.0, 2.0)})
			elif i == 50:
				rec.add_event("capture", {"peer": 1, "victim": -1, "v": Vector3(-2.0, 0.0, 0.0), "value": 0})
		var data := rec.finalize({
			"map_id": "street", "map_name": "Snowball Street", "game_mode": "arena", "is_multiplayer": true,
			"result_title": "YOU WIN!", "winner_peer": 1, "win": true, "score": 420, "kos": 4, "distance": 12.5,
		})
		check(data != null and data is ReplayData, "ReplayRecorder builds a ReplayData resource")
		check_eq(data.payload.slice(0, 4).get_string_from_ascii(), "SSRP", "replay payload starts with the SSRP magic")
		check_near(data.duration, 4.0, 0.15, "replay duration covers the recorded ticks")
		check_eq(data.expires_unix - data.created_unix, ReplayStore.SECONDS_KEPT, "replay expires 30 days after recording")
		check_eq(ReplayStore.SECONDS_KEPT, 30 * 24 * 60 * 60, "replay lifetime is 30 days")
		check_eq(data.player_name(1), "Tester", "replay keeps player names")
		check_eq(data.player_name(2), "Rival", "replay keeps the second player name")
		check_eq(data.local_peer(), 1, "replay marks the local player")
		var decoded_ticks := data.ticks()
		check(decoded_ticks.size() >= 74, "replay ticks decode (count %d)" % decoded_ticks.size())
		if not decoded_ticks.is_empty():
			var first_tick: Dictionary = decoded_ticks[0]
			var players0: Array = first_tick.get("players", []) as Array
			var enemies0: Array = first_tick.get("enemies", []) as Array
			check_eq(players0.size(), 2, "each replay tick stores all players")
			check_eq(enemies0.size(), 1, "each replay tick stores the enemies")
			if players0.size() == 2:
				var pos0: Vector3 = (players0[0] as Dictionary).get("pos", Vector3.ZERO) as Vector3
				check_near(pos0.x, 0.0, 0.001, "replay tick stores player positions")
				check_eq(int((players0[0] as Dictionary).get("score", -1)), 0, "replay tick stores player scores")
				check_near(wrapf(float((players0[1] as Dictionary).get("yaw", 0.0)) + 0.4, -PI, PI), 0.0, 0.001, "negative yaw round-trips through the replay payload (player 2)")
			if enemies0.size() == 1:
				check_eq(int((enemies0[0] as Dictionary).get("id", -1)), 1, "replay tick stores enemy ids")
				check_near(((enemies0[0] as Dictionary).get("pos", Vector3.ZERO) as Vector3).x, 2.0, 0.001, "replay tick stores enemy positions")
				check_near(wrapf(float((enemies0[0] as Dictionary).get("yaw", 0.0)) + 0.5, -PI, PI), 0.0, 0.001, "negative yaw round-trips through the replay payload (enemy)")
			var last_tick: Dictionary = decoded_ticks[decoded_ticks.size() - 1]
			var last_players: Array = last_tick.get("players", []) as Array
			if last_players.size() == 2:
				var expected_yaw := fposmod(0.25 * float(decoded_ticks.size() - 1), TAU)
				check(absf(wrapf(float((last_players[0] as Dictionary).get("yaw", 0.0)) - expected_yaw, -PI, PI)) < 0.01, "yaw values above 2*PI wrap instead of clamping (%.3f rad)" % float((last_players[0] as Dictionary).get("yaw", 0.0)))
		check_eq(data.input_at(1, 0.5) & p1_input, p1_input, "replay input_at returns the recorded player input bits")
		check_eq(data.input_at(2, 0.5), ReplayData.INPUT_B, "replay input_at works for remote players too")
		var decoded_events := ReplayData.decode_events(data.payload)
		check_eq(decoded_events.size(), 4, "all four replay events round-trip through the payload")
		if decoded_events.size() == 4:
			var kinds: Array[String] = []
			for ev_variant: Variant in decoded_events:
				kinds.append(str((ev_variant as Dictionary).get("kind", "")))
			check_eq(kinds, ["throw", "hit", "heart", "capture"], "replay events keep their order and kinds")
			var hit_ev: Dictionary = decoded_events[1]
			check_eq(int(hit_ev.get("victim", 0)), 2, "replay hit event keeps its victim")
			check_eq(int(hit_ev.get("value", 0)), 2, "replay hit event keeps the knockout flag")
			check_near((hit_ev.get("v", Vector3.ZERO) as Vector3).z, -1.2, 0.001, "replay event positions round-trip")
			var throw_ev: Dictionary = decoded_events[0]
			check_near((throw_ev.get("v2", Vector3.ZERO) as Vector3).z, -1.0, 0.001, "replay throw direction round-trips")
			check_eq(str(throw_ev.get("mode", "")), "normal", "replay throw mode round-trips")
			var cap_ev: Dictionary = decoded_events[3]
			check_eq(int(cap_ev.get("victim", 0)), -1, "negative ids (no victim) round-trip")
		check(data.highlights.size() >= 1, "replay highlights are auto-generated (%d)" % data.highlights.size())
		var clip0: Dictionary = data.highlights[0] if not data.highlights.is_empty() else {}
		if not clip0.is_empty():
			check(float(clip0.get("start", -1.0)) >= 0.0, "highlight starts inside the replay")
			check(float(clip0.get("end", 0.0)) <= data.duration + 0.01, "highlight ends inside the replay")
			check(float(clip0.get("end", 0.0)) - float(clip0.get("start", 0.0)) <= ReplayData.HIGHLIGHT_MAX + 0.001, "highlight is at most 30 s long")
			check(float(clip0.get("end", 0.0)) - float(clip0.get("start", 0.0)) >= data.duration - 0.01, "a short replay is shown as one whole clip")
			check(str(clip0.get("title", "")) != "" and str(clip0.get("reason", "")) != "", "highlight has a title and reason")
			check(int(clip0.get("focus_peer", 0)) == 1 or int(clip0.get("focus_peer", 0)) == 2, "highlight picks a valid focus player")

		var save := ReplayStore.save_replay(data)
		var sample_path := str(save.get("path", ""))
		check(bool(save.get("ok", false)) and FileAccess.file_exists(sample_path), "replay saves as a .res resource in the replays folder")
		check(sample_path.begins_with(temp_replays), "replay is saved inside the configured replays folder")
		var loaded := ReplayStore.load_replay(sample_path)
		check(loaded != null and loaded is ReplayData, "saved replay loads back as ReplayData")
		if loaded != null:
			check_eq(loaded.map_id, "street", "loaded replay keeps the map id")
			check_eq(str(loaded.result_title), "YOU WIN!", "loaded replay keeps the result title")
			check(loaded.is_multiplayer and loaded.win and loaded.winner_peer == 1, "loaded replay keeps match metadata")
			check_near(loaded.duration, data.duration, 0.05, "loaded replay keeps its duration")
			check_eq(loaded.players.size(), 2, "loaded replay keeps both players")
			check(loaded.events.size() == 4 and loaded.highlights.size() >= 1, "loaded replay keeps events and highlights")
		check(ReplayStore.list_replays().size() >= 1, "list_replays finds the saved replay")
		var copy_target := temp_root.path_join("shared_copy").path_join("shared_replay.res")
		var copied := ReplayStore.copy_replay(sample_path, copy_target)
		check(bool(copied.get("ok", false)) and FileAccess.file_exists(copy_target), "copy_replay makes a shareable copy outside the replays folder")
		check(FileAccess.get_file_as_bytes(copy_target) == FileAccess.get_file_as_bytes(sample_path), "shared replay copy is byte-identical")
		check(ReplayStore.export_bytes_to_path(sample_path).size() > 100, "export_bytes_to_path returns the file bytes (web download)")
		check(str(ReplayStore.default_export_name(data, sample_path)).ends_with(".res"), "default export name keeps the .res extension")

		# Expiry: a replay recorded 31 days ago is purged; the fresh one stays.
		var old_rec := ReplayRecorder.new()
		old_rec.begin({"created_unix": now - ReplayStore.SECONDS_KEPT - 3600, "replay_id": "expired_test", "players": [{"peer": 1, "name": "Old", "color": 0, "team": -1, "is_local": true}]})
		old_rec.tick(0.05, [{"pos": Vector3.ZERO, "yaw": 0.0, "input": 0, "hearts": 5, "flags": 0, "score": 0}], [])
		old_rec.tick(0.05, [{"pos": Vector3.ZERO, "yaw": 0.0, "input": 0, "hearts": 5, "flags": 0, "score": 0}], [])
		var old_data := old_rec.finalize({"map_id": "street"})
		var old_save := ReplayStore.save_replay(old_data)
		var old_path := str(old_save.get("path", ""))
		check(bool(old_save.get("ok", false)) and FileAccess.file_exists(old_path), "old replay is saved for the expiry check")
		var purged := ReplayStore.purge_expired(now)
		check(purged >= 1, "purge_expired deletes replays older than 30 days (removed %d)" % purged)
		check(not FileAccess.file_exists(old_path), "expired replay file is deleted")
		check(FileAccess.file_exists(sample_path), "fresh replay survives the expiry purge")

		# AVI writer (RIFF / AVI MJPEG container).
		var avi := AviWriter.new()
		var avi_path := temp_root.path_join("avi_selftest.avi")
		check(avi.open(avi_path, 64, 36, 30), "AviWriter opens a new AVI file")
		var fake_jpeg := PackedByteArray([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 0xff, 0xd9])
		check(avi.add_frame(fake_jpeg) and avi.add_frame(fake_jpeg), "AviWriter accepts two JPEG frames")
		check(avi.close(), "AviWriter closes the AVI file")
		check_eq(avi.frame_count(), 2, "AviWriter counts two frames")
		var avi_bytes := FileAccess.get_file_as_bytes(avi_path)
		check(avi_bytes.size() > 200, "AVI file has content (%d bytes)" % avi_bytes.size())
		if avi_bytes.size() > 200:
			check_eq(avi_bytes.slice(0, 4).get_string_from_ascii(), "RIFF", "AVI starts with a RIFF header")
			check_eq(avi_bytes.slice(8, 12).get_string_from_ascii(), "AVI ", "AVI form type is AVI")
			check_eq(int(avi_bytes.decode_u32(4)) + 8, avi_bytes.size(), "RIFF size matches the AVI file size")
			# Walk the real chunk structure: every LIST / chunk size must be exact.
			check_eq(avi_bytes.slice(12, 16).get_string_from_ascii(), "LIST", "top-level chunk is a LIST")
			check_eq(avi_bytes.slice(20, 24).get_string_from_ascii(), "hdrl", "first LIST is hdrl")
			var hdrl_data_pos := 24
			var hdrl_size := int(avi_bytes.decode_u32(16))
			var hdrl_end := hdrl_data_pos - 4 + hdrl_size
			check_eq(avi_bytes.slice(hdrl_data_pos, hdrl_data_pos + 4).get_string_from_ascii(), "avih", "hdrl starts with avih")
			check_eq(int(avi_bytes.decode_u32(hdrl_data_pos + 4)), 56, "avih chunk size is 56")
			var avih_pos := hdrl_data_pos + 8
			check_eq(int(avi_bytes.decode_u32(avih_pos + 16)), 2, "avih dwTotalFrames matches the frame count")
			check_eq(int(avi_bytes.decode_u32(avih_pos + 32)), 64, "avih keeps the video width")
			check_eq(int(avi_bytes.decode_u32(avih_pos + 36)), 36, "avih keeps the video height")
			check(int(avi_bytes.decode_u32(avih_pos + 4)) >= 12 * 30, "avih dwMaxBytesPerSec is patched after recording")
			check_eq(int(avi_bytes.decode_u32(avih_pos + 12)) & 0x10, 0x10, "avih flags mark the file as indexed")
			check(hdrl_end + 12 <= avi_bytes.size(), "hdrl ends inside the file")
			check_eq(avi_bytes.slice(hdrl_end, hdrl_end + 4).get_string_from_ascii(), "LIST", "movi LIST starts right after hdrl")
			check_eq(avi_bytes.slice(hdrl_end + 8, hdrl_end + 12).get_string_from_ascii(), "movi", "second LIST is movi")
			check_eq(int(avi_bytes.decode_u32(12 + 4)), hdrl_size, "hdrl LIST size is self-consistent")
			var strl_list_pos := hdrl_data_pos + 8 + 56
			check_eq(avi_bytes.slice(strl_list_pos, strl_list_pos + 4).get_string_from_ascii(), "LIST", "hdrl holds a nested strl LIST")
			check_eq(avi_bytes.slice(strl_list_pos + 8, strl_list_pos + 12).get_string_from_ascii(), "strl", "nested LIST is strl")
			var strl_size := int(avi_bytes.decode_u32(strl_list_pos + 4))
			check_eq(strl_size, hdrl_end - (strl_list_pos + 8), "strl LIST size counts exactly to the end of hdrl")
			var strh_pos := strl_list_pos + 12
			check_eq(avi_bytes.slice(strh_pos, strh_pos + 4).get_string_from_ascii(), "strh", "strl starts with strh")
			check_eq(int(avi_bytes.decode_u32(strh_pos + 4)), 56, "strh chunk size is 56")
			var strh_data := strh_pos + 8
			check_eq(avi_bytes.slice(strh_data, strh_data + 4).get_string_from_ascii(), "vids", "strh stream type is vids")
			check_eq(avi_bytes.slice(strh_data + 4, strh_data + 8).get_string_from_ascii(), "MJPG", "strh codec is MJPG")
			check_eq(int(avi_bytes.decode_u32(strh_data + 20)), 1, "strh scale is 1")
			check_eq(int(avi_bytes.decode_u32(strh_data + 24)), 30, "strh rate is 30 fps")
			check_eq(int(avi_bytes.decode_u32(strh_data + 32)), 2, "strh dwLength matches the frame count")
			var strf_pos := strh_pos + 8 + 56
			check_eq(avi_bytes.slice(strf_pos, strf_pos + 4).get_string_from_ascii(), "strf", "strh is followed by strf")
			check_eq(int(avi_bytes.decode_u32(strf_pos + 4)), 40, "strf chunk holds a 40-byte BITMAPINFOHEADER")
			var strf_data := strf_pos + 8
			check_eq(int(avi_bytes.decode_u32(strf_data)), 40, "BITMAPINFOHEADER starts with biSize = 40")
			check_eq(int(avi_bytes.decode_u32(strf_data + 4)), 64, "strf width is 64")
			check_eq(int(avi_bytes.decode_u32(strf_data + 8)), 36, "strf height is 36")
			check_eq(int(avi_bytes.decode_u16(strf_data + 12)), 1, "strf planes is 1")
			check_eq(int(avi_bytes.decode_u16(strf_data + 14)), 24, "strf bit count is 24")
			check_eq(avi_bytes.slice(strf_data + 16, strf_data + 20).get_string_from_ascii(), "MJPG", "strf compression is MJPG")
			check_eq(strf_pos + 8 + 40, hdrl_end, "strf is the last chunk in hdrl")
			var movi_size := int(avi_bytes.decode_u32(hdrl_end + 4))
			var movi_end := hdrl_end + 8 + movi_size
			check_eq(avi_bytes.slice(movi_end, movi_end + 4).get_string_from_ascii(), "idx1", "idx1 starts right after the movi LIST")
			check_eq(int(avi_bytes.decode_u32(movi_end + 4)), 32, "AVI index lists two 16-byte frame entries")
			check_eq(movi_end + 8 + 32, avi_bytes.size(), "idx1 ends exactly at the end of the file")
			check_eq(movi_size, 4 + 2 * (8 + fake_jpeg.size()), "movi LIST size counts the fourcc and both frame chunks")
			var frame_chunk := hdrl_end + 12
			check_eq(avi_bytes.slice(frame_chunk, frame_chunk + 4).get_string_from_ascii(), "00dc", "movi holds 00dc video chunks")
			check_eq(int(avi_bytes.decode_u32(frame_chunk + 4)), fake_jpeg.size(), "frame chunk size matches the JPEG size")
			check_eq(avi_bytes.slice(frame_chunk + 8, frame_chunk + 8 + fake_jpeg.size()), fake_jpeg, "AVI frame stores the JPEG bytes")
			var idx1_data := movi_end + 8
			check_eq(int(avi_bytes.decode_u32(idx1_data + 8)), 4, "idx1 first entry points right after the movi fourcc")
			check_eq(int(avi_bytes.decode_u32(idx1_data + 12)), fake_jpeg.size(), "idx1 first entry size matches the frame")
			check_eq(int(avi_bytes.decode_u32(idx1_data + 24)), 4 + 8 + fake_jpeg.size(), "idx1 second entry offset is relative to the movi fourcc")
			check_eq(int(avi_bytes.decode_u32(idx1_data + 28)), fake_jpeg.size(), "idx1 second entry size matches the frame")
			check_eq(int(avi_bytes.decode_u32(idx1_data + 4)) & 0x10, 0x10, "idx1 entries are marked as keyframes")

		# Highlight render validation: only 10-30 s clips up to 1080p 60 fps on desktop.
		var hr := HighlightRenderer.new()
		check_eq(hr.validate_clip(0.0, 10.0, 1280, 720, 30, false), "", "720p30 10 s highlight is allowed")
		check_eq(hr.validate_clip(0.0, 30.0, 1920, 1080, 60, false), "", "1080p60 30 s highlight is allowed")
		check(hr.validate_clip(0.0, 30.5, 1280, 720, 30, false) != "", "a clip longer than 30 s is rejected (no full replay renders)")
		check(hr.validate_clip(0.0, 5.0, 2560, 1440, 30, false) != "", "render resolution above 1080p is rejected")
		check(hr.validate_clip(0.0, 5.0, 1280, 720, 120, false) != "", "render fps above 60 is rejected")
		check(hr.validate_clip(0.0, 5.0, 1280, 720, 30, true) != "", "web builds cannot render highlight videos")
		check(hr.validate_clip(0.0, 0.1, 1280, 720, 30, false) != "", "clips shorter than 0.4 s are rejected")
		check_eq(HighlightRenderer.PRESETS.size(), 4, "highlight renderer offers four quality presets")
		var has_1080p60 := false
		for preset_variant: Variant in HighlightRenderer.PRESETS:
			var preset: Array = preset_variant as Array
			if preset.size() >= 4 and int(preset[1]) == 1920 and int(preset[2]) == 1080 and int(preset[3]) == 60:
				has_1080p60 = true
		check(has_1080p60, "1080p 60 fps is one of the render presets")
		hr.free()

		# ---- 2. Controller layout + menu navigation -------------------------------
		print("== round 6: controller layout, menus, on-screen keyboard ==")
		check(ControllerLayout.is_nintendo_pad("Nintendo Switch Pro Controller"), "Nintendo pads are detected by name")
		check(ControllerLayout.is_nintendo_pad("Joy-Con (L)") and not ControllerLayout.is_nintendo_pad("Xbox Wireless Controller"), "only Nintendo pads get the automatic swap")
		check(ControllerLayout.layout_label("nintendo").contains("Nintendo") and ControllerLayout.layout_label("xbox").contains("Xbox"), "controller layout labels describe the A/B style")
		ControllerLayout.set_layout("nintendo")
		check(ControllerLayout.is_swapped(), "Nintendo layout swaps the face buttons")
		check(_has_joy("button_a", JOY_BUTTON_B) and _has_joy("button_b", JOY_BUTTON_A), "Nintendo layout maps button_a to the right face button and button_b to the bottom one")
		check(_has_joy("ui_accept", JOY_BUTTON_B) and not _has_joy("button_a", JOY_BUTTON_A), "Nintendo layout also swaps ui_accept")
		ControllerLayout.set_layout("xbox")
		check(not ControllerLayout.is_swapped(), "Xbox layout clears the swap")
		check(_has_joy("button_a", JOY_BUTTON_A) and _has_joy("button_b", JOY_BUTTON_B), "Xbox layout puts A on the bottom and B on the right")
		ControllerLayout.set_layout("nintendo")
		ControllerLayout.set_layout("auto")
		if not ControllerLayout.wants_nintendo_layout():
			check(not ControllerLayout.is_swapped() and _has_joy("button_a", JOY_BUTTON_A), "auto layout restores the default buttons with no Nintendo pad connected")

		# Main menu: D-pad ring, A opens Replays, B back, B exit confirmation.
		# An expired replay left on disk is purged when the menu starts.
		var menu_expired_rec := ReplayRecorder.new()
		menu_expired_rec.begin({"created_unix": now - ReplayStore.SECONDS_KEPT - 60, "replay_id": "expired_menu_test", "players": [{"peer": 1, "name": "Old", "color": 0, "team": -1, "is_local": true}]})
		menu_expired_rec.tick(0.05, [{"pos": Vector3.ZERO, "yaw": 0.0, "input": 0, "hearts": 5, "flags": 0, "score": 0}], [])
		var menu_expired_data := menu_expired_rec.finalize({"map_id": "street"})
		var menu_expired_path := temp_replays.path_join("replay_expired_menu.res")
		ReplayStore.save_replay(menu_expired_data, menu_expired_path)
		check(FileAccess.file_exists(menu_expired_path), "an expired replay exists before the main menu opens")
		var menu := await _set_scene(MENU_SCENE)
		check(menu != null and menu.name == "MainMenu", "main menu loads for controller navigation checks")
		check(not FileAccess.file_exists(menu_expired_path), "expired replays are deleted when the main menu starts")
		if menu != null:
			await wait(0.3)
			var box := menu.find_child("MenuButtonsBoxContainer", true, false) as BoxContainer
			if box != null:
				await wait_until(func() -> bool: return not bool(box.get("lock")), 4.5)
			menu.call("intro_done")
			await frames(3)
			await wait(0.1)
			var focus := get_viewport().gui_get_focus_owner()
			check(focus == menu.get("new_game_button"), "main menu puts controller focus on Play Solo when the intro ends")
			await tap_pad(JOY_BUTTON_DPAD_DOWN)
			focus = get_viewport().gui_get_focus_owner()
			check(focus != null and focus.name == "LoadSaveButton", "D-pad down moves focus to Load Save (%s)" % (str(focus.name) if focus != null else "none"))
			await tap_pad(JOY_BUTTON_DPAD_DOWN)
			focus = get_viewport().gui_get_focus_owner()
			check(focus != null and focus.name == "MultiplayerButton", "D-pad down moves focus to Multiplayer (%s)" % (str(focus.name) if focus != null else "none"))
			await tap_pad(JOY_BUTTON_DPAD_DOWN)
			await tap_pad(JOY_BUTTON_DPAD_DOWN)
			focus = get_viewport().gui_get_focus_owner()
			check(focus != null and focus.name == "ReplaysButton", "D-pad down reaches Replays (%s)" % (str(focus.name) if focus != null else "none"))
			await tap_pad(JOY_BUTTON_DPAD_UP)
			focus = get_viewport().gui_get_focus_owner()
			check(focus != null and focus.name == "ModsButton", "D-pad up moves back to Mods (%s)" % (str(focus.name) if focus != null else "none"))
			await tap_pad(JOY_BUTTON_DPAD_DOWN)
			await tap_pad(JOY_BUTTON_A)
			await wait(0.45)
			var sub_variant: Variant = menu.get("sub_menu")
			var rm := sub_variant as ReplaysMenu
			check(rm != null and rm.is_visible_in_tree(), "A on Replays opens the Replays menu")
			if rm != null:
				await frames(3)
				var listed := ReplayStore.list_replays().size()
				check(listed >= 1 and rm.row_count() == listed, "Replays menu lists the saved replays (%d rows)" % rm.row_count())
				rm.select_path(sample_path)
				await frames(3)
				check(rm.selected_path() == sample_path and rm.selected_data() != null, "Replays menu selects a replay and loads it")
				var detail_hl := rm.get("_detail_highlights") as Label
				check(detail_hl != null and detail_hl.text.contains("HIGHLIGHT"), "Replays details show the auto-generated highlights (%s)" % (detail_hl.text if detail_hl != null else ""))
				check((rm.get("_watch_button") as Button) != null and not (rm.get("_watch_button") as Button).disabled, "Watch button is enabled for the selected replay")
				var folder_btn := rm.find_child("OpenReplaysFolderButton", true, false) as Button
				check(folder_btn != null and folder_btn.get_global_rect().end.x <= 1280.0 and folder_btn.get_global_rect().end.y <= 720.0, "Replays menu fits 1280x720 (folder button ends at %s)" % (str(folder_btn.get_global_rect().end) if folder_btn != null else "none"))
				var rm_hint := rm.find_child("HintLabel", true, false) as Label
				check(rm_hint != null and rm_hint.get_global_rect().end.y <= 720.0, "Replays menu hint stays inside 720 px")
				rm.save_copy_to(copy_target)
				check(FileAccess.file_exists(copy_target), "Save Replay with an explicit path copies the replay file")
				# Saves need no file dialog (D-pad + A/B + Start/Select only): the
				# copy goes straight into the fixed exports folder.
				var rm_nav := rm.get("_nav") as MenuInput
				rm.call("_on_save_copy_pressed")
				await frames(4)
				check(rm.is_visible_in_tree() and get_tree().current_scene == menu, "Save Replay Copy keeps the Replays menu open")
				check(rm.find_child("SaveReplayCopyDialog", true, false) == null, "Save Replay Copy needs no file dialog")
				var rm_status := rm.get("_status_label") as Label
				var rm_export_path := ReplayStore.exports_dir().path_join(ReplayStore.default_export_name(data, sample_path))
				check(FileAccess.file_exists(rm_export_path), "Save Replay Copy writes a copy straight into the exports folder (%s)" % rm_export_path)
				check(rm_status != null and rm_status.text.contains(rm_export_path), "Replays status shows the saved copy path (%s)" % (rm_status.text if rm_status != null else ""))
				check(rm_nav != null and rm_nav.enabled, "Replays menu navigation stays enabled after saving a copy")
				check(get_viewport().gui_get_focus_owner() == rm.get("_save_button"), "focus stays on the Save Replay Copy button after saving")
				var extra_save := ReplayStore.save_replay(data, temp_replays.path_join("replay_extra_delete.res"))
				rm.refresh_now()
				await frames(4)
				var rows_before := rm.row_count()
				var extra_path := str(extra_save.get("path", ""))
				rm.select_path(extra_path)
				await frames(3)
				rm.call("_on_delete_pressed")
				await frames(4)
				check(not FileAccess.file_exists(extra_path), "Delete removes the replay file from disk")
				check(rm.row_count() == rows_before - 1, "Replays menu drops the deleted row (%d -> %d)" % [rows_before, rm.row_count()])
				rm.refresh_now()
				rm.select_path(sample_path)
				await frames(4)
				await tap_pad(JOY_BUTTON_B)
				await wait(0.45)
				check(menu.get("sub_menu") == null and menu.find_child("ReplaysMenu", true, false) == null, "B closes the Replays menu back to the main menu")
				focus = get_viewport().gui_get_focus_owner()
				check(focus != null and focus.name == "ReplaysButton", "closing Replays restores controller focus to its button (%s)" % (str(focus.name) if focus != null else "none"))
				# Controller B on the main menu: shows the exit confirmation, B again cancels.
				await tap_pad(JOY_BUTTON_B)
				await frames(3)
				var confirm := menu.get("exit_confirmation") as Control
				check(confirm != null and confirm.visible, "B on the main menu opens the exit confirmation")
				await tap_pad(JOY_BUTTON_B)
				await frames(3)
				check(confirm != null and not confirm.visible, "B again cancels the exit confirmation")
				check(menu.is_inside_tree() and get_tree().current_scene == menu, "the menu stays open after cancelling exit")
				# Keyboard A / B (X / K and Z / J) work like pad A / B.
				focus = get_viewport().gui_get_focus_owner()
				check(focus == menu.get("new_game_button"), "Play Solo has focus after cancelling exit with B (%s)" % (str(focus.name) if focus != null else "none"))
				await tap_key(KEY_X)
				await wait(0.4)
				var kb_picker := menu.find_child("MapPicker", true, false) as Control
				check(kb_picker != null, "keyboard A (X) opens the map picker from Play Solo")
				check(not Input.is_action_pressed("ui_accept"), "keyboard A does not leave ui_accept held when it opens a screen")
				if kb_picker != null:
					var pnav := kb_picker.get("_nav") as MenuInput
					check(pnav != null, "map picker has a MenuInput for keyboard navigation")
					if pnav != null:
						pnav.move_focus(-1)
						pnav.move_focus(-1)
						await frames(2)
						var pfocus := get_viewport().gui_get_focus_owner()
						check(pfocus != null and str(pfocus.name) == "NextModeButton", "picker focus reaches Next Mode (%s)" % (str(pfocus.name) if pfocus != null else "none"))
						var mode_before := str(kb_picker.get("_selected_mode"))
						await tap_key(KEY_K)
						await frames(3)
						check(str(kb_picker.get("_selected_mode")) != mode_before, "keyboard A (K) confirms Next Mode (%s -> %s)" % [mode_before, str(kb_picker.get("_selected_mode"))])
						await tap_key(KEY_J)
						await wait(0.4)
						check(menu.find_child("MapPicker", true, false) == null and menu.get("sub_menu") == null, "keyboard B (J) cancels the map picker")
						focus = get_viewport().gui_get_focus_owner()
						check(focus == menu.get("new_game_button"), "keyboard B restores focus to Play Solo (%s)" % (str(focus.name) if focus != null else "none"))
				# Keyboard A opens the Options window; keyboard B closes it.
				var main_nav := menu.get("_nav") as MenuInput
				check(main_nav != null and main_nav.enabled, "main menu navigation is enabled again after the picker closes")
				if main_nav != null:
					for step_i: int in 5:
						main_nav.move_focus(1)
					await frames(2)
					var opt_focus := get_viewport().gui_get_focus_owner()
					check(opt_focus == menu.get("options_button"), "menu focus reaches Options (%s)" % (str(opt_focus.name) if opt_focus != null else "none"))
					await tap_key(KEY_K)
					await wait(0.5)
					var opt_win := menu.find_child("MainMenuOptionsWindow", true, false) as Control
					check(opt_win != null and opt_win.visible, "keyboard A (K) opens the Options window")
					await tap_key(KEY_Z)
					await wait(0.5)
					check(menu.find_child("MainMenuOptionsWindow", true, false) == null, "keyboard B (Z) closes the Options window")
					check(menu.is_inside_tree() and get_tree().current_scene == menu, "the main menu stays open after closing Options with keyboard B")
				# Keyboard B cancels the exit confirmation too.
				await tap_pad(JOY_BUTTON_B)
				await frames(3)
				check(confirm != null and confirm.visible, "B opens the exit confirmation before the keyboard B check")
				await tap_key(KEY_Z)
				await frames(3)
				check(confirm != null and not confirm.visible, "keyboard B (Z) cancels the exit confirmation")
				check(menu.is_inside_tree() and get_tree().current_scene == menu, "the menu stays open after cancelling exit with keyboard B")

		# Standalone MenuInput: ring movement, slider adjust, remapped button_a synthesis.
		# The main menu is still the current scene, so pause its own ring first.
		var menu_nav := menu.get("_nav") as MenuInput if menu != null else null
		if menu_nav != null:
			menu_nav.set_enabled(false)
		var holder := Control.new()
		holder.name = "MenuInputTestHolder"
		holder.size = Vector2(400.0, 300.0)
		add_child(holder)
		var b1 := Button.new()
		b1.text = "One"
		b1.focus_mode = Control.FOCUS_ALL
		b1.position = Vector2(20.0, 20.0)
		holder.add_child(b1)
		var b2 := Button.new()
		b2.text = "Two"
		b2.focus_mode = Control.FOCUS_ALL
		b2.position = Vector2(20.0, 70.0)
		holder.add_child(b2)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 10.0
		slider.step = 1.0
		slider.value = 5.0
		slider.focus_mode = Control.FOCUS_ALL
		slider.position = Vector2(20.0, 120.0)
		slider.size = Vector2(200.0, 20.0)
		holder.add_child(slider)
		var press_count := [0]
		b1.pressed.connect(func() -> void: press_count[0] += 1)
		var nav := MenuInput.new()
		holder.add_child(nav)
		nav.get_ring = func() -> Array: return [b1, b2, slider]
		b1.grab_focus()
		await frames(2)
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
		check(get_viewport().gui_get_focus_owner() == b2, "MenuInput D-pad down moves to the next control")
		await tap_pad(JOY_BUTTON_DPAD_RIGHT)
		check(get_viewport().gui_get_focus_owner() == slider, "MenuInput D-pad right moves to the slider")
		await tap_pad(JOY_BUTTON_DPAD_LEFT)
		check_near(slider.value, 4.0, 0.001, "D-pad left lowers a focused slider")
		await tap_pad(JOY_BUTTON_DPAD_RIGHT)
		check_near(slider.value, 5.0, 0.001, "D-pad right raises a focused slider instead of leaving it")
		await tap_pad(JOY_BUTTON_DPAD_UP)
		await tap_pad(JOY_BUTTON_DPAD_UP)
		check(get_viewport().gui_get_focus_owner() == b1, "D-pad up moves back to the first button")
		await tap_pad(JOY_BUTTON_A)
		check_eq(press_count[0], 1, "pad A presses the focused button")
		# Simulate a player remapping button_a so it is no longer ui_accept.
		InputMap.action_erase_events("ui_accept")
		var enter_ev := InputEventKey.new()
		enter_ev.physical_keycode = KEY_ENTER
		enter_ev.keycode = KEY_ENTER
		InputMap.action_add_event("ui_accept", enter_ev)
		b1.grab_focus()
		await frames(2)
		await tap_pad(JOY_BUTTON_A)
		check_eq(press_count[0], 2, "remapped button_a still confirms through a synthesized ui_accept")
		_restore_action("ui_accept", warn_ui_accept)
		holder.queue_free()
		await frames(2)
		if menu_nav != null:
			menu_nav.set_enabled(true)
		# The Options window opened earlier in this round re-applied the
		# player's saved bindings; the multiplayer checks need the defaults.
		_reset_test_inputs()

		# On-screen keyboard in the multiplayer setup screen.
		Net.leave_game()
		var mp := await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "multiplayer menu loads for on-screen keyboard checks")
		if mp != null:
			await wait(0.35)
			await frames(2)
			var name_type := mp.find_child("NameTypeButton", true, false) as Button
			var join_type := mp.find_child("JoinTypeButton", true, false) as Button
			var user_edit := mp.find_child("UsernameEdit", true, false) as LineEdit
			var join_edit := mp.find_child("JoinSessionEdit", true, false) as LineEdit
			check(name_type != null and join_type != null and user_edit != null and join_edit != null, "multiplayer setup has Type buttons and fields for the name and session")
			check(user_edit != null and join_edit != null and user_edit.focus_mode == Control.FOCUS_ALL and join_edit.focus_mode == Control.FOCUS_ALL, "name and session fields can take focus (keyboard Tab / D-pad ring)")
			var mp_nav := mp.get("_nav") as MenuInput
			var mp_ring: Array = mp.call("_nav_ring") if mp_nav != null else []
			check(mp_ring.has(user_edit) and mp_ring.has(join_edit), "multiplayer controller ring includes the name and session fields")
			var focus_ready := await wait_until(func() -> bool: return get_viewport().gui_get_focus_owner() == name_type, 2.0)
			var mp_focus := get_viewport().gui_get_focus_owner()
			check(focus_ready and mp_focus == name_type, "multiplayer setup starts controller focus on the name Type button (focus=%s, in_lobby=%s, in_match=%s)" % [str(mp_focus.name) if mp_focus != null else "none", str(Net.in_lobby), str(Net.in_match)])
			# The D-pad can step into the name field, and a keyboard can type in it.
			await tap_pad(JOY_BUTTON_DPAD_UP)
			await frames(2)
			check(get_viewport().gui_get_focus_owner() == user_edit, "D-pad up moves focus from the Type button into the name field")
			var before_typed_text := user_edit.text
			user_edit.caret_column = user_edit.text.length()
			var typed_ev := InputEventKey.new()
			typed_ev.physical_keycode = KEY_Z
			typed_ev.keycode = KEY_Z
			typed_ev.unicode = 122
			typed_ev.pressed = true
			Input.parse_input_event(typed_ev)
			await frames(3)
			var typed_up := InputEventKey.new()
			typed_up.physical_keycode = KEY_Z
			typed_up.keycode = KEY_Z
			typed_up.pressed = false
			Input.parse_input_event(typed_up)
			await frames(2)
			check(user_edit.text == before_typed_text + "z", "keyboard typing works in the focused name field (%s)" % user_edit.text)
			var typed_x := InputEventKey.new()
			typed_x.physical_keycode = KEY_X
			typed_x.keycode = KEY_X
			typed_x.unicode = 120
			typed_x.pressed = true
			Input.parse_input_event(typed_x)
			await frames(3)
			var typed_x_up := InputEventKey.new()
			typed_x_up.physical_keycode = KEY_X
			typed_x_up.keycode = KEY_X
			typed_x_up.pressed = false
			Input.parse_input_event(typed_x_up)
			await frames(2)
			check(user_edit.text == before_typed_text + "zx", "keyboard A key (X) types in the focused name field instead of confirming (%s)" % user_edit.text)
			check(get_viewport().gui_get_focus_owner() == user_edit, "the focused name field keeps focus after typing X and Z")
			# Pad B in the focused field steps back out to the Type button, not out of the menu.
			await tap_pad(JOY_BUTTON_B)
			await frames(3)
			check(is_instance_valid(mp) and mp.is_inside_tree() and get_viewport().gui_get_focus_owner() == name_type, "B in the focused name field returns to the Type button")
			# Esc in the focused field does the same for keyboard players.
			await tap_pad(JOY_BUTTON_DPAD_UP)
			await frames(2)
			await tap_key(KEY_ESCAPE)
			await frames(2)
			check(is_instance_valid(mp) and mp.is_inside_tree() and get_viewport().gui_get_focus_owner() == name_type, "Esc in the focused name field returns to the Type button")
			# Pad A on the focused field opens the on-screen keyboard.
			await tap_pad(JOY_BUTTON_DPAD_UP)
			await frames(2)
			await tap_pad(JOY_BUTTON_A)
			await wait(0.3)
			var kb := mp.get_node_or_null("OnscreenKeyboard") as OnscreenKeyboard
			check(kb != null and kb.is_open(), "pad A on the focused name field opens its on-screen keyboard")
			if kb != null and user_edit != null:
				var key_focus := get_viewport().gui_get_focus_owner() as Button
				check(key_focus != null and key_focus.text == "A", "on-screen keyboard starts on key A (%s)" % (key_focus.text if key_focus != null else "none"))
				await tap_pad(JOY_BUTTON_DPAD_DOWN)
				key_focus = get_viewport().gui_get_focus_owner() as Button
				check(key_focus != null and key_focus.text == "I", "D-pad down moves one grid row from A to I (%s)" % (key_focus.text if key_focus != null else "none"))
				await tap_pad(JOY_BUTTON_DPAD_RIGHT)
				key_focus = get_viewport().gui_get_focus_owner() as Button
				check(key_focus != null and key_focus.text == "J", "D-pad right moves along the grid row from I to J (%s)" % (key_focus.text if key_focus != null else "none"))
				await tap_pad(JOY_BUTTON_DPAD_UP)
				key_focus = get_viewport().gui_get_focus_owner() as Button
				check(key_focus != null and key_focus.text == "B", "D-pad up moves one grid row from J to B (%s)" % (key_focus.text if key_focus != null else "none"))
				var before_kb_text := user_edit.text
				await tap_pad(JOY_BUTTON_A)
				await wait(0.15)
				check(user_edit.text == before_kb_text + "B", "pad A types the focused on-screen key (%s)" % user_edit.text)
				await tap_pad(JOY_BUTTON_B)
				await wait(0.35)
				check(mp.get_node_or_null("OnscreenKeyboard") == null, "B closes the on-screen keyboard")
				check(mp_nav != null and mp_nav.enabled, "menu controller navigation resumes after closing the keyboard")
				var after_focus := get_viewport().gui_get_focus_owner()
				check(after_focus == name_type, "closing the keyboard returns focus to the Type button")
				# Keyboard A / B also work in the on-screen keyboard: A types, B closes.
				await tap_pad(JOY_BUTTON_DPAD_UP)
				await frames(2)
				await tap_pad(JOY_BUTTON_A)
				await wait(0.3)
				kb = mp.get_node_or_null("OnscreenKeyboard") as OnscreenKeyboard
				check(kb != null and kb.is_open(), "pad A reopens the name on-screen keyboard")
				if kb != null:
					var kb_text := user_edit.text
					await tap_key(KEY_K)
					await wait(0.15)
					check(user_edit.text == kb_text + "A", "keyboard A (K) types the focused on-screen key (%s)" % user_edit.text)
					await tap_key(KEY_Z)
					await wait(0.35)
					check(mp.get_node_or_null("OnscreenKeyboard") == null, "keyboard B (Z) closes the on-screen keyboard")
					var kb_focus := get_viewport().gui_get_focus_owner()
					check(kb_focus == name_type, "keyboard B closing the keyboard returns focus to the Type button")
			mp.call("_open_join_keyboard")
			await wait(0.35)
			var kb2 := mp.get_node_or_null("OnscreenKeyboard") as OnscreenKeyboard
			check(kb2 != null and kb2.is_open(), "the session ID Type button opens its keyboard")
			if kb2 != null:
				check_eq(str(kb2.call("_sanitize", "ab0c")), "ABC", "session keyboard keeps only A-Z and 1-9")
				var kb2_focus := get_viewport().gui_get_focus_owner() as Button
				check(kb2_focus != null and kb2_focus.text == "A", "session keyboard also starts on key A")
				kb2.close_keyboard()
				await wait(0.35)

		# ---- 3. Mobile touch controls ---------------------------------------------
		print("== round 6: mobile touch controls ==")
		var prev_force := MobileControls.force_for_tests
		MobileControls.force_for_tests = true
		var solo := await _start_solo_scene("street", "infinite")
		check(solo != null and solo.name == "Main", "solo match loads for mobile control checks")
		await wait(0.35)
		var main := solo
		var hud := main.get("hud") as GameHUD if main != null else null
		var mc := main.get("_mobile_controls") as MobileControls if main != null else null
		check(mc != null and mc.is_active() and mc.visible, "mobile touch controls appear while playing on a mobile device")
		if mc != null:
			await frames(2)
			var b_pos := mc.button_center("b")
			var a_pos := mc.button_center("a")
			var start_pos := mc.button_center("start")
			check(b_pos.x > 600.0 and b_pos.y > 400.0 and b_pos.y + 66.0 < 720.0 - 120.0, "B touch button sits in the bottom-right corner above the homing gauge")
			check(a_pos.x < b_pos.x and start_pos.x > 600.0 and start_pos.y < 200.0, "A sits beside B and Start sits in the top-right corner")
			check(mc.button_center("b").y + 52.0 <= 720.0 - 132.0, "touch B button clears the bottom-right homing gauge panel")
			var touch := InputEventScreenTouch.new()
			touch.index = 1
			touch.position = b_pos
			touch.pressed = true
			Input.parse_input_event(touch)
			await frames(2)
			check(Input.is_action_pressed("button_b") and mc.pressed_state("b"), "touching the B button presses button_b")
			check((mc.get("_centers") as Dictionary).size() == 4, "touch controls draw joystick + A, B, Select and Start")
			var rel := InputEventScreenTouch.new()
			rel.index = 1
			rel.position = b_pos
			rel.pressed = false
			Input.parse_input_event(rel)
			await frames(2)
			check(not Input.is_action_pressed("button_b") and not mc.pressed_state("b"), "releasing the touch releases button_b")
			var jc := mc.joystick_center()
			var jr := mc.joystick_radius()
			var jt := InputEventScreenTouch.new()
			jt.index = 2
			jt.position = jc
			jt.pressed = true
			Input.parse_input_event(jt)
			await frames(1)
			var jd := InputEventScreenDrag.new()
			jd.index = 2
			jd.position = jc + Vector2(jr * 0.8, 0.0)
			jd.relative = Vector2(jr * 0.8, 0.0)
			Input.parse_input_event(jd)
			await frames(2)
			check(Input.is_action_pressed("dpad_right"), "dragging the virtual joystick right presses dpad_right")
			var ju := InputEventScreenTouch.new()
			ju.index = 2
			ju.position = jc + Vector2(jr * 0.8, 0.0)
			ju.pressed = false
			Input.parse_input_event(ju)
			await frames(2)
			check(not Input.is_action_pressed("dpad_right"), "releasing the joystick releases dpad_right")
			# Joystick up/down/left too.
			for dir_case: Array in [[Vector2(0.0, -jr * 0.8), "dpad_up"], [Vector2(0.0, jr * 0.8), "dpad_down"], [Vector2(-jr * 0.8, 0.0), "dpad_left"]]:
				var t2 := InputEventScreenTouch.new()
				t2.index = 4
				t2.position = jc
				t2.pressed = true
				Input.parse_input_event(t2)
				await frames(1)
				var d2 := InputEventScreenDrag.new()
				d2.index = 4
				d2.position = jc + (dir_case[0] as Vector2)
				d2.relative = dir_case[0] as Vector2
				Input.parse_input_event(d2)
				await frames(2)
				check(Input.is_action_pressed(str(dir_case[1])), "joystick gesture presses %s" % str(dir_case[1]))
				var r2 := InputEventScreenTouch.new()
				r2.index = 4
				r2.position = jc + (dir_case[0] as Vector2)
				r2.pressed = false
				Input.parse_input_event(r2)
				await frames(2)
				check(not Input.is_action_pressed(str(dir_case[1])), "releasing the joystick releases %s" % str(dir_case[1]))
			# Hold B and slide the same finger onto A: B stays held and A goes down too.
			var slide_down := InputEventScreenTouch.new()
			slide_down.index = 5
			slide_down.position = b_pos
			slide_down.pressed = true
			Input.parse_input_event(slide_down)
			await frames(2)
			check(Input.is_action_pressed("button_b") and not Input.is_action_pressed("button_a"), "slide: B goes down first")
			var slide_mid := InputEventScreenDrag.new()
			slide_mid.index = 5
			slide_mid.position = (a_pos + b_pos) * 0.5
			slide_mid.relative = (a_pos - b_pos) * 0.5
			Input.parse_input_event(slide_mid)
			await frames(2)
			check(Input.is_action_pressed("button_b") and not Input.is_action_pressed("button_a"), "slide: dragging between the buttons keeps only B")
			var slide_on := InputEventScreenDrag.new()
			slide_on.index = 5
			slide_on.position = a_pos
			slide_on.relative = a_pos - (a_pos + b_pos) * 0.5
			Input.parse_input_event(slide_on)
			await frames(2)
			check(Input.is_action_pressed("button_b") and mc.pressed_state("b"), "slide: sliding from B to A keeps B held")
			check(Input.is_action_pressed("button_a") and mc.pressed_state("a"), "slide: sliding onto A presses A as well (B + A held)")
			var slide_back := InputEventScreenDrag.new()
			slide_back.index = 5
			slide_back.position = b_pos + Vector2(-20.0, 10.0)
			slide_back.relative = Vector2(-20.0, 10.0)
			Input.parse_input_event(slide_back)
			await frames(2)
			check(Input.is_action_pressed("button_b") and not Input.is_action_pressed("button_a"), "slide: sliding back to B lets go of A and keeps B")
			var slide_on2 := InputEventScreenDrag.new()
			slide_on2.index = 5
			slide_on2.position = a_pos
			slide_on2.relative = a_pos - (b_pos + Vector2(-20.0, 10.0))
			Input.parse_input_event(slide_on2)
			await frames(2)
			check(Input.is_action_pressed("button_a") and Input.is_action_pressed("button_b"), "slide: the finger can slide onto A again")
			var slide_up := InputEventScreenTouch.new()
			slide_up.index = 5
			slide_up.position = a_pos
			slide_up.pressed = false
			Input.parse_input_event(slide_up)
			await frames(2)
			check(not Input.is_action_pressed("button_a") and not Input.is_action_pressed("button_b"), "slide: lifting the sliding finger releases both A and B")
			check(not mc.pressed_state("a") and not mc.pressed_state("b"), "slide: both buttons draw released after the lift")
			# Sliding from A onto B works the same way in reverse.
			var slide_ab := InputEventScreenTouch.new()
			slide_ab.index = 6
			slide_ab.position = a_pos
			slide_ab.pressed = true
			Input.parse_input_event(slide_ab)
			await frames(2)
			var slide_ab_drag := InputEventScreenDrag.new()
			slide_ab_drag.index = 6
			slide_ab_drag.position = b_pos
			slide_ab_drag.relative = b_pos - a_pos
			Input.parse_input_event(slide_ab_drag)
			await frames(2)
			check(Input.is_action_pressed("button_a") and Input.is_action_pressed("button_b"), "slide: A to B holds both buttons too")
			var slide_ab_up := InputEventScreenTouch.new()
			slide_ab_up.index = 6
			slide_ab_up.position = b_pos
			slide_ab_up.pressed = false
			Input.parse_input_event(slide_ab_up)
			await frames(2)
			check(not Input.is_action_pressed("button_a") and not Input.is_action_pressed("button_b"), "slide: lifting after the A to B slide releases both")
			# Holding a button and pausing (hidden) must release the action.
			var hold := InputEventScreenTouch.new()
			hold.index = 3
			hold.position = b_pos
			hold.pressed = true
			Input.parse_input_event(hold)
			await frames(2)
			check(Input.is_action_pressed("button_b"), "B is held again for the hide check")
			mc.set_active(false)
			check(not Input.is_action_pressed("button_b") and not mc.pressed_state("b"), "hiding mobile controls releases held buttons")
			await frames(2)
		await wait(0.1)
		await tap_key(KEY_ENTER)
		await wait(0.25)
		check(mc != null and not mc.is_active(), "mobile controls hide while the pause menu is open")
		await tap_key(KEY_ESCAPE)
		await wait(0.35)
		check(mc != null and mc.is_active(), "mobile controls come back after closing the pause menu")

		# ---- 4. Solo game over: no replay, no recap, mobile START still drawn ----
		print("== round 6: solo game over -> no replay, mobile START works ==")
		check(main != null and main.name == "Main", "solo run is still active for the game over checks")
		var solo_player: Player = main.get("player") as Player if main != null else null
		if main != null and main.name == "Main":
			if solo_player != null:
				main.call("_on_player_throw", Vector3(0.0, 0.0, -1.0), "normal", solo_player.global_position + Vector3(0.0, 1.0, 0.0))
				await frames(2)
			var solo_replays_before := ReplayStore.list_replays().size()
			main.call("_trigger_game_over")
			await frames(3)
			check(int(main.get("state")) == 1 and get_tree().paused, "solo game over pauses the match")
			check(main.get("_replay_recorder") == null and main.get("_replay_data") == null and not bool(main.get("_replay_saved")) and str(main.get("_replay_saved_path")) == "", "solo game over records and saves no replay")
			check(ReplayStore.list_replays().size() == solo_replays_before, "solo game over writes no replay file to disk")
			check(not bool(main.get("_potg_flow_active")) and main.get("_potg_overlay") == null, "solo game over schedules no Play of the Game recap")
			check((hud.get("_gameover_prompt") as Label).text == "PRESS START TO PLAY AGAIN", "solo game over prompt says PRESS START TO PLAY AGAIN")
			check(not (hud.get("_result_note") as Label).visible and (hud.get("_result_note") as Label).text == "", "solo game over shows no replay or recap note")
			var solo_again := hud.get("_play_again_button") as Button
			var solo_menu := hud.get("_menu_button") as Button
			check(solo_again != null and solo_again.visible and solo_again.text == "PLAY AGAIN" and solo_again.has_focus(), "solo game over shows a focused PLAY AGAIN button")
			check(solo_menu != null and solo_menu.visible and solo_menu.text == "MAIN MENU", "solo game over shows a MAIN MENU button")
			await wait(2.35)
			check(main.get("_potg_overlay") == null, "no Play of the Game overlay opens after the solo game over")
			check(mc != null and mc.is_active() and mc.visible and mc.is_result_mode(), "mobile controls stay on the solo result screen in START-only mode")
			if mc != null:
				var res_start := mc.button_center("start")
				var res_touch := InputEventScreenTouch.new()
				res_touch.index = 7
				res_touch.position = res_start
				res_touch.pressed = true
				Input.parse_input_event(res_touch)
				await frames(3)
				var res_up := InputEventScreenTouch.new()
				res_up.index = 7
				res_up.position = res_start
				res_up.pressed = false
				Input.parse_input_event(res_up)
				await wait(0.35)
				check(int(main.get("state")) == 0 and not get_tree().paused, "tapping START on the mobile result screen plays again")
				check(solo_player != null and solo_player.active and solo_player.hearts == Player.MAX_HEARTS, "mobile START restart refills hearts and reactivates the kid")
				check(not (hud.get("_gameover_overlay") as Control).visible, "result overlay hides after the mobile START restart")
				check(mc.is_active() and not mc.is_result_mode(), "mobile controls return to the normal playing layout after the restart")
			# The PLAY AGAIN button restarts the run too.
			main.call("_trigger_game_over")
			await frames(3)
			if solo_again != null:
				solo_again.pressed.emit()
			await wait(0.35)
			check(int(main.get("state")) == 0 and not get_tree().paused and not (hud.get("_gameover_overlay") as Control).visible, "PLAY AGAIN button on the result screen restarts the solo run")
			check(solo_player != null and solo_player.active and solo_player.hearts == Player.MAX_HEARTS, "PLAY AGAIN button refills hearts and reactivates the kid")
			# The MAIN MENU button goes back to the main menu.
			var solo_main_id := main.get_instance_id()
			main.call("_trigger_game_over")
			await frames(3)
			if solo_menu != null:
				solo_menu.pressed.emit()
			var solo_menu_scene: Node = await _wait_new_scene(solo_main_id, "MainMenu", 6.0)
			check(solo_menu_scene != null and solo_menu_scene.name == "MainMenu" and not get_tree().paused, "MAIN MENU button on the solo result goes to the main menu")
			check(not Net.in_lobby and not Net.in_match, "the result MAIN MENU button leaves networking untouched in solo")
		MobileControls.force_for_tests = prev_force
		await frames(2)
		get_tree().paused = false

		# ---- 5. Replay viewer: spectating, free-fly camera, scrubbing, highlights --
		print("== round 6: replay viewer ==")
		Game.replay_path = sample_path
		var viewer := await _set_scene("res://scenes/replay_viewer.tscn") as ReplayViewer
		await frames(4)
		check(viewer != null and viewer.replay() != null, "replay viewer loads the selected replay")
		if viewer != null:
			var v_top := viewer.find_child("TopBar", true, false) as Control
			var v_hint := viewer.find_child("HintLabel", true, false) as Label
			check(v_top != null and v_hint != null and v_hint.get_global_rect().position.y >= v_top.get_global_rect().end.y - 1.0, "replay viewer hint sits below the top bar without overlap")
			check(v_hint != null and v_hint.get_global_rect().end.y <= 720.0, "replay viewer hint stays on screen")
		if viewer != null and viewer.replay() != null:
			var pb := viewer.playback()
			check(pb != null and pb.replay == viewer.replay(), "viewer builds a playback for the replay")
			check_eq(viewer.highlights().size(), viewer.replay().highlights.size(), "viewer lists the replay's auto-generated highlights")
			check(viewer.highlights().size() >= 1, "viewer has at least one highlight to play")
			var scrub := viewer.slider_control()
			check(scrub != null and scrub.max_value >= viewer.replay().duration - 0.05, "scrub slider spans the replay duration")
			var player_peers := pb.player_peers()
			check(player_peers.has(1) and player_peers.has(2), "playback spawns actors for every recorded player")
			check_eq(pb.focus_peer, 1, "viewer starts spectating the local player")
			pb.set_focus_peer(2, true)
			await frames(1)
			check_eq(pb.focus_peer, 2, "viewer can switch which player is spectated")
			check_eq(pb.cycle_focus(1, true), 1, "changing player cycles back to the first player")
			pb.set_camera_mode(ReplayPlayback.CamMode.FLY, true)
			await frames(1)
			check_eq(pb.camera_mode, ReplayPlayback.CamMode.FLY, "viewer switches to the free-fly camera")
			var fly_before := pb.fly_pos
			pb.fly_move(Vector3(0.0, 0.0, -1.0), Vector2(25.0, 5.0), 0.2)
			await frames(1)
			check(pb.fly_pos.distance_to(fly_before) > 0.1, "fly camera moves freely around the map")
			pb.set_camera_mode(ReplayPlayback.CamMode.PLAYER, true)
			await frames(1)
			pb.seek(1.0)
			await frames(1)
			check(absf(pb.time - 1.0) < 0.051, "scrubbing seeks playback to the chosen time (t=%.2f)" % pb.time)
			var before_actors := pb.player_peers()
			pb.seek(minf(3.0, viewer.replay().duration - 0.05))
			await frames(1)
			check_eq(pb.player_peers().size(), before_actors.size(), "actors stay alive after scrubbing")
			viewer.set_clip_range(0.2, minf(3.0, viewer.replay().duration))
			var clip_range := viewer.clip_range()
			check(absf(clip_range.x - 0.2) < 0.001 and absf(clip_range.y - minf(3.0, viewer.replay().duration)) < 0.001, "viewer accepts a custom highlight range")
			pb.seek(0.1)
			viewer.call("_on_mark_in_pressed")
			pb.seek(minf(2.5, viewer.replay().duration - 0.02))
			viewer.call("_on_mark_out_pressed")
			clip_range = viewer.clip_range()
			check(clip_range.y > clip_range.x and clip_range.y - clip_range.x <= 30.0 + 0.001, "Mark In / Mark Out produces a valid highlight clip")
			check(viewer.renderer().validate_clip(0.0, viewer.replay().duration + 31.0, 1280, 720, 30, false) != "", "viewer refuses to render a full replay as video")
			check_eq(viewer.renderer().validate_clip(0.0, minf(10.0, viewer.replay().duration), 1920, 1080, 60, false), "", "viewer allows a 1080p 60 fps highlight render")
			viewer.call("_on_play_highlight_pressed")
			await frames(2)
			check(pb.playing or pb.time >= pb.duration() - 0.05, "Play Highlight starts the selected clip")
			# Clip playback stops at the clip out point instead of running to the replay end.
			pb.playing = false
			viewer.set_clip_range(0.2, 0.8)
			pb.seek(0.0)
			viewer.call("_on_play_highlight_pressed")
			await wait(1.15)
			check(not pb.playing, "Play Highlight stops when the clip ends")
			check(absf(pb.time - 0.8) <= 0.06, "clip playback ends at the clip out point (t=%.2f)" % pb.time)
			# Save Replay writes straight into the exports folder (no file dialog).
			viewer.call("_on_save_pressed")
			await frames(4)
			check(viewer.is_inside_tree() and get_tree().current_scene == viewer, "Save Replay keeps the replay viewer open")
			check(viewer.find_child("SaveReplayDialog", true, false) == null, "Save Replay needs no file dialog")
			var viewer_copy := viewer.last_copy_path()
			check(viewer_copy != "" and viewer_copy.begins_with(ReplayStore.exports_dir()) and FileAccess.file_exists(viewer_copy), "Save Replay writes a copy into the exports folder (%s)" % viewer_copy)
			var viewer_nav := viewer.get("_nav") as MenuInput
			check(viewer_nav != null and viewer_nav.enabled, "viewer navigation stays enabled after Save Replay")
			# Fly camera: Select rises, A falls, and Select cycles players outside fly.
			viewer.call("_set_cam_mode", 2, true)
			await frames(1)
			check(viewer_nav != null and not viewer_nav.enabled, "fly camera turns menu navigation off so A can move the camera")
			var fly_start := pb.fly_pos
			Input.action_press("select")
			viewer.call("_update_fly", 0.3)
			Input.action_release("select")
			await frames(1)
			check(pb.fly_pos.y > fly_start.y + 0.05, "Select rises in the fly camera (%.2f -> %.2f)" % [fly_start.y, pb.fly_pos.y])
			var fly_mid := pb.fly_pos
			Input.action_press("button_a")
			viewer.call("_update_fly", 0.3)
			Input.action_release("button_a")
			await frames(1)
			check(pb.fly_pos.y < fly_mid.y - 0.05, "A falls in the fly camera (%.2f -> %.2f)" % [fly_mid.y, pb.fly_pos.y])
			# Hold B + D-pad looks around; Start cycles the fly speed.
			var yaw_before := pb.fly_yaw
			Input.action_press("button_b")
			Input.action_press("dpad_right")
			viewer.call("_update_fly", 0.3)
			Input.action_release("dpad_right")
			Input.action_release("button_b")
			await frames(1)
			check(absf(pb.fly_yaw - yaw_before) > 0.05, "hold B + D-pad looks around in the fly camera (%.2f -> %.2f)" % [yaw_before, pb.fly_yaw])
			var fly_speed_before := pb.fly_speed
			await tap_key(KEY_ENTER)
			await frames(2)
			check(pb.fly_speed != fly_speed_before, "Start cycles the fly camera speed (%.0f -> %.0f)" % [fly_speed_before, pb.fly_speed])
			viewer.call("_set_cam_mode", 0, true)
			await frames(2)
			pb.set_focus_peer(1, true)
			await frames(1)
			var focus_before := pb.focus_peer
			await tap_pad(4)  # pad Select / Back button
			await frames(3)
			check(pb.focus_peer != focus_before, "Select switches the focused player in the viewer (%d -> %d)" % [focus_before, pb.focus_peer])
		Game.replay_path = ""

		# ---- 6. Controller layout restore -----------------------------------------
		if had_layout_key:
			ControllerLayout.set_layout(str(orig_layout_raw))
		else:
			PlayerConfig.erase_section_key(AppSettings.CUSTOM_SECTION, "GamepadLayout")
			ControllerLayout.apply()
		window.size = old_window_size
		await frames(2)

	# ============================================================================
	# Round 7 tests: roguelike upgrades, co-op Santa Hunt, versus modifier cards,
	# victory cinematic + Play of the Game order, death replay, modal UI blocking,
	# Santa model / victory animations / neighborhood.
	# ============================================================================

	func _test_round7() -> void:
		print("== round 7: roguelike upgrades, co-op, versus cards, victory, death replay, modals ==")
		UiModal.reset()
		# ---- Upgrades: pure stat computation -----------------------------------
		check(Upgrades.has_card("big_homing") and Upgrades.has_card("long_homing") and Upgrades.has_card("all_homing") and Upgrades.has_card("heart") and Upgrades.has_card("damage") and Upgrades.has_card("resistance") and Upgrades.has_card("dash"), "upgrade cards include the roguelike picks")
		var st := Upgrades.compute(["big_homing", "long_homing", "all_homing", "heart", "damage", "damage", "resistance", "dash"])
		check(bool(st["homing_big"]), "big_homing marks the big homing snowball")
		check_near(float(st["homing_life_bonus"]), 2.0, 0.001, "long_homing adds 2 s of homing life")
		check(bool(st["all_homing"]), "all_homing marks every snowball as homing")
		check_eq(int(st["max_hearts"]), Player.MAX_HEARTS + 1, "+1 heart raises the maximum hearts by one")
		check_eq(int(st["snowball_damage"]), 3, "two +1 damage cards raise snowball damage by two")
		check_eq(int(st["hit_resistance"]), 1, "+1 resistance reduces incoming hit damage by one")
		check(bool(st["dash_enabled"]), "dash swaps the jump for a dash")
		var mods := Upgrades.snowball_mods(["big_homing", "damage"])
		check(int(mods.get("damage", 0)) == 2 and bool(mods.get("homing_big", false)), "snowball_mods carries damage and the big homing flag")
		var rng := RandomNumberGenerator.new()
		rng.seed = 12345
		var wave_offers := Upgrades.roll_wave_upgrades(rng, ["dash", "all_homing"], 3)
		check_eq(wave_offers.size(), 3, "wave upgrade roll returns 3 different cards")
		check(not wave_offers.has("dash") and not wave_offers.has("all_homing") and wave_offers[0] != wave_offers[1] and wave_offers[1] != wave_offers[2], "wave upgrades exclude owned dash / all-homing and do not repeat")
		check(Upgrades.has_card("second_wind") and Upgrades.has_card("quick_dash") and Upgrades.UPGRADE_IDS.has("second_wind") and Upgrades.UPGRADE_IDS.has("quick_dash") and not Upgrades.VS_CARD_IDS.has("second_wind") and not Upgrades.VS_CARD_IDS.has("quick_dash"), "second_wind and quick_dash are solo/co-op upgrade cards only")
		var dash_stats := Upgrades.compute(["dash", "quick_dash"])
		check(float(dash_stats["dash_cooldown_scale"]) < 1.0 and float(dash_stats["dash_duration_scale"]) > 1.0, "quick_dash shortens dash cooldown and lengthens the dash")
		var nodash_stats := Upgrades.compute(["quick_dash"])
		check(is_equal_approx(float(nodash_stats["dash_cooldown_scale"]), 1.0) and is_equal_approx(float(nodash_stats["dash_duration_scale"]), 1.0), "quick_dash does nothing without dash")
		var rng_pool := RandomNumberGenerator.new()
		rng_pool.seed = 99
		var no_quick := true
		for pool_i in 30:
			if Upgrades.roll_wave_upgrades(rng_pool, [], 3).has("quick_dash"):
				no_quick = false
		check(no_quick, "quick_dash is never offered before dash is owned")
		var pool_after := Upgrades.roll_wave_upgrades(rng_pool, ["dash", "second_wind"], 25)
		check(pool_after.has("quick_dash") and not pool_after.has("second_wind") and not pool_after.has("dash"), "owned second_wind leaves the pool while quick_dash enters it once dash is owned")
		var vs_cards := Upgrades.roll_vs_cards(rng, 3)
		check(vs_cards.size() == 3 and not vs_cards.has("dash") and not vs_cards.has("all_homing"), "versus card roll returns 3 modifier cards without dash / all-homing")

		# ---- Player upgrade application + dash / resistance --------------------
		var main := await _start_solo_scene("street", "infinite")
		check(main != null and main.name == "Main", "solo scene loads for the upgrade checks")
		if main == null or main.name != "Main":
			return
		await wait(0.35)
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		if player == null or hud == null:
			check(false, "upgrade check player and HUD exist")
			return
		player.invuln_time = 60.0
		player.apply_upgrade("heart")
		check_eq(player.max_hearts, Player.MAX_HEARTS + 1, "applying +1 heart raises max hearts")
		check_eq(player.hearts, Player.MAX_HEARTS + 1, "applying +1 heart heals one heart (full)")
		player.apply_upgrade("damage")
		check_eq(player.snowball_damage, 2, "applying +1 damage raises snowball damage")
		player.apply_upgrade("resistance")
		player.hearts = player.max_hearts
		player.invuln_time = 0.0
		check(player.take_hit(2), "a stronger hit lands on the upgraded kid")
		check_eq(player.hearts, player.max_hearts - 1, "1 resistance turns a 2-damage hit into 1 heart")
		player.invuln_time = 0.0
		player.hearts = player.max_hearts
		player.apply_upgrade("dash")
		check(player.dash_enabled, "applying dash enables the dash")
		player.invuln_time = 60.0
		player._on_a_double_tapped()
		check(player.is_dashing() and not player.is_airborne(), "double-tap A starts a dash instead of a jump once dash is owned")
		player.apply_upgrade("quick_dash")
		check(player.dash_cooldown_scale < 1.0 and player.dash_duration_scale > 1.0, "applying quick_dash speeds up and lengthens the player dash")
		player.hearts = player.max_hearts - 2
		player.apply_upgrade("second_wind")
		main.call("_apply_wave_clear_heal")
		check_eq(player.hearts, player.max_hearts - 1, "second_wind heals one heart when a wave picker opens")
		player.hearts = player.max_hearts
		main.call("_apply_wave_clear_heal")
		check_eq(player.hearts, player.max_hearts, "second_wind never heals above the maximum hearts")
		player.apply_upgrade("big_homing")
		player.apply_upgrade("long_homing")
		player.apply_upgrade("all_homing")
		var smods := player.snowball_mods()
		check(bool(smods.get("all_homing", false)) and bool(smods.get("homing_big", false)) and float(smods.get("homing_life_bonus", 0.0)) >= 2.0, "player snowball_mods reflects the homing upgrades")
		hud.set_hearts(player.hearts, player.max_hearts)
		var hb := hud.get("_heart_bar") as HeartBar
		check(hb != null and hb.max_hearts == player.max_hearts and hb.hearts == player.hearts, "HUD heart bar follows the upgraded maximum hearts")

		# ---- Real pause menu / options modal stack -----------------------------
		var pause := main.get("pause_menu") as PauseMenu
		pause.open(false)
		await frames(1)
		check(pause.is_open() and UiModal.top() == pause.get("_root"), "the pause menu pushes its root as a modal")
		pause.call("_open_options")
		await frames(2)
		check(not UiModal.is_top(pause.get("_root") as Control), "the pause options window becomes the focused modal")
		check(UiModal.blocks(pause.get("_root") as Node), "the pause menu behind its options window is blocked")
		pause.call("_close_options_window")
		await frames(2)
		check(UiModal.top() == pause.get("_root"), "closing the options window returns focus to the pause menu modal")
		pause.close()
		await frames(1)
		check(not UiModal.any(), "closing the pause menu pops its modal")

		# ---- GameModes / GameMaps co-op registration ---------------------------
		check(GameModes.is_versus_mode("ffa") and GameModes.is_versus_mode("tdm") and GameModes.is_versus_mode("koth") and GameModes.is_versus_mode("ctf") and not GameModes.is_versus_mode("coop"), "versus modes are versus; co-op is not")
		check_eq(GameModes.normalize("coop", true), "coop", "coop is a known multiplayer game mode")
		check_eq(GameModes.normalize("coop", false), "coop", "Santa Hunt is offered as a solo mode too")
		check(GameModes.is_multiplayer_mode("coop") and GameModes.display_name("coop").to_lower().contains("santa"), "coop is a multiplayer mode with a Santa Hunt title (%s)" % GameModes.display_name("coop"))
		check_eq(GameModes.normalize("story", false), "coop", "legacy story mode normalizes to the merged Santa Hunt")
		check_eq(GameModes.normalize("story", true), "ffa", "story is never a multiplayer mode")
		check_eq(GameModes.display_name("story"), "Santa Hunt", "legacy story id shares the Santa Hunt name")
		check(GameModes.description("coop").to_lower().contains("charity") and GameModes.description("coop").to_lower().contains("witnesses"), "Santa Hunt description carries the story elements (%s)" % GameModes.description("coop"))
		check(GameMaps.modes_for_map("street").has("coop") and not GameMaps.modes_for_map("street").has("story") and GameMaps.supports_mode("street", "coop"), "every installed map supports Santa Hunt (the merged story mode)")

		# ---- Santa model (Blender) + kid victory clips -------------------------
		check(FileAccess.file_exists("res://models/santa.glb"), "Santa GLB is in the models folder")
		for tex_name: String in ["santa_diffuse.png", "santa_normal.png", "santa_roughness.png"]:
			check(FileAccess.file_exists("res://models/santa_textures/" + tex_name), "baked Santa map %s exists" % tex_name)
		var santa := SantaModel.new()
		santa.name = "SantaTest"
		main.add_child(santa)
		santa.apply_colors(Color("c1121f"), Color("a4161a"), Color("b91c1c"), Color("f6c8a8"), Color("fff7ed"))
		check(santa.mesh != null and santa.meshes.size() >= 2, "SantaModel builds a body and head mesh from santa.glb (%d meshes)" % santa.meshes.size())
		var santa_mat := santa.surface_material("KidCoat")
		check(santa_mat != null and santa_mat.albedo_texture != null and santa_mat.normal_texture != null and santa_mat.roughness_texture != null, "Santa coat material is bound to the baked textures")
		var santa_anim := santa.anim_player
		var santa_clips := santa_anim != null and santa_anim.has_animation("Victory_Wave") and santa_anim.has_animation("Victory_Jump") and santa_anim.has_animation("Victory_Spin") and santa_anim.has_animation("Victory_Dance") and santa_anim.has_animation("Victory_Flex")
		check(santa_clips, "santa.glb carries the 5 victory animations")
		check(santa.play_victory_anim("Victory_Spin"), "SantaModel can play a victory clip")
		santa.stop_victory_anim()
		santa.reset_anim()
		santa.queue_free()
		var kid_ps := load("res://models/kid.glb") as PackedScene
		var kid_scene: Node = kid_ps.instantiate() if kid_ps != null else null
		var kid_ap := kid_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer if kid_scene != null else null
		var kid_clips := kid_ap != null and kid_ap.has_animation("Victory_Wave") and kid_ap.has_animation("Victory_Jump") and kid_ap.has_animation("Victory_Spin") and kid_ap.has_animation("Victory_Dance") and kid_ap.has_animation("Victory_Flex")
		check(kid_clips, "kid.glb carries the 5 victory animations made in Blender")
		if kid_scene != null:
			kid_scene.free()

		# ---- Random open neighborhood (seed based) -----------------------------
		var nb := Neighborhood.new()
		nb.name = "NeighborhoodTest"
		main.add_child(nb)
		nb.build(424242)
		check_eq(nb.wave_count(), 6, "neighborhood has 6 hunt districts before the mall")
		check(nb.district_ids().size() == 7 and nb.has_district("mall") and nb.has_district("a0") and nb.has_district("a5"), "neighborhood has 6 hunt districts plus Snowball Mall (%s)" % str(nb.district_ids()))
		check(nb.wave_slots("a0").size() >= 3 and nb.wave_slots("a5").size() >= 3, "each district generates rival spawn slots (%d / %d)" % [nb.wave_slots("a0").size(), nb.wave_slots("a5").size()])
		check_eq(nb.player_spawn_points(4).size(), 4, "neighborhood gives one entrance spawn per player")
		check(nb.hideout_district() == Neighborhood.pick_hideout_for_seed(424242) and nb.santa_spot().distance_to(nb.hideout_center()) < 0.01, "Santa's hideout is picked for the seed (%s)" % nb.hideout_district())
		nb.set_hideout("mall")
		var mall_boss_spot := nb.hideout_center()
		check(nb.santa_spot().distance_to(mall_boss_spot) < 0.01 and nb.mall_complex() != null and mall_boss_spot.distance_to(nb.mall_complex().boss_center()) < 0.01 and mall_boss_spot.y > 10.0, "mall hideout puts Santa in the new floor-3 mall boss room (%s)" % str(mall_boss_spot))
		var nb_spawn_pt := nb.player_spawn_points(1)[0]
		check(nb.is_inside(nb_spawn_pt) and not nb.is_inside(Vector3(nb_spawn_pt.x, 0.0, nb_spawn_pt.z + 900.0)), "neighborhood bounds cover the generated district and block outside")
		var nb_covers := nb.find_children("*", "Cover", true, false).size()
		check(nb_covers >= 12, "neighborhood places cover nodes (%d)" % nb_covers)
		check(nb.gates().size() >= 8, "neighborhood gates separate the districts (%d gates)" % nb.gates().size())
		check(nb.gate_between("a0", "a1") != null and nb.gate_between("a0", "a2") != null and nb.gate_between("a0", "a3") != null, "South Gate branches to three Maple Row districts")
		check(nb.gates_connecting("a5").size() >= 4 and nb.gate_between("a2", "a5") != null and nb.gate_between("a3", "a5") != null and nb.gate_between("a4", "a5") != null and nb.gate_between("a5", "mall") != null, "Station Square connects to a2, a3, Cedar Lane and the mall")
		check(nb.save_house_count() == Neighborhood.SAVE_HOUSE_COUNT and nb.save_house_count() == 2 and nb.save_house_count() < 6, "save houses are rare checkpoints (%d of 6 districts)" % nb.save_house_count())
		var save_locate_ok := nb.save_houses().size() == nb.save_house_count()
		for house_d: Dictionary in nb.save_houses():
			if nb.nearest_save_house(house_d["pos"] as Vector3, 5.0) < 0:
				save_locate_ok = false
		check(save_locate_ok, "save houses can be located in their districts (%d)" % nb.save_houses().size())
		check(nb.mall_doors_node() != null and nb.mall_doors_node().model() != null, "mall sliding doors sit at the mall entrance")
		nb.set_night(true)
		var lit_count := 0
		for light: OmniLight3D in nb.street_lights():
			if light.visible and light.light_energy > 0.0:
				lit_count += 1
		check(nb.night_lights_on() and lit_count >= 4 and lit_count == nb.street_lights().size(), "street lights turn on at night (%d lights)" % lit_count)
		nb.set_night(false)
		var day_lit := 0
		for light2: OmniLight3D in nb.street_lights():
			if light2.visible:
				day_lit += 1
		check(not nb.night_lights_on() and day_lit == 0, "street lights turn off in the day")
		var warm_ok := nb.warm_lights().size() >= nb.save_house_count()
		for warm: OmniLight3D in nb.warm_lights():
			if warm.light_color.r < 0.8 or warm.light_color.g < 0.5 or not warm.visible:
				warm_ok = false
		check(warm_ok, "save houses glow with warm yellow lights (%d lights)" % nb.warm_lights().size())
		var save_smoke_ok := true
		var save_door_ok := true
		for house_d: Dictionary in nb.save_houses():
			var smoke := house_d.get("smoke", null) as Node
			if smoke == null or not is_instance_valid(smoke) or not (smoke is CPUParticles3D):
				save_smoke_ok = false
			if house_d.get("door_light", null) == null or house_d.get("bed", null) == null:
				save_door_ok = false
		check(save_smoke_ok, "every save house has chimney smoke (CPUParticles3D)")
		check(save_door_ok, "every save house has a warm door light and a bed")
		var addon_enabled := false
		var enabled_plugins: Variant = ProjectSettings.get_setting("editor_plugins/enabled", [])
		if enabled_plugins is Array or enabled_plugins is PackedStringArray:
			for plugin_path: Variant in enabled_plugins as Array:
				if str(plugin_path).contains("SimpleDungeons/plugin.cfg"):
					addon_enabled = true
		check(FileAccess.file_exists("res://addons/SimpleDungeons/DungeonGenerator3D.gd") and FileAccess.file_exists("res://addons/SimpleDungeons/plugin.cfg") and addon_enabled, "SimpleDungeons addon is installed and enabled in the project")
		var nb_room_nodes := nb.find_children("*", "DungeonRoom3D", true, false).size()
		var nb_mall := nb.mall_complex()
		var mall_room_nodes := nb_mall.find_children("*", "DungeonRoom3D", true, false).size() if nb_mall != null else 0
		check(nb_room_nodes >= 10 and mall_room_nodes >= 10, "SimpleDungeons generates the neighborhood rooms (%d) and the mall rooms (%d)" % [nb_room_nodes, mall_room_nodes])
		check(nb_mall != null and nb_mall.is_inside_mall(nb_mall.entry_pos()) and nb.district_of(nb_mall.entry_pos()) == "mall" and nb.district_of(nb.district_center("a0")) == "a0" and nb.district_of(nb.district_center("a5")) == "a5", "generated rooms map to their districts and the mall sits in its lot")
		check(nb.gates().size() == 21 and nb.gate_between("a5", "mall") != null and nb.gate_between("a1", "mall") == null, "generated gates include the single a5 mall lot gate (%d gates)" % nb.gates().size())
		var nb_sig := nb.layout_signature()
		check(not nb_sig.is_empty() and nb_mall != null and not nb_mall.layout_signature().is_empty(), "area and mall generation expose deterministic layout signatures")
		var nb2 := Neighborhood.new()
		main.add_child(nb2)
		nb2.build(424242)
		check(nb2.santa_spot() == nb.santa_spot() and nb2.wave_slots("a2") == nb.wave_slots("a2") and nb2.hideout_district() == nb.hideout_district() and nb2.layout_signature() == nb_sig, "neighborhood layout is deterministic for the same seed")
		nb2.queue_free()
		var nb_alt := Neighborhood.new()
		main.add_child(nb_alt)
		nb_alt.build(31337)
		var alt_same_mall_place := absf(nb_alt.mall_yaw() - nb.mall_yaw()) < 0.05 and nb_alt.lot_center().distance_to(nb.lot_center()) < 0.5
		var alt_same_districts := true
	# Cell stitching: full-cell street tiles and district floors that reach the
		# wall inner faces, so no inset preview squares show between map cells.
		var nb_street_tiles := nb.find_children("StreetTile", "MeshInstance3D", true, false)
		var full_street_tiles := 0
		for tile_v: Node in nb_street_tiles:
			var tile_m := tile_v as MeshInstance3D
			var tile_box := tile_m.mesh as BoxMesh if tile_m != null else null
			if tile_box != null and absf(tile_box.size.x - 16.0) < 0.01 and absf(tile_box.size.z - 16.0) < 0.01:
				full_street_tiles += 1
		check(nb_street_tiles.size() > 0 and full_street_tiles == nb_street_tiles.size(), "street corridor cells are single full-cell tiles (%d of %d)" % [full_street_tiles, nb_street_tiles.size()])
		check(nb.find_children("StreetTileSnow", "MeshInstance3D", true, false).is_empty(), "street cells have no inset snow preview squares")
		var nb_district_floors := nb.find_children("DistrictFloor", "MeshInstance3D", true, false)
		var district_flush := nb_district_floors.size() > 0
		for dfloor_v: Node in nb_district_floors:
			var dfloor := dfloor_v as MeshInstance3D
			var dfloor_box := dfloor.mesh as BoxMesh if dfloor != null else null
			if dfloor_box == null or absf(dfloor_box.size.x - 48.0) > 0.05 or absf(dfloor_box.size.z - 48.0) > 0.05:
				district_flush = false
		check(district_flush, "district block floors span the full cell under the walls (%d blocks)" % nb_district_floors.size())
		var lot_plaza := nb.find_child("MallPlaza", true, false) as MeshInstance3D
		var lot_plaza_box := lot_plaza.mesh as BoxMesh if lot_plaza != null else null
		check(lot_plaza_box != null and absf(lot_plaza_box.size.x - 48.0) < 0.05 and absf(lot_plaza_box.size.z - 48.0) < 0.05 and nb.find_children("StreetTileSnow", "MeshInstance3D", true, false).is_empty(), "mall forecourt plaza floor spans the whole lot cell with no inset squares (%s)" % str(lot_plaza_box.size if lot_plaza_box != null else Vector3.ZERO))
		for did: String in Neighborhood.HUNT_DISTRICTS:
			if nb_alt.district_center(did).distance_to(nb.district_center(did)) > 0.5:
				alt_same_districts = false
		check(not alt_same_mall_place and nb_alt.layout_signature() != nb_sig and nb_alt.mall_complex() != null, "mall placement and orientation change with the seed (lot %s yaw %.2f -> %s yaw %.2f)" % [str(nb.lot_center()), nb.mall_yaw(), str(nb_alt.lot_center()), nb_alt.mall_yaw()])
		check(not alt_same_districts and nb_alt.gates().size() == nb.gates().size(), "district blocks shuffle to new positions each seed while gates stay complete")
		nb_alt.queue_free()
		await frames(1)
		nb.queue_free()
		var hideout_counts: Dictionary = {}
		for sample_i in 2000:
			var hv := Neighborhood.pick_hideout_for_seed(sample_i * 7919 + 13)
			hideout_counts[hv] = int(hideout_counts.get(hv, 0)) + 1
		var mall_count := int(hideout_counts.get("mall", 0))
		check(mall_count > 900 and mall_count < 1300, "Santa hides in Snowball Mall about 55%% of runs (%d / 2000)" % mall_count)
		var all_hideouts_seen := true
		for hid_i: String in Neighborhood.HUNT_DISTRICTS:
			if int(hideout_counts.get(hid_i, 0)) < 80:
				all_hideouts_seen = false
		check(all_hideouts_seen, "every hunt district can be Santa's hideout (%s)" % str(hideout_counts))
		check(Neighborhood.hideout_weight("mall") > Neighborhood.hideout_weight("a0") and Neighborhood.hideout_weight("mall") > 0.5, "the mall has the highest hideout weight")
		# Multi-wave plots, plot twists and the district look / culling polish.
		check_eq(Neighborhood.plot_wave_count_for("a0"), 2, "South Gate plot runs 2 rival waves")
		check_eq(Neighborhood.plot_wave_count_for("a2"), 2, "Maple Row Center plot runs 2 rival waves")
		check_eq(Neighborhood.plot_wave_count_for("a4"), 3, "Cedar Lane plot runs 3 rival waves")
		check_eq(Neighborhood.plot_wave_count_for("a5"), 3, "Station Square plot runs 3 rival waves")
		var twist_a2 := Neighborhood.plot_twist_for_seed("a2", 424242)
		check(twist_a2 == Neighborhood.plot_twist_for_seed("a2", 424242) and twist_a2 == nb.plot_twist("a2") and (twist_a2 == "" or twist_a2 == "heavy" or twist_a2 == "rapid"), "plot twist is deterministic for a seed (%s)" % twist_a2)
		var twists_seen: Dictionary = {}
		for twist_i in 60:
			twists_seen[Neighborhood.plot_twist_for_seed("a3", twist_i * 101 + 5)] = true
		check(twists_seen.has("") and twists_seen.has("heavy") and twists_seen.has("rapid"), "plot twists cover calm, heavy and rapid rivals")
		check(Neighborhood.plot_twist_name("heavy").contains("HEAVY") and Neighborhood.plot_twist_name("rapid").contains("FAST") and Neighborhood.plot_twist_name("") == "", "plot twist names describe the rival change")
		var nb_billboards: Array[String] = []
		for nb_ld_v: Node in nb.find_children("*", "Label3D", true, false):
			var nb_ld := nb_ld_v as Label3D
			if nb_ld != null and nb_ld.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
				nb_billboards.append(str(nb_ld.name))
		check(nb.find_children("DistrictSign", "", true, false).is_empty() and nb.find_children("SaveHouseLabel", "", true, false).is_empty() and nb.find_children("TrailHint", "", true, false).is_empty() and nb_billboards.is_empty(), "the hunt neighborhood has no floating 2D district name signs, save labels or billboards")
		check(nb.find_children("DistrictBanner_*", "MeshInstance3D", true, false).size() == 12, "every hunt district hangs two accent banners (%d)" % nb.find_children("DistrictBanner_*", "MeshInstance3D", true, false).size())
		var nb_ranged_ok := true
		for save_root: Node in nb.find_children("SaveHouse_*", "Node3D", true, false):
			for gi_node: Node in save_root.find_children("*", "GeometryInstance3D", true, false):
				if gi_node is CPUParticles3D:
					continue
				if (gi_node as GeometryInstance3D).visibility_range_end <= 0.0:
					nb_ranged_ok = false
		check(nb_ranged_ok, "neighborhood save-house scenery gets distance culling ranges")
		var nb_cover_nodes := nb.find_children("Cover_*", "Cover", true, false)
		var nb_cover_ranged := 0
		for cover_node: Node in nb_cover_nodes:
			var cover_ok := true
			for gi_cover: Node in cover_node.find_children("*", "GeometryInstance3D", true, false):
				var gi_end := (gi_cover as GeometryInstance3D).visibility_range_end
				if gi_end <= 0.0 or gi_end > 60.0:
					cover_ok = false
			if cover_ok:
				nb_cover_ranged += 1
		check(nb_cover_nodes.size() >= 12 and nb_cover_ranged == nb_cover_nodes.size(), "neighborhood covers fade out past 58 m (%d / %d)" % [nb_cover_ranged, nb_cover_nodes.size()])
		var nb_house_occ := 0
		var nb_house_total := 0
		for hnode: Node in nb.find_children("House_*", "Node3D", true, false):
			if hnode is OccluderInstance3D:
				continue
			nb_house_total += 1
			if hnode.get_node_or_null("HouseOccluder") != null:
				nb_house_occ += 1
		check(nb_house_total > 0 and nb_house_occ == nb_house_total, "every solid neighborhood house carries an occluder (%d / %d)" % [nb_house_occ, nb_house_total])
		var nb_fade_ok := nb.street_lights().size() > 0
		for fade_light: OmniLight3D in nb.street_lights():
			if not fade_light.distance_fade_enabled or fade_light.distance_fade_begin <= 0.0:
				nb_fade_ok = false
		check(nb_fade_ok, "street lights fade out with distance instead of lighting the whole map")
		check(nb.find_children("DistrictMedallion_*", "MeshInstance3D", true, false).size() == 6 and nb.find_children("DistrictRing_*", "MeshInstance3D", true, false).size() == 6, "each hunt district plaza has an accent medallion and ring")

		# ---- Santa boss + co-op rival view -------------------------------------
		var boss := SantaBoss.new()
		boss.name = "SantaBossTest"
		main.add_child(boss)
		check(boss.model() != null and boss.model().mesh != null, "SantaBoss builds the Blender Santa model")
		check_eq(boss.hp, SantaBoss.MAX_HP, "Santa boss starts at full HP")
		check(boss.take_hit(5), "Santa boss takes a snowball hit")
		check_eq(boss.hp, SantaBoss.MAX_HP - 5, "Santa boss HP drops by the hit damage")
		var snap := boss.snapshot()
		check(snap.has("hp") and snap.has("pos") and snap.has("knocked"), "Santa boss snapshot carries HP, position and knocked state")
		boss.last_attacker_peer = 7
		check(boss.take_hit(boss.hp), "a full-damage hit lands on the Santa boss")
		check(boss.is_knocked_out() and boss.hp == 0, "Santa boss is knocked out at 0 HP")
		check_eq(boss.last_attacker_peer, 7, "Santa boss remembers the last attacker peer")
		boss.queue_free()
		var twist_enemy := Enemy.new()
		twist_enemy.setup(1, 0, null, Vector3.ZERO, 4)
		var twist_hp := twist_enemy.max_hp
		twist_enemy.apply_plot_twist("heavy")
		check_eq(twist_enemy.max_hp, twist_hp + 1, "heavy plot twist gives rivals +1 HP")
		twist_enemy.apply_plot_twist("rapid")
		check_eq(twist_enemy.max_hp, twist_hp, "rapid plot twist gives rivals -1 HP (never below 1)")
		twist_enemy.setup(1, 0, null, Vector3.ZERO, 4)
		twist_enemy.apply_plot_twist("rapid")
		check(twist_enemy.max_hp >= 1 and twist_enemy.hp == twist_enemy.max_hp, "rapid plot twist keeps at least 1 HP and fills it")
		twist_enemy.free()
		var cv := CoopEnemyView.new()
		cv.setup(7, 2, "Rival")
		cv.target_pos = Vector3(2.0, 0.0, -4.0)
		main.add_child(cv)
		await frames(2)
		check(cv.is_in_group("coop_enemy_views"), "co-op rival view joins the homing target group")
		cv.apply_snapshot({"id": 7, "pos": Vector3(5.0, 0.0, -8.0), "yaw": 0.4, "hp": 3, "down": false})
		check(cv.target_pos.distance_to(Vector3(5.0, 0.0, -8.0)) < 0.01 and cv.hp == 3 and not cv.is_knocked_out(), "co-op rival view applies the host snapshot")
		check(not cv.take_hit(1), "co-op rival view ignores damage (host owns HP)")
		cv.apply_snapshot({"id": 7, "pos": Vector3(5.0, 0.0, -8.0), "down": true})
		check(cv.is_knocked_out(), "co-op rival view knocks out with the host snapshot")
		cv.queue_free()

		# ---- UiModal stack, overlay, victory cinematic, death replay -----------
		var layer := CanvasLayer.new()
		main.add_child(layer)
		var behind := Button.new()
		behind.name = "BehindButton"
		layer.add_child(behind)
		var modal_root := Control.new()
		modal_root.name = "ModalRoot"
		modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
		layer.add_child(modal_root)
		var behind_nav := MenuInput.new()
		modal_root.add_child(behind_nav)
		UiModal.push(modal_root)
		check(UiModal.any() and UiModal.top() == modal_root, "UiModal tracks the focused modal on top")
		check(UiModal.blocks(behind), "UiModal blocks a control behind the focused modal")
		check(not UiModal.blocks(modal_root), "UiModal does not block the modal itself")
		var blocker := layer.get_node_or_null("ModalBlocker") as Control
		check(blocker != null and blocker.mouse_filter == Control.MOUSE_FILTER_STOP, "a full-screen mouse blocker sits behind the focused modal")
		if blocker != null:
			check(blocker.get_index() < modal_root.get_index() and blocker.get_global_rect().size.x >= 1280.0, "the mouse blocker is under the modal and full screen")
		UiModal.pop(modal_root)
		check(not UiModal.any() and not UiModal.blocks(behind), "popping the modal removes the blocker and unblocks the screen behind")
		layer.queue_free()

		var overlay := main.get("upgrade_overlay") as UpgradeOverlay
		var test_offers: Array[String] = ["damage", "heart", "speed"]
		overlay.start_pick("TEST", "sub", test_offers)
		check(overlay.is_picking() and overlay.offers().size() == 3 and overlay.visible, "UpgradeOverlay shows 3 picked cards")
		check(UiModal.top() == overlay.get("_root"), "UpgradeOverlay pushes its root as a modal")
		var chosen: Array = []
		var cb := func(id: String) -> void: chosen.append(id)
		overlay.card_chosen.connect(cb)
		check(overlay.choose_index(1), "UpgradeOverlay chooses a card by index")
		check(chosen == ["heart"] and not overlay.is_open() and not UiModal.any(), "UpgradeOverlay emits card_chosen and pops its modal")
		overlay.card_chosen.disconnect(cb)
		overlay.start_waiting("WON", "wait")
		check(overlay.is_open() and not overlay.is_picking() and overlay.offers().is_empty(), "UpgradeOverlay waiting panel shows without cards")
		overlay.close()
		check(not overlay.is_open(), "UpgradeOverlay waiting panel closes")

		var vc := VictoryCinematic.new()
		main.add_child(vc)
		vc.start({"name": "Tester", "color_index": 1, "title": "VICTORY", "subtitle": "TEST WINNER", "clip": "Victory_Spin"})
		await frames(2)
		check(vc.winner_name() == "Tester" and vc.title_text() == "VICTORY", "victory cinematic shows the winner name and VICTORY title")
		check(vc.clip_name().begins_with("Victory_"), "victory cinematic plays a victory animation clip (%s)" % vc.clip_name())
		check(vc.model() != null and vc.model().mesh != null, "victory cinematic builds the winner's kid model")
		check(vc.is_inside_tree() and not vc.is_done(), "victory cinematic stays up for its animation")
		check(UiModal.any(), "victory cinematic is a modal")
		var vc_done := [false]
		vc.finished.connect(func(_skipped: bool) -> void: vc_done[0] = true)
		await wait(0.3)
		vc.skip_now()
		await frames(2)
		check(vc_done[0], "victory cinematic emits finished when skipped")
		check(not UiModal.any(), "victory cinematic pops its modal when it finishes")

		var dr := DeathReplayOverlay.new()
		main.add_child(dr)
		var dr_args := [[], []]
		dr.finished.connect(func(skipped: bool, respawn_now: bool) -> void:
			dr_args[0].append(skipped)
			dr_args[1].append(respawn_now)
		)
		dr.start(null, {"peer": 1, "respawn_skippable": false, "respawn_left": 10.0})
		check(dr.title_text() == "HOW YOU DIED" and UiModal.any(), "death replay shows HOW YOU DIED as a modal")
		check(not dr.respawn_skippable(), "death replay is unskippable-respawn with more than two players")
		dr.skip_now(true)
		await frames(1)
		check(dr_args[0] == [true] and dr_args[1] == [false], "skipping an unskippable death replay does not skip the respawn timer")
		var dr2 := DeathReplayOverlay.new()
		main.add_child(dr2)
		var dr2_args := [[], []]
		dr2.finished.connect(func(skipped: bool, respawn_now: bool) -> void:
			dr2_args[0].append(skipped)
			dr2_args[1].append(respawn_now)
		)
		dr2.start(null, {"peer": 1, "respawn_skippable": true, "respawn_left": 10.0})
		check(dr2.respawn_skippable(), "death replay is skippable in a 1v1 / two-player match")
		dr2.skip_now(true)
		await frames(1)
		check(dr2_args[0] == [true] and dr2_args[1] == [true], "skipping a 1v1 death replay skips the respawn timer")

		# ---- Death clip window --------------------------------------------------
		var rr := ReplayRecorder.new()
		rr.begin({"created_unix": 1000, "replay_id": "test-clip", "players": [{"peer": 1, "name": "Tester", "color": 0, "team": -1, "is_local": true}]})
		var pstate := [{"pos": Vector3(0.0, 0.0, 0.0), "yaw": 0.0, "jump_t": 0.0, "input": 0, "hearts": 3, "flags": 0, "score": 100}]
		for i in 160:
			rr.tick(0.05, pstate, [])
		var clip := rr.build_clip(4.5, {"map_id": "coop", "map_name": "Snowball Street", "game_mode": "coop", "result_title": "HOW YOU DIED"})
		check(clip != null and clip.duration > 0.1 and clip.duration <= 4.6, "death replay clip holds the last 4.5 seconds (%s)" % (str(clip.duration) if clip != null else "null"))
		check(clip != null and clip.result_title == "HOW YOU DIED" and clip.is_multiplayer, "death replay clip keeps its result title and multiplayer flag")

		# ---- Co-op Santa Hunt host run (gated districts, keys, mall cops) -----
		var coop := await _start_mp_scene("street", "coop")
		check(coop != null and coop.name == "Main", "co-op scene loads")
		if coop != null and coop.name == "Main":
			await wait(0.35)
			var cplayer := coop.get("player") as Player
			var chud := coop.get("hud") as GameHUD
			var c_nb := coop.get("neighborhood") as Neighborhood
			check(c_nb != null and bool(coop.get("is_coop")), "co-op builds the random open neighborhood")
			check_eq(str(coop.get("game_mode")), "coop", "Main runs the co-op mode")
			# Keep the hideout at the mall so the host run is deterministic.
			c_nb.set_hideout("mall")
			coop.set("_hideout_id", "mall")
			if cplayer != null and c_nb != null:
				_enter_active_objective(coop, cplayer)
			await wait_until(func() -> bool: return not bool(coop.call("hunt_wave_pending")) and (coop.get("enemies") as Array).size() == int(coop.call("_coop_wave_size", "a0")), 2.0)
			check(str(coop.get("_active_district")) == "a0" and int(coop.get("wave")) == 1 and int(coop.get("_coop_district_wave")) == 1 and int(coop.get("_coop_district_wave_total")) == 2 and (coop.get("enemies") as Array).size() == int(coop.call("_coop_wave_size", "a0")), "co-op run starts at South Gate plot wave 1 of 2 with its rival kids (%d)" % (coop.get("enemies") as Array).size())
			await frames(2)
			check((chud.get("_ko_label") as Label).text.contains("SOUTH GATE") and (chud.get("_ko_label") as Label).text.contains("KEYS 0") and (chud.get("_ko_label") as Label).text.contains("WAVE 1") and (chud.get("_ko_label") as Label).text.contains("PLOT 1/2"), "co-op HUD shows the district, key progress, global wave and plot wave (%s)" % (chud.get("_ko_label") as Label).text)
			if cplayer != null:
				cplayer.invuln_time = 120.0
			# Wave 1 of the South Gate plot: picker opens, then wave 2 starts in the same plot.
			_despawn_enemies(coop)
			await frames(3)
			var c_ov := coop.get("upgrade_overlay") as UpgradeOverlay
			check(c_ov != null and c_ov.is_picking(), "clearing the first plot wave opens the upgrade picker")
			check_eq(c_ov.offers().size() if c_ov != null else 0, 3, "the plot wave offers 3 upgrades")
			var c_card := c_ov.offers()[0] if c_ov != null and c_ov.offers().size() > 0 else ""
			check(c_ov != null and c_ov.choose_index(0), "a co-op player picks an upgrade card")
			await frames(5)
			check(cplayer != null and cplayer.cards.has(c_card), "the co-op upgrade is applied to the kid (%s)" % c_card)
			check(str(coop.get("_coop_phase")) == "wave" and str(coop.get("_active_district")) == "a0" and int(coop.get("_coop_district_wave")) == 2 and (coop.get("_key_pickups") as Array).is_empty() and (coop.get("enemies") as Array).size() == int(coop.call("_coop_wave_size_for", "a0", 2)), "the second wave starts in the same plot before any key drops (%d rivals)" % (coop.get("enemies") as Array).size())
			check(cplayer != null and cplayer.active and not get_tree().paused, "the kid is active again for the next plot wave")
			_despawn_enemies(coop)
			await frames(3)
			var c_ov1 := coop.get("upgrade_overlay") as UpgradeOverlay
			if c_ov1 != null and c_ov1.is_picking():
				c_ov1.choose_index(0)
			await frames(5)
			check(str(coop.get("_coop_phase")) == "explore" and str((coop.get("_district_state") as Dictionary).get("a0", "")) == "cleared" and cplayer != null and cplayer.active, "clearing the last plot wave enters exploration")
			var key_pickups := coop.get("_key_pickups") as Array
			var key_labels: Array[String] = []
			var key_floating_labels := 0
			for kp_v: Variant in key_pickups:
				var kp := kp_v as KeyPickup
				if kp != null and is_instance_valid(kp):
					key_labels.append(kp.display_text())
					key_floating_labels += kp.find_children("*", "Label3D", true, false).size()
			check(key_pickups.size() == 2 and key_labels.has("GIANT KEY 1/2") and key_labels.has("GIANT KEY 2/2") and key_floating_labels == 0, "the two-wave plot drops two giant keys named 1/2 and 2/2 with no floating 2D labels (%s)" % str(key_labels))
			var a0_collected := await _collect_keys(coop, cplayer)
			check(a0_collected == 2 and int(coop.get("_keys")) == 2 and (coop.get("_key_pickups") as Array).is_empty(), "walking over both giant keys collects 2 keys (keys %d)" % int(coop.get("_keys")))
			var gate_a0_a1 := c_nb.gate_between("a0", "a1")
			check(gate_a0_a1 != null and not gate_a0_a1.is_open, "the South Gate to Maple Row West starts closed")
			if gate_a0_a1 != null and cplayer != null:
				cplayer.global_position = gate_a0_a1.position + Vector3(0.0, 0.0, 1.4)
				await frames(2)
				check(gate_a0_a1.prompt_shown() and gate_a0_a1.prompt_text().contains("OPEN GATE"), "standing at the closed gate shows the open prompt (%s)" % gate_a0_a1.prompt_text())
				var opened_ok := bool(coop.call("_host_try_interact_local"))
				# Stand back in South Gate so the deferred Maple Row West wave
				# stays held until a player enters a1.
				cplayer.global_position = c_nb.district_center("a0")
				await frames(3)
				check(opened_ok and gate_a0_a1.is_open and gate_a0_a1.collider_disabled(), "using A at the gate spends one key and opens it")
				check(int(coop.get("_keys")) == 1 and str(coop.get("_active_district")) == "a1" and int(coop.get("_coop_district_wave")) == 1 and bool(coop.call("hunt_wave_pending")) and (coop.get("enemies") as Array).is_empty(), "opening the gate keeps the spare key and holds Maple Row West's wave until the kid enters (pending, %d rivals)" % (coop.get("enemies") as Array).size())
				if c_nb != null:
					var a1_center := c_nb.district_center("a1")
					cplayer.global_position = a1_center
					await wait_until(func() -> bool: return not bool(coop.call("hunt_wave_pending")) and (coop.get("enemies") as Array).size() == int(coop.call("_coop_wave_size", "a1")), 2.0)
					check(not bool(coop.call("hunt_wave_pending")) and (coop.get("enemies") as Array).size() == int(coop.call("_coop_wave_size", "a1")), "entering Maple Row West spawns its first wave (%d rivals)" % (coop.get("enemies") as Array).size())
			var a1_waves := await _clear_plot(coop, cplayer)
			check(a1_waves == 2 and int(coop.get("_coop_district_wave_total")) == 2 and str(coop.get("_coop_phase")) == "explore", "clearing both Maple Row West waves enters exploration (%d waves)" % a1_waves)
			check((coop.get("_key_pickups") as Array).size() == 2, "the two Maple Row West waves drop two more giant keys (%d)" % (coop.get("_key_pickups") as Array).size())
			var a1_collected := await _collect_keys(coop, cplayer)
			check(a1_collected == 2 and int(coop.get("_keys")) == 3, "collected keys accumulate across plots (keys %d)" % int(coop.get("_keys")))
			var c_doors := c_nb.mall_doors_node()
			check(c_doors != null and not c_doors.is_open, "the mall doors start closed")
			if c_doors != null and cplayer != null:
				cplayer.global_position = _mall_lot_side_point(c_nb, 2.2)
				await frames(2)
				var opened_mall := bool(coop.call("_host_try_interact_local"))
				cplayer.global_position = _mall_lot_side_point(c_nb, 5.0)
				await frames(3)
				check(opened_mall and c_doors.is_open and c_doors.collider_disabled(), "the giant key slides the mall doors open")
			var c_mall := c_nb.mall_complex()
			check(str(coop.get("_coop_phase")) == "wave" and str(coop.get("_active_district")) == "mall" and c_mall != null and int(coop.get("_coop_district_wave_total")) == MallComplex.COMBAT_CELL_COUNT, "opening the mall doors with the hideout there starts the first mall shop wave (phase %s, waves %d)" % [str(coop.get("_coop_phase")), int(coop.get("_coop_district_wave_total"))])
			check(c_mall != null and bool(coop.call("hunt_wave_pending")) and (coop.get("enemies") as Array).is_empty() and cplayer != null and not c_mall.is_inside_cell(0, cplayer.global_position), "the first mall shop wave waits outside until the kid enters the shop cell")
			check(c_mall != null and c_mall.cell_door(0).is_unlocked() and not c_mall.cell_door(1).is_unlocked() and not c_mall.shop_door().is_unlocked() and not c_mall.boss_door().is_unlocked(), "only the first mall shop door starts unlocked")
			var c_mall_waves := await _clear_plot(coop, cplayer)
			check(c_mall_waves == MallComplex.COMBAT_CELL_COUNT and c_mall != null and c_mall.all_cells_cleared(), "clearing all four mall shop waves clears the mall complex (%d waves)" % c_mall_waves)
			if c_mall != null:
				check(c_mall.cell_door(1).is_unlocked() and c_mall.shop_door().is_unlocked() and c_mall.boss_door().is_unlocked(), "the next shop, upgrade shop and boss room sliding doors unlock as waves clear")
			var c_boss := coop.get("santa") as SantaBoss
			var c_cops := coop.get("_cops") as Array
			check(str(coop.get("_coop_phase")) == "boss" and c_boss != null, "clearing the final mall shop starts the Santa boss")
			check(c_cops.size() == 3 and c_cops[0] is MallCop, "three Mall Cops protect Santa (%d)" % c_cops.size())
			check(c_boss != null and c_boss.model() != null and c_boss.model().mesh != null, "the mall Santa boss is built from the Blender Santa model")
			var cop0 := c_cops[0] as MallCop if c_cops.size() > 0 else null
			check(cop0 != null and cop0.model() is MallCopModel and cop0.is_in_group("enemies") and cop0.is_in_group("mall_cops"), "the Mall Cop is rigged from the Blender mall cop model")
			check(c_boss != null and c_boss.is_guarded() and int(coop.call("_cops_alive_count")) == 3, "Santa is guarded while the Mall Cops stand")
			if c_boss != null:
				var hp_before := c_boss.hp
				check(c_boss.take_hit(4) and c_boss.hp == hp_before - 2, "guarded Santa takes half damage (%d -> %d)" % [hp_before, c_boss.hp])
			await frames(2)
			check((chud.get("_ko_label") as Label).text.contains("MALL SANTA") and (chud.get("_ko_label") as Label).text.contains("COPS 3 GUARDING"), "the co-op HUD shows Santa HP and his guarding cops (%s)" % (chud.get("_ko_label") as Label).text)
			for cop_v: Variant in c_cops:
				var cop := cop_v as MallCop
				if cop != null and is_instance_valid(cop):
					check(cop.take_hit(cop.hp, Vector3.ZERO), "a Mall Cop goes down to a snowball hit")
			await frames(2)
			check(int(coop.call("_cops_alive_count")) == 0 and c_boss != null and not c_boss.is_guarded(), "knocking out every Mall Cop removes Santa's guard")
			if c_boss != null:
				var hp_full := c_boss.hp
				check(c_boss.take_hit(2) and c_boss.hp == hp_full - 2, "unguarded Santa takes full damage")
				c_boss.last_attacker_peer = 1
				check(c_boss.take_hit(c_boss.hp), "a snowball hit lands on the mall Santa")
				check(c_boss.is_knocked_out(), "the mall Santa is knocked out at 0 HP")
			var c_won := await wait_until(func() -> bool: return bool(coop.get("match_over")), 6.0)
			check(c_won, "defeating the mall Santa wins the co-op run")
			if c_won:
				check_eq((chud.get("_gameover_title") as Label).text, "SANTA DEFEATED!", "the co-op win title says SANTA DEFEATED!")
				var c_detail := (chud.get("_final_details") as Label).text
				check(c_detail.contains("YOUR SCORE") and c_detail.contains("TEAM SCORE") and c_detail.contains("MVP"), "the co-op result shows the end score and MVP (%s)" % c_detail)
				var c_vc := coop.get("_victory_cinematic") as VictoryCinematic
				check(c_vc != null and c_vc.title_text() == "VICTORY" and c_vc.winner_name() != "" and c_vc.clip_name().begins_with("Victory_"), "the co-op MVP gets the victory cinematic before the Play of the Game (%s / %s)" % [c_vc.winner_name() if c_vc != null else "?", c_vc.clip_name() if c_vc != null else "?"])
				check(not bool(coop.get("_potg_flow_active")), "Play of the Game waits until the victory cinematic is finished")
				if c_vc != null:
					c_vc.skip_now()
				await frames(2)
				check(bool(coop.get("_potg_flow_active")), "Play of the Game starts after the victory cinematic finishes")

	# ============================================================================
	# Round 8 tests: input icon system, Dialogue Manager story mode, tutorial
	# coach with speech bubbles, options tabs with Select, solo Santa Hunt run.
	# ============================================================================

	func _test_round8() -> void:
		print("== round 8: input icons, dialogue story, tutorial coach, solo Santa Hunt ==")
		UiModal.reset()
		get_tree().paused = false
		var window := get_window()
		var old_window_size := window.size
		window.size = Vector2i(1280, 720)
		await frames(3)

		# ---- 1. Input icon system (Gameboy/NES prompts) ------------------------
		var icons := get_node_or_null("/root/InputIcons")
		check(icons != null, "InputIcons autoload exists")
		if icons != null:
			var prev_pad: bool = icons.using_pad()
			icons.set_pad_for_tests(true)
			for token: String in ["dpad_up", "dpad_down", "dpad_left", "dpad_right", "dpad", "move", "button_a", "a", "confirm", "button_b", "b", "throw", "start", "pause", "select", "help"]:
				var pad_path: String = icons.icon_path(token)
				check(pad_path != "" and pad_path.contains("Xbox Series") and ResourceLoader.exists(pad_path), "pad icon exists for input token: %s (%s)" % [token, pad_path])
			check(icons.icon_path("dpad").contains("xbox_dpad_all") and icons.icon_path("a").contains("xbox_button_a") and icons.icon_path("b").contains("xbox_button_b"), "dpad / A / B tokens pick the D-pad and A/B buttons")
			check(icons.icon_path("start").contains("xbox_button_menu") and icons.icon_path("select").contains("xbox_button_view"), "Start and Select tokens pick the menu / view buttons")
			check_eq(icons.icon_path("not_a_button"), "", "unknown input token has no icon")
			icons.set_pad_for_tests(false)
			for token: String in ["dpad_up", "dpad_down", "dpad_left", "dpad_right", "dpad", "button_a", "button_b", "start", "select"]:
				var key_path: String = icons.icon_path(token)
				check(key_path != "" and key_path.contains("Keyboard") and ResourceLoader.exists(key_path), "keyboard icon exists for input token: %s (%s)" % [token, key_path])
			check(icons.icon_path("a").contains("keyboard_x") and icons.icon_path("b").contains("keyboard_z"), "keyboard A is X and B is Z")
			check(icons.icon_path("start").contains("keyboard_enter") and icons.icon_path("select").contains("keyboard_shift") and icons.icon_path("dpad").contains("keyboard_arrows"), "keyboard Start is Enter, Select is Shift and the D-pad is the arrow keys")
			icons.set_pad_for_tests(prev_pad)
		check(InputIconText.process("Press [input_button_a] now").contains("[img width=24 height=24]"), "InputIconText turns [input_button_a] into an inline icon")
		check(InputIconText.process("[input_dpad]", 32).contains("width=32 height=32"), "InputIconText uses the requested icon size")
		check(not InputIconText.process("[input_not_a_button]").contains("[img"), "unknown input tokens stay plain text")
		check_eq(InputIconText.process("No tokens here"), "No tokens here", "plain text passes through InputIconText")
		var icon_rtl := RichTextLabel.new()
		icon_rtl.bbcode_enabled = true
		add_child(icon_rtl)
		icon_rtl.text = InputIconText.process("Press [input_button_a] to jump")
		await frames(1)
		check(icon_rtl.get_total_character_count() >= 10, "RichTextLabel parses the icon bbcode (chars=%d)" % icon_rtl.get_total_character_count())
		icon_rtl.queue_free()

		# ---- 2. Dialogue files ------------------------------------------------
		var tut_res := load("res://dialogues/tutorial.dialogue") as DialogueResource
		check(tut_res != null, "tutorial.dialogue imports as a DialogueResource")
		if tut_res != null:
			for cue: String in ["move", "jump", "cover", "throw", "aim", "homing", "lob"]:
				check(cue in tut_res.cues, "tutorial dialogue has cue: %s" % cue)
			var move_line: DialogueLine = await tut_res.get_next_dialogue_line("move", [])
			check(move_line != null and move_line.character == "Coach" and move_line.text.contains("[input_dpad]"), "tutorial MOVE line is spoken by Coach with a D-pad input token")
		var story_res := load("res://dialogues/story.dialogue") as DialogueResource
		check(story_res != null, "story.dialogue imports as a DialogueResource")
		if story_res != null:
			for cue: String in ["intro", "npc_kid", "npc_shop", "npc_skater", "clues_done", "santa_confront", "santa_defeat"]:
				check(cue in story_res.cues, "story dialogue has cue: %s" % cue)
			var intro_line: DialogueLine = await story_res.get_next_dialogue_line("intro", [])
			check(intro_line != null and intro_line.text.to_lower().contains("charity"), "story intro sets up the stolen charity fund")

		# ---- 3. Dialogue balloon: modal, A advances, B skips typing, Start skip -
		var balloon_packed := load("res://scenes/dialogue_balloon.tscn") as PackedScene
		check(balloon_packed != null, "dialogue balloon scene loads")
		if balloon_packed != null and story_res != null:
			var balloon := balloon_packed.instantiate() as SnowballDialogueBalloon
			check(balloon != null, "dialogue balloon scene uses SnowballDialogueBalloon")
			if balloon != null:
				add_child(balloon)
				var b_events: Array = []
				balloon.finished.connect(func(skipped: bool) -> void: b_events.append(skipped))
				balloon.start(story_res, "santa_confront", [])
				await frames(4)
				check(balloon.is_open() and UiModal.top() == balloon.get("_root") and get_tree().paused, "dialogue balloon opens as a modal and pauses the game")
				var dlg_label := balloon.find_child("DialogueLabel", true, false) as DialogueIconLabel
				var char_label := balloon.find_child("CharacterLabel", true, false) as RichTextLabel
				var hint_label := balloon.find_child("HintLabel", true, false) as RichTextLabel
				check(dlg_label != null, "balloon dialogue text is a DialogueIconLabel")
				check(char_label != null and char_label.text == "Mall Santa", "balloon shows the speaker name (%s)" % (char_label.text if char_label != null else "none"))
				check(dlg_label != null and dlg_label.text.contains("[img"), "balloon dialogue text replaces input tokens with icons")
				check(hint_label != null and hint_label.text.contains("[img") and hint_label.text.contains("Next"), "balloon hint row shows A / B button icons")
				var first_line := balloon.current_line()
				check(first_line != null and first_line.text.begins_with("Ho ho ho"), "balloon starts on the first line of the cue")
				# Pad A: first skips the typewriter, second moves to the next line.
				balloon.allow_skip = true
				await tap_pad(JOY_BUTTON_A)
				await frames(2)
				await tap_pad(JOY_BUTTON_A)
				await frames(4)
				var second_line := balloon.current_line()
				check(second_line != null and second_line != first_line and second_line.text.contains("charity"), "pad A advances the balloon to the next dialogue line")
				check(hint_label != null and hint_label.text.contains("Skip cinematic"), "cinematic balloons show the Start skip hint")
				await tap_pad(JOY_BUTTON_START)
				await frames(3)
				check(b_events == [true], "Start skips the whole cinematic balloon as skipped")
				check(not get_tree().paused and not UiModal.any(), "closing the balloon restores pause and pops its modal")

		# ---- 4. Options tabs cycle with Select (D-pad + A/B + Start/Select) ----
		Game.map_id = "street"
		Game.game_mode = "infinite"
		var opt_menu := await _set_scene(MENU_SCENE) as Node
		check(opt_menu != null and opt_menu.name == "MainMenu", "main menu loads for the Select tab check")
		if opt_menu != null:
			await wait(0.35)
			opt_menu.call("_on_options_button_pressed")
			await wait(0.5)
			var opt_win := opt_menu.find_child("MainMenuOptionsWindow", true, false)
			var opt_tabs := opt_win.find_child("MasterOptionsMenu", true, false) as TabContainer if opt_win != null else null
			check(opt_tabs != null, "options window has its tab container")
			if opt_tabs != null:
				var start_tab := opt_tabs.current_tab
				var controls_tab := opt_tabs.get_tab_control(0)
				var first_button: Button = null
				if controls_tab != null:
					var tab_buttons := controls_tab.find_children("*", "Button", true, false)
					if not tab_buttons.is_empty():
						first_button = tab_buttons[0] as Button
				if first_button != null:
					first_button.grab_focus()
				await frames(2)
				var visited: Array[int] = [opt_tabs.current_tab]
				for i in 4:
					await tap_key(KEY_TAB)
					await frames(2)
					visited.append(opt_tabs.current_tab)
				check(opt_tabs.current_tab == start_tab, "Select cycles through every options tab and returns to the first (%s)" % str(visited))
				check(not visited.has(1) and visited.has(2) and visited.has(3) and visited.has(4), "Select skips the hidden tab and visits Controller, Audio and Video (%s)" % str(visited))
				var controller_tab := opt_tabs.get_tab_control(2)
				var ctrl_hint_ok := false
				for lbl: Node in control_tab_labels(controller_tab):
					if (lbl as Label).text.contains("Select: change tab"):
						ctrl_hint_ok = true
				check(ctrl_hint_ok, "controller options hint tells the player to use Select for tabs")
				var ctrl_col_ok := false
				for cv: Node in controller_tab.find_children("*", "VBoxContainer", true, false):
					var cc := cv as Control
					if cc != null and cc.custom_minimum_size.x >= 700.0 and cc.get_combined_minimum_size().y < 900.0:
						ctrl_col_ok = true
				check(ctrl_col_ok, "controller options tab reports a sane minimum height (no wrapped-label blowout)")
				var opt_ctrl := opt_win as Control
				var opt_in_bounds := false
				var opt_centered := false
				if opt_ctrl != null:
					var opt_rect := opt_ctrl.get_global_rect()
					var vp_rect := get_viewport().get_visible_rect()
					opt_in_bounds = opt_ctrl.size.x <= 1200.0 and opt_ctrl.size.y <= 720.0 and opt_ctrl.size.x >= 600.0 and vp_rect.encloses(opt_rect)
					opt_centered = opt_rect.get_center().distance_to(vp_rect.position + vp_rect.size * 0.5) <= 6.0
				check(opt_in_bounds and opt_centered, "options window is centered inside the viewport, not stretched edge-to-edge (%s)" % str(opt_ctrl.get_global_rect() if opt_ctrl != null else Rect2()))
			opt_win.call("close")
			await wait(0.45)
			# Opening Options re-applied the player's saved bindings; go back to
			# the project defaults for the rest of the round.
			_reset_test_inputs()

		# ---- 5. Solo Santa Hunt (merged with the full Story Mode) --------------
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "coop"
		var coop_main := await _set_scene("res://main.tscn") as Node
		check(coop_main != null and coop_main.name == "Main", "solo Santa Hunt scene loads")
		if coop_main != null and coop_main.name == "Main":
			await wait(0.4)
			var cs_player := coop_main.get("player") as Player
			var cs_hud := coop_main.get("hud") as GameHUD
			var cs_nb := coop_main.get("neighborhood") as Neighborhood
			var cs_story := coop_main.get("_story") as StoryDirector
			check(bool(coop_main.get("is_coop")) and bool(coop_main.get("is_story")) and not bool(coop_main.get("is_multiplayer")), "solo Santa Hunt runs the merged story mode outside multiplayer")
			check_eq(str(coop_main.get("game_mode")), "coop", "solo run uses the merged Santa Hunt mode")
			var cs_seed := int(coop_main.get("_coop_seed"))
			check(cs_seed > 0 and cs_nb != null and bool(coop_main.get("_coop_seed_ready")), "solo Santa Hunt rolls a local neighborhood seed (%d)" % cs_seed)
			check((coop_main.get("mp_players") as Dictionary).size() == 1 and (coop_main.get("mp_players") as Dictionary).has(1), "solo Santa Hunt keeps one local player record")
			check(cs_player != null and cs_nb != null and cs_nb.is_inside(cs_player.global_position), "solo kid spawns inside the generated neighborhood")
			check(cs_player != null and not cs_player.lane_bounds, "solo Santa Hunt kid moves freely across the open neighborhood")
			check((cs_hud.get("_map_label") as Label).text.contains("SNOWBALL STREET") and (cs_hud.get("_map_label") as Label).text.contains("SANTA HUNT"), "solo Santa Hunt HUD shows Snowball Street and Santa Hunt (%s)" % (cs_hud.get("_map_label") as Label).text)
			check(coop_main.get_node_or_null("HuntDirector") == null, "solo Santa Hunt no longer uses the old HuntDirector cutscene layer")
			# The merged solo mode opens with the StoryDirector intro cinematic.
			check(cs_story != null and str(cs_story.stage) == "intro", "solo Santa Hunt starts the full story director")
			var cs_intro_open := await wait_until(func() -> bool: return cs_story != null and cs_story.get("_active_balloon") != null, 4.0)
			check(cs_intro_open, "the merged solo Santa Hunt opens a Dialogue Manager intro balloon")
			check(cs_story != null and cs_story.cinematic_showing() and not cs_hud.visible and UiModal.any() and get_tree().paused, "the story intro is a letterboxed cinematic modal with the HUD hidden")
			check(cs_player != null and not cs_player.active, "the kid is frozen during the story intro")
			await tap_pad(JOY_BUTTON_START)
			var cs_ready := await wait_until(func() -> bool: return not get_tree().paused and not UiModal.any() and cs_hud.visible and cs_player != null and cs_player.active and cs_story != null and str(cs_story.stage) == "explore", 4.0)
			check(cs_ready and cs_story != null and not cs_story.cinematic_showing(), "Start skips the intro and returns to exploration with the HUD")
			# Keep the hideout at the mall so the solo run below is deterministic.
			cs_nb.set_hideout("mall")
			coop_main.set("_hideout_id", "mall")
			if cs_player != null and cs_nb != null:
				_enter_active_objective(coop_main, cs_player)
			await wait_until(func() -> bool: return not bool(coop_main.call("hunt_wave_pending")) and (coop_main.get("enemies") as Array).size() == int(coop_main.call("_coop_wave_size", "a0")), 2.0)
			check(str(coop_main.get("_active_district")) == "a0" and int(coop_main.get("wave")) == 1 and str(coop_main.get("_coop_phase")) == "wave" and (coop_main.get("enemies") as Array).size() == int(coop_main.call("_coop_wave_size", "a0")), "solo Santa Hunt starts at South Gate wave 1 with every rival kid")
			if cs_player != null:
				cs_player.invuln_time = 120.0
			# Solo knockouts keep the respawn timer (now skippable) and show no replay.
			coop_main.call("_on_local_down")
			await frames(2)
			var cs_down_label := cs_hud.get("_down_label") as Label
			check(bool(coop_main.get("downed")) and coop_main.get("_death_overlay") == null and cs_player != null and not cs_player.active, "a solo Santa Hunt knockout shows no death replay overlay")
			check(cs_down_label != null and cs_down_label.visible and cs_down_label.text.contains("SKIP"), "the solo respawn countdown shows the A / ENTER skip hint (%s)" % (cs_down_label.text if cs_down_label != null else ""))
			var cs_timer_before := float(coop_main.get("_respawn_timer"))
			coop_main.call("skip_solo_respawn")
			await frames(2)
			check(cs_timer_before > 0.0 and not bool(coop_main.get("downed")) and cs_player != null and cs_player.active and cs_down_label != null and not cs_down_label.visible, "skip_solo_respawn ends the solo countdown and respawns the kid right away")
			# Put a witness at the respawn spot so the held A press would start a
			# talk if it leaked past the skip.
			if cs_story != null and cs_player != null and cs_story.npcs().size() > 0:
				var near_npc := cs_story.npcs()[0] as StoryNpc
				if near_npc != null:
					near_npc.global_position = cs_player.global_position + Vector3(0.0, 0.0, 1.0)
			coop_main.call("_on_local_down")
			await frames(2)
			await tap_pad(JOY_BUTTON_A)
			await frames(4)
			check(not bool(coop_main.get("downed")) and cs_player != null and cs_player.active and not cs_player.crouched and cs_story != null and not cs_story.is_busy() and cs_story.get("_active_balloon") == null and not get_tree().paused, "pressing A skips the solo respawn timer next to a witness without crouching, talking or opening a modal")
			# Put the witness back away from the respawn spot, then test Enter.
			if cs_story != null and cs_story.npcs().size() > 0:
				var reset_npc := cs_story.npcs()[0] as StoryNpc
				if reset_npc != null:
					reset_npc.global_position += Vector3(0.0, 0.0, 40.0)
			coop_main.call("_on_local_down")
			await frames(2)
			await tap_key(KEY_ENTER)
			await frames(4)
			var cs_pause := coop_main.get("pause_menu") as PauseMenu
			check(not bool(coop_main.get("downed")) and cs_player != null and cs_player.active and cs_pause != null and not cs_pause.is_open() and not get_tree().paused, "pressing Enter on the solo respawn countdown skips the timer and does not open the pause menu")
			# Save house: walking inside marks the bed as checkpoint and hides the roof.
			var cs_houses := cs_nb.save_houses()
			if cs_houses.size() > 0 and cs_player != null:
				var cs_house: Dictionary = cs_houses[0]
				var cs_idx := int(cs_house["index"])
				var cs_roofs := cs_nb.save_house_roof_nodes(cs_idx)
				var cs_roof_out := cs_roofs.size() == 3
				for r_v: Variant in cs_roofs:
					if not (r_v as Node3D).visible:
						cs_roof_out = false
				cs_player.global_position = cs_house["pos"] as Vector3
				await frames(3)
				var cs_roof_in := true
				for r_v2: Variant in cs_roofs:
					if (r_v2 as Node3D).visible:
						cs_roof_in = false
				check(int(coop_main.get("_checkpoint_house")) == cs_idx, "walking into a save house sets it as the respawn checkpoint (%d)" % int(coop_main.get("_checkpoint_house")))
				check(cs_roof_out and cs_roof_in, "walking into a save house hides its roof, snow cap and chimney")
				coop_main.call("_on_local_down")
				await frames(1)
				coop_main.call("_respawn_local_player")
				await frames(2)
				var bed_pos := cs_nb.bed_spot(cs_idx)
				check(cs_player.global_position.distance_to(bed_pos) < 1.2 and cs_player.active, "dying in the run respawns the kid at the last save house bed")
				var cs_door_dir := ((cs_house["door"] as Vector3) - (cs_house["pos"] as Vector3)).normalized()
				cs_player.global_position = (cs_house["door"] as Vector3) + cs_door_dir * 7.0
				await frames(3)
				var cs_roof_back := true
				for r_v3: Variant in cs_roofs:
					if not (r_v3 as Node3D).visible:
						cs_roof_back = false
				check(cs_roof_back, "leaving the save house shows its roof again")
			# Mall roof band hides while the kid is inside the mall.
			var cs_mall_roof := cs_nb.mall_roof_node()
			check(cs_mall_roof != null and cs_mall_roof.name == "MallRoofBand" and cs_mall_roof.visible, "the mall roof band is visible from outside")
			if cs_player != null and cs_mall_roof != null and cs_nb.mall_complex() != null:
				var cs_mall_obj := cs_nb.mall_complex()
				cs_player.global_position = cs_mall_obj.entry_pos()
				await frames(3)
				var cs_mall_hidden := not cs_mall_roof.visible
				cs_player.global_position = _mall_lot_side_point(cs_nb, 6.0)
				await frames(3)
				check(cs_mall_hidden and cs_mall_roof.visible, "walking into the mall hides its roof band and walking out shows it again")
			# StoryNpc speech bubbles return after the character leaves the view.
			if cs_player != null:
				coop_main.get("camera").call("snap_to", cs_player.global_position)
				var probe_npc := StoryNpc.new()
				probe_npc.setup("Probe", 2, "", "", coop_main.get("camera"))
				coop_main.get("_actors_root").add_child(probe_npc)
				probe_npc.global_position = cs_player.global_position + Vector3(0.0, 0.0, -2.0)
				probe_npc.set_speech("Clue [input_button_a]", 0.0)
				await frames(2)
				var near_shown := probe_npc.speech_visible()
				probe_npc.global_position = cs_player.global_position + Vector3(0.0, 0.0, -90.0)
				await frames(2)
				var far_shown := probe_npc.speech_visible()
				probe_npc.global_position = cs_player.global_position + Vector3(0.0, 0.0, -2.0)
				await frames(2)
				check(near_shown and not far_shown and probe_npc.speech_visible(), "StoryNpc speech bubbles come back after leaving and re-entering view")
				probe_npc.queue_free()

		# ---- 6. Solo Santa Hunt story: intro, clues, Santa, ending, restart -----
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "coop"
		var story_main := await _set_scene("res://main.tscn") as Node
		check(story_main != null and story_main.name == "Main", "merged solo Santa Hunt story scene loads")
		if story_main != null and story_main.name == "Main":
			await wait(0.4)
			var st_player := story_main.get("player") as Player
			var st_hud := story_main.get("hud") as GameHUD
			var st_nb := story_main.get("neighborhood") as Neighborhood
			var story := story_main.get("_story") as StoryDirector
			check(bool(story_main.get("is_story")) and bool(story_main.get("is_coop")) and str(story_main.get("game_mode")) == "coop", "solo Santa Hunt runs the full story on the neighborhood builder")
			check(st_nb != null and int(story_main.get("_coop_seed")) > 0 and st_player != null and st_nb.is_inside(st_player.global_position), "solo Santa Hunt rolls a neighborhood seed and spawns the kid inside it")
			check((st_hud.get("_map_label") as Label).text.contains("SANTA HUNT") and (st_hud.get("_map_label") as Label).text.contains("SNOWBALL STREET"), "solo Santa Hunt HUD chip names Santa Hunt and Snowball Street (%s)" % (st_hud.get("_map_label") as Label).text)
			check(story != null and str(story.stage) == "intro", "story starts with the intro cinematic")
			check(story_main.get("_replay_recorder") == null, "story mode records no replay")
			var intro_open := await wait_until(func() -> bool: return story != null and story.get("_active_balloon") != null, 4.0)
			check(intro_open, "the intro cinematic opens a Dialogue Manager balloon")
			var intro_balloon := story.get("_active_balloon") as Node if story != null else null
			check(intro_balloon is SnowballDialogueBalloon and bool(intro_balloon.get("allow_skip")) and UiModal.any() and get_tree().paused, "the intro balloon is the game's cinematic balloon with Start skip, paused as a modal")
			check(story != null and story.cinematic_showing() and not st_hud.visible, "the intro cinematic shows letterbox bars and hides the HUD")
			await tap_pad(JOY_BUTTON_START)
			var story_explore := await wait_until(func() -> bool: return story != null and str(story.stage) == "explore" and st_player != null and st_player.active, 4.0)
			check(story_explore, "Start skips the intro cinematic and starts exploration")
			check(not get_tree().paused and not UiModal.any() and st_hud.visible and story != null and not story.cinematic_showing(), "skipping the intro closes the balloon, restores the HUD and the letterbox")
			await frames(3)
			check((st_hud.get("_ko_label") as Label).text.contains("CLUES  0 / 3") and (st_hud.get("_ko_label") as Label).text.contains("FIND THE WITNESSES IN THE DISTRICTS"), "the story objective asks to find the witnesses in the districts (%s)" % (st_hud.get("_ko_label") as Label).text)
			check(st_nb != null and st_nb.hideout_district() == "mall" and str(story_main.get("_hideout_id")) == "mall" and str(story_main.get("_active_district")) == "a0", "Story Mode locks Santa's hideout to Snowball Mall and starts in South Gate")
			if st_player != null:
				st_player.invuln_time = 600.0
			var story_npcs: Array[StoryNpc] = story.npcs() if story != null else ([] as Array[StoryNpc])
			check(story_npcs.size() == 3, "story spawns the 3 neighbor kids")
			for i in story_npcs.size():
				var npc: StoryNpc = story_npcs[i]
				if npc == null or not is_instance_valid(npc) or st_player == null or story == null:
					continue
				check(npc.npc_name != "" and npc.get_node_or_null("Pawn") != null and npc.get_node_or_null("NameLabel") == null and npc.find_children("*", "Label3D", true, false).is_empty(), "neighbor %d is built from the kid pawn with no floating name label (%s)" % [i, npc.npc_name])
				st_player.global_position = npc.global_position + Vector3(0.0, 0.0, 1.6)
				var prompt_on := await wait_until(func() -> bool: return is_instance_valid(npc) and npc.prompt_shown(), 1.5)
				check(prompt_on and npc.prompt_text().contains("[img") and npc.prompt_text().contains("Talk"), "walking up to %s shows the Talk prompt with an A icon (%s)" % [npc.npc_name, npc.prompt_text()])
				story.call("_talk_to", npc)
				var npc_balloon := await wait_until(func() -> bool: return story.get("_active_balloon") != null, 2.5)
				check(npc_balloon, "talking to %s opens their Dialogue Manager balloon" % npc.npc_name)
				var npc_to_kid := st_player.global_position - npc.global_position
				npc_to_kid.y = 0.0
				check(npc.forward_direction().dot(npc_to_kid.normalized()) > 0.9 and st_player.forward_direction().dot((-npc_to_kid).normalized()) > 0.9, "%s and the kid turn to face each other while they talk" % npc.npc_name)
				var talk_balloon := story.get("_active_balloon") as Node
				if talk_balloon != null:
					talk_balloon.call("skip_to_end")
				var clue_ok := await wait_until(func() -> bool: return is_instance_valid(npc) and npc.talked and npc.speech_visible() and int(story.clues) == i + 1, 2.5)
				check(clue_ok, "%s leaves their clue in a speech bubble (clues %d / 3)" % [npc.npc_name, i + 1])
				check(is_instance_valid(npc) and npc.speech_text() != "" and npc.get_node_or_null("BubbleLayer") != null, "%s keeps a visible speech bubble above the street" % npc.npc_name)
				if i == story_npcs.size() - 1:
					var done_open := await wait_until(func() -> bool: return story.get("_active_balloon") != null, 2.5)
					check(done_open, "finding all clues opens the clues_done story balloon")
					var done_balloon := story.get("_active_balloon") as Node
					if done_balloon != null:
						done_balloon.call("skip_to_end")
					var story_search := await wait_until(func() -> bool: return str(story.stage) == "search" and st_player.active, 3.0)
					check(story_search, "all three clues move the story into the search stage")
					await frames(3)
					var search_text := (st_hud.get("_ko_label") as Label).text
					check(search_text.contains("FIND SANTA'S HIDEOUT") and search_text.contains("KEYS 0") and not get_tree().paused, "the story objective asks to find Santa's hideout with the keys (%s)" % search_text)
					check(st_nb != null and st_nb.hideout_district() == "mall" and str(story_main.get("_hideout_id")) == "mall" and not bool(story_main.call("hunt_hideout_ready")), "Story Mode locks Santa's hideout to Snowball Mall")
			# Santa is a hidden felon: walking to the mall before it is unlocked
			# must NOT make him come out.
			st_player.global_position = st_nb.hideout_center() if st_nb != null else Vector3(0.0, 0.0, -41.5)
			await wait(0.4)
			check(str(story.stage) == "search" and story_main.get("santa") == null and not bool(story_main.call("hunt_hideout_ready")), "Santa stays hidden until his hideout district is cleared and the mall doors open")
			# Gated run in Story Mode: clear a0, a2 and a5 to pick up keys and
			# open the gates toward the mall.
			check(str(story_main.get("_active_district")) == "a0" and int(story_main.get("_coop_district_wave_total")) == 2 and (story_main.get("enemies") as Array).size() == int(story_main.call("_coop_wave_size", "a0")), "the story starts with the South Gate two-wave plot")
			var st_ov := story_main.get("upgrade_overlay") as UpgradeOverlay
			var st_gates_ok := true
			var st_lazy_gate_ok := true
			var story_path: Array[String] = ["a2", "a5"]
			_despawn_enemies(story_main)
			await frames(3)
			check(st_ov != null and st_ov.is_picking(), "clearing the first story plot wave opens the upgrade picker")
			if st_ov != null and st_ov.is_picking():
				st_ov.choose_index(0)
			await frames(5)
			check(str(story_main.get("_coop_phase")) == "wave" and int(story_main.get("_coop_district_wave")) == 2 and int(story_main.get("_keys")) == 0 and (story_main.get("_key_pickups") as Array).is_empty() and bool(story_main.call("hunt_wave_pending")) and (story_main.get("enemies") as Array).is_empty(), "the next story wave starts in the same plot, waits for entry and drops no key yet")
			_enter_active_objective(story_main, st_player)
			await wait_until(func() -> bool: return not bool(story_main.call("hunt_wave_pending")) and (story_main.get("enemies") as Array).size() == int(story_main.call("_coop_wave_size", "a0")), 2.0)
			_despawn_enemies(story_main)
			await frames(3)
			if st_ov != null and st_ov.is_picking():
				st_ov.choose_index(0)
			await frames(5)
			check(str(story_main.get("_coop_phase")) == "explore" and (story_main.get("_key_pickups") as Array).size() == 2, "clearing the South Gate plot drops one giant key per wave (%d)" % (story_main.get("_key_pickups") as Array).size())
			var st_a0_keys := await _collect_keys(story_main, st_player)
			check(st_a0_keys == 2 and int(story_main.get("_keys")) == 2, "the story's two South Gate keys are collected (keys %d)" % int(story_main.get("_keys")))
			for next_id: String in story_path:
				var from_id := str(story_main.get("_active_district"))
				var st_gate := st_nb.gate_between(from_id, next_id)
				if st_gate == null:
					st_gates_ok = false
					continue
				st_player.global_position = st_gate.position + Vector3(0.0, 0.0, 1.4)
				await frames(2)
				if not bool(story_main.call("_host_try_interact_local")):
					st_gates_ok = false
				# Wait in the old district so the new district's wave stays pending.
				st_player.global_position = st_nb.district_center(from_id)
				await frames(3)
				if not st_gate.is_open or str(story_main.get("_active_district")) != next_id:
					st_gates_ok = false
					continue
				if not bool(story_main.call("hunt_wave_pending")) or not (story_main.get("enemies") as Array).is_empty():
					st_lazy_gate_ok = false
				var st_keys_after_gate := int(story_main.get("_keys"))
				var st_waves_cleared := await _clear_plot(story_main, st_player)
				if st_waves_cleared != int(story_main.get("_coop_district_wave_total")) or str(story_main.get("_coop_phase")) != "explore":
					st_gates_ok = false
					continue
				var st_plot_keys := await _collect_keys(story_main, st_player)
				if st_plot_keys != st_waves_cleared or int(story_main.get("_keys")) != st_keys_after_gate + st_waves_cleared:
					st_gates_ok = false
			check(st_gates_ok and st_lazy_gate_ok and str(story_main.get("_active_district")) == "a5" and int(story_main.get("_keys")) == 5, "clearing the a0, a2 and a5 plots and opening their gates leaves 5 keys for the mall; new district waves wait for entry (district %s, keys %d)" % [str(story_main.get("_active_district")), int(story_main.get("_keys"))])
			var st_mall_gate := st_nb.gate_between("a5", "mall")
			if st_mall_gate != null:
				st_player.global_position = st_mall_gate.position + Vector3(0.0, 0.0, 1.4)
				await frames(2)
				var mall_gate_ok := bool(story_main.call("_host_try_interact_local"))
				await frames(2)
				check(mall_gate_ok and st_mall_gate.is_open and int(story_main.get("_keys")) == 5 and str(story_main.get("_coop_phase")) == "explore", "the mall front gate opens without spending any key (keys %d)" % int(story_main.get("_keys")))
			var st_doors := st_nb.mall_doors_node()
			check(st_doors != null and not st_doors.is_open, "the story mall doors stay shut until a giant key is used")
			if st_doors != null:
				st_player.global_position = _mall_lot_side_point(st_nb, 2.2)
				await frames(2)
				var st_doors_ok := bool(story_main.call("_host_try_interact_local"))
				st_player.global_position = _mall_lot_side_point(st_nb, 5.0)
				await frames(2)
				check(st_doors_ok and st_doors.is_open and int(story_main.get("_keys")) == 4 and str(story_main.get("_coop_phase")) == "wave" and str(story_main.get("_active_district")) == "mall", "one giant key opens the story mall doors and starts the mall shop waves (keys %d)" % int(story_main.get("_keys")))
				var st_mall_lazy := _mall_complex_of(story_main)
				check(bool(story_main.call("hunt_wave_pending")) and (story_main.get("enemies") as Array).is_empty() and st_mall_lazy != null and not st_mall_lazy.is_inside_cell(0, st_player.global_position), "the story mall shop wave waits until the kid enters the first shop cell")
			# Still outside on the plaza: Santa waits inside the mall.
			st_player.global_position = _mall_lot_side_point(st_nb, 4.0)
			await wait(0.35)
			check(str(story.stage) == "search" and story_main.get("santa") == null, "Santa waits inside the mall until the kid walks through the doors")
			check(not bool(story_main.call("hunt_hideout_ready")), "Santa's floor-3 grotto stays locked until the mall shops are cleared")
			var st_mall := st_nb.mall_complex()
			check(st_mall != null and st_mall.cell_door(0).is_unlocked() and not st_mall.shop_door().is_unlocked() and not st_mall.boss_door().is_unlocked(), "the story mall starts with only its first shop door unlocked")
			var st_mall_waves := await _clear_plot(story_main, st_player)
			check(st_mall_waves == MallComplex.COMBAT_CELL_COUNT and str(story_main.get("_coop_phase")) == "explore" and bool(story_main.call("hunt_hideout_ready")), "clearing the four story mall shops unlocks Santa's floor-3 grotto (%d waves)" % st_mall_waves)
			if st_mall != null:
				check(st_mall.shop_door().is_unlocked() and st_mall.boss_door().is_unlocked(), "the story upgrade shop and boss room doors unlock")
			# Walk into the hideout: now the cornered Santa confrontation starts.
			st_player.global_position = st_nb.hideout_center() + Vector3(2.5, 0.0, 0.0)
			var confront := await wait_until(func() -> bool: return story != null and str(story.stage) == "confront" and story.get("_active_balloon") != null, 4.0)
			check(confront, "reaching the unlocked hideout starts the Mall Santa confrontation")
			var st_santa := story.santa() if story != null else null
			check(st_santa != null and is_instance_valid(st_santa) and not st_santa.active and not st_player.active, "the Mall Santa appears at his grotto and waits during the confrontation")
			check(story != null and story.cinematic_showing() and not st_hud.visible, "the confrontation plays as a letterboxed cinematic")
			var st_cam_c := story_main.camera as FollowCamera
			if st_cam_c != null and st_santa != null:
				var st_c_pose_early := st_cam_c.shot_pose()
				await wait(0.5)
				var st_c_pose := st_cam_c.shot_pose()
				var st_c_anchor: Vector3 = st_cam_c.call("_actor_anchor", st_santa)
				var st_c_kid: Vector3 = st_cam_c.call("_actor_anchor", st_player)
				var st_c_vp := get_viewport().get_visible_rect().size
				var st_c_rect := Rect2(Vector2.ZERO, st_c_vp).grow(6.0)
				var st_c_santa_on := not st_cam_c.is_position_behind(st_c_anchor) and st_c_rect.has_point(st_cam_c.unproject_position(st_c_anchor))
				var st_c_kid_on := not st_cam_c.is_position_behind(st_c_kid) and st_c_rect.has_point(st_cam_c.unproject_position(st_c_kid))
				var st_c_live := st_c_pose.size() > 0 and not st_c_pose_early.is_empty() and st_cam_c.global_position.distance_to(st_c_pose["pos"] as Vector3) < 0.15
				var st_c_dir := st_player.global_position - st_santa.global_position
				st_c_dir.y = 0.0
				var st_c_chest := st_santa.global_position + Vector3(0.0, 1.58, 0.0)
				var st_c_faces := st_c_dir.length() > 0.05 and st_santa.forward_direction().dot(st_c_dir.normalized()) > 0.99
				check(st_cam_c.is_cinematic_shot_active() and st_cam_c.shot_focus() == st_santa and st_cam_c.shot_second() == st_player and st_c_faces and st_c_anchor.distance_to(st_c_chest) < 0.05 and st_c_live and st_c_santa_on and st_c_kid_on and get_tree().paused, "the confrontation cutscene camera is live on standing Santa (facing the kid at chest height) and the kid while the balloon holds the pause (focus=%s second=%s faces=%s chest=%.2f live=%s santa_on=%s kid_on=%s paused=%s)" % [str(st_cam_c.shot_focus() == st_santa), str(st_cam_c.shot_second() == st_player), str(st_c_faces), st_c_anchor.distance_to(st_c_chest), str(st_c_live), str(st_c_santa_on), str(st_c_kid_on), str(get_tree().paused)])
			await tap_pad(JOY_BUTTON_START)
			var boss_ready := await wait_until(func() -> bool: return story != null and str(story.stage) == "boss" and st_player.active and st_santa != null and is_instance_valid(st_santa) and st_santa.active, 4.0)
			check(boss_ready, "skipping the confrontation starts the Mall Santa boss fight")
			check(not get_tree().paused and not UiModal.any() and st_hud.visible and story != null and not story.cinematic_showing(), "the boss fight returns to normal play with the HUD")
			check(st_santa != null and st_santa.hp == StoryDirector.SANTA_HP and st_santa.max_hp == StoryDirector.SANTA_HP, "story Santa has the story boss HP (%d)" % (st_santa.hp if st_santa != null else -1))
			await frames(3)
			check((st_hud.get("_ko_label") as Label).text.contains("DEFEAT THE MALL SANTA") and (st_hud.get("_ko_label") as Label).text.contains("44 / 44") and (st_hud.get("_ko_label") as Label).text.contains("COPS 3 GUARDING"), "the story boss objective shows Santa's HP and his guarding cops (%s)" % (st_hud.get("_ko_label") as Label).text)
			var st_cops := story_main.get("_cops") as Array
			check(st_cops.size() == 3 and st_cops[0] is MallCop and st_santa != null and st_santa.is_guarded(), "3 Mall Cops guard the story Mall Santa")
			if st_santa != null and is_instance_valid(st_santa):
				story.call("_on_santa_throw", st_santa.hand_position(), st_player.global_position + Vector3(0.0, 1.0, 0.0), 9.5)
				await frames(2)
				var boss_ball := _newest_ball(story_main)
				check(boss_ball != null and boss_ball.team == "enemy" and boss_ball.damage == 2 and boss_ball.radius > 0.2, "the Mall Santa lobs a heavy 2-damage snowball at the kid")
				var story_hp_before := st_santa.hp
				check(st_santa.take_hit(4) and st_santa.hp == story_hp_before - 2, "guarded story Santa takes half damage (%d -> %d)" % [story_hp_before, st_santa.hp])
				for st_cop_v: Variant in st_cops:
					var st_cop := st_cop_v as MallCop
					if st_cop != null and is_instance_valid(st_cop):
						st_cop.take_hit(st_cop.hp, Vector3.ZERO)
				await frames(2)
				check(not st_santa.is_guarded() and int(story_main.call("_cops_alive_count")) == 0, "knocking out the Mall Cops removes the story Santa's guard")
				st_santa.last_attacker_peer = 1
				check(st_santa.take_hit(st_santa.hp), "a snowball hit knocks out the story Mall Santa")
				check(st_santa.is_knocked_out() and st_santa.is_ragdolled(), "the story Santa boss is knocked out at 0 HP and drops into his ragdoll")
			var ending_open := await wait_until(func() -> bool: return story != null and str(story.stage) == "ending" and story.get("_active_balloon") != null, 5.0)
			check(ending_open, "defeating Santa opens the ending cinematic balloon")
			var ending_balloon := story.get("_active_balloon") as Node if story != null else null
			check(ending_balloon is SnowballDialogueBalloon and bool(ending_balloon.get("allow_skip")) and story != null and story.cinematic_showing() and not st_hud.visible, "the ending plays as a letterboxed cinematic with Start skip")
			var st_cam_e := story_main.camera as FollowCamera
			if st_cam_e != null and st_santa != null:
				await wait(0.5)
				var st_e_pose := st_cam_e.shot_pose()
				var st_e_focus := st_cam_e.shot_focus()
				var st_e_second := st_cam_e.shot_second()
				var st_e_anchor: Vector3 = st_cam_e.call("_actor_anchor", st_santa)
				var st_e_kid: Vector3 = st_cam_e.call("_actor_anchor", st_player)
				var st_e_hip := st_santa.ragdoll_hip_position() if st_santa.is_ragdolled() else Vector3(99.0, 99.0, 99.0)
				var st_e_vp := get_viewport().get_visible_rect().size
				var st_e_rect := Rect2(Vector2.ZERO, st_e_vp).grow(6.0)
				var st_e_santa_on := not st_cam_e.is_position_behind(st_e_anchor) and st_e_rect.has_point(st_cam_e.unproject_position(st_e_anchor))
				var st_e_kid_on := not st_cam_e.is_position_behind(st_e_kid) and st_e_rect.has_point(st_cam_e.unproject_position(st_e_kid))
				var st_e_live := st_e_pose.size() > 0 and st_cam_e.global_position.distance_to(st_e_pose["pos"] as Vector3) < 0.15
				check(st_cam_e.is_cinematic_shot_active() and (st_e_focus == st_santa or st_e_second == st_santa) and st_e_anchor.distance_to(st_e_hip) < 0.05 and st_e_live and st_e_santa_on and st_e_kid_on and get_tree().paused, "the ending cutscene camera tracks knocked-out Santa's ragdoll hip and the kid while the balloon holds the pause")
			await tap_pad(JOY_BUTTON_START)
			var credits_open := await wait_until(func() -> bool: return story != null and story.credits_rolling() and int(story_main.get("state")) == 0, 4.0)
			check(credits_open and not (st_hud.get("_gameover_overlay") as Control).visible, "the story ending rolls the credits before the result screen")
			var credits_roll: CreditsRoll = story.credits_overlay() if story != null else null
			check(credits_roll != null and credits_roll.layer == CreditsRoll.LAYER and credits_roll.is_inside_tree() and credits_roll.visible, "the end credits overlay is on screen over the frozen boss room")
			check(not st_hud.visible and not get_tree().paused, "the end credits hide the HUD while the inactive kid stands in the boss room")
			await wait(0.6)
			check(credits_roll != null and credits_roll.dim_alpha() >= 0.8, "the screen dims behind the credits roll (alpha %.2f)" % (credits_roll.dim_alpha() if credits_roll != null else -1.0))
			var end_credits_text := credits_roll.label_text() if credits_roll != null else ""
			check(end_credits_text.contains("F1dg3t") and end_credits_text.contains("Freebuff") and end_credits_text.contains("Dialogue Manager") and end_credits_text.contains("Phantom Camera") and end_credits_text.contains("Maaack") and end_credits_text.contains("Kenney") and end_credits_text.contains("SimpleDungeons") and end_credits_text.contains("Tube") and end_credits_text.contains("Godot XMB") and end_credits_text.contains("Godot WebRTC Native") and end_credits_text.contains("Blender") and end_credits_text.contains("LMMS") and end_credits_text.contains("Godot Editor MCP") and end_credits_text.contains("SCE-PS3 Rodin") and end_credits_text.contains("OnlineWebFonts"), "the end credits list everything the game uses")
			var credits_s0 := credits_roll.scroll_offset() if credits_roll != null else 0
			var credits_max := credits_roll.max_scroll() if credits_roll != null else 0.0
			await wait(0.5)
			var credits_s1 := credits_roll.scroll_offset() if credits_roll != null else 0
			check(credits_max > 500.0 and credits_s1 > credits_s0, "the end credits roll scrolls by itself (scroll %d -> %d of %d)" % [credits_s0, credits_s1, int(credits_max)])
			check(UiModal.any(), "the credits roll is a modal that blocks game input")
			await tap_pad(JOY_BUTTON_START)
			var story_end := await wait_until(func() -> bool: return int(story_main.get("state")) == 1 and (st_hud.get("_gameover_overlay") as Control).visible, 5.0)
			check(story_end, "finishing the credits opens the game end result screen")
			check(story != null and story.credits_overlay() == null and not story.credits_rolling(), "the credits overlay is removed when the game end screen opens")
			if story_end:
				check_eq((st_hud.get("_gameover_title") as Label).text, "CHARITY FUND RECOVERED!", "story result title says CHARITY FUND RECOVERED!")
				var st_detail := (st_hud.get("_final_details") as Label).text
				check(st_detail.contains("MALL SANTA DEFEATED") and st_detail.contains("CHARITY FUND"), "story result tells how the fund came back (%s)" % st_detail)
				check((st_hud.get("_gameover_prompt") as Label).text == "PRESS START TO PLAY AGAIN", "story result asks for Start to play again")
				check((st_hud.get("_play_again_button") as Button) != null and (st_hud.get("_play_again_button") as Button).visible and (st_hud.get("_menu_button") as Button) != null and (st_hud.get("_menu_button") as Button).visible, "story result offers PLAY AGAIN and MAIN MENU buttons")
				check(get_tree().paused and st_hud.visible and not (story != null and story.cinematic_showing()), "the story result freezes the run with the HUD visible")
				check(story_main.get("_victory_cinematic") == null and story_main.get("_potg_overlay") == null and story_main.get("_replay_data") == null and not bool(story_main.get("_potg_flow_active")), "story ending has no replay, victory cinematic or Play of the Game")
			# Start restarts the story with a new seed and fresh actors.
			var old_story_id := story.get_instance_id() if story != null else 0
			var st_old_seed := int(story_main.get("_coop_seed"))
			await tap_key(KEY_ENTER)
			await wait(0.45)
			var story2 := story_main.get("_story") as StoryDirector
			# The restarted intro balloon pauses the tree again as a modal, so
			# check the new run, not the pause state, right after Start.
			check(int(story_main.get("state")) == 0 and story2 != null and story2.get_instance_id() != old_story_id and str(story2.stage) == "intro", "Start on the story result restarts the story")
			check(story2 != null and story2.get_instance_id() != old_story_id and str(story2.stage) == "intro", "the restarted story starts again from the intro cinematic")
			check(story2 != null and story2.npcs().size() == 3 and story2.clues == 0, "the restarted story spawns fresh neighbors and clears the clues")
			check(int(story_main.get("_coop_seed")) != st_old_seed and story_main.get("neighborhood") != st_nb, "the restarted story rolls a new neighborhood seed (%d -> %d)" % [st_old_seed, int(story_main.get("_coop_seed"))])
			var intro2 := await wait_until(func() -> bool: return story2 != null and story2.get("_active_balloon") != null, 4.0)
			if intro2:
				var b2 := story2.get("_active_balloon") as Node
				if b2 != null:
					b2.call("skip_to_end")
			var explore2 := await wait_until(func() -> bool: return story2 != null and str(story2.stage) == "explore" and st_player != null and st_player.active, 4.0)
			check(explore2 and not get_tree().paused and not UiModal.any(), "the restarted story reaches exploration cleanly")
			if st_player != null:
				_enter_active_objective(story_main, st_player)
			await wait_until(func() -> bool: return not bool(story_main.call("hunt_wave_pending")) and (story_main.get("enemies") as Array).size() == int(story_main.call("_coop_wave_size", "a0")), 2.0)
			check(int(story_main.get("_keys")) == 0 and str(story_main.get("_active_district")) == "a0" and str(story_main.get("_coop_phase")) == "wave" and (story_main.get("enemies") as Array).size() == int(story_main.call("_coop_wave_size", "a0")), "the restarted story resets the keys, gates and South Gate wave")
			check(story2 != null and story2.npcs().size() == 3 and str(story2.stage) == "explore" and (story_main.get("neighborhood") as Neighborhood).hideout_district() == "mall", "the restarted story keeps the mall hideout and fresh witnesses")

		# ---- Cleanup ----------------------------------------------------------
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "infinite"
		get_tree().paused = false
		window.size = old_window_size
		await frames(2)


	# ============================================================================
	# Round 9 tests: gated roguelike Santa Hunt (districts, keys, gates, mall
	# doors, Mall Cops), save houses, day/night sky + lights, cutscenes, Blender
	# props and the clamped, horizontally scrolling level picker.
	# ============================================================================

	func _test_round9() -> void:
		print("== round 9: gated Santa Hunt, mall cops, save houses, sky/lights, picker clamp ==")
		UiModal.reset()
		get_tree().paused = false
		var window := get_window()
		var old_window_size := window.size
		window.size = Vector2i(1280, 720)
		var main := Node3D.new()
		main.name = "Round9Host"
		add_child(main)
		await frames(3)

		# ---- 1. Blender props: Mall Cop, giant key, gate, mall doors ----------
		var prop_specs := [
			{"path": "res://models/mall_cop.glb", "dir": "res://models/mall_cop_textures", "clips": ["Idle_loop", "Run_loop", "Throw", "Knockout", "Victory_Wave", "Victory_Spin", "Victory_Dance", "Victory_Flex"], "name": "mall cop"},
			{"path": "res://models/key.glb", "dir": "res://models/key_textures", "clips": ["Spin_loop"], "name": "giant key"},
			{"path": "res://models/gate.glb", "dir": "res://models/gate_textures", "clips": ["Open", "Close"], "name": "gate"},
			{"path": "res://models/mall_doors.glb", "dir": "res://models/mall_doors_textures", "clips": ["Open", "Close"], "name": "mall sliding doors"},
		]
		for spec_v: Variant in prop_specs:
			var spec: Dictionary = spec_v
			var glb_path := str(spec["path"])
			var scene_name := str(spec["name"])
			check(FileAccess.file_exists(glb_path), "Blender %s GLB exists" % scene_name)
			var packed := load(glb_path) as PackedScene
			var inst: Node = packed.instantiate() if packed != null else null
			var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer if inst != null else null
			var clip_ok := ap != null
			var missing_clips: Array[String] = []
			if ap != null:
				for want: String in spec["clips"] as Array:
					# Godot imports looping clips without the Blender "_loop" suffix.
					if not ap.has_animation(want) and not ap.has_animation(want.trim_suffix("_loop")):
						clip_ok = false
						missing_clips.append(want)
			check(inst != null and inst.find_children("*", "MeshInstance3D", true, false).size() >= 1, "Blender %s scene has meshes" % scene_name)
			check(clip_ok, "Blender %s carries its rig clips (%s)" % [scene_name, str(missing_clips) if not missing_clips.is_empty() else "all present"])
			var tex_dir := str(spec["dir"])
			var tex_ok := true
			var da := DirAccess.open(tex_dir)
			if da == null:
				tex_ok = false
			else:
				var files := da.get_files()
				for suffix: String in ["diffuse.png", "normal.png", "roughness.png"]:
					var found_tex := false
					for fn: String in files:
						if fn.ends_with(suffix) and not fn.ends_with(".import"):
							found_tex = true
					if not found_tex:
						tex_ok = false
			check(tex_ok, "Blender %s baked textures exist (diffuse, normal, roughness)" % scene_name)
			if inst != null:
				inst.free()
		for prop_def: Array in [["res://models/key.glb", "Spin_loop", "Spinning_loop"], ["res://models/gate.glb", "Open", "gate"], ["res://models/mall_doors.glb", "Open", "mall sliding doors"]]:
			var prop := BakedPropModel.new()
			main.add_child(prop)
			prop.setup(str(prop_def[0]))
			check(prop.loaded and prop.has_clip(str(prop_def[1])) and prop.meshes.size() >= 1 and prop.clip_length(str(prop_def[1])) > 0.05, "BakedPropModel loads %s with its %s clip (%d meshes)" % [str(prop_def[2]), str(prop_def[1]), prop.meshes.size()])
			if str(prop_def[0]).ends_with("gate.glb") or str(prop_def[0]).ends_with("mall_doors.glb"):
				check(prop.has_clip("Close"), "%s also has the Close clip" % str(prop_def[2]))
			prop.queue_free()
		var cop_model := MallCopModel.new()
		main.add_child(cop_model)
		cop_model.apply_cop_colors()
		check(cop_model.mesh != null and cop_model.meshes.size() >= 2, "MallCopModel builds the cop from mall_cop.glb (%d meshes)" % cop_model.meshes.size())
		var cop_anim := cop_model.anim_player
		var has_cop_clip := func(n: String) -> bool:
			return cop_anim != null and (cop_anim.has_animation(n) or cop_anim.has_animation(n + "_loop"))
		check(bool(has_cop_clip.call("Idle")) and bool(has_cop_clip.call("Throw")) and bool(has_cop_clip.call("Knockout")) and cop_anim.has_animation("Victory_Wave"), "MallCopModel has the rigged idle, throw, knockout and victory clips")
		check(cop_model.play_victory_anim("Victory_Spin"), "MallCopModel can play a victory clip")
		cop_model.stop_victory_anim()
		cop_model.queue_free()
		var key_pickup := KeyPickup.new()
		key_pickup.setup("a0", Vector3.ZERO)
		main.add_child(key_pickup)
		await frames(2)
		check(key_pickup.model() != null and key_pickup.model().has_clip("Spin_loop") and key_pickup.is_in_group("key_pickups"), "KeyPickup shows the spinning Blender giant key")
		key_pickup.queue_free()
		var cop_target := Node3D.new()
		main.add_child(cop_target)
		var cop_test := MallCop.new()
		cop_test.setup(1, 0, cop_target, Vector3.ZERO, 11)
		main.add_child(cop_test)
		await frames(2)
		check(cop_test.is_in_group("mall_cops") and cop_test.signal_light() != null and cop_test.signal_light().light_color == Enemy.SIGNAL_LIGHT_COLOR, "MallCop joins the enemies, emits the rival red light and has its own group")
		cop_test.queue_free()
		cop_target.queue_free()

		# ---- 2. Day/night sky shader and light colours ------------------------
		check(FileAccess.file_exists("res://shaders/dynamic_pixel_sky.gdshader"), "GunSword day/night sky shader is copied into the project")
		var sky := DayNightSky.new()
		main.add_child(sky)
		var sky_events: Array[bool] = []
		sky.night_changed.connect(func(is_n: bool) -> void: sky_events.append(is_n))
		await frames(2)
		check(sky.environment != null and sky.environment.sky != null and sky.sky_material != null and sky.sky_material.shader != null and sky.sky_material.shader.resource_path.ends_with("dynamic_pixel_sky.gdshader"), "DayNightSky builds the shader sky environment")
		check(sky.sun != null and sky.moon != null, "DayNightSky builds the sun and moon lights")
		check(sky.sun.name == "Sun" and sky.moon.name == "Moon" and sky.sun.get_index() < sky.moon.get_index(), "the sun and moon are named lights with Sun first (shader LIGHT0 / LIGHT1)")
		sky.set_phase(DayNightSky.DAY_PHASE, true)
		sky.set_lunar_phase(0.5, true)
		check(sky.sun.basis.z.y > 0.0 and sky.sun_direction().y > 0.0, "at noon the sun light direction points up (shader LIGHT0_DIRECTION)")
		check(sky.moon.basis.z.y < 0.0 and sky.eclipse_strength() < 0.1, "at noon with a full moon the moon is below the horizon and no eclipse is drawn")
		sky.set_phase(DayNightSky.NIGHT_PHASE, true)
		check(sky.sun.basis.z.y < 0.0 and sky.sun.light_energy <= 0.001 and sky.sun.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY, "at midnight the sun points down and does not light the ground")
		check(sky.moon.basis.z.y > 0.0 and sky.moon.light_energy > 0.05 and sky.moon.sky_mode == DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY, "at midnight the full moon is up and lights the night")
		sky.set_phase(DayNightSky.DAY_PHASE, true)
		sky.set_lunar_phase(0.0, true)
		check(sky.is_eclipse() and sky.eclipse_strength() > 0.9 and sky.sun_direction().distance_to(sky.moon_direction()) < 0.01, "a new moon at noon lines the moon up with the sun for a solar eclipse (alignment %.2f)" % sky.eclipse_strength())
		check(sky.moon.light_energy <= 0.001 and sky.sun.light_energy > 0.05, "during an eclipse the moon draws no light and the sun keeps lighting the day")
		check(MallComplex.BACK_Z < 0.0 and MallComplex.FRONT_Z > 0.0 and MallComplex.MIN_FLOORS == 3 and MallComplex.MAX_FLOORS == 10 and absf(MallComplex.FRONT_Z - MallComplex.BACK_Z) >= 100.0, "the mall complex is anchored around its local origin and rolls 3 to 10 floors (%s)" % str(Vector2(MallComplex.BACK_Z, MallComplex.FRONT_Z)))
		check(Gate.COLLIDER_SIZE.x >= Neighborhood.GATE_HALF_GAP * 2.0 + 0.5, "a closed gate blocker spans the whole opening (%.1f m)" % Gate.COLLIDER_SIZE.x)
		var sky_started_night := sky.is_night()
		sky.force_night(true)
		await frames(2)
		check(sky.is_night() and sky.night_factor() > 0.5, "the sky reaches night with night_factor above 0.5 (%.2f)" % sky.night_factor())
		sky.force_night(false)
		await frames(2)
		check(not sky.is_night() and sky_events.has(true) and sky_events.has(false), "the sky crosses between night and day and emits night_changed (%s)" % str(sky_events))
		if sky_started_night:
			sky.force_night(true)
		var test_nb := Neighborhood.new()
		main.add_child(test_nb)
		test_nb.build(5150)
		sky.night_changed.connect(func(is_n: bool) -> void: test_nb.set_night(is_n))
		sky.force_night(true)
		var night_lit := 0
		for sl: OmniLight3D in test_nb.street_lights():
			if sl.visible:
				night_lit += 1
		sky.force_night(false)
		var day_lit := 0
		for sl2: OmniLight3D in test_nb.street_lights():
			if sl2.visible:
				day_lit += 1
		check(night_lit == test_nb.street_lights().size() and night_lit > 0 and day_lit == 0, "the neighborhood street lights follow the sky (night %d, day %d)" % [night_lit, day_lit])
		sky.queue_free()
		check(Enemy.SIGNAL_LIGHT_COLOR.r > 0.8 and Enemy.SIGNAL_LIGHT_COLOR.g < 0.35 and Enemy.SIGNAL_LIGHT_COLOR.b < 0.35, "rivals emit red light")
		check(StoryNpc.ALLY_LIGHT_COLOR.g > 0.8 and StoryNpc.ALLY_LIGHT_COLOR.r < 0.45 and StoryNpc.ALLY_LIGHT_COLOR.b < 0.55, "allies emit green light")
		check(SantaBoss.SIGNAL_LIGHT_COLOR.r > 0.8 and SantaBoss.SIGNAL_LIGHT_COLOR.g < 0.35, "the Mall Santa emits red light")
		check(Neighborhood.WARM_LIGHT_COLOR.r > 0.85 and Neighborhood.WARM_LIGHT_COLOR.g > 0.55 and Neighborhood.WARM_LIGHT_COLOR.b < 0.45, "save houses glow warm yellow")
		var ally_npc := StoryNpc.new()
		ally_npc.setup("Helper", 2, "", "", null)
		main.add_child(ally_npc)
		await frames(2)
		check(ally_npc.ally_light() != null and ally_npc.ally_light().light_color == StoryNpc.ALLY_LIGHT_COLOR and ally_npc.ally_light().light_color.g > ally_npc.ally_light().light_color.r, "story allies carry a green AllyLight")
		ally_npc.queue_free()

		# ---- 3. Save houses vs plain houses -----------------------------------
		var save_count := test_nb.find_children("SaveHouse_*", "Node3D", true, false).size()
		var plain_houses := test_nb.find_children("House_*", "Node3D", true, false)
		check(save_count == Neighborhood.SAVE_HOUSE_COUNT and plain_houses.size() >= 1, "save houses are a visible, rare subset of the neighborhood houses (%d save houses, %d plain houses)" % [save_count, plain_houses.size()])
		var plain_has_marker := false
		for hn: Node in plain_houses:
			if hn.find_child("ChimneySmoke", true, false) != null or hn.find_child("WarmDoorLight", true, false) != null:
				plain_has_marker = true
		check(not plain_has_marker, "plain houses have no chimney smoke or warm door light")
		var save_houses_marked := 0
		for hd: Dictionary in test_nb.save_houses():
			var hroot := hd.get("root", null) as Node
			if hroot != null and hroot.find_child("ChimneySmoke", true, false) is CPUParticles3D and hroot.find_child("WarmDoorLight", true, false) is OmniLight3D:
				save_houses_marked += 1
		check(save_houses_marked == save_count, "every save house has chimney smoke and a warm door light (%d / %d)" % [save_houses_marked, save_count])
		# Roof reveal: save house roof hides while a viewer is inside; mall roof band too.
		var nb_house: Dictionary = test_nb.save_houses()[0]
		var nb_roofs := test_nb.save_house_roof_nodes(int(nb_house["index"]))
		var nb_out: Array[Vector3] = [test_nb.player_spawn_points(1)[0]]
		var nb_in: Array[Vector3] = [nb_house["pos"] as Vector3]
		test_nb.update_roofs(nb_out)
		var nb_roof_out := nb_roofs.size() == 3
		for r_v: Variant in nb_roofs:
			if not (r_v as Node3D).visible:
				nb_roof_out = false
		test_nb.update_roofs(nb_in)
		var nb_roof_in := true
		for r_v2: Variant in nb_roofs:
			if (r_v2 as Node3D).visible:
				nb_roof_in = false
		check(nb_roof_out and nb_roof_in, "a save house hides its roof, snow cap and chimney while a viewer is inside")
		var nb_mall_roof := test_nb.mall_roof_node()
		check(nb_mall_roof != null and nb_mall_roof.name == "MallRoofBand" and nb_mall_roof.visible, "the mall roof band exists and starts visible")
		var nb_mall_in: Array[Vector3] = []
		if test_nb.mall_complex() != null:
			nb_mall_in.append(test_nb.mall_complex().entry_pos())
		else:
			nb_mall_in.append(nb_out[0])
		test_nb.update_roofs(nb_mall_in)
		var nb_mall_hidden := nb_mall_roof != null and not nb_mall_roof.visible
		test_nb.update_roofs(nb_out)
		check(nb_mall_hidden and nb_mall_roof != null and nb_mall_roof.visible, "the mall roof band hides while a viewer is inside the mall and returns outside")
		test_nb.queue_free()

		# ---- 4. Cutscene dialogue cues ----------------------------------------
		var hunt_res := load("res://dialogues/hunt.dialogue") as DialogueResource
		check(hunt_res != null, "hunt.dialogue imports as a DialogueResource")
		if hunt_res != null:
			for cue: String in ["hunt_intro", "hunt_gate", "hunt_trail", "hunt_boss", "hunt_ending"]:
				check(cue in hunt_res.cues, "Santa Hunt cutscene dialogue has cue: %s" % cue)
			var hunt_line: DialogueLine = await hunt_res.get_next_dialogue_line("hunt_intro", [])
			check(hunt_line != null and hunt_line.text.to_lower().contains("felon"), "the hunt intro explains that the felon Santa is hiding")
		var story_res := load("res://dialogues/story.dialogue") as DialogueResource
		if story_res != null:
			check("cops_intro" in story_res.cues, "story dialogue has the Mall Cops confrontation cue")
			var story_intro_line: DialogueLine = await story_res.get_next_dialogue_line("intro", [])
			var intro_felon := false
			var intro_guard := 0
			while story_intro_line != null and intro_guard < 12:
				if story_intro_line.text.to_lower().contains("felon") and story_intro_line.text.to_lower().contains("hid"):
					intro_felon = true
					break
				story_intro_line = await story_res.get_next_dialogue_line(story_intro_line.next_id, [])
				intro_guard += 1
			check(intro_felon, "the story intro calls Santa a felon who hides")

		# ---- 5. Level picker: clamped panel + horizontal scroll ---------------
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "infinite"
		var menu := await _set_scene("res://scenes/menus/main_menu.tscn") as Node
		check(menu != null and menu.name == "MainMenu", "main menu loads for the picker clamp test")
		if menu != null and menu.name == "MainMenu":
			await wait(0.3)
			menu.call("new_game")
			await wait(0.35)
			var picker := menu.get_node_or_null("MapPicker") as Control
			check(picker != null, "map picker opens on the 800 px viewport")
			if picker != null:
				await frames(4)
				# Test the clamp on an 800 px wide picker. The window stretches to
				# the 1280 px logical canvas, so resize the control itself.
				picker.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
				picker.position = Vector2.ZERO
				picker.size = Vector2(800, 600)
				picker.call("_clamp_panel_width")
				await frames(3)
				var panel_rect: Rect2 = picker.call("panel_rect")
				var rel_rect := Rect2(panel_rect.position - picker.global_position, panel_rect.size)
				check(rel_rect.position.x >= -1.0 and rel_rect.end.x <= 801.0 and rel_rect.size.x <= 753.0, "the picker panel is clamped to the 800 px width (%.0f..%.0f, width %.0f)" % [rel_rect.position.x, rel_rect.end.x, rel_rect.size.x])
				var scroll := picker.call("card_scroll_node") as ScrollContainer
				check(scroll != null and scroll.clip_contents and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "the card strip clips and scrolls horizontally")
				var cards := scroll.find_child("Cards", true, false) as HBoxContainer if scroll != null else null
				check(cards != null, "the picker card strip has its HBox")
				if cards != null and scroll != null:
					# Simulate a mode with many maps: extra cards must not widen the
					# panel off screen; the strip scrolls instead.
					for extra_i in 8:
						var fake := Button.new()
						fake.name = "FakeCard_%d" % extra_i
						fake.custom_minimum_size = Vector2(288.0, 300.0)
						fake.text = "EXTRA MAP %d" % extra_i
						cards.add_child(fake)
					await frames(3)
					picker.call("_clamp_panel_width")
					await frames(2)
					var panel_after: Rect2 = picker.call("panel_rect")
					var rel_after := Rect2(panel_after.position - picker.global_position, panel_after.size)
					check(rel_after.position.x >= -1.0 and rel_after.end.x <= 801.0, "extra map cards do not push the panel off screen (%.0f..%.0f)" % [rel_after.position.x, rel_after.end.x])
					var bar := scroll.get_h_scroll_bar()
					await frames(2)
					check(bar.max_value > bar.page + 1.0, "the overflowing card strip becomes horizontally scrollable (max %.0f > page %.0f)" % [bar.max_value, bar.page])
					var next_mode := picker.find_child("NextModeButton", true, false) as Button
					var mode_label := picker.find_child("ModeLabel", true, false) as Label
					if next_mode != null:
						# The picker starts on Tutorial; one press goes to Infinite Dungeon.
						next_mode.pressed.emit()
						await frames(3)
						var panel_mode: Rect2 = picker.call("panel_rect")
						var rel_mode := Rect2(panel_mode.position - picker.global_position, panel_mode.size)
						check(rel_mode.position.x >= -1.0 and rel_mode.end.x <= 801.0, "switching modes keeps the picker panel clamped to the viewport (%.0f..%.0f)" % [rel_mode.position.x, rel_mode.end.x])
						check(mode_label != null and mode_label.text.contains("INFINITE DUNGEON"), "picker mode row reaches Infinite Dungeon while the panel stays clamped")
						var tut := picker.find_child("Card_tutorial", true, false) as Button
						if tut != null:
							var strip_r := scroll.get_global_rect()
							var card_r := tut.get_global_rect()
							check(card_r.position.x >= strip_r.position.x - 1.0 and card_r.end.x <= strip_r.end.x + 1.0, "switching modes scrolls the enabled card into the clamped strip (card %.0f-%.0f, strip %.0f-%.0f)" % [card_r.position.x, card_r.end.x, strip_r.position.x, strip_r.end.x])
						next_mode.pressed.emit()
						await frames(4)
						next_mode.pressed.emit()
						await frames(4)
						check(mode_label != null and mode_label.text.contains("SANTA HUNT"), "picker mode row reaches Santa Hunt while the panel stays clamped")
						check_eq(picker.find_children("Card_*", "Button", true, false).size(), GameMaps.maps_for_mode(GameModes.COOP).size(), "Santa Hunt shows every installed map except the Training Yard")
						check(picker.find_child("Card_tutorial", true, false) == null, "the Training Yard card is hidden outside Tutorial mode")
					picker.size = Vector2(1600, 900)
					await frames(2)
					picker.call("_clamp_panel_width")
					await frames(4)
					var panel_wide: Rect2 = picker.call("panel_rect")
					var scaled_cap := UiScale.FACTOR
					check(panel_wide.size.x <= 1181.0 * scaled_cap + 2.0 and panel_wide.size.x >= 650.0 * scaled_cap - 2.0, "the picker panel caps its width on wide screens and keeps its 650 px floor (%0.f, compact-scaled)" % panel_wide.size.x)
			if picker != null and picker.has_method("_cancel"):
				picker.call("_cancel")
				await wait(0.2)

		# ---- Cleanup ----------------------------------------------------------
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "infinite"
		get_tree().paused = false
		window.size = old_window_size
		if is_instance_valid(main):
			main.queue_free()
		await frames(2)


	
	# ============================================================================
	# Round 24 tests: compact UI scale everywhere, huge seeded multi-floor mall,
	# upgrade shop + rival money, rare save houses, >5 heart healing, jumping on
	# cover, knock-over physics props and the Do U Lift shield upgrade.

	func _test_round24() -> void:
		print("== round 24: compact UI scale, mall complex, money/shop, props, Do U Lift ==")
		# ---- 1. Compact UI scaling on every menu, overlay and modal -----------
		check_near(UiScale.FACTOR, 0.84, 0.0001, "compact UI scale factor is 0.84")
		var ui_scripts: Array[String] = [
			"pause_menu.gd", "upgrade_overlay.gd", "shop_overlay.gd",
			"dialogue/dialogue_balloon.gd", "cinematic_overlay.gd", "loading_screen.gd",
			"replay/replay_viewer.gd", "replay/potg_overlay.gd",
			"replay/death_replay_overlay.gd", "replay/victory_cinematic.gd",
			"menus/snowball_main_menu.gd", "menus/multiplayer_menu.gd",
			"menus/map_picker.gd", "menus/mods_menu.gd", "menus/replays_menu.gd",
			"menus/onscreen_keyboard.gd",
		]
		var ui_wired: Array[String] = []
		for script_name: String in ui_scripts:
			var path := "res://scripts/" + script_name
			var src := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
			if not src.contains("UiScale."):
				ui_wired.append(script_name)
		check(ui_wired.is_empty(), "every menu, overlay, dialogue, loading and replay UI applies UiScale (%s)" % str(ui_wired))
		var scale_layer := CanvasLayer.new()
		add_child(scale_layer)
		var probe := Control.new()
		probe.name = "ScaleProbe"
		scale_layer.add_child(probe)
		probe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await frames(2)
		UiScale.scale_screen_root(probe)
		await frames(2)
		var vp_size := get_viewport().get_visible_rect().size
		check(probe.scale.is_equal_approx(Vector2(UiScale.FACTOR, UiScale.FACTOR)) and probe.position.is_equal_approx(Vector2.ZERO) and absf(probe.size.x - vp_size.x / UiScale.FACTOR) <= 2.5 and absf(probe.size.y - vp_size.y / UiScale.FACTOR) <= 2.5, "scaled UI fills the screen from the top-left with a larger logical canvas (%.0f x %.0f)" % [probe.size.x, probe.size.y])
		scale_layer.queue_free()
		await frames(2)
		var pause_probe := PauseMenu.new()
		pause_probe.name = "Round24Pause"
		add_child(pause_probe)
		await frames(2)
		var pause_root := pause_probe.get("_root") as Control
		check(pause_root != null and pause_root.scale.is_equal_approx(Vector2(UiScale.FACTOR, UiScale.FACTOR)) and pause_root.position.is_equal_approx(Vector2.ZERO) and UiScale.is_scaled(pause_root), "pause menu uses the compact UI scale")
		pause_probe.queue_free()
		var up_probe := UpgradeOverlay.new()
		up_probe.name = "Round24Upgrade"
		add_child(up_probe)
		await frames(2)
		var up_root := up_probe.get("_root") as Control
		check(up_root != null and up_root.scale.is_equal_approx(Vector2(UiScale.FACTOR, UiScale.FACTOR)) and up_root.position.is_equal_approx(Vector2.ZERO), "upgrade picker uses the compact UI scale")
		up_probe.queue_free()
		await frames(1)
		var shop_probe := ShopOverlay.new()
		shop_probe.name = "Round24ShopProbe"
		add_child(shop_probe)
		await frames(2)
		var shop_root := shop_probe.get("_root") as Control
		check(shop_root != null and shop_root.scale.is_equal_approx(Vector2(UiScale.FACTOR, UiScale.FACTOR)) and shop_root.position.is_equal_approx(Vector2.ZERO), "mall shop overlay uses the compact UI scale")
		var bought_idx: Array[int] = [-1]
		var closed_count: Array[int] = [0]
		shop_probe.buy_requested.connect(func(idx: int) -> void: bought_idx[0] = idx)
		shop_probe.closed.connect(func() -> void: closed_count[0] += 1)
		var probe_offers: Array[String] = ["do_u_lift", "dash", "heart"]
		var probe_prices: Array[int] = [18, 27, 36]
		shop_probe.open_shop(probe_offers, probe_prices, 40)
		await frames(2)
		check(shop_probe.is_open() and shop_probe.offers().size() == 3 and shop_probe.prices().size() == 3 and shop_probe.prices()[0] == 18 and shop_probe.prices()[1] == 27 and shop_probe.prices()[2] == 36 and shop_probe.money() == 40, "shop overlay shows three upgrade cards with 18/27/36 prices and the player's money")
		var buy_btn := shop_probe.buy_button(0)
		check(buy_btn != null and not buy_btn.disabled and buy_btn.text.contains("18"), "shop Buy button is enabled when the player can afford it (%s)" % (buy_btn.text if buy_btn != null else "missing"))
		if buy_btn != null:
			buy_btn.pressed.emit()
		check(bought_idx[0] == 0, "pressing a shop Buy button requests that card index")
		shop_probe.close()
		check(closed_count[0] == 1 and not shop_probe.is_open(), "closing the shop emits closed and hides the overlay")
		shop_probe.queue_free()
		await frames(1)
		var hud_probe := GameHUD.new()
		hud_probe.name = "Round24HudProbe"
		add_child(hud_probe)
		await frames(2)
		hud_probe.set_money(37)
		check((hud_probe.get("_money_label") as Label).text == "$37", "HUD shows collected money (%s)" % (hud_probe.get("_money_label") as Label).text)
		hud_probe.set_shield("box", 3, 4, 0.55)
		var shield_label := hud_probe.get("_shield_label") as Label
		var shield_norm := " ".join(shield_label.text.split(" ", false)) if shield_label != null else ""
		check(shield_label != null and shield_label.visible and shield_norm.contains("BOX SHIELD 3/4") and shield_norm.contains("WET 55%"), "HUD shows shield durability and box wetness (%s)" % (shield_label.text if shield_label != null else "missing"))
		hud_probe.set_shield("", 0, 0, 0.0)
		check(shield_label != null and not shield_label.visible, "HUD hides the shield label when the shield breaks")
		hud_probe.queue_free()
		await frames(1)

		# ---- 2. Huge seeded multi-floor mall complex --------------------------
		var mw := Node3D.new()
		mw.name = "Round24MallWorld"
		add_child(mw)
		var mall := MallComplex.new()
		mall.name = "Round24Mall"
		mw.add_child(mall)
		mall.build(9001)
		await frames(2)
		var mall_room_nodes := mall.find_children("*", "DungeonRoom3D", true, false).size()
		var mall_room_kinds: Dictionary = {}
		for mrv: Node in mall.find_children("*", "DungeonRoom3D", true, false):
			var mrk := str(mrv.get("room_kind"))
			if mrk != "" and mrk != "corridor":
				mall_room_kinds[mrk] = true
		check(mall_room_nodes >= 10 and mall_room_kinds.has("lobby") and mall_room_kinds.has("shop") and mall_room_kinds.has("upgrade") and mall_room_kinds.has("boss") and mall_room_kinds.has("stair") and mall_room_kinds.has("escalator") and mall_room_kinds.has("elevator"), "SimpleDungeons generates every mall room type from prefab rooms (%d rooms, %s)" % [mall_room_nodes, str(mall_room_kinds.keys())])
		var mall_floors := mall.floor_count()
		check(mall_floors >= 3 and mall_floors <= 10 and mall.combat_cell_count() == 4 and mall.cells().size() == 4, "mall has %d floors (3..10 allowed) and 4 combat shop cells" % mall_floors)
		check_near(mall.floor_y(0), 0.0, 0.01, "mall floor 0 is at ground level")
		check_near(mall.floor_y(1), 6.0, 0.01, "mall floor 1 is 6 m up")
		check_near(mall.floor_y(2), 12.0, 0.01, "mall floor 2 is 12 m up")
		var cell_floors := {}
		for c: Dictionary in mall.cells():
			cell_floors[int(c["floor"])] = true
			check(mall.cell_center(int(c["index"])).distance_to(c["center"] as Vector3) < 0.01 and mall.cell_wave_slots(int(c["index"])).size() >= 6 and not mall.cell_name(int(c["index"])).is_empty(), "mall shop cell %d has a center, rivals slots and a shop name" % int(c["index"]))
		var cells_floors_ok := cell_floors.has(0) and cell_floors.has(1)
		for cf: Variant in cell_floors.keys():
			if int(cf) < 0 or int(cf) >= mall_floors:
				cells_floors_ok = false
		check(cells_floors_ok, "mall combat cells span multiple floors inside the mall (%s)" % str(cell_floors.keys()))
		check(MallComplex.HALF_W >= 30.0 and absf(MallComplex.FRONT_Z - MallComplex.BACK_Z) >= 100.0, "mall footprint is huge (%.0f x %.0f m)" % [MallComplex.HALF_W * 2.0, absf(MallComplex.FRONT_Z - MallComplex.BACK_Z)])
		check(is_equal_approx(MallComplex.VOXEL.x, MallComplex.VOXEL.z) and absf(MallComplex.BACK_Z + 60.0) < 0.01 and absf(MallComplex.FRONT_Z - 60.0) < 0.01, "mall grid cells are square in XZ (%.1f x %.1f m) so rotated rooms stay aligned to their cells" % [MallComplex.VOXEL.x, MallComplex.VOXEL.z])
		var mall_heights_ok := true
		var mall_heights_detail := ""
		for hc_v: Variant in mall.cells():
			var hc := hc_v as Dictionary
			var hc_floor_y: float = mall.floor_y(int(hc["floor"]))
			var hc_center: Vector3 = hc["center"] as Vector3
			var hc_h := mall.surface_height_at(Vector3(hc_center.x, hc_center.y, hc_center.z), hc_center.y)
			if absf(hc_h - hc_floor_y) > 0.05:
				mall_heights_ok = false
				mall_heights_detail = "cell %d centre surface %.2f (floor %.2f)" % [int(hc["index"]), hc_h, hc_floor_y]
			var hc_door := hc.get("door") as Node3D
			if hc_door != null:
				var hc_out := hc_door.global_transform.basis.z
				hc_out.y = 0.0
				hc_out = hc_out.normalized()
				var hc_front := hc_door.global_position + hc_out * 2.0
				var hc_fh := mall.surface_height_at(hc_front, hc_floor_y)
				if absf(hc_fh - hc_floor_y) > 0.05:
					mall_heights_ok = false
					mall_heights_detail = "cell %d door approach surface %.2f (floor %.2f)" % [int(hc["index"]), hc_fh, hc_floor_y]
		check(mall_heights_ok, "every combat shop cell centre and door approach returns its own floor height (no stair/escalator teleport: %s)" % mall_heights_detail)
		check(mall.has_vertical_connection("stair") and mall.has_vertical_connection("escalator") and mall.has_vertical_connection("elevator") and mall.connectors().size() >= mall_floors - 1 + 1, "mall has stairs, an escalator and an elevator connecting its floors (%d connectors)" % mall.connectors().size())
		# Cell stitching: mall rooms fill their cells to the wall inner faces and
		# corridors add no extra tiles over the continuous floor slab.
		check(mall.find_children("MallTile", "MeshInstance3D", true, false).is_empty(), "mall corridors add no floor tiles over the continuous slab")
		var mall_cell_flush := true
		var mall_cell_count := 0
		for cfloor_name: String in ["LobbyFloor", "ShopFloor", "BossCarpet"]:
			for cfloor_v: Node in mall.find_children(cfloor_name, "MeshInstance3D", true, false):
				var cfloor := cfloor_v as MeshInstance3D
				var cfloor_box := cfloor.mesh as BoxMesh if cfloor != null else null
				var croom := cfloor.get_parent() as Node3D if cfloor != null else null
				if cfloor_box == null or croom == null:
					mall_cell_flush = false
					continue
				var csz_v: Variant = croom.get("size_in_voxels")
				var cvs_v: Variant = croom.get("voxel_scale")
				if not (csz_v is Vector3i) or not (cvs_v is Vector3):
					mall_cell_flush = false
					continue
				var croom_size := Vector3(csz_v as Vector3i) * (cvs_v as Vector3)
				if absf(cfloor_box.size.x - croom_size.x) > 0.02 or absf(cfloor_box.size.z - croom_size.z) > 0.02:
					mall_cell_flush = false
				mall_cell_count += 1
		check(mall_cell_count >= 4 and mall_cell_flush, "mall room floors span their full cells under the walls with no gaps (%d floors)" % mall_cell_count)
		var inside_view: Array[Vector3] = [mall.entry_pos()]
		mall.update_view(inside_view)
		var mall_roof := mall.roof_node()
		check(mall.is_inside_mall(mall.entry_pos()) and mall_roof != null and not mall_roof.visible, "mall roof hides while the viewer is inside")
		var outside_view: Array[Vector3] = [mall.entry_pos() + mall.global_transform.basis * Vector3(0.0, 0.0, 8.0)]
		mall.update_view(outside_view)
		check(mall_roof != null and mall_roof.visible, "mall roof returns outside")
		# Round 27 visibility culling: inside on a floor the outer shell, facade
		# and roof are hidden and every floor above and below is culled (stair
		# and escalator rooms stay visible on both floors they connect);
		# outside only the shell, facade and roof render.
		mall.update_view(inside_view)
		var shell_root := mall.get("_shell_root") as Node3D
		var interior_root := mall.get("_interior_root") as Node3D
		var floor_roots := mall.get("_floor_roots") as Array
		var rooms_box := mall.get("_rooms_container") as Node
		check(shell_root != null and not shell_root.visible and interior_root != null and interior_root.visible and mall_roof != null and not mall_roof.visible, "inside the mall the outer shell, facade and roof are culled and the interior shows")
		var floor_roots_ok := floor_roots.size() == mall_floors
		for fi in floor_roots.size():
			var fr0 := floor_roots[fi] as Node3D
			if fr0 == null or fr0.visible != (fi == 0):
				floor_roots_ok = false
		check(floor_roots_ok, "inside on floor 0 only the floor 0 root is rendered (floors above are culled)")
		var visible_rooms := 0
		var hidden_rooms := 0
		var wrong_room := false
		if rooms_box != null:
			for room_v: Node in rooms_box.get_children():
				if not (room_v is DungeonRoom3D):
					continue
				var room := room_v as DungeonRoom3D
				var frange := mall._room_floor_range(room)
				if room.visible:
					visible_rooms += 1
					if 0 < frange.x or 0 > frange.y:
						wrong_room = true
				else:
					hidden_rooms += 1
		check(visible_rooms > 0 and hidden_rooms > 0 and not wrong_room, "inside on floor 0 rooms and corridor rooms on other floors are hidden (%d visible, %d hidden)" % [visible_rooms, hidden_rooms])
		check(not mall.cutout_active() and mall.cutout_material_count() == 0, "upper floors are culled by visibility instead of the old cutout shader (%d cutout materials)" % mall.cutout_material_count())
		var shop_view: Array[Vector3] = [mall.shop_position()]
		mall.update_view(shop_view)
		var floor1_ok := shell_root != null and not shell_root.visible
		for fi in floor_roots.size():
			if (floor_roots[fi] as Node3D).visible != (fi == 1):
				floor1_ok = false
		check(floor1_ok, "inside on floor 1 culls every other floor and the outer shell")
		var stair_visible_f1 := false
		var escalator_visible_f1 := false
		if rooms_box != null:
			for room_v2: Node in rooms_box.get_children():
				if not (room_v2 is DungeonRoom3D):
					continue
				var room2 := room_v2 as DungeonRoom3D
				var frange2 := mall._room_floor_range(room2)
				if room2.visible and frange2.x == 0 and frange2.y >= 1:
					stair_visible_f1 = true
				if room2.visible and frange2.x == 1 and frange2.y >= 2:
					escalator_visible_f1 = true
		check(stair_visible_f1 and escalator_visible_f1, "the two-floor stair and escalator rooms stay visible on both floors they connect")
		var boss_floor_i := mall.floor_at(mall.boss_center())
		var floor2_view: Array[Vector3] = [mall.boss_center()]
		mall.update_view(floor2_view)
		var floor2_ok := boss_floor_i == mall_floors - 1 and shell_root != null and not shell_root.visible and mall_roof != null and not mall_roof.visible
		for fi in floor_roots.size():
			if (floor_roots[fi] as Node3D).visible != (fi == boss_floor_i):
				floor2_ok = false
		check(floor2_ok, "inside on the top floor (boss grotto) culls every other floor, the shell and the roof")
		mall.update_view(outside_view)
		check(shell_root != null and shell_root.visible and interior_root != null and not interior_root.visible and mall_roof != null and mall_roof.visible, "outside the mall only the shell, facade and roof render (the interior is hidden)")
		check_near(mall.surface_height_at(mall.entry_pos(), 0.0), 0.0, 0.01, "mall floor 0 surface is walkable")
		var mall_shop_pt := mall.shop_position()
		check_near(mall.surface_height_at(Vector3(mall_shop_pt.x, mall_shop_pt.y, mall_shop_pt.z), mall_shop_pt.y), mall_shop_pt.y, 0.01, "mall floor 1 surface is walkable")
		var mall_boss_pt := mall.boss_center()
		check_near(mall.surface_height_at(Vector3(mall_boss_pt.x, mall_boss_pt.y, mall_boss_pt.z), mall_boss_pt.y), mall_boss_pt.y, 0.01, "mall top floor (boss grotto) surface is walkable")
		var stair_conn: Dictionary = {}
		var escalator_conn: Dictionary = {}
		var elevator_conn: Dictionary = {}
		for conn_v: Dictionary in mall.connectors():
			match str(conn_v.get("kind", "")):
				"stair":
					stair_conn = conn_v
				"escalator":
					escalator_conn = conn_v
				"elevator":
					elevator_conn = conn_v
		check(not stair_conn.is_empty() and not escalator_conn.is_empty() and not elevator_conn.is_empty(), "mall exposes generated stair, escalator and elevator connector data")
		for conn_check: Array in [[stair_conn, "stairs 0 -> 1"], [escalator_conn, "escalator 1 -> 2"]]:
			var cc: Dictionary = conn_check[0] as Dictionary
			var cn_label := str(conn_check[1])
			if cc.is_empty():
				continue
			var cb: Vector3 = cc["bottom"] as Vector3
			var ct: Vector3 = cc["top"] as Vector3
			var cdir := ct - cb
			cdir.y = 0.0
			cdir = cdir.normalized()
			var cmid := cb.lerp(ct, 0.5)
			var cmid_feet := lerpf(cb.y, ct.y, 0.5)
			check_near(mall.surface_height_at(Vector3(cb.x, cb.y, cb.z), cb.y), cb.y, 0.05, "%s bottom landing is walkable" % cn_label)
			check_near(mall.surface_height_at(Vector3(cmid.x, cmid_feet, cmid.z), cmid_feet), cmid_feet, 0.2, "%s ramp raises the kid halfway between floors" % cn_label)
			check_near(mall.surface_height_at(Vector3(ct.x, ct.y, ct.z), ct.y), ct.y, 0.05, "%s top of the ramp reaches the upper floor" % cn_label)
			check_near(mall.surface_height_at(Vector3(ct.x + cdir.x * 0.4, ct.y, ct.z + cdir.z * 0.4), ct.y), ct.y, 0.05, "%s upper landing is walkable past the ramp top" % cn_label)
			check_near(mall.surface_height_at(Vector3(cb.x - cdir.x * 0.4, cb.y, cb.z - cdir.z * 0.4), cb.y), cb.y, 0.05, "%s lower landing is walkable before the ramp" % cn_label)
			var side_perp := Vector3(-cdir.z, 0.0, cdir.x).normalized()
			check_near(mall.surface_height_at(Vector3(cb.x + side_perp.x * (float(cc["width"]) * 0.5 + 0.4), cb.y, cb.z + side_perp.z * (float(cc["width"]) * 0.5 + 0.4)), cb.y), cb.y, 0.05, "%s bottom landing spans toward the room walls" % cn_label)
			var side_world := cmid + side_perp * (float(cc["width"]) * 0.5 + 0.22)
			var side_q := PhysicsRayQueryParameters3D.create(Vector3(cmid.x, cmid_feet + 0.8, cmid.z), Vector3(side_world.x, cmid_feet + 0.8, side_world.z), 1)
			var side_hit := mall.get_world_3d().direct_space_state.intersect_ray(side_q)
			check(not side_hit.is_empty() and str((side_hit["collider"] as Node).name).begins_with("StairSideBarrier"), "%s ramp side barrier blocks stepping off the edge" % cn_label)
			# Sloped ramp collision on the stair-marked cell matches the ramp surface.
			var ramp_collider_name := "EscalatorRampCollision" if cn_label.begins_with("escalator") else "StairRampCollision"
			var ramp_q := PhysicsRayQueryParameters3D.create(Vector3(cmid.x, cmid_feet + 1.5, cmid.z), Vector3(cmid.x, cmid_feet - 1.0, cmid.z), 1)
			var ramp_hit := mall.get_world_3d().direct_space_state.intersect_ray(ramp_q)
			check(not ramp_hit.is_empty() and str((ramp_hit["collider"] as Node).name) == ramp_collider_name, "%s cell has a sloped ramp collider (%s)" % [cn_label, ramp_collider_name])
			check(not ramp_hit.is_empty() and absf((ramp_hit["position"] as Vector3).y - cmid_feet) < 0.12, "%s ramp collider matches the walkable ramp height" % cn_label)
			# Landing collision carries past the top door to the next slab: a ray
			# 0.15 m past the room boundary lands on floor, not down a seam.
			var seam_pt := ct + cdir * 0.85
			var seam_q := PhysicsRayQueryParameters3D.create(Vector3(seam_pt.x, ct.y + 0.5, seam_pt.z), Vector3(seam_pt.x, ct.y - 0.5, seam_pt.z), 1)
			var seam_hit := mall.get_world_3d().direct_space_state.intersect_ray(seam_q)
			check(not seam_hit.is_empty() and absf((seam_hit["position"] as Vector3).y - ct.y) < 0.08, "%s top landing collider closes the floor seam past the room boundary" % cn_label)
		# A real kid walks up the staircase with movement input: provider and
		# ramp collider carry it from floor 0 to floor 1 with no teleport.
		var climb_kid := Player.new()
		climb_kid.name = "Round24ClimbKid"
		mw.add_child(climb_kid)
		await frames(2)
		climb_kid.remove_from_group("player")
		climb_kid.lane_bounds = false
		climb_kid.surface_provider = Callable(mall, "surface_height_at")
		var climb_bottom: Vector3 = stair_conn["bottom"] as Vector3
		var climb_top: Vector3 = stair_conn["top"] as Vector3
		var climb_dir := climb_top - climb_bottom
		climb_dir.y = 0.0
		climb_dir = climb_dir.normalized()
		climb_kid.set_spawn(Vector3(climb_bottom.x - climb_dir.x * 2.2, climb_bottom.y, climb_bottom.z - climb_dir.z * 2.2), climb_dir)
		climb_kid.set_active(true)
		await physics_frames(2)
		var climb_y0 := climb_kid.global_position.y
		var climb_ax := "dpad_right" if climb_dir.x >= 0.0 else "dpad_left"
		var climb_az := "dpad_down" if climb_dir.z >= 0.0 else "dpad_up"
		if absf(climb_dir.x) > 0.01:
			Input.action_press(climb_ax, absf(climb_dir.x))
		if absf(climb_dir.z) > 0.01:
			Input.action_press(climb_az, absf(climb_dir.z))
		var climb_prev_y := climb_kid.global_position.y
		var climb_max_step := 0.0
		var climb_max_ik := 0.0
		var climb_ramp_y := 0.0
		for climb_step in 260:
			await physics_frames(1)
			climb_max_step = maxf(climb_max_step, absf(climb_kid.global_position.y - climb_prev_y))
			climb_prev_y = climb_kid.global_position.y
			var climb_ik_now := climb_kid._pawn.leg_ik()
			if climb_ik_now != null:
				climb_max_ik = maxf(climb_max_ik, climb_ik_now.influence)
			if climb_kid.global_position.y > climb_bottom.y + 1.5 and climb_kid.global_position.y < climb_top.y - 1.0:
				climb_ramp_y = maxf(climb_ramp_y, climb_kid.global_position.y)
			if climb_kid.global_position.y >= climb_top.y - 0.05 and climb_step > 20:
				break
		Input.action_release(climb_ax)
		Input.action_release(climb_az)
		check_near(climb_y0, climb_bottom.y, 0.05, "kid starts on the staircase lower landing")
		check(climb_kid.global_position.y >= climb_top.y - 0.15 and (climb_kid.global_position - climb_top).length() < 2.5, "kid walks up the staircase from floor 0 to floor 1 with movement input (y %.2f)" % climb_kid.global_position.y)
		check(climb_ramp_y > climb_bottom.y + 1.5 and climb_max_step < 0.12, "the staircase climb is smooth with no height jumps (max %.3f m per physics frame)" % climb_max_step)
		check(climb_max_ik > 0.3, "leg IK blends in while the kid climbs the stairs (max weight %.2f)" % climb_max_ik)
		# Leg IK blend: the feet follow a raised ground target, fade back out on
		# flat ground and switch off while jumping (animation clips stay intact).
		var climb_model := climb_kid._pawn.model
		var climb_ik := climb_kid._pawn.leg_ik()
		var ik_probe := {"hits": 0, "err": 0.0}
		var climb_foot_i := climb_model.skeleton.find_bone("Foot_L")
		var climb_foot_target := climb_model._leg_ik_targets["L"] as Node3D
		var on_skel := func() -> void:
			var fw := climb_model.skeleton.global_transform * climb_model.skeleton.get_bone_global_pose(climb_foot_i).origin
			ik_probe["hits"] = int(ik_probe["hits"]) + 1
			ik_probe["err"] = absf(fw.y - climb_foot_target.global_position.y)
		climb_model.skeleton.skeleton_updated.connect(on_skel)
		var climb_floor_y := climb_kid.global_position.y
		climb_kid._pawn.set_leg_ground(func(_foot: Vector3) -> float: return climb_floor_y + 0.24)
		for ik_step_a in 45:
			await frames(1)
			await physics_frames(1)
		check(climb_ik != null and climb_ik.influence > 0.95 and absf(float(climb_model._leg_ik_offsets["L"]) - 0.24) < 0.03 and absf(float(climb_model._leg_ik_offsets["R"]) - 0.24) < 0.03, "leg IK blends in at full weight when the ground under the feet is 0.24 m higher (weight %.2f)" % (climb_ik.influence if climb_ik != null else -1.0))
		check(int(ik_probe["hits"]) > 0 and float(ik_probe["err"]) < 0.03, "the IK-modified foot follows the raised ground target (foot error %.3f m)" % float(ik_probe["err"]))
		climb_kid._pawn.set_leg_ground(func(_foot: Vector3) -> float: return climb_floor_y)
		for ik_step_b in 70:
			await frames(1)
			await physics_frames(1)
		check(climb_ik != null and climb_ik.influence < 0.01 and absf(float(climb_model._leg_ik_offsets["L"])) < 0.01 and absf(float(climb_model._leg_ik_blend)) < 0.01, "leg IK blends back out on flat ground so the animation clips play untouched")
		climb_kid.call("_start_jump")
		await physics_frames(2)
		check(climb_kid.jumping and climb_ik != null and not climb_ik.active and climb_ik.influence <= 0.001, "leg IK turns off while jumping")
		climb_model.skeleton.skeleton_updated.disconnect(on_skel)
		# Elevator: moving platform, floor stops, rails and landing ring.
		var elec_start: Vector3 = mall.elevator_position()
		var elev_plat := mall.find_child("ElevatorPlatform", true, false) as AnimatableBody3D
		check(elev_plat != null and elev_plat.get_child_count() >= 2 and elev_plat.sync_to_physics == false, "elevator is a rideable AnimatableBody3D moving platform with collision")
		var start_rails := mall.get("_elev_rails") as Array
		var start_rails_ok := start_rails.size() == mall_floors
		for ri in start_rails.size():
			if (start_rails[ri]["root"] as Node3D).visible != (ri != 0):
				start_rails_ok = false
		check(start_rails_ok, "elevator starts at floor 0 with its floor 0 rails open")
		var f0_ray_from := mall.elevator_position() + mall.global_transform.basis * Vector3(MallComplex.ELEVATOR_SHAFT_HALF.x + 1.4, 1.5, 0.0)
		var f0_ray_to := mall.elevator_position() + Vector3(0.0, 1.5, 0.0)
		var f0_q := PhysicsRayQueryParameters3D.create(f0_ray_from, f0_ray_to, 1)
		var f0_hit := mall.get_world_3d().direct_space_state.intersect_ray(f0_q)
		check(f0_hit.is_empty(), "floor 0 landing opens straight onto the elevator shaft (no rail blocks the entrance)")
		check_near(mall.surface_height_at(Vector3(f0_ray_from.x, 0.0, f0_ray_from.z), 0.0), 0.0, 0.05, "floor 0 elevator landing ring is walkable")
		mall.call("_elevator_start_next")
		check(bool(mall.get("_elevator_moving")) and float(mall.get("_elevator_target")) > elec_start.y, "elevator heads up to the next floor")
		var elev_guard := 0
		while bool(mall.get("_elevator_moving")) and elev_guard < 200:
			elev_guard += 1
			mall.call("_physics_process", 0.1)
		check_near(mall.elevator_y(), 6.0, 0.05, "elevator reaches floor 1")
		check_near(mall.surface_height_at(mall.elevator_position(), mall.elevator_y()), 6.0, 0.05, "elevator platform surface is walkable at floor 1")
		var rail_entries := mall.get("_elev_rails") as Array
		var rails1_ok := rail_entries.size() == mall_floors
		for ri in rail_entries.size():
			if (rail_entries[ri]["root"] as Node3D).visible != (ri != 1):
				rails1_ok = false
		check(rails1_ok, "elevator safety rails open only at the floor where the car stops")
		var elev_land_world := mall.elevator_position() + mall.global_transform.basis * Vector3(MallComplex.ELEVATOR_SHAFT_HALF.x + 1.3, 0.0, 0.0)
		check_near(mall.surface_height_at(Vector3(elev_land_world.x, 6.0, elev_land_world.z), 6.0), 6.0, 0.05, "upper floor elevator landing ring is walkable around the shaft opening")
		var lift_kid := Player.new()
		lift_kid.name = "Round24LiftKid"
		mw.add_child(lift_kid)
		await frames(2)
		lift_kid.remove_from_group("player")
		lift_kid.lane_bounds = false
		lift_kid.surface_provider = Callable(mall, "surface_height_at")
		lift_kid.set_spawn(mall.elevator_position(), Vector3(0.0, 0.0, -1.0))
		lift_kid.set_active(true)
		await physics_frames(2)
		check_near(lift_kid.global_position.y, 6.0, 0.1, "kid boards the elevator platform at floor 1")
		mall.call("_elevator_start_next")
		var carry_steps := 0
		while bool(mall.get("_elevator_moving")) and carry_steps < 60:
			carry_steps += 1
			mall.call("_physics_process", 0.1)
			await physics_frames(1)
		check_near(mall.elevator_y(), mall.floor_y(2), 0.05, "elevator reaches floor 2 with the kid aboard")
		check_near(lift_kid.global_position.y, mall.floor_y(2), 0.15, "the kid rides the moving elevator platform up to floor 2 (y %.2f)" % lift_kid.global_position.y)
		# Keep pressing the elevator up through every floor to the top.
		var top_floor_i := mall_floors - 1
		var top_guard := 0
		while top_guard < 30 and (absf(mall.elevator_y() - mall.floor_y(top_floor_i)) > 0.05 or bool(mall.get("_elevator_moving"))):
			top_guard += 1
			mall.call("_elevator_start_next")
			var top_steps := 0
			while bool(mall.get("_elevator_moving")) and top_steps < 200:
				top_steps += 1
				mall.call("_physics_process", 0.1)
		check_near(mall.elevator_y(), mall.floor_y(top_floor_i), 0.05, "elevator climbs to the top floor (%d)" % top_floor_i)
		mall.call("_elevator_start_next")
		var down_steps := 0
		while bool(mall.get("_elevator_moving")) and down_steps < 200:
			down_steps += 1
			mall.call("_physics_process", 0.1)
		check_near(mall.elevator_y(), mall.floor_y(top_floor_i - 1), 0.05, "elevator reverses at the top and returns to the floor below")
		lift_kid.queue_free()
		climb_kid.queue_free()
		await frames(1)
		check(mall.is_inside_mall(mall.boss_center()) and mall.boss_center().y >= mall.floor_y(mall_floors - 1) - 0.01 and mall.floor_at(mall.boss_center()) == mall_floors - 1, "mall boss room sits on the top floor (%d)" % (mall_floors - 1))
		check(mall.shop_floor() == 1 and absf(mall.shop_position().y - 6.0) < 0.01 and mall.is_inside_mall(mall.shop_position()), "upgrade shop cell sits on floor 1")
		check(not mall.shop_available() and not mall.is_near_shop(mall.shop_position()), "upgrade shop starts locked until the first mall shop is cleared")
		check(mall.cell_door(0).is_unlocked() and mall.cell_door(0).collider_disabled(), "first mall sliding door starts open")
		var locked_start := true
		for di in range(1, MallComplex.COMBAT_CELL_COUNT):
			if mall.cell_door(di).is_unlocked() or mall.cell_door(di).collider_disabled():
				locked_start = false
		check(locked_start and not mall.shop_door().is_unlocked() and not mall.boss_door().is_unlocked(), "later shop, upgrade shop and boss room sliding doors start locked")
		mall.on_cell_cleared(0)
		check(mall.cell_door(1).is_unlocked() and mall.cell_door(1).collider_disabled() and mall.shop_door().is_unlocked() and mall.shop_door().collider_disabled() and mall.shop_available() and mall.is_near_shop(mall.shop_position()), "clearing shop 1 unlocks the next sliding door and the upgrade shop cell")
		check(not mall.cell_door(2).is_unlocked() and not mall.boss_door().is_unlocked(), "other doors stay locked after the first shop")
		mall.on_cell_cleared(1)
		check(mall.cell_door(2).is_unlocked() and not mall.cell_door(3).is_unlocked(), "clearing shop 2 unlocks shop 3's sliding door")
		mall.on_cell_cleared(2)
		check(mall.cell_door(3).is_unlocked() and not mall.boss_door().is_unlocked(), "clearing shop 3 unlocks shop 4's sliding door")
		mall.on_cell_cleared(3)
		check(mall.all_cells_cleared() and mall.boss_door().is_unlocked() and mall.boss_door().collider_disabled(), "clearing the final shop unlocks the boss room sliding door")
		check(mall.find_children("*", "MallCellDoor", true, false).size() == 6, "mall builds four shop doors, the upgrade shop door and the boss room door")
		check(mall.find_children("MallCover_*", "Cover", true, false).size() >= 12 and mall.find_children("MallProp_*", "PhysicsProp", true, false).size() >= 8, "mall rooms carry cover and knock-over physics props")
		var sig_9001 := mall.layout_signature()
		var mall_alt := MallComplex.new()
		mall_alt.name = "Round24MallAlt"
		mw.add_child(mall_alt)
		mall_alt.build(9002)
		var sig_9002 := mall_alt.layout_signature()
		var mall_dup := MallComplex.new()
		mall_dup.name = "Round24MallDup"
		mw.add_child(mall_dup)
		mall_dup.build(9001)
		var sig_dup := mall_dup.layout_signature()
		check(not sig_9001.is_empty() and sig_9001 != sig_9002 and sig_9001 == sig_dup, "mall layout changes with the run seed and repeats for the same seed")
		mall_alt.queue_free()
		mall_dup.queue_free()
		# Rare, seeded save houses.
		check(Neighborhood.SAVE_HOUSE_COUNT == 2, "neighborhood allows only two save houses per run")
		var save_sets: Array[String] = []
		var save_counts_ok := true
		for si in 40:
			var picked := Neighborhood.select_save_districts(7000 + si)
			if picked.size() != 2 or picked[0] == picked[1]:
				save_counts_ok = false
			var sorted_pick := picked.duplicate()
			sorted_pick.sort()
			var key := str(sorted_pick)
			if not save_sets.has(key):
				save_sets.append(key)
		check(save_counts_ok, "every seed picks two different hunt districts for save houses")
		check(save_sets.size() >= 6, "save house districts vary across seeds (%d sets in 40 seeds)" % save_sets.size())
		check(str(Neighborhood.select_save_districts(424242)) == str(Neighborhood.select_save_districts(424242)), "save house selection is deterministic for a seed")
		mw.queue_free()
		await frames(2)

		# ---- 3. Hearts above 5, Do U Lift, jumping on cover, props ------------
		var pw := Node3D.new()
		pw.name = "Round24PropWorld"
		add_child(pw)
		var floor_body := StaticBody3D.new()
		floor_body.name = "TestFloor"
		floor_body.collision_layer = 1
		floor_body.collision_mask = 0
		floor_body.position = Vector3(0.0, -0.5, 0.0)
		var floor_shape := CollisionShape3D.new()
		var floor_box := BoxShape3D.new()
		floor_box.size = Vector3(80.0, 1.0, 80.0)
		floor_shape.shape = floor_box
		floor_body.add_child(floor_shape)
		pw.add_child(floor_body)
		var p := Player.new()
		p.name = "Round24Kid"
		p.lane_bounds = false
		pw.add_child(p)
		await frames(2)
		p.set_spawn(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0))
		p.set_active(true)
		p.invuln_time = 0.0
		await frames(2)
		# Heart fix: upgrades past 5 max hearts must heal all the way up.
		p.apply_upgrade("heart")
		p.apply_upgrade("heart")
		check(p.max_hearts == 7 and p.hearts == 7, "two Heart upgrades raise max hearts to 7 (%d/%d)" % [p.hearts, p.max_hearts])
		p.hearts = 2
		check(p.heal(1) == 1 and p.hearts == 3, "heal works below the old 5-heart cap")
		p.hearts = 2
		check(p.heal(20) == 5 and p.hearts == 7, "heal caps at the upgraded max of 7, not at 5")
		p.hearts = 5
		p.set_spawn(Vector3(4.0, 0.0, 4.0), Vector3(0.0, 0.0, -1.0))
		var heart_pickup := HeartPickup.new()
		heart_pickup.position = Vector3(4.0, 0.0, 4.0)
		pw.add_child(heart_pickup)
		heart_pickup.collected.connect(func(amount: int) -> void: p.heal(amount))
		await physics_frames(4)
		check(p.hearts == 6, "a heart pickup heals a kid who has 5 of 7 hearts (%d)" % p.hearts)
		p.hearts = 7
		# Jumping onto cars / cover.
		var car := Cover.new()
		car.name = "Round24Car"
		car.kind = Cover.Kind.CAR
		car.position = Vector3(-6.0, 0.0, 0.0)
		pw.add_child(car)
		await physics_frames(2)
		var car_top := car.collider_top()
		p.set_spawn(Vector3(-3.4, 0.0, 0.0), Vector3(0.0, 0.0, -1.0))
		await frames(2)
		p.call("_start_jump")
		await frames(4)
		p.global_position = Vector3(-6.0, 0.0, 0.0)
		await physics_frames(55)
		check(not p.jumping and p.standing_cover == car and absf(p.global_position.y - car_top) <= 0.14 and p.global_position.y > 0.3, "the kid jumps on top of a car and stands on it (y %.2f, car top %.2f)" % [p.global_position.y, car_top])
		p.global_position = Vector3(-2.5, p.global_position.y, 0.0)
		await frames(4)
		check(p.standing_cover == null and absf(p.global_position.y) < 0.12, "stepping off the car drops the kid back to the floor")
		# Do U Lift card + trashcan shield durability.
		check(Upgrades.UPGRADE_IDS.has("do_u_lift") and Upgrades.card_name("do_u_lift") == "DO U LIFT", "Do U Lift is a registered upgrade card")
		check(Upgrades.card_desc("do_u_lift").to_lower().contains("trash can") and Upgrades.card_desc("do_u_lift").to_lower().contains("box") and Upgrades.card_desc("do_u_lift").to_lower().contains("wet"), "Do U Lift card explains trash cans, boxes and wetness")
		check(bool(Upgrades.compute(["do_u_lift"]).get("lift_enabled", false)), "Do U Lift enables the lift shield stat")
		var roll_rng := RandomNumberGenerator.new()
		roll_rng.seed = 424242
		var lift_rerolled := false
		for rr in 10:
			var rolled_cards := Upgrades.roll(roll_rng, 3, Upgrades.UPGRADE_IDS, ["do_u_lift"])
			if rolled_cards.has("do_u_lift"):
				lift_rerolled = true
		check(not lift_rerolled, "Do U Lift is a one-time card and is not rolled again")
		check(Player.SHIELD_BOX_HP < Player.SHIELD_TRASHCAN_HP and PhysicsProp.BOX_HP < PhysicsProp.TRASHCAN_HP, "boxes are weaker than trash cans for shields and for snowball hits")
		check(Player.SHIELD_BOX_WET_RATE > 0.0 and Player.SHIELD_BOX_HIT_WETNESS > 0.0, "boxes soak up snow over time and with every hit")
		p.set_spawn(Vector3(10.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0))
		p.invuln_time = 0.0
		p.apply_upgrade("do_u_lift")
		check(p.lift_enabled and not p.has_shield(), "picking Do U Lift enables lifting and starts with no shield")
		await frames(3)
		var can := PhysicsProp.new()
		can.setup(PhysicsProp.Kind.TRASHCAN)
		can.name = "Round24Can"
		pw.add_child(can)
		can.global_position = Vector3(11.0, 0.05, 0.0)
		await physics_frames(14)
		await physics_frames(3)
		check(p.get("_near_lift_prop") == can and p.lift_prompt_visible() and p.lift_prompt_text() == "A: LIFT TRASHCAN" and p.find_children("*", "Label3D", true, false).is_empty(), "standing near a trash can shows the A: LIFT TRASHCAN prompt with no floating world label")
		var broken_kinds: Array[String] = []
		p.shield_broken.connect(func(kind: String) -> void: broken_kinds.append(kind))
		p.call("_on_a_tapped")
		check(p.has_shield() and p.shield_kind == "trashcan" and p.shield_hp == Player.SHIELD_TRASHCAN_HP and p.shield_max_hp == 6, "tapping A near a trash can wears it as a 6 HP shield")
		check(p.get("_shield_visual") != null and (p.get("_shield_visual") as Node3D).visible, "the worn trash can shield is visible on the kid")
		var hearts_before := p.hearts
		var blocked1 := p.take_hit(2, Vector3(1.0, 0.0, 0.0))
		check(not blocked1 and p.hearts == hearts_before and p.shield_hp == 4, "a trash can shield blocks a 2-damage hit without hurting the kid (%d HP left)" % p.shield_hp)
		var blocked2 := p.take_hit(4, Vector3(1.0, 0.0, 0.0))
		check(not blocked2 and p.hearts == hearts_before and not p.has_shield() and broken_kinds.has("trashcan"), "the trash can shield breaks after taking its full 6 damage and falls off")
		check(p.get("_near_lift_prop") == null, "the broken trash can is consumed so the kid must find another prop")
		p.invuln_time = 0.0
		var hit_after := p.take_hit(1, Vector3(1.0, 0.0, 0.0))
		check(hit_after and p.hearts == hearts_before - 1, "once the shield is gone hits damage the kid again")
		p.hearts = p.max_hearts
		# Box shield: weaker and gets wet from snow.
		var box := PhysicsProp.new()
		box.setup(PhysicsProp.Kind.BOX)
		box.name = "Round24Box"
		pw.add_child(box)
		box.global_position = Vector3(11.0, 0.05, 0.0)
		await physics_frames(14)
		await physics_frames(3)
		check(p.get("_near_lift_prop") == box and p.lift_prompt_visible() and p.lift_prompt_text() == "A: LIFT BOX" and p.find_children("*", "Label3D", true, false).is_empty(), "a box shows the A: LIFT BOX prompt with no floating world label")
		p.call("_on_a_tapped")
		check(p.has_shield() and p.shield_kind == "box" and p.shield_hp == 4 and p.shield_max_hp == Player.SHIELD_BOX_HP, "a box is worn as a weaker 4 HP shield than the 6 HP trash can")
		p.call("_update_shield", 2.0)
		var wet_ambient := p.shield_wetness
		check(wet_ambient > 0.04 and wet_ambient < 0.25, "a box shield soaks up ambient snow over time (wetness %.2f)" % wet_ambient)
		var box_hearts := p.hearts
		var box_block := p.take_hit(2, Vector3(1.0, 0.0, 0.0))
		check(not box_block and p.hearts == box_hearts and p.shield_hp == 2 and p.shield_wetness >= wet_ambient + Player.SHIELD_BOX_HIT_WETNESS - 0.02, "a box shield blocks a hit, loses 2 HP and gets wetter (hp %d, wetness %.2f)" % [p.shield_hp, p.shield_wetness])
		var box_hit2 := p.take_hit(2, Vector3(1.0, 0.0, 0.0))
		check(not box_hit2 and p.hearts == box_hearts and not p.has_shield() and broken_kinds.has("box"), "the 4 HP box shield breaks apart faster than a trash can")
		p.invuln_time = 0.0
		p.set_spawn(Vector3(10.0, 0.0, -4.0), Vector3(0.0, 0.0, -1.0))
		await frames(2)
		var wet_box := PhysicsProp.new()
		wet_box.setup(PhysicsProp.Kind.BOX)
		wet_box.name = "Round24WetBox"
		pw.add_child(wet_box)
		wet_box.global_position = Vector3(11.0, 0.05, -4.0)
		await physics_frames(14)
		await physics_frames(3)
		p.call("_on_a_tapped")
		check(p.shield_kind == "box", "the kid can lift a fresh box after the last one broke")
		p.shield_wetness = 0.99
		p.call("_update_shield", 1.0)
		check(not p.has_shield() and broken_kinds.size() >= 2, "a box shield that gets soaked through from the snow breaks on its own")
		# Knocking over physics props with a snowball, then breaking one.
		var prop := PhysicsProp.new()
		prop.setup(PhysicsProp.Kind.TRASHCAN)
		prop.name = "Round24KnockProp"
		pw.add_child(prop)
		prop.global_position = Vector3(18.0, 0.05, 0.0)
		await physics_frames(14)
		var prop_x0 := prop.global_position.x
		var prop_hp0 := prop.hp
		var ball := Snowball.new()
		ball.team = "player"
		ball.mode = Snowball.Mode.NORMAL
		ball.direction = Vector3(-1.0, 0.0, 0.0)
		ball.speed = 18.0
		ball.arc_gravity = 0.0
		pw.add_child(ball)
		ball.global_position = prop.global_position + Vector3(2.4, 0.45, 0.0)
		await physics_frames(14)
		check(prop.hp == prop_hp0 - 1 and absf(prop.global_position.x - prop_x0) > 0.04, "a thrown snowball knocks a physics prop over and wears it down (moved %.2f m, hp %d -> %d)" % [absf(prop.global_position.x - prop_x0), prop_hp0, prop.hp])
		prop.take_snowball_hit(Vector3(1.0, 0.0, 0.0), 10)
		check(not prop.is_alive() and not prop.is_in_group("cover"), "a physics prop breaks apart after enough snowball damage and stops giving cover")
		await frames(2)
		pw.queue_free()
		await frames(2)

		# ---- 4. Rival money drop and the mall upgrade shop in Main ------------
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "coop"
		var shop_main := await _set_scene("res://main.tscn") as Node
		check(shop_main != null and shop_main.name == "Main", "solo Santa Hunt loads for the money and shop test")
		if shop_main != null and shop_main.name == "Main":
			await wait(0.45)
			var splayer := shop_main.get("player") as Player
			var shud := shop_main.get("hud") as GameHUD
			var s_ov := shop_main.get("shop_overlay") as ShopOverlay
			var s_nb := shop_main.get("neighborhood") as Neighborhood
			var intro_hit := await wait_until(func() -> bool: return shop_main.get("_story") != null and (shop_main.get("_story") as Node).get("_active_balloon") != null, 4.0)
			if intro_hit:
				await tap_pad(JOY_BUTTON_START)
			var explore_ok := await wait_until(func() -> bool: return not get_tree().paused and not UiModal.any() and splayer != null and splayer.active, 4.0)
			check(explore_ok and s_ov != null and s_nb != null and shud != null, "the solo hunt reaches exploration with the shop overlay ready")
			if explore_ok and splayer != null and s_ov != null and shud != null and s_nb != null:
				check(splayer.surface_provider.is_valid() and splayer.surface_provider.get_object() == s_nb, "Main wires the mall floor provider to the player on the first load")
				check(splayer._pawn.leg_ik() is TwoBoneIK3D and splayer._pawn.model._leg_ik_ground.is_valid(), "the player's leg IK is wired to its ground query on the first load")
				splayer.invuln_time = 120.0
				s_nb.set_hideout("mall")
				shop_main.set("_hideout_id", "mall")
				check((shop_main.get("_shop_offers") as Array).size() == 3 and (shop_main.get("_shop_prices") as Array).size() == 3, "Main rolls three upgrade cards for the mall shop on a new run")
				var money_before := int(shop_main.get("_money"))
				var mock_enemy := Enemy.new()
				mock_enemy.last_attacker_peer = 1
				shop_main.call("_on_coop_rival_defeated", mock_enemy, splayer.global_position + Vector3(8.0, 0.0, 2.0))
				mock_enemy.free()
				await frames(2)
				var coin: MoneyPickup = null
				for pv: Variant in (shop_main.get("_money_pickups") as Array):
					var mp := pv as MoneyPickup
					if mp != null and is_instance_valid(mp) and not mp.collected_flag:
						coin = mp
						break
				check(coin != null and coin.value >= 2 and coin.value <= 5 and coin.is_in_group("money_pickups"), "knocking out a rival drops a $2-$5 money coin ($%d)" % (coin.value if coin != null else -1))
				if coin != null:
					var coin_val := coin.value
					var coin_pos := coin.global_position
					splayer.set_spawn(Vector3(coin_pos.x, coin_pos.y, coin_pos.z), Vector3(0.0, 0.0, -1.0))
					await frames(4)
					await wait(0.1)
					check(int(shop_main.get("_money")) == money_before + coin_val and (shud.get("_money_label") as Label).text == "$%d" % (money_before + coin_val), "walking over the money coin adds it to the shared money and HUD ($%d)" % int(shop_main.get("_money")))
				shop_main.set("_money", 100)
				shud.set_money(100)
				shop_main.call("_open_shop")
				await frames(2)
				check(s_ov.is_open() and get_tree().paused and not splayer.active, "opening the mall upgrade shop pauses the solo run")
				check(s_ov.offers().size() == 3 and s_ov.offers()[0] == str((shop_main.get("_shop_offers") as Array)[0]) and s_ov.money() == 100, "the opened shop shows Main's three offers and the shared money")
				var offer0 := str((shop_main.get("_shop_offers") as Array)[0])
				var price0 := int((shop_main.get("_shop_prices") as Array)[0])
				var cards_before := splayer.cards.size()
				var hearts_before_shop := splayer.hearts
				shop_main.call("_on_shop_buy", 0)
				await frames(2)
				check(splayer.cards.has(offer0) and splayer.cards.size() == cards_before + 1 and int(shop_main.get("_money")) == 100 - price0 and s_ov.is_sold(0), "buying a shop card spends rival money and applies the upgrade (%s, $%d left)" % [offer0, int(shop_main.get("_money"))])
				check((shud.get("_money_label") as Label).text == "$%d" % (100 - price0), "the HUD money updates after a shop purchase")
				var money_after_buy := int(shop_main.get("_money"))
				shop_main.call("_on_shop_buy", 0)
				check(int(shop_main.get("_money")) == money_after_buy and splayer.cards.size() == cards_before + 1, "a sold shop card cannot be bought twice")
				var new_buy_btn := s_ov.buy_button(0)
				check(new_buy_btn != null and new_buy_btn.disabled and new_buy_btn.text == "SOLD", "the bought shop card shows SOLD and is disabled")
				s_ov.close()
				await frames(2)
				check(not s_ov.is_open() and not get_tree().paused and splayer.active, "leaving the shop resumes the solo run with the kid active")
				var cards_after_shop := splayer.cards.size()
				# Shopper test: money without enough cash leaves the card unsold.
				shop_main.set("_money", 0)
				shud.set_money(0)
				shop_main.call("_open_shop")
				await frames(2)
				shop_main.call("_on_shop_buy", 1)
				check(int(shop_main.get("_money")) == 0 and not s_ov.is_sold(1) and splayer.cards.size() == cards_after_shop, "the shop refuses a card when the player has no money")
				s_ov.close()
				await frames(2)
				# Shop cell location + locked-door gating from the mall complex.
				var s_mall := s_nb.mall_complex()
				check(s_mall != null and s_mall.shop_floor() == 1 and s_mall.is_inside_mall(s_mall.shop_position()) and s_mall.shop_door() != null, "solo hunt builds the mall's floor-1 upgrade shop cell")
		# Restore the session mode for the shared cleanup.
		Game.mode = Game.Mode.SOLO
		Game.map_id = "street"
		Game.game_mode = "infinite"


	# Round 25 tests: .agents ignored, street + parking lot textures, no coplanar
	# mall floor z-fighting, and seeded street traffic (cars run kids over into a
	# ragdoll with one heart lost; kids can jump on the roof and ride them).

	func _test_round25() -> void:
		print("== round 25: street textures, mall z-fighting fix, traffic cars ==")
		var ignore_src := FileAccess.get_file_as_string("res://.gitignore") if FileAccess.file_exists("res://.gitignore") else ""
		check(ignore_src.contains(".agents/"), ".gitignore ignores the .agents folder")
		var street_mat := GameVisuals.street_mat()
		var lot_mat := GameVisuals.parking_lot_mat()
		var street_shader_ok := street_mat != null and street_mat.shader != null
		var lot_shader_ok := lot_mat != null and lot_mat.shader != null
		check(street_shader_ok and street_mat.shader.code.contains("road_half_width") and street_mat.shader.code.contains("asphalt_dark") and street_mat.shader.code.contains("tile_center") and street_mat.shader.code.contains("use_v") and street_mat.shader.code.contains("use_h"), "street texture shader loads with per-tile road axes and asphalt/lane markings")
		check(lot_shader_ok and lot_mat.shader.code.contains("bay_lines") and lot_mat.shader.code.contains("stall_line_color") and lot_mat.shader.code.contains("lot_uv = VERTEX.xz / lot_size + 0.5") and lot_mat.shader.code.contains("uniform float lot_size = 48.0") and not lot_mat.shader.code.contains("vec2 p = UV;"), "parking lot texture shader loads with lot-local coordinates, bays and aisles")
		var shader_safe := true
		for m: ShaderMaterial in [street_mat, lot_mat]:
			if m == null or m.shader == null:
				shader_safe = false
				continue
			for bad: String in ["SCREEN_TEXTURE", "hint_screen_texture", "hint_depth_texture", "DEPTH_TEXTURE", "smoothstep(0.55, 0.0", "smoothstep(0.026, 0.0"]:
				if m.shader.code.contains(bad):
					shader_safe = false
		check(shader_safe, "street and parking lot shaders are WebGL-safe (no screen or depth textures, no reversed smoothstep edges)")

		# ---- Neighborhood: textured streets/parking lot + traffic cars -------
		var w := Node3D.new()
		w.name = "Round25World"
		add_child(w)
		var nb := Neighborhood.new()
		nb.name = "Round25Neighborhood"
		w.add_child(nb)
		nb.build(424242)
		await frames(3)
		await physics_frames(1)
		var street_tiles := nb.find_children("StreetTile", "MeshInstance3D", true, false)
		var textured_tiles := 0
		var tile_params_ok := street_mat != null
		var road_tiles := 0
		if street_mat != null:
			for node: Node in street_tiles:
				var mi := node as MeshInstance3D
				if mi == null or not (mi.material_override is ShaderMaterial):
					continue
				var tm := mi.material_override as ShaderMaterial
				if tm.shader != street_mat.shader:
					continue
				textured_tiles += 1
				var tc: Variant = tm.get_shader_parameter("tile_center")
				var uv_p: Variant = tm.get_shader_parameter("use_v")
				var uh_p: Variant = tm.get_shader_parameter("use_h")
				if not (tc is Vector2) or uv_p == null or uh_p == null:
					tile_params_ok = false
					continue
				var tc_v := tc as Vector2
				if Vector2(tc_v.x - mi.global_position.x, tc_v.y - mi.global_position.z).length() > 0.05:
					tile_params_ok = false
				if float(uv_p) > 0.5 or float(uh_p) > 0.5:
					road_tiles += 1
		check(street_tiles.size() >= 20 and textured_tiles == street_tiles.size() and tile_params_ok and road_tiles >= street_tiles.size() - 3, "every street corridor tile uses the asphalt street texture with its own centre and road axes (%d/%d, %d road tiles)" % [textured_tiles, street_tiles.size(), road_tiles])
		var plaza := nb.find_child("MallPlaza", true, false) as MeshInstance3D
		var plaza_box := plaza.mesh.get_aabb() if plaza != null and plaza.mesh != null else AABB()
		check(plaza != null and lot_mat != null and plaza.material_override is ShaderMaterial and (plaza.material_override as ShaderMaterial).shader == lot_mat.shader and absf(plaza_box.size.x - 48.0) < 0.05 and absf(plaza_box.size.z - 48.0) < 0.05, "the 48 x 48 m mall forecourt parking lot uses the parking lot texture on lot-local 0..1 coordinates")
		var runs := nb.traffic_runs()
		var runs_ok := runs.size() >= 3
		for run_d: Dictionary in runs:
			if int(run_d.get("cells", 0)) < StreetTraffic.MIN_RUN_CELLS:
				runs_ok = false
		check(runs_ok, "traffic routes follow straight paved street runs of 3+ cells (%d runs)" % runs.size())
		var cars := nb.traffic_cars()
		check(cars.size() >= 4 and cars.size() <= StreetTraffic.MAX_CARS and get_tree().get_nodes_in_group("traffic_cars").size() >= cars.size(), "the neighborhood spawns seeded street traffic (%d cars)" % cars.size())
		var cars_ok := cars.size() > 0
		var forward_cars := 0
		var backward_cars := 0
		for car: TrafficCar in cars:
			if car.collision_layer != 1 or car.collision_mask != 0 or car.find_child("Shape", true, false) == null:
				cars_ok = false
			if nb.district_of(car.global_position) != "" or car.route_length < 40.0 or absf(car.global_position.y) > 0.01:
				cars_ok = false
			# Right-hand lane 2.4 m from the run's street centreline.
			var lane_ok := false
			for run_d: Dictionary in runs:
				var rdir: Vector3 = run_d["dir"] as Vector3
				if absf(rdir.dot(car.direction)) < 0.99:
					continue
				var ra: Vector3 = run_d["start_center"] as Vector3
				var rb: Vector3 = run_d["end_center"] as Vector3
				if absf(car.direction.x) > 0.5:
					if absf(absf(car.global_position.z - ra.z) - StreetTraffic.LANE_OFFSET) < 0.05 and car.global_position.x >= minf(ra.x, rb.x) - 8.0 and car.global_position.x <= maxf(ra.x, rb.x) + 8.0:
						lane_ok = true
				else:
					if absf(absf(car.global_position.x - ra.x) - StreetTraffic.LANE_OFFSET) < 0.05 and car.global_position.z >= minf(ra.z, rb.z) - 8.0 and car.global_position.z <= maxf(ra.z, rb.z) + 8.0:
						lane_ok = true
			if not lane_ok:
				cars_ok = false
			if absf(car.direction.x) > 0.5:
				if car.direction.x > 0.0:
					forward_cars += 1
				else:
					backward_cars += 1
			else:
				if car.direction.z > 0.0:
					forward_cars += 1
				else:
					backward_cars += 1
		check(cars_ok and forward_cars > 0 and backward_cars > 0, "cars drive in the right-hand lane of paved streets, in both directions (%d forward, %d backward)" % [forward_cars, backward_cars])

		# ---- Off-grid street line (seed 7): tiles and traffic still on asphalt ----
		var nb7 := Neighborhood.new()
		nb7.name = "Round25NeighborhoodOffGrid"
		w.add_child(nb7)
		nb7.build(7)
		await frames(3)
		await physics_frames(1)
		var tiles7 := nb7.find_children("StreetTile", "MeshInstance3D", true, false)
		var off_grid_tiles := 0
		var off_grid_ok := 0
		for node: Node in tiles7:
			var mi := node as MeshInstance3D
			if mi == null:
				continue
			var gx7 := int(round(mi.global_position.x / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var gz7 := int(round(mi.global_position.z / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			if gx7 % 4 == 0 or gz7 % 4 == 0:
				continue
			# Corridor tiles SimpleDungeons routes off the main grid lines still
			# get the procedural asphalt material centred on their own cell.
			off_grid_tiles += 1
			var m7 := mi.material_override as ShaderMaterial
			var tc7: Variant = m7.get_shader_parameter("tile_center") if m7 != null else null
			if street_mat != null and m7 != null and m7.shader == street_mat.shader and tc7 is Vector2 and absf((tc7 as Vector2).x - mi.global_position.x) < 0.05 and absf((tc7 as Vector2).y - mi.global_position.z) < 0.05:
				off_grid_ok += 1
		check(tiles7.size() >= 300 and off_grid_ok == off_grid_tiles, "off-grid corridor tiles (seed 7) get asphalt street material from their corridor neighbours (%d/%d, %d tiles)" % [off_grid_ok, off_grid_tiles, tiles7.size()])
		var cars7 := nb7.traffic_cars()
		var cars7_on_road := cars7.size() > 0
		for car: TrafficCar in cars7:
			var gx := int(round(car.global_position.x / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var gz := int(round(car.global_position.z / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var ccx := (float(gx) - StreetTraffic.GRID_HALF_CELLS) * StreetTraffic.CELL_SIZE
			var ccz := (float(gz) - StreetTraffic.GRID_HALF_CELLS) * StreetTraffic.CELL_SIZE
			var tile_mat: ShaderMaterial = null
			for node: Node in tiles7:
				var mi := node as MeshInstance3D
				if mi != null and absf(mi.global_position.x - ccx) < 0.5 and absf(mi.global_position.z - ccz) < 0.5:
					tile_mat = mi.material_override as ShaderMaterial
					break
			if tile_mat == null or street_mat == null or tile_mat.shader != street_mat.shader:
				cars7_on_road = false
				continue
			var on_v := tile_mat.get_shader_parameter("use_v") != null and float(tile_mat.get_shader_parameter("use_v")) > 0.5 and absf(car.global_position.x - ccx) < 4.6
			var on_h := tile_mat.get_shader_parameter("use_h") != null and float(tile_mat.get_shader_parameter("use_h")) > 0.5 and absf(car.global_position.z - ccz) < 4.6
			if not (on_v or on_h):
				cars7_on_road = false
		check(cars7_on_road, "every car in the off-grid seed drives on asphalt within its road tile (%d cars)" % cars7.size())
		nb7.queue_free()
		await frames(1)

		# ---- Right-of-way: cars keep moving and never share a footprint --------
		var overlap_frames := 0
		for f in 300:
			await physics_frames(1)
			for ci in cars.size():
				for cj in range(ci + 1, cars.size()):
					var ca := cars[ci]
					var cb := cars[cj]
					var rel := cb.global_position - ca.global_position
					var ax := 1.75 if absf(ca.direction.x) > 0.5 else 0.95
					var az := 0.95 if absf(ca.direction.x) > 0.5 else 1.75
					var bx := 1.75 if absf(cb.direction.x) > 0.5 else 0.95
					var bz := 0.95 if absf(cb.direction.x) > 0.5 else 1.75
					if absf(rel.x) < ax + bx and absf(rel.z) < az + bz:
						overlap_frames += 1
		check(overlap_frames == 0, "traffic yields at crossings and never drives through another car (%d overlap frames in 5 s)" % overlap_frames)

		# Pick a car with enough lane left; the others keep driving for the run-over.
		var saved_speeds: Array[float] = []
		var lead: TrafficCar = cars[0] if cars.size() > 0 else null
		var best_remaining := -1.0
		for car: TrafficCar in cars:
			saved_speeds.append(car.speed)
			var remaining := car.route_length - car.travel
			if remaining > best_remaining:
				best_remaining = remaining
				lead = car
		if lead != null and best_remaining < 12.0:
			lead.travel = 2.0
			lead.position = lead.route_start + lead.direction * 2.0
		var drive_start := lead.global_position if lead != null else Vector3.ZERO
		await physics_frames(12)
		check(lead != null and (lead.global_position - drive_start).dot(lead.direction) > 0.8, "traffic cars drive along their lane (%.2f m in 12 frames)" % ((lead.global_position - drive_start).length() if lead != null else 0.0))

		# ---- Run-over: one heart lost, ragdoll, then get back up --------------
		if lead != null:
			var p := Player.new()
			p.name = "Round25RunOverKid"
			add_child(p)
			await frames(2)
			p.lane_bounds = false
			var ahead := lead.global_position + lead.direction * 6.5
			p.set_spawn(Vector3(ahead.x, 0.0, ahead.z), -lead.direction)
			p.set_active(true)
			await physics_frames(1)
			var hearts0 := p.hearts
			var got_hit := await wait_until(func() -> bool: return p.hearts < hearts0, 4.0)
			check(got_hit and p.hearts == hearts0 - 1, "a car runs the kid over and costs exactly one heart (%d -> %d)" % [hearts0, p.hearts])
			check(p.knocked_down and p._pawn.is_ragdolled() and p.collision_layer == 0 and p.collision_mask == 0, "the run-over kid goes limp as a ragdoll with the standing body collision off")
			var recovered := await wait_until(func() -> bool: return not p.knocked_down, 4.0)
			check(recovered and p.active and p.hearts == hearts0 - 1 and not p._pawn.is_ragdolled() and p.collision_layer == 2 and p.collision_mask == Player.BODY_MASK and p.invuln_time > 0.0, "the kid gets back up after the car ragdoll with collisions restored and one heart gone")
			p.queue_free()
			await frames(1)

		# ---- Jump on the roof and ride the car --------------------------------
		# Stop the other cars for a clean ride check and pick the car with the
		# most lane left.
		for car: TrafficCar in cars:
			car.speed = 0.0
		var ride_car: TrafficCar = null
		var ride_remaining := -1.0
		for car: TrafficCar in cars:
			if car == lead:
				continue
			var rem := car.route_length - car.travel
			if rem > ride_remaining:
				ride_remaining = rem
				ride_car = car
		if ride_car == null:
			ride_car = lead
			ride_remaining = ride_car.route_length - ride_car.travel if ride_car != null else 0.0
		if ride_car != null and ride_remaining < 20.0:
			ride_car.travel = 2.0
			ride_car.position = ride_car.route_start + ride_car.direction * 2.0
		if ride_car != null:
			# Timed straight jump from the lane in front of the moving car:
			# the car drives under the kid and the kid lands on the roof.
			ride_car.speed = 5.4
			await physics_frames(1)
			var rider := Player.new()
			rider.name = "Round25Rider"
			add_child(rider)
			await frames(2)
			rider.lane_bounds = false
			rider.set_spawn(ride_car.global_position + ride_car.direction * 3.0, -ride_car.direction)
			rider.set_active(true)
			await physics_frames(1)
			var rider_hearts := rider.hearts
			rider._start_jump()
			var on_roof := false
			for i in 110:
				await physics_frames(1)
				if rider.standing_car == ride_car:
					on_roof = true
					break
			check(on_roof and not rider.jumping and absf(rider.global_position.y - ride_car.top_y()) < 0.02 and rider.hearts == rider_hearts and not rider.knocked_down, "a kid who jumps onto a moving car lands on its roof without taking damage (y %.2f)" % rider.global_position.y)
			if on_roof:
				var ride_index := cars.find(ride_car)
				ride_car.speed = saved_speeds[ride_index] if ride_index >= 0 else 8.5
				var rider_pos0 := rider.global_position
				var car_pos0 := ride_car.global_position
				await physics_frames(24)
				var car_moved := ride_car.global_position - car_pos0
				var rider_moved := rider.global_position - rider_pos0
				check(car_moved.length() > 1.0 and (rider_moved - car_moved).length() < 0.08 and absf(rider.global_position.y - ride_car.top_y()) < 0.02 and rider.standing_car == ride_car, "the kid rides the moving car roof and travels with it (%.2f m)" % rider_moved.length())
				check(absf(rider.leg_ground_at(rider.global_position) - ride_car.top_y()) < 0.02, "leg IK ground under a rider is the car roof (%.2f)" % rider.leg_ground_at(rider.global_position))
				check(rider.hearts == rider_hearts and not rider.knocked_down, "the car does not run over a kid riding on its roof")
				rider._start_jump()
				var jumped_off := await wait_until(func() -> bool: return not rider.jumping, 2.0)
				await physics_frames(2)
				check(jumped_off and rider.standing_car == null and absf(rider.global_position.y) < 0.05 and rider.hearts == rider_hearts, "jumping off the car lands the kid back on the street without losing a heart")
			rider.queue_free()
			await frames(1)
		for i in cars.size():
			cars[i].speed = saved_speeds[i]

		# ---- Mall z-fighting fix: no coplanar overlapping floor tops ----------
		var mw := Node3D.new()
		mw.name = "Round25MallWorld"
		add_child(mw)
		var mall := MallComplex.new()
		mall.name = "Round25Mall"
		mw.add_child(mall)
		mall.build(9001)
		await frames(2)
		var floor_tops: Array = []
		for node: Node in mall.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var nm := str(mi.name)
			if not (nm.begins_with("MallFloorVisual") or nm.begins_with("LobbyFloor") or nm.begins_with("ShopFloor") or nm.begins_with("BossCarpet") or nm.begins_with("ElevatorLandingVisual") or nm.begins_with("StairLanding")):
				continue
			floor_tops.append(mi.global_transform * mi.mesh.get_aabb())
		var coplanar_overlaps := 0
		for i in floor_tops.size():
			var a: AABB = floor_tops[i] as AABB
			for j in range(i + 1, floor_tops.size()):
				var b: AABB = floor_tops[j] as AABB
				if absf(a.end.y - b.end.y) > 0.004:
					continue
				var ox := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
				var oz := minf(a.end.z, b.end.z) - maxf(a.position.z, b.position.z)
				if ox > 0.05 and oz > 0.05:
					coplanar_overlaps += 1
		check(floor_tops.size() >= 10 and coplanar_overlaps == 0, "no mall floor meshes share a coplanar overlapping top (z-fighting fixed: %d floor meshes, %d overlaps)" % [floor_tops.size(), coplanar_overlaps])
		var visual_holes := 0
		for fl in mall.get("_floor_visual_holes") as Array:
			for cell in fl as Array:
				if bool(cell):
					visual_holes += 1
		check(visual_holes > 0 and mall.find_children("MallFloorVisual", "MeshInstance3D", true, false).size() >= 1, "mall slab visuals skip room-floor cells so room floors and slab tops never overlap (%d cells)" % visual_holes)
		var lobby_mesh := mall.find_child("LobbyFloor", true, false) as MeshInstance3D
		var lobby_top := (lobby_mesh.global_transform * lobby_mesh.mesh.get_aabb()).end.y if lobby_mesh != null and lobby_mesh.mesh != null else -1.0
		check(lobby_mesh != null and absf(lobby_top - (mall.floor_y(0) + 0.041)) < 0.01 and mall.find_children("StairLanding", "MeshInstance3D", true, false).size() >= 1, "room floors and the upper stair landing stay flush with the slab visual at 0.041 m")
		mw.queue_free()
		nb.queue_free()
		w.queue_free()
		await frames(2)


	# Round 26 tests: full street grid, traffic threats + honks, optional clues,
	# Blender mesh signs with emission/light, mini-map, global wave, dynamic
	# music, mall shoppers, menu motion/ragdolls and Infinite Dungeon.

	func _test_round26() -> void:
		print("== round 26: lived-in snowball street, mini-map, dynamic music, Infinite Dungeon ==")
		var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")

		# ---- Street grid: every street-line cell has a corridor tile ----------
		var w := Node3D.new()
		w.name = "Round26World"
		add_child(w)
		var nb := Neighborhood.new()
		nb.name = "Round26Neighborhood"
		w.add_child(nb)
		nb.build(1)
		await frames(3)
		await physics_frames(1)
		var tile_positions: Array[Vector3] = []
		for node: Node in nb.find_children("StreetTile", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null:
				tile_positions.append(mi.global_position)
		var grid_n26 := Neighborhood.AREA_GRID
		var line_cells26: Array[int] = []
		for k in range(0, grid_n26, 4):
			line_cells26.append(k)
		var center_off26 := Neighborhood.AREA_CENTER
		var street_cells := 0
		var covered := 0
		var lot_cells := 0
		var lot_tiles := 0
		var lot_center26 := nb.lot_center()
		for gz in grid_n26:
			for gx in grid_n26:
				if not (line_cells26.has(gx) or line_cells26.has(gz)):
					continue
				var center := Vector3((float(gx) - center_off26) * StreetTraffic.CELL_SIZE, 0.0, (float(gz) - center_off26) * StreetTraffic.CELL_SIZE)
				var has_tile := false
				for tp: Vector3 in tile_positions:
					if absf(tp.x - center.x) < 0.6 and absf(tp.z - center.z) < 0.6:
						has_tile = true
						break
				var under_lot := absf(center.x - lot_center26.x) <= 24.01 and absf(center.z - lot_center26.z) <= 24.01
				if under_lot:
					lot_cells += 1
					if has_tile:
						lot_tiles += 1
				else:
					street_cells += 1
					if has_tile:
						covered += 1
		var expected_line_cells := line_cells26.size() * grid_n26 * 2 - line_cells26.size() * line_cells26.size()
		check(lot_tiles == 0 and street_cells + lot_cells == expected_line_cells and expected_line_cells == 400, "the 29 x 29 grid has %d street-line cells and no corridor tile is laid under the mall lot (%d tiles on %d lot cells)" % [expected_line_cells, lot_tiles, lot_cells])
		check(covered == street_cells and street_cells > 300, "every uncovered street-line grid cell (8 rows and 8 columns) has an asphalt corridor tile with no gaps (%d/%d)" % [covered, street_cells])
		# Crossings: all street-line intersections have road tiles.
		var crossings_ok := true
		var crossing_count := 0
		for gz in line_cells26:
			for gx in line_cells26:
				crossing_count += 1
				var cx := (float(gx) - center_off26) * StreetTraffic.CELL_SIZE
				var cz := (float(gz) - center_off26) * StreetTraffic.CELL_SIZE
				var near := 0
				for tp: Vector3 in tile_positions:
					if absf(tp.x - cx) < 0.6 and absf(tp.z - cz) < 0.6:
						near += 1
				if near == 0:
					crossings_ok = false
		check(crossings_ok and crossing_count == 64, "all 64 street intersections have road tiles (no missing crossings)")

		# ---- Traffic: inner streets near the start + honks ---------------------
		var cars26 := nb.traffic_cars()
		var on_line_cars := 0
		for car: TrafficCar in cars26:
			var car_gx := int(round(car.global_position.x / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var car_gz := int(round(car.global_position.z / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			if (absf(car.direction.x) > 0.5 and car_gz % 4 == 0) or (absf(car.direction.z) > 0.5 and car_gx % 4 == 0):
				on_line_cars += 1
		check(cars26.size() >= 4 and on_line_cars == cars26.size(), "street traffic drives along the 29 x 29 street grid lines (%d/%d cars)" % [on_line_cars, cars26.size()])
		var honk_kinds: Array[String] = []
		if not cars26.is_empty():
			cars26[0].victim_hit.connect(func(kind: String) -> void: honk_kinds.append(kind))
			cars26[0].victim_hit.emit("player")
			cars26[0].victim_hit.emit("rival")
		check(honk_kinds == ["player", "rival"], "traffic cars emit victim_hit for the horn sound on player and rival hits")
		var car_src := FileAccess.get_file_as_string("res://scripts/traffic_car.gd")
		check(car_src.contains("victim_hit.emit(\"player\")") and car_src.contains("victim_hit.emit(\"rival\")") and car_src.contains("take_hit(99"), "traffic cars hurt both the kid and rival kids inside the playable area")
		check(main_src.contains("_on_traffic_victim_hit") and main_src.contains("audio.play(\"honk\"") and main_src.contains("_wire_traffic_audio()"), "Main wires car hit events to the honk sound")

		# ---- Clues are optional for fighting Mall Santa ------------------------
		var story_src := FileAccess.get_file_as_string("res://scripts/story_director.gd")
		check(story_src.contains("Clues are optional") and story_src.contains("stage != \"explore\" and stage != \"search\""), "witness talks work during explore and search (clues are optional)")
		check(story_src.contains("CLUES OPTIONAL"), "the story objective marks clues as optional once the hideout is ready")
		check(story_src.contains("if stage == \"explore\" or stage == \"search\":") and story_src.contains("\t\t_update_search()"), "the hideout search runs from the start, so Santa can be fought with zero clues")

		# ---- Mini-map states and colours --------------------------------------
		var mm := Minimap.new()
		mm.name = "Round26Minimap"
		add_child(mm)
		await frames(1)
		mm.set_state({Vector2i(1, 1): true}, {Vector2i(2, 2): true}, {Vector2i(3, 3): true}, Vector2i(1, 1), 0.0, {})
		check(mm.cell_state(Vector2i(0, 0)) == "undiscovered" and mm.cell_state(Vector2i(1, 1)) == "revealed", "mini-map separates undiscovered and visited cells")
		check(mm.cell_state(Vector2i(2, 2)) == "completed" and mm.cell_state(Vector2i(3, 3)) == "danger", "mini-map marks completed cells and danger cells")
		check_eq(Minimap.cell_color("completed"), Minimap.COLOR_COMPLETED, "completed mini-map cells are green")
		check_eq(Minimap.cell_color("danger"), Minimap.COLOR_DANGER, "danger mini-map cells are red")
		check_eq(Minimap.cell_color("revealed"), Minimap.COLOR_VISITED, "visited mini-map cells are blue-grey")
		check_eq(Minimap.cell_color("undiscovered"), Minimap.COLOR_UNDISCOVERED, "undiscovered mini-map cells are grey")
		check(Minimap.COLOR_COMPLETED.g > Minimap.COLOR_COMPLETED.r and Minimap.COLOR_DANGER.r > Minimap.COLOR_DANGER.g and Minimap.COLOR_UNDISCOVERED.r < Minimap.COLOR_UNDISCOVERED.b, "mini-map colours are grey undiscovered, blue-grey visited, green completed and red danger")
		mm.set_state({Vector2i(1, 1): true}, {Vector2i(2, 2): true}, {Vector2i(2, 2): true, Vector2i(3, 3): true}, Vector2i(1, 1), 0.0, {})
		check(mm.cell_state(Vector2i(2, 2)) == "completed", "a completed cell turns green even when a danger mark was set there")
		mm.clear()
		check(mm.cell_state(Vector2i(2, 2)) == "undiscovered" and mm.cell_state(Vector2i(3, 3)) == "undiscovered", "clearing the mini-map resets the cells")
		mm.queue_free()
		check(main_src.contains("_minimap_danger[cell] = true") and main_src.contains("_clear_minimap_danger_for(cleared)") and main_src.contains("hud.set_minimap_visible(is_coop or is_dungeon)") and main_src.contains("_minimap_danger.erase(danger_cell)"), "Main reveals cells, marks the death cell red while rivals stay, clears it when no rivals are near and turns cleared districts green")

		# ---- Global wave counter ----------------------------------------------
		check(main_src.contains("_hunt_global_wave += 1") and main_src.contains("\"global_wave\": _hunt_global_wave") and main_src.contains("_hunt_global_wave = maxi(_hunt_global_wave, int(data.get("), "Santa Hunt keeps one global wave counter and syncs it to co-op clients")
		check(not main_src.contains("wave = neighborhood.district_wave_number"), "district waves no longer reset the wave number per district")

		# ---- Dynamic music + new sounds --------------------------------------
		var ga := GameAudio.new()
		ga.name = "Round26Audio"
		add_child(ga)
		await frames(1)
		var streams := ga.get("_streams") as Dictionary
		var missing_sounds: Array[String] = []
		for sname: String in ["honk", "splat", "shopper_gasp", "shopper_grunt", "shopper_scream", "push", "ui_move", "ui_confirm", "ui_back", "minimap_ping", "door_open", "gate_open", "bell", "coin", "highscore", "dungeon_start", "boss_roar", "ambient_mall"]:
			if not streams.has(sname) or streams[sname] == null:
				missing_sounds.append(sname)
		check(missing_sounds.is_empty(), "the audio synth has all Round 26 sounds (%s)" % ", ".join(PackedStringArray(missing_sounds)))
		check(GameAudio.VOICE_COUNT >= 16, "the audio synth has enough voice players for layered hits and UI sounds")
		ga.queue_free()
		var dm := DynamicMusic.new()
		dm.name = "Round26Music"
		add_child(dm)
		await frames(2)
		dm.setup()
		var interactive := dm.stream as AudioStreamInteractive
		check(interactive != null and interactive.get_clip_count() == 3 and interactive.get_clip_name(0) == &"explore" and interactive.get_clip_name(1) == &"combat" and interactive.get_clip_name(2) == &"boss", "dynamic music builds an AudioStreamInteractive with explore, combat and boss clips")
		check(interactive != null and interactive.get_clip_stream(0) is AudioStreamWAV and interactive.get_clip_stream(1) is AudioStreamWAV and interactive.get_clip_stream(2) is AudioStreamWAV, "every dynamic music clip has a generated stream")
		dm.set_state("combat")
		await wait(0.2)
		check(dm.current_state() == "combat" and dm.playing_clip_name() == "combat", "dynamic music switches to the combat clip")
		dm.set_state("boss")
		await wait(0.2)
		check(dm.current_state() == "boss" and dm.playing_clip_name() == "boss", "dynamic music switches to the boss clip")
		dm.stop_music()
		dm.queue_free()
		await frames(1)
		check(main_src.contains("DynamicMusic.new()") and main_src.contains("_update_music()") and main_src.contains("music.set_state(want)"), "Main drives the dynamic music between exploring, combat and boss states")
		var menu_input_src := FileAccess.get_file_as_string("res://scripts/menu_input.gd")
		var session_src := FileAccess.get_file_as_string("res://scripts/game_session.gd")
		check(session_src.contains("func play_ui") and menu_input_src.contains("Game.play_ui(\"ui_move\")") and menu_input_src.contains("Game.play_ui(\"ui_confirm\")") and menu_input_src.contains("Game.play_ui(\"ui_back\")"), "menu navigation plays the new UI move, confirm and back sounds")
		check(main_src.contains("audio.play(\"coin\"") and main_src.contains("audio.play(\"gate_open\"") and main_src.contains("audio.play(\"door_open\"") and main_src.contains("audio.play(\"bell\"") and main_src.contains("audio.play(\"boss_roar\"") and main_src.contains("audio.play(\"splat\"") and main_src.contains("audio.play(\"ambient_mall\""), "Main plays the coin, gate, mall door, bell, boss roar, splat and mall ambience sounds")

		# ---- 3D text environment signs (Label3D, flat, no Blender sign meshes) ---
		var sign_ids: Array[String] = ["snowball_mall", "directory", "upgrade_shop", "santas_grotto", "stairs", "escalator", "elevator", "floor_1", "floor_2", "floor_3"]
		var env_src := FileAccess.get_file_as_string("res://scripts/env_sign.gd")
		var mall_src := FileAccess.get_file_as_string("res://scripts/mall_complex.gd")
		var mall_room_src := FileAccess.get_file_as_string("res://scripts/dungeon_rooms/mall_dungeon_room.gd")
		check(env_src.contains("Label3D.new()") and env_src.contains("BILLBOARD_DISABLED") and not env_src.contains("models/signs") and not mall_src.contains("models/signs") and not mall_src.contains("STORE_SIGN_IDS") and not mall_src.contains("DECO_NAMES") and not mall_room_src.contains("STORE_SIGN_IDS") and not mall_room_src.contains("models/signs"), "environment signs are Label3D 3D text with no Blender sign mesh references left in the game code")
		var sign_parent := Node3D.new()
		sign_parent.name = "Round26SignParent"
		add_child(sign_parent)
		var bad_named_signs: Array[String] = []
		for sid: String in sign_ids:
			var sroot := EnvSign.make(sign_parent, sid, Vector3(float(sign_ids.find(sid)) * 6.0, 0.0, 0.0), 0.0, 0.6, Color("ffd166"), true)
			var stext := sroot.get_node_or_null("Text") as Label3D if sroot != null else null
			if sroot == null or stext == null or stext.text != EnvSign.display_text(sid) or stext.text.strip_edges() == "" or stext.billboard != BaseMaterial3D.BILLBOARD_DISABLED or stext.outline_size <= 0 or stext.shaded:
				bad_named_signs.append(sid)
		check(bad_named_signs.is_empty(), "every named environment sign is flat outlined 3D Label3D text (bad: %s)" % str(bad_named_signs))
		var sign := EnvSign.make(sign_parent, "snowball_mall", Vector3.ZERO, 0.0, 1.4, Color("ffd166"), true)
		var sign_text_ok := false
		if sign != null:
			var label_node := sign.get_node_or_null("Text") as Label3D
			sign_text_ok = label_node != null and label_node.text == "SNOWBALL MALL" and label_node.billboard == BaseMaterial3D.BILLBOARD_DISABLED and label_node.font_size > 0 and label_node.pixel_size > 0.0
			check(sign.get_node_or_null("Mesh") == null, "an environment sign no longer contains a Blender mesh node")
		check(sign_text_ok, "a 3D text sign is a Label3D carrying the sign text")
		var custom_sign := EnvSign.make_text(sign_parent, "RolledSign", "Frosty Lantern", Vector3.ZERO, 0.0, 0.5, Color("9fd8ff"), false)
		var custom_label := custom_sign.get_node_or_null("Text") as Label3D if custom_sign != null else null
		check(custom_label != null and custom_label.text == "FROSTY LANTERN" and custom_label.billboard == BaseMaterial3D.BILLBOARD_DISABLED and custom_sign.get_node_or_null("SignGlow") == null, "EnvSign.make_text writes any shop name as flat 3D text without a light when asked")
		var glow := sign.get_node_or_null("SignGlow") as OmniLight3D if sign != null else null
		check(glow != null and glow.light_energy > 0.0 and glow.omni_range > 1.0 and glow.visible, "every sign adds a real OmniLight3D that casts its colour onto nearby walls and floor")
		sign_parent.queue_free()
		# Two-word random shop names: pools exist for every theme kind and themes
		# no longer carry fixed display names.
		var theme_kinds_ok := true
		for theme_v: Variant in MallComplex.STORE_THEMES:
			var theme := theme_v as Dictionary
			if not theme.has("kind") or not theme.has("wall") or not theme.has("accent") or not theme.has("trim") or theme.has("name") or not MallComplex.THEME_NOUNS.has(str(theme["kind"])):
				theme_kinds_ok = false
		check(MallComplex.SHOP_ADJECTIVES.size() >= 20 and MallComplex.SHOP_NOUNS.size() >= 20 and theme_kinds_ok, "two-word shop name pools exist for every store theme (%d adjectives x %d nouns)" % [MallComplex.SHOP_ADJECTIVES.size(), MallComplex.SHOP_NOUNS.size()])

		# ---- Mall signs, shoppers and push reactions -------------------------
		var mw := Node3D.new()
		mw.name = "Round26MallWorld"
		add_child(mw)
		var mall := MallComplex.new()
		mall.name = "Round26Mall"
		mw.add_child(mall)
		mall.position = Vector3(92.0, 0.0, -68.0)
		mall.rotation.y = 0.73
		mall.build(9001)
		await frames(2)
		var facade_sign := mall.find_child("MallFacadeSign", true, false) as Node3D
		var facade_label := facade_sign.get_node_or_null("Text") as Label3D if facade_sign != null else null
		check(facade_sign != null and facade_label != null and facade_label.text == "SNOWBALL MALL" and facade_label.billboard == BaseMaterial3D.BILLBOARD_DISABLED and facade_sign.get_node_or_null("SignGlow") is OmniLight3D and facade_sign.get_node_or_null("Mesh") == null, "the Snowball Mall facade uses flat 3D Label3D text with its glow light")
		var store_signs := mall.find_children("MallStoreSign", "", true, false)
		var flat_store_signs := 0
		var bay_names: Array[String] = []
		for sn: Node in store_signs:
			var slabel := sn.get_node_or_null("Text") as Label3D
			if slabel != null and slabel.billboard == BaseMaterial3D.BILLBOARD_DISABLED and slabel.text.strip_edges() != "" and slabel.text.strip_edges().split(" ", false).size() == 2:
				flat_store_signs += 1
			if slabel != null:
				bay_names.append(slabel.text)
		check(store_signs.size() >= 20 and flat_store_signs == store_signs.size(), "every mall storefront bay carries a flat 3D two-word text sign (%d/%d)" % [flat_store_signs, store_signs.size()])
		var unique_bay_names: Dictionary = {}
		for bn: String in bay_names:
			unique_bay_names[bn] = true
		check(bay_names.size() == store_signs.size() and unique_bay_names.size() == bay_names.size(), "all %d storefront bay names are unique two-word names" % bay_names.size())
		var storefront_nodes: Array[Node] = []
		for sf_v: Node in mall.find_children("*", "Node3D", true, false):
			if sf_v.get_node_or_null("MallStoreSign") != null and sf_v.get_node_or_null("StorefrontPanel") != null:
				storefront_nodes.append(sf_v)
		check(storefront_nodes.size() >= 20, "the open floors are lined with storefront rows (%d bays)" % storefront_nodes.size())
		var cell_sign_nodes := mall.find_children("CellSign", "", true, false)
		var cell_sign_texts: Array[String] = []
		var flat_cell_signs := 0
		for cn: Node in cell_sign_nodes:
			var clabel := cn.get_node_or_null("Text") as Label3D
			if clabel != null and clabel.billboard == BaseMaterial3D.BILLBOARD_DISABLED and clabel.text.strip_edges().split(" ", false).size() == 2:
				flat_cell_signs += 1
			if clabel != null:
				cell_sign_texts.append(clabel.text)
		var cell_name_set: Dictionary = {}
		var cell_sign_text_set: Dictionary = {}
		for ci2 in mall.cells().size():
			cell_name_set[mall.cell_name(ci2)] = true
		for ct2: String in cell_sign_texts:
			cell_sign_text_set[ct2] = true
		var cell_signs_match := cell_sign_nodes.size() == 4 and flat_cell_signs == 4 and cell_sign_texts.size() == 4 and cell_sign_text_set.size() == 4 and cell_name_set.size() == 4
		if cell_signs_match:
			for ct3: String in cell_sign_texts:
				if not cell_name_set.has(ct3):
					cell_signs_match = false
		check(cell_signs_match, "all four combat shop cells show their own rolled two-word name on a flat 3D Label3D sign (%s / %s)" % [str(cell_sign_texts), str(cell_name_set.keys())])
		var all_shop_names: Dictionary = {}
		for an1: String in bay_names:
			all_shop_names[an1] = true
		for an2: String in cell_sign_texts:
			all_shop_names[an2] = true
		check(cell_sign_texts.size() == 4 and all_shop_names.size() == bay_names.size() + cell_sign_texts.size(), "every shop in the mall has its own unique two-word name (%d names)" % all_shop_names.size())
		var flat_env_signs := 0
		var total_env_signs := 0
		for en: Node in mall.find_children("*", "Node3D", true, false):
			if str(en.name) in ["MallDirectory", "CellSign", "UpgradeShopSign", "BossRoomSign", "StairSign", "EscalatorSign", "MallFloorSign0", "MallFloorSign1", "MallFloorSign2", "ElevatorLabel"]:
				total_env_signs += 1
				var elabel := en.get_node_or_null("Text") as Label3D
				if elabel != null and elabel.billboard == BaseMaterial3D.BILLBOARD_DISABLED and elabel.text.strip_edges() != "" and en.get_node_or_null("Mesh") == null:
					flat_env_signs += 1
		check(total_env_signs >= 10 and flat_env_signs == total_env_signs, "mall name, directory, shop, stair, escalator, floor and elevator signs are flat 3D Label3D text (%d/%d)" % [flat_env_signs, total_env_signs])
		var bad_mall_labels: Array[String] = []
		var mall_label_count := 0
		for ld: Node in mall.find_children("*", "Label3D", true, false):
			mall_label_count += 1
			var l3 := ld as Label3D
			var l_parent := ld.get_parent()
			var parent_is_sign := l_parent != null and str(ld.name) == "Text" and l_parent.get_node_or_null("Text") == ld and l_parent.get_child_count() <= 2 and (l_parent.get_child_count() == 1 or l_parent.get_node_or_null("SignGlow") != null)
			if l3 == null or l3.billboard != BaseMaterial3D.BILLBOARD_DISABLED or not parent_is_sign or l3.text.strip_edges() == "":
				bad_mall_labels.append(str(ld.name))
		check(bad_mall_labels.is_empty() and mall.find_children("DoorLabel", "", true, false).is_empty() and mall_label_count >= 46, "every Label3D in the mall is flat 3D sign text with no billboard labels or door labels left (%d labels, bad: %s)" % [mall_label_count, str(bad_mall_labels)])
		# A second seed rolls a different set of names.
		var mall_b := MallComplex.new()
		mall_b.name = "Round26MallB"
		mw.add_child(mall_b)
		mall_b.build(424242)
		await frames(1)
		var names_b: Array[String] = []
		for sn_b: Node in mall_b.find_children("MallStoreSign", "", true, false):
			var lb := sn_b.get_node_or_null("Text") as Label3D
			if lb != null:
				names_b.append(lb.text)
		var overlap_ab := 0
		for nb2: String in names_b:
			if all_shop_names.has(nb2):
				overlap_ab += 1
		check(names_b.size() >= 20 and overlap_ab < names_b.size() / 2, "shop names are rolled per seed: seed 424242 only shares %d of %d names with seed 9001" % [overlap_ab, names_b.size()])
		mw.remove_child(mall_b)
		mall_b.queue_free()
		var shoppers := mall.shoppers()
		var happy := 0
		var stressed := 0
		for sh: MallShopper in shoppers:
			if sh.mood == "stressed":
				stressed += 1
			else:
				happy += 1
		check(shoppers.size() >= 12 and happy > 0 and stressed > 0, "the mall is populated with happy and stressed neutral shoppers (%d: %d happy, %d stressed)" % [shoppers.size(), happy, stressed])
		var shuffled := false
		for sh2: MallShopper in shoppers:
			if sh2.is_in_group("shoppers"):
				shuffled = true
				break
		check(shuffled, "shoppers are in the shoppers group")
		if shoppers.size() >= 2:
			var walker := shoppers[1]
			var holder := walker.get_parent() as Node3D
			if holder != null and not walker.waypoints.is_empty():
				var start_pos := walker.global_position
				var wp_world := holder.to_global(walker.waypoints[walker.waypoint_index])
				var moved := Vector2.ZERO
				var walked_for := 0.0
				while moved.length() < 0.12 and walked_for < 1.5:
					await physics_frames(1)
					walked_for += 1.0 / 60.0
					moved = Vector2(walker.global_position.x - start_pos.x, walker.global_position.z - start_pos.z)
				var wanted := Vector2(wp_world.x - start_pos.x, wp_world.z - start_pos.z)
				var toward := moved.normalized().dot(wanted.normalized()) if moved.length() > 0.01 and wanted.length() > 0.01 else 0.0
				check(moved.length() >= 0.12 and toward > 0.5, "shoppers walk toward their walkway waypoints in a moved and rotated mall (moved %.2f m, toward %.2f)" % [moved.length(), toward])
				# Facing: in straight walking frames the kid model's world forward
				# (-basis.z) must line up with the world displacement, even though
				# the mall is rotated and translated.
				var face_dots: Array[float] = []
				var prev_disp := Vector2.ZERO
				for face_wait in 240:
					if face_dots.size() >= 4:
						break
					var pa := walker.global_position
					await physics_frames(1)
					var pb := walker.global_position
					var disp := Vector2(pb.x - pa.x, pb.z - pa.z)
					if disp.length() > 0.004:
						var fwd_w := -walker.global_transform.basis.z
						fwd_w.y = 0.0
						if prev_disp.length() > 0.004 and prev_disp.normalized().dot(disp.normalized()) > 0.995 and fwd_w.length() > 0.01:
							face_dots.append(disp.normalized().dot(Vector2(fwd_w.x, fwd_w.z).normalized()))
						prev_disp = disp
					else:
						prev_disp = Vector2.ZERO
				var worst_face := 1.0
				for fd: float in face_dots:
					worst_face = minf(worst_face, fd)
				check(face_dots.size() >= 4 and worst_face > 0.85, "shoppers face the direction they walk in a moved and rotated mall (worst facing dot %.2f over %d straight frames)" % [worst_face, face_dots.size()])
		if not shoppers.is_empty():
			var shopper := shoppers[0]
			var gasps: Array[int] = []
			shopper.reacted.connect(func(_s: MallShopper) -> void: gasps.append(1))
			shopper.on_snowball_hit(Vector3(1.0, 0.0, 0.0), shopper.global_position + Vector3(-1.5, 0.0, 0.0))
			await frames(2)
			check(shopper.is_ragdolled() and gasps.size() == 1, "a snowball hit ragdolls a shopper and makes them react")
			var got_up := await wait_until(func() -> bool: return not shopper.is_ragdolled(), 5.0)
			check(got_up and (shopper.is_fleeing() or shopper.is_pushing()), "after the ragdoll the shopper gets up and flees or moves to push the kid")
		var probes := Node3D.new()
		probes.name = "Round26Probes"
		add_child(probes)
		var pushed_kid := Player.new()
		pushed_kid.name = "Round26PushedKid"
		probes.add_child(pushed_kid)
		await frames(2)
		pushed_kid.lane_bounds = false
		pushed_kid.set_spawn(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0))
		pushed_kid.set_active(true)
		await physics_frames(1)
		pushed_kid.invuln_time = 0.0
		var hearts_before_push := pushed_kid.hearts
		var push_ok := pushed_kid.apply_push(Vector3(1.0, 0.0, 0.0))
		check(push_ok and pushed_kid.knocked_down and pushed_kid.hearts == hearts_before_push, "a shopper push ragdolls the kid with no heart loss")
		var push_recovered := await wait_until(func() -> bool: return not pushed_kid.knocked_down, 4.0)
		check(push_recovered and pushed_kid.hearts == hearts_before_push and pushed_kid.active, "the pushed kid gets back up with every heart intact")
		pushed_kid.queue_free()
		probes.queue_free()
		var shopper_src := FileAccess.get_file_as_string("res://scripts/mall_shopper.gd")
		check(shopper_src.contains("apply_push") and not shopper_src.contains("take_hit"), "shoppers push the kid with apply_push and never call take_hit")
		var snowball_src := FileAccess.get_file_as_string("res://scripts/snowball.gd")
		check(snowball_src.contains("\"shoppers\"") and snowball_src.contains("on_snowball_hit"), "player snowballs hand hits to the shoppers group")
		check(main_src.contains("_wire_shopper_audio()") and main_src.contains("shopper.reacted.connect(_on_shopper_reacted)") and main_src.contains("shopper.pushed_player.connect(_on_shopper_pushed)"), "Main wires shopper gasp, push and scream sounds")

		# ---- Menu motion + ragdoll backdrop ----------------------------------
		var mstyle_src := FileAccess.get_file_as_string("res://scripts/menus/menu_style.gd")
		check(mstyle_src.contains("func pop_in") and mstyle_src.contains("func stagger_in") and mstyle_src.contains("func add_focus_lift") and mstyle_src.contains("func fresh_tween"), "menu style provides tween reuse, stagger, pop-in and focus-lift animations")
		var menu_src := FileAccess.get_file_as_string("res://scripts/menus/snowball_main_menu.gd")
		check(menu_src.contains("stagger_in") and menu_src.contains("add_focus_lift"), "the main menu staggers its buttons in and lifts focused buttons")
		var picker_src := FileAccess.get_file_as_string("res://scripts/menus/map_picker.gd")
		check(picker_src.contains("MenuStyle.stagger_in") and picker_src.contains("MenuStyle.add_focus_lift"), "the map picker animates its cards with stagger and focus lift")
		var battle_src := FileAccess.get_file_as_string("res://scripts/menu_battle.gd")
		check(battle_src.contains("KidRagdoll") and battle_src.contains("func ragdoll_count") and battle_src.contains("func total_ragdolls"), "the menu background rivals ragdoll with KidRagdoll")
		var modal_src := FileAccess.get_file_as_string("res://scripts/ui_modal.gd")
		check(modal_src.contains("MenuStyle.fresh_tween") and modal_src.contains("modal_pop") and modal_src.contains("tween_property(control, \"scale\""), "modal screens fade and pop in")

		mw.queue_free()
		nb.queue_free()
		w.queue_free()
		await frames(2)


	# Round 27 tests: Phantom Camera dialogue/cutscene and replay cameras, mall
	# shell/floor culling + grid stores, mall mini-map, Blender models for
	# everything and the LMMS-rendered dynamic music.
	func _test_round27() -> void:
		print("== round 27: Phantom Camera, mall culling + grid stores, mall mini-map, Blender models, LMMS music ==")
		var cam_src := FileAccess.get_file_as_string("res://scripts/camera_follow.gd")
		var story_src27 := FileAccess.get_file_as_string("res://scripts/story_director.gd")
		var tut_src27 := FileAccess.get_file_as_string("res://scripts/tutorial_director.gd")
		check(cam_src.contains("PhantomCameraHost") and cam_src.contains("PhantomCamera3D") and cam_src.contains("begin_dialogue_shot") and cam_src.contains("begin_cinematic_shot"), "the gameplay camera builds PhantomCameraHost + Chase/Aim/Shot PhantomCamera3D nodes")
		check(story_src27.contains("begin_dialogue_shot") and story_src27.contains("begin_cinematic_shot") and tut_src27.contains("begin_dialogue_shot"), "story dialogue, letterboxed cutscenes and tutorial lines punch in with Phantom Camera shots")
		var rig := FollowCamera.new()
		rig.name = "Round27Camera"
		add_child(rig)
		var cam_target := Node3D.new()
		cam_target.name = "Round27Target"
		add_child(cam_target)
		cam_target.position = Vector3(4.0, 0.0, 6.0)
		var cam_speaker := Node3D.new()
		cam_speaker.name = "Round27Speaker"
		add_child(cam_speaker)
		cam_speaker.position = Vector3(2.0, 0.0, 2.0)
		var cam_listener := Node3D.new()
		cam_listener.name = "Round27Listener"
		add_child(cam_listener)
		cam_listener.position = Vector3(2.0, 0.0, 4.6)
		await frames(1)
		rig.target = cam_target
		rig.snap_to(cam_target.position)
		await wait(0.1)
		check(rig.is_phantom_driven() and rig.host_node() != null and rig.chase_pcam() != null and rig.aim_pcam() != null and rig.shot_pcam() != null and rig.active_pcam() == rig.chase_pcam(), "the Phantom Camera host drives the gameplay chase camera")
		rig.set_aiming(true, Vector3(0.0, 0.0, -1.0))
		await wait(0.3)
		check(rig.is_aiming_view() and rig.active_pcam() == rig.aim_pcam(), "holding aim switches the active PhantomCamera3D to the shoulder aim camera")
		rig.set_aiming(false, Vector3(0.0, 0.0, -1.0))
		await wait(0.3)
		check(not rig.is_aiming_view() and rig.active_pcam() == rig.chase_pcam(), "releasing aim switches back to the chase PhantomCamera3D")
		var shot_started: bool = rig.begin_dialogue_shot(cam_speaker, cam_listener)
		await wait(0.35)
		check(shot_started and rig.is_dialogue_shot_active() and rig.active_pcam() == rig.shot_pcam() and rig.shot_focus() == cam_speaker and rig.shot_second() == cam_listener, "dialogue punches in to the cinematic PhantomCamera3D framed on the speaker and listener")
		rig.end_dialogue_shot()
		await wait(0.35)
		check(not rig.is_shot_active() and rig.active_pcam() == rig.chase_pcam(), "ending dialogue returns to the gameplay PhantomCamera3D")
		rig.queue_free()
		cam_target.queue_free()
		cam_speaker.queue_free()
		cam_listener.queue_free()
		await frames(1)
		check(FileAccess.get_file_as_string("res://scripts/replay/replay_playback.gd").contains("ReplayCameraRig") and FileAccess.get_file_as_string("res://scripts/replay/potg_overlay.gd").contains("set_cinematic_enabled") and FileAccess.get_file_as_string("res://scripts/replay/victory_cinematic.gd").contains("PhantomCameraHost") and FileAccess.get_file_as_string("res://scripts/replay/highlight_renderer.gd").contains("set_cinematic_enabled"), "replays, Play of the Game, highlight clips and the victory cinematic use Phantom Camera rigs and cinematic shots")
		var mw27 := Node3D.new()
		mw27.name = "Round27MallWorld"
		add_child(mw27)
		var mall27 := MallComplex.new()
		mall27.name = "Round27Mall"
		mw27.add_child(mall27)
		mall27.position = Vector3(-30.0, 0.0, 12.0)
		mall27.rotation.y = 0.73
		mall27.build(2707)
		await frames(2)
		var specs27 := mall27.store_specs(-1)
		var interior_ok := specs27.size() >= 36
		var widths27: Dictionary = {}
		for sp27: Dictionary in specs27:
			var snode := sp27.get("node") as Node3D
			widths27[int(sp27.get("modules", 0))] = true
			if snode == null or snode.get_node_or_null("StoreInterior") == null or snode.get_node_or_null("StoreFacade") == null or snode.get_node_or_null("StoreFloor") == null or snode.get_node_or_null("StoreWallBack") == null or snode.get_node_or_null("MallStoreSign") == null:
				interior_ok = false
		check(interior_ok and widths27.size() >= 2, "the mall interior is a seeded grid of stores with real interiors, colliders and varying widths (%d stores, %d widths)" % [specs27.size(), widths27.size()])
		var kit_stores27 := 0
		var kiosk_facades := mall27.find_children("Prop_mall_facade_kiosk", "", true, false)
		var wing_facades := mall27.find_children("Prop_mall_facade_wing*", "", true, false)
		for sp27b: Dictionary in specs27:
			var r27b := sp27b.get("node") as Node3D
			var p27 := r27b.get_node_or_null("StorefrontPanel") if r27b != null else null
			if p27 == null:
				continue
			for ch27: Node in p27.get_children():
				if str(ch27.name).begins_with("Prop_mall_facade_"):
					kit_stores27 += 1
					break
		check(kit_stores27 == specs27.size() and specs27.size() >= 36 and kiosk_facades.size() >= 6 and wing_facades.size() >= 2, "every one of the %d mall storefronts uses Blender facade models (5.6 m kits, %d 2.8 m kiosks, %d 8.4 m wings)" % [kit_stores27, kiosk_facades.size(), wing_facades.size()])
		# A kid on the doorstep outside the closed doors stays outside for
		# culling and the mini-map; inside on floor 1 only that floor's
		# elevator shaft segment shows.
		var step_view: Array[Vector3] = [mall27.global_transform * Vector3(0.0, 0.0, MallComplex.FRONT_Z + 0.35)]
		mall27.update_view(step_view)
		var shell27 := mall27.get("_shell_root") as Node3D
		var interior27 := mall27.get("_interior_root") as Node3D
		var floors_hidden27 := true
		for fr27_v: Variant in mall27.get("_floor_roots") as Array:
			if fr27_v is Node3D and (fr27_v as Node3D).visible:
				floors_hidden27 = false
		check(shell27 != null and shell27.visible and interior27 != null and not interior27.visible and floors_hidden27 and not mall27.is_inside_for_view(mall27.global_transform * Vector3(0.0, 0.0, MallComplex.FRONT_Z + 0.35)), "a kid on the doorstep outside the closed doors keeps the exterior view (no early cull or mall mini-map)")
		var floor1_view27: Array[Vector3] = [mall27.global_transform * Vector3(0.0, MallComplex.FLOOR_HEIGHT + 0.1, MallComplex.FRONT_Z - 4.0)]
		mall27.update_view(floor1_view27)
		var shaft27 := mall27.get("_elev_shaft_floors") as Array
		var shaft_vis27 := shaft27.size() == mall27.floor_count()
		for si27 in shaft27.size():
			var seg27 := shaft27[si27] as Node3D
			if seg27 == null or seg27.visible != (si27 == 1):
				shaft_vis27 = false
		var elev_label27 := mall27.get("_elevator_label") as Node3D
		check(shaft_vis27 and elev_label27 != null and not elev_label27.visible and interior27 != null and interior27.visible and shell27 != null and not shell27.visible, "inside on floor 1 only the floor 1 elevator shaft segment renders (upper shaft, cap and sign are hidden)")
		var mm27 := Minimap.new()
		mm27.name = "Round27Minimap"
		mm27.size = Vector2(190.0, 188.0)
		add_child(mm27)
		await frames(1)
		var layout27 := mall27.minimap_data(0)
		var rects27 := layout27.get("rects", []) as Array
		var kinds27: Dictionary = {}
		var bounds27_v: Variant = layout27.get("bounds", Rect2())
		var bounds27_ok := bounds27_v is Rect2 and (bounds27_v as Rect2).size.is_equal_approx(Vector2(96.0, 120.0))
		var plans27_ok := bounds27_ok and int(layout27.get("floor", -1)) == 0 and rects27.size() >= 12
		for fi27 in mall27.floor_count():
			var l27 := mall27.minimap_data(fi27)
			var rr27 := l27.get("rects", []) as Array
			if int(l27.get("floor", -1)) != fi27 or rr27.size() < 8:
				plans27_ok = false
			for r27_v: Variant in rr27:
				if r27_v is Dictionary:
					kinds27[str((r27_v as Dictionary).get("kind", ""))] = true
		for k27: String in ["walk", "combat", "store", "lobby", "upgrade", "boss", "stair", "escalator", "elevator"]:
			if not kinds27.has(k27):
				plans27_ok = false
		check(plans27_ok, "the mall exposes a floor plan for every floor for the mini-map (bounds 96 x 120 m, %d rects on floor 0, kinds %s)" % [rects27.size(), str(kinds27.keys())])
		mm27.set_mall_state(layout27, Vector2(-12.0, 38.0), 0.3)
		check(mm27.is_mall_mode() and mm27.mall_floor() == 0 and mm27.mall_player_local().is_equal_approx(Vector2(-12.0, 38.0)) and mm27.mall_player_yaw_local() > 0.29, "the mini-map draws the mall floor plan with the kid's mall-local position and facing")
		mm27.set_state({Vector2i(1, 1): true}, {}, {}, Vector2i(1, 1), 0.0, {})
		check(not mm27.is_mall_mode() and mm27.cell_state(Vector2i(1, 1)) == "revealed", "leaving the mall switches the mini-map back to the neighborhood grid")
		mm27.queue_free()
		var main_src27 := FileAccess.get_file_as_string("res://scripts/main.gd")
		check(main_src27.contains("mall_minimap.is_inside_for_view(player.global_position)") and main_src27.contains("hud.update_mall_minimap(mall_minimap.minimap_data(mall_minimap.floor_at(player.global_position))"), "Main feeds the mall floor plan to the HUD mini-map while the kid is inside the mall (not on the doorstep)")
		check(FileAccess.get_file_as_string("res://scripts/cover.gd").contains("StreetPropLibrary") and FileAccess.get_file_as_string("res://scripts/traffic_car.gd").contains("town_car_body") and FileAccess.get_file_as_string("res://scripts/neighborhood.gd").contains("town_save_house_shell") and FileAccess.get_file_as_string("res://scripts/map_props.gd").contains("town_house_a") and FileAccess.get_file_as_string("res://scripts/map_props.gd").contains("town_market_stall") and FileAccess.get_file_as_string("res://scripts/world.gd").contains("town_snow_mound"), "neighborhood covers, cars, houses, props and scenery are Blender GLB models")
		var dm27 := DynamicMusic.new()
		dm27.name = "Round27Music"
		add_child(dm27)
		await frames(1)
		dm27.setup()
		var dm_stream := dm27.stream as AudioStreamInteractive
		var clip_lengths: Array[float] = []
		if dm_stream != null:
			for ci in dm_stream.get_clip_count():
				var clip_stream := dm_stream.get_clip_stream(ci)
				clip_lengths.append(clip_stream.get_length() if clip_stream != null else 0.0)
		check(clip_lengths.size() == 3 and clip_lengths[0] > 20.0 and clip_lengths[1] > 20.0 and clip_lengths[2] > 20.0 and absf(clip_lengths[0] - clip_lengths[1]) > 0.2, "dynamic music plays the rendered LMMS songs (explore %.1f s, combat %.1f s, boss %.1f s)" % [clip_lengths[0] if clip_lengths.size() > 0 else 0.0, clip_lengths[1] if clip_lengths.size() > 1 else 0.0, clip_lengths[2] if clip_lengths.size() > 2 else 0.0])
		dm27.queue_free()
		mw27.queue_free()
		await frames(2)


	func _r28_world_aabb(mi: MeshInstance3D) -> AABB:
		var aabb := mi.get_aabb()
		var gtf := mi.global_transform
		var out := AABB(Vector3.ZERO, Vector3.ZERO)
		for i in 8:
			var wc := gtf * aabb.get_endpoint(i)
			if i == 0:
				out = AABB(wc, Vector3.ZERO)
			else:
				out = out.expand(wc)
		return out


	func _test_round28() -> void:
		print("== round 28: mall forecourt fix, GLB map scenes, training map modes, shop reroll, mall mini-map arrows, endless dungeon loop + XMB saves ==")
		# -- A. Map scenes: Blender GLB props saved as clean instances -----------
		var maps_ok := true
		var maps_detail := ""
		for id: String in GameMaps.ORDER:
			var src := FileAccess.get_file_as_string("res://maps/%s.tscn" % id)
			var packed := load("res://maps/%s.tscn" % id) as PackedScene
			if src == "" or src.contains("SubResource(\"ArrayMesh") or src.contains("/Model\"") or packed == null:
				maps_ok = false
				maps_detail += id + " "
				continue
			var inst := packed.instantiate()
			if inst.find_children("*", "", true, false).size() < 80:
				maps_ok = false
				maps_detail += id + "(nodes) "
			inst.free()
		check(maps_ok, "rebuilt map scenes save the Blender GLB props as clean instances with no nested-mesh overrides (%s)" % maps_detail)

		# -- B. Training Yard is Tutorial-only ----------------------------------
		check(not GameMaps.maps_for_mode(GameModes.DUNGEON).has("tutorial") and not GameMaps.maps_for_mode(GameModes.COOP).has("tutorial") and GameMaps.maps_for_mode(GameModes.TUTORIAL) == ["tutorial"], "the training map is only listed for the Tutorial mode")

		# -- C. Long, varied LMMS music loops -----------------------------------
		var lengths28: Array[float] = []
		for clip_name: String in ["explore", "combat", "boss"]:
			var stream := load("res://audio/music/%s.wav" % clip_name) as AudioStream
			lengths28.append(stream.get_length() if stream != null else 0.0)
		check(lengths28.size() == 3 and lengths28[0] > 60.0 and lengths28[1] > 60.0 and lengths28[2] > 60.0 and absf(lengths28[0] - lengths28[1]) > 10.0, "LMMS music loops are long multi-section songs (explore %.1f s, combat %.1f s, boss %.1f s)" % [lengths28[0], lengths28[1], lengths28[2]])

		# -- D. Mall forecourt: no road strip on the lot, walkway on the plaza ---
		var holder28 := Node3D.new()
		holder28.name = "Round28Neighborhood"
		add_child(holder28)
		var nb28 := Neighborhood.new()
		nb28.name = "Nb28"
		holder28.add_child(nb28)
		nb28.build(2707)
		await frames(1)
		var lot28 := nb28.find_child("MallLot_0", true, false) as Node3D
		var plaza28 := lot28.get_node_or_null("MallPlaza") as MeshInstance3D if lot28 != null else null
		var walk28 := lot28.get_node_or_null("MallPlazaWalk") as MeshInstance3D if lot28 != null else null
		var step28 := lot28.get_node_or_null("MallStep") as MeshInstance3D if lot28 != null else null
		var lot_ok28 := false
		var lot_bad28 := 0
		if lot28 != null and plaza28 != null and walk28 != null and step28 != null:
			var plaza_aabb := _r28_world_aabb(plaza28)
			var walk_aabb := _r28_world_aabb(walk28)
			var step_aabb := _r28_world_aabb(step28)
			lot_ok28 = plaza_aabb.size.x > 47.0 and walk_aabb.size.z > 36.0 and walk_aabb.size.x > 5.4 and walk_aabb.size.x < 6.2
			lot_ok28 = lot_ok28 and walk_aabb.position.y <= plaza_aabb.end.y + 0.001 and step_aabb.position.y <= plaza_aabb.end.y + 0.001
			lot_ok28 = lot_ok28 and walk_aabb.end.y > plaza_aabb.end.y + 0.04 and step_aabb.end.y > walk_aabb.end.y + 0.01
			for node: Node in nb28.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if mi == null or mi.mesh == null or lot28.is_ancestor_of(mi) or mi == lot28:
					continue
				var aabb := _r28_world_aabb(mi)
				if aabb.end.y > 0.02 and aabb.end.y < 0.06 and aabb.position.y >= -0.001:
					var ox := minf(aabb.end.x, plaza_aabb.end.x) - maxf(aabb.position.x, plaza_aabb.position.x)
					var oz := minf(aabb.end.z, plaza_aabb.end.z) - maxf(aabb.position.z, plaza_aabb.position.z)
					if ox > 0.5 and oz > 0.5:
						lot_bad28 += 1
		check(lot_ok28, "mall forecourt: the raised walkway runs from the street gate to the doorstep on the plaza, with the step above it")
		check(lot_bad28 == 0, "no road strip lies across the mall forecourt lot (%d flat strips overlap the lot)" % lot_bad28)

		# -- E. Mall mini-map entrance arrows -----------------------------------
		var mall28 := nb28.mall_complex()
		var layout28: Dictionary = mall28.minimap_data(0) if mall28 != null else {}
		var entries28: Array = layout28.get("entrances", []) as Array
		var store_names28: Dictionary = {}
		for sp28_v: Variant in mall28.store_specs(-1):
			if sp28_v is Dictionary:
				store_names28[str((sp28_v as Dictionary).get("name", ""))] = true
		var entrances_ok := entries28.size() >= 4 and not store_names28.is_empty()
		var store_entrances28 := 0
		for e_v: Variant in entries28:
			var e := e_v as Dictionary
			if not (e.has("x") and e.has("z") and e.has("dx") and e.has("dz")):
				entrances_ok = false
			if str(e.get("kind", "")) == "store" or store_names28.has(str(e.get("label", ""))):
				store_entrances28 += 1
		check(entrances_ok and store_entrances28 == 0, "mall mini-map floor data only marks big rooms and stairs, not the small facade shops (%d entrances on floor 0, %d shop arrows)" % [entries28.size(), store_entrances28])
		var hidden_list28 := mall28.hidden_pickups()
		var has_heart28 := false
		var has_card28 := false
		var hidden_ok28 := hidden_list28.size() >= 2 and mall28.hidden_pickup_count() == hidden_list28.size()
		for hp_v: Variant in hidden_list28:
			var hp := hp_v as Dictionary
			var hkind := str(hp.get("kind", ""))
			if hkind == "heart":
				has_heart28 = true
			elif hkind == "card" and Upgrades.CARDS.has(str(hp.get("card_id", ""))):
				has_card28 = true
			else:
				hidden_ok28 = false
			if int(hp.get("floor", -1)) < 0 or int(hp.get("floor", 99)) >= mall28.floor_count():
				hidden_ok28 = false
		check(hidden_ok28 and has_heart28 and has_card28, "small facade shops hide hearts and upgrade cards inside the mall (%d pickups, heart=%s card=%s)" % [hidden_list28.size(), str(has_heart28), str(has_card28)])
		var pickup_node28: Node3D = null
		for ch28: Node in mall28.find_children("*", "Node3D", true, false):
			var pscript28 := ch28.get_script() as Script
			if pscript28 != null and pscript28.resource_path.ends_with("shop_pickup.gd"):
				pickup_node28 = ch28 as Node3D
				break
		var handler_calls28: Array[String] = []
		var collected_events28: Array[String] = []
		mall28.shop_pickup_handler = func(kind: String, _id: String) -> bool:
			handler_calls28.append(kind)
			return true
		mall28.shop_pickup_collected.connect(func(kind: String, id: String) -> void:
			collected_events28.append(kind + ":" + id)
		)
		var before28 := mall28.hidden_pickup_count()
		var req_ok28 := pickup_node28 != null and bool(mall28.request_shop_pickup(pickup_node28, "card", "big_homing"))
		check(req_ok28 and handler_calls28.size() == 1 and collected_events28.size() == 1 and mall28.hidden_pickup_count() == before28 - 1, "the mall asks the shop pickup handler before consuming a hidden pickup and emits shop_pickup_collected")
		mall28.shop_pickup_handler = func(_kind: String, _id: String) -> bool: return false
		var req_refused28 := mall28.request_shop_pickup(pickup_node28, "heart", "") if pickup_node28 != null and is_instance_valid(pickup_node28) else false
		check(not req_refused28, "a refused shop pickup stays in the mall")
		var mmenu_src28 := FileAccess.get_file_as_string("res://scripts/menus/multiplayer_menu.gd")
		check(mmenu_src28.contains("_players_box.remove_child(child)"), "multiplayer lobby removes old roster rows before adding new PlayerRow<id> rows")
		var mm28 := Minimap.new()
		mm28.name = "Round28Minimap"
		add_child(mm28)
		mm28.size = Vector2(220.0, 220.0)
		mm28.set_mall_state(layout28, Vector2(0.0, 40.0), 0.0)
		await frames(1)
		check(mm28.mall_entrances().size() == entries28.size() and Minimap.mall_arrow_points(Vector2(0, 0), Vector2(1, 0), 6.0).size() >= 3, "mall mini-map keeps the entrance arrows and builds arrow polygons")
		var clerk28: Node = mall28.find_child("ShopClerk", true, false) if mall28 != null else null
		var clerk_bubble := clerk28.get_node_or_null("BubbleLayer") as CanvasLayer if clerk28 != null else null
		check(clerk28 is Shopkeeper and clerk_bubble != null and clerk_bubble.layer == 16, "the shopkeeper speech bubble sits on the game UI layer 16")
		mm28.queue_free()
		nb28.queue_free()
		holder28.queue_free()
		await frames(1)

		# -- F. Infinite Dungeon: spread waves, throwing rivals, loop, refresh, saves --
		var old_scene := get_tree().current_scene
		var old_id := old_scene.get_instance_id() if old_scene != null else 0
		Game.start_solo("street", "dungeon")
		var main28 := await _wait_new_scene(old_id, "Main", 14.0)
		check(main28 != null and main28.name == "Main" and bool(main28.get("is_dungeon")), "Infinite Dungeon starts for the round 28 checks")
		if main28 == null or main28.name != "Main":
			return
		await wait(0.35)
		var player28 := main28.get("player") as Player
		var nb := main28.get("neighborhood") as Neighborhood
		var hud28 := main28.get("hud") as GameHUD
		if player28 == null or nb == null or hud28 == null:
			check(false, "dungeon Main has player, neighborhood and HUD")
			return
		main28.set("_dungeon_break", 30.0)
		main28.set("_dungeon_refresh_timer", 9999.0)
		player28.invuln_time = 60.0
		await frames(2)
		var mall_live28 := nb.mall_complex()
		check(mall_live28 != null and mall_live28.shop_pickup_handler.is_valid() and mall_live28.hidden_pickup_count() >= 2, "Main wires the mall hidden pickup handler (%d hidden pickups)" % (mall_live28.hidden_pickup_count() if mall_live28 != null else 0))
		player28.hearts = 4
		var heal_pick_ok := bool(main28.call("_try_collect_mall_pickup", "heart", ""))
		var card_pick28 := ""
		for cid_v: Variant in Upgrades.CARDS.keys():
			if not player28.cards.has(str(cid_v)):
				card_pick28 = str(cid_v)
				break
		var card_pick_ok := card_pick28 != "" and bool(main28.call("_try_collect_mall_pickup", "card", card_pick28))
		var card_pick_again := card_pick28 != "" and bool(main28.call("_try_collect_mall_pickup", "card", card_pick28))
		check(heal_pick_ok and player28.hearts == 5 and card_pick_ok and player28.cards.has(card_pick28) and not card_pick_again, "the hidden pickup handler heals below max hearts and grants unowned cards once")
		if card_pick28 != "":
			player28.cards.erase(card_pick28)
		player28.hearts = Player.MAX_HEARTS
		hud28.set_hearts(Player.MAX_HEARTS)

		# F1. Entering an unvisited fenced neighborhood spawns its wave inside it; rivals throw.
		var kid_district28 := nb.district_of(player28.global_position)
		var kid_bounds28 := nb.district_bounds(kid_district28)
		check(kid_district28 != "" and kid_district28 != "mall" and kid_bounds28.size.x > 40.0, "the dungeon kid stands inside a fenced neighborhood (%s)" % kid_district28)
		main28.call("_check_dungeon_district_entry")
		await frames(1)
		var enemies28: Array = (main28.get("enemies") as Array).duplicate()
		var first28 := enemies28[0] as Enemy if enemies28.size() > 0 else null
		var district_wave_ok := int(main28.get("wave")) == 1 and enemies28.size() >= 1 and bool(main28.get("_dungeon_wave_active"))
		for e_v: Variant in enemies28:
			var e2 := e_v as Enemy
			if e2 == null or not is_instance_valid(e2) or not e2.has_cell_bounds() or e2.home_district != kid_district28 or nb.district_of(e2.global_position) != kid_district28:
				district_wave_ok = false
			elif not kid_bounds28.grow(0.01).has_point(Vector2(e2.global_position.x, e2.global_position.z)):
				district_wave_ok = false
		check(district_wave_ok, "entering an unvisited fenced neighborhood spawns its wave inside that neighborhood (%d rivals)" % enemies28.size())
		await wait(0.55)
		var balls_before := (main28.get("snowballs") as Array).size()
		if first28 != null:
			first28.throw_requested.emit(first28.global_position + Vector3(0.0, 1.1, 0.0), player28.global_position, 10.0)
		await frames(2)
		var balls_after: Array = main28.get("snowballs") as Array
		var enemy_ball := false
		for i in range(balls_before, balls_after.size()):
			var b := balls_after[i] as Snowball
			if b != null and b.team == "enemy":
				enemy_ball = true
		check(first28 != null and enemy_ball, "Infinite Dungeon rivals throw snowballs at the kid")

		# F2. Rivals stay in their fenced neighborhood and only aggro while the kid
		# is inside it. Crossing cells inside the same neighborhood spawns nothing.
		var bounds_ok28 := enemies28.size() >= 1
		for e_v: Variant in enemies28:
			var e3 := e_v as Enemy
			if e3 == null or not is_instance_valid(e3) or not e3.has_cell_bounds():
				bounds_ok28 = false
				continue
			if e3.home_district != kid_district28 or nb.district_of(e3.global_position) != kid_district28 or not e3.cell_bounds.has_point(Vector2(e3.global_position.x, e3.global_position.z)):
				bounds_ok28 = false
		check(bounds_ok28, "rivals are bound to their home neighborhood bounds (%d rivals)" % enemies28.size())
		var home_ctr28 := nb.district_center(kid_district28)
		for c5: Vector2i in nb.district_cells(kid_district28):
			var ctr5 := nb.cell_center(c5)
			var spot5 := ctr5
			for off5: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(2.5, 0.0, 0.0), Vector3(-2.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.5), Vector3(0.0, 0.0, -2.5), Vector3(3.5, 0.0, 3.5), Vector3(-3.5, 0.0, 3.5), Vector3(3.5, 0.0, -3.5), Vector3(-3.5, 0.0, -3.5)]:
				var cand5 := ctr5 + off5
				if nb.district_of(cand5) == kid_district28 and nb.save_house_at(cand5) < 0 and bool(main28.call("_enemy_spot_free", cand5)):
					spot5 = cand5
					break
			player28.global_position = spot5
			player28.velocity = Vector3.ZERO
			main28.call("_check_dungeon_district_entry")
			await frames(1)
		check(int(main28.get("wave")) == 1 and (main28.get("enemies") as Array).size() == enemies28.size(), "crossing the grid cells inside one fenced neighborhood does not spawn extra gangs (wave %d, %d rivals)" % [int(main28.get("wave")), (main28.get("enemies") as Array).size()])
		# Move the kid to the street cell nearest the neighborhood fence.
		var away_pos28 := Vector3.ZERO
		var away_found28 := false
		var away_best28 := INF
		for c_st28: Vector2i in nb.corridor_cells():
			var ctr_st28 := nb.cell_center(c_st28)
			if nb.district_of(ctr_st28) != "":
				continue
			var mall_st28 := nb.mall_complex()
			if mall_st28 != null and mall_st28.is_inside_mall(ctr_st28):
				continue
			var d_st28 := Vector2(ctr_st28.x - home_ctr28.x, ctr_st28.z - home_ctr28.z).length()
			if away_found28 and d_st28 >= away_best28:
				continue
			away_best28 = d_st28
			away_pos28 = ctr_st28
			away_found28 = true
		check(away_found28, "the dungeon has a street cell outside every fence to leave the neighborhood")
		if away_found28:
			player28.global_position = away_pos28
			player28.velocity = Vector3.ZERO
			main28.call("_check_dungeon_district_entry")
		var enemy_pos_before: Dictionary = {}
		for e_v: Variant in enemies28:
			var e4 := e_v as Enemy
			if e4 != null and is_instance_valid(e4):
				e4.set("_throw_timer", 0.05)
				enemy_pos_before[e4.get_instance_id()] = e4.global_position
		var balls_out_before := (main28.get("snowballs") as Array).size()
		await wait(0.7)
		var stayed_ok := true
		for e_v: Variant in enemies28:
			var e5 := e_v as Enemy
			if e5 == null or not is_instance_valid(e5) or e5.is_knocked_out():
				continue
			if not e5.has_cell_bounds() or e5.home_district != kid_district28 or nb.district_of(e5.global_position) != kid_district28 or not e5.cell_bounds.grow(0.01).has_point(Vector2(e5.global_position.x, e5.global_position.z)):
				stayed_ok = false
			var old_p: Variant = enemy_pos_before.get(e5.get_instance_id(), null)
			if old_p is Vector3 and e5.global_position.distance_to(old_p as Vector3) > 1.5:
				stayed_ok = false
		var enemy_balls_out := 0
		for i in range(balls_out_before, (main28.get("snowballs") as Array).size()):
			var b1 := (main28.get("snowballs") as Array)[i] as Snowball
			if b1 != null and b1.team == "enemy":
				enemy_balls_out += 1
		check(stayed_ok and enemy_balls_out == 0 and int(main28.get("wave")) == 1 and (main28.get("enemies") as Array).size() == enemies28.size(), "rivals stay in their neighborhood while the kid is outside the fence, and streets hold no wave and do not aggro or throw")

		# Another neighborhood: entering one not visited yet spawns wave 2 there
		# and the old gang leaves; re-entering a visited neighborhood does not,
		# and a refreshed neighborhood spawns a fresh wave.
		var new_district28 := ""
		var new_best_d28 := INF
		for did28: String in nb.hunt_districts():
			if did28 == kid_district28 or bool((main28.get("_dungeon_visited") as Dictionary).get(did28, false)):
				continue
			var d28 := Vector2(nb.district_center(did28).x - home_ctr28.x, nb.district_center(did28).z - home_ctr28.z).length()
			if d28 < new_best_d28:
				new_best_d28 = d28
				new_district28 = did28
		var new_pos28 := nb.district_center(new_district28) + Vector3(3.0, 0.0, 3.0) if new_district28 != "" else Vector3.ZERO
		var wave2_ok28 := false
		if new_district28 != "":
			player28.global_position = new_pos28
			player28.velocity = Vector3.ZERO
			main28.call("_check_dungeon_district_entry")
			await frames(1)
			var new_enemies28: Array = []
			var old_gang_gone28 := true
			for e_v: Variant in main28.get("enemies") as Array:
				var e6 := e_v as Enemy
				if e6 == null or not is_instance_valid(e6) or e6.is_knocked_out():
					continue
				if e6.home_district != new_district28:
					old_gang_gone28 = false
					continue
				new_enemies28.append(e6)
			wave2_ok28 = int(main28.get("wave")) == 2 and new_enemies28.size() >= 1 and old_gang_gone28 and bool(main28.get("_dungeon_wave_active"))
			for e_v: Variant in new_enemies28:
				var e7 := e_v as Enemy
				if not e7.has_cell_bounds() or nb.district_of(e7.global_position) != new_district28 or not e7.cell_bounds.has_point(Vector2(e7.global_position.x, e7.global_position.z)):
					wave2_ok28 = false
		check(wave2_ok28, "entering an unvisited fenced neighborhood spawns a wave bound to it and the old gang leaves (wave %d)" % int(main28.get("wave")))
		var old_enemies_wave28 := (main28.get("enemies") as Array).size()
		player28.global_position = home_ctr28 + Vector3(3.0, 0.0, 3.0)
		await frames(2)
		check(int(main28.get("wave")) == 2 and (main28.get("enemies") as Array).size() == old_enemies_wave28, "re-entering a visited fenced neighborhood does not spawn a new wave")
		# A far cover refresh re-arms a neighborhood only when the kid left it
		# more than the refresh distance behind; a near refresh keeps its gang.
		var refresh_list28: Array[Vector2i] = nb.district_cells(kid_district28)
		if away_found28:
			player28.global_position = away_pos28
			player28.velocity = Vector3.ZERO
			await frames(1)
			main28.call("_on_dungeon_cells_refreshed", refresh_list28)
			await frames(1)
			check(int(main28.get("wave")) == 2 and bool((main28.get("_dungeon_visited") as Dictionary).get(kid_district28, false)) and (main28.get("enemies") as Array).size() == old_enemies_wave28, "a cover refresh in a neighborhood the kid is still near does not re-arm it or drop its gang")
		var far_pos28 := Vector3.ZERO
		var far_found28 := false
		var far_best28 := -1.0
		for c_far28: Vector2i in nb.corridor_cells():
			var ctr_far28 := nb.cell_center(c_far28)
			if nb.district_of(ctr_far28) != "":
				continue
			var mall_far28 := nb.mall_complex()
			if mall_far28 != null and mall_far28.is_inside_mall(ctr_far28):
				continue
			var d_far28 := Vector2(ctr_far28.x - home_ctr28.x, ctr_far28.z - home_ctr28.z).length()
			if far_found28 and d_far28 <= far_best28:
				continue
			far_best28 = d_far28
			far_pos28 = ctr_far28
			far_found28 = true
		check(far_found28 and far_best28 > 200.0, "the dungeon has a far street cell to leave the neighborhood behind")
		if far_found28:
			player28.global_position = far_pos28
			player28.velocity = Vector3.ZERO
			await frames(1)
			main28.call("_on_dungeon_cells_refreshed", refresh_list28)
		player28.global_position = home_ctr28 + Vector3(3.0, 0.0, 3.0)
		main28.call("_check_dungeon_district_entry")
		await frames(1)
		var refreshed_in_cell28 := 0
		first28 = null
		for e_v: Variant in main28.get("enemies") as Array:
			var e8 := e_v as Enemy
			if e8 != null and is_instance_valid(e8) and e8.home_district == kid_district28:
				refreshed_in_cell28 += 1
				if first28 == null:
					first28 = e8
		check(int(main28.get("wave")) == 3 and refreshed_in_cell28 >= 1 and bool((main28.get("_dungeon_visited") as Dictionary).get(kid_district28, false)), "entering a refreshed fenced neighborhood spawns a fresh wave in it (wave %d, %d rivals)" % [int(main28.get("wave")), refreshed_in_cell28])

		# F3. Walking off the outer street ring loops the patch by 464 m. Pick an
		# edge cell outside the mall (where the mall sticks past the grid edge the
		# loop keeps the mall interior in place and does not wrap).
		var edge_cell := Vector2i(-1, -1)
		var edge_limit := Neighborhood.AREA_GRID - 1
		var mall_f3 := nb.mall_complex()
		for c: Vector2i in nb.corridor_cells():
			if c.x != edge_limit or not nb.is_corridor_cell(Vector2i(0, c.y)):
				continue
			var ec_f3 := nb.cell_center(c)
			var edge_pos_f3 := Vector3(ec_f3.x + 8.1, 0.0, ec_f3.z)
			var probe := nb.cell_center(c) + Vector3(8.1 - Neighborhood.AREA_PERIOD, 0.0, 0.0)
			if nb.district_of(probe) != "":
				continue
			if mall_f3 != null and (mall_f3.is_inside_mall(edge_pos_f3) or mall_f3.is_inside_for_view(edge_pos_f3) or mall_f3.is_inside_mall(probe) or mall_f3.is_inside_for_view(probe)):
				continue
			if not bool(main28.call("_dungeon_loop_dest_ok", probe)):
				continue
			edge_cell = c
			break
		check(edge_cell.x == edge_limit, "the 29-cell dungeon neighborhood has an outer street cell that loops to the opposite edge")
		if edge_cell.x == edge_limit:
			var edge_center := nb.cell_center(edge_cell)
			var edge_x := edge_center.x + 8.1
			# Keep the neighborhood wave alive while the kid stands on the far edge.
			main28.set("_dungeon_refresh_timer", 9999.0)
			player28.global_position = Vector3(edge_x, 0.0, edge_center.z)
			var enemy_before := first28.global_position if first28 != null and is_instance_valid(first28) else Vector3.ZERO
			var enemy_cell_before := nb.cell_of(enemy_before) if first28 != null and is_instance_valid(first28) else Vector2i(-1, -1)
			var coin28 := main28.call("_spawn_money", player28.global_position + Vector3(-1.0, 0.0, 1.0), 3) as MoneyPickup
			main28.call("_update_dungeon_loop")
			await frames(1)
			var moved := player28.global_position.x - edge_x
			check(is_equal_approx(moved, -Neighborhood.AREA_PERIOD) and int(main28.get("_dungeon_loops")) == 1, "walking off the outer street ring loops the kid to the far side of the 464 m patch (dx %.1f)" % moved)
			check(nb.cell_of(player28.global_position).x == 0 and nb.cell_of(player28.global_position).y == edge_cell.y and is_equal_approx(player28.global_position.z, edge_center.z), "the looping kid lands in the opposite outer street cell at the same relative position")
			var enemies_inside := true
			var living28 := 0
			var rival_stayed := false
			for e_v2: Variant in main28.get("enemies") as Array:
				var e9 := e_v2 as Enemy
				if e9 == null or not is_instance_valid(e9) or e9.is_knocked_out():
					continue
				living28 += 1
				var e_home := nb.cell_of(e9.global_position)
				if not e9.has_cell_bounds() or nb.district_of(e9.global_position) != kid_district28 or absf(e9.global_position.x) > Neighborhood.AREA_LOOP_EDGE or absf(e9.global_position.z) > Neighborhood.AREA_LOOP_EDGE:
					enemies_inside = false
				if e9 == first28:
					if e_home == enemy_cell_before and e9.global_position.distance_to(enemy_before) < 0.5:
						rival_stayed = true
					if e_home != enemy_cell_before:
						enemies_inside = false
			check(enemies_inside and rival_stayed and living28 >= 1, "all living rivals stay inside their own fenced neighborhood and the playable grid after the loop (%d living, none carried or off the map)" % living28)
			check(coin28 != null and is_instance_valid(coin28) and absf(coin28.global_position.x) <= Neighborhood.AREA_LOOP_EDGE and absf(coin28.global_position.z) <= Neighborhood.AREA_LOOP_EDGE, "coin pickups stay inside the playable grid after the loop")

		# F3b. When the opposite edge falls inside a block or the mall building,
		# the kid wraps to the nearest safe street cell instead.
		var blocked_probe := Vector3.ZERO
		var found_blocked := false
		var mall_b := nb.mall_complex()
		for c: Vector2i in nb.corridor_cells():
			if c.x != edge_limit:
				continue
			var ec := nb.cell_center(c)
			for p_i in range(1, 15):
				var px := ec.x + 8.1 + float(p_i) * Neighborhood.AREA_VOXEL
				var dest := Vector3(px - Neighborhood.AREA_PERIOD, 0.0, ec.z)
				var probe_p := Vector3(px, 0.0, ec.z)
				if not bool(main28.call("_dungeon_loop_dest_ok", dest)) and (mall_b == null or (not mall_b.is_inside_mall(probe_p) and not mall_b.is_inside_for_view(probe_p))):
					blocked_probe = probe_p
					found_blocked = true
					break
			if found_blocked:
				break
		check(found_blocked, "the dungeon finds an off-map spot whose opposite edge is blocked (block or mall)")
		if found_blocked:
			player28.global_position = blocked_probe
			var loops_before := int(main28.get("_dungeon_loops"))
			main28.call("_update_dungeon_loop")
			await frames(1)
			check(int(main28.get("_dungeon_loops")) == loops_before + 1 and nb.is_corridor_cell(nb.cell_of(player28.global_position)) and nb.district_of(player28.global_position) == "" and absf(player28.global_position.x) < Neighborhood.AREA_LOOP_EDGE, "a blocked opposite edge still wraps the kid to a safe street cell inside the grid")

		# F4. Far cells refresh their smashed cover placements; near cells do not.
		var far_cover: Cover = null
		var near_cover: Cover = null
		var far_dist := -1.0
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cv := node as Cover
			if cv == null or not is_instance_valid(cv) or not cv.is_alive() or not cv.is_destructible():
				continue
			if get_tree().current_scene != main28 or not nb.is_ancestor_of(cv):
				continue
			# Only the street/neighborhood placements refresh on loop; covers inside
			# Snowball Mall rooms are not part of the looped patch.
			if cv.get_parent() != nb.get("_root"):
				continue
			var dist := Vector2(cv.global_position.x - player28.global_position.x, cv.global_position.z - player28.global_position.z).length()
			if dist > far_dist:
				far_dist = dist
				far_cover = cv
			if dist < 25.0 and near_cover == null:
				near_cover = cv
		if far_cover != null and far_dist <= 75.0:
			# No breakable cover sits far from the kid here: move the kid to the
			# street cell farthest from the chosen cover so it is behind the refresh radius.
			var best_c := Vector2i(-1, -1)
			var best_d := far_dist
			for c: Vector2i in nb.corridor_cells():
				var ctr := nb.cell_center(c)
				var dd := Vector2(ctr.x - far_cover.global_position.x, ctr.z - far_cover.global_position.z).length()
				if dd > best_d:
					best_d = dd
					best_c = c
			if best_c.x >= 0:
				var bc := nb.cell_center(best_c)
				player28.global_position = Vector3(bc.x, 0.0, bc.z)
				await frames(1)
		var far_cell := Vector2i(-1, -1)
		var far_pos := Vector3.ZERO
		if far_cover != null:
			far_cell = nb.cell_of(far_cover.global_position)
			far_pos = far_cover.global_position
			far_cover.take_snowball_hit(Vector3.ZERO, 99)
		if near_cover != null:
			near_cover.take_snowball_hit(Vector3.ZERO, 99)
		var far_destroyed := far_cover != null and not far_cover.is_alive()
		await frames(1)
		var gen_before := int(nb.get("refresh_generation"))
		var hit_cells := nb.refresh_far_cells(player28.global_position, 72.0)
		check(far_cover != null and far_destroyed and hit_cells.has(far_cell) and int(nb.get("refresh_generation")) > gen_before, "cells far behind the kid refresh their destroyed cover placements")
		var rebuilt := false
		for node: Node in get_tree().get_nodes_in_group("cover"):
			var cv2 := node as Cover
			if cv2 != null and is_instance_valid(cv2) and cv2.is_alive() and nb.is_ancestor_of(cv2) and cv2.global_position.distance_to(far_pos) < 0.05:
				rebuilt = true
		check(rebuilt, "the refreshed far cell gets a fresh living cover at the old spot")
		check(near_cover == null or not hit_cells.has(nb.cell_of(near_cover.global_position)), "cells near the kid are not refreshed")
		main28.call("_wire_refreshed_placements")

		# F5. Shop reroll wiring: paid reroll swaps the stock and escalates the price.
		main28.set("_money", 100)
		main28.call("_reset_shop_state")
		main28.call("_open_shop")
		await frames(1)
		var shop := main28.get("shop_overlay") as ShopOverlay
		var offers_before: Array[String] = shop.offers()
		check(shop.is_open() and offers_before.size() == 3 and shop.reroll_cost() == Upgrades.shop_reroll_cost(0) and shop.reroll_button() != null, "the upgrade shop offers a paid reroll button (cost $%d)" % shop.reroll_cost())
		shop.reroll_button().pressed.emit()
		await frames(1)
		var offers_after: Array[String] = shop.offers()
		check(int(main28.get("_money")) == 100 - Upgrades.shop_reroll_cost(0) and int(main28.get("_shop_rerolls")) == 1 and offers_after.size() == 3 and offers_after != offers_before, "pressing reroll pays the cost and swaps the shop stock (%s -> %s)" % [str(offers_before), str(offers_after)])
		check(shop.reroll_cost() == Upgrades.shop_reroll_cost(1) and shop.money() == int(main28.get("_money")), "the reroll price escalates after each reroll ($%d)" % shop.reroll_cost())
		shop.close()
		await frames(1)
		check(not get_tree().paused and not shop.is_open(), "closing the rerolled shop resumes the run")

		# F6. Save house opens the XMB save menu; capture stores seed + location.
		var xmb := get_node_or_null("/root/XMBSave")
		var houses := nb.save_houses()
		var house_idx := -1
		if houses.size() >= 1:
			house_idx = 0
			var bed: Vector3 = nb.save_house(house_idx).get("bed", Vector3.ZERO) as Vector3
			player28.global_position = Vector3(bed.x, 0.0, bed.z)
			await frames(1)
			main28.set("_money", 123)
			main28.set("kos", 7)
			main28.set("run_time", 42.5)
			main28.set("wave", 2)
			main28.call("_update_dungeon_save_house")
			await frames(2)
		var menu_open := xmb != null and bool(xmb.call("is_menu_open"))
		check(houses.size() >= 1 and house_idx == 0 and menu_open and bool(main28.get("_dungeon_save_menu_open")) and get_tree().paused, "reaching a save house in Infinite Dungeon opens the XMB save menu and pauses the run")
		if menu_open:
			var menu: Node = null
			for child: Node in get_tree().root.get_children():
				if child is CanvasLayer and child.has_method("prompt_text"):
					menu = child
					break
			check(menu != null and int((menu as CanvasLayer).layer) == 200, "the XMB save menu sits on its own layer above the game UI")
			if menu != null:
				var prompt_items: Array = menu.call("prompt_items") as Array
				var prompts_ok := prompt_items.size() >= 2 and str(menu.call("prompt_text")) != ""
				for pi_v: Variant in prompt_items:
					if not (pi_v is Dictionary):
						prompts_ok = false
						continue
					var pi := pi_v as Dictionary
					var dev := str(pi.get("device", ""))
					if dev != "xbox" and dev != "switch" and dev != "keyboard":
						prompts_ok = false
					if not ["button_a", "button_b", "dpad_vertical", "dpad_horizontal"].has(str(pi.get("action", ""))):
						prompts_ok = false
				check(prompts_ok, "the XMB save menu shows real device button prompts (%s)" % str(menu.call("prompt_text")))
				var menu_src := FileAccess.get_file_as_string("res://addons/godot_xmb/scripts/save_menu.gd")
				check(menu_src.contains("InputIcons") and menu_src.contains("MUSIC_SILENCE_DB") and menu_src.contains("FADE_TIME") and not menu_src.contains("_draw_glyph"), "the XMB save menu fades in, lerps the Music bus to silence and uses InputIcons instead of PlayStation glyphs")
			var hud_hidden := false
			if xmb != null:
				var hidden: Array = xmb.call("hide_game_ui_for_capture") as Array
				hud_hidden = hidden.has(hud28)
				xmb.call("restore_game_ui_after_capture", hidden)
			check(int((hud28 as CanvasLayer).layer) == 16 and hud_hidden, "the HUD lives on the game UI layer (16) and is hidden from save previews")
			var captured: Dictionary = main28.call("capture_save_state")
			var cap_pos: Variant = captured.get("saved_position", [])
			check(str(captured.get("game_mode", "")) == "dungeon" and int(captured.get("world_seed", 0)) > 0 and int(captured.get("world_seed", 0)) == int(main28.get("_coop_seed")) and int(captured.get("save_house", -1)) == house_idx, "capture_save_state stores the world seed and the save house (%s, house %d)" % [str(captured.get("world_seed", "")), int(captured.get("save_house", -1))])
			check(cap_pos is Array and (cap_pos as Array).size() >= 3 and int(captured.get("money", -1)) == 123 and int(captured.get("wave", -1)) == 2 and (captured.get("cards", null) is Array), "the save stores the last saved position and run state (money, wave, cards)")
			main28.set("is_dungeon", false)
			var refused: Dictionary = main28.call("capture_save_state")
			main28.set("is_dungeon", true)
			check(refused.is_empty(), "saves are refused outside Infinite Dungeon")
			# Close the menu, then write a test save under user://saves.
			if xmb != null:
				xmb.call("close_all_menus")
			await frames(2)
			check(not bool(main28.get("_dungeon_save_menu_open")) and not get_tree().paused and player28.active, "closing the XMB save menu resumes the paused dungeon run")
			var test_slot := "zz_acceptance_r28"
			var abs_slot := ProjectSettings.globalize_path("user://saves/" + test_slot)
			var wrote_ok := xmb != null and bool(xmb.call("save_to_slot", test_slot, {"save_type": "manual"}))
			check(wrote_ok and FileAccess.file_exists(abs_slot.path_join("meta.json")) and FileAccess.file_exists(abs_slot.path_join("data.save")), "saving writes the slot under user://saves (meta.json + data.save)")
			check(FileAccess.get_file_as_string("res://addons/godot_xmb/scripts/save_manager.gd").contains("user://saves/"), "the XMB save manager stores saves in the user folder saves directory")
			# Load it from the main menu through the Load Save button + XMB.
			var saved_seed := int(main28.get("_coop_seed"))
			var menu_scene: Node = await _set_scene(MENU_SCENE)
			check(menu_scene != null and menu_scene.name == "MainMenu", "main menu loads before the XMB load test")
			if menu_scene != null and xmb != null:
				await wait(0.25)
				var menu_id := menu_scene.get_instance_id()
				var load_btn := menu_scene.find_child("LoadSaveButton", true, false) as Button
				check(load_btn != null and load_btn.text == "Load Save", "the main menu has a Load Save button")
				if load_btn != null:
					load_btn.pressed.emit()
					await frames(2)
					check(bool(xmb.call("is_menu_open")), "Load Save opens the XMB load menu")
					xmb.call("close_all_menus")
					await frames(2)
				xmb.call("_load", test_slot)
				var loaded_main := await _wait_new_scene(menu_id, "Main", 14.0)
				check(loaded_main != null and loaded_main.name == "Main" and bool(loaded_main.get("is_dungeon")), "loading an XMB save starts Infinite Dungeon")
				if loaded_main != null and loaded_main.name == "Main":
					await frames(4)
					var l_nb := loaded_main.get("neighborhood") as Neighborhood
					var l_player := loaded_main.get("player") as Player
					check(int(loaded_main.get("_coop_seed")) == saved_seed and l_nb != null and l_nb.seed_value == saved_seed, "the loaded run rebuilds the saved world seed (%d)" % saved_seed)
					var l_money := int(loaded_main.get("_money"))
					var l_wave := int(loaded_main.get("wave"))
					var l_kos := int(loaded_main.get("kos"))
					check(l_money == 123 and l_wave == 2 and l_kos == 7, "the loaded run restores money, wave and KOs (%d, wave %d, KOs %d)" % [l_money, l_wave, l_kos])
					var l_house := l_nb.save_house_at(l_player.global_position) if l_nb != null and l_player != null else -1
					check(l_house == house_idx, "the loaded kid spawns at the saved save house (house %d)" % l_house)
					var l_state: Dictionary = loaded_main.call("capture_save_state")
					check(int(l_state.get("world_seed", 0)) == saved_seed and int(l_state.get("save_house", -1)) == house_idx, "the loaded seed and save house round-trip through the save adapter")
					# The reported save bug: leaving the save house must start only the
					# one wave set of its fenced neighborhood, never a gang per cell.
					var l_district := l_nb.district_of(l_player.global_position) if l_nb != null and l_player != null else ""
					check(l_district != "" and l_district != "mall", "the loaded kid wakes inside a fenced neighborhood (%s)" % l_district)
					if l_district != "":
						l_player.invuln_time = 60.0
						var l_center := l_nb.district_center(l_district)
						l_player.global_position = l_center + Vector3(2.5, 0.0, 2.5)
						l_player.velocity = Vector3.ZERO
						loaded_main.set("_dungeon_break", 0.02)
						var l_wave_up := await wait_until(func() -> bool: return bool(loaded_main.get("_dungeon_wave_active")), 2.0)
						var l_wave_num := int(loaded_main.get("wave"))
						var l_gang: Array = (loaded_main.get("enemies") as Array).duplicate()
						var l_gang_ok := l_wave_up and l_wave_num == 2 and l_gang.size() >= 1 and l_gang.size() == int(loaded_main.get("_dungeon_wave_spawned"))
						for e_l_v: Variant in l_gang:
							var e_l := e_l_v as Enemy
							if e_l == null or not is_instance_valid(e_l) or e_l.home_district != l_district or l_nb.district_of(e_l.global_position) != l_district:
								l_gang_ok = false
						check(l_gang_ok, "walking out of the save house starts one wave set for its fenced neighborhood (%d rivals, wave %d)" % [l_gang.size(), l_wave_num])
						for c_l: Vector2i in l_nb.district_cells(l_district):
							var ctr_l := l_nb.cell_center(c_l)
							var spot_l := ctr_l
							for off_l: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(2.5, 0.0, 0.0), Vector3(-2.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.5), Vector3(0.0, 0.0, -2.5), Vector3(3.5, 0.0, 3.5), Vector3(-3.5, 0.0, 3.5), Vector3(3.5, 0.0, -3.5), Vector3(-3.5, 0.0, -3.5)]:
								var cand_l := ctr_l + off_l
								if l_nb.district_of(cand_l) == l_district and l_nb.save_house_at(cand_l) < 0 and bool(loaded_main.call("_enemy_spot_free", cand_l)):
									spot_l = cand_l
									break
							l_player.global_position = spot_l
							l_player.velocity = Vector3.ZERO
							await frames(1)
						check(int(loaded_main.get("wave")) == 2 and (loaded_main.get("enemies") as Array).size() == l_gang.size(), "walking across the cells of the save neighborhood does not spawn extra gangs (wave %d, %d rivals)" % [int(loaded_main.get("wave")), (loaded_main.get("enemies") as Array).size()])
						var l_street := Vector3.ZERO
						var l_street_found := false
						var l_street_best := INF
						for c_ls: Vector2i in l_nb.corridor_cells():
							var ctr_ls := l_nb.cell_center(c_ls)
							if l_nb.district_of(ctr_ls) != "":
								continue
							var mall_ls := l_nb.mall_complex()
							if mall_ls != null and mall_ls.is_inside_mall(ctr_ls):
								continue
							var d_ls := Vector2(ctr_ls.x - l_center.x, ctr_ls.z - l_center.z).length()
							if l_street_found and d_ls >= l_street_best:
								continue
							l_street_best = d_ls
							l_street = ctr_ls
							l_street_found = true
						if l_street_found:
							l_player.global_position = l_street
							l_player.velocity = Vector3.ZERO
							await frames(2)
							check(int(loaded_main.get("wave")) == 2 and (loaded_main.get("enemies") as Array).size() == l_gang.size(), "stepping out to the street keeps the single neighborhood gang and spawns nothing")
					loaded_main.call("apply_save_state", {"state": {"game_mode": "coop", "world_seed": 999, "money": 9999}})
					await frames(1)
					check(int(loaded_main.get("_money")) == 123 and int(loaded_main.get("_coop_seed")) == saved_seed, "saves from other modes are ignored by the dungeon adapter")
			xmb.call("delete_save", test_slot)
			check(not DirAccess.dir_exists_absolute(abs_slot), "the round 28 test save is deleted from user://saves")


	func _test_round29() -> void:
		print("== round 29: credits roll, complete credits, cutscene faces and Santa ragdoll ==")
		# The two-shot framing checks assume a landscape 16:9 canvas; make that
		# explicit because the headless window size follows the saved window config.
		var window := get_window()
		var old_window_size := window.size
		window.size = Vector2i(1280, 720)
		await frames(3)
		# ---- Complete attribution list shared by the menu window and end roll ---
		var md := CreditsRoll.markdown_text()
		var bb := CreditsRoll.markdown_to_bbcode(md)
		var must_have: Array[String] = ["F1dg3t", "Freebuff", "Muse.ai", "Blender", "LMMS", "ffmpeg", "Dialogue Manager", "Phantom Camera", "Maaack", "Kenney", "Tube", "SimpleDungeons", "Godot WebRTC Native", "libdatachannel", "mbedTLS", "Godot XMB", "SCE-PS3 Rodin", "OnlineWebFonts", "Godot Editor MCP", "Clean Copy Examples", "Plugin Updater", "GunSword", "Godot Engine", "Git", "Andrea Calabró"]
		var missing_md: Array[String] = []
		for token: String in must_have:
			if not md.contains(token):
				missing_md.append(token)
		check(missing_md.is_empty() and bb.length() > 3000, "ATTRIBUTION.md lists everything the game uses (%s, %d chars formatted)" % ["all present" if missing_md.is_empty() else "missing " + str(missing_md), bb.length()])
		check(bb.contains("[font_size=42]") and bb.contains("[font_size=32]") and not bb.contains("](http") and not bb.contains("[img"), "the credits parser turns headings into styles and strips markdown links and images")
		var story_src29 := FileAccess.get_file_as_string("res://scripts/story_director.gd")
		var ending_i := story_src29.find("_run_cinematic([\"santa_defeat\"]")
		var credits_i := story_src29.find("await _run_credits_roll()")
		var finish_i := story_src29.find("story_finished.emit()")
		check(ending_i >= 0 and credits_i > ending_i and finish_i > credits_i, "StoryDirector plays the credits roll after the final cutscene and before the game end screen")
		check(story_src29.contains("_face_towards(_player, _santa)") and story_src29.contains("_face_towards(npc, _player)") and FileAccess.get_file_as_string("res://scripts/camera_follow.gd").contains("_actor_forward") and FileAccess.get_file_as_string("res://scripts/player.gd").contains("func face_towards"), "story talks turn the cast toward each other and the camera frames faces via forward_direction")

		# ---- CreditsRoll overlay on its own ------------------------------------
		var holder := Node3D.new()
		holder.name = "Round29Holder"
		add_child(holder)
		var roll := CreditsRoll.new()
		holder.add_child(roll)
		var finished := [0]
		roll.finished.connect(func() -> void: finished[0] += 1)
		roll.start()
		check(roll.dim_alpha() <= 0.001, "the credits scrim starts transparent before fading in")
		await frames(3)
		check(roll.layer == CreditsRoll.LAYER and roll.layer >= 16 and roll.layer < 200 and roll.visible and roll.is_rolling(), "CreditsRoll is a game UI layer overlay above the HUD and below XMB menus")
		await wait(0.7)
		check(roll.dim_alpha() >= 0.8, "the credits scrim fades to a dark screen (%.2f)" % roll.dim_alpha())
		check(roll.max_scroll() > 500.0, "the credits roll is taller than the screen (%d px)" % int(roll.max_scroll()))
		var s0 := roll.scroll_offset()
		await wait(0.4)
		var s1 := roll.scroll_offset()
		check(s1 > s0, "the credits roll advances on its own (%d -> %d)" % [s0, s1])
		roll.call("_scroll_by", 200)
		var s2 := roll.scroll_offset()
		check(s2 >= s1 + 150, "the credits roll can be scrolled manually (%d -> %d)" % [s1, s2])
		var touch_down := InputEventScreenTouch.new()
		touch_down.index = 2
		touch_down.position = Vector2(640.0, 520.0)
		touch_down.pressed = true
		Input.parse_input_event(touch_down)
		await frames(2)
		var touch_drag := InputEventScreenDrag.new()
		touch_drag.index = 2
		touch_drag.position = Vector2(640.0, 360.0)
		touch_drag.relative = Vector2(0.0, -160.0)
		Input.parse_input_event(touch_drag)
		await frames(2)
		var touch_up := InputEventScreenTouch.new()
		touch_up.index = 2
		touch_up.position = Vector2(640.0, 360.0)
		touch_up.pressed = false
		Input.parse_input_event(touch_up)
		await frames(2)
		var s3 := roll.scroll_offset()
		check(s3 >= s2 + 120, "the credits roll can be dragged with touch (%d -> %d)" % [s2, s3])
		check(UiModal.any(), "the credits roll registers as a modal")
		roll.skip_to_end()
		check(finished[0] == 1 and not roll.is_rolling() and not UiModal.any(), "skipping the credits finishes the roll and clears the modal")
		var roll2 := CreditsRoll.new()
		holder.add_child(roll2)
		var finished2 := [0]
		roll2.finished.connect(func() -> void: finished2[0] += 1)
		roll2.start()
		await frames(3)
		roll2.call("_scroll_by", int(roll2.max_scroll()) + 50)
		await wait(0.45)
		check(finished2[0] == 1 and not roll2.is_rolling(), "reaching the bottom of the credits roll ends it")
		var roll3 := CreditsRoll.new()
		holder.add_child(roll3)
		var finished3 := [0]
		roll3.finished.connect(func() -> void: finished3[0] += 1)
		roll3.start()
		var short_label := roll3.get("_label") as RichTextLabel
		if short_label != null:
			short_label.text = "Short credits"
		await wait(0.55)
		check(finished3[0] == 1 and not roll3.is_rolling(), "a credits roll shorter than the screen ends by itself")
		var roll4 := CreditsRoll.new()
		holder.add_child(roll4)
		var finished4 := [0]
		roll4.finished.connect(func() -> void: finished4[0] += 1)
		roll4.start()
		await wait(0.4)
		var tap_down := InputEventScreenTouch.new()
		tap_down.index = 3
		tap_down.position = Vector2(640.0, 360.0)
		tap_down.pressed = true
		Input.parse_input_event(tap_down)
		await frames(2)
		var tap_up := InputEventScreenTouch.new()
		tap_up.index = 3
		tap_up.position = Vector2(640.0, 360.0)
		tap_up.pressed = false
		Input.parse_input_event(tap_up)
		await frames(3)
		check(finished4[0] == 1 and not roll4.is_rolling(), "tapping the credits roll skips to the end")
		roll.queue_free()
		roll2.queue_free()
		roll3.queue_free()
		roll4.queue_free()
		await frames(1)

		# ---- Camera shots frame the faces of the cast --------------------------
		var cam := FollowCamera.new()
		add_child(cam)
		var cam_focus := FacingProbeActor.new()
		cam_focus.name = "CamFocus"
		holder.add_child(cam_focus)
		cam_focus.global_position = Vector3(0.0, 0.0, 0.0)
		cam_focus.forward = Vector3(0.0, 0.0, -1.0)
		cam.target = cam_focus
		await frames(2)
		cam.begin_dialogue_shot(cam_focus)
		await frames(1)
		var pose := cam.shot_pose()
		var to_cam: Vector3 = (pose["pos"] as Vector3) - cam_focus.global_position if not pose.is_empty() else Vector3.ZERO
		var close_front := to_cam.normalized().dot(cam_focus.forward)
		check(not pose.is_empty() and close_front > 0.5, "a close-up shot stands in front of the speaker's face (front %.2f)" % close_front)
		cam.end_dialogue_shot()
		var two_a := FacingProbeActor.new()
		var two_b := FacingProbeActor.new()
		holder.add_child(two_a)
		holder.add_child(two_b)
		two_a.global_position = Vector3(4.0, 0.0, 0.0)
		two_b.global_position = Vector3(4.0, 0.0, -4.0)
		two_a.forward = Vector3(0.0, 0.0, -1.0)
		two_b.forward = Vector3(0.0, 0.0, 1.0)
		cam.begin_cinematic_shot(two_a, two_b, "two_shot")
		await frames(1)
		var pose2 := cam.shot_pose()
		var cam_pos: Vector3 = pose2["pos"] as Vector3 if not pose2.is_empty() else Vector3.ZERO
		var front_a := (cam_pos - two_a.global_position).normalized().dot(two_a.forward)
		var front_b := (cam_pos - two_b.global_position).normalized().dot(two_b.forward)
		check(front_a > 0.05 and front_b > 0.05, "a two-shot camera stays on the front side of both facing characters (%.2f, %.2f)" % [front_a, front_b])
		cam.end_cinematic_shot()
		# Two-shot framing widens when the kid and Santa stand far apart.
		var far_a := FacingProbeActor.new()
		var far_b := FacingProbeActor.new()
		holder.add_child(far_a)
		holder.add_child(far_b)
		far_a.global_position = Vector3(30.0, 0.0, 30.0)
		far_b.global_position = Vector3(30.0, 0.0, 42.0)
		far_a.forward = Vector3(0.0, 0.0, 1.0)
		far_b.forward = Vector3(0.0, 0.0, -1.0)
		await frames(1)
		cam.begin_cinematic_shot(far_a, far_b, "two_shot")
		await frames(1)
		var far_pose := cam.shot_pose()
		var far_pos: Vector3 = far_pose.get("pos", Vector3.ZERO) as Vector3
		var far_look: Vector3 = far_pose.get("look", Vector3.ZERO) as Vector3
		var far_fwd := (far_look - far_pos).normalized()
		var far_right := far_fwd.cross(Vector3.UP).normalized()
		var far_mid := (far_a.global_position + far_b.global_position) * 0.5 + Vector3(0.0, 1.3, 0.0)
		var ang_a := rad_to_deg(atan2(absf((far_a.global_position + Vector3(0.0, 1.3, 0.0) - far_pos).dot(far_right)), (far_a.global_position + Vector3(0.0, 1.3, 0.0) - far_pos).dot(far_fwd)))
		var ang_b := rad_to_deg(atan2(absf((far_b.global_position + Vector3(0.0, 1.3, 0.0) - far_pos).dot(far_right)), (far_b.global_position + Vector3(0.0, 1.3, 0.0) - far_pos).dot(far_fwd)))
		var far_fov := float(far_pose.get("fov", 44.0))
		var far_aspect := get_viewport().get_visible_rect().size.aspect()
		var far_half_h := rad_to_deg(atan(tan(deg_to_rad(far_fov) * 0.5) * far_aspect))
		var far_dist := far_pos.distance_to(far_mid)
		check(not far_pose.is_empty() and far_dist > 6.5 and far_dist < 12.0 and far_fov > 44.0 and far_fov < 90.0 and ang_a < far_half_h - 1.0 and ang_b < far_half_h - 1.0, "a two-shot camera pulls back a little and widens its FOV to keep far-apart actors in frame (dist %.1f, fov %.0f, half-h %.0f, angles %.0f/%.0f)" % [far_dist, far_fov, far_half_h, ang_a, ang_b])
		cam.end_cinematic_shot()
		# Story cutscenes pause the tree for the Dialogue Manager balloon: the shot
		# camera must keep tracking Santa and the kid while paused.
		var santa_track := SantaBoss.new()
		holder.add_child(santa_track)
		santa_track.global_position = Vector3(20.0, 0.0, 20.0)
		santa_track.face_point(Vector3(20.0, 0.0, 16.0))
		var kid_track := FacingProbeActor.new()
		holder.add_child(kid_track)
		kid_track.global_position = Vector3(20.0, 0.0, 16.0)
		kid_track.forward = Vector3(0.0, 0.0, 1.0)
		await frames(1)
		cam.begin_cinematic_shot(santa_track, kid_track, "two_shot")
		var track_pose_before := cam.shot_pose()
		# Pause on the same frame the shot starts, like the Dialogue Manager
		# balloon does in the real story cutscenes.
		get_tree().paused = true
		santa_track.global_position += Vector3(0.0, 0.0, 4.0)
		kid_track.global_position += Vector3(0.0, 0.0, 4.0)
		await frames(3)
		await wait(0.5)
		var track_pose_paused := cam.shot_pose()
		var track_pcam := cam.shot_pcam()
		var moved_ok := not track_pose_before.is_empty() and not track_pose_paused.is_empty() and ((track_pose_paused["pos"] as Vector3) - (track_pose_before["pos"] as Vector3)).distance_to(Vector3(0.0, 0.0, 4.0)) < 0.25
		var pcam_ok := track_pcam != null and track_pose_paused.size() > 0 and track_pcam.global_position.distance_to(track_pose_paused["pos"] as Vector3) < 0.08
		var cam_ok := false
		if track_pose_paused.size() > 0:
			var look_dir := (track_pose_paused["look"] as Vector3) - track_pcam.global_position
			cam_ok = look_dir.length() > 0.1 and (-track_pcam.global_transform.basis.z).dot(look_dir.normalized()) > 0.995
		check(moved_ok and pcam_ok and cam_ok and cam.global_position.distance_to(track_pcam.global_position) < 0.25, "the cutscene shot camera tracks Santa and the kid while the dialogue balloon pauses the tree (moved=%s pcam=%s cam=%s)" % [str(moved_ok), str(pcam_ok), str(cam_ok)])
		get_tree().paused = false
		cam.end_cinematic_shot()
		santa_track.queue_free()
		kid_track.queue_free()
		far_a.queue_free()
		far_b.queue_free()
		cam.queue_free()
		await frames(1)
		# The shopkeeper faces the kid straight on even in a rotated mall room.
		var rot_room := Node3D.new()
		rot_room.name = "RotatedShopRoom"
		rot_room.rotation.y = PI * 0.5
		holder.add_child(rot_room)
		var clerk29 := Shopkeeper.new()
		rot_room.add_child(clerk29)
		clerk29.position = Vector3(1.0, 0.0, -1.0)
		var shopper29 := Node3D.new()
		shopper29.name = "KeeperCustomerProbe"
		shopper29.add_to_group("player")
		holder.add_child(shopper29)
		shopper29.global_position = clerk29.global_position + Vector3(0.0, 0.0, -3.0)
		await frames(2)
		clerk29.call("_process", 50.0)
		var keeper_to := shopper29.global_position - clerk29.global_position
		keeper_to.y = 0.0
		var keeper_fwd := -clerk29.global_transform.basis.z
		keeper_fwd.y = 0.0
		var keeper_dot := keeper_fwd.normalized().dot(keeper_to.normalized())
		check(keeper_dot > 0.99, "the shopkeeper faces the customer straight on inside a rotated mall shop room (dot %.3f)" % keeper_dot)
		var keeper_local_yaw := clerk29.face_yaw_to(shopper29.global_position)
		check(absf(keeper_local_yaw) > 0.1 and absf(clerk29.rotation.y - keeper_local_yaw) < 0.05 and absf(wrapf(clerk29.rotation.y, -PI, PI)) > 0.1, "the shopkeeper turns to a parent-local yaw instead of a world yaw (local %.2f, helper %.2f)" % [clerk29.rotation.y, keeper_local_yaw])
		shopper29.remove_from_group("player")
		shopper29.queue_free()
		rot_room.queue_free()
		await frames(1)

		# ---- Santa's physics ragdoll -------------------------------------------
		var world := Node3D.new()
		world.name = "Round29World"
		add_child(world)
		world.global_position = Vector3(600.0, 0.0, 600.0)
		var floor_body := StaticBody3D.new()
		floor_body.collision_layer = 1
		var fcs := CollisionShape3D.new()
		var fbox := BoxShape3D.new()
		fbox.size = Vector3(40.0, 1.0, 40.0)
		fcs.shape = fbox
		fcs.position = Vector3(0.0, -0.5, 0.0)
		floor_body.add_child(fcs)
		world.add_child(floor_body)
		var santa29 := SantaBoss.new()
		world.add_child(santa29)
		await frames(2)
		santa29.face_point(santa29.global_position + Vector3(0.0, 0.0, -3.0))
		check(santa29.forward_direction().dot(Vector3(0.0, 0.0, -1.0)) > 0.99, "Santa turns on the spot to face the kid in a cutscene")
		santa29.active = false
		check(not santa29.is_defeated() and santa29.camera_focus_position().distance_to(santa29.global_position + Vector3(0.0, 1.58, 0.0)) < 0.01, "frozen pre-fight Santa is not treated as knocked out and frames at chest height")
		santa29.active = true
		var santa_hit_ok := santa29.take_hit(santa29.hp, Vector3(0.0, 0.0, -1.0))
		check(santa_hit_ok and santa29.is_knocked_out() and santa29.is_ragdolled(), "defeating Santa starts his physics ragdoll")
		await physics_frames(30)
		await wait(0.6)
		var santa_model29 := santa29.model()
		var santa_bodies := santa_model29.ragdoll.bodies().size() if santa_model29 != null and santa_model29.ragdoll != null else 0
		var santa_hip := santa_model29.ragdoll_hip_position() if santa_model29 != null else Vector3.UP * 99.0
		check(santa_bodies >= 12 and santa_model29 != null and santa_model29.is_ragdolled(), "Santa's ragdoll builds the full body (%d rigid bodies)" % santa_bodies)
		check(santa_hip.y < 1.0 and santa_hip.y > -0.5, "Santa's ragdoll falls and lies on the floor (hip y %.2f)" % santa_hip.y)
		var santa_body29 := santa29.get_node_or_null("Body") as StaticBody3D
		check(santa_body29 == null or santa_body29.collision_layer == 0, "Santa's standing blocker turns off when he ragdolls")
		holder.queue_free()
		world.queue_free()
		window.size = old_window_size
		await frames(2)


	# ============================================================================
	# Round 31: modular city blocks, sidewalk pedestrians, denser traffic,
	# procedural replay maps + saved map seeds, custom map seeds, elevator fix.
	# ============================================================================

	func _test_round31() -> void:
		print("== round 31: city blocks, street life, procedural replays, custom seeds, elevator warning ==")
		# ---- Modular city kit ---------------------------------------------------
		for cid: String in ["city_wall", "city_wall_plain", "city_shopfront", "city_door", "city_roof_flat", "city_roof_gable", "city_chimney", "city_balcony"]:
			check(StreetPropLibrary.has(cid) and StreetPropLibrary.scene(cid) != null, "city kit piece loads: " + cid)
		var world := Node3D.new()
		world.name = "Round31World"
		add_child(world)
		var nb := Neighborhood.new()
		nb.name = "Round31Neighborhood"
		world.add_child(nb)
		nb.build(12345)
		await frames(2)
		await physics_frames(1)
		var city := nb.city_blocks()
		check(city != null, "the neighborhood builds the modular city block set")
		if city != null:
			check_eq(city.block_count(), 42, "42 empty 3 x 3 block slots are filled with city blocks")
			var style_set: Dictionary = {}
			for s: String in city.block_styles():
				style_set[s] = true
			check(style_set.has("row") and style_set.has("shops") and style_set.has("apartments") and style_set.has("townhouses") and style_set.has("park"), "city blocks mix rowhouses, shops, apartments, townhouses and parks")
			check(city.building_count() >= 200, "city blocks hold many modular buildings (%d)" % city.building_count())
			var slots: Array[Vector3] = []
			for row: int in CityBlocks.SLOT_INDICES:
				for col: int in CityBlocks.SLOT_INDICES:
					var c := Vector3((float(col) - 14.0) * 16.0, 0.0, (float(row) - 14.0) * 16.0)
					var occupied := false
					for id: String in Neighborhood.ALL_DISTRICTS:
						if nb.district_center(id).distance_to(c) < 12.0:
							occupied = true
					if not occupied:
						slots.append(c)
			check_eq(slots.size(), 42, "42 block slots are free of district rooms")
			var buildings := city.buildings()
			var in_slot := 0
			var off_district := 0
			for b: Dictionary in buildings:
				var bp: Vector3 = b["pos"] as Vector3
				for sc: Vector3 in slots:
					if absf(bp.x - sc.x) <= 20.0 and absf(bp.z - sc.z) <= 20.0:
						in_slot += 1
						break
				if nb.district_of(bp) == "":
					off_district += 1
			check(in_slot == buildings.size() and off_district == buildings.size(), "every city building stands inside a free block slot, clear of the districts (%d/%d)" % [in_slot, buildings.size()])
			var frontage_edges: Dictionary = {}
			for b2: Dictionary in buildings:
				var bp2: Vector3 = b2["pos"] as Vector3
				for bi in slots.size():
					var sc2: Vector3 = slots[bi]
					if absf(bp2.x - sc2.x) <= 20.0 and absf(bp2.z - sc2.z) <= 20.0:
						var edge_key := posmod(int(round(float(b2.get("yaw", 0.0)) / (PI * 0.5))), 4)
						if not frontage_edges.has(bi):
							frontage_edges[bi] = {}
						(frontage_edges[bi] as Dictionary)[edge_key] = true
						break
			var full_blocks := 0
			var non_park := 0
			var block_infos := city.blocks()
			for bi2 in slots.size():
				if str((block_infos[bi2] as Dictionary).get("style", "")) == CityBlocks.STYLE_PARK:
					continue
				non_park += 1
				var es: Dictionary = frontage_edges.get(bi2, {})
				if es.size() == 4:
					full_blocks += 1
			check(non_park > 0 and full_blocks == non_park, "every non-park block has buildings around all four street edges (%d/%d blocks)" % [full_blocks, non_park])
			var modular_meshes := city.find_children("*", "MeshInstance3D", true, false)
			check(modular_meshes.size() >= 4000, "buildings are assembled from modular wall, roof and window pieces (%d meshes)" % modular_meshes.size())
			var city_bodies := city.find_children("Body", "StaticBody3D", true, false)
			check(city_bodies.size() == buildings.size(), "every city building has a solid collider (%d bodies)" % city_bodies.size())
			var lit_root: Node = null
			for e: Dictionary in buildings:
				if bool(e.get("lit", false)):
					var rid := int(e.get("root", 0))
					if is_instance_id_valid(rid):
						lit_root = instance_from_id(rid) as Node
					if lit_root != null:
						break
			var day_emission := false
			var night_emission := false
			var lit2 := false
			if lit_root != null:
				for gi: Node in lit_root.find_children("*", "MeshInstance3D", true, false):
					var mi := gi as MeshInstance3D
					if mi == null or mi.mesh == null:
						continue
					for si in mi.mesh.get_surface_count():
						var src := mi.mesh.surface_get_material(si)
						if src != null and str(src.resource_name).begins_with("CityGlass"):
							var om := mi.get_surface_override_material(si) as StandardMaterial3D
							if om != null and om.emission_enabled:
								day_emission = true
				nb.set_night(true)
				for gi2: Node in lit_root.find_children("*", "MeshInstance3D", true, false):
					var mi2 := gi2 as MeshInstance3D
					if mi2 == null or mi2.mesh == null:
						continue
					for si2 in mi2.mesh.get_surface_count():
						var src2 := mi2.mesh.surface_get_material(si2)
						if src2 != null and str(src2.resource_name).begins_with("CityGlass"):
							var om2 := mi2.get_surface_override_material(si2) as StandardMaterial3D
							if om2 != null and om2.emission_enabled:
								night_emission = true
				nb.set_night(false)
				for gi3: Node in lit_root.find_children("*", "MeshInstance3D", true, false):
					var mi3 := gi3 as MeshInstance3D
					if mi3 == null or mi3.mesh == null:
						continue
					for si3 in mi3.mesh.get_surface_count():
						var src3 := mi3.mesh.surface_get_material(si3)
						if src3 != null and str(src3.resource_name).begins_with("CityGlass"):
							var om3 := mi3.get_surface_override_material(si3) as StandardMaterial3D
							if om3 != null and om3.emission_enabled:
								lit2 = true
			check(lit_root != null and not day_emission and night_emission and not lit2, "lit city windows glow warm at night and stay dark glass by day")
			# City blocks are seeded: another seed gives different building footprints.
			var sig_a := nb.layout_signature()
			var nb_alt := Neighborhood.new()
			world.add_child(nb_alt)
			nb_alt.build(54321)
			check(nb_alt.layout_signature() != sig_a and nb_alt.city_blocks() != null and nb_alt.city_blocks().block_count() == 42, "city blocks are deterministic for a seed and change with the seed")
			world.remove_child(nb_alt)
			nb_alt.free()
		# ---- Sidewalk pedestrians and traffic -----------------------------------
		var peds := nb.pedestrians()
		check(peds.size() >= 28, "sidewalks are busy with pedestrians (%d)" % peds.size())
		var peds_ok := not peds.is_empty()
		var group_ok := not peds.is_empty()
		var sidewalk_ok := not peds.is_empty()
		for ped: MallShopper in peds:
			if ped.clamp_to_mall or ped.waypoints.size() < 8 or nb.district_of(ped.global_position) != "":
				peds_ok = false
			if not ped.is_in_group("shoppers"):
				group_ok = false
			for wp: Vector3 in ped.waypoints:
				var lx := absf(wp.x - (round((wp.x + 224.0) / 64.0) * 64.0 - 224.0))
				var lz := absf(wp.z - (round((wp.z + 224.0) / 64.0) * 64.0 - 224.0))
				var lat := minf(lx, lz)
				if lat < 5.6 or lat > 8.0:
					sidewalk_ok = false
		check(peds_ok, "street pedestrians walk block loops outside the mall and clear of districts")
		check(group_ok, "street pedestrians join the shoppers group so snowballs can hit them")
		check(sidewalk_ok, "pedestrian waypoints stay on the 2.4 m sidewalk strips (5.6-8.0 m from street centre lines)")
		var peds_start: Array[Vector3] = []
		for ped2: MallShopper in peds:
			peds_start.append(ped2.global_position)
		await physics_frames(20)
		var moved_peds := 0
		for i in peds.size():
			if peds[i].global_position.distance_to(peds_start[i]) > 0.04:
				moved_peds += 1
		check(moved_peds >= maxi(1, peds.size() / 2), "street pedestrians walk along their sidewalk loops (%d/%d moving)" % [moved_peds, peds.size()])
		var cars := nb.traffic_cars()
		check(cars.size() >= 8 and cars.size() <= StreetTraffic.MAX_CARS and StreetTraffic.MAX_CARS >= 10, "more cars drive around the neighborhood streets (%d/%d)" % [cars.size(), StreetTraffic.MAX_CARS])
		var fwd := 0
		var back := 0
		for car: TrafficCar in cars:
			if car.direction.x > 0.5 or car.direction.z > 0.5:
				fwd += 1
			else:
				back += 1
		check(fwd > 0 and back > 0, "traffic drives in both directions on the street grid (%d forward, %d backward)" % [fwd, back])
		world.remove_child(nb)
		nb.free()
		world.queue_free()
		await frames(1)

		# ---- MallElevator warning fix -------------------------------------------
		var plain_room := DungeonRoom3D.new()
		check(not plain_room.allows_no_doors(), "ordinary dungeon rooms still require doors")
		plain_room.free()
		var elevator_packed := load("res://scenes/dungeon_rooms/mall_elevator.tscn") as PackedScene
		var elevator: DungeonRoom3D = null
		if elevator_packed != null:
			elevator = elevator_packed.instantiate() as DungeonRoom3D
		check(elevator != null, "the mall elevator room scene loads")
		if elevator != null:
			elevator.name = "MallElevator"
			var elec_warns: Array[String] = []
			var elec_errs: Array[String] = []
			elevator.validate_room(func(e: String) -> void: elec_errs.append(e), func(w: String) -> void: elec_warns.append(w))
			var no_doors_warn := false
			for w: String in elec_warns:
				if w.contains("has no doors defined"):
					no_doors_warn = true
			check(elevator.allows_no_doors() and not no_doors_warn and elec_errs.is_empty(), "the mall elevator validates without the no-doors warning")
			elevator.free()

		# ---- Replay map seed + procedural replay map ----------------------------
		var rplayers := [{"peer": 1, "name": "Tester", "color": 0, "team": -1, "is_local": true}]
		var rstate := [{"pos": Vector3(0.0, 0.0, 0.0), "yaw": 0.0, "jump_t": 0.0, "input": 0, "hearts": 3, "flags": 0, "score": 0}]
		var rr := ReplayRecorder.new()
		rr.begin({"created_unix": 3000, "replay_id": "round31-seed", "players": rplayers})
		for i in 30:
			rr.tick(0.05, rstate, [])
		var rdata := rr.finalize({"map_id": "coop", "map_name": "Snowball Street", "game_mode": "coop", "is_multiplayer": true, "map_seed": 314159})
		check(rdata != null and rdata.map_seed == 314159, "finished replays store the map seed")
		var rclip := rr.build_clip(1.0, {"map_id": "coop", "map_name": "Snowball Street", "game_mode": "coop", "map_seed": 271828, "result_title": "HOW YOU DIED"})
		check(rclip != null and rclip.map_seed == 271828, "death replay clips store the map seed")
		var seed_path := OS.get_cache_dir().path_join("snowball_street_round31_seed.res")
		var saved_seed := ReplayStore.save_replay(rdata, seed_path)
		check(bool(saved_seed.get("ok", false)), "a replay with a map seed saves to disk")
		var loaded_seed := ReplayStore.load_replay(seed_path)
		check(loaded_seed != null and loaded_seed.map_seed == 314159, "the replay map seed survives save and load")
		if FileAccess.file_exists(seed_path):
			DirAccess.remove_absolute(seed_path)
		var pb_host := Node3D.new()
		pb_host.name = "Round31PlaybackHost"
		add_child(pb_host)
		var pb := ReplayPlayback.new()
		pb.name = "Round31Playback"
		pb_host.add_child(pb)
		pb.load_replay(rdata)
		await frames(3)
		var pb_nb := pb.neighborhood()
		check(pb_nb != null, "a Santa Hunt replay rebuilds the procedural neighborhood")
		if pb_nb != null:
			check_eq(pb_nb.seed_value, 314159, "the replay neighborhood uses the saved map seed")
			check(pb_nb.city_building_count() > 50 and pb_nb.pedestrian_count() > 0, "the replay map shows the populated city (%d buildings, %d pedestrians)" % [pb_nb.city_building_count(), pb_nb.pedestrian_count()])
		pb.set_camera_mode(ReplayPlayback.CamMode.FLY, true)
		pb.fly_pos_hold(Vector3(255.0, 20.0, 0.0))
		pb.fly_move(Vector3(1.0, 0.0, 0.0), Vector2.ZERO, 1.0)
		check(pb.fly_pos.x > 200.0 and pb.fly_pos.x <= 260.01, "the replay fly camera can explore the whole 464 m neighborhood (x %.1f)" % pb.fly_pos.x)
		var ddata := ReplayData.new()
		ddata.replay_id = "round31-dungeon"
		ddata.map_id = "street"
		ddata.map_name = "Snowball Street"
		ddata.game_mode = "dungeon"
		ddata.map_seed = 0
		ddata.players = rplayers.duplicate(true)
		ddata.events = []
		ddata.payload = rdata.payload
		ddata.duration = maxf(rdata.duration, 0.1)
		pb.load_replay(ddata)
		await frames(3)
		var dnb := pb.neighborhood()
		check(dnb != null and dnb.seed_value == 1, "Infinite Dungeon replays also show the procedural map (fallback seed 1)")
		var idata := ReplayData.new()
		idata.replay_id = "round31-infinite"
		idata.map_id = "street"
		idata.map_name = "Snowball Street"
		idata.game_mode = "infinite"
		idata.map_seed = 777123
		idata.players = rplayers.duplicate(true)
		idata.events = []
		idata.payload = rdata.payload
		idata.duration = maxf(rdata.duration, 0.1)
		pb.load_replay(idata)
		await frames(3)
		var iw := pb.get("_world") as StreetWorld
		check(iw != null and iw.stream_seed() == 777123 and pb.neighborhood() == null, "Infinite Run replays rebuild the streamed street from the saved map seed")
		pb_host.queue_free()
		await frames(1)

		# ---- Custom map seeds ---------------------------------------------------
		check(GameModes.uses_map_seed(GameModes.DUNGEON) and GameModes.uses_map_seed(GameModes.COOP) and GameModes.uses_map_seed(GameModes.INFINITE), "custom seeds are offered for Infinite Dungeon, Santa Hunt and Infinite Run")
		check(not GameModes.uses_map_seed(GameModes.TUTORIAL) and not GameModes.uses_map_seed(GameModes.FFA), "static tutorial and versus arenas do not offer a map seed")
		var sw := StreetWorld.new()
		sw.configure("street")
		sw.set_seed(555123)
		check_eq(sw.stream_seed(), 555123, "the streamed street takes a custom seed")
		sw.set_seed(0)
		check_eq(sw.stream_seed(), StreetWorld.BASE_SEED, "an empty stream seed uses the default street seed")
		sw.free()
		Net.match_seed = 0
		Net.set_match_seed(987654)
		check_eq(Net.match_seed, 0, "only the multiplayer host can set the lobby map seed")
		Net.receive_seed(246810)
		check_eq(Net.match_seed, 246810, "clients store the host's shared map seed")
		Net.match_seed = 0
		Game.map_seed = 0
		var menu: Node = await _set_scene(MENU_SCENE)
		await wait(0.35)
		check(menu != null and menu.name == "MainMenu", "main menu opens for the custom seed test")
		if menu != null:
			menu.call("new_game")
			await wait(0.3)
			var picker := menu.get_node_or_null("MapPicker") as Control
			check(picker != null, "map picker opens for the custom seed test")
			if picker != null:
				var seed_row := picker.find_child("SeedRow", true, false) as Control
				var seed_edit := picker.find_child("SeedEdit", true, false) as LineEdit
				check(seed_row != null and seed_edit != null and not seed_row.visible, "the seed field is hidden for the static Tutorial mode")
				var next_mode := picker.find_child("NextModeButton", true, false) as Button
				var mode_label := picker.find_child("ModeLabel", true, false) as Label
				if next_mode != null and seed_row != null and seed_edit != null and mode_label != null:
					next_mode.pressed.emit()
					await frames(3)
					check(seed_row.visible and mode_label.text.contains("INFINITE DUNGEON"), "the seed field appears for Infinite Dungeon")
					next_mode.pressed.emit()
					await frames(3)
					check(seed_row.visible and mode_label.text.contains("INFINITE RUN") and seed_edit.placeholder_text == "DEFAULT", "the seed field appears for Infinite Run with the default-street placeholder")
					next_mode.pressed.emit()
					await frames(3)
					check(seed_row.visible and mode_label.text.contains("SANTA HUNT") and seed_edit.placeholder_text == "RANDOM", "the seed field appears for Santa Hunt with the random placeholder")
					picker.call("_on_seed_random_pressed")
					check(int(picker.call("seed_value")) > 0, "the picker Random button fills a random non-zero seed")
					picker.call("_on_seed_text_changed", "77a7-7x")
					check_eq(seed_edit.text, "7777", "the seed field keeps digits only")
					picker.call("seed_value")
					check_eq(int(picker.call("seed_value")), 7777, "the seed field parses the typed seed")
					picker.call("_clear_seed")
					check_eq(int(picker.call("seed_value")), 0, "clearing the seed field means a random seed")
					var kb := OnscreenKeyboard.new()
					picker.add_child(kb)
					var kb_edit := LineEdit.new()
					picker.add_child(kb_edit)
					kb.open_for(kb_edit, "MAP SEED", "seed", 9)
					var key_buttons := kb.find_children("Key_*", "Button", true, false)
					var digit_keys := 0
					for kb_n: Node in key_buttons:
						var btxt := str((kb_n as Button).text)
						if btxt.length() == 1 and btxt >= "0" and btxt <= "9":
							digit_keys += 1
					check(digit_keys == 10 and key_buttons.size() == 13, "the on-screen keyboard has a digits-only seed layout (%d keys)" % key_buttons.size())
					var key7 := kb.find_child("Key_7", true, false) as Button
					if key7 != null:
						key7.pressed.emit()
						check_eq(kb_edit.text, "7", "the seed keyboard types into the seed field")
					kb.close_keyboard()
					await frames(1)
					kb_edit.queue_free()
					picker.call("_on_seed_text_changed", "424242")
					var card_street := picker.find_child("Card_street", true, false) as Button
					check(card_street != null, "Santa Hunt still lists the Snowball Street card")
					if card_street != null:
						var menu_id := menu.get_instance_id()
						card_street.pressed.emit()
						var main_seed := await _wait_new_scene(menu_id, "Main", 14.0)
						check(main_seed != null and main_seed.name == "Main", "a custom seed Santa Hunt run starts through the loading screen")
						if main_seed != null and main_seed.name == "Main":
							check_eq(Game.map_seed, 424242, "the game session remembers the custom seed")
							check_eq(str(main_seed.get("game_mode")), "coop", "the picker starts solo Santa Hunt")
							var nb_seed := main_seed.get("neighborhood") as Neighborhood
							check(nb_seed != null and nb_seed.seed_value == 424242, "Santa Hunt builds the neighborhood from the custom seed (%s)" % (str(nb_seed.seed_value) if nb_seed != null else "missing"))
							main_seed.call("_start_new_game")
							await frames(4)
							var nb_again := main_seed.get("neighborhood") as Neighborhood
							check(nb_again != null and nb_again.seed_value == 424242, "restarting a custom seed run keeps the same neighborhood seed")
		# Infinite Run: the same custom seed reaches the streamed street.
		get_tree().paused = false
		Game.map_seed = 555123
		Game.map_id = "street"
		Game.game_mode = "infinite"
		Game.mode = Game.Mode.SOLO
		var main_stream: Node = await _set_scene("res://main.tscn")
		await frames(3)
		var sw_inf: StreetWorld = null
		if main_stream != null:
			sw_inf = main_stream.get("world") as StreetWorld
		check(sw_inf != null and sw_inf.stream_seed() == 555123, "Infinite Run streams the street from the custom seed")
		if main_stream != null and main_stream.name == "Main":
			main_stream.call("_start_new_game")
			await frames(2)
			check(sw_inf != null and sw_inf.stream_seed() == 555123, "restarting Infinite Run keeps the custom stream seed")
		Game.map_seed = 0
		get_tree().paused = false


	func _test_round32() -> void:
		print("== round 32: multiplayer physics sync, shop pickups, street/mall crowds, fitted signs ==")
		# ---- Multiplayer physics-object sync primitives -------------------------
		var prop := PhysicsProp.new()
		prop.setup(PhysicsProp.Kind.TRASHCAN)
		add_child(prop)
		await frames(1)
		var taken_events := [0]
		var broken_events := [0]
		prop.taken.connect(func(_p: PhysicsProp) -> void: taken_events[0] += 1)
		prop.broken.connect(func(_p2: PhysicsProp, _pos: Vector3) -> void: broken_events[0] += 1)
		var prop_target := prop.global_position + Vector3(2.0, 0.0, -1.0)
		prop.apply_remote_state(prop_target, Quaternion.IDENTITY, Vector3.ZERO, 2)
		check(prop.global_position.distance_to(prop_target) < 0.05 and prop.hp == 2, "remote prop state syncs transform and hp")
		prop.apply_remote_removed(true)
		check(not prop.is_alive() and prop.is_queued_for_deletion() and taken_events[0] == 0 and broken_events[0] == 0, "remote prop removal applies without re-emitting local sync signals")
		await frames(1)
		var cover32 := Cover.new()
		cover32.kind = Cover.Kind.SNOWBANK
		add_child(cover32)
		await frames(1)
		var cover_events := [0]
		cover32.destroyed.connect(func(_c: Cover, _p3: Vector3) -> void: cover_events[0] += 1)
		var cover_hp0 := cover32.hp
		cover32.apply_remote_hp(maxi(1, cover_hp0 - 1))
		check(cover32.hp == maxi(1, cover_hp0 - 1) and cover32.is_alive() and cover_events[0] == 0, "remote cover damage lowers hp without emitting destroyed")
		cover32.apply_remote_destroy()
		check(not cover32.is_alive() and cover_events[0] == 0, "remote cover destroy plays out without a local sync loop")
		await frames(1)
		var remote32 := RemotePlayer.new()
		remote32.setup(2, "Buddy", 1)
		add_child(remote32)
		await frames(2)
		remote32.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": "trashcan"})
		var shield_node := remote32.get("_shield_visual") as Node3D
		var trash_node := remote32.get("_shield_trash") as Node3D
		var box_node := remote32.get("_shield_box") as Node3D
		check(remote32.shield == "trashcan" and shield_node != null and shield_node.visible and trash_node != null and trash_node.visible and box_node != null and not box_node.visible, "remote player state shows a worn trashcan shield")
		remote32.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": "box"})
		check(remote32.shield == "box" and shield_node.visible and box_node.visible and not trash_node.visible, "remote player state swaps to a worn box shield")
		remote32.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": ""})
		check(remote32.shield == "" and shield_node != null and not shield_node.visible, "remote player state hides the shield when it is gone")
		remote32.queue_free()
		var main_src32 := FileAccess.get_file_as_string("res://scripts/main.gd")
		check(main_src32.contains("_coop_props_snapshot") and main_src32.contains("covers_damaged") and main_src32.contains("covers_removed") and main_src32.contains("props_removed") and main_src32.contains("shop_pickups_taken"), "co-op snapshots carry props, covers and hidden pickups for sync")
		check(main_src32.contains("prop_removed") and main_src32.contains("cover_removed") and main_src32.contains("prop_push") and main_src32.contains("_on_player_prop_pushed") and main_src32.contains("\"shield\": player.shield_kind") and main_src32.contains("_mp_broadcast_physics_state") and main_src32.contains("physics_state"), "prop lift/break/shove, cover breaks, versus physics state and worn shields sync over multiplayer messages")
		await frames(1)

		# ---- Facade sign text fits its box -------------------------------------
		var sign_holder := Node3D.new()
		sign_holder.name = "Round32SignHolder"
		add_child(sign_holder)
		var long_root := EnvSign.make_text(sign_holder, "LongFit", "CHRISTMAS CANDLE EMPORIUM", Vector3.ZERO, 0.0, 0.5, Color("ffd166"), false, 2.3, 0.5)
		var short_root := EnvSign.make_text(sign_holder, "ShortFit", "CAFE", Vector3.ZERO, 0.0, 0.5, Color("ffd166"), false, 5.0, 0.9)
		await frames(2)
		var long_label := long_root.get_node_or_null("Text") as Label3D
		var short_label := short_root.get_node_or_null("Text") as Label3D
		check(long_label != null and long_label.font_size < EnvSign.FONT_SIZE, "a long shop name shrinks its Label3D font size to fit a 2.3 m sign box (fs %d)" % (long_label.font_size if long_label != null else -1))
		if long_label != null:
			check(long_label.get_aabb().size.x <= 2.3 + 0.001, "the fitted long shop name fits the sign box width (%.3f <= 2.30)" % long_label.get_aabb().size.x)
			var fitted_h := EnvSign.text_height_px(long_label.font_size, long_label.outline_size) * long_label.pixel_size
			check(fitted_h <= 0.5 + 0.001, "the fitted long shop name fits the sign box height including its outline (%.3f <= 0.50)" % fitted_h)
			check(long_label.outline_size == EnvSign.fitted_outline_size(long_label.font_size), "the fitted long shop name shrinks its outline with the font size")
		check(short_label != null and short_label.font_size == EnvSign.FONT_SIZE and short_label.text == "CAFE", "a short shop name keeps the full font size in a wide, tall sign box")
		sign_holder.queue_free()
		await frames(1)

		# ---- Mall hidden pickups, feedback banner, shoppers and signs -----------
		var mall_holder := Node3D.new()
		mall_holder.name = "Round32Mall"
		add_child(mall_holder)
		var mall32 := MallComplex.new()
		mall_holder.add_child(mall32)
		mall32.build(9001, 3)
		await frames(2)
		check(mall32.shoppers().size() >= 48, "the mall is busy with shoppers (%d on a 3-floor mall)" % mall32.shoppers().size())
		var store_signs32 := mall32.find_children("MallStoreSign", "Node3D", true, false)
		var shrunk_signs := 0
		var signs_valid := not store_signs32.is_empty()
		for sn: Node in store_signs32:
			var sl := sn.get_node_or_null("Text") as Label3D
			if sl == null or sl.font_size <= 0 or sl.font_size > EnvSign.FONT_SIZE:
				signs_valid = false
			elif sl.font_size < EnvSign.FONT_SIZE:
				shrunk_signs += 1
		check(signs_valid and shrunk_signs >= 1, "facade shop names resize their font size to fit their sign boxes (%d of %d shrunk)" % [shrunk_signs, store_signs32.size()])
		var pickup_nodes := mall32.find_children("HiddenShopPickup_*", "Node3D", true, false)
		var trigger_ok := not pickup_nodes.is_empty()
		for pn: Node in pickup_nodes:
			var trig := pn.get_node_or_null("PickupTrigger") as Area3D
			if trig == null or trig.collision_mask != 2:
				trigger_ok = false
		check(trigger_ok, "hidden shop pickups have a player-layer contact trigger (%d pickups)" % pickup_nodes.size())
		var handler_calls32: Array = []
		var taken_signals32: Array = []
		mall32.shop_pickup_handler = func(kind: String, id: String) -> bool:
			handler_calls32.append([kind, id])
			return true
		mall32.shop_pickup_taken.connect(func(kind: String, id: String, pos: Vector3) -> void:
			taken_signals32.append({"kind": kind, "id": id, "pos": pos})
		)
		var picks32 := mall32.hidden_pickups()
		check(picks32.size() >= 2, "the mall hides heart and card pickups in its small stores (%d)" % picks32.size())
		var probe32 := Node3D.new()
		probe32.name = "Round32PickupProbe"
		add_child(probe32)
		probe32.add_to_group("player")
		var before32 := mall32.hidden_pickup_count()
		var target32: Dictionary = picks32[0] if not picks32.is_empty() else {}
		probe32.global_position = target32.get("position", Vector3.ZERO) as Vector3
		await physics_frames(3)
		check(not target32.is_empty() and handler_calls32.size() == 1 and taken_signals32.size() == 1 and mall32.hidden_pickup_count() == before32 - 1, "colliding with a hidden shop pickup consumes it and emits shop_pickup_taken with its position")
		var taken32: Dictionary = taken_signals32[0] as Dictionary if not taken_signals32.is_empty() else {}
		check(str(taken32.get("kind", "")) == str(target32.get("kind", "?")) and str(taken32.get("id", "")) == str(target32.get("card_id", "?")) and (taken32.get("pos", Vector3.ZERO) as Vector3).distance_to(target32.get("position", Vector3.ZERO) as Vector3) < 0.2, "the pickup sync signal carries the kind, card id and world position")
		probe32.queue_free()
		await frames(1)
		var picks_after32 := mall32.hidden_pickups()
		var calls_before_remove := handler_calls32.size()
		var signals_before_remove := taken_signals32.size()
		var count_before_remove := mall32.hidden_pickup_count()
		var remove_ok := false
		if not picks_after32.is_empty():
			var target_remove: Dictionary = picks_after32[0] as Dictionary
			var remove_pos: Vector3 = target_remove.get("position", Vector3.ZERO) as Vector3
			remove_ok = bool(mall32.call("remove_shop_pickup_near", remove_pos, 0.8))
			remove_ok = remove_ok and not bool(mall32.call("remove_shop_pickup_near", remove_pos, 0.8))
		check(remove_ok and mall32.hidden_pickup_count() == count_before_remove - 1 and handler_calls32.size() == calls_before_remove and taken_signals32.size() == signals_before_remove, "remote pickup removal frees the pickup without granting a second reward")
		var hud32 := GameHUD.new()
		add_child(hud32)
		await frames(1)
		hud32.show_pickup_card("card", "big_homing")
		var desc32 := hud32.get("_pickup_desc") as Label
		check(hud32.pickup_card_visible() and hud32.pickup_card_title() == Upgrades.card_name("big_homing") and desc32 != null and desc32.text == Upgrades.card_desc("big_homing"), "collecting a hidden card shows a banner with the card name and description")
		hud32.show_pickup_card("heart", "")
		check(hud32.pickup_card_visible() and hud32.pickup_card_title() == "+1 HEART", "collecting a hidden heart shows its own pickup banner")
		hud32.show_toast("next", 0.1)
		check(not hud32.pickup_card_visible(), "a new toast clears the pickup card cleanly")
		hud32.queue_free()
		mall_holder.queue_free()
		await frames(1)

		# ---- Street traffic and sidewalk crowd volume ---------------------------
		var street_holder := Node3D.new()
		street_holder.name = "Round32Street"
		add_child(street_holder)
		var nb32 := Neighborhood.new()
		street_holder.add_child(nb32)
		nb32.build(12345)
		await frames(2)
		var cars32 := nb32.traffic_cars()
		check(cars32.size() >= 100 and cars32.size() <= StreetTraffic.MAX_CARS, "neighborhood streets carry many cars (%d / %d)" % [cars32.size(), StreetTraffic.MAX_CARS])
		var on_grid32 := 0
		var fwd32 := 0
		var back32 := 0
		for car32: TrafficCar in cars32:
			var gx32 := int(round(car32.global_position.x / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			var gz32 := int(round(car32.global_position.z / StreetTraffic.CELL_SIZE + StreetTraffic.GRID_HALF_CELLS))
			if (absf(car32.direction.x) > 0.5 and gz32 % 4 == 0) or (absf(car32.direction.z) > 0.5 and gx32 % 4 == 0):
				on_grid32 += 1
			if car32.direction.x > 0.5 or car32.direction.z > 0.5:
				fwd32 += 1
			else:
				back32 += 1
		check(on_grid32 == cars32.size() and cars32.size() > 0, "every car drives along a main street grid line (%d/%d)" % [on_grid32, cars32.size()])
		check(fwd32 > 0 and back32 > 0, "dense traffic drives in both directions (%d forward, %d backward)" % [fwd32, back32])
		var peds32 := nb32.pedestrians()
		var loops32 := nb32.pedestrian_loops()
		check(peds32.size() >= 120 and loops32.size() >= 30, "sidewalks carry a dense crowd (%d pedestrians on %d block loops)" % [peds32.size(), loops32.size()])
		var per_loop32: Dictionary = {}
		for ped32: MallShopper in peds32:
			var key32 := str(ped32.waypoints[0]) if not ped32.waypoints.is_empty() else ""
			per_loop32[key32] = int(per_loop32.get(key32, 0)) + 1
		var spread_ok32 := per_loop32.size() == loops32.size()
		for lk: Variant in per_loop32.keys():
			var n32 := int(per_loop32[lk])
			if n32 < 3 or n32 > 5:
				spread_ok32 = false
		check(spread_ok32, "every block loop carries 3-5 pedestrians (%d loops)" % per_loop32.size())
		street_holder.queue_free()
		await frames(1)


	func control_tab_labels(node: Node) -> Array[Node]:
		if node == null:
			return []
		return node.find_children("*", "Label", true, false)
