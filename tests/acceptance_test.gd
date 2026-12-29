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

	func wait_until(cond: Callable, timeout: float) -> bool:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if bool(cond.call()):
				return true
			await get_tree().process_frame
		return bool(cond.call())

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
		_clean_dir_files(ReplayStore.dir_override)
		_clean_dir_files(ReplayStore.highlights_dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.dir_override)
		DirAccess.make_dir_recursive_absolute(ReplayStore.highlights_dir_override)
		await wait(0.25)
		_test_config()
		_test_web_shell()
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
		# Restore the saved settings the tests changed.
		ReplayStore.dir_override = ""
		ReplayStore.highlights_dir_override = ""
		GameMaps.user_mods_dir_override = ""
		Game.set_username(_orig_username)
		Game.set_last_map(_orig_map)
		Game.mode = Game.Mode.SOLO
		Net.leave_game()
		await wait(0.2)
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
			check_eq(labels, ["Play Solo", "Multiplayer", "Mods", "Replays", "Options", "Credits", "Exit"], "menu buttons in order")
			check_eq(str(box.get_child(1).name), "MultiplayerButton", "Multiplayer button sits right after Play Solo")
			check_eq(str(box.get_child(2).name), "ModsButton", "Mods button sits right after Multiplayer")
			check_eq(str(box.get_child(3).name), "ReplaysButton", "Replays button sits right after Mods")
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
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 5, "picker shows one card per built-in map and the example mod")
		await frames(3)
		var fo := get_viewport().gui_get_focus_owner()
		check(fo != null and fo.name == "Card_street", "picker focuses the card for the last played map")
		var card_names: Array[String] = []
		for id: String in GameMaps.ORDER:
			var card := picker.find_child("Card_" + id, true, false) as Button
			check(card != null, "map card exists: " + id)
			if card != null:
				card_names.append(str(card.name))
				check(card.find_child("Preview", true, false) != null, "card has a painted preview: " + id)
		check_eq(card_names, ["Card_street", "Card_park", "Card_plaza", "Card_tutorial"], "cards follow map order")
		var example_card := picker.find_child("Card_example_arena", true, false) as Button
		check(example_card != null, "picker lists the example mod from res://mods")
		if example_card != null:
			var example_preview := example_card.find_child("Preview", true, false)
			check(example_preview is TextureRect and (example_preview as TextureRect).texture != null, "mod card shows the mod preview image")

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
		await _test_solo_arena_survival()
		await _test_mod_map_runs()
		await _test_single_peer_modes()

	func _test_modes_and_entities() -> void:
		print("== modes registry, arena maps and key-point entities ==")
		check_eq(GameModes.ALL, ["infinite", "arena", "koth", "ctf", "tdm", "ffa"], "six modes from mods/ModHelp.txt are registered")
		check_eq(GameModes.SOLO_MODES, ["infinite", "arena", "tutorial"], "solo modes: infinite, arena and tutorial")
		check_eq(GameModes.MULTIPLAYER_MODES, ["ffa", "tdm", "koth", "ctf"], "multiplayer modes: ffa, tdm, koth, ctf")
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
		check_eq(GameModes.target("ffa"), 10, "FFA target is 10 KOs")
		check_eq(GameModes.target("tdm"), 20, "TDM target is 20 KOs")
		check_eq(GameModes.target("koth"), 20, "KOTH target is 20 seconds")
		check_eq(GameModes.target("ctf"), 3, "CTF target is 3 captures")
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
				# Training Yard is the tutorial-only practice yard: no flags, hill or team pads.
				check_eq(GameMaps.modes_for_map(id), ["tutorial"], "tutorial map only runs the Tutorial mode")
				check_eq(int(feats.get("hill", 0)) + int(feats.get("flag_red", 0)) + int(feats.get("flag_blue", 0)) + int(feats.get("team_spawn_red", 0)) + int(feats.get("team_spawn_blue", 0)), 0, "tutorial yard has no tournament entities")
				check(int(feats.get("covers", 0)) >= 3, "tutorial yard has its cover props (%d)" % int(feats.get("covers", 0)))
				continue
			check_eq(int(feats.get("team_spawn_red", 0)), 3, "map has 3 red team spawns: " + id)
			check_eq(int(feats.get("team_spawn_blue", 0)), 3, "map has 3 blue team spawns: " + id)
			check_eq(int(feats.get("flag_red", 0)), 1, "map has a red flag point: " + id)
			check_eq(int(feats.get("flag_blue", 0)), 1, "map has a blue flag point: " + id)
			check_eq(int(feats.get("hill", 0)), 1, "map has a hill zone: " + id)
			check(int(feats.get("covers", 0)) >= 14, "map scene holds cover nodes: %s (%d)" % [id, int(feats.get("covers", 0))])
			check_eq(GameMaps.modes_for_map(id), GameModes.ALL, "built-in arena map supports all six modes: " + id)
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
			var boundary := scene.get_node_or_null("Boundary") as StaticBody3D
			check(boundary != null and boundary.get_child_count() == 4, "arena scene has four boundary wall colliders")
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
			for marker_name: String in ["Pad", "Label", "Pole", "Base", "Cloth", "Ring", "Rim"]:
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
		check(blue_spawn_label != null and blue_spawn_label.text == "BLUE SPAWN", "Blue team spawn label reads BLUE SPAWN")
		check(blue_mat != null and blue_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_BLUE)), "Blue team spawn pad uses the Blue team colour")
		get_tree().root.remove_child(blue_spawn)
		blue_spawn.free()
		var blue_flag := (load("res://ent/flag.tscn") as PackedScene).instantiate() as FlagPoint
		blue_flag.team = 1
		get_tree().root.add_child(blue_flag)
		var blue_flag_label := blue_flag.get_node_or_null("Label") as Label3D
		check(blue_flag_label != null and blue_flag_label.text == "BLUE FLAG", "Blue flag label reads BLUE FLAG")
		blue_flag.set_carried(true)
		check(blue_flag_label != null and blue_flag_label.text == "BLUE FLAG (TAKEN)" and blue_flag.carried, "flag label marks a carried flag as TAKEN")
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
		check_eq(GameMaps.modes_for_map("example_arena"), ["arena", "koth", "ctf", "tdm", "ffa"], "example mod supports arena and every multiplayer mode")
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
		send_key(KEY_Z, true)
		await wait(0.36)
		cam.set("_aim_pitch", 0.23)
		await frames(4)
		check_near(player.aim_pitch, 0.23, 0.02, "aim pitch feeds the throw direction")
		check(player.aim_dir.y > 0.2, "aimed direction points upward (y=%.2f)" % player.aim_dir.y)
		send_key(KEY_Z, false)
		await wait(0.04)
		var arc_ball := _newest_ball(main)
		check(arc_ball != null, "aimed ball spawns for the arc shot")
		if arc_ball != null:
			check_near(arc_ball.speed, Player.AIMED_THROW_SPEED, 0.01, "aimed ball uses the arc speed")
			check(arc_ball.arc_gravity > 0.0, "aimed ball flies under gravity")
			check(arc_ball.direction.y > 0.2, "aimed ball starts upward")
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
			var body := heart.find_child("Heart_rigid", true, false) as RigidBody3D
			check(body != null and body.freeze and body.collision_layer == 0, "heart model RigidBody is frozen with physics off")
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
		check_eq(GameMaps.modes_for_map("zz_selftest3"), ["koth", "ffa"], "hill-only mod map runs only koth and ffa")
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
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 8, "picker lists built-in and mod maps")
		var mode_label := picker.find_child("ModeLabel", true, false) as Label
		var prev_mode := picker.find_child("PrevModeButton", true, false) as Button
		var next_mode := picker.find_child("NextModeButton", true, false) as Button
		check(mode_label != null and mode_label.text.contains("INFINITE RUN"), "picker starts on the Infinite Run solo mode")
		check(prev_mode != null and next_mode != null, "picker has Prev Mode and Next Mode buttons")
		var card_mod_full := picker.find_child("Card_zz_selftest", true, false) as Button
		var card_mod_tiny := picker.find_child("Card_zz_selftest2", true, false) as Button
		var card_mod_koth := picker.find_child("Card_zz_selftest3", true, false) as Button
		var card_street := picker.find_child("Card_street", true, false) as Button
		check(card_mod_full != null and card_mod_tiny != null and card_mod_koth != null and card_street != null, "picker cards exist for built-in and mod maps")
		if card_mod_full == null or card_mod_tiny == null or card_mod_koth == null or card_street == null:
			return
		check(card_mod_tiny.disabled and card_mod_koth.disabled and card_mod_full.disabled, "mod maps are disabled for Infinite Run (it runs on the built-in streamed street)")
		check(not card_street.disabled, "built-in map is enabled for Infinite Run")
		var card_tutorial := picker.find_child("Card_tutorial", true, false) as Button
		check(card_tutorial != null and card_tutorial.disabled, "tutorial yard card is disabled for Infinite Run")
		next_mode.pressed.emit()
		await frames(3)
		check(mode_label.text.contains("ARENA SURVIVAL"), "Next Mode switches the picker to Arena Survival")
		check(not card_street.disabled and not card_mod_full.disabled and not card_mod_tiny.disabled, "Arena Survival enables the arena and spawn-only mod maps")
		check(card_mod_koth.disabled, "hill-only mod map stays disabled for Arena Survival")
		check(card_tutorial != null and card_tutorial.disabled, "tutorial yard card is disabled for Arena Survival")
		next_mode.pressed.emit()
		await frames(3)
		check(mode_label.text.contains("TUTORIAL"), "Next Mode again switches the picker to Tutorial")
		check(card_tutorial != null and not card_tutorial.disabled, "Tutorial enables the Training Yard card")
		check(card_street.disabled and card_mod_full.disabled and card_mod_tiny.disabled and card_mod_koth.disabled, "Tutorial disables every other map card")
		prev_mode.pressed.emit()
		await frames(3)
		check(mode_label.text.contains("ARENA SURVIVAL"), "Prev Mode returns to Arena Survival")
		var menu_id := menu.get_instance_id()
		card_street.pressed.emit()
		var main := await _wait_new_scene(menu_id, "Main", 14.0)
		check(main != null and main.name == "Main", "pressing a card starts the chosen solo mode")
		if main == null or main.name != "Main":
			return
		check_eq(str(main.get("map_id")), "street", "picker ran the chosen map")
		check_eq(str(main.get("game_mode")), "arena", "picker ran the chosen Arena Survival mode")
		check(bool(main.get("is_arena")), "Main is in solo Arena Survival")
		check_eq(Game.game_mode, "arena", "Game session remembers the solo mode")
		_check_solo_arena_state(main, "street")

	func _check_solo_arena_state(main: Node, map_id: String) -> void:
		var arena := main.get("arena") as Node3D
		check(arena != null and arena.name == "Arena", "arena scene is instanced under World")
		check(main.get("world") == null, "arena survival does not stream an infinite street")
		var hud := main.get("hud") as GameHUD
		check((hud.get("_map_label") as Label).text.contains(GameMaps.display_name(map_id).to_upper()) and (hud.get("_map_label") as Label).text.contains("ARENA SURVIVAL"), "HUD chip names the map and Arena Survival")
		check_eq((hud.get("_wave_label") as Label).text, "WAVE 1", "arena survival shows the wave counter")
		var player := main.get("player") as Player
		check(player != null and not player.lane_bounds, "arena kid is not clamped to the infinite lane")
		check_eq((main.get("_ffa_spawns") as Array).size(), 8, "arena main collected the free-for-all spawns")
		var flags: Dictionary = main.get("_flags") as Dictionary
		check(main.get("_hill") != null and flags.get(0) != null and flags.get(1) != null, "arena main collected hill and flag entities")
		check_eq(((main.get("_team_spawns") as Dictionary).get(0, []) as Array).size(), 3, "arena main collected 3 red team spawns")
		check_eq(((main.get("_team_spawns") as Dictionary).get(1, []) as Array).size(), 3, "arena main collected 3 blue team spawns")
		var spawn0: Vector3 = (main.get("_ffa_spawns") as Array)[0] as Vector3
		check_near(player.global_position.distance_to(spawn0), 0.0, 0.25, "arena kid starts on a spawn entity")
		var space := (main as Node3D).get_world_3d().direct_space_state
		var wall_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 1.0, 20.3), Vector3(0.0, 1.0, 23.0), 1))
		check(not wall_hit.is_empty(), "arena boundary wall blocks movement and snowballs")
		var ground_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 6.0, 0.0), Vector3(0.0, -1.0, 0.0), 1))
		check(not ground_hit.is_empty(), "arena ground is a collider at y = 0")

	func _test_solo_arena_survival() -> void:
		print("== solo Arena Survival: waves, free movement, game over, restart ==")
		var main: Node = get_tree().current_scene
		if main == null or main.name != "Main" or not bool(main.get("is_arena")):
			check(false, "arena Main is current")
			return
		await wait(0.35)
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		if player == null or hud == null:
			return
		player.invuln_time = 60.0
		# Free movement: no lane clamp; the kid can stand anywhere inside the walls.
		player.global_position = Vector3(15.0, 0.0, 15.0)
		await frames(4)
		check(player.global_position.x > 10.0 and player.global_position.z > 10.0, "kid moves freely across the arena (not clamped to the street lane)")
		player.global_position = Vector3(-17.0, 0.0, 16.0)
		await frames(4)
		check_near(player.global_position.x, -17.0, 0.05, "kid can reach the west side of the arena")
		player.global_position = Vector3(0.0, 0.0, 16.0)
		await frames(4)
		check_near(player.global_position.z, 16.0, 0.05, "kid can reach the south edge of the arena")
		# Waves spawn rival kids on the map.
		main.set("_arena_spawn_timer", 0.02)
		var spawned := await wait_until(func() -> bool: return (main.get("enemies") as Array).size() >= 1, 3.0)
		check(spawned, "Arena Survival spawns rival kids on the map")
		var enemies: Array = main.get("enemies") as Array
		if enemies.size() >= 1:
			var first := enemies[0] as Enemy
			check(first != null and not first.lane_bounds, "arena rival kids are not clamped to the street lane")
		await wait(0.4)
		check(float(main.get("run_time")) > 0.0, "Arena Survival counts survival time")
		check((hud.get("_ko_label") as Label).text.begins_with("WAVE 1") and (hud.get("_ko_label") as Label).text.contains(" s"), "HUD shows wave and time in Arena Survival (%s)" % (hud.get("_ko_label") as Label).text)
		check(int(main.get("score")) == int(main.get("kos")) * 100 + int(float(main.get("run_time"))), "arena score is 100 per KO plus seconds alive")
		# Rival kids throw lob arcs in the arena.
		var lob_seen := await wait_until(func() -> bool:
			for ball_variant: Variant in main.get("snowballs") as Array:
				var b := ball_variant as Snowball
				if b != null and is_instance_valid(b) and b.team == "enemy" and b.arc_gravity > 0.0:
					return true
			return false
		, 5.0)
		check(lob_seen, "arena rival kids throw gravity lobs that can arc over cover")
		# Waves are clear-based: the next wave never starts while a rival kid of
		# the current wave is still standing, no matter how much time passes.
		var wave1_size := int(main.call("_wave_size", 1))
		check_eq(wave1_size, 5, "arena wave 1 has 5 rival kids (3 + wave * 2)")
		for i in 8:
			main.set("_arena_spawn_timer", 0.005)
			await wait(0.08)
		check_eq(int(main.get("_wave_spawned")), wave1_size, "arena wave 1 spawns every rival kid of the wave")
		main.set("run_time", 40.0)
		await wait(0.4)
		check_eq(int(main.get("wave")), 1, "Arena Survival does not start wave 2 while wave 1 rival kids are still up")
		check((main.get("enemies") as Array).size() > 0, "wave 1 rival kids are still on the map")
		# Clear every wave 1 rival kid; wave 2 begins only after the last one.
		for e_variant: Variant in (main.get("enemies") as Array).duplicate():
			var e := e_variant as Enemy
			if e != null and is_instance_valid(e):
				e.despawn()
		await wait(0.3)
		check_eq((main.get("enemies") as Array).size(), 0, "every wave 1 rival kid is cleared")
		check_eq(int(main.get("wave")), 1, "wave 2 waits for the short break after wave 1 is cleared")
		check(float(main.get("_wave_break")) > 0.0, "a short break starts when the arena wave is cleared")
		check((hud.get("_toast_label") as Label).text.contains("WAVE 1 CLEARED"), "clearing a wave shows a WAVE CLEARED toast")
		var wave2_started := await wait_until(func() -> bool: return int(main.get("wave")) == 2, 4.0)
		check(wave2_started, "Arena Survival starts wave 2 after wave 1 is cleared")
		if wave2_started:
			check_eq((hud.get("_wave_label") as Label).text, "WAVE 2", "HUD shows wave 2")
			check_eq(int(main.get("_wave_spawned")), 0, "wave 2 starts its own spawn count")
			for i in 6:
				main.set("_arena_spawn_timer", 0.005)
				await wait(0.1)
			var w2_size := int(main.call("_wave_size", 2))
			check((main.get("enemies") as Array).size() > 0 and int(main.get("_wave_spawned")) <= w2_size, "wave 2 spawns fresh rival kids (%d of %d)" % [int(main.get("_wave_spawned")), w2_size])
		# Game over in Arena Survival and restart rebuilds the arena.
		player.invuln_time = 0.0
		player.hearts = 1
		hud.set_hearts(1)
		player.take_hit(1)
		check_eq(int(main.get("state")), 1, "losing all hearts ends the arena run")
		check(get_tree().paused, "arena game over pauses the run")
		var title := hud.get("_gameover_title") as Label
		var details := hud.get("_final_details") as Label
		check(title != null and title.text == "GAME OVER" and (hud.get("_gameover_overlay") as Control).visible, "arena game over overlay is shown")
		check(details != null and details.text.contains("TIME") and details.text.contains("KNOCKOUTS"), "arena game over shows time and knockouts (%s)" % (details.text if details != null else "missing"))
		var old_arena_id := (main.get("arena") as Node3D).get_instance_id()
		var pause := main.get("pause_menu") as PauseMenu
		(pause.get("_restart_button") as Button).pressed.emit()
		await wait(0.3)
		check_eq(int(main.get("state")), 0, "arena restart returns to PLAYING")
		var new_arena := main.get("arena") as Node3D
		check(new_arena != null and new_arena.get_instance_id() != old_arena_id, "arena restart rebuilds the arena scene")
		check(not get_tree().paused and player.active and player.hearts == Player.MAX_HEARTS, "arena restart refills hearts and resumes")
		check_near(player.global_position.distance_to((main.get("_ffa_spawns") as Array)[0] as Vector3), 0.0, 0.25, "arena restart puts the kid back at a spawn entity")
		check_eq((main.get("enemies") as Array).size(), 0, "arena restart clears rival kids")
		check_eq(int(main.get("kos")), 0, "arena restart resets the KO count")
		check_eq(get_tree().get_nodes_in_group("heart_pickups").size(), 0, "arena restart removes dropped hearts")
		check_eq(int(main.get("run_time")), 0, "arena restart resets survival time")
		check(new_arena.find_children("*", "Cover", true, false).size() >= 14, "restarted arena still has its cover nodes")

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
		check_eq(int(main.get("wave")), 1, "wave 2 waits for the short break after wave 1 is cleared")
		check(float(main.get("_wave_break")) > 0.0, "a short break starts when the infinite wave is cleared")
		check((hud.get("_toast_label") as Label).text.contains("WAVE 1 CLEARED"), "clearing an infinite wave shows a WAVE CLEARED toast")
		var lane_wave2 := await wait_until(func() -> bool: return int(main.get("wave")) == 2, 3.0)
		check(lane_wave2, "Infinite Run starts wave 2 after wave 1 is cleared")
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
		var local_body := mp_player.get_node_or_null("Pawn/Visual/Body") as MeshInstance3D
		var local_mat := local_body.material_override as StandardMaterial3D if local_body != null else null
		check(local_mat != null and local_mat.albedo_color.is_equal_approx(GameModes.player_color(0)), "local kid coat uses palette 0")
		var local_rec: Dictionary = (mp_main.get("mp_players") as Dictionary).get(1, {}) as Dictionary
		check_eq(int(local_rec.get("color", -1)), 0, "player record stores the colour index")
		var actors := mp_main.get_node("Actors") as Node3D
		var buddy := RemotePlayer.new()
		buddy.setup(2, "Buddy", 1)
		actors.add_child(buddy)
		await frames(2)
		check(buddy.get_node_or_null("Pawn") is PlayerPawn, "remote kid uses the reusable PlayerPawn scene")
		var rbody := buddy.get_node_or_null("Pawn/Visual/Body") as MeshInstance3D
		var rmat := rbody.material_override as StandardMaterial3D if rbody != null else null
		check(rmat != null and rmat.albedo_color.is_equal_approx(GameModes.player_color(1)), "remote kid coat uses its synced palette (index 1)")
		check(not rmat.albedo_color.is_equal_approx(local_mat.albedo_color), "remote kid colour differs from the local kid")
		var rtag := buddy.find_child("NameTag", true, false) as Label3D
		check(rtag != null and rtag.modulate.is_equal_approx(GameModes.player_color(1).lightened(0.35)), "remote name tag uses the player colour")
		buddy.apply_palette(4)
		await frames(2)
		rmat = rbody.material_override as StandardMaterial3D if rbody != null else null
		check(buddy.color_index == 4 and rmat != null and rmat.albedo_color.is_equal_approx(GameModes.player_color(4)), "a palette update repaints the remote kid")
		buddy.apply_team(GameModes.TEAM_BLUE)
		await frames(2)
		var team_mat := rbody.material_override as StandardMaterial3D if rbody != null else null
		var hat := buddy.get_node_or_null("Pawn/Visual/Hat") as MeshInstance3D
		var hat_mat := hat.material_override as StandardMaterial3D if hat != null else null
		check(team_mat != null and team_mat.albedo_color.is_equal_approx(GameModes.team_color(GameModes.TEAM_BLUE)), "team mode paints the remote coat in the team colour")
		check(hat_mat != null and hat_mat.albedo_color.is_equal_approx((GameModes.player_palette(4)["hat"] as Color)), "team mode keeps the personal hat colour for teammates")
		buddy.queue_free()
		await frames(2)
		mp_player.apply_team_color(GameModes.TEAM_RED)
		await frames(2)
		local_mat = local_body.material_override as StandardMaterial3D if local_body != null else null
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
		check_eq(button_count, 7, "main menu shows seven buttons (Play Solo, Multiplayer, Mods, Replays, Options, Credits, Exit)")
		check(last_button_bottom <= vis.size.y - 40.0, "all seven main menu buttons stay above the footer (bottom %.0f)" % last_button_bottom)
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
			var street_card := picker.find_child("Card_street", true, false) as Button
			check(scroll != null and back != null and street_card != null, "picker scroll, cards and Back button exist")
			if scroll != null and back != null and street_card != null:
				var srect := scroll.get_global_rect()
				var brect := back.get_global_rect()
				var crect := street_card.get_global_rect()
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
		hud.toggle_help()
		await frames(2)
		var help_panel := hud.get("_help_panel") as Control
		check(help_panel != null and help_panel.visible, "help panel opens")
		if help_panel != null:
			var hr := help_panel.get_global_rect()
			check(hr.end.y <= vis.size.y - 8.0 and hr.position.x >= 8.0 and hr.end.x <= vis.size.x - 8.0 and hr.position.y >= 8.0, "help panel fits on screen with padding (rect %s)" % str(hr))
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
		hud.show_match_over("PLAYER WITH A LONG NAME WINS", "First to 10 knockouts  •  A much longer result line that wraps onto a second line to check the padding of the multiplayer result panel", 1234, true)
		await frames(2)
		var mo_off := _offscreen_controls(hud)
		check(mo_off.is_empty(), "multiplayer match result overlay stays on screen with long text (%s)" % str(mo_off))
		var rows: Array[Dictionary] = []
		for i in 8:
			rows.append({"name": "Snow Kid %d" % (i + 1), "team": "—", "kos": 9 - i, "downs": i, "hearts": 3, "score": (9 - i) * 100, "team_id": -1, "is_me": i == 0})
		hud.show_playing()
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
		check((hud.get("_map_label") as Label).text.contains("FFA") and (hud.get("_ko_label") as Label).text.contains("FIRST TO 10 KOs"), "FFA HUD shows the mode and target")
		check_eq((hud.get("_wave_label") as Label).text, "FFA", "FFA HUD round label")
		var rival: Dictionary = main.call("_new_mp_record", "Rival", null)
		rival["kos"] = 10
		(main.get("mp_players") as Dictionary)[2] = rival
		main.call("_evaluate_match_end")
		await frames(2)
		check(bool(main.get("match_over")), "another player reaching 10 KOs ends the FFA match")
		check_eq((hud.get("_gameover_title") as Label).text, "RIVAL WINS", "result overlay names the FFA winner")
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == Color("ff8fa3"), "a loss title (RIVAL WINS) uses the red result colour, not win yellow")
		check((hud.get("_gameover_overlay") as Control).visible and not player.active, "FFA result overlay shows and the kid stops")
		check_eq((hud.get("_gameover_prompt") as Label).text, "PRESS START FOR OPTIONS", "result overlay hints Start for options")
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open() and not get_tree().paused, "Start opens the pause menu on the result overlay")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open(), "Escape closes the pause menu after a finished match")
		# ---- A reliable match_over event from the winner's peer ends the match --
		main = await _start_mp_scene("street", "ffa")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		var event_rival: Dictionary = main.call("_new_mp_record", "Rival", null)
		event_rival["kos"] = 10
		(main.get("mp_players") as Dictionary)[2] = event_rival
		main.call("_on_mp_event", 2, "match_over", GameModes.TEAM_NONE, 2)
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "RIVAL WINS", "a match_over event from the winner's peer ends the match (FFA)")
		check((hud.get("_final_details") as Label).text.contains("First to 10 knockouts"), "remote match_over shows the FFA target detail")
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == Color("ff8fa3"), "remote loss title uses the red result colour")
		# KOTH is the case where the winner's last state packet can be missing, so
		# the event alone must end the match on the other peers.
		main = await _start_mp_scene("plaza", "koth")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		var koth_rival: Dictionary = main.call("_new_mp_record", "HillHog", null)
		koth_rival["hill_points"] = 20.0
		(main.get("mp_players") as Dictionary)[2] = koth_rival
		main.call("_on_mp_event", 2, "match_over", GameModes.TEAM_NONE, 2)
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "HILLHOG WINS", "a match_over event ends KOTH even without a final state packet")
		check((hud.get("_final_details") as Label).text.contains("Held the hill for 20 s"), "remote KOTH result shows the hill time")
		# ---- FFA: the local kid wins with a confirmed 10th KO -------------------
		main = await _start_mp_scene("street", "ffa")
		if main == null or main.name != "Main":
			return
		hud = main.get("hud") as GameHUD
		player = main.get("player") as Player
		check(not bool(main.get("match_over")), "new FFA match is not over yet")
		main.set("kos", 9)
		main.call("_send_mp_state")
		main.call("_on_mp_hit", 1, 99, Vector3(0.0, 0.5, 0.0), true)
		await frames(2)
		check_eq(int(main.get("kos")), 10, "the 10th KO is counted for the local kid")
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "YOU WIN!", "10th KO wins the FFA match (YOU WIN!)")
		check((hud.get("_final_details") as Label).text.contains("First to 10 knockouts"), "FFA win detail names the target (%s)" % (hud.get("_final_details") as Label).text)
		check_eq(int(main.get("score")), 1000, "FFA score is 100 per KO (1000)")
		check(bool(main.get("_match_over_sent")), "the winning peer announces the result to the other peers")
		check((hud.get("_gameover_title") as Label).get_theme_color("font_color") == GameHUD.SUNNY, "a win title (YOU WIN!) uses the sunny result colour")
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
		var body := player.get_node_or_null("Pawn/Visual/Body") as MeshInstance3D
		var team_mat: StandardMaterial3D = null
		if body != null:
			team_mat = body.material_override as StandardMaterial3D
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
					for marker_name: String in ["Pad", "Label"]:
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
		(main.get("mp_players") as Dictionary)[1]["kos"] = 20
		main.call("_evaluate_match_end")
		await frames(2)
		check(bool(main.get("match_over")) and (hud.get("_gameover_title") as Label).text == "RED TEAM WINS!", "reaching 20 team KOs wins TDM for Red")
		check((hud.get("_final_details") as Label).text.contains("VICTORY"), "TDM Red win is a VICTORY for the local red kid (%s)" % (hud.get("_final_details") as Label).text)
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
		check((hud.get("_final_details") as Label).text.contains("0 — 20 knockouts"), "TDM defeat detail shows the knockout score (%s)" % (hud.get("_final_details") as Label).text)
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
		var hill_label := hill.get_node_or_null("Label") as Node3D
		check(hill_ring != null and hill_rim != null and hill_label != null and not hill_ring.visible and not hill_rim.visible and not hill_label.visible, "hill debug shapes are hidden in the game")
		check_eq((hud.get("_wave_label") as Label).text, "KOTH", "HUD round label shows KOTH")
		check((hud.get("_ko_label") as Label).text.begins_with("HILL 0.0 s / 20 s"), "KOTH HUD shows the hill timer (%s)" % (hud.get("_ko_label") as Label).text)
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
		main.set("hill_points", 19.9)
		var won := await wait_until(func() -> bool: return bool(main.get("match_over")), 1.2)
		check(won, "holding the hill to 20 seconds ends the match")
		check_eq((hud.get("_gameover_title") as Label).text, "YOU WIN!", "KOTH result overlay says YOU WIN!")
		check((hud.get("_final_details") as Label).text.contains("Held the hill for 20 s"), "KOTH win detail shows the hill time (%s)" % (hud.get("_final_details") as Label).text)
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
		check((hud.get("_ko_label") as Label).text.contains("CAPTURES") and (hud.get("_ko_label") as Label).text.contains("TO 3"), "CTF HUD shows the capture score and target (%s)" % (hud.get("_ko_label") as Label).text)
		var red_cloth := flag_red.get_node_or_null("Cloth") as MeshInstance3D
		var blue_cloth := flag_blue.get_node_or_null("Cloth") as MeshInstance3D
		check(red_cloth != null and blue_cloth != null and not red_cloth.visible and not blue_cloth.visible, "flag debug shapes stay hidden in the game")
		check(not flag_red.carried and not flag_blue.carried and flag_red.get_node_or_null("Pole") != null and flag_red.get_node_or_null("Label") != null, "both flags start at their bases with their editor shapes present")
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
		check_eq(int((main.get("_team_captures") as Dictionary).get(0, 0)), 1, "capture scores once the own flag is back home")
		check_eq(int(main.get("carrying")), -1, "the carried flag resets after the capture")
		check(not flag_blue.carried and not blue_cloth.visible, "the Blue flag returns home and its debug cloth stays hidden")
		check((hud.get("_ko_label") as Label).text.contains("RED 1"), "CTF HUD counts the Red capture (%s)" % (hud.get("_ko_label") as Label).text)
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "Blue flag taken again for the second capture")
		player.global_position = flag_red.global_position
		await frames(4)
		check_eq(int((main.get("_team_captures") as Dictionary).get(0, 0)), 2, "second capture counted")
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "Blue flag taken for the third capture")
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
		var respawned := await wait_until(func() -> bool: return not bool(main.get("downed")) and player.active, 4.0)
		check(respawned, "the downed CTF kid respawns")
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
		check_eq(int((main.get("_team_captures") as Dictionary).get(0, 0)), 3, "third capture counted")
		check(bool(main.get("match_over")), "third capture ends the CTF match")
		check_eq((hud.get("_gameover_title") as Label).text, "RED TEAM WINS!", "CTF result overlay names the Red team")
		check((hud.get("_final_details") as Label).text.contains("3 — 0 captures") and (hud.get("_final_details") as Label).text.contains("VICTORY"), "CTF result shows 3 — 0 captures and VICTORY (%s)" % (hud.get("_final_details") as Label).text)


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
			check(tutorial_scene.get_node_or_null("Boundary") is StaticBody3D and tutorial_scene.get_node_or_null("Ground") is StaticBody3D, "Training Yard has ground and boundary colliders")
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
		var card_tutorial := picker.find_child("Card_tutorial", true, false) as Button
		check(next_mode != null and mode_label != null and card_tutorial != null, "picker has the mode buttons and the Training Yard card")
		if next_mode == null or mode_label == null or card_tutorial == null:
			window.size = old_window_size
			return
		next_mode.pressed.emit()
		await frames(2)
		next_mode.pressed.emit()
		await frames(4)
		check(mode_label.text.contains("TUTORIAL"), "picker mode row reaches Tutorial")
		check(not card_tutorial.disabled, "Tutorial mode enables the Training Yard card")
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
				check(FileAccess.file_exists(copy_target), "Save Replay from the menu copies the replay file to a chosen path")
				# The Save Replay Copy dialog closes with pad B / Esc and keeps the menu open.
				rm.call("_on_save_copy_pressed")
				await frames(4)
				var rm_dialog := rm.find_child("SaveReplayCopyDialog", true, false) as FileDialog
				check(rm_dialog != null and rm_dialog.visible, "Save Replay Copy opens the file dialog on desktop")
				if rm_dialog != null and rm_dialog.visible:
					await tap_pad(JOY_BUTTON_B)
					await frames(4)
					var rm_nav := rm.get("_nav") as MenuInput
					check(not rm_dialog.visible, "pad B closes the Replays menu Save Copy dialog")
					check(rm.is_visible_in_tree() and get_tree().current_scene == menu, "pad B with the Save Copy dialog open keeps the Replays menu open")
					check(rm_nav != null and rm_nav.enabled, "Replays menu navigation resumes after closing the Save Copy dialog")
					check(get_viewport().gui_get_focus_owner() == rm.get("_save_button"), "focus returns to the Save Replay Copy button after the dialog closes")
					rm.call("_on_save_copy_pressed")
					await frames(4)
					if rm_dialog.visible:
						await tap_key(KEY_ESCAPE)
						await frames(4)
						check(not rm_dialog.visible, "Esc closes the Replays menu Save Copy dialog")
						check(rm.is_visible_in_tree() and rm_nav != null and rm_nav.enabled, "Esc with the Save Copy dialog open keeps the Replays menu open and usable")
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
					for step_i: int in 4:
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
			# B with the Save Replay file dialog open closes the dialog, not the viewer.
			viewer.call("_on_save_pressed")
			await frames(4)
			var save_dialog := viewer.find_child("SaveReplayDialog", true, false) as FileDialog
			check(save_dialog != null and save_dialog.visible, "Save Replay opens the file dialog on desktop")
			if save_dialog != null and save_dialog.visible:
				await tap_pad(JOY_BUTTON_B)
				await frames(4)
				check(not save_dialog.visible, "pad B closes the Save Replay dialog")
				check(viewer.is_inside_tree() and get_tree().current_scene == viewer, "pad B with the file dialog open keeps the replay viewer open")
				var viewer_nav := viewer.get("_nav") as MenuInput
				check(viewer_nav != null and viewer_nav.enabled, "viewer navigation resumes after closing the file dialog")
		Game.replay_path = ""

		# ---- 6. Controller layout restore -----------------------------------------
		if had_layout_key:
			ControllerLayout.set_layout(str(orig_layout_raw))
		else:
			PlayerConfig.erase_section_key(AppSettings.CUSTOM_SECTION, "GamepadLayout")
			ControllerLayout.apply()
		window.size = old_window_size
		await frames(2)

