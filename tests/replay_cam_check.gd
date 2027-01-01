extends SceneTree
## Replay Phantom Camera verification harness for Snowball Street.
##
## Run either way:
##   godot --headless --path . -s tests/replay_cam_check.gd
##   godot --headless --path . res://tests/replay_cam_check.tscn
##
## Prints `REPLAY_CAM_CHECK checks=<N> fails=<M>` as the last line. Exit code
## 0 = all checks passed, 1 = at least one failed.
##
## Groups:
##   A_rig      - ReplayPlayback builds a PhantomCameraHost + PhantomCamera3D
##                rig on its own host layer and the host drives the camera
##   B_modes    - FOLLOW, PLAYER and FLY each activate their PhantomCamera3D
##                and move the real Camera3D to the expected pose
##   C_cinematic- directed Phantom Camera shots (orbit/close/action/dolly)
##                switch by replay time, tween, and hand back on disable
##   D_potg     - PotgOverlay enables cinematic direction automatically
##   E_victory  - VictoryCinematic uses a PhantomCamera3D orbit -> push-in rig
##   F_wiring   - viewer, highlight renderer, POTG and playback source wiring

static func make_runner(tree: SceneTree) -> Variant:
	return ReplayCamHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	await runner.run_all()
	quit(int(runner.exit_code))


class ReplayCamHarness:
	extends RefCounted

	const MAX_FAIL_LINES := 12

	var tree: SceneTree
	var checks := 0
	var fails := 0
	var exit_code := 0
	var _fail_lines: Array[String] = []
	var _started_ms := 0

	func _init(p_tree: SceneTree) -> void:
		tree = p_tree
		_started_ms = Time.get_ticks_msec()

	func _check(name: String, ok: bool, detail: String = "") -> void:
		checks += 1
		if ok:
			return
		fails += 1
		var line := name if detail == "" else "%s: %s" % [name, detail]
		_fail_lines.append(line)
		print("FAIL  ", line)

	func _info(text: String) -> void:
		print("  info: ", text)

	func _frames(count: int) -> void:
		for i in count:
			await tree.process_frame

	func _pcams_of(node: Node) -> Array[PhantomCamera3D]:
		var out: Array[PhantomCamera3D] = []
		for child: Node in node.find_children("*", "Node3D", true, false):
			if child is PhantomCamera3D:
				out.append(child as PhantomCamera3D)
		return out

	func _host_of(node: Node) -> PhantomCameraHost:
		for child: Node in node.find_children("*", "Node", true, false):
			if child is PhantomCameraHost:
				return child as PhantomCameraHost
		return null

	func _make_replay() -> ReplayData:
		var rec := ReplayRecorder.new()
		var now := int(Time.get_unix_time_from_system())
		rec.begin({
			"created_unix": now,
			"replay_id": "cam_check",
			"players": [
				{"peer": 1, "name": "Tester", "color": 0, "team": -1, "is_local": true},
				{"peer": 2, "name": "Rival", "color": 1, "team": -1, "is_local": false},
			],
		})
		for i in 220:
			rec.tick(0.05,
				[
					{"pos": Vector3(float(i) * 0.05, 0.0, -float(i) * 0.1), "yaw": 0.25 * float(i), "jump_t": 0.0, "input": ReplayData.INPUT_RIGHT, "hearts": 4, "flags": 0, "score": i * 10},
					{"pos": Vector3(1.5, 0.0, float(i) * 0.03), "yaw": -0.4, "jump_t": 0.0, "input": 0, "hearts": 5, "flags": 0, "score": i * 5},
				],
				[{"id": 1, "pos": Vector3(2.0, 0.0, float(i) * 0.04), "yaw": -0.5}])
			if i == 20:
				rec.add_event("throw", {"peer": 1, "v": Vector3(0.0, 1.0, 0.0), "v2": Vector3(0.0, 0.0, -1.0), "mode": "normal", "speed": 14.0})
			elif i == 28:
				rec.add_event("hit", {"peer": 1, "victim": 2, "v": Vector3(0.5, 0.8, -1.2), "value": 2})
		return rec.finalize({
			"map_id": "arena", "map_name": "Camera Test", "game_mode": "ffa", "is_multiplayer": true,
			"result_title": "YOU WIN!", "winner_peer": 1, "win": true, "score": 420, "kos": 4,
		})

	func run_all() -> void:
		_started_ms = Time.get_ticks_msec()
		var data := _make_replay()
		_check("replay data builds with ticks", data != null and data.ticks().size() >= 210 and data.duration >= 10.5, "ticks=%d duration=%.2f" % [data.ticks().size() if data != null else -1, data.duration if data != null else -1.0])

		var vp := SubViewport.new()
		vp.name = "CamCheckViewport"
		vp.size = Vector2i(640, 360)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		tree.root.add_child(vp)
		var playback := ReplayPlayback.new()
		playback.name = "CamCheckPlayback"
		vp.add_child(playback)
		await _frames(3)
		playback.load_replay(data)
		await _frames(5)

		# ---- A_rig ----------------------------------------------------------
		var cam := playback.camera()
		_check("A_rig playback builds a camera", cam != null and cam.is_inside_tree())
		var host := _host_of(cam)
		_check("A_rig replay camera has a PhantomCameraHost child", host != null)
		var rig := playback.camera_rig()
		_check("A_rig playback owns a ReplayCameraRig", rig != null and rig.is_inside_tree())
		var pcams := _pcams_of(rig)
		_check("A_rig rig has 7 PhantomCamera3D nodes (3 modes + 4 shots)", pcams.size() == 7, "found %d" % pcams.size())
		var layer_ok := host != null and rig != null and int(host.host_layers) == rig.host_layer() and int(host.host_layers) != 1
		if rig != null and host != null:
			for pc: PhantomCamera3D in pcams:
				if int(pc.host_layers) != int(host.host_layers):
					layer_ok = false
		_check("A_rig rig uses its own Phantom Camera host layer (not layer 1)", layer_ok, "host_layers=%d rig_layer=%d" % [int(host.host_layers) if host != null else -1, rig.host_layer() if rig != null else -1])
		var look_targets_ok := pcams.size() == 7
		for pc: PhantomCamera3D in pcams:
			if pc.look_at_target == null or not bool(pc.get("_should_look_at")):
				look_targets_ok = false
		_check("A_rig every replay PhantomCamera3D has a live look_at_target", look_targets_ok)
		var active := host.get_active_pcam() as PhantomCamera3D if host != null else null
		_check("A_rig host drives a PhantomCamera3D after load", active != null and active.is_active() and active.name == "PCam_player", "active=%s" % (str(active.name) if active != null else "null"))
		_check("A_rig default replay camera mode is PLAYER", playback.camera_mode == ReplayPlayback.CamMode.PLAYER)

		# ---- B_modes --------------------------------------------------------
		playback.set_camera_mode(ReplayPlayback.CamMode.FOLLOW, true)
		await _frames(3)
		active = host.get_active_pcam() as PhantomCamera3D
		_check("B_modes FOLLOW activates PCam_follow", active != null and active.name == "PCam_follow", "active=%s" % (str(active.name) if active != null else "null"))
		var focus0 := playback.focus_position()
		var follow_expected := focus0 + Vector3(0.0, 16.5, 11.0)
		var follow_err := cam.global_position.distance_to(follow_expected)
		_check("B_modes FOLLOW places the camera at the top-down offset", follow_err < 0.3, "camera=%s expected=%s err=%.3f" % [str(cam.global_position), str(follow_expected), follow_err])
		var follow_pos := cam.global_position

		playback.set_camera_mode(ReplayPlayback.CamMode.PLAYER, true)
		await _frames(3)
		active = host.get_active_pcam() as PhantomCamera3D
		_check("B_modes PLAYER activates PCam_player", active != null and active.name == "PCam_player", "active=%s" % (str(active.name) if active != null else "null"))
		var expected_player := Vector3(0.9, 1.95, 3.6)
		var player_err := cam.global_position.distance_to(expected_player)
		_check("B_modes PLAYER places the camera at the over-the-shoulder pose", player_err < 0.3, "camera=%s expected=%s err=%.3f" % [str(cam.global_position), str(expected_player), player_err])
		_check("B_modes PLAYER camera differs from FOLLOW", cam.global_position.distance_to(follow_pos) > 5.0)

		playback.set_camera_mode(ReplayPlayback.CamMode.FLY, true)
		await _frames(2)
		playback.fly_pos = Vector3(5.0, 8.0, -4.0)
		playback.fly_yaw = 0.6
		playback.fly_pitch = -0.3
		playback.update_camera(0.0, true)
		await _frames(3)
		active = host.get_active_pcam() as PhantomCamera3D
		_check("B_modes FLY activates PCam_fly", active != null and active.name == "PCam_fly", "active=%s" % (str(active.name) if active != null else "null"))
		_check("B_modes FLY camera sits at fly_pos", cam.global_position.distance_to(Vector3(5.0, 8.0, -4.0)) < 0.05, "camera=%s" % str(cam.global_position))
		var fly_before := playback.fly_pos
		playback.fly_move(Vector3(0.0, 0.0, -1.0), Vector2(25.0, 5.0), 0.2)
		playback.update_camera(0.0, false)
		await _frames(2)
		_check("B_modes FLY moves the camera through fly_pos", playback.fly_pos.distance_to(fly_before) > 0.1 and cam.global_position.distance_to(playback.fly_pos) < 0.1, "fly_pos=%s camera=%s" % [str(playback.fly_pos), str(cam.global_position)])

		playback.set_camera_mode(ReplayPlayback.CamMode.FOLLOW, true)
		playback.set_focus_peer(2, true)
		await _frames(3)
		var focus2 := playback.focus_position()
		_check("B_modes focusing another player moves the follow camera", focus2.distance_to(focus0) > 1.0 and cam.global_position.distance_to(focus2 + Vector3(0.0, 16.5, 11.0)) < 0.35, "focus2=%s camera=%s" % [str(focus2), str(cam.global_position)])
		playback.set_focus_peer(1, true)
		playback.seek(2.0)
		playback.step_fixed(0.05)
		playback.update_camera(0.0, true)
		await _frames(2)
		_check("B_modes scrub and fixed-step keep a finite camera pose", playback.time >= 2.0 and cam.global_position.is_finite() and cam.global_transform.basis.is_finite(), "time=%.2f cam=%s" % [playback.time, str(cam.global_position)])

		# ---- C_cinematic ----------------------------------------------------
		playback.seek(0.0)
		playback.set_cinematic_enabled(true, true)
		await _frames(3)
		check_cine(playback, host, cam, "cinematic enable starts the orbit shot", "orbit", "PCam_cinematic_orbit")
		var orbit_pos := cam.global_position
		playback.seek(3.5)
		await _frames(3)
		check_cine(playback, host, cam, "time 3.5 switches to the close-up shot", "close", "PCam_cinematic_close")
		var close_pos := cam.global_position
		var close_focus := playback.focus_position()
		_check("C_cinematic close-up shot sits near the star", close_pos.distance_to(close_focus) < 6.0, "dist=%.2f" % close_pos.distance_to(close_focus))
		await tree.create_timer(0.75).timeout
		var close_pcam := host.get_active_pcam() as PhantomCamera3D
		var close_look_ok := false
		if close_pcam != null and close_pcam.look_at_target != null:
			var to_look := (close_pcam.look_at_target.global_position - cam.global_position).normalized()
			close_look_ok = (-cam.global_transform.basis.z).dot(to_look) > 0.95
		_check("C_cinematic close-up camera aims at its look anchor", close_look_ok, "forward=%s cam=%s" % [str(-cam.global_transform.basis.z), str(cam.global_position)])
		playback.seek(6.6)
		await _frames(3)
		check_cine(playback, host, cam, "time 6.6 switches to the action two-shot", "action", "PCam_cinematic_action")
		playback.seek(9.9)
		await _frames(3)
		check_cine(playback, host, cam, "time 9.9 switches to the dolly shot", "dolly", "PCam_cinematic_dolly")
		_check("C_cinematic shots frame the star from different positions", orbit_pos.distance_to(close_pos) > 2.0)

		# Real-time playback: time advances through a shot boundary and the
		# cinematic shot changes with a tweened PhantomCamera3D transition.
		playback.seek(1.8)
		await _frames(2)
		var shot_before := playback.current_shot_name()
		var cam_before := cam.global_position
		playback.playing = true
		var tween_seen := false
		for i in 80:
			playback.advance(0.05)
			playback.update_camera(0.05, false)
			await tree.process_frame
			if host.get_trigger_pcam_tween():
				tween_seen = true
		playback.playing = false
		var shot_after := playback.current_shot_name()
		_check("C_cinematic playback advances into another shot", shot_before != "" and shot_after != "" and shot_after != shot_before, "before=%s after=%s time=%.2f" % [shot_before, shot_after, playback.time])
		_check("C_cinematic camera moves during the directed playback", cam.global_position.distance_to(cam_before) > 1.0, "moved %.2f m" % cam.global_position.distance_to(cam_before))
		_check("C_cinematic shot changes tween through the Phantom Camera host", tween_seen or host.get_trigger_pcam_tween())

		playback.set_cinematic_enabled(false, true)
		await _frames(3)
		active = host.get_active_pcam() as PhantomCamera3D
		_check("C_cinematic disabling returns to the manual mode PhantomCamera3D", active != null and active.name == "PCam_follow" and playback.current_shot_name() == "", "active=%s shot='%s'" % [str(active.name) if active != null else "null", playback.current_shot_name()])

		# ---- D_potg ---------------------------------------------------------
		var overlay := PotgOverlay.new()
		overlay.name = "CamCheckPotg"
		tree.root.add_child(overlay)
		await _frames(2)
		overlay.start(data, {"start": 0.0, "end": 6.5, "focus_peer": 1, "title": "PLAY OF THE GAME", "reason": "TEST"})
		await _frames(4)
		var potg_pb := overlay.playback()
		_check("D_potg PotgOverlay enables cinematic Phantom Camera direction", potg_pb != null and potg_pb.is_cinematic_enabled() and potg_pb.current_shot_name() in ["orbit", "close", "action", "dolly"], "shot='%s'" % (potg_pb.current_shot_name() if potg_pb != null else ""))
		var potg_host := _host_of(potg_pb.camera()) if potg_pb != null else null
		_check("D_potg PotgOverlay playback host drives a cinematic PhantomCamera3D", potg_host != null and potg_host.get_active_pcam() != null and str((potg_host.get_active_pcam() as Node).name).begins_with("PCam_cinematic_"), "active=%s" % (str((potg_host.get_active_pcam() as Node).name) if potg_host != null and potg_host.get_active_pcam() != null else "null"))
		var potg_shot0 := potg_pb.current_shot_name()
		var potg_cam0 := potg_pb.camera().global_position
		for i in 84:
			if not is_instance_valid(overlay) or overlay.is_done():
				break
			overlay.call("_process", 0.05)
			await tree.process_frame
		_check("D_potg recap direction cuts shots and moves the camera over time", potg_pb.current_shot_name() != potg_shot0 and potg_pb.camera().global_position.distance_to(potg_cam0) > 1.0, "shot %s -> %s moved %.2f m" % [potg_shot0, potg_pb.current_shot_name(), potg_pb.camera().global_position.distance_to(potg_cam0)])
		overlay.skip_now()
		_check("D_potg PotgOverlay still skips cleanly", overlay.is_done())
		await _frames(2)

		# ---- E_victory ------------------------------------------------------
		var vc := VictoryCinematic.new()
		vc.name = "CamCheckVictory"
		tree.root.add_child(vc)
		await _frames(2)
		vc.start({"name": "Tester", "color_index": 1, "title": "VICTORY", "subtitle": "TEST WINNER", "clip": "Victory_Spin"})
		await _frames(5)
		var vc_pcams := _pcams_of(vc)
		var vc_host := _host_of(vc)
		var vc_looks_ok := vc_pcams.size() == 2
		for pc: PhantomCamera3D in vc_pcams:
			if pc.look_at_target == null or not bool(pc.get("_should_look_at")):
				vc_looks_ok = false
		_check("E_victory VictoryCinematic builds a PhantomCameraHost + 2 PhantomCamera3D shots", vc_host != null and vc_pcams.size() == 2 and vc_looks_ok, "host=%s pcams=%d looks=%s" % [str(vc_host != null), vc_pcams.size(), str(vc_looks_ok)])
		var vc_active := vc_host.get_active_pcam() as PhantomCamera3D if vc_host != null else null
		_check("E_victory victory rig starts on the orbit PhantomCamera3D", vc_active != null and vc_active.name == "PCam_VictoryOrbit" and vc.active_shot_name() == "wide", "active=%s shot=%s" % [str(vc_active.name) if vc_active != null else "null", vc.active_shot_name()])
		var vc_cam := vc.find_child("CinematicCamera", true, false) as Camera3D
		var vc_pos0 := vc_cam.global_position if vc_cam != null else Vector3.ZERO
		vc.call("_process", 2.4)
		await _frames(2)
		vc_active = vc_host.get_active_pcam() as PhantomCamera3D if vc_host != null else null
		_check("E_victory victory rig tweens into the push-in shot", vc.active_shot_name() == "push_in" and vc_active != null and vc_active.name == "PCam_VictoryPushIn", "active=%s shot=%s" % [str(vc_active.name) if vc_active != null else "null", vc.active_shot_name()])
		# Let the real-time PhantomCameraTween play for a moment (the tween runs
		# on frame delta, which is near zero in a tight headless loop).
		await tree.create_timer(1.3).timeout
		_check("E_victory victory camera moved between shots", vc_cam != null and vc_cam.global_position.distance_to(vc_pos0) > 0.15, "moved %.2f m" % (vc_cam.global_position.distance_to(vc_pos0) if vc_cam != null else 0.0))
		vc.skip_now()
		_check("E_victory VictoryCinematic still skips cleanly", vc.is_done())
		await _frames(2)

		# ---- F_wiring -------------------------------------------------------
		var viewer_src := FileAccess.get_file_as_string("res://scripts/replay/replay_viewer.gd")
		var potg_src := FileAccess.get_file_as_string("res://scripts/replay/potg_overlay.gd")
		var render_src := FileAccess.get_file_as_string("res://scripts/replay/highlight_renderer.gd")
		var playback_src := FileAccess.get_file_as_string("res://scripts/replay/replay_playback.gd")
		var victory_src := FileAccess.get_file_as_string("res://scripts/replay/victory_cinematic.gd")
		_check("F_wiring viewer plays highlights with cinematic Phantom Camera shots", viewer_src.contains("set_cinematic_enabled(true") and viewer_src.contains("_stop_cinematic") and viewer_src.contains("cinematic_shot_name"))
		_check("F_wiring POTG and highlight renderer enable cinematic direction", potg_src.contains("set_cinematic_enabled(true, true)") and render_src.contains("set_cinematic_enabled(true, true)"))
		_check("F_wiring playback, viewer and victory use the Phantom Camera rig", playback_src.contains("ReplayCameraRig") and victory_src.contains("PhantomCameraHost") and victory_src.contains("PhantomCamera3D") and victory_src.contains("PhantomCameraTween"))

		# Cleanup.
		playback.queue_free()
		vp.queue_free()
		await _frames(2)
		exit_code = 0 if fails == 0 else 1
		for i in mini(_fail_lines.size(), MAX_FAIL_LINES):
			print("FAIL  ", _fail_lines[i])
		print("REPLAY_CAM_CHECK runtime_ms=%d" % (Time.get_ticks_msec() - _started_ms))
		print("REPLAY_CAM_CHECK checks=%d fails=%d" % [checks, fails])

	func check_cine(playback: ReplayPlayback, host: PhantomCameraHost, cam: Camera3D, label: String, shot: String, pcam_name: String) -> void:
		var active := host.get_active_pcam() as PhantomCamera3D if host != null else null
		_check(label, playback.is_cinematic_enabled() and playback.current_shot_name() == shot and active != null and active.name == pcam_name and cam.global_position.is_finite(), "shot='%s' active=%s cam=%s" % [playback.current_shot_name(), str(active.name) if active != null else "null", str(cam.global_position)])
