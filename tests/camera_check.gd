extends SceneTree
## Phantom Camera system harness for Snowball Street.
##
## Run:  godot --headless --path . res://tests/camera_check.tscn
##
## Groups:
##   A_rig      - PhantomCameraHost + Chase/Aim/Shot PhantomCamera3D nodes exist and drive the MainCamera
##   B_follow   - chase camera follows the target and snap_to lands on the offset/look offset pose
##   C_aim      - set_aiming switches to the aim PCam (shoulder pose + FOV), look stick ramps, release returns
##   D_shot     - dialogue/cinematic punch-ins activate the shot PCam, frame both actors, tween back, work while paused
##   E_wiring   - StoryDirector / StoryNpc / TutorialDirector dialogue + cutscene paths use the punch-in cameras
##   F_shake    - add_shake decays and offsets the Phantom camera pose without breaking following

static func make_runner(tree: SceneTree, host_node: Node) -> Variant:
	return CameraHarness.new(tree, host_node)


func _init() -> void:
	pass


class CameraHarness:
	extends RefCounted

	const FPS_EPS := 0.08

	var tree: SceneTree
	var scene: Node
	var checks := 0
	var fails := 0
	var exit_code := 0
	var _fail_lines: Array[String] = []

	func _init(p_tree: SceneTree, p_scene: Node) -> void:
		tree = p_tree
		scene = p_scene

	func _check(name: String, ok: bool, detail: String = "") -> void:
		checks += 1
		if ok:
			return
		fails += 1
		var line := name + (" :: " + detail if detail != "" else "")
		_fail_lines.append(line)
		print("FAIL  " + line)

	func _info(text: String) -> void:
		print("  info: " + text)

	func _frames(n: int) -> void:
		for i in n:
			await tree.process_frame

	func _wait(sec: float) -> void:
		await tree.create_timer(sec, true).timeout

	func _report() -> void:
		print("CAMERA_CHECK checks=%d fails=%d" % [checks, fails])
		for i in mini(_fail_lines.size(), 20):
			print("  FAIL: " + _fail_lines[i])
		exit_code = 0 if fails == 0 else 1

	func run_all() -> void:
		await _run()
		_report()

	func _run() -> void:
		var holder := Node3D.new()
		holder.name = "CameraCheckWorld"
		tree.root.add_child(holder)
		var target := Node3D.new()
		target.name = "Target"
		holder.add_child(target)
		var cam := FollowCamera.new()
		cam.name = "CheckCamera"
		holder.add_child(cam)
		cam.target = target
		cam.snap_to(target.global_position)
		await _frames(4)
		await _group_rig(cam)
		await _group_follow(cam, target)
		await _group_aim(cam, target)
		await _group_shot(cam, target, holder)
		await _group_wiring(cam, target, holder)
		await _group_shake(cam, target)
		holder.queue_free()
		await _frames(2)

	# -- A: Phantom Camera rig -------------------------------------------------

	func _group_rig(cam: FollowCamera) -> void:
		var host := cam.host_node()
		_check("camera builds a PhantomCameraHost child", host != null and is_instance_valid(host) and host is PhantomCameraHost and host.get_parent() == cam)
		var chase := cam.chase_pcam()
		var aim := cam.aim_pcam()
		var shot := cam.shot_pcam()
		_check("chase, aim and shot PhantomCamera3D nodes exist", chase is PhantomCamera3D and aim is PhantomCamera3D and shot is PhantomCamera3D)
		_check("gameplay camera is driven by Phantom Camera", cam.is_phantom_driven() and cam.active_pcam() == chase, "active=%s" % str(cam.active_pcam()))
		_check("chase PCam follows the target with offset and look offset", chase != null and chase.follow_mode == PhantomCamera3D.FollowMode.SIMPLE and chase.look_at_mode == PhantomCamera3D.LookAtMode.SIMPLE and chase.follow_target == cam.target and chase.look_at_target == cam.target and chase.follow_offset == cam.offset and chase.look_at_offset == cam.look_offset)
		_check("chase PCam uses a PhantomCameraTween and Camera3DResource FOV", chase != null and chase.tween_resource is PhantomCameraTween and absf(chase.fov - FollowCamera.TOPDOWN_FOV) < 0.01 and chase.priority == FollowCamera.CHASE_PRIORITY)
		_check("aim and shot PCams idle with priority 0", aim != null and shot != null and aim.priority == 0 and shot.priority == 0)
		_info("host=%s active=%s chase_fov=%.1f" % [str(host.name), str(cam.active_pcam().name if cam.active_pcam() != null else "none"), chase.fov if chase != null else -1.0])

	# -- B: chase follow + snap ------------------------------------------------

	func _group_follow(cam: FollowCamera, target: Node3D) -> void:
		await _wait(0.25)
		var want := target.global_position + cam.offset
		_check("snap_to places the camera at target + offset", cam.global_position.distance_to(want) < 0.25, "cam=%s want=%s" % [str(cam.global_position), str(want)])
		var look_want := target.global_position + cam.look_offset
		var fwd := -cam.global_transform.basis.z
		var to_look := (look_want - cam.global_position).normalized()
		_check("chase camera looks at target + look_offset", fwd.dot(to_look) > 0.98, "dot=%.3f" % fwd.dot(to_look))
		target.global_position = Vector3(7.0, 0.0, -4.0)
		await _wait(1.3)
		var moved_want := target.global_position + cam.offset
		_check("chase PCam follows a moved target (damped)", cam.global_position.distance_to(moved_want) < 0.35, "cam=%s want=%s dist=%.3f" % [str(cam.global_position), str(moved_want), cam.global_position.distance_to(moved_want)])
		cam.snap_to(target.global_position)
		await _frames(3)
		_check("snap_to after a move lands immediately", cam.global_position.distance_to(moved_want) < 0.2, "cam=%s want=%s" % [str(cam.global_position), str(moved_want)])
		target.global_position = Vector3.ZERO
		cam.snap_to(target.global_position)
		await _wait(0.2)

	# -- C: over-the-shoulder aim view -----------------------------------------

	func _group_aim(cam: FollowCamera, target: Node3D) -> void:
		var chase := cam.chase_pcam()
		var aim := cam.aim_pcam()
		# Give the kid a little facing as the aim camera swings behind it.
		cam.set_aiming(true, Vector3(0.0, 0.0, -1.0))
		await _wait(0.55)
		_check("holding B switches the active PhantomCamera to the aim PCam", cam.is_aiming_view() and cam.active_pcam() == aim, "active=%s" % str(cam.active_pcam()))
		_check("aim blend reaches full", cam.get_aim_blend() >= 0.99, "blend=%.3f" % cam.get_aim_blend())
		_check("aim PCam uses the aim FOV", absf(cam.fov - FollowCamera.AIM_FOV) < 0.6, "fov=%.2f" % cam.fov)
		var fwd := cam.get_aim_forward()
		var right := fwd.cross(Vector3.UP)
		var pivot := target.global_position + Vector3(0.0, 1.45, 0.0)
		var rel := cam.global_position - pivot
		_check("aim camera sits behind, above and over the shoulder", rel.dot(fwd) < -1.5 and rel.y > 0.2 and rel.dot(right) > 0.5, "rel=%s fwd=%s" % [str(rel), str(fwd)])
		var yaw0 := cam.get_aim_yaw()
		Input.action_press("dpad_right")
		await _wait(0.3)
		Input.action_release("dpad_right")
		await _frames(2)
		_check("look stick turns the Phantom Camera aim view", cam.get_aim_yaw() != yaw0 and cam.get_look_ramp() > 0.1, "yaw %.3f -> %.3f ramp %.2f" % [yaw0, cam.get_aim_yaw(), cam.get_look_ramp()])
		cam.set("_aim_pitch", 0.25)
		await _frames(3)
		var fwd_pitched := cam.get_aim_forward()
		_check("aim forward follows the pitch", fwd_pitched.y > 0.2, "y=%.3f" % fwd_pitched.y)
		_check("pitched aim PCam looks along the pitched direction", (-cam.global_transform.basis.z).dot(fwd_pitched) > 0.95, "dot=%.3f" % (-cam.global_transform.basis.z).dot(fwd_pitched))
		cam.set("_aim_pitch", 0.0)
		cam.set_aiming(false, Vector3(0.0, 0.0, -1.0))
		await _wait(0.55)
		_check("releasing B returns to the chase PhantomCamera", not cam.is_aiming_view() and cam.active_pcam() == chase, "active=%s" % str(cam.active_pcam()))
		_check("aim blend and FOV return to top-down", cam.get_aim_blend() <= 0.01 and absf(cam.fov - FollowCamera.TOPDOWN_FOV) < 0.6, "blend=%.3f fov=%.2f" % [cam.get_aim_blend(), cam.fov])

	# -- D: dialogue and cinematic punch-ins -----------------------------------

	func _make_actor(parent: Node3D, actor_name: String, pos: Vector3) -> Node3D:
		var actor := Node3D.new()
		actor.name = actor_name
		parent.add_child(actor)
		actor.global_position = pos
		return actor

	func _group_shot(cam: FollowCamera, target: Node3D, holder: Node3D) -> void:
		var chase := cam.chase_pcam()
		var shot := cam.shot_pcam()
		var speaker := _make_actor(holder, "Speaker", target.global_position + Vector3(2.2, 0.0, 0.6))
		var listener := _make_actor(holder, "Listener", target.global_position + Vector3(2.2, 0.0, -1.2))
		await _frames(2)
		var started := cam.begin_dialogue_shot(speaker, listener)
		_check("begin_dialogue_shot activates the shot PhantomCamera", started and cam.is_dialogue_shot_active() and shot.priority == FollowCamera.SHOT_PRIORITY)
		await _wait(0.65)
		_check("dialogue shot owns the active camera", cam.active_pcam() == shot, "active=%s" % str(cam.active_pcam()))
		var mid := (speaker.global_position + listener.global_position) * 0.5 + Vector3(0.0, FollowCamera.SHOT_HEIGHT, 0.0)
		var to_mid := (mid - cam.global_position).normalized()
		var fwd := -cam.global_transform.basis.z
		_check("dialogue shot camera looks at the characters", fwd.dot(to_mid) > 0.9, "dot=%.3f" % fwd.dot(to_mid))
		var a_front := fwd.dot((speaker.global_position + Vector3(0.0, 1.2, 0.0) - cam.global_position).normalized())
		var b_front := fwd.dot((listener.global_position + Vector3(0.0, 1.2, 0.0) - cam.global_position).normalized())
		_check("both characters are in front of the dialogue camera", a_front > 0.35 and b_front > 0.35, "a=%.2f b=%.2f" % [a_front, b_front])
		_check("dialogue shot punches in from the gameplay camera", cam.global_position.distance_to(target.global_position + cam.offset) > 3.0, "dist=%.2f" % cam.global_position.distance_to(target.global_position + cam.offset))
		_check("dialogue shot uses its cinematic FOV", absf(cam.fov - shot.fov) < 0.8, "fov=%.2f shot=%.2f" % [cam.fov, shot.fov])
		cam.end_dialogue_shot()
		_check("end_dialogue_shot releases the shot state at once", not cam.is_dialogue_shot_active() and not cam.is_shot_active() and shot.priority == 0)
		await _wait(0.6)
		_check("camera tweens back to the chase PCam after dialogue", cam.active_pcam() == chase, "active=%s" % str(cam.active_pcam()))

		# Single-actor close-up (e.g. a lone speaker) punches in too.
		var solo_ok := cam.begin_dialogue_shot(speaker)
		await _wait(0.55)
		var solo_front := (-cam.global_transform.basis.z).dot((speaker.global_position + Vector3(0.0, 1.2, 0.0) - cam.global_position).normalized())
		_check("single-speaker dialogue shot frames that actor", solo_ok and cam.active_pcam() == shot and solo_front > 0.85 and cam.shot_style() == "close_up", "front=%.2f style=%s" % [solo_front, cam.shot_style()])
		cam.end_dialogue_shot()
		await _wait(0.5)

		# Letterboxed cinematic shot (two shot / wide) and its end call.
		var cine_ok := cam.begin_cinematic_shot(speaker, listener, "two_shot")
		await _wait(0.5)
		_check("begin_cinematic_shot frames the two characters", cine_ok and cam.is_cinematic_shot_active() and cam.active_pcam() == shot)
		cam.end_cinematic_shot()
		await _wait(0.5)
		_check("end_cinematic_shot returns to gameplay", not cam.is_cinematic_shot_active() and cam.active_pcam() == chase)

		# The punch-in must still play while the tree is paused by a dialogue
		# balloon: the Phantom host and rig process always.
		tree.paused = true
		cam.begin_dialogue_shot(speaker, listener)
		await _wait(0.6)
		_check("dialogue shot tween completes while the tree is paused", cam.active_pcam() == shot and absf(cam.fov - shot.fov) < 0.8, "active=%s fov=%.2f" % [str(cam.active_pcam()), cam.fov])
		cam.end_dialogue_shot()
		tree.paused = false
		await _wait(0.55)
		_check("camera returns to gameplay after unpausing", cam.active_pcam() == chase)

		# punch_in alias.
		var punched := cam.punch_in(listener, speaker, 0.2)
		await _wait(0.45)
		_check("punch_in(actor, target, duration) activates a dialogue shot", punched and cam.is_dialogue_shot_active() and cam.active_pcam() == shot and cam.shot_focus() == listener)
		cam.end_shot()
		await _wait(0.5)
		_check("end_shot returns to the chase camera", cam.active_pcam() == chase and not cam.is_shot_active())

		# Pause-mode wiring of the rig nodes.
		_check("Phantom host and rig process while paused", cam.host_node().process_mode == Node.PROCESS_MODE_ALWAYS and cam.host_node().get_parent() == cam)
		speaker.queue_free()
		listener.queue_free()
		await _frames(2)

	# -- E: dialogue / cutscene wiring -----------------------------------------

	func _group_wiring(cam: FollowCamera, target: Node3D, holder: Node3D) -> void:
		var follow_src := FileAccess.get_file_as_string("res://scripts/camera_follow.gd")
		_check("camera_follow.gd builds PhantomCameraHost + PhantomCamera3D rig", follow_src.contains("PhantomCameraHost.new()") and follow_src.contains("PhantomCamera3D.new()") and follow_src.contains("ChasePhantomCamera") and follow_src.contains("AimPhantomCamera") and follow_src.contains("ShotPhantomCamera") and follow_src.contains("PhantomCameraTween.new()"))
		var story_src := FileAccess.get_file_as_string("res://scripts/story_director.gd")
		_check("StoryDirector punches in for witness talks and cinematics", story_src.contains("_camera.begin_dialogue_shot(") and story_src.contains("_camera.end_dialogue_shot()") and story_src.contains("_begin_cinematic_shot_for(cue)") and story_src.contains("_camera.begin_cinematic_shot(") and story_src.contains("_end_cinematic_shot()"))
		_check("StoryDirector frames witnesses with the kid and Santa two-shots", story_src.contains("_begin_dialogue_shot(npc, _player)") and story_src.contains("_camera.begin_cinematic_shot(_santa, _player if player_ok else null"))
		var tut_src := FileAccess.get_file_as_string("res://scripts/tutorial_director.gd")
		_check("TutorialDirector punches in on Coach Frost lines", tut_src.contains("cam.begin_dialogue_shot(_coach, _player") and tut_src.contains("cam.end_dialogue_shot()") and tut_src.contains("_coach_line_shot(token)"))
		var npc_src := FileAccess.get_file_as_string("res://scripts/npc.gd")
		_check("StoryNpc exposes begin_talk_shot / end_talk_shot on the camera", npc_src.contains("func begin_talk_shot") and npc_src.contains("func end_talk_shot") and npc_src.contains("cam.begin_dialogue_shot(self, listener)"))

		# Runtime StoryNpc punch-in with its speech bubble still visible.
		var npc := StoryNpc.new()
		npc.setup("Probe", 2, "", "", cam)
		holder.add_child(npc)
		npc.global_position = target.global_position + Vector3(2.4, 0.0, 0.4)
		await _frames(2)
		var npc_started := npc.begin_talk_shot(target)
		await _wait(0.55)
		var shot_active := cam.is_dialogue_shot_active() and cam.active_pcam() == cam.shot_pcam() and cam.shot_focus() == npc
		_check("StoryNpc.begin_talk_shot punches in on the NPC and the kid", npc_started and shot_active and npc.is_talk_shot_active())
		npc.set_speech("Clue [input_button_a]", 0.0)
		await _frames(3)
		_check("NPC speech bubble stays visible during the punch-in", npc.speech_visible() and npc.speech_text().contains("[img"))
		npc.end_talk_shot()
		await _wait(0.55)
		_check("StoryNpc.end_talk_shot returns to gameplay", not cam.is_dialogue_shot_active() and cam.active_pcam() == cam.chase_pcam())
		npc.queue_free()
		await _frames(2)

		# Runtime StoryDirector._run_cinematic with the real Dialogue Manager
		# balloon: the camera punches in while the balloon is open (paused tree)
		# and returns to gameplay after Start/END.
		# StoryDirector._player is typed Player, so use a real kid pawn.
		var story_player := Player.new()
		story_player.name = "StoryKid"
		holder.add_child(story_player)
		story_player.global_position = target.global_position + Vector3(3.4, 0.0, 0.2)
		story_player.set_active(false)
		await _frames(3)
		var story := StoryDirector.new()
		story.name = "CameraCheckStory"
		story.process_mode = Node.PROCESS_MODE_ALWAYS
		holder.add_child(story)
		var overlay := CinematicOverlay.new()
		story.add_child(overlay)
		story.set("_overlay", overlay)
		story.set("_camera", cam)
		story.set("_player", story_player)
		story.set("_dialogue", load("res://dialogues/story.dialogue") as DialogueResource)
		story.set("_main", holder)
		story.set("_hud", null)
		story.call("_run_cinematic", ["intro"], "THE STOLEN CHARITY FUND")
		var balloon_seen := await _wait_until(func() -> bool: return story.get("_active_balloon") != null, 3.0)
		_check("StoryDirector._run_cinematic opens the intro balloon", balloon_seen)
		await _wait(0.5)
		_check("cinematic punches the Phantom Camera in while the balloon is open", cam.is_cinematic_shot_active() and cam.active_pcam() == cam.shot_pcam() and story.cinematic_active, "active=%s" % str(cam.active_pcam()))
		var balloon := story.get("_active_balloon") as Node
		if balloon != null:
			balloon.call("skip_to_end")
		var cine_done := await _wait_until(func() -> bool: return not bool(story.get("cinematic_active")), 3.0)
		_check("skipping the cinematic ends the shot and hides the overlay", cine_done and not cam.is_cinematic_shot_active() and not overlay.is_showing())
		await _wait(0.55)
		_check("camera returns to the chase PCam after the cinematic", cam.active_pcam() == cam.chase_pcam(), "active=%s" % str(cam.active_pcam()))
		story.queue_free()
		story_player.queue_free()
		await _frames(2)

	# -- F: shake ----------------------------------------------------------------

	func _group_shake(cam: FollowCamera, target: Node3D) -> void:
		cam.snap_to(target.global_position)
		await _wait(0.3)
		cam.add_shake(0.6)
		await _frames(2)
		_check("add_shake adds camera trauma", cam.shake_amount() > 0.3, "trauma=%.2f" % cam.shake_amount())
		var saw_offset := false
		for i in 6:
			await _frames(1)
			var base := target.global_position + cam.offset
			if cam.global_position.distance_to(base) > 0.02 and cam.global_position.distance_to(base) < 1.0:
				saw_offset = true
		_check("shake offsets the Phantom Camera pose", saw_offset)
		await _wait(0.9)
		_check("shake trauma decays back to rest", cam.shake_amount() <= 0.01, "trauma=%.3f" % cam.shake_amount())

	func _wait_until(pred: Callable, timeout: float) -> bool:
		var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
		while Time.get_ticks_msec() < deadline:
			if bool(pred.call()):
				return true
			await tree.process_frame
		return bool(pred.call())
