extends Node
## Two-process WebRTC (Tube addon) multiplayer test for Snowball Street.
## Start one host process and one client process (see tests/run_mp_test.sh):
##   godot --headless --path . res://tests/mp_test.tscn -- --role=host --session-file=/tmp/sb_mp_session.txt
##   godot --path . res://tests/mp_test.tscn -- --role=client --session-file=/tmp/sb_mp_session.txt --shots=/tmp/snowball_shots_mp
## The host writes its 5-character Tube session ID to the session file; the
## client (and the late-join probe) read that ID and join with it.
##
## Host: multiplayer menu -> username -> Create Session -> waits for the client ->
## Next Map (Frozen Park) -> Start Match -> checks the synced match, gets hit by
## the client's snowball, goes down, respawns, uses the scoreboard and the
## pause menu, then leaves through Pause -> Main Menu.
## Client: joins with the host's session ID -> lobby checks -> waits for the map change and the
## host's start -> match checks -> walks up and throws at the host -> sees the
## KO credit (+100 score), the host respawn, toggles the scoreboard, opens the
## pause menu -> gets dropped back to the main menu when the host leaves.
##
## Exit code 0 = all checks passed.

const MP_MENU_SCENE := "res://scenes/menus/multiplayer_menu.tscn"

func _ready() -> void:
	var driver := MpDriver.new()
	driver.name = "MpDriver"
	get_tree().root.add_child.call_deferred(driver)


class MpDriver extends Node:
	var _checks := 0
	var _fails := 0
	var _role := ""
	var _session_file := ""
	var _shots_dir := ""
	var _orig_username := "Snow Kid"
	var _orig_map := "street"
	var _lost_signal := false
	var _start_failed_reason := ""
	var _ready_flag := ""
	var _mods_dir := ""

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--role="):
				_role = arg.substr(7)
			elif arg.begins_with("--session-file="):
				_session_file = arg.substr(15)
			elif arg.begins_with("--shots="):
				_shots_dir = arg.substr(8)
			elif arg.begins_with("--ready-flag="):
				_ready_flag = arg.substr(13)
			elif arg.begins_with("--mods-dir="):
				_mods_dir = arg.substr(11)
		# Keep every process off the real player replays/mods folders.
		var replay_dir := OS.get_temp_dir().path_join("sb_mp_replays_%s_%d" % [_role, OS.get_process_id()])
		ReplayStore.dir_override = replay_dir
		ReplayStore.highlights_dir_override = replay_dir.path_join("highlights")
		if _mods_dir == "":
			_mods_dir = OS.get_temp_dir().path_join("sb_mp_mods_%s_%d" % [_role, OS.get_process_id()])
		DirAccess.make_dir_recursive_absolute(_mods_dir)
		GameMaps.user_mods_dir_override = _mods_dir
		GameMaps.reload_mods()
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

	func tap_key(keycode: Key, hold: float = 0.07, post: float = 0.28) -> void:
		send_key(keycode, true)
		await wait(hold)
		send_key(keycode, false)
		await wait(post)

	func _set_scene(path: String) -> Node:
		var packed := load(path) as PackedScene
		if packed == null:
			check(false, "scene loads: " + path)
			return null
		var inst := packed.instantiate()
		var old := get_tree().current_scene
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

	func _shot(file_name: String) -> void:
		if _shots_dir == "":
			return
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img == null:
			return
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		var err := img.save_png(_shots_dir.path_join(file_name))
		if err != OK:
			printerr("shot failed: ", file_name, " err=", err)

	func _publish_session_id(text: String) -> void:
		if _session_file == "":
			return
		var f := FileAccess.open(_session_file, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()

	func _read_session_id(timeout: float) -> String:
		if _session_file == "":
			return ""
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if FileAccess.file_exists(_session_file):
				var f := FileAccess.open(_session_file, FileAccess.READ)
				if f != null:
					var text := f.get_as_text().strip_edges()
					f.close()
					if text.length() == 5:
						return text
			await frames(2)
		return ""

	# -- Entry -----------------------------------------------------------------

	func _run() -> void:
		_orig_username = Game.username
		_orig_map = Game.map_id
		await wait(0.3)
		if _role == "host":
			await _run_host()
		elif _role == "client":
			await _run_client()
		elif _role == "late":
			await _run_late()
		else:
			check(false, "unknown or missing --role= (got '%s')" % _role)
		await _finish()

	func _finish() -> void:
		# Only the host restores the saved settings, after the client process
		# has exited, so both processes never race on the shared config file.
		if _role == "host":
			GameMaps.user_mods_dir_override = ""
			ReplayStore.dir_override = ""
			ReplayStore.highlights_dir_override = ""
			GameMaps.reload_mods()
			Game.set_username(_orig_username)
			Game.set_last_map(_orig_map)
		Net.leave_game()
		await wait(0.2)
		print("MPTEST role=", _role, " checks=", _checks, " fails=", _fails)
		get_tree().quit(0 if _fails == 0 else 1)

	# -- Shared match checks ---------------------------------------------------

	func _check_match_common(main: Node, tag: String, remote_name: String) -> void:
		check_eq(int(main.get("mode")), Game.Mode.MULTIPLAYER, tag + ": Main is in multiplayer mode")
		check(bool(main.get("is_multiplayer")), tag + ": is_multiplayer flag is set")
		check_eq(str(main.get("map_id")), "park", tag + ": match runs on Frozen Park")
		check_eq(int(main.get("state")), 0, tag + ": match starts in PLAYING")
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		var arena := main.get("arena") as Node3D
		check(player != null and hud != null and pause != null and arena != null, tag + ": Main wires player, HUD, pause menu and arena")
		if player == null or hud == null or pause == null or arena == null:
			return
		check(main.get("world") == null, tag + ": multiplayer uses the finite arena scene, not the streamed street")
		check(player.aim_camera != null, tag + ": multiplayer kid has the over-the-shoulder aim camera wired like solo")
		check(not player.hit_grants_invuln, tag + ": multiplayer hits grant no invulnerability frames")
		check(player.get_node_or_null("Pawn") is PlayerPawn, tag + ": local kid is built from the shared PlayerPawn scene")
		check_eq(str(main.get("game_mode")), "ffa", tag + ": match runs the lobby mode (ffa)")
		check_eq(Game.map_id, "park", tag + ": Game session remembers the match map")
		check_eq(Game.game_mode, "ffa", tag + ": Game session remembers the match mode")
		check((hud.get("_map_label") as Label).text.contains("FROZEN PARK"), tag + ": HUD map chip names Frozen Park")
		check((hud.get("_map_label") as Label).text.contains("FFA") and (hud.get("_map_label") as Label).text.contains("2 PLAYERS"), tag + ": HUD shows the mode and player count")
		check_eq((hud.get("_wave_label") as Label).text, "FFA", tag + ": HUD round label shows FFA")
		check((hud.get("_ko_label") as Label).text.contains("FIRST TO 3 KOs") and (hud.get("_ko_label") as Label).text.contains("ROUND 1"), tag + ": HUD shows the FFA round target (%s)" % (hud.get("_ko_label") as Label).text)
		check(ResourceLoader.exists(GameMaps.scene_path("park")) and GameMaps.scene_path("park") == "res://maps/park.tscn", tag + ": Frozen Park arena scene lives in res://maps/park.tscn")
		check_eq((main.get("_ffa_spawns") as Array).size(), 8, tag + ": arena scene delivers 8 free-for-all spawns")
		var flags: Dictionary = main.get("_flags") as Dictionary
		check(main.get("_hill") != null and flags.get(0) != null and flags.get(1) != null, tag + ": arena scene delivers hill and flag entities")
		var sorted_ids: Array = main.call("_sorted_peer_ids")
		var my_index := sorted_ids.find(int(main.get("my_peer_id")))
		var spawns: Array = main.get("_ffa_spawns") as Array
		var want_spawn: Vector3 = spawns[my_index % spawns.size()]
		check_near(player.global_position.distance_to(want_spawn), 0.0, 0.35, tag + ": kid spawns at its free-for-all spawn entity")
		check_eq((hud.get("_sound_label") as Label).text, "SELECT: SCOREBOARD", tag + ": HUD advertises the Select scoreboard")
		check(not hud.is_scoreboard_visible(), tag + ": scoreboard starts hidden")
		check(not (hud.get("_gameover_overlay") as Control).visible, tag + ": no GAME OVER overlay in multiplayer")
		check(not (hud.get("_help_panel") as Control).visible, tag + ": solo help panel stays hidden")
		check(not player.aiming and not player.crouched and not player.jumping, tag + ": kid starts idle")
		check_eq(player.hearts, Player.MAX_HEARTS, tag + ": kid starts with full hearts")
		var mp_players: Dictionary = main.get("mp_players")
		check_eq(mp_players.size(), 2, tag + ": both players are in the match")
		check_eq(player.color_index, my_index, tag + ": local colour index is the player's sorted peer index")
		check(int((mp_players[int(main.get("my_peer_id"))] as Dictionary).get("color", -1)) == player.color_index, tag + ": local record stores the synced colour index")
		var local_pawn := player.get_node_or_null("Pawn") as PlayerPawn
		var local_mat := local_pawn.model.surface_material("KidCoat") if local_pawn != null and local_pawn.model != null else null
		check(local_mat != null and local_mat.albedo_color.is_equal_approx(GameModes.player_color(player.color_index)), tag + ": local kid coat matches its synced palette")
		var remotes := get_tree().get_nodes_in_group("remote_players")
		check_eq(remotes.size(), 1, tag + ": one remote kid is spawned")
		if remotes.size() == 1:
			var remote := remotes[0] as RemotePlayer
			check(remote != null, tag + ": remote kid node is a RemotePlayer")
			if remote != null:
				check_eq(remote.display_name, remote_name, tag + ": remote kid carries the other player's username")
				var tag_label := remote.find_child("NameTag", true, false) as Label3D
				check(tag_label != null and tag_label.text == remote_name, tag + ": name tag floats over the remote kid")
				check(remote.get_node_or_null("Pawn") is PlayerPawn, tag + ": remote kid uses the shared PlayerPawn scene")
				var remote_index := sorted_ids.find(remote.peer_id)
				check_eq(remote.color_index, remote_index, tag + ": remote colour index follows the sorted peer order")
				check(remote.color_index != player.color_index, tag + ": each player gets a different colour index")
				check(int((mp_players[remote.peer_id] as Dictionary).get("color", -1)) == remote.color_index, tag + ": remote record stores the same colour index")
				var remote_pawn := remote.get_node_or_null("Pawn") as PlayerPawn
				var remote_mat := remote_pawn.model.surface_material("KidCoat") if remote_pawn != null and remote_pawn.model != null else null
				check(remote_mat != null and remote_mat.albedo_color.is_equal_approx(GameModes.player_color(remote.color_index)), tag + ": remote kid coat matches its synced palette")
				check(local_mat != null and remote_mat != null and not local_mat.albedo_color.is_equal_approx(remote_mat.albedo_color), tag + ": the two players are painted in different colours")
		check_eq(get_tree().get_nodes_in_group("enemies").size(), 0, tag + ": multiplayer spawns no AI enemies")

	# -- Host ------------------------------------------------------------------

	func _run_host() -> void:
		Net.start_failed.connect(func(reason: String) -> void: _start_failed_reason = reason)
		print("== host: lobby ==")
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "host: multiplayer menu opens")
		if mp == null:
			return
		await wait(0.35)
		var user_edit := mp.find_child("UsernameEdit", true, false) as LineEdit
		var host_btn := mp.find_child("HostButton", true, false) as Button
		check(user_edit != null and host_btn != null, "host: setup controls exist")
		if user_edit == null or host_btn == null:
			return
		check(TubeClient.is_webrtc_available(), "host: WebRTC peer connections are available")
		check(Net.tube_client != null and Net.tube_client.get_parent() == get_tree().root, "host: TubeClient is set up under /root")
		user_edit.text = "HostKid"
		# The lobby starts on the last played map; pin it so Next Map is predictable.
		Game.map_id = "street"
		host_btn.pressed.emit()
		var hosted := await wait_until(func() -> bool: return Net.in_lobby and Net.is_host, 20.0)
		check(hosted, "host: Create Session opens a lobby over WebRTC (Tube)")
		if not hosted:
			return
		check_eq(Net.session_id.length(), 5, "host: lobby has a 5-character session ID")
		check(Net.is_session_id_format_valid(Net.session_id), "host: session ID uses the session character set")
		_publish_session_id(Net.session_id)
		check_eq(Net.my_id(), 1, "host: host is peer 1")
		check_eq(Net.player_name(1), "HostKid", "host: host name is HostKid")
		check_eq(Net.map_id, "street", "host: lobby starts on the last played map (street)")
		var lobby_view := mp.find_child("LobbyView", true, false) as Control
		check(lobby_view != null and lobby_view.visible, "host: lobby view is shown")
		var start_btn := mp.find_child("StartMatchButton", true, false) as Button
		var next_btn := mp.find_child("NextMapButton", true, false) as Button
		check(start_btn != null and start_btn.disabled, "host: Start Match is disabled while alone")

		var joined := await wait_until(func() -> bool: return Net.players.size() == 2, 25.0)
		check(joined, "host: client joins the lobby (roster %d)" % Net.players.size())
		if not joined:
			return
		var client_id := 0
		for id_variant: Variant in Net.players.keys():
			if int(id_variant) != 1:
				client_id = int(id_variant)
		check_eq(Net.player_name(client_id), "ClientKid", "host: client name comes from the join form")
		await wait(0.3)
		var count_label := mp.find_child("CountLabel", true, false) as Label
		check(count_label != null and count_label.text.begins_with("2 / "), "host: lobby shows 2 players")
		var players_box := mp.find_child("PlayersBox", true, false) as VBoxContainer
		check(players_box != null and players_box.get_child_count() == 2, "host: roster lists both players")
		check(players_box != null and players_box.find_child("PlayerRow1", false, false) != null, "host: host row is PlayerRow1")
		check(players_box != null and players_box.find_child("PlayerRow%d" % client_id, false, false) != null, "host: client row exists")
		check(start_btn != null and not start_btn.disabled, "host: Start Match unlocks with two players")
		var host_sid_label := mp.find_child("SessionIdLabel", true, false) as Label
		check(host_sid_label != null and host_sid_label.text == Net.session_id, "host: lobby shows the session ID to share")

		# Lobby mode row: the host cycles modes and the roster shows team tags.
		var mode_label := mp.find_child("LobbyModeLabel", true, false) as Label
		check(mode_label != null and mode_label.text.contains("FREE FOR ALL"), "host: lobby mode label starts at Free For All")
		var next_mode_btn := mp.find_child("NextModeButton", true, false) as Button
		var prev_mode_btn := mp.find_child("PrevModeButton", true, false) as Button
		check(next_mode_btn != null and prev_mode_btn != null, "host: lobby mode buttons exist")
		if next_mode_btn != null and prev_mode_btn != null:
			next_mode_btn.pressed.emit()
			await frames(3)
			check_eq(Net.mode_id, "tdm", "host: Next Mode switches the lobby to TDM")
			check(mode_label != null and mode_label.text.contains("TEAM DEATHMATCH"), "host: lobby mode label shows Team Deathmatch")
			var team_tags: Array[String] = []
			if players_box != null:
				for node: Node in players_box.find_children("*", "Label", true, false):
					var l := node as Label
					if l != null and l.text.begins_with("TEAM "):
						team_tags.append(l.text)
			check(team_tags.has("TEAM RED") and team_tags.has("TEAM BLUE"), "host: TDM roster rows show RED and BLUE teams")
			await wait(0.7)
			prev_mode_btn.pressed.emit()
			await frames(3)
			check_eq(Net.mode_id, "ffa", "host: Prev Mode returns the lobby to FFA")
			check(mode_label != null and mode_label.text.contains("FREE FOR ALL"), "host: lobby mode label shows Free For All again")
			await wait(0.5)

		# Host switches the lobby map to Frozen Park.
		check(next_btn != null, "host: Next Map button exists")
		if next_btn != null:
			next_btn.pressed.emit()
			await frames(3)
		check_eq(Net.map_id, "park", "host: lobby map switches to park")
		var map_label := mp.find_child("LobbyMapLabel", true, false) as Label
		check(map_label != null and map_label.text.contains("FROZEN PARK"), "host: lobby map label shows Frozen Park")
		await wait(1.0)

		# Start the match.
		print("== host: match ==")
		var mp_id := mp.get_instance_id()
		check(start_btn != null, "host: Start Match button still exists")
		if start_btn == null:
			return
		start_btn.pressed.emit()
		await frames(3)
		check(Net.in_match and not Net.in_lobby, "host: Start Match begins the match")
		var main: Node = await _wait_new_scene(mp_id, "Main", 14.0)
		check(main != null and main.name == "Main", "host: match scene loads")
		if main == null or main.name != "Main":
			return
		var sync_ok := await wait_until(func() -> bool: return bool(main.get("_mp_sync_enabled")), 9.0)
		check(sync_ok, "host: multiplayer sync enabled once both peers loaded")
		# Tell the launcher the match is live, so it can start a late-join probe.
		if _ready_flag != "":
			var flag_file := FileAccess.open(_ready_flag, FileAccess.WRITE)
			if flag_file != null:
				flag_file.store_string("ready")
				flag_file.close()
		await _check_match_common(main, "host", "ClientKid")
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		if player == null or hud == null or pause == null:
			return
		var mp_players: Dictionary = main.get("mp_players")
		if not mp_players.has(client_id):
			check(false, "host: client record exists in mp_players")
			return
		var rec_client: Dictionary = mp_players[client_id]

		# Clear covers so the client's snowball has a free lane.
		for node: Node in get_tree().get_nodes_in_group("cover"):
			node.queue_free()
		await wait(0.3)
		check_eq(get_tree().get_nodes_in_group("cover").size(), 0, "host: covers cleared for the hit test")

		# Stand still at (15, 8.7) with one heart, on the client's throw line.
		player.global_position = Vector3(15.0, 0.0, 8.7)
		player.invuln_time = 0.0
		player.hearts = 1
		hud.set_hearts(1)
		await frames(3)
		main.set("_mp_send_timer", 0.0)
		main.call("_send_mp_state")
		check_near(player.global_position.x, 15.0, 0.25, "host: host kid teleported for the hit test")
		var was_downed := await wait_until(func() -> bool: return bool(main.get("downed")), 12.0)
		check(was_downed, "host: client snowball downs the host kid")
		if not was_downed:
			return
		check_eq(player.hearts, 0, "host: host hearts drop to 0")
		check(not player.active, "host: downed kid is inactive")
		check((hud.get("_down_label") as Control).visible, "host: DOWN banner shows on the host")
		check_eq(int(mp_players[1].get("downs", 0)), 1, "host: host record counts one down")
		check(float(main.get("_respawn_timer")) > 8.0 and float(main.get("_respawn_timer")) <= 10.0, "host: respawn timer is about 10 seconds (%s)" % str(main.get("_respawn_timer")))
		var host_pawn := player.get_node_or_null("Pawn") as PlayerPawn
		check(host_pawn != null and host_pawn.is_ragdolled(), "host: the downed kid goes limp as a ragdoll")
		var host_death := main.get("_death_overlay") as DeathReplayOverlay
		check(host_death != null and host_death.title_text() == "HOW YOU DIED", "host: going down opens the HOW YOU DIED death replay")
		check(host_death != null and UiModal.any(), "host: the death replay is a modal screen")
		check(host_death != null and host_death.respawn_skippable(), "host: the respawn timer is skippable in a 1v1 / two-player match")
		await wait(0.5)
		check(bool(main.get("downed")) and host_pawn != null and host_pawn.is_ragdolled(), "host: the ragdoll stays until the kid respawns")
		if host_death != null:
			if _shots_dir != "":
				await _shot("15b_mp_host_death_replay.png")
			host_death.skip_now(true)
		var host_back_early := await wait_until(func() -> bool: return not bool(main.get("downed")) and player.active, 2.0)
		check(host_back_early, "host: skipping the 1v1 death replay respawns the kid at once")
		check(not UiModal.any(), "host: the death replay modal closes on respawn")
		check(host_pawn != null and not host_pawn.is_ragdolled(), "host: the ragdoll ends when the kid respawns")

		# The attacker's state packet brings the KO count and the +100 score.
		var scored := await wait_until(func() -> bool: return int(rec_client.get("kos", 0)) == 1 and int(rec_client.get("score", 0)) >= 100, 4.0)
		check(scored, "host: sees the client's KO count and +100 score (kos=%d score=%d)" % [int(rec_client.get("kos", 0)), int(rec_client.get("score", 0))])
		check(int(rec_client.get("score", 0)) == int(rec_client.get("kos", 0)) * 100, "host: client score is 100 per KO in an arena match")

		# Respawn after the skipped death replay (1v1 lets the player skip the timer).
		var back := host_back_early
		check(back, "host: host kid respawns after the down timer")
		if back:
			check(player.active and player.hearts == Player.MAX_HEARTS, "host: respawn refills hearts and re-activates the kid")
			check(not (hud.get("_down_label") as Control).visible, "host: DOWN banner hides after respawn")
			# Spawn protection is the only invulnerability in multiplayer.
			check(player.invuln_time > 0.0, "host: respawn grants spawn protection (invuln %.2f s)" % player.invuln_time)
			var prot_hearts := player.hearts
			check(not player.take_hit(1) and player.hearts == prot_hearts, "host: spawn protection blocks a hit right after respawn")
			player.invuln_time = 0.0
			check(player.take_hit(1) and player.hearts == prot_hearts - 1, "host: once spawn protection ends a hit costs a heart")
			check(player.invuln_time == 0.0, "host: that multiplayer hit adds no invulnerability frames")
			check(player.take_hit(1) and player.hearts == prot_hearts - 2, "host: a follow-up multiplayer hit also lands (no i-frames)")
			player.hearts = Player.MAX_HEARTS
			player.invuln_time = 0.0
			hud.set_hearts(Player.MAX_HEARTS)
			await frames(2)
			main.set("_mp_send_timer", 0.0)
			main.call("_send_mp_state")

		# Select toggles the scoreboard.
		print("== host: scoreboard + pause ==")
		await tap_key(KEY_SHIFT)
		check(bool(main.get("scoreboard_visible")) and hud.is_scoreboard_visible(), "host: Select opens the scoreboard in multiplayer")
		check(not (hud.get("_help_panel") as Control).visible, "host: Select does not open the solo help panel in multiplayer")
		await wait(0.45)
		var rows: Array = main.call("_build_scoreboard_rows")
		check_eq(rows.size(), 2, "host: scoreboard has two rows")
		if rows.size() == 2:
			var top_row: Dictionary = rows[0]
			var low_row: Dictionary = rows[1]
			check_eq(str(top_row.get("name", "")), "ClientKid", "host: scoreboard sorts the client on top after the KO")
			check(int(top_row.get("kos", 0)) == 1 and int(top_row.get("score", 0)) >= 100, "host: client row shows 1 KO and 100+ score")
			check_eq(str(low_row.get("name", "")), "HostKid", "host: host row is second")
			check(bool(low_row.get("is_me", false)), "host: host row is marked as the local player")
			check_eq(int(low_row.get("downs", 0)), 1, "host: host row shows the down")
			check_eq(str(low_row.get("team", "")), "—", "host: FFA scoreboard shows a dash in the team column")
		var grid := hud.get("_scoreboard_grid") as GridContainer
		check(grid != null and grid.get_child_count() >= 18, "host: scoreboard grid shows headers and both rows")
		if grid != null:
			var header_texts: Array[String] = []
			for i in 6:
				var cell := grid.get_child(i) as Label
				if cell != null:
					header_texts.append(cell.text)
			check_eq(header_texts, ["PLAYER", "TEAM", "KOs", "DOWNS", "HEARTS", "SCORE"], "host: scoreboard header columns")
		await tap_key(KEY_SHIFT)
		check(not bool(main.get("scoreboard_visible")) and not hud.is_scoreboard_visible(), "host: Select closes the scoreboard again")

		# Start opens the pause menu without freezing the match.
		check(not pause.is_open(), "host: pause menu starts closed")
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open(), "host: Start opens the pause menu in multiplayer")
		check(not get_tree().paused, "host: multiplayer pause does not freeze the match")
		check(not player.active, "host: pause stops the local kid in multiplayer")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open() and not get_tree().paused, "host: Escape closes the multiplayer pause menu")
		check(player.active, "host: closing the menu re-activates the kid")

		# Versus rounds: round losers pick modifier cards, winners get none.
		print("== host: versus rounds + modifier cards ==")
		var host_session := Net.session_id
		rec_client["kos"] = 3
		rec_client["score"] = 300
		main.call("_evaluate_match_end")
		await frames(3)
		check(not bool(main.get("match_over")), "host: one FFA round win does not end the best-of-3 match")
		check_eq(int((main.get("_round_wins") as Dictionary).get(client_id, 0)), 1, "host: the client is credited with round 1")
		check(bool(main.get("_round_waiting_cards")), "host: the finished round waits for the loser's modifier card")
		var host_ov := main.get("upgrade_overlay") as UpgradeOverlay
		check(host_ov != null and host_ov.is_picking(), "host: the round 1 loser (host) gets the modifier card picker")
		check(not get_tree().paused and not player.active, "host: the losing host is frozen while the shared match keeps running")
		var host_offers: Array[String] = host_ov.offers() if host_ov != null else []
		check_eq(host_offers.size(), 3, "host: the losing host is offered 3 modifier cards")
		var host_pick := host_offers[0] if host_offers.size() > 0 else ""
		check(host_ov != null and host_ov.choose_index(0), "host: the host picks a modifier card")
		check(player.cards.has(host_pick), "host: the picked modifier card is applied to the host (%s)" % host_pick)
		var host_round2 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 2 and bool(main.get("_round_active")) and player.active, 10.0)
		check(host_round2, "host: round 2 starts after the host picked its modifier card")
		(main.get("mp_players") as Dictionary)[1]["kos"] = 3
		main.set("kos", 3)
		main.call("_send_mp_state")
		main.call("_evaluate_match_end")
		check(not bool(main.get("match_over")), "host: round 2 win ties the series 1-1")
		check_eq(int((main.get("_round_wins") as Dictionary).get(1, 0)), 1, "host: the host is credited with round 2")
		var host_wait := main.get("upgrade_overlay") as UpgradeOverlay
		check(bool(main.get("_round_waiting_cards")) and host_wait != null and host_wait.is_open() and not host_wait.is_picking(), "host: the round winner sees the waiting panel, not cards")
		await frames(3)
		var host_round3 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 3 and bool(main.get("_round_active")) and player.active, 14.0)
		check(host_round3, "host: round 3 starts after the client picked its modifier card")
		# Let the client enter round 3 before the host ends the match.
		await wait(0.5)
		(main.get("mp_players") as Dictionary)[1]["kos"] = 3
		main.set("kos", 3)
		main.call("_evaluate_match_end")
		await frames(3)
		check(bool(main.get("match_over")), "host: winning round 3 wins the best-of-3 FFA match")
		check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 1") and (hud.get("_final_details") as Label).text.contains("Best of 3"), "host: result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		check(bool(main.get("_replay_saved")) and main.get("_replay_data") != null, "host: match replay is recorded and saved")
		var host_replays: Array[Dictionary] = ReplayStore.list_replays()
		check(not host_replays.is_empty(), "host: replay file exists in the host's replays folder (%d)" % host_replays.size())
		var host_data := ReplayStore.load_replay(str(main.get("_replay_saved_path")))
		check(host_data != null and host_data.is_multiplayer and host_data.players.size() == 2, "host: saved replay resource holds both players")
		var host_match_main_id := main.get_instance_id()
		if host_data != null:
				check_eq(host_data.expires_unix - host_data.created_unix, ReplayStore.SECONDS_KEPT, "host: replay expires after 30 days")
				check(host_data.events.size() >= 2, "host: replay recorded the throw and hit events (%d events)" % host_data.events.size())
				check(not host_data.highlights.is_empty(), "host: replay has auto-generated highlights")
				check(host_data.duration > 0.5, "host: replay has a duration (%.2f s)" % host_data.duration)
		var host_vc := main.get("_victory_cinematic") as VictoryCinematic
		check(host_vc != null and host_vc.winner_name().to_upper() == "HOSTKID" and host_vc.title_text() == "VICTORY" and host_vc.clip_name().begins_with("Victory_"), "host: victory cinematic shows HostKid with a victory animation (%s / %s)" % [host_vc.winner_name() if host_vc != null else "?", host_vc.clip_name() if host_vc != null else "?"])
		check(main.get("_potg_overlay") == null and not bool(main.get("_potg_flow_active")), "host: Play of the Game waits for the victory cinematic")
		if host_vc != null:
			if _shots_dir != "":
				await wait(0.4)
				await _shot("20a_mp_host_victory.png")
			host_vc.skip_now()
		await frames(2)
		var host_potg_wait := await wait_until(func() -> bool: return main.get("_potg_overlay") != null, 6.0)
		check(host_potg_wait, "host: Play of the Game overlay opens after the victory cinematic")
		var host_potg := main.get("_potg_overlay") as PotgOverlay
		if host_potg != null:
				var host_clip := host_potg.clip_end() - host_potg.clip_start()
				check(host_potg.title_text() != "", "host: PotG overlay shows a title (%s)" % host_potg.title_text())
				check(host_clip > 0.01 and host_clip <= 30.0 + 0.001, "host: PotG clip stays inside the 30 s limit (%.2f s)" % host_clip)
				if _shots_dir != "":
						await wait(0.3)
						await _shot("20_mp_host_potg.png")
				host_potg.skip_now()
		await frames(3)
		check(main.get("_potg_overlay") == null, "host: skipping closes the Play of the Game overlay")
		check((hud.get("_gameover_prompt") as Label).text.contains("RETURNING TO LOBBY"), "host: result overlay says it is returning to the lobby (%s)" % (hud.get("_gameover_prompt") as Label).text)
		var host_again := hud.get("_play_again_button") as Button
		var host_menu := hud.get("_menu_button") as Button
		check(host_again != null and host_again.visible and host_again.text == "PLAY AGAIN" and not host_again.disabled, "host: multiplayer result overlay offers a PLAY AGAIN button")
		check(host_menu != null and host_menu.visible and host_menu.text == "MAIN MENU" and not host_menu.disabled, "host: multiplayer result overlay offers a MAIN MENU button")
		# The host waits on the result screen (auto-return takes 20 s); the
		# client's PLAY AGAIN button asks the host to return everyone now.
		check((hud.get("_gameover_prompt") as Label).text.contains("RETURNING TO LOBBY IN"), "host: result overlay shows the lobby return countdown (%s)" % (hud.get("_gameover_prompt") as Label).text)
		var mp2: Node = await _wait_new_scene(host_match_main_id, "MultiplayerMenu", 12.0)
		check(mp2 != null and mp2.name == "MultiplayerMenu", "host: after the recap the host returns to the lobby, not the main menu")
		if mp2 == null or mp2.name != "MultiplayerMenu":
				return
		await wait(0.4)
		check(Net.in_lobby and not Net.in_match and Net.is_host, "host: network session stays in the lobby after the match")
		check_eq(Net.session_id, host_session, "host: same session id is kept for the next round")
		check_eq(Net.players.size(), 2, "host: roster keeps both players in the returned lobby")
		var lobby2 := mp2.find_child("LobbyView", true, false) as Control
		check(lobby2 != null and lobby2.visible, "host: lobby view is shown after returning")
		var hint2 := mp2.get("_lobby_hint") as Label
		check(hint2 != null and hint2.text.contains("Back in the lobby"), "host: returned lobby shows the back-in-lobby notice (%s)" % (hint2.text if hint2 != null else ""))
		check(not Net.just_returned, "host: return notice is cleared after showing once")
		var start2 := mp2.find_child("StartMatchButton", true, false) as Button
		check(start2 != null and start2.visible and not start2.disabled, "host: Start Match is enabled for the next round")
		if start2 == null:
				return
		# Host first picks mp_fort_bad: the client has a different version of
		# that same-id mod, so the start must be refused with a clear message
		# and both peers stay in the lobby.
		var next_map2 := mp2.find_child("NextMapButton", true, false) as Button
		check(next_map2 != null, "host: lobby map controls are back after returning")
		var steps := 0
		while Net.map_id != "mp_fort_bad" and steps < 16 and next_map2 != null:
				next_map2.pressed.emit()
				steps += 1
				await wait(0.25)
		check_eq(Net.map_id, "mp_fort_bad", "host: lobby map picker includes the mismatch test mod")
		await wait(0.5)
		_start_failed_reason = ""
		start2.pressed.emit()
		var mismatch_seen := await wait_until(func() -> bool: return _start_failed_reason.contains("different version"), 8.0)
		check(mismatch_seen, "host: a different same-id mod on a client stops the start (%s)" % _start_failed_reason)
		check(Net.in_lobby and not Net.in_match and not Net.is_start_busy(), "host: the mod mismatch leaves the host in the lobby")
		check(hint2 != null and hint2.text.contains("different version"), "host: lobby shows the mod mismatch message (%s)" % (hint2.text if hint2 != null else ""))
		# Now the host picks mp_fort; the client does not have it yet.
		steps = 0
		while Net.map_id != "mp_fort" and steps < 16 and next_map2 != null:
				next_map2.pressed.emit()
				steps += 1
				await wait(0.25)
		check_eq(Net.map_id, "mp_fort", "host: lobby map picker includes the host's mod map")
		var map_label2 := mp2.find_child("LobbyMapLabel", true, false) as Label
		check(map_label2 != null and map_label2.text.contains("MP FORT"), "host: lobby names the mod map (%s)" % (map_label2.text if map_label2 != null else ""))
		await wait(0.5)
		print("== host: mod map match ==")
		start2.pressed.emit()
		await frames(3)
		check(Net.is_start_busy() or Net.in_match, "host: starting the mod map begins the pck transfer")
		var mp2_id := mp2.get_instance_id()
		var main2: Node = await _wait_new_scene(mp2_id, "Main", 20.0)
		check(main2 != null and main2.name == "Main", "host: second match loads on the mod map")
		if main2 == null or main2.name != "Main":
				return
		check_eq(str(main2.get("map_id")), "mp_fort", "host: second match runs on the mod map")
		var sync2 := await wait_until(func() -> bool: return bool(main2.get("_mp_sync_enabled")), 12.0)
		check(sync2, "host: mod map match syncs with both peers")
		var hud2 := main2.get("hud") as GameHUD
		check(hud2 != null and (hud2.get("_map_label") as Label).text.contains("MP FORT"), "host: HUD names the mod map")
		if _shots_dir != "":
				await wait(0.3)
				await _shot("23_mp_host_mod_match.png")

		# Leave through Pause -> Main Menu; this drops the client too.
		await tap_key(KEY_ENTER)
		await wait(0.15)
		var pause2 := main2.get("pause_menu") as PauseMenu
		check(pause2 != null and pause2.is_open(), "host: pause opens again before leaving the mod match")
		var main_id := main2.get_instance_id()
		var main_btn := pause2.get("_main_button") as Button if pause2 != null else null
		check(main_btn != null, "host: pause menu has a Main Menu button")
		if main_btn != null:
				main_btn.pressed.emit()
		var menu: Node = await _wait_new_scene(main_id, "MainMenu", 7.0)
		check(menu != null and menu.name == "MainMenu", "host: Main Menu button leaves the match for the main menu")
		check(not Net.in_lobby and not Net.in_match and not Net.is_online(), "host: leaving the match closes the network session")
		check(not get_tree().paused, "host: main menu is not paused")
		check(get_tree().root.get_node_or_null("LoadingScreen") == null, "host: no loading overlay left behind")
		# Give the client time to see the disconnect, return to its menu and exit.
		await wait(4.5)

	# -- Client ----------------------------------------------------------------

	func _run_client() -> void:
		Net.start_failed.connect(func(reason: String) -> void: _start_failed_reason = reason)
		print("== client: join lobby ==")
		Net.connection_lost.connect(func(_reason: String) -> void: _lost_signal = true)
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "client: multiplayer menu opens")
		if mp == null:
			return
		var mp_id := mp.get_instance_id()
		await wait(0.35)
		var user_edit := mp.find_child("UsernameEdit", true, false) as LineEdit
		var session_edit := mp.find_child("JoinSessionEdit", true, false) as LineEdit
		var join_btn := mp.find_child("JoinButton", true, false) as Button
		check(user_edit != null and session_edit != null and join_btn != null, "client: join controls exist")
		if user_edit == null or session_edit == null or join_btn == null:
			return
		check(join_btn.disabled, "client: Join Session starts disabled while the ID field is empty")
		var host_sid := await _read_session_id(30.0)
		check_eq(host_sid.length(), 5, "client: read the host's session ID from the session file")
		if host_sid.length() != 5:
			return
		user_edit.text = "ClientKid"
		mp.call("_on_join_text_changed", host_sid.to_lower())
		await frames(2)
		check_eq(session_edit.text, host_sid, "client: typed session ID is upper-cased")
		check(not join_btn.disabled, "client: Join Session unlocks with a session ID")
		join_btn.pressed.emit()
		var joined := await wait_until(func() -> bool: return Net.in_lobby, 25.0)
		check(joined, "client: joins the host session over WebRTC/Tube (session %s)" % host_sid)
		if not joined:
			return
		check_eq(Net.session_id, host_sid, "client: Net keeps the host's session ID")
		check(not Net.is_host, "client: joiner is not the host")
		check(Net.my_id() > 1, "client: joiner gets a non-host peer id (%d)" % Net.my_id())
		await wait(0.35)
		var setup_view := mp.find_child("SetupView", true, false) as Control
		var lobby_view := mp.find_child("LobbyView", true, false) as Control
		check(setup_view != null and not setup_view.visible and lobby_view != null and lobby_view.visible, "client: lobby view replaces the setup view")
		var session_label := mp.find_child("SessionIdLabel", true, false) as Label
		check(session_label != null and session_label.text == host_sid, "client: lobby shows the session ID")
		var count_label := mp.find_child("CountLabel", true, false) as Label
		check(count_label != null and count_label.text.begins_with("2 / "), "client: lobby shows 2 players")
		var players_box := mp.find_child("PlayersBox", true, false) as VBoxContainer
		check(players_box != null and players_box.get_child_count() == 2, "client: roster lists both players")
		check(players_box != null and players_box.find_child("PlayerRow1", false, false) != null, "client: host row is PlayerRow1")
		var start_btn := mp.find_child("StartMatchButton", true, false) as Button
		check(start_btn != null and not start_btn.visible, "client: Start Match is hidden for the joiner")
		var next_btn := mp.find_child("NextMapButton", true, false) as Button
		check(next_btn != null and next_btn.get_parent() != null and not (next_btn.get_parent() as Control).visible, "client: map controls are host only")
		var wait_label := mp.get("_wait_label") as Label
		check(wait_label != null and wait_label.visible, "client: waiting-for-host note is visible")
		var map_label := mp.find_child("LobbyMapLabel", true, false) as Label
		check(map_label != null and map_label.text.begins_with("MAP:"), "client: lobby shows the host's current map (%s)" % (map_label.text if map_label != null else "missing"))

		# The host's mode and map choices arrive over WebRTC.
		var mode_synced := await wait_until(func() -> bool: return Net.mode_id == "tdm", 8.0)
		check(mode_synced, "client: host mode choice reaches the lobby (mode=%s)" % Net.mode_id)
		var client_mode_label := mp.find_child("LobbyModeLabel", true, false) as Label
		check(client_mode_label != null and client_mode_label.text.contains("TEAM DEATHMATCH"), "client: lobby mode label follows the host")
		var client_mode_btn := mp.find_child("PrevModeButton", true, false) as Button
		check(client_mode_btn != null and client_mode_btn.get_parent() != null and not (client_mode_btn.get_parent() as Control).visible, "client: mode controls are host only")
		var map_followed := await wait_until(func() -> bool: return Net.map_id == "park", 8.0)
		check(map_followed, "client: host map choice reaches the lobby (map=%s)" % Net.map_id)
		check_eq(Net.mode_id, "ffa", "client: lobby mode is back to FFA before the start")
		check(map_label != null and is_instance_valid(map_label) and map_label.text.contains("FROZEN PARK"), "client: lobby map label shows Frozen Park")
		var started := await wait_until(func() -> bool: return Net.in_match, 8.0)
		check(started, "client: host start message begins the match")
		if not started:
			return

		print("== client: match ==")
		var main: Node = await _wait_new_scene(mp_id, "Main", 14.0)
		check(main != null and main.name == "Main", "client: match scene loads")
		if main == null or main.name != "Main":
			return
		var sync_ok := await wait_until(func() -> bool: return bool(main.get("_mp_sync_enabled")), 9.0)
		check(sync_ok, "client: multiplayer sync enabled once both peers loaded")
		await _check_match_common(main, "client", "HostKid")
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		if player == null or hud == null or pause == null:
			return
		if _shots_dir != "":
			await wait(0.4)
			await _shot("15_mp_match.png")

		# Clear covers so the throw has a free lane.
		for node: Node in get_tree().get_nodes_in_group("cover"):
			node.queue_free()
		await wait(0.3)
		check_eq(get_tree().get_nodes_in_group("cover").size(), 0, "client: covers cleared for the hit test")
		var mp_players: Dictionary = main.get("mp_players")
		if not mp_players.has(1):
			check(false, "client: host record exists in mp_players")
			return
		var rec_host: Dictionary = mp_players[1]
		var remotes := get_tree().get_nodes_in_group("remote_players")
		if remotes.size() != 1:
			check(false, "client: remote host kid exists")
			return
		var remote := remotes[0] as RemotePlayer
		var host_in_place := await wait_until(func() -> bool: return absf(remote.target_pos.x - 15.0) < 0.25 and absf(remote.target_pos.z - 8.7) < 0.25, 8.0)
		check(host_in_place, "client: host kid position syncs to the client (x=%.2f z=%.2f)" % [remote.target_pos.x, remote.target_pos.z])
		if not host_in_place:
			return

		# Walk right toward the host, then throw a normal snowball along +X.
		send_key(KEY_D, true)
		await wait(0.2)
		send_key(KEY_D, false)
		await wait(0.1)
		check(player.global_position.x > 8.6, "client: kid moves right with the D-pad (x=%.2f)" % player.global_position.x)
		check(player.facing.x > 0.9, "client: kid faces the throw direction (+X)")
		send_key(KEY_Z, true)
		await wait(0.06)
		send_key(KEY_Z, false)
		await wait(0.06)
		check_eq(player.last_throw_mode, "normal", "client: tap B throws a normal snowball")
		check(not player.aiming, "client: a quick tap of B throws without starting the aim hold")
		var my_ball: Snowball = null
		var balls_now: Array = main.get("snowballs")
		for b_variant: Variant in balls_now:
			var b := b_variant as Snowball
			if b != null and is_instance_valid(b) and b.is_multiplayer and b.owner_peer == Net.my_id():
				my_ball = b
		check(my_ball != null, "client: thrown snowball is spawned for multiplayer")
		if my_ball != null:
			check_eq(int(my_ball.mode), int(Snowball.Mode.NORMAL), "client: snowball is in normal mode")
			check(my_ball.find_child("Outline", true, false) != null, "client: multiplayer snowball keeps its outline")

		# The host confirms the hit: attacker gets the KO credit.
		var ko_seen := await wait_until(func() -> bool: return int(main.get("kos")) == 1 and int(main.get("score")) >= 100, 8.0)
		check(ko_seen, "client: KO is confirmed and the attacker gets +100 (kos=%d score=%d)" % [int(main.get("kos")), int(main.get("score"))])
		if not ko_seen:
			return
		check_eq(int(rec_host.get("downs", 0)), 1, "client: host record counts one down")
		var down_synced := await wait_until(func() -> bool: return remote.downed, 2.0)
		check(down_synced, "client: host kid shows the downed state on the client")
		var remote_pawn := remote.get_node_or_null("Pawn") as PlayerPawn
		check(remote_pawn != null and remote_pawn.is_ragdolled(), "client: the downed host kid ragdolls on the client")
		if _shots_dir != "":
			await wait(0.15)
			await _shot("16_mp_host_downed.png")
		await wait(0.3)
		check(remote.downed and remote_pawn != null and remote_pawn.is_ragdolled(), "client: the remote ragdoll stays until the host respawns")

		# Host skips its 1v1 death replay: the client sees the quick respawn.
		var host_back := await wait_until(func() -> bool: return not remote.downed, 8.0)
		check(host_back, "client: host kid respawns (downed clears)")
		if host_back:
			check(not UiModal.any(), "client: no death replay modal on the client")
			var ragdoll_ended := await wait_until(func() -> bool: return remote_pawn != null and not remote_pawn.is_ragdolled(), 1.0)
			check(ragdoll_ended, "client: the remote ragdoll ends when the host respawns")
			var hearts_synced := await wait_until(func() -> bool: return int(rec_host.get("hearts", 0)) == Player.MAX_HEARTS, 3.0)
			check(hearts_synced, "client: respawned host record shows full hearts (%d)" % int(rec_host.get("hearts", 0)))
			check(remote.hearts == Player.MAX_HEARTS, "client: respawned host kid shows full hearts")

		# Select toggles the scoreboard.
		print("== client: scoreboard + pause ==")
		check(not hud.is_scoreboard_visible(), "client: scoreboard starts hidden")
		await tap_key(KEY_SHIFT)
		check(bool(main.get("scoreboard_visible")) and hud.is_scoreboard_visible(), "client: Select opens the scoreboard")
		await wait(0.45)
		var rows: Array = main.call("_build_scoreboard_rows")
		check_eq(rows.size(), 2, "client: scoreboard lists both players")
		if rows.size() == 2:
			var first: Dictionary = rows[0]
			check_eq(str(first.get("name", "")), "ClientKid", "client: scoreboard puts the client first after the KO")
			check(bool(first.get("is_me", false)), "client: scoreboard marks the local player")
			check_eq(int(first.get("kos", 0)), 1, "client: scoreboard row shows 1 KO")
			check(int(first.get("score", 0)) >= 100, "client: scoreboard row shows 100+ score")
		var grid := hud.get("_scoreboard_grid") as GridContainer
		check(grid != null and grid.get_child_count() >= 18, "client: scoreboard grid shows headers and both rows")
		if _shots_dir != "":
			await _shot("17_mp_scoreboard.png")
		await tap_key(KEY_SHIFT)
		check(not bool(main.get("scoreboard_visible")) and not hud.is_scoreboard_visible(), "client: Select closes the scoreboard")

		# Start opens the pause menu without freezing the match.
		await tap_key(KEY_ENTER)
		await wait(0.15)
		check(pause.is_open(), "client: Start opens the pause menu")
		check(not get_tree().paused, "client: multiplayer pause keeps the match running")
		check(not player.active, "client: pause stops the local kid")
		if _shots_dir != "":
			await _shot("18_mp_pause.png")
		await tap_key(KEY_ESCAPE)
		await wait(0.1)
		check(not pause.is_open() and not get_tree().paused and player.active, "client: Escape closes the menu and re-activates the kid")

		# Versus rounds: the client wins round 1 (waiting panel), then loses round 2
		# and picks a modifier card before round 3 decides the match.
		print("== client: versus rounds + modifier cards ==")
		var client_session := Net.session_id
		var c_ov := main.get("upgrade_overlay") as UpgradeOverlay
		var c_round1 := await wait_until(func() -> bool: return bool(main.get("_round_waiting_cards")) or (c_ov != null and c_ov.is_open()), 12.0)
		check(c_round1, "client: the host's round 1 result reaches the client")
		if c_round1 and c_ov != null and not c_ov.is_picking() and int((main.get("_round_wins") as Dictionary).get(Net.my_id(), 0)) == 1:
			check(not c_ov.is_picking(), "client: the round 1 winner (client) sees the waiting panel, not cards")
		var c_pick_open := await wait_until(func() -> bool: return c_ov != null and c_ov.is_picking(), 12.0)
		check(c_pick_open, "client: the round 2 loser (client) gets the modifier card picker")
		check_eq(int(main.get("_round_number")), 2, "client: the picker opens for round 2")
		check((main.get("_round_wins") as Dictionary).get(Net.my_id(), 0) == 1, "client: client is credited with round 1")
		check(not get_tree().paused and not player.active, "client: the losing client is frozen while picking")
		var c_offers: Array[String] = c_ov.offers() if c_ov != null else []
		check_eq(c_offers.size(), 3, "client: the losing client is offered 3 modifier cards")
		var c_pick := c_offers[0] if c_offers.size() > 0 else ""
		check(c_ov != null and c_ov.choose_index(0), "client: the client picks a modifier card")
		await wait(0.3)
		check(player.cards.has(c_pick), "client: the picked modifier card is applied to the client (%s)" % c_pick)
		var c_round3 := await wait_until(func() -> bool: return int(main.get("_round_number")) == 3 and bool(main.get("_round_active")) and player.active, 12.0)
		check(c_round3, "client: round 3 starts after the client picked its modifier card")

		# Host wins round 3 -> both save replays, watch the victory cinematic, watch PotG, return to lobby together.
		print("== client: victory + potg + return to lobby ==")
		var ended := await wait_until(func() -> bool: return bool(main.get("match_over")), 12.0)
		check(ended, "client: host match-over event ends the match on the client")
		if not ended:
				return
		check(bool(main.get("_replay_saved")) and main.get("_replay_data") != null, "client: client also records and saves its own replay")
		var client_files: Array[Dictionary] = ReplayStore.list_replays()
		check(not client_files.is_empty(), "client: replay file saved locally (%d)" % client_files.size())
		var client_data := ReplayStore.load_replay(str(main.get("_replay_saved_path")))
		check(client_data != null and client_data.players.size() == 2, "client: saved replay resource holds both players")
		if client_data != null:
				check(client_data.events.size() >= 2, "client: replay recorded the throw and hit events (%d events)" % client_data.events.size())
				check(not client_data.highlights.is_empty(), "client: replay has auto-generated highlights")
		var client_match_main_id := main.get_instance_id()
		var client_vc := main.get("_victory_cinematic") as VictoryCinematic
		check(client_vc != null and client_vc.winner_name().to_upper() == "HOSTKID" and client_vc.title_text() == "VICTORY" and client_vc.clip_name().begins_with("Victory_"), "client: victory cinematic shows HostKid with a victory animation (%s / %s)" % [client_vc.winner_name() if client_vc != null else "?", client_vc.clip_name() if client_vc != null else "?"])
		check(main.get("_potg_overlay") == null, "client: Play of the Game overlay stays closed while the victory cinematic runs")
		if client_vc != null:
			if _shots_dir != "":
				await wait(0.4)
				await _shot("21a_mp_client_victory.png")
			client_vc.skip_now()
		await frames(2)
		var client_potg_wait := await wait_until(func() -> bool: return main.get("_potg_overlay") != null, 9.0)
		check(client_potg_wait, "client: Play of the Game overlay opens from the host's recap after the victory cinematic")
		var client_potg := main.get("_potg_overlay") as PotgOverlay
		if client_potg != null:
				var client_clip := client_potg.clip_end() - client_potg.clip_start()
				check(client_potg.title_text() != "", "client: PotG overlay shows a title (%s)" % client_potg.title_text())
				check(client_clip > 0.01 and client_clip <= 30.0 + 0.001, "client: PotG clip stays inside the 30 s limit (%.2f s)" % client_clip)
				if _shots_dir != "":
						await wait(0.2)
						await _shot("21_mp_client_potg.png")
		var client_again := hud.get("_play_again_button") as Button
		var client_menu := hud.get("_menu_button") as Button
		check(client_again != null and client_again.visible and client_again.text == "PLAY AGAIN" and client_menu != null and client_menu.visible and client_menu.text == "MAIN MENU", "client: result overlay offers PLAY AGAIN and MAIN MENU buttons")
		if client_potg != null and is_instance_valid(client_potg):
			client_potg.skip_now()
		await frames(3)
		check(client_again != null and client_again.has_focus(), "client: PLAY AGAIN has focus after the Play of the Game closes")
		# Let the host open and finish its own Play of the Game and result-screen
		# checks first, then press the client's PLAY AGAIN button: it asks the
		# host to return everyone to the lobby now.
		await wait(3.0)
		if client_again != null:
			client_again.pressed.emit()
		var mp2: Node = await _wait_new_scene(client_match_main_id, "MultiplayerMenu", 14.0)
		check(mp2 != null and mp2.name == "MultiplayerMenu", "client: returns to the lobby with the host, not the main menu")
		if mp2 == null or mp2.name != "MultiplayerMenu":
				return
		await wait(0.4)
		check(Net.in_lobby and not Net.in_match and not Net.is_host, "client: stays connected in the lobby after the match")
		check_eq(Net.session_id, client_session, "client: same session id after returning")
		check_eq(Net.players.size(), 2, "client: roster still has both players")
		var lobby2 := mp2.find_child("LobbyView", true, false) as Control
		check(lobby2 != null and lobby2.visible, "client: lobby view is shown after returning")
		var hint2 := mp2.get("_lobby_hint") as Label
		check(hint2 != null and hint2.text.contains("Back in the lobby"), "client: lobby shows the back-in-lobby notice (%s)" % (hint2.text if hint2 != null else ""))
		if _shots_dir != "":
				await wait(0.2)
				await _shot("22_mp_lobby_return.png")
		# Same-id mod mismatch: the client has an old mp_fort_bad folder while
		# the host has a different version. The start must be refused with a
		# clear message and the client must stay in the lobby.
		var bad_meta := await wait_until(func() -> bool: return Net.map_id == "mp_fort_bad", 10.0)
		check(bad_meta, "client: host's mismatch test map choice arrives in the lobby (map=%s)" % Net.map_id)
		check(GameMaps.has_map("mp_fort_bad") and GameMaps.is_mod("mp_fort_bad"), "client: local different version of the mod is installed")
		var mismatch_seen := await wait_until(func() -> bool: return _start_failed_reason.contains("different version"), 10.0)
		check(mismatch_seen, "client: a different same-id mod is refused with a clear message (%s)" % _start_failed_reason)
		check(not Net.in_match and Net.in_lobby, "client: the refused start keeps the client in the lobby")
		var mod_meta := await wait_until(func() -> bool: return Net.map_id == "mp_fort", 10.0)
		check(mod_meta, "client: host's mod map choice arrives in the lobby (map=%s)" % Net.map_id)
		check_eq(Net.map_title(), "MP Fort", "client: lobby shows the mod map name from the host")
		check(not GameMaps.has_map("mp_fort"), "client: mod map is not installed before the match starts")
		var map_hint := mp2.get("_map_hint_label") as Label
		check(map_hint != null and map_hint.visible and map_hint.text.contains("downloads"), "client: lobby says the mod map downloads when the match starts (%s)" % (map_hint.text if map_hint != null else ""))
		var mod_start := await wait_until(func() -> bool: return Net.in_match, 18.0)
		check(mod_start, "client: host starts the mod map match after the transfer")
		if not mod_start:
				return
		check(GameMaps.has_map("mp_fort") and GameMaps.is_mod("mp_fort"), "client: mod map is installed from the host's pck")
		var pck_file := GameMaps.user_mods_dir().path_join("mp_fort.pck")
		check(FileAccess.file_exists(pck_file), "client: received mod is saved as mp_fort.pck in the user mods folder")
		print("== client: mod map match ==")
		var main2: Node = await _wait_new_scene(mp2.get_instance_id(), "Main", 16.0)
		check(main2 != null and main2.name == "Main", "client: second match scene loads")
		if main2 == null or main2.name != "Main":
				return
		check_eq(str(main2.get("map_id")), "mp_fort", "client: second match runs the host's mod map")
		var sync2 := await wait_until(func() -> bool: return bool(main2.get("_mp_sync_enabled")), 12.0)
		check(sync2, "client: mod map match sync is live")
		var hud2 := main2.get("hud") as GameHUD
		check(hud2 != null and (hud2.get("_map_label") as Label).text.contains("MP FORT"), "client: HUD names the mod map")
		if _shots_dir != "":
				await wait(0.3)
				await _shot("23_mp_client_mod_match.png")

		# The host leaves through Pause -> Main Menu: the client is dropped back to its menu.
		print("== client: host left ==")
		var main_id := main2.get_instance_id()
		var menu: Node = await _wait_new_scene(main_id, "MainMenu", 16.0)
		check(_lost_signal, "client: connection_lost fired when the host left")
		check(menu != null and menu.name == "MainMenu", "client: dropped client lands on the main menu")
		check(not get_tree().paused, "client: main menu is not paused")
		check(not Net.in_lobby and not Net.in_match and not Net.is_online(), "client: network session is closed after the host leaves")
		var loading_gone := await wait_until(func() -> bool: return get_tree().root.get_node_or_null("LoadingScreen") == null, 3.0)
		check(loading_gone, "client: no loading overlay is left behind")
		if menu != null and menu.name == "MainMenu":
				check(menu.get_node_or_null("BattleBackdrop") != null, "client: main menu shows the 3D battle backdrop again")
				var intro_done := await wait_until(func() -> bool: return not (menu.get("menu_buttons_box_container") as Control).get("lock"), 5.0)
				check(intro_done, "client: main menu finishes its intro after the drop")
		if _shots_dir != "":
				await wait(0.4)
				await _shot("19_mp_after_host_left.png")
		# Nothing to restore here: the host restores the saved settings once this process has exited.

	# -- Late joiner ------------------------------------------------------------

	func _run_late() -> void:
		print("== late: join during a match ==")
		var rejected := [false]
		var reason := [""]
		Net.join_failed.connect(func(text: String) -> void:
			rejected[0] = true
			reason[0] = text
		)
		var sid := await _read_session_id(15.0)
		check_eq(sid.length(), 5, "late: read the running session ID")
		if sid.length() != 5:
			return
		var err := Net.join_game(sid, "LateKid")
		check_eq(err, "", "late: join attempt starts")
		if err != "":
			return
		var done := await wait_until(func() -> bool: return bool(rejected[0]) or Net.in_lobby, 15.0)
		check(done and bool(rejected[0]), "late: host rejects the join while a match is running (reason='%s')" % str(reason[0]))
		check(not Net.in_lobby and not Net.in_match, "late: rejected joiner has no lobby or match state")
		check(str(reason[0]).contains("match"), "late: rejection message mentions the running match")
		Net.leave_game()
