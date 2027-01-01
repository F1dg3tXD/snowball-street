extends Node
## Eight-instance WebRTC (Tube) multiplayer test for Snowball Street.
## One host process + seven client processes join the same lobby, then the host
## drives every multiplayer mode and state:
##   lobby 8 / 8, lobby mode cycle (FFA, TDM, KOTH, CTF, CO-OP) with team tags,
##   FFA / TDM / KOTH / CTF best-of-3 matches with modifier-card picks, pause
##   and scoreboard, match end, victory cinematic, Play of the Game, result
##   screen and return to the same lobby, co-op Santa Hunt seed / wave / host
##   down + respawn / wave clear + picks / freed CoopEnemyView regression /
##   Mall Santa boss + Mall Cops / win, late-join rejection (lobby full and
##   match running), a client leaving during the final match and the host
##   leaving to the main menu.
##
## Coordination uses ack files in --ack-dir (each client writes
## "<phase>__<index>.ack", the host waits for all clients) and flag files in
## --flags-dir (host -> launcher for the late-join probes, host -> client 7 to
## leave the final match). Exit code 0 = all checks passed.
##
## Role lines:
##   host:          --role=host --session-file=<file> --ack-dir=<dir> --flags-dir=<dir>
##   client i:      --role=client --index=<1..7> --session-file=<file> --ack-dir=<dir> --flags-dir=<dir>
##   late probe:    --role=late --expect=full|match --session-file=<file>

const MP_MENU_SCENE := "res://scenes/menus/multiplayer_menu.tscn"
const VERSUS_MODES: Array[String] = ["ffa", "tdm", "koth", "ctf"]
const LOBBY_MODES: Array[String] = ["ffa", "tdm", "koth", "ctf", "coop"]
const MATCH_MODES: Array[String] = ["ffa", "tdm", "koth", "ctf", "coop"]

func _ready() -> void:
	var driver := Mp8Driver.new()
	driver.name = "Mp8Driver"
	get_tree().root.add_child.call_deferred(driver)


class Mp8Driver extends Node:
	var _checks := 0
	var _fails := 0
	var _role := ""
	var _index := 0
	var _expect := ""
	var _session_file := ""
	var _ack_dir := ""
	var _flags_dir := ""
	var _mods_dir := ""
	var _lost_signal := false
	var _expect_drop := false
	var _aborted := false

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--role="):
				_role = arg.substr(7)
			elif arg.begins_with("--index="):
				_index = int(arg.substr(8))
			elif arg.begins_with("--expect="):
				_expect = arg.substr(9)
			elif arg.begins_with("--session-file="):
				_session_file = arg.substr(15)
			elif arg.begins_with("--ack-dir="):
				_ack_dir = arg.substr(10)
			elif arg.begins_with("--flags-dir="):
				_flags_dir = arg.substr(12)
			elif arg.begins_with("--mods-dir="):
				_mods_dir = arg.substr(11)
		# Keep every process off the real replays and mods folders.
		var tag := _role if _role != "client" else ("client%d" % _index)
		var replay_dir := OS.get_temp_dir().path_join("sb_mp8_replays_%s_%d" % [tag, OS.get_process_id()])
		ReplayStore.dir_override = replay_dir
		ReplayStore.highlights_dir_override = replay_dir.path_join("highlights")
		DirAccess.make_dir_recursive_absolute(replay_dir)
		if _mods_dir == "":
			_mods_dir = OS.get_temp_dir().path_join("sb_mp8_mods_%s_%d" % [tag, OS.get_process_id()])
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
			if _aborted:
				return bool(cond.call())
			await get_tree().process_frame
		return bool(cond.call())

	func _tag() -> String:
		return "host" if _role == "host" else ("client%d" % _index)

	func _ack(phase: String) -> void:
		if _ack_dir == "" or _role != "client":
			return
		_write_text(_ack_dir.path_join("%s__%d.ack" % [phase, _index]), "1")

	func _wait_acks(phase: String, count: int, timeout: float) -> bool:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			var have := 0
			for i in range(1, count + 1):
				if FileAccess.file_exists(_ack_dir.path_join("%s__%d.ack" % [phase, i])):
					have += 1
			if have >= count:
				return true
			if _aborted:
				return false
			await get_tree().process_frame
		var missing: Array[int] = []
		for i in range(1, count + 1):
			if not FileAccess.file_exists(_ack_dir.path_join("%s__%d.ack" % [phase, i])):
				missing.append(i)
		check(false, "%s: all clients acked '%s' (missing %s)" % [_tag(), phase, str(missing)])
		return false

	func _write_text(path: String, text: String) -> void:
		if path == "":
			return
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()

	func _read_text(path: String) -> String:
		if path == "" or not FileAccess.file_exists(path):
			return ""
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			return ""
		var text := f.get_as_text()
		f.close()
		return text

	func _wait_file(path: String, timeout: float) -> bool:
		return await wait_until(func() -> bool: return FileAccess.file_exists(path), timeout)

	func _publish_session(session_id: String) -> void:
		_write_text(_session_file, session_id)

	func _read_session_file(timeout: float) -> String:
		if _session_file == "":
			return ""
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if FileAccess.file_exists(_session_file):
				var text := _read_text(_session_file).strip_edges()
				if text.length() == 5:
					return text
			await frames(2)
		return ""

	func _set_scene(path: String) -> Node:
		var packed := load(path) as PackedScene
		if packed == null:
			check(false, "scene loads: " + path)
			return null
		var inst := packed.instantiate()
		var old := get_tree().current_scene
		if old != null and old != self and old != get_tree().root:
			old.name = "OldScene"
		get_tree().root.add_child(inst)
		get_tree().current_scene = inst
		if old != null and old != self and old != get_tree().root:
			old.queue_free()
		await frames(2)
		return inst

	func _wait_scene_change(old_id: int, scene_name: String, timeout: float) -> Node:
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < int(timeout * 1000.0):
			if _aborted:
				return null
			var cs := get_tree().current_scene
			if cs != null and cs.get_instance_id() != old_id and cs.name == scene_name:
				return cs
			await get_tree().process_frame
		var cs2 := get_tree().current_scene
		if cs2 != null and cs2.get_instance_id() != old_id and cs2.name == scene_name:
			return cs2
		return null

	# -- Entry -----------------------------------------------------------------

	func _run() -> void:
		await wait(0.25)
		match _role:
			"host":
				await _run_host()
			"client":
				await _run_client()
			"late":
				await _run_late()
			_:
				check(false, "unknown or missing --role= (got '%s')" % _role)
		await _finish()

	func _finish() -> void:
		if _role == "host":
			Net.leave_game()
			await wait(0.2)
		print("MP8TEST role=%s index=%d checks=%d fails=%d" % [_tag(), _index, _checks, _fails])
		get_tree().quit(0 if _fails == 0 else 1)

	# -- Lobby checks ----------------------------------------------------------

	func _check_lobby(menu: Node, tag: String, expected: int) -> bool:
		var ok := menu != null and menu.name == "MultiplayerMenu"
		check(ok, "%s: lobby menu is shown" % tag)
		if not ok:
			return false
		var lobby_view := menu.find_child("LobbyView", true, false) as Control
		check(lobby_view != null and lobby_view.visible, "%s: lobby view is visible" % tag)
		var count_label := menu.find_child("CountLabel", true, false) as Label
		check(count_label != null and count_label.text.begins_with("%d / " % expected), "%s: lobby shows %d players (%s)" % [tag, expected, count_label.text if count_label != null else "missing"])
		var players_box := menu.find_child("PlayersBox", true, false) as VBoxContainer
		var live_rows: Array[Node] = []
		if players_box != null:
			for ch: Node in players_box.get_children():
				if not ch.is_queued_for_deletion():
					live_rows.append(ch)
		check(players_box != null and live_rows.size() == expected, "%s: roster lists %d players (%d rows)" % [tag, expected, live_rows.size()])
		var rows_ok := players_box != null
		var named_rows := 0
		for row: Node in live_rows:
			if row.find_child("ColorDot", false, false) == null:
				rows_ok = false
			if str(row.name).begins_with("PlayerRow"):
				named_rows += 1
			var has_name := false
			for lbl_v: Node in row.find_children("*", "Label", true, false):
				var lbl := lbl_v as Label
				if lbl != null and lbl.text.strip_edges() != "" and not lbl.text.begins_with("TEAM ") and lbl.text != "YOU":
					has_name = true
			if not has_name:
				rows_ok = false
		check(rows_ok, "%s: every roster row has a colour dot and a player name label" % tag)
		if named_rows < expected:
			# The menu's _refresh_lobby() queue_frees the old rows and adds the
			# new PlayerRow<id> rows in the same frame, so Godot renames some
			# fresh rows to @HBoxContainer@<n> until a later roster refresh.
			print("NOTE  %s: %d/%d live roster rows have a PlayerRow name (%s)" % [tag, named_rows, expected, str(live_rows.map(func(r: Node) -> String: return str(r.name)))])
		return true

	func _count_team_tags(menu: Node) -> Dictionary:
		var red := 0
		var blue := 0
		var players_box := menu.find_child("PlayersBox", true, false) as VBoxContainer
		if players_box != null:
			for row: Node in players_box.get_children():
				if row.is_queued_for_deletion():
					continue
				for node: Node in row.find_children("*", "Label", true, false):
					var lbl := node as Label
					if lbl == null:
						continue
					if lbl.text == "TEAM RED":
						red += 1
					elif lbl.text == "TEAM BLUE":
						blue += 1
		return {"red": red, "blue": blue}

	func _check_team_tags(menu: Node, tag: String, expected: int) -> void:
		var counts := _count_team_tags(menu)
		var red := int(counts["red"])
		var blue := int(counts["blue"])
		check(red == expected / 2 and blue == expected / 2, "%s: roster shows TEAM RED x%d and TEAM BLUE x%d (red %d, blue %d)" % [tag, expected / 2, expected / 2, red, blue])

	func _set_lobby_mode(menu: Node, target: String) -> bool:
		if Net.mode_id == target:
			await frames(2)
			return true
		var next_btn := menu.find_child("NextModeButton", true, false) as Button
		if next_btn == null:
			return false
		for i in 10:
			if Net.mode_id == target:
				break
			next_btn.pressed.emit()
			await frames(2)
			await wait(0.12)
		await frames(3)
		return Net.mode_id == target

	func _check_mode_label(menu: Node, mode: String, tag: String) -> void:
		var mode_label := menu.find_child("LobbyModeLabel", true, false) as Label
		var want := GameModes.display_name(mode).to_upper()
		check(mode_label != null and mode_label.text.contains(want), "%s: lobby mode label shows %s (%s)" % [tag, want, mode_label.text if mode_label != null else "missing"])

	# -- Match common checks ---------------------------------------------------

	func _check_common(main: Node, tag: String, expected: int, mode: String) -> bool:
		check_eq(int(main.get("mode")), Game.Mode.MULTIPLAYER, tag + ": Main is in multiplayer mode")
		check(bool(main.get("is_multiplayer")), tag + ": is_multiplayer flag is set")
		check_eq(int(main.get("state")), 0, tag + ": match starts in PLAYING")
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var pause := main.get("pause_menu") as PauseMenu
		check(player != null and hud != null and pause != null, tag + ": Main wires player, HUD and pause menu")
		if player == null or hud == null or pause == null:
			return false
		check_eq(str(main.get("game_mode")), mode, tag + ": match runs mode " + mode)
		check_eq(str(main.get("map_id")), "park", tag + ": match runs on Frozen Park")
		check(player.get_node_or_null("Pawn") is PlayerPawn, tag + ": local kid uses the shared PlayerPawn scene")
		var mp_players: Dictionary = main.get("mp_players") as Dictionary
		var remotes := get_tree().get_nodes_in_group("remote_players")
		check_eq(mp_players.size(), expected, tag + ": %d players are in the match" % expected)
		if remotes.size() != expected - 1:
			var dbg: Array[String] = []
			for n: Node in remotes:
				var rp0 := n as RemotePlayer
				var par := n.get_parent()
				var root_name := str(par.get_parent().name) if par != null and par.get_parent() != null else "?"
				dbg.append("%s/%s@%s" % [str(rp0.peer_id if rp0 != null else -1), str(n.name), root_name])
			print("REMOTE DEBUG ", dbg)
		check_eq(remotes.size(), expected - 1, tag + ": %d remote kids are spawned" % (expected - 1))
		var sorted_ids: Array = main.call("_sorted_peer_ids") as Array
		check_eq(sorted_ids.size(), expected, tag + ": sorted peer list has %d players" % expected)
		var my_id := Net.my_id()
		var my_index := sorted_ids.find(my_id)
		check(my_index >= 0, tag + ": local peer id is in the sorted peer list")
		check_eq(player.color_index, posmod(my_index, GameModes.PLAYER_PALETTES.size()), tag + ": local colour index follows the sorted peer order")
		# Every remote kid is real, has a name and a matching colour index.
		var remotes_ok := true
		for node: Node in remotes:
			var remote := node as RemotePlayer
			if remote == null or remote.display_name == "" or not mp_players.has(remote.peer_id):
				remotes_ok = false
				continue
			var ridx := sorted_ids.find(remote.peer_id)
			if ridx < 0 or remote.color_index != posmod(ridx, GameModes.PLAYER_PALETTES.size()):
				remotes_ok = false
		check(remotes_ok, tag + ": every remote kid has a name and the right palette")
		var colors_ok := true
		var seen_colors: Dictionary = {}
		for id_v: Variant in sorted_ids:
			var rec0: Dictionary = mp_players[int(id_v)] as Dictionary
			var ci := int(rec0.get("color", -1))
			if ci < 0 or seen_colors.has(ci):
				colors_ok = false
			seen_colors[ci] = true
		check(colors_ok and seen_colors.size() == expected, tag + ": all %d players have unique palette colours" % expected)
		if mode == "coop":
			check(main.get("world") == null, tag + ": co-op uses the generated neighborhood, not the streamed street")
			check(main.get("neighborhood") != null, tag + ": co-op neighborhood exists")
			check(not player.lane_bounds, tag + ": co-op kid moves freely")
			check(player.surface_provider.is_valid(), tag + ": co-op kid has the neighborhood surface provider")
			check_eq(int(main.get("my_team")), GameModes.TEAM_NONE, tag + ": co-op has no teams")
			var map_text := (hud.get("_map_label") as Label).text
			check(map_text.contains("SNOWBALL STREET") and map_text.contains("SANTA HUNT") and map_text.contains("%d PLAYERS" % expected), tag + ": HUD shows Snowball Street, Santa Hunt and %d players (%s)" % [expected, map_text])
			return true
		check(main.get("world") == null and main.get("arena") != null, tag + ": arena scene is loaded")
		check((main.get("_ffa_spawns") as Array).size() == 8, tag + ": arena delivers 8 free-for-all spawns")
		check(main.get("_hill") != null, tag + ": arena delivers its hill zone")
		var flags: Dictionary = main.get("_flags") as Dictionary
		check(flags.get(GameModes.TEAM_RED) != null and flags.get(GameModes.TEAM_BLUE) != null, tag + ": arena delivers both flag bases")
		var map_text2 := (hud.get("_map_label") as Label).text
		check(map_text2.contains("FROZEN PARK") and map_text2.contains(GameModes.short_name(mode)) and map_text2.contains("%d PLAYERS" % expected), tag + ": HUD shows Frozen Park, %s and %d players (%s)" % [GameModes.short_name(mode), expected, map_text2])
		check_eq((hud.get("_wave_label") as Label).text, GameModes.short_name(mode), tag + ": HUD mode label shows " + GameModes.short_name(mode))
		check((hud.get("_ko_label") as Label).text.contains("ROUND 1"), tag + ": HUD starts on round 1 (%s)" % (hud.get("_ko_label") as Label).text)
		if mode == "tdm" or mode == "ctf":
			var red := 0
			var blue := 0
			var teams_ok := true
			for pos in sorted_ids.size():
				var id := int(sorted_ids[pos])
				var rec: Dictionary = mp_players[id] as Dictionary
				var team := int(rec.get("team", -99))
				if team != GameModes.team_for_index(pos):
					teams_ok = false
				if team == GameModes.TEAM_RED:
					red += 1
				elif team == GameModes.TEAM_BLUE:
					blue += 1
			check(teams_ok and red == expected / 2 and blue == expected / 2, tag + ": teams follow sorted peer order (%d red, %d blue)" % [red, blue])
			check_eq(int(main.get("my_team")), GameModes.team_for_index(posmod(my_index, 2)), tag + ": local team matches the sorted peer order")
		else:
			check_eq(int(main.get("my_team")), GameModes.TEAM_NONE, tag + ": non-team mode has no team")
		return true

	# -- Host ------------------------------------------------------------------

	func _run_host() -> void:
		Net.start_failed.connect(func(reason: String) -> void: check(false, "host: start_failed: " + reason))
		print("== host: create lobby ==")
		Game.map_id = "park"
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", "host: multiplayer menu opens")
		if mp == null:
			return
		await wait(0.35)
		check(TubeClient.is_webrtc_available(), "host: WebRTC peer connections are available")
		var err := Net.host_game("HostKid")
		check_eq(err, "", "host: host_game starts a WebRTC session")
		var hosted := await wait_until(func() -> bool: return Net.in_lobby and Net.is_host, 25.0)
		check(hosted, "host: Create Session opens a lobby over WebRTC (Tube)")
		if not hosted:
			return
		check_eq(Net.session_id.length(), 5, "host: lobby has a 5-character session ID")
		check(Net.is_session_id_format_valid(Net.session_id), "host: session ID uses the session character set")
		_publish_session(Net.session_id)
		await wait(0.3)
		var joined := await wait_until(func() -> bool: return Net.players.size() == 8, 120.0)
		check(joined, "host: all 8 players join the lobby (roster %d)" % Net.players.size())
		if not joined:
			_aborted = true
			return
		await wait(0.5)
		_check_lobby(mp, "host", 8)
		check_eq(Net.mode_id, "ffa", "host: lobby starts on FFA")
		_check_mode_label(mp, "ffa", "host")
		if not await _wait_acks("lobby8", 7, 40.0):
			_aborted = true
			return
		# Tell the launcher all 8 players are in the lobby, then wait for the
		# 9th-player (lobby full) probe to finish before the first match starts.
		_write_text(_flags_dir.path_join("late_full.flag"), "1")
		if not await _wait_file(_ack_dir.path_join("late_full_done"), 45.0):
			check(false, "host: launcher finished the lobby-full late-join probe")
			_aborted = true
			return

		print("== host: lobby mode cycle with 8 players ==")
		for mode: String in LOBBY_MODES:
			if mode != "ffa":
				var set_ok := await _set_lobby_mode(mp, mode)
				check(set_ok, "host: lobby mode switches to " + mode)
			await frames(3)
			_check_mode_label(mp, mode, "host")
			var count_label := mp.find_child("CountLabel", true, false) as Label
			check(count_label != null and count_label.text.begins_with("8 / "), "host: lobby still shows 8 players in mode " + mode)
			if mode == "tdm" or mode == "ctf":
				_check_team_tags(mp, "host " + mode, 8)
			var start_btn := mp.find_child("StartMatchButton", true, false) as Button
			check(start_btn != null and not start_btn.disabled, "host: Start Match is enabled with 8 players in mode " + mode)
			if not await _wait_acks("mode_" + mode, 7, 35.0):
				_aborted = true
				return

		print("== host: versus + co-op matches with 8 players ==")
		for mi in MATCH_MODES.size():
			var mode: String = MATCH_MODES[mi]
			mp = get_tree().current_scene
			if mp == null or mp.name != "MultiplayerMenu":
				check(false, "host: lobby menu is current before " + mode)
				_aborted = true
				return
			if mi > 0:
				await wait(0.3)
				_check_lobby(mp, "host before " + mode, 8)
			var mode_ok := await _set_lobby_mode(mp, mode)
			check(mode_ok, "host: lobby mode set to " + mode + " for the match")
			await frames(4)
			_check_mode_label(mp, mode, "host")
			var main := await _host_start_match(mp, "host " + mode)
			if main == null:
				_aborted = true
				return
			if not await _wait_sync(main, "host " + mode):
				_aborted = true
				return
			await wait(0.35)
			_check_common(main, "host " + mode, 8, mode)
			if not await _wait_acks("sync_" + mode, 7, 45.0):
				_aborted = true
				return
			if mi == 0:
				# First FFA match is live: let the launcher run the late-join
				# (match running) probe before this match advances.
				_write_text(_flags_dir.path_join("late_match.flag"), "1")
				if not await _wait_file(_ack_dir.path_join("late_match_done"), 45.0):
					check(false, "host: launcher finished the match-running late-join probe")
					_aborted = true
					return
			if mode == "coop":
				await _host_coop(main, "host coop")
			else:
				await _host_versus(main, mode, "host " + mode)
			if _aborted:
				return
			# Every mode returns to the same 8-player lobby.
			var lobby := get_tree().current_scene
			if lobby == null or lobby.name != "MultiplayerMenu":
				check(false, "host: returned to the lobby after " + mode)
				_aborted = true
				return
			_check_lobby(lobby, "host lobby after " + mode, 8)

		print("== host: final FFA + mid-match client leave + host leave ==")
		mp = get_tree().current_scene
		var ffa_ok := await _set_lobby_mode(mp, "ffa")
		check(ffa_ok, "host: lobby mode set back to FFA for the final match")
		await frames(4)
		var final_main := await _host_start_match(mp, "host final ffa")
		if final_main == null:
			return
		if not await _wait_sync(final_main, "host final ffa"):
			return
		await wait(0.35)
		_check_common(final_main, "host final ffa", 8, "ffa")
		if not await _wait_acks("final_sync", 7, 45.0):
			return
		# Client 7 leaves the running match.
		_write_text(_flags_dir.path_join("client7_leave.flag"), "1")
		var seven := await wait_until(func() -> bool:
			return (final_main.get("mp_players") as Dictionary).size() == 7 and get_tree().get_nodes_in_group("remote_players").size() == 6
		, 20.0)
		check(seven, "host: client 7 leaves the running match and the match drops to 7 players")
		await wait(0.2)
		var pause := final_main.get("pause_menu") as PauseMenu
		var player := final_main.get("player") as Player
		final_main.call("_open_pause_menu")
		await frames(2)
		check(pause != null and pause.is_open() and not get_tree().paused and player != null and not player.active, "host: pause menu opens in the 7-player match without pausing the tree")
		var main_btn := pause.get("_main_button") as Button if pause != null else null
		check(main_btn != null, "host: pause menu has a Main Menu button")
		if main_btn != null:
			main_btn.pressed.emit()
		var menu: Node = await _wait_scene_change(final_main.get_instance_id(), "MainMenu", 25.0)
		check(menu != null and menu.name == "MainMenu" and not Net.is_online() and not get_tree().paused, "host: leaving the final match returns to the main menu and closes the session")
		if not await _wait_acks("dropped_final", 6, 30.0):
			return
		await wait(0.5)

	func _host_start_match(menu: Node, tag: String) -> Node:
		var start_btn := menu.find_child("StartMatchButton", true, false) as Button
		check(start_btn != null and not start_btn.disabled, tag + ": Start Match is enabled with 8 players")
		if start_btn == null:
			return null
		var old_id := menu.get_instance_id()
		start_btn.pressed.emit()
		await frames(3)
		check(Net.in_match and not Net.in_lobby, tag + ": Start Match begins the match")
		if not Net.in_match:
			return null
		var main := await _wait_scene_change(old_id, "Main", 40.0)
		check(main != null and main.name == "Main", tag + ": match scene loads")
		return main

	func _wait_sync(main: Node, tag: String) -> bool:
		var synced := await wait_until(func() -> bool: return bool(main.get("_mp_sync_enabled")), 50.0)
		check(synced, tag + ": multiplayer sync enabled once all 8 peers loaded")
		return synced

	func _host_round_overlay(main: Node, tag: String, mode: String, round_num: int) -> bool:
		var ov := main.get("upgrade_overlay") as UpgradeOverlay
		var player := main.get("player") as Player
		var is_loser := (main.get("_round_losers") as Array).has(Net.my_id())
		if is_loser:
			check(ov != null and ov.is_open() and ov.is_picking(), "%s: round %d loser (host) gets the modifier card picker" % [tag, round_num])
			if ov == null or not ov.is_picking():
				return false
			check(not get_tree().paused and player != null and not player.active, "%s: losing host is frozen while the shared match keeps running" % tag)
			check_eq(ov.offers().size(), 3, "%s: losing host is offered 3 modifier cards" % tag)
			var offers: Array[String] = ov.offers()
			var pick := offers[0] if offers.size() > 0 else ""
			check(ov.choose_index(0), "%s: host picks a modifier card" % tag)
			check(player != null and player.cards.has(pick), "%s: the picked modifier card is applied to the host (%s)" % [tag, pick])
		else:
			check(ov != null and ov.is_open() and not ov.is_picking(), "%s: round %d winner (host) sees the waiting panel, not cards" % [tag, round_num])
			check(ov != null and ov.offers().is_empty(), "%s: winner gets no modifier cards" % tag)
			if ov == null or ov.offers().size() != 0:
				return false
		if not await _wait_acks("pick_%s_%d" % [mode, round_num], 7, 35.0):
			return false
		return true

	func _host_versus(main: Node, mode: String, tag: String) -> void:
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var mp_players: Dictionary = main.get("mp_players") as Dictionary
		var sorted_ids: Array = main.call("_sorted_peer_ids") as Array
		var player_winners: Array[int] = [int(sorted_ids[0]), int(sorted_ids[1]), int(sorted_ids[0])]
		var team_winners: Array[int] = [GameModes.TEAM_RED, GameModes.TEAM_BLUE, GameModes.TEAM_RED]
		# Scoreboard + pause state in the 8-player match (first versus match only).
		if mode == "ffa":
			main.call("_on_select_pressed")
			await frames(2)
			check(bool(main.get("scoreboard_visible")) and hud.is_scoreboard_visible(), tag + ": Select opens the scoreboard in the 8-player match")
			var rows: Array = main.call("_build_scoreboard_rows") as Array
			check_eq(rows.size(), 8, tag + ": scoreboard lists all 8 players")
			var grid := hud.get("_scoreboard_grid") as GridContainer
			check(grid != null and grid.get_child_count() >= 8 * 6 + 6, tag + ": scoreboard grid shows headers and 8 rows")
			main.call("_on_select_pressed")
			await frames(2)
			check(not bool(main.get("scoreboard_visible")) and not hud.is_scoreboard_visible(), tag + ": Select closes the scoreboard again")
			main.call("_open_pause_menu")
			await frames(2)
			var pause := main.get("pause_menu") as PauseMenu
			check(pause != null and pause.is_open() and not get_tree().paused and player != null and not player.active, tag + ": Start opens the pause menu without freezing the 8-player match")
			if pause != null:
				pause.close()
			await frames(2)
			check(pause != null and not pause.is_open() and not get_tree().paused and player != null and player.active, tag + ": closing the pause menu re-activates the kid")

		for round_i in 3:
			if bool(main.get("match_over")):
				break
			await wait(0.9)
			var via_capture := false
			if mode == "ctf" and round_i == 0:
				# Real CTF capture with the host's red team: take the blue flag
				# and carry it back to the red base.
				var red_flag := main.call("_flag_for", GameModes.TEAM_RED) as FlagPoint
				var blue_flag := main.call("_flag_for", GameModes.TEAM_BLUE) as FlagPoint
				check(red_flag != null and blue_flag != null, tag + ": red and blue flag bases exist")
				if red_flag != null and blue_flag != null and player != null:
					player.invuln_time = 60.0
					player.global_position = blue_flag.global_position
					var took_flag := await wait_until(func() -> bool: return int(main.get("carrying")) == GameModes.TEAM_BLUE, 3.0)
					check(took_flag, tag + ": stepping on the blue flag base picks up the blue flag")
					if took_flag:
						player.global_position = red_flag.global_position
						var capped := await wait_until(func() -> bool: return bool(main.get("_round_waiting_cards")) or bool(main.get("match_over")), 5.0)
						check(capped and int(main.get("carrying")) < 0, tag + ": carrying the blue flag home scores a capture")
						via_capture = capped
					if not took_flag:
						main.get("match_sync").call("broadcast_event", "capture", GameModes.TEAM_RED)
			if mode == "koth" and round_i == 0:
				# Standing alone on the hill scores points for the local kid.
				var hill := main.get("_hill") as Node3D
				check(hill != null, tag + ": hill zone node exists")
				if hill != null and player != null:
					player.invuln_time = 60.0
					player.global_position = hill.global_position
					var on_hill := await wait_until(func() -> bool: return bool(main.get("on_hill")) and float(main.get("hill_points")) > 0.0, 3.0)
					check(on_hill, tag + ": standing alone on the hill scores points (%.2f s)" % float(main.get("hill_points")))
					var spawn_back: Vector3 = main.call("_spawn_for_peer", Net.my_id()) as Vector3
					player.global_position = spawn_back
					await frames(2)
			if not via_capture:
				match mode:
					"ffa":
						var winner := player_winners[round_i]
						(mp_players[winner] as Dictionary)["kos"] = 3
						main.call("_evaluate_match_end")
					"tdm":
						var wteam := team_winners[round_i]
						for id_v: Variant in sorted_ids:
							var rec: Dictionary = mp_players[int(id_v)] as Dictionary
							rec["kos"] = 2 if int(rec.get("team", -1)) == wteam else 0
						main.call("_evaluate_match_end")
					"koth":
						var winner2 := player_winners[round_i]
						for id_v: Variant in sorted_ids:
							(mp_players[int(id_v)] as Dictionary)["hill_points"] = 0.0
						(mp_players[winner2] as Dictionary)["hill_points"] = 10.0
						main.call("_evaluate_match_end")
					"ctf":
						main.get("match_sync").call("broadcast_event", "capture", team_winners[round_i])
			if round_i < 2:
				var ended := await wait_until(func() -> bool: return bool(main.get("_round_waiting_cards")) and not bool(main.get("_round_active")), 10.0)
				check(ended, "%s: round %d ends" % [tag, round_i + 1])
				if not ended:
					_aborted = true
					return
				if not await _host_round_overlay(main, tag, mode, round_i + 1):
					_aborted = true
					return
				var next_ok := await wait_until(func() -> bool:
					return int(main.get("_round_number")) == round_i + 2 and bool(main.get("_round_active")) and not bool(main.get("_round_waiting_cards"))
				, 25.0)
				check(next_ok, "%s: round %d starts after every loser picked a card" % [tag, round_i + 2])
				if not next_ok:
					_aborted = true
					return
			else:
				var over := await wait_until(func() -> bool: return bool(main.get("match_over")), 12.0)
				check(over, tag + ": winning round 3 ends the best-of-3 match")
				if not over:
					_aborted = true
					return
		var final_title := ""
		if mode == "ffa" or mode == "koth":
			final_title = "YOU WIN!"
		else:
			final_title = "RED TEAM WINS!"
		if not await _host_result_flow(main, mode, tag, final_title):
			_aborted = true
			return
		if not await _wait_acks("result_" + mode, 7, 20.0):
			_aborted = true
			return
		await _host_return_to_lobby(main, mode, tag, 7)

	func _host_result_flow(main: Node, mode: String, tag: String, expected_title: String) -> bool:
		var hud := main.get("hud") as GameHUD
		await frames(2)
		check(bool(main.get("match_over")), tag + ": match_over is set")
		check((hud.get("_gameover_overlay") as Control).visible, tag + ": result overlay is visible")
		var title := (hud.get("_gameover_title") as Label).text
		if mode == "coop":
			check_eq(title, "SANTA DEFEATED!", tag + ": co-op win title says SANTA DEFEATED!")
			var detail := (hud.get("_final_details") as Label).text
			check(detail.contains("YOUR SCORE") and detail.contains("TEAM SCORE") and detail.contains("MVP"), tag + ": co-op result shows score, team score and MVP (%s)" % detail)
		else:
			check(title == expected_title, "%s: result title is %s (got %s)" % [tag, expected_title, title])
			if mode == "tdm" or mode == "ctf":
				check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 1"), tag + ": result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
			else:
				check((hud.get("_final_details") as Label).text.contains("ROUNDS 2 — 1"), tag + ": result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		var vc_ready := await wait_until(func() -> bool: return main.get("_victory_cinematic") != null, 8.0)
		check(vc_ready, tag + ": victory cinematic opens")
		var vc := main.get("_victory_cinematic") as VictoryCinematic
		if vc != null:
			check(vc.title_text() == "VICTORY" and vc.winner_name() != "" and vc.clip_name().begins_with("Victory_"), "%s: victory cinematic shows VICTORY and a winner clip (%s / %s)" % [tag, vc.winner_name(), vc.clip_name()])
			check(UiModal.any(), tag + ": victory cinematic is a modal")
			vc.skip_now()
		await frames(2)
		var potg_ready := await wait_until(func() -> bool: return main.get("_potg_overlay") != null, 20.0)
		check(potg_ready, tag + ": Play of the Game overlay opens after the victory cinematic")
		var potg := main.get("_potg_overlay") as PotgOverlay
		if potg != null:
			check(potg.title_text() != "", tag + ": PotG overlay shows a title (%s)" % potg.title_text())
			var clip := potg.clip_end() - potg.clip_start()
			check(clip > 0.01 and clip <= 30.001, tag + ": PotG clip stays inside the 30 s limit (%.2f s)" % clip)
			potg.skip_now()
		await frames(3)
		check(main.get("_potg_overlay") == null, tag + ": skipping closes the Play of the Game overlay")
		check(bool(main.get("_replay_saved")) and main.get("_replay_data") != null, tag + ": match replay is recorded and saved")
		var again := hud.get("_play_again_button") as Button
		var menu_btn := hud.get("_menu_button") as Button
		check(again != null and again.visible and again.text == "PLAY AGAIN" and not again.disabled, tag + ": result overlay offers PLAY AGAIN")
		check(menu_btn != null and menu_btn.visible and menu_btn.text == "MAIN MENU" and not menu_btn.disabled, tag + ": result overlay offers MAIN MENU")
		return true

	func _host_return_to_lobby(main: Node, mode: String, tag: String, expected: int) -> void:
		var old_id := main.get_instance_id()
		main.call("_request_return_to_lobby")
		var lobby := await _wait_scene_change(old_id, "MultiplayerMenu", 25.0)
		check(lobby != null and lobby.name == "MultiplayerMenu", tag + ": players return to the lobby after the match")
		if lobby == null:
			_aborted = true
			return
		await wait(0.4)
		check(Net.in_lobby and not Net.in_match, tag + ": network session stays in the lobby after the match")
		if not await _wait_acks("lobby_" + mode, expected, 35.0):
			_aborted = true
			return
		_check_lobby(lobby, tag + " returned lobby", expected + 1)

	func _host_coop(main: Node, tag: String) -> void:
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		var nb := main.get("neighborhood") as Neighborhood
		var ov := main.get("upgrade_overlay") as UpgradeOverlay
		var seed_val := int(main.get("_coop_seed"))
		check(seed_val > 0 and bool(main.get("_coop_seed_ready")), "host coop: host owns a neighborhood seed (%d)" % seed_val)
		check(nb != null and nb.seed_value == seed_val, "host coop: host neighborhood is built from the seed")
		_write_text(_ack_dir.path_join("coop_seed.txt"), str(seed_val))
		if not await _wait_acks("coop_seed", 7, 35.0):
			_aborted = true
			return
		# Host enters South Gate so the held wave spawns.
		player.invuln_time = 120.0
		if nb != null:
			player.global_position = nb.district_center("a0")
		var spawned := await wait_until(func() -> bool:
			return str(main.get("_coop_phase")) == "wave" and not bool(main.call("hunt_wave_pending")) and (main.get("enemies") as Array).size() >= 4
		, 15.0)
		check(spawned, "host coop: entering South Gate spawns the first co-op wave (%d rivals)" % (main.get("enemies") as Array).size())
		check_eq(int(main.get("wave")), 1, "host coop: first co-op wave is wave 1")
		check_eq(str(main.get("_active_district")), "a0", "host coop: first co-op district is South Gate")
		main.call("_coop_broadcast_state")
		if not await _wait_acks("coop_state1", 7, 35.0):
			_aborted = true
			return
		# Host player death (downed) in multiplayer Santa Hunt: the reported crash
		# happened when a player died in co-op while rival views were synced.
		player.invuln_time = 0.0
		player.hearts = 1
		hud.set_hearts(1)
		var hit_dealt := player.take_hit(1)
		await frames(3)
		check(hit_dealt and bool(main.get("downed")) and not player.active, "host coop: host player death downs the kid in multiplayer Santa Hunt")
		check_eq(player.hearts, 0, "host coop: downed host has zero hearts")
		var death_ov := main.get("_death_overlay") as DeathReplayOverlay
		check(death_ov != null and death_ov.title_text() == "HOW YOU DIED", "host coop: player death opens the HOW YOU DIED death replay")
		check(float(main.get("_respawn_timer")) > 5.0 and float(main.get("_respawn_timer")) <= 10.0, "host coop: death starts the 10 s respawn timer (%s)" % str(main.get("_respawn_timer")))
		check(death_ov != null and not death_ov.respawn_skippable(), "host coop: with 8 players the death replay cannot skip the respawn timer")
		if not await _wait_acks("coop_host_down", 7, 30.0):
			_aborted = true
			return
		main.set("_respawn_timer", 0.05)
		var respawned := await wait_until(func() -> bool:
			return not bool(main.get("downed")) and player.active and player.hearts == Player.MAX_HEARTS and main.get("_death_overlay") == null
		, 6.0)
		check(respawned, "host coop: the downed host respawns with full hearts and the death replay closes")
		check(not UiModal.any(), "host coop: no death replay modal is left after respawn")
		player.invuln_time = 120.0
		if not await _wait_acks("coop_host_respawn", 7, 30.0):
			_aborted = true
			return
		# Clear wave 1: the host's co-op wave clear opens the shared card picker.
		for e_v: Variant in (main.get("enemies") as Array).duplicate():
			var e := e_v as Enemy
			if e != null and is_instance_valid(e):
				e.despawn()
		await frames(4)
		var picking := await wait_until(func() -> bool: return str(main.get("_coop_phase")) == "pick" and ov != null and ov.is_open() and ov.is_picking(), 6.0)
		check(picking, "host coop: clearing the co-op wave opens the upgrade picker")
		if picking:
			check_eq(ov.offers().size(), 3, "host coop: the co-op picker offers 3 cards")
			var card1 := ov.offers()[0] if ov.offers().size() > 0 else ""
			check(ov.choose_index(0), "host coop: host picks a co-op upgrade card")
			await frames(2)
			check(card1 != "" and player.cards.has(card1), "host coop: the co-op upgrade is applied to the host (%s)" % card1)
		if not await _wait_acks("coop_pick_1", 7, 30.0):
			_aborted = true
			return
		# Wave 2 of the South Gate plot: new rivals replace the wave 1 views on
		# the clients; the old views despawn themselves while states keep coming.
		var wave2 := await wait_until(func() -> bool:
			return str(main.get("_coop_phase")) == "wave" and int(main.get("wave")) == 2 and int(main.get("_coop_district_wave")) == 2 and not bool(main.call("hunt_wave_pending")) and (main.get("enemies") as Array).size() >= 5
		, 20.0)
		check(wave2, "host coop: the second plot wave starts after every player picked (%d rivals)" % (main.get("enemies") as Array).size())
		if not await _wait_acks("coop_old_views", 7, 35.0):
			_aborted = true
			return
		# Marker in coop_state: proves clients keep applying coop_state packets
		# after the freed rival views were cleaned out of _coop_views.
		main.set("_money", 123)
		main.call("_coop_broadcast_state")
		if not await _wait_acks("coop_refree", 7, 25.0):
			_aborted = true
			return
		# Boss: Mall Santa + his Mall Cops in Snowball Mall.
		main.call("_coop_host_begin_boss", "mall")
		await frames(3)
		main.call("_coop_broadcast_state")
		var santa := main.get("santa") as SantaBoss
		var cops: Array = (main.get("_cops") as Array).duplicate()
		check(str(main.get("_coop_phase")) == "boss" and santa != null, "host coop: clearing the mall starts the Mall Santa boss phase")
		check(cops.size() == 5 and cops[0] is MallCop, "host coop: 5 Mall Cops guard Santa with 8 players (%d cops)" % cops.size())
		check(santa != null and santa.is_guarded() and int(main.call("_cops_alive_count")) == 5, "host coop: Santa is guarded while the 5 Mall Cops stand")
		if not await _wait_acks("coop_boss_views", 7, 35.0):
			_aborted = true
			return
		for cop_v: Variant in cops:
			var cop := cop_v as MallCop
			if cop != null and is_instance_valid(cop):
				cop.take_hit(cop.hp, Vector3.ZERO)
		await frames(3)
		check(int(main.call("_cops_alive_count")) == 0 and santa != null and not santa.is_guarded(), "host coop: knocking out every Mall Cop removes Santa's guard")
		if santa != null:
			santa.last_attacker_peer = 1
			check(santa.take_hit(santa.hp), "host coop: a snowball hit knocks out the Mall Santa")
		var over := await wait_until(func() -> bool: return bool(main.get("match_over")), 15.0)
		check(over, "host coop: defeating the Mall Santa wins the co-op run")
		if not over:
			_aborted = true
			return
		if not await _host_result_flow(main, "coop", tag, "SANTA DEFEATED!"):
			_aborted = true
			return
		if not await _wait_acks("result_coop", 7, 20.0):
			_aborted = true
			return
		await _host_return_to_lobby(main, "coop", tag, 7)

	# -- Client ----------------------------------------------------------------

	func _run_client() -> void:
		var tag := _tag()
		print("== %s: join lobby ==" % tag)
		Net.connection_lost.connect(func(_reason: String) -> void:
			_lost_signal = true
			if not _expect_drop:
				_aborted = true
		)
		var mp: Node = await _set_scene(MP_MENU_SCENE)
		check(mp != null and mp.name == "MultiplayerMenu", tag + ": multiplayer menu opens")
		if mp == null:
			return
		await wait(0.35)
		var host_sid := await _read_session_file(70.0)
		check_eq(host_sid.length(), 5, tag + ": read the host's session ID from the session file")
		if host_sid.length() != 5:
			return
		var err := Net.join_game(host_sid, "Client%d" % _index)
		check_eq(err, "", tag + ": join_game starts")
		if err != "":
			return
		var joined := await wait_until(func() -> bool: return Net.in_lobby, 70.0)
		check(joined, tag + ": joins the host session over WebRTC/Tube (session %s)" % host_sid)
		if not joined:
			return
		check_eq(Net.session_id, host_sid, tag + ": Net keeps the host's session ID")
		check(not Net.is_host, tag + ": joiner is not the host")
		check(Net.my_id() > 1, tag + ": joiner gets a non-host peer id (%d)" % Net.my_id())
		var eight := await wait_until(func() -> bool: return Net.players.size() == 8, 100.0)
		check(eight, tag + ": lobby reaches 8 players (roster %d)" % Net.players.size())
		if not eight:
			return
		await frames(5)
		_check_lobby(mp, tag, 8)
		_ack("lobby8")

		print("== %s: lobby mode cycle ==" % tag)
		for mode: String in LOBBY_MODES:
			var seen := await wait_until(func() -> bool: return Net.in_lobby and Net.mode_id == mode, 45.0)
			check(seen, tag + ": host lobby mode choice reaches the lobby (%s)" % mode)
			if not seen:
				return
			await frames(4)
			_check_mode_label(mp, mode, tag)
			if mode == "tdm" or mode == "ctf":
				_check_team_tags(mp, tag + " " + mode, 8)
			_ack("mode_" + mode)

		print("== %s: matches ==" % tag)
		var matches: Array[String] = ["ffa", "tdm", "koth", "ctf", "coop", "ffa"]
		for mi in matches.size():
			var mode: String = matches[mi]
			var old_scene := get_tree().current_scene
			var old_id := old_scene.get_instance_id() if old_scene != null else 0
			var started := await wait_until(func() -> bool: return Net.in_match and not Net.in_lobby, 50.0)
			check(started, "%s: host starts match %d (%s)" % [tag, mi + 1, mode])
			if not started:
				return
			var main := await _wait_scene_change(old_id, "Main", 40.0)
			check(main != null and main.name == "Main", "%s: match %d scene loads" % [tag, mi + 1])
			if main == null or main.name != "Main":
				return
			var synced := await wait_until(func() -> bool: return bool(main.get("_mp_sync_enabled")), 50.0)
			check(synced, "%s: match %d sync enabled on all 8 peers" % [tag, mi + 1])
			if not synced:
				return
			check_eq(str(main.get("game_mode")), mode, "%s: match %d runs mode %s" % [tag, mi + 1, mode])
			await wait(0.35)
			if mi == matches.size() - 1:
				await _client_final_ffa(main, tag)
				break
			if mode == "coop":
				await _client_coop(main, tag)
			else:
				await _client_versus(main, mode, tag)
			if _aborted:
				return
			var lobby := await _wait_scene_change(main.get_instance_id(), "MultiplayerMenu", 40.0)
			check(lobby != null and lobby.name == "MultiplayerMenu", tag + ": returns to the lobby after " + mode)
			if lobby == null:
				return
			var back := await wait_until(func() -> bool: return Net.in_lobby and not Net.in_match, 12.0)
			check(back, tag + ": stays connected in the lobby after " + mode)
			await frames(5)
			check_eq(Net.session_id, host_sid, tag + ": same session id after " + mode)
			check_eq(Net.players.size(), 8, tag + ": roster still has 8 players after " + mode)
			_check_lobby(lobby, tag + " lobby after " + mode, 8)
			_ack("lobby_" + mode)

	func _client_versus(main: Node, mode: String, tag: String) -> void:
		var full_tag := "%s %s" % [tag, mode]
		_check_common(main, full_tag, 8, mode)
		_ack("sync_" + mode)
		var player := main.get("player") as Player
		var mp_players: Dictionary = main.get("mp_players") as Dictionary
		var round_idx := 0
		while not bool(main.get("match_over")) and round_idx < 3:
			round_idx += 1
			var ended := await wait_until(func() -> bool:
				return bool(main.get("match_over")) or bool(main.get("_round_waiting_cards"))
			, 45.0)
			if bool(main.get("match_over")):
				break
			check(ended, "%s: round %d result reaches the client" % [full_tag, round_idx])
			if not ended:
				return
			await frames(3)
			var ov := main.get("upgrade_overlay") as UpgradeOverlay
			var is_loser := (main.get("_round_losers") as Array).has(Net.my_id())
			if is_loser:
				var picking := await wait_until(func() -> bool: return ov != null and ov.is_open() and ov.is_picking(), 4.0)
				check(picking, "%s: round %d loser gets the modifier card picker" % [full_tag, round_idx])
				if picking:
					check(not get_tree().paused and player != null and not player.active, "%s: losing client is frozen while the match keeps running" % full_tag)
					check_eq(ov.offers().size(), 3, "%s: losing client is offered 3 modifier cards" % full_tag)
					var offers: Array[String] = ov.offers()
					var pick := offers[0] if offers.size() > 0 else ""
					check(ov.choose_index(0), "%s: client picks a modifier card" % full_tag)
					check(player != null and player.cards.has(pick), "%s: picked modifier card is applied (%s)" % [full_tag, pick])
			else:
				var waiting := await wait_until(func() -> bool: return ov != null and ov.is_open() and not ov.is_picking(), 4.0)
				check(waiting, "%s: round %d winner sees the waiting panel, not cards" % [full_tag, round_idx])
				check(ov != null and ov.offers().is_empty(), "%s: winner gets no modifier cards" % full_tag)
			check(int((main.get("_round_wins") as Dictionary).size() <= 8), "%s: round wins stay per-player" % full_tag)
			_ack("pick_%s_%d" % [mode, round_idx])
			var next_ok := await wait_until(func() -> bool:
				return bool(main.get("match_over")) or (int(main.get("_round_number")) == round_idx + 1 and bool(main.get("_round_active")) and not bool(main.get("_round_waiting_cards")))
			, 40.0)
			if bool(main.get("match_over")):
				break
			check(next_ok, "%s: round %d starts after the picks" % [full_tag, round_idx + 1])
			if not next_ok:
				return
		var over := await wait_until(func() -> bool: return bool(main.get("match_over")), 40.0)
		check(over, "%s: match ends on the client" % full_tag)
		if not over:
			return
		await _client_result_flow(main, mode, full_tag)
		if _aborted:
			return
		_ack("result_" + mode)
		# keep mp_players referenced so the typed local stays used
		check(mp_players.size() >= 8, "%s: client match still knows all players" % full_tag)

	func _client_result_flow(main: Node, mode: String, tag: String) -> void:
		var hud := main.get("hud") as GameHUD
		check(bool(main.get("match_over")), tag + ": match_over reached the client result screen")
		check(hud != null and (hud.get("_gameover_overlay") as Control).visible, tag + ": result overlay is visible on the client")
		var title := (hud.get("_gameover_title") as Label).text if hud != null else ""
		if mode == "coop":
			check_eq(title, "SANTA DEFEATED!", tag + ": co-op win title says SANTA DEFEATED! on the client")
			var detail := (hud.get("_final_details") as Label).text if hud != null else ""
			check(detail.contains("YOUR SCORE") and detail.contains("TEAM SCORE") and detail.contains("MVP"), tag + ": client co-op result shows score, team score and MVP (%s)" % detail)
		else:
			check(title != "", tag + ": client result has a title (%s)" % title)
			check((hud.get("_final_details") as Label).text.contains("ROUNDS"), tag + ": client result shows the series score (%s)" % (hud.get("_final_details") as Label).text)
		var vc_ready := await wait_until(func() -> bool: return main.get("_victory_cinematic") != null, 8.0)
		check(vc_ready, tag + ": victory cinematic opens on the client")
		var vc := main.get("_victory_cinematic") as VictoryCinematic
		if vc != null:
			check(vc.title_text() == "VICTORY" and vc.winner_name() != "" and vc.clip_name().begins_with("Victory_"), "%s: client victory cinematic shows VICTORY and a winner clip (%s / %s)" % [tag, vc.winner_name(), vc.clip_name()])
			vc.skip_now()
		await frames(2)
		var potg_ready := await wait_until(func() -> bool: return main.get("_potg_overlay") != null, 22.0)
		check(potg_ready, tag + ": Play of the Game overlay opens on the client")
		var potg := main.get("_potg_overlay") as PotgOverlay
		if potg != null:
			check(potg.title_text() != "", tag + ": client PotG shows a title (%s)" % potg.title_text())
			var clip := potg.clip_end() - potg.clip_start()
			check(clip > 0.01 and clip <= 30.001, tag + ": client PotG clip stays inside the 30 s limit (%.2f s)" % clip)
			potg.skip_now()
		await frames(3)
		check(main.get("_potg_overlay") == null, tag + ": skipping closes the Play of the Game overlay on the client")
		check(bool(main.get("_replay_saved")) and main.get("_replay_data") != null, tag + ": client also records and saves its replay")
		var again := hud.get("_play_again_button") as Button if hud != null else null
		var menu_btn := hud.get("_menu_button") as Button if hud != null else null
		check(again != null and again.visible and again.text == "PLAY AGAIN" and not again.disabled, tag + ": client result overlay offers PLAY AGAIN")
		check(menu_btn != null and menu_btn.visible and menu_btn.text == "MAIN MENU" and not menu_btn.disabled, tag + ": client result overlay offers MAIN MENU")

	func _client_coop(main: Node, tag: String) -> void:
		var full_tag := "%s coop" % tag
		var ov := main.get("upgrade_overlay") as UpgradeOverlay
		var player := main.get("player") as Player
		var hud := main.get("hud") as GameHUD
		# Tell the host this client finished loading the co-op scene: the host
		# then broadcasts the seed and waits for coop_seed.
		_ack("sync_coop")
		var seed_ready := await wait_until(func() -> bool: return bool(main.get("_coop_seed_ready")) and int(main.get("_coop_seed")) > 0, 30.0)
		check(seed_ready, full_tag + ": host seed arrives on the client")
		var seed_file := _ack_dir.path_join("coop_seed.txt")
		var have_seed_file := await _wait_file(seed_file, 25.0)
		var host_seed := int(_read_text(seed_file).strip_edges()) if have_seed_file else 0
		check(have_seed_file and host_seed > 0 and int(main.get("_coop_seed")) == host_seed, "%s: client rebuilds the host's neighborhood seed (%d / host %d)" % [full_tag, int(main.get("_coop_seed")), host_seed])
		var nb := main.get("neighborhood") as Neighborhood
		check(nb != null and nb.seed_value == host_seed, full_tag + ": client neighborhood uses the host seed")
		await wait(0.35)
		_check_common(main, full_tag, 8, "coop")
		_ack("coop_seed")
		var wave_started := await wait_until(func() -> bool:
			return str(main.get("_coop_phase")) == "wave" and str(main.get("_active_district")) == "a0" and int(main.get("wave")) == 1
		, 20.0)
		check(wave_started, full_tag + ": host starts the first co-op wave in South Gate")
		var views_ready := await wait_until(func() -> bool:
			var views_d: Dictionary = main.get("_coop_views") as Dictionary
			for rid_v: Variant in views_d.keys():
				var v: Variant = views_d.get(rid_v)
				if v != null and is_instance_valid(v) and v is CoopEnemyView and not (v as CoopEnemyView).down:
					return true
			return false
		, 25.0)
		check(views_ready, full_tag + ": host co-op rivals appear as client views")
		var old_view_ids: Array[int] = []
		for rid_v: Variant in (main.get("_coop_views") as Dictionary).keys():
			old_view_ids.append(int(rid_v))
		_ack("coop_state1")
		# Host player death in co-op Santa Hunt: the downed state has to reach
		# every client and the downed host must respawn afterwards without any
		# freed-object crash.
		var host_down := await wait_until(func() -> bool:
			var rec: Dictionary = ((main.get("mp_players") as Dictionary).get(1, {}) as Dictionary)
			return bool(rec.get("downed", false))
		, 25.0)
		check(host_down, full_tag + ": host downed state syncs to the client")
		var host_remote_down := false
		for node: Node in get_tree().get_nodes_in_group("remote_players"):
			var rp := node as RemotePlayer
			if rp != null and rp.peer_id == 1:
				host_remote_down = rp.downed
		check(host_remote_down, full_tag + ": host remote puppet shows the downed state on the client")
		_ack("coop_host_down")
		var host_up := await wait_until(func() -> bool:
			var rec: Dictionary = ((main.get("mp_players") as Dictionary).get(1, {}) as Dictionary)
			return not bool(rec.get("downed", true)) and int(rec.get("hearts", 0)) == Player.MAX_HEARTS
		, 25.0)
		check(host_up, full_tag + ": host respawn state (not downed, full hearts) syncs to the client")
		_ack("coop_host_respawn")
		# Co-op wave clear: shared upgrade picker, everyone picks one card.
		var pick_ready := await wait_until(func() -> bool: return ov != null and ov.is_open() and ov.is_picking(), 25.0)
		check(pick_ready, full_tag + ": clearing the co-op wave opens the upgrade picker on the client")
		if pick_ready:
			check_eq(ov.offers().size(), 3, full_tag + ": client co-op picker offers 3 cards")
			var card1 := ov.offers()[0] if ov.offers().size() > 0 else ""
			check(ov.choose_index(0), full_tag + ": client picks a co-op upgrade card")
			await frames(2)
			check(card1 != "" and player != null and player.cards.has(card1), "%s: co-op upgrade is applied on the client (%s)" % [full_tag, card1])
		_ack("coop_pick_1")
		# Wave 2: old rival views get marked down, despawn themselves after
		# ~1.85 s and are cleaned from _coop_views by later coop_state packets.
		# The old buggy cast of a freed CoopEnemyView used to error here.
		var wave2 := await wait_until(func() -> bool:
			return str(main.get("_coop_phase")) == "wave" and int(main.get("wave")) == 2 and int(main.get("_coop_district_wave")) == 2
		, 35.0)
		check(wave2, full_tag + ": second plot wave starts on the client")
		var old_cleared := await wait_until(func() -> bool:
			var views_d: Dictionary = main.get("_coop_views") as Dictionary
			for old_id: int in old_view_ids:
				if views_d.has(old_id):
					return false
			var new_valid := 0
			for rid_v: Variant in views_d.keys():
				if old_view_ids.has(int(rid_v)):
					continue
				var vv: Variant = views_d.get(rid_v)
				if vv != null and is_instance_valid(vv) and vv is CoopEnemyView and not (vv as CoopEnemyView).down:
					new_valid += 1
			return new_valid >= 1 and player != null and player.active
		, 35.0)
		check(old_cleared, full_tag + ": freed wave 1 rival views get cleaned from _coop_views without crashing, wave 2 views live")
		_ack("coop_old_views")
		# coop_state packets still apply after the freed-object cleanup.
		var marked := await wait_until(func() -> bool: return int(main.get("_money")) == 123, 20.0)
		check(marked, full_tag + ": coop_state keeps applying after freed rival views were cleaned (marker money 123)")
		_ack("coop_refree")
		# Mall Santa boss phase.
		var boss_seen := await wait_until(func() -> bool: return str(main.get("_coop_phase")) == "boss", 25.0)
		check(boss_seen, full_tag + ": Mall Santa boss phase reaches the client")
		var santa_seen := await wait_until(func() -> bool:
			var sv := main.get("_coop_santa_view") as SantaBoss
			if sv == null or not is_instance_valid(sv) or sv.max_hp <= 0 or sv.hp <= 0:
				return false
			var cops := 0
			var views_b: Dictionary = main.get("_coop_views") as Dictionary
			for rid_v: Variant in views_b.keys():
				var vv: Variant = views_b.get(rid_v)
				if vv != null and is_instance_valid(vv) and vv is CoopEnemyView and (vv as CoopEnemyView).is_cop_view():
					cops += 1
			return cops == 5
		, 25.0)
		check(santa_seen, full_tag + ": Santa boss view syncs from coop_state with his 5 Mall Cop views")
		var cop_views := 0
		for rid_v: Variant in (main.get("_coop_views") as Dictionary).keys():
			var vv: Variant = (main.get("_coop_views") as Dictionary).get(rid_v)
			if vv != null and is_instance_valid(vv) and vv is CoopEnemyView and (vv as CoopEnemyView).is_cop_view():
				cop_views += 1
		check(cop_views == 5, "%s: 5 Mall Cop views sync to the client (%d)" % [full_tag, cop_views])
		var hud_boss := await wait_until(func() -> bool: return hud != null and (hud.get("_ko_label") as Label).text.contains("MALL SANTA"), 5.0)
		check(hud_boss, full_tag + ": client HUD shows the Mall Santa boss (%s)" % ((hud.get("_ko_label") as Label).text if hud != null else "no hud"))
		_ack("coop_boss_views")
		var over := await wait_until(func() -> bool: return bool(main.get("match_over")), 25.0)
		check(over, full_tag + ": defeating the Mall Santa ends the co-op run on the client")
		if not over:
			return
		await _client_result_flow(main, "coop", full_tag)
		if _aborted:
			return
		_ack("result_coop")

	func _client_final_ffa(main: Node, tag: String) -> void:
		var full_tag := tag + " final ffa"
		_check_common(main, full_tag, 8, "ffa")
		_ack("final_sync")
		if _index == 7:
			# Client 7 leaves the running match when the host asks.
			var flag := _flags_dir.path_join("client7_leave.flag")
			var asked := await _wait_file(flag, 35.0)
			check(asked, full_tag + ": host asks client 7 to leave the running match")
			if asked:
				Net.leave_game()
				await frames(4)
				check(not Net.in_lobby and not Net.in_match and not Net.is_online(), full_tag + ": client 7 leaves the session cleanly")
			return
		var seven := await wait_until(func() -> bool:
			return (main.get("mp_players") as Dictionary).size() == 7 and get_tree().get_nodes_in_group("remote_players").size() == 6
		, 25.0)
		check(seven, full_tag + ": client sees client 7 leave the match (7 players remain)")
		_expect_drop = true
		_lost_signal = false
		var menu := await _wait_scene_change(main.get_instance_id(), "MainMenu", 30.0)
		check(_lost_signal, full_tag + ": connection_lost fired when the host left the match")
		check(menu != null and menu.name == "MainMenu", full_tag + ": dropped client lands on the main menu")
		check(not Net.in_lobby and not Net.in_match and not Net.is_online(), full_tag + ": network session is closed after the host leaves")
		check(not get_tree().paused, full_tag + ": main menu is not paused")
		_ack("dropped_final")

	# -- Late-join probe -------------------------------------------------------

	func _run_late() -> void:
		print("== late_%s: join probe ==" % _expect)
		var rejected := [false]
		var reason := [""]
		Net.join_failed.connect(func(text: String) -> void:
			rejected[0] = true
			reason[0] = text
		)
		var sid := await _read_session_file(25.0)
		check_eq(sid.length(), 5, "late_%s: read the running session ID" % _expect)
		if sid.length() != 5:
			return
		var err := Net.join_game(sid, "LateProbe")
		check_eq(err, "", "late_%s: join attempt starts" % _expect)
		if err != "":
			return
		var done := await wait_until(func() -> bool: return bool(rejected[0]) or Net.in_lobby, 25.0)
		check(done and bool(rejected[0]), "late_%s: host rejects the 9th player (reason='%s')" % [_expect, str(reason[0])])
		var want_sub := "full" if _expect == "full" else "match"
		check(str(reason[0]).to_lower().contains(want_sub), "late_%s: rejection message mentions %s" % [_expect, want_sub])
		check(not Net.in_lobby and not Net.in_match, "late_%s: rejected joiner has no lobby or match state" % _expect)
		Net.leave_game()
