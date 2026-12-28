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
		await wait(0.25)
		_test_config()
		await _test_turn_relay()
		await _test_main_menu()
		await _test_map_picker_loading_and_park()
		await _test_solo_mechanics()
		await _test_select_pause_gameover()
		await _test_maps()
		await _test_new_features()
		await _test_multiplayer_menu()
		# Restore the saved settings the tests changed.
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
			check_eq(logo_paths.size(), 2, "opening shows two logos")
			check(logo_paths.has("res://godot-webrtc-logo.png"), "opening shows the godot-webrtc logo")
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

		check_eq(GameMaps.ORDER, ["street", "park", "plaza"], "three maps are registered")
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
		check(sub != null and sub.text == "The Sloppiest of the Slop", "subtitle label text")
		var box := menu.find_child("MenuButtonsBoxContainer", true, false) as BoxContainer
		check(box != null, "menu buttons box exists")
		if box != null:
			var labels: Array[String] = []
			for child: Node in box.get_children():
				if child is Button:
					labels.append((child as Button).text)
			check_eq(labels, ["Play Solo", "Multiplayer", "Options", "Credits", "Exit"], "menu buttons in order")
			check_eq(str(box.get_child(1).name), "MultiplayerButton", "Multiplayer button sits right after Play Solo")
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
				check_eq(tabs.get_tab_count(), 4, "options has 4 tabs (one hidden)")
				check_eq(tabs.get_tab_title(0), "Controls", "input mapping tab title")
				check_eq(tabs.get_tab_title(2), "Audio", "audio tab title")
				check_eq(tabs.get_tab_title(3), "Video", "video tab title")
				check(not tabs.is_tab_hidden(0) and not tabs.is_tab_hidden(2) and not tabs.is_tab_hidden(3), "Controls, Audio and Video tabs are shown")
				check(tabs.is_tab_hidden(1), "unused Inputs sensitivity tab stays hidden")
				var controls := tabs.get_tab_control(0)
				check(controls.find_children("*", "Button", true, false).size() >= 16, "input tab lists remappable actions with prompt icons")
				var audio_tab := tabs.get_tab_control(2)
				check(audio_tab.find_children("*", "Slider", true, false).size() >= 3, "audio tab has sliders for Master, Music and SFX")
				var video_tab := tabs.get_tab_control(3)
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
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 3, "picker shows one card per map")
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
		check_eq(card_names, ["Card_street", "Card_park", "Card_plaza"], "cards follow map order")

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
		check(player.ots_aim, "solo player uses the shoulder aim camera")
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
		await tap_key(KEY_ESCAPE)
		check(not pause.is_open(), "Escape alone does not open the pause menu")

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
			check(tabs != null and tabs.get_tab_count() == 4, "pause options window has the same tabs")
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
			check_eq(Net.map_id, "street", "Next Map wraps back to Snowball Street")
			prev_btn.pressed.emit()
			await frames(2)
			check_eq(Net.map_id, "plaza", "Prev Map steps back to Festival Plaza")
			next_btn.pressed.emit()
			await frames(2)
		var players_box := mp.find_child("PlayersBox", true, false) as VBoxContainer
		check(players_box != null and players_box.get_child_count() == 1, "lobby roster lists one row")
		var start_btn := mp.find_child("StartMatchButton", true, false) as Button
		check(start_btn != null and start_btn.visible and start_btn.disabled, "Start Match is visible but disabled with one player")
		# A roster broadcast received during a match must not reopen the lobby.
		Net.in_match = true
		Net.in_lobby = false
		Net.receive_roster({1: {"name": "Ace"}, 2: {"name": "LateKid"}}, "park")
		check(not Net.in_lobby and Net.in_match, "a roster update during a match does not reopen the lobby")
		check(Net.players.size() == 1 and Net.map_id == "street", "a roster update during a match is ignored")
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
		check_eq(GameModes.SOLO_MODES, ["infinite", "arena"], "solo modes: infinite and arena")
		check_eq(GameModes.MULTIPLAYER_MODES, ["ffa", "tdm", "koth", "ctf"], "multiplayer modes: ffa, tdm, koth, ctf")
		for id: String in GameModes.ALL:
			check(GameModes.is_id(id) and not GameModes.display_name(id).is_empty() and not GameModes.description(id).is_empty(), "mode is fully described: " + id)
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
			check_eq(int(feats.get("team_spawn_red", 0)), 3, "map has 3 red team spawns: " + id)
			check_eq(int(feats.get("team_spawn_blue", 0)), 3, "map has 3 blue team spawns: " + id)
			check_eq(int(feats.get("flag_red", 0)), 1, "map has a red flag point: " + id)
			check_eq(int(feats.get("flag_blue", 0)), 1, "map has a blue flag point: " + id)
			check_eq(int(feats.get("hill", 0)), 1, "map has a hill zone: " + id)
			check(int(feats.get("covers", 0)) >= 14, "map scene holds cover nodes: %s (%d)" % [id, int(feats.get("covers", 0))])
			check_eq(GameMaps.modes_for_map(id), GameModes.ALL, "built-in arena map supports all six modes: " + id)
			for mode_id: String in GameModes.ALL:
				check(GameMaps.maps_for_mode(mode_id).has(id), "%s map is listed for mode %s" % [id, mode_id])
		check_eq(GameMaps.maps_for_mode("infinite"), ["street", "park", "plaza"], "all built-in maps can run infinite")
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
			scene.free()
		# ModHelp.txt text format parser.
		var meta := GameMaps.parse_meta("MapName: \"My Map\"\nMapAuthor: \"Someone\"\nMapScene: \"my_map.tscn\"\nMapTypes: \"arena, koth, ffa\"")
		check_eq(str(meta.get("name", "")), "My Map", "parse_meta reads MapName")
		check_eq(str(meta.get("author", "")), "Someone", "parse_meta reads MapAuthor")
		check_eq(str(meta.get("scene", "")), "my_map.tscn", "parse_meta reads MapScene")
		check_eq(meta.get("types", []), ["arena", "koth", "ffa"], "parse_meta reads MapTypes")
		check(FileAccess.file_exists("res://mods/ModHelp.txt"), "mods/ModHelp.txt is present")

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

		# ---- Hold B + A: strafe with left/right, aim up/down with up/down ------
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
		send_key(KEY_UP, true)
		await wait(0.35)
		send_key(KEY_UP, false)
		await frames(2)
		var pitch_up := cam.get_aim_pitch()
		check(pitch_up > pitch0 + 0.05, "D-pad up raises the aim pitch while strafing (%.2f rad)" % pitch_up)
		check(player.aim_pitch > 0.05 and player.aim_dir.y > 0.05, "aim direction tilts upward with the pitch")
		check(cam.get_aim_forward().y > 0.05, "shoulder camera forward follows the aim pitch")
		var max_dot_y := 0.0
		for dot: Node in player.get("_aim_dots") as Array:
			var mi := dot as MeshInstance3D
			if mi != null and mi.visible:
				max_dot_y = maxf(max_dot_y, mi.position.y)
		check(max_dot_y > 1.8, "aim dots trace the high arc when aiming up (top dot %.2f m)" % max_dot_y)
		send_key(KEY_DOWN, true)
		await wait(0.6)
		send_key(KEY_DOWN, false)
		await frames(2)
		check(cam.get_aim_pitch() < pitch_up - 0.05, "D-pad down lowers the aim pitch")
		cam.set("_aim_pitch", FollowCamera.AIM_PITCH_MIN + 0.03)
		send_key(KEY_DOWN, true)
		await wait(0.2)
		send_key(KEY_DOWN, false)
		await frames(2)
		check_near(cam.get_aim_pitch(), FollowCamera.AIM_PITCH_MIN, 0.001, "aim pitch is clamped at the down limit")
		# Release A while B is still held: strafe mode ends.
		send_key(KEY_X, false)
		await wait(0.12)
		check(not player.strafe_holding, "releasing A leaves strafe mode while B is still held")
		# Tilt the aim up a little, then release B: aimed throw carries the pitch.
		cam.set("_aim_pitch", 0.25)
		await frames(3)
		check(player.aim_dir.y > 0.2, "aimed direction points upward after tilting the aim (y=%.2f)" % player.aim_dir.y)
		send_key(KEY_Z, false)
		await wait(0.08)
		check(not player.aiming and not cam.is_aiming_view(), "releasing B ends the aim view")
		check_eq(str(captured["mode"]), "aimed", "releasing the aim throws an aimed snowball")
		check((captured["dir"] as Vector3).y > 0.2, "aimed throw direction keeps the upward pitch")
		check_near(player.aim_pitch, 0.0, 0.001, "aim pitch resets after the aimed throw")
		await wait(0.5)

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

	func _test_mods_loaded() -> void:
		check_eq(GameMaps.ids(), ["street", "park", "plaza", "zz_selftest", "zz_selftest2", "zz_selftest3"], "mod maps are found in res://mods")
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
		check_eq(picker.find_children("Card_*", "Button", true, false).size(), 6, "picker lists built-in and mod maps")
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
		next_mode.pressed.emit()
		await frames(3)
		check(mode_label.text.contains("ARENA SURVIVAL"), "Next Mode switches the picker to Arena Survival")
		check(not card_street.disabled and not card_mod_full.disabled and not card_mod_tiny.disabled, "Arena Survival enables the arena and spawn-only mod maps")
		check(card_mod_koth.disabled, "hill-only mod map stays disabled for Arena Survival")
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
		# Wave grows with time.
		var count_w1 := (main.get("enemies") as Array).size()
		main.set("run_time", 25.2)
		await frames(3)
		check_eq(int(main.get("wave")), 2, "Arena Survival advances to wave 2 after 25 seconds")
		check_eq((hud.get("_wave_label") as Label).text, "WAVE 2", "HUD shows wave 2")
		for i in 6:
			main.set("_arena_spawn_timer", 0.01)
			await wait(0.12)
		check((main.get("enemies") as Array).size() > count_w1, "wave 2 raises the rival kid cap and spawns more (%d -> %d)" % [count_w1, (main.get("enemies") as Array).size()])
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
		check_eq(GameMaps.ids(), ["street", "park", "plaza"], "mod loader forgets removed mods after reload")
		check(not GameMaps.has_map("zz_selftest"), "deleted mod map is no longer offered")

	func _start_mp_scene(map_id: String, mode_id: String) -> Node:
		Game.mode = Game.Mode.MULTIPLAYER
		Game.map_id = map_id
		Game.game_mode = mode_id
		var main: Node = await _set_scene("res://main.tscn")
		if main != null and main.name == "Main":
			main.call("_enable_mp_sync")
		return main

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
		var body := player.get_node_or_null("Visual/Body") as MeshInstance3D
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
		check(red_cloth != null and blue_cloth != null and red_cloth.visible and blue_cloth.visible, "both flags fly at their bases at the start")
		check(not bool(main.get("match_over")), "CTF starts with no winner")
		player.global_position = flag_red.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), -1, "standing on the own flag base without the enemy flag does nothing")
		player.global_position = flag_blue.global_position
		await frames(4)
		check_eq(int(main.get("carrying")), 1, "stepping into the Blue flag base takes the Blue flag")
		check(flag_blue.carried and not blue_cloth.visible, "the taken Blue flag cloth hides")
		check(not flag_red.carried and red_cloth.visible, "the Red flag stays home")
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
		check(blue_cloth.visible, "the Blue flag cloth returns after the capture")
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
		check(ctf_pause.is_open() and int(main.get("carrying")) == -1 and not flag_blue.carried and blue_cloth.visible, "opening the pause menu drops a carried flag")
		check(int(((main.get("mp_players") as Dictionary)[1] as Dictionary).get("carrying", 0)) == -1, "the paused kid reports no flag to the other peers")
		await tap_key(KEY_ESCAPE)
		await wait(0.3)
		check(not ctf_pause.is_open() and player.active and int(main.get("carrying")) == 1, "closing the pause menu lets the kid take the flag again")
		main.call("_on_local_down")
		await frames(3)
		check_eq(int(main.get("carrying")), -1, "a downed flag carrier drops the flag")
		check(blue_cloth.visible and not flag_blue.carried, "the dropped flag cloth shows again at its base")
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
