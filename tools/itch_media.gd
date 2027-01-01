extends Node
## Itch.io media capture for Snowball Street: 1920x1080 screenshots and a
## scripted trailer played by the real game.
##
## Run on a 1920x1080 display (or under gamescope for a clean 1920x1080 output):
##   godot --path . res://tools/itch_media.tscn -- --mode=shots --out=/abs/folder
##   godot --path . --write-movie /tmp/trailer.avi --fixed-fps 60 \
##       res://tools/itch_media.tscn -- --mode=trailer
##   godot --path . res://tools/itch_media.tscn -- --mode=trailer
## (the last line previews the trailer in real time; no movie file is written)
##
## Options after "--":
##   --mode=shots|trailer    shots: stage scenes and save PNGs; trailer: play the trailer
##   --out=DIR               screenshot folder (shots mode; default user://itch_media_shots,
##                           which shots mode cleans before writing)
##   --replays-dir=DIR       temp folder for the replay made during the run
##   --highlights-dir=DIR    temp folder for rendered highlights
##   --session-file=FILE     the host writes its WebRTC session ID here so
##                           tools/itch_guest.tscn can join the lobby
##
## The driver node lives under /root so scene changes do not free it.
## Frame markers ("ITCH MEDIA MARK <name> frame=N") let the post-processing
## script cut the trailer at exact points. tools/make_itch_media.sh runs this
## tool, the guest helper, ffmpeg and tools/itch_post.py to build the itch
## folder.

func _ready() -> void:
	var driver := Showcase.new()
	driver.name = "ItchShowcaseDriver"
	get_tree().root.add_child.call_deferred(driver)


## Full-screen card background: navy gradient, falling snow and three snow hills.
## Drawn directly so the title and end cards need no image files.
class CardBackdrop extends Control:
	var t := 0.0

	func _process(delta: float) -> void:
		if visible:
			t += delta
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		draw_polygon(
			PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color("0b1a3d"), Color("173a78"), Color("2f63b4"), Color("11285a")])
		)
		for i in 6:
			draw_circle(Vector2(w * 0.80, h * 0.18), 330.0 - i * 44.0, Color(1, 1, 1, 0.022))
		for i in 95:
			var sx := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
			var sy := fposmod(sin(float(i) * 78.233) * 12543.123, 1.0)
			var spin := fposmod(sin(float(i) * 3.71) * 913.7, 1.0)
			var px := fposmod(sx * w + sin(t * 0.6 + float(i) * 1.7) * 16.0, w)
			var py := fposmod((sy + t * (0.035 + spin * 0.05)) * (h + 30.0), h + 30.0) - 15.0
			var rr := 1.6 + spin * 3.0
			draw_circle(Vector2(px, py), rr, Color(1, 1, 1, 0.28 + 0.34 * sx))
		# Crest heights stay above the bottom edge so each hill is a simple polygon.
		_hill(w, h * 0.755, 32.0, 1.1, 0.4, Color("bcd8f7"))
		_hill(w, h * 0.84, 38.0, 1.5, 2.3, Color("dcecff"))
		_hill(w, h * 0.895, 40.0, 0.9, 4.1, Color("f8fbff"))

	func _hill(w: float, base_y: float, amp: float, freq: float, phase: float, color: Color) -> void:
		var pts := PackedVector2Array()
		var steps := 48
		pts.append(Vector2(0.0, size.y))
		for i in steps + 1:
			var x := w * float(i) / float(steps)
			var u := x / w
			var y := base_y + sin(u * TAU * freq + phase) * amp + sin(u * TAU * freq * 2.3 + phase * 1.7) * amp * 0.32
			pts.append(Vector2(x, minf(y, size.y - 4.0)))
		pts.append(Vector2(w, size.y))
		draw_colored_polygon(pts, color)


class Showcase extends Node:
	const MENU_SCENE := "res://scenes/menus/main_menu.tscn"
	const OPENING_SCENE := "res://menuExamples/scenes/opening/opening.tscn"
	const RIVAL_NAME := "F1dg3t"
	const WINDOW_SIZE := Vector2i(1920, 1080)

	var mode := "shots"
	var out_dir := ""
	var replay_dir := "/tmp/snowball_itch_media/replays"
	var highlights_dir := "/tmp/snowball_itch_media/highlights"
	var session_file := "/tmp/snowball_itch_media/session.txt"

	var _elapsed := 0.0
	var _fails := 0
	var _held: Dictionary = {}
	var _trailer := false
	var _saved_path := ""
	var _guest_pid := -1

	# Trailer overlay (cards, captions, fade) and music.
	var _ui_root: Control
	var _card: Control
	var _title_group: Control
	var _end_group: Control
	var _caption_holder: CenterContainer
	var _caption_panel: PanelContainer
	var _caption_label: Label
	var _caption_token := 0
	var _caption_tw: Tween
	var _fade: ColorRect
	var _music: AudioStreamPlayer

	# Fly-camera orbit used for the viewer chapter.
	var _fly_orbit := false
	var _fly_pb: ReplayPlayback = null
	var _fly_start := 0.0
	var _fly_angle0 := 0.0
	var _fly_radius0 := 14.0
	var _fly_height0 := 12.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--mode="):
				mode = arg.substr("--mode=".length())
			elif arg.begins_with("--out="):
				out_dir = arg.substr("--out=".length())
			elif arg.begins_with("--replays-dir="):
				replay_dir = arg.substr("--replays-dir=".length())
			elif arg.begins_with("--highlights-dir="):
				highlights_dir = arg.substr("--highlights-dir=".length())
			elif arg.begins_with("--session-file="):
				session_file = arg.substr("--session-file=".length())
		_trailer = mode == "trailer"
		if out_dir == "":
			# Never default to the curated res://itch/screenshots folder: shots
			# mode cleans its output folder before it writes.
			out_dir = ProjectSettings.globalize_path("user://itch_media_shots")
		ReplayStore.dir_override = replay_dir
		ReplayStore.highlights_dir_override = highlights_dir
		DirAccess.make_dir_recursive_absolute(replay_dir)
		DirAccess.make_dir_recursive_absolute(highlights_dir)
		_clean_dir(replay_dir)
		_clean_dir(highlights_dir)
		if session_file != "" and FileAccess.file_exists(session_file):
			DirAccess.remove_absolute(session_file)
		if _trailer:
			_build_trailer_ui()
			_fade.color.a = 1.0
			_show_card("title")
		_run.call_deferred()

	func _process(delta: float) -> void:
		_elapsed += delta
		if not _fly_orbit or _fly_pb == null or not is_instance_valid(_fly_pb):
			return
		var ft := _elapsed - _fly_start
		var k := clampf(ft / 2.4, 0.0, 1.0)
		var ang := _fly_angle0 + ft * 0.35
		var radius := lerpf(_fly_radius0, 12.0, k)
		var height := lerpf(_fly_height0, 10.0, k)
		var focus := _fly_pb.focus_position() + Vector3(0.0, 0.9, 0.0)
		var pos := Vector3(focus.x + sin(ang) * radius, height, focus.z + cos(ang) * radius)
		var dir := focus - pos
		var yaw := atan2(-dir.x, -dir.z)
		var pitch := asin(clampf(dir.normalized().y, -0.98, 0.98))
		_fly_pb.set("fly_pos", pos)
		_fly_pb.set("fly_yaw", yaw)
		_fly_pb.set("fly_pitch", pitch)

	# -- Helpers ---------------------------------------------------------------

	func _fail(message: String) -> void:
		_fails += 1
		printerr("ITCH MEDIA FAIL: ", message)

	func _mark(name: String) -> void:
		print("ITCH MEDIA MARK ", name, " frame=", Engine.get_process_frames(), " t=%.2f" % _elapsed)

	func _clean_dir(dir: String) -> void:
		DirAccess.make_dir_recursive_absolute(dir)
		var d := DirAccess.open(dir)
		if d == null:
			return
		for f in d.get_files():
			d.remove(f)

	func _frames(count: int) -> void:
		for i in count:
			await get_tree().process_frame

	func _wait(seconds: float) -> void:
		if seconds <= 0.0:
			await get_tree().process_frame
			return
		await get_tree().create_timer(seconds, true).timeout

	func _wait_scene(scene_name: String, timeout: float = 14.0) -> Node:
		var deadline := _elapsed + timeout
		while _elapsed < deadline:
			var cs := get_tree().current_scene
			if cs != null and cs.name == scene_name and not get_tree().paused:
				return cs
			await get_tree().process_frame
		return get_tree().current_scene

	func _wait_new_scene(old_id: int, scene_name: String, timeout: float = 14.0) -> Node:
		var deadline := _elapsed + timeout
		while _elapsed < deadline:
			var cs := get_tree().current_scene
			if cs != null and cs.get_instance_id() != old_id and cs.name == scene_name and not get_tree().paused:
				return cs
			await get_tree().process_frame
		return get_tree().current_scene

	func _wait_until(cond: Callable, timeout: float = 14.0) -> bool:
		var deadline := _elapsed + timeout
		while _elapsed < deadline:
			if bool(cond.call()):
				return true
			await get_tree().process_frame
		return bool(cond.call())

	func _shot(shot_name: String) -> void:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(out_dir)
		var path := out_dir.path_join(shot_name + ".png")
		var err := img.save_png(path)
		print("ITCH MEDIA shot ", path, " size=", img.get_size(), " err=", err, " win=", get_window().size, "/", get_window().mode, " vp=", get_viewport().get_visible_rect().size, " t=%.2f" % _elapsed)
		if err != OK:
			_fail("could not save " + path)
		if img.get_size() != WINDOW_SIZE:
			_fail("screenshot %s is %s, expected %s" % [shot_name, str(img.get_size()), str(WINDOW_SIZE)])

	func _tap_key(keycode: Key) -> void:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.08)
		var up := InputEventKey.new()
		up.physical_keycode = keycode
		up.keycode = keycode
		up.pressed = false
		Input.parse_input_event(up)
		await _wait(0.25)

	func _press(action: String, pressed: bool) -> void:
		if bool(_held.get(action, false)) == pressed:
			return
		_held[action] = pressed
		if pressed:
			Input.action_press(action)
		else:
			Input.action_release(action)

	func _release_all() -> void:
		for action: Variant in _held.keys():
			if bool(_held[action]):
				Input.action_release(str(action))
				_held[action] = false

	func _stop_scene_music(scene: Node) -> void:
		if scene == null:
			return
		for player_name: String in ["BackgroundMusicPlayer", "MenuMusic"]:
			var player := scene.find_child(player_name, true, false) as AudioStreamPlayer
			if player != null:
				player.stop()

	func _flat_dir(v: Vector3) -> Vector3:
		var f := Vector3(v.x, 0.0, v.z)
		return f.normalized() if f.length() > 0.01 else Vector3(0.0, 0.0, -1.0)

	func _spawn_rival(main: Node, pos: Vector3, lane_bounds: bool = false) -> void:
		pos.y = 0.0
		main.call("_add_enemy", pos, lane_bounds)

	func _enemies_alive(main: Node) -> int:
		var count := 0
		for e_variant: Variant in main.get("enemies"):
			var enemy := e_variant as Enemy
			if enemy != null and is_instance_valid(enemy) and not enemy.is_knocked_out():
				count += 1
		return count

	func _nearest_enemy(main: Node, pos: Vector3) -> Enemy:
		var best: Enemy = null
		var best_d := 1.0e9
		for e_variant: Variant in main.get("enemies"):
			var enemy := e_variant as Enemy
			if enemy == null or not is_instance_valid(enemy) or enemy.is_knocked_out():
				continue
			var d := Vector2(enemy.global_position.x - pos.x, enemy.global_position.z - pos.z).length()
			if d < best_d:
				best_d = d
				best = enemy
		return best

	## Aim pitch that lands an aimed throw (speed 18, gravity 9.8) at torso height.
	func _pitch_for_dist(dist: float, hand_y: float) -> float:
		var best_p := 0.0
		var best_e := 1.0e9
		var v := Player.AIMED_THROW_SPEED
		for k in 28:
			var pitch := float(k) * 0.02
			var y_at: float = hand_y + dist * tan(pitch) - 0.5 * Snowball.GRAVITY * pow(dist / (v * cos(pitch)), 2.0)
			var err := absf(y_at - 0.95)
			if err < best_e:
				best_e = err
				best_p = pitch
		return best_p

	## Hold B, turn the aim camera onto the nearest rival kid with D-pad inputs,
	## then release B to throw. Optionally saves a screenshot while aiming.
	func _aim_and_throw(main: Node, max_aim: float, take_shot: bool, shot_name: String) -> void:
		var player := main.get("player") as Player
		var cam := main.get("camera") as FollowCamera
		if player == null or cam == null:
			return
		_press("button_b", true)
		var t := 0.0
		var aligned := 0.0
		var shot_done := false
		await get_tree().physics_frame
		while t < max_aim:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			_press("dpad_left", false)
			_press("dpad_right", false)
			_press("dpad_up", false)
			_press("dpad_down", false)
			var target := _nearest_enemy(main, player.global_position)
			if target == null:
				break
			var to := target.global_position - player.global_position
			to.y = 0.0
			var dist := to.length()
			var yaw_err := 0.0
			if dist > 0.2:
				var want_yaw := atan2(-to.x, -to.z)
				yaw_err = wrapf(want_yaw - cam.get_aim_yaw(), -PI, PI)
				if yaw_err < -0.03:
					_press("dpad_right", true)
				elif yaw_err > 0.03:
					_press("dpad_left", true)
			var want_pitch := _pitch_for_dist(dist, player.hand_position().y)
			var pitch_err := want_pitch - cam.get_aim_pitch()
			if pitch_err > 0.025:
				_press("dpad_up", true)
			elif pitch_err < -0.025:
				_press("dpad_down", true)
			if absf(yaw_err) < 0.07 and absf(pitch_err) < 0.06:
				aligned += dt
			else:
				aligned = 0.0
			if take_shot and not shot_done and aligned >= 0.12 and t > 0.4:
				await _shot(shot_name)
				shot_done = true
			if aligned >= 0.24 or t >= max_aim:
				break
		_press("dpad_left", false)
		_press("dpad_right", false)
		_press("dpad_up", false)
		_press("dpad_down", false)
		await _wait(0.03)
		_press("button_b", false)
		await _wait(0.05)

	# -- Trailer overlay -------------------------------------------------------

	func _build_trailer_ui() -> void:
		var layer := CanvasLayer.new()
		layer.name = "TrailerUi"
		layer.layer = 120
		add_child(layer)
		_ui_root = Control.new()
		_ui_root.name = "Root"
		_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_ui_root)
		_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		# Caption pill.
		_caption_holder = CenterContainer.new()
		_caption_holder.name = "CaptionHolder"
		_caption_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_caption_holder.anchor_left = 0.0
		_caption_holder.anchor_right = 1.0
		_caption_holder.anchor_top = 1.0
		_caption_holder.anchor_bottom = 1.0
		_caption_holder.offset_top = -112.0
		_caption_holder.offset_bottom = -60.0
		_caption_holder.visible = false
		_ui_root.add_child(_caption_holder)
		_caption_panel = PanelContainer.new()
		_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_caption_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(Color(0.04, 0.09, 0.22, 0.86), Color(0.62, 0.85, 1.0, 0.72), 2, 18, 6))
		_caption_holder.add_child(_caption_panel)
		var cap_margin := MarginContainer.new()
		cap_margin.add_theme_constant_override("margin_left", 26)
		cap_margin.add_theme_constant_override("margin_right", 26)
		cap_margin.add_theme_constant_override("margin_top", 7)
		cap_margin.add_theme_constant_override("margin_bottom", 9)
		_caption_panel.add_child(cap_margin)
		_caption_label = MenuStyle.label("", 25, MenuStyle.WHITE, MenuStyle.NAVY, 7, HORIZONTAL_ALIGNMENT_CENTER)
		cap_margin.add_child(_caption_label)

		# Card (title and end).
		_card = Control.new()
		_card.name = "Card"
		_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.visible = false
		_ui_root.add_child(_card)
		_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var backdrop := CardBackdrop.new()
		backdrop.name = "Backdrop"
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(backdrop)
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		# Title card.
		_title_group = Control.new()
		_title_group.name = "TitleGroup"
		_title_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(_title_group)
		_title_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var t_title := MenuStyle.label("SNOWBALL\nSTREET", 112, MenuStyle.WHITE, MenuStyle.NAVY, 24, HORIZONTAL_ALIGNMENT_CENTER)
		t_title.add_theme_constant_override("line_spacing", -30)
		_title_group.add_child(t_title)
		t_title.anchor_left = 0.0
		t_title.anchor_right = 1.0
		t_title.offset_top = 56.0
		t_title.offset_bottom = 356.0
		var t_sub := MenuStyle.label("Malicious Compliance Covered in Snow", 40, MenuStyle.SUNNY, MenuStyle.NAVY, 10, HORIZONTAL_ALIGNMENT_CENTER)
		_title_group.add_child(t_sub)
		t_sub.anchor_left = 0.0
		t_sub.anchor_right = 1.0
		t_sub.offset_top = 344.0
		t_sub.offset_bottom = 410.0
		var t_tag := MenuStyle.label("A small 3D snowball fight for 1 to 8 players", 25, MenuStyle.WHITE, MenuStyle.NAVY, 6, HORIZONTAL_ALIGNMENT_CENTER)
		_title_group.add_child(t_tag)
		t_tag.anchor_left = 0.0
		t_tag.anchor_right = 1.0
		t_tag.offset_top = 422.0
		t_tag.offset_bottom = 456.0
		var t_chips := MenuStyle.label("SOLO  •  ONLINE 2–8  •  REPLAYS  •  MODS", 20, MenuStyle.ICE, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
		_title_group.add_child(t_chips)
		t_chips.anchor_left = 0.0
		t_chips.anchor_right = 1.0
		t_chips.offset_top = 466.0
		t_chips.offset_bottom = 494.0

		# End card.
		_end_group = Control.new()
		_end_group.name = "EndGroup"
		_end_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(_end_group)
		_end_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var logo := TextureRect.new()
		logo.name = "F1dg3tLogo"
		logo.texture = load("res://F1dg3t.png") as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_end_group.add_child(logo)
		logo.anchor_left = 0.5
		logo.anchor_right = 0.5
		logo.offset_left = -74.0
		logo.offset_right = 74.0
		logo.offset_top = 30.0
		logo.offset_bottom = 178.0
		var e_title := MenuStyle.label("SNOWBALL STREET", 86, MenuStyle.WHITE, MenuStyle.NAVY, 18, HORIZONTAL_ALIGNMENT_CENTER)
		_end_group.add_child(e_title)
		e_title.anchor_left = 0.0
		e_title.anchor_right = 1.0
		e_title.offset_top = 172.0
		e_title.offset_bottom = 272.0
		var e_sub := MenuStyle.label("Malicious Compliance Covered in Snow", 34, MenuStyle.SUNNY, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
		_end_group.add_child(e_sub)
		e_sub.anchor_left = 0.0
		e_sub.anchor_right = 1.0
		e_sub.offset_top = 264.0
		e_sub.offset_bottom = 318.0
		var cta_center := CenterContainer.new()
		cta_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_end_group.add_child(cta_center)
		cta_center.anchor_left = 0.0
		cta_center.anchor_right = 1.0
		cta_center.offset_top = 336.0
		cta_center.offset_bottom = 396.0
		var cta_panel := PanelContainer.new()
		cta_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(MenuStyle.SUNNY, MenuStyle.WHITE, 3, 24, 10))
		cta_center.add_child(cta_panel)
		var cta_margin := MarginContainer.new()
		cta_margin.add_theme_constant_override("margin_left", 30)
		cta_margin.add_theme_constant_override("margin_right", 30)
		cta_margin.add_theme_constant_override("margin_top", 7)
		cta_margin.add_theme_constant_override("margin_bottom", 9)
		cta_panel.add_child(cta_margin)
		var cta_label := MenuStyle.label("PLAY FREE ON ITCH.IO", 27, MenuStyle.NAVY, MenuStyle.NAVY, 0, HORIZONTAL_ALIGNMENT_CENTER)
		cta_margin.add_child(cta_label)
		var e_plat := MenuStyle.label("WINDOWS  •  MACOS  •  LINUX  •  WEB BROWSER", 20, MenuStyle.SOFT, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
		_end_group.add_child(e_plat)
		e_plat.anchor_left = 0.0
		e_plat.anchor_right = 1.0
		e_plat.offset_top = 410.0
		e_plat.offset_bottom = 438.0
		var e_credit := MenuStyle.label("MADE BY F1DG3T  •  GODOT 4.8  •  FULLY AI-MADE", 17, MenuStyle.ICE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER)
		_end_group.add_child(e_credit)
		e_credit.anchor_left = 0.0
		e_credit.anchor_right = 1.0
		e_credit.offset_top = 444.0
		e_credit.offset_bottom = 468.0

		# Fade overlay on top of everything.
		_fade = ColorRect.new()
		_fade.name = "Fade"
		_fade.color = Color(0.02, 0.05, 0.12, 0.0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_root.add_child(_fade)
		_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _show_card(kind: String) -> void:
		if _card == null:
			return
		_title_group.visible = kind == "title"
		_end_group.visible = kind == "end"
		_card.visible = true

	func _hide_card() -> void:
		if _card != null:
			_card.visible = false

	func _fade_to(target: float, seconds: float) -> void:
		if _fade == null:
			return
		var tw := create_tween()
		tw.tween_property(_fade, "color:a", target, maxf(0.02, seconds))
		await tw.finished

	func _show_caption(text: String, seconds: float, placement: String = "bottom") -> void:
		if not _trailer or _caption_holder == null:
			return
		_caption_token += 1
		var token := _caption_token
		_caption_label.text = text
		if placement == "bottom":
			_caption_holder.anchor_top = 1.0
			_caption_holder.anchor_bottom = 1.0
			_caption_holder.offset_top = -112.0
			_caption_holder.offset_bottom = -60.0
		else:
			var y := 140.0 if placement == "top" else 22.0
			_caption_holder.anchor_top = 0.0
			_caption_holder.anchor_bottom = 0.0
			_caption_holder.offset_top = y
			_caption_holder.offset_bottom = y + 52.0
		_caption_holder.visible = true
		if _caption_tw != null and _caption_tw.is_valid():
			_caption_tw.kill()
		_caption_panel.modulate.a = 0.0
		_caption_tw = create_tween()
		_caption_tw.tween_property(_caption_panel, "modulate:a", 1.0, 0.18)
		await get_tree().create_timer(maxf(0.08, seconds - 0.32), true).timeout
		if token != _caption_token:
			return
		_caption_tw = create_tween()
		_caption_tw.tween_property(_caption_panel, "modulate:a", 0.0, 0.22)
		await _caption_tw.finished
		if token == _caption_token:
			_caption_holder.visible = false

	# -- Entry -----------------------------------------------------------------

	func _run() -> void:
		get_window().size_changed.connect(func() -> void: print("ITCH MEDIA size_changed win=", get_window().size, " mode=", get_window().mode, " t=%.2f" % _elapsed))
		await _ready_fullscreen()
		Game.set_username(RIVAL_NAME)
		Game.mode = Game.Mode.SOLO
		if _trailer:
			_music = AudioStreamPlayer.new()
			_music.name = "TrailerMusic"
			_music.stream = GameAudio.make_menu_music()
			_music.volume_db = -11.0
			_music.bus = "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"
			add_child(_music)
			await _trailer_run()
		else:
			_clean_dir(out_dir)
			await _shots_run()
		_finish()

	func _ready_fullscreen() -> void:
		var w := get_window()
		await _frames(6)
		if w.mode != Window.MODE_FULLSCREEN and w.mode != Window.MODE_EXCLUSIVE_FULLSCREEN:
			w.mode = Window.MODE_FULLSCREEN
			await _frames(12)
		print("ITCH MEDIA window=", w.size, " mode=", w.mode, " canvas=", get_viewport().get_visible_rect().size, " image=", get_viewport().get_texture().get_image().get_size())

	## Keep the frame at 1920x1080. The opening scene's StartUp node re-applies
	## the saved video settings when it loads (a fresh window is tiled to
	## 960x540 by KWin, which the game saves as its resolution), so the frame
	## can drop back to 960x540 after the opening scene loads.
	func _ensure_fullscreen() -> void:
		var w := get_window()
		for attempt in 3:
			if get_viewport().get_texture().get_image().get_size() == WINDOW_SIZE:
				break
			w.mode = Window.MODE_FULLSCREEN
			for i in 30:
				await get_tree().process_frame
				if get_viewport().get_texture().get_image().get_size() == WINDOW_SIZE:
					break
		print("ITCH MEDIA fullscreen check window=", w.size, " mode=", w.mode, " image=", get_viewport().get_texture().get_image().get_size())

	func _finish() -> void:
		_release_all()
		Net.leave_game()
		await get_tree().create_timer(0.2, true).timeout
		if _guest_pid > 0:
			OS.kill(_guest_pid)
		if _fails > 0:
			printerr("ITCH MEDIA finished with %d problem(s)" % _fails)
		print("ITCH MEDIA done fails=", _fails)
		get_tree().quit(0 if _fails == 0 else 1)

	# -- Screenshots run -------------------------------------------------------

	## Load the opening intro into the tree as the current scene. The template's
	## StartUp node re-applies the saved video settings when it loads and forces
	## exclusive fullscreen, which drops this X11 session to 960x540, so it is
	## removed before the scene enters the tree.
	func _load_opening() -> Node:
		var packed := load(OPENING_SCENE) as PackedScene
		if packed == null:
			return null
		var opening := packed.instantiate()
		var startup := opening.get_node_or_null("StartUp")
		if startup != null:
			opening.remove_child(startup)
			startup.free()
		var old := get_tree().current_scene
		get_tree().root.add_child(opening)
		get_tree().current_scene = opening
		if old != null and old != opening:
			old.queue_free()
		return opening

	func _shots_run() -> void:
		_mark("shots_begin")
		# Opening intro: stop on the F1dg3t splash.
		var opening := _load_opening()
		if opening != null and opening.name == "Opening":
			await _ensure_fullscreen()
			await _wait(0.8)
			# Skip the Godot and WebRTC logos: advance until the third image
			# (the F1dg3t splash) is the one on screen.
			var guard := 0
			while int(opening.get("next_image_index")) < 3 and guard < 5:
				opening.call("_show_next_image", false)
				guard += 1
				await _frames(2)
			await _wait(0.4)
			await _shot("opening_f1dg3t")
			await _tap_key(KEY_ENTER)
		else:
			_fail("opening scene did not load")
		var menu := await _wait_scene("MainMenu", 12.0)
		if menu == null or menu.name != "MainMenu":
			_fail("main menu did not load")
			return
		await _wait(0.9)
		menu.call("intro_done")
		await _wait(0.6)
		await _shot("main_menu")

		# Map picker: switch from Tutorial to Infinite Dungeon on Snowball Street.
		var picker := await _open_picker(menu, 1, "12345")
		if picker == null:
			return
		await _wait(0.25)
		await _shot("map_picker")

		# Tutorial level on the Training Yard.
		await _tutorial_run("", true)

		# Back to the menu, then Infinite Dungeon on Snowball Street from the picker.
		Game.goto_menu()
		menu = await _wait_scene("MainMenu", 12.0)
		if menu == null or menu.name != "MainMenu":
			_fail("main menu did not load after the tutorial")
			return
		await _wait(0.85)
		menu.call("intro_done")
		await _wait(0.4)
		picker = await _open_picker(menu, 1, "12345")
		if picker == null:
			return
		await _wait(0.25)
		var card := picker.find_child("Card_street", true, false) as Button
		if card == null:
			_fail("street card missing")
			return
		card.pressed.emit()
		await _wait(0.4)
		var main := await _wait_scene("Main", 14.0)
		if main == null or main.name != "Main":
			_fail("infinite dungeon did not load")
			return
		await _wait(2.4)
		await _play_dungeon_actions(main, true)
		await _mall_shot_capture(main, true)

		# Replays and the Play of the Game recap are multiplayer-only: record
		# and win a one-player FFA match on Snowball Street to get both.
		_saved_path = await _mp_recap_capture(true)
		if _saved_path == "":
			_fail("the multiplayer recap match did not save a replay")

		# Replays menu with this match's replay.
		Game.goto_menu()
		menu = await _wait_scene("MainMenu", 12.0)
		if menu == null or menu.name != "MainMenu":
			_fail("main menu did not load after the recap match")
			return
		await _wait(0.85)
		menu.call("intro_done")
		await _wait(0.4)
		var replays_btn := menu.find_child("ReplaysButton", true, false) as Button
		if replays_btn != null:
			replays_btn.pressed.emit()
		await _wait(0.75)
		var rm := menu.get("sub_menu") as ReplaysMenu
		if rm != null and _saved_path != "":
			rm.select_path(_saved_path)
			await _wait(0.5)
		await _shot("replays_menu")

		# Replay viewer: highlight playback, fly camera, render options.
		if _saved_path != "":
			Game.goto_replay_viewer(_saved_path)
			var viewer := await _wait_scene("ReplayViewer", 12.0)
			if viewer != null and viewer.name == "ReplayViewer":
				await _wait(0.9)
				viewer.call("_set_playing", true)
				await _wait(1.5)
				await _shot("replay_viewer")
				_start_fly_orbit(viewer)
				await _wait(1.7)
				await _shot("replay_viewer_fly")
				_fly_orbit = false
				viewer.call("_set_cam_mode", 0, true)
				await _wait(0.35)
				viewer.set("_toast_time", 0.0)
				var toast := viewer.get("_toast_label") as Label
				if toast != null:
					toast.modulate.a = 0.0
				viewer.call("_open_render_modal")
				await _wait(0.5)
				await _shot("render_clip_options")
				viewer.call("_close_render_modal")
				await _wait(0.2)
			else:
				_fail("replay viewer did not load")

		# Multiplayer setup + two-player lobby.
		Game.goto_multiplayer_menu()
		var mp := await _wait_scene("MultiplayerMenu", 8.0)
		if mp != null and mp.name == "MultiplayerMenu":
			await _wait(0.9)
			await _shot("multiplayer_setup")
			await _host_lobby(true)
		else:
			_fail("multiplayer menu did not load")

		# Santa Hunt story intro, then Festival Plaza Infinite Run.
		await _santa_hunt_capture(true, "")
		await _solo_run("plaza", "infinite", "", true)

		# Mobile touch controls over park gameplay.
		MobileControls.force_for_tests = true
		var old_id := 0
		var cur := get_tree().current_scene
		if cur != null:
			old_id = cur.get_instance_id()
		Game.start_solo("park", "infinite")
		var park := await _wait_new_scene(old_id, "Main", 14.0)
		if park != null and park.name == "Main" and park.get_instance_id() != old_id:
			await _wait(1.6)
			await _shot("mobile_touch_controls")
			var mc := park.get("_mobile_controls") as MobileControls
			if mc != null:
				mc.queue_free()
				park.set("_mobile_controls", null)
		else:
			_fail("park solo did not load for the mobile shot")
		MobileControls.force_for_tests = false
		_mark("shots_end")

	# -- Trailer run -----------------------------------------------------------

	func _trailer_run() -> void:
		_mark("trailer_begin")
		_mark("title_start")
		_music.play()
		await _fade_to(0.0, 0.45)
		await _wait(2.75)
		_mark("title_end")
		await _fade_to(1.0, 0.35)
		_hide_card()

		# Main menu over the live AI snowball fight.
		get_tree().change_scene_to_file(MENU_SCENE)
		var menu := await _wait_scene("MainMenu", 12.0)
		if menu == null or menu.name != "MainMenu":
			_fail("main menu did not load in the trailer")
			return
		_stop_scene_music(menu)
		await _wait(1.05)
		menu.call("intro_done")
		_mark("menu_start")
		await _fade_to(0.0, 0.4)
		await _wait(3.0)
		_mark("menu_end")

		# Map picker -> Infinite Dungeon on Snowball Street.
		var picker := await _open_picker(menu, 0)
		if picker == null:
			return
		await _wait(0.5)
		_mark("picker_start")
		_show_caption("PICK A MODE, MAP AND SEED", 2.1, "bottom")
		var next_mode := picker.find_child("NextModeButton", true, false) as Button
		if next_mode != null:
			next_mode.pressed.emit()
		var seed_edit := picker.find_child("SeedEdit", true, false) as LineEdit
		if seed_edit != null:
			seed_edit.text = "12345"
		await _wait(2.15)
		_mark("picker_end")
		var card := picker.find_child("Card_street", true, false) as Button
		if card == null:
			_fail("street card missing in the trailer")
			return
		card.pressed.emit()
		await _wait(0.4)
		var main := await _wait_scene("Main", 14.0)
		if main == null or main.name != "Main":
			_fail("infinite dungeon did not load in the trailer")
			return
		await _wait(2.4)
		_mark("dungeon_start")
		await _play_dungeon_actions(main, false)
		_mark("dungeon_end")
		_mark("mall_start")
		await _mall_shot_capture(main, false)
		_mark("mall_end")
		_mark("story_start")
		await _santa_hunt_capture(false, "")
		_mark("story_end")
		_saved_path = await _mp_recap_capture(false)
		_mark("potg_done")

		# Replays menu.
		Game.goto_menu()
		menu = await _wait_scene("MainMenu", 12.0)
		if menu != null and menu.name == "MainMenu":
			_stop_scene_music(menu)
			await _wait(0.95)
			menu.call("intro_done")
			await _wait(0.1)
			_mark("replays_start")
			var replays_btn := menu.find_child("ReplaysButton", true, false) as Button
			if replays_btn != null:
				replays_btn.pressed.emit()
			await _wait(0.75)
			var rm := menu.get("sub_menu") as ReplaysMenu
			if rm != null and _saved_path != "":
				rm.select_path(_saved_path)
			await _wait(0.45)
			_show_caption("AUTO HIGHLIGHTS  •  RENDER UP TO 1080P 60", 2.3, "header")
			await _wait(2.35)
			_mark("replays_end")
		else:
			_fail("main menu did not load after the recap match in the trailer")

		# Replay viewer: play the highlight, then fly the camera around.
		if _saved_path != "":
			Game.goto_replay_viewer(_saved_path)
			var viewer := await _wait_scene("ReplayViewer", 12.0)
			if viewer != null and viewer.name == "ReplayViewer":
				await _wait(0.8)
				_mark("viewer_start")
				viewer.call("_set_playing", true)
				await _wait(0.55)
				_show_caption("REPLAY VIEWER  •  WATCH ANY PLAYER", 2.1, "top")
				await _wait(2.15)
				_mark("viewer_fly_start")
				_start_fly_orbit(viewer)
				await _wait(0.45)
				_show_caption("FLY THE CAMERA ANYWHERE", 2.3, "top")
				await _wait(2.1)
				_mark("viewer_end")
				_fly_orbit = false
			else:
				_fail("replay viewer did not load in the trailer")

		# Multiplayer setup + lobby.
		_mark("mp_start")
		Game.goto_multiplayer_menu()
		var mp := await _wait_scene("MultiplayerMenu", 8.0)
		if mp != null and mp.name == "MultiplayerMenu":
			_stop_scene_music(mp)
			await _wait(0.45)
			_show_caption("PLAY ONLINE WITH UP TO 8 FRIENDS", 1.5, "header")
			await _wait(1.6)
			_mark("mp_lobby_start")
			await _host_lobby(false)
			_mark("mp_lobby_end")
		else:
			_fail("multiplayer menu did not load in the trailer")

		# Tutorial level on the Training Yard.
		_mark("tutorial_start")
		await _tutorial_run("TUTORIAL  •  TRAINING YARD", false)
		_mark("tutorial_end")

		# Festival Plaza Infinite Run.
		_mark("plaza_start")
		await _solo_run("plaza", "infinite", "FESTIVAL PLAZA  •  INFINITE RUN", false)
		_mark("plaza_end")

		# End card.
		await _fade_to(1.0, 0.35)
		_show_card("end")
		await _wait(0.15)
		await _fade_to(0.0, 0.45)
		_mark("endcard_start")
		await _wait(4.0)
		_mark("endcard_end")
		if _music != null:
			var tw := create_tween()
			tw.tween_property(_music, "volume_db", -36.0, 1.0)
		await _fade_to(1.0, 0.55)
		await _wait(0.2)
		_mark("trailer_end")

	# -- Shared chapters -------------------------------------------------------

	## Open the map picker from the main menu and press the mode arrow `presses`
	## times (0 = Tutorial, 1 = Infinite Dungeon, 2 = Infinite Run, 3 = Santa
	## Hunt). Returns the MapPicker node or null.
	func _open_picker(menu: Node, presses: int, seed_text: String = "") -> Node:
		Game.set_last_map("street")
		menu.call("new_game")
		await _wait(0.7)
		var picker := menu.get_node_or_null("MapPicker")
		if picker == null:
			_fail("map picker did not open")
			return null
		for i in presses:
			var btn := picker.find_child("NextModeButton", true, false) as Button
			if btn != null:
				btn.pressed.emit()
			await _wait(0.3)
		if seed_text != "":
			var edit := picker.find_child("SeedEdit", true, false) as LineEdit
			if edit != null:
				edit.text = seed_text
		return picker

	## Teleport the kid and snap the chase camera. Used to stage the dense
	## street and the mall interior without walking the whole 464 m block.
	func _stage_player(main: Node, pos: Vector3, look: Vector3) -> Player:
		var player := main.get("player") as Player
		var cam := main.get("camera") as FollowCamera
		if player == null:
			return null
		player.set_spawn(pos, look)
		if cam != null:
			cam.set_aiming(false, player.facing)
			cam.snap_to(player.global_position)
		return player

	## Wait for the chase camera to reach a teleported kid (the Phantom chase
	## camera drifts after a long teleport).
	func _wait_camera_on(main: Node, timeout: float = 5.0) -> void:
		var player := main.get("player") as Player
		var cam := main.get("camera") as FollowCamera
		if player == null or cam == null:
			return
		var ok := await _wait_until(func() -> bool: return cam.global_position.distance_to(player.global_position) < 24.0, timeout)
		if not ok:
			print("ITCH MEDIA camera did not reach the staged player: dist=", cam.global_position.distance_to(player.global_position))

	## A sidewalk spot on a long horizontal street run: cars, pedestrians and
	## the city blocks around it, looking down the street.
	func _street_spot(main: Node) -> Dictionary:
		var nb := main.get("neighborhood") as Neighborhood
		var fallback := {"pos": Vector3(0.0, 0.0, 6.2), "look": Vector3(0.0, 0.0, -1.0)}
		if nb == null:
			return fallback
		var runs := nb.traffic_runs()
		var chosen: Dictionary = {}
		var best_score := -1
		# Prefer a long inner street run (lines 4 and 8 pass the district blocks
		# near the start) so there are buildings on both sides of the street.
		for run_variant: Variant in runs:
			var run: Dictionary = run_variant
			if str(run.get("axis", "")) != "h":
				continue
			var line_i := int(run.get("line", -1))
			var cells := int(run.get("cells", 0))
			if line_i <= 0 or line_i >= 28 or cells < 5:
				continue
			var score := cells
			if line_i in [4, 8]:
				score += 30
			elif line_i in [20, 24]:
				score += 18
			if score > best_score:
				best_score = score
				chosen = run
		if chosen.is_empty():
			return fallback
		var a: Vector3 = chosen.get("start_center", Vector3.ZERO) as Vector3
		var b: Vector3 = chosen.get("end_center", Vector3.ZERO) as Vector3
		var min_x := minf(a.x, b.x)
		var max_x := maxf(a.x, b.x)
		var mid := a.lerp(b, 0.42)
		# Block centres along a street are multiples of 64 m: stop in front of a
		# block instead of in the middle of a crossing.
		var x_spot := roundf(mid.x / 64.0) * 64.0
		if x_spot < min_x + 12.0 or x_spot > max_x - 12.0:
			x_spot = mid.x
		var dir := Vector3(1.0, 0.0, 0.0) if (max_x - x_spot) >= (x_spot - min_x) else Vector3(-1.0, 0.0, 0.0)
		print("ITCH MEDIA street run line=", int(chosen.get("line", -1)), " cells=", int(chosen.get("cells", 0)), " x=", x_spot, " line_z=", mid.z)
		# North sidewalk: the chase camera sits south of the kid, so standing here
		# keeps its view over the road instead of behind the block's roof.
		return {"pos": Vector3(x_spot, 0.0, mid.z - 6.3), "look": dir}

	## Infinite Dungeon street chapter: stage a busy Snowball Street sidewalk,
	## take the street shot, then aim and fire a homing snowball at rival kids.
	func _play_dungeon_actions(main: Node, take_shots: bool) -> void:
		# Let the dungeon's starting break end before spawning anything: entering
		# an unvisited neighborhood despawns the rivals that were already out.
		await _wait_until(func() -> bool: return float(main.get("_dungeon_break")) <= 0.0, 8.0)
		var spot := _street_spot(main)
		var player := _stage_player(main, spot["pos"] as Vector3, spot["look"] as Vector3)
		if player == null:
			_fail("infinite dungeon has no player")
			return
		await _wait_camera_on(main, 5.0)
		await _wait(0.5)
		if _trailer:
			_show_caption("INFINITE DUNGEON  •  SNOWBALL STREET", 2.1, "bottom")
		await _wait(1.15)
		if take_shots:
			await _shot("dungeon_street")
		await _wait(0.35)
		var ahead := _flat_dir(player.facing)
		var ground := player.global_position
		ground.y = 0.0
		_spawn_rival(main, ground + ahead * 5.6)
		await _wait(0.55)
		if _trailer:
			_show_caption("HOLD B TO AIM OVER THE SHOULDER", 2.8, "bottom")
		for attempt in 3:
			if _enemies_alive(main) == 0:
				break
			var before := int(main.get("kos"))
			await _aim_and_throw(main, 1.15, take_shots and attempt == 0, "dungeon_aim")
			await _wait(0.45)
			if int(main.get("kos")) > before:
				break

		# Double-tap B: homing snowball with its trail.
		var ahead2 := _flat_dir(player.facing)
		var ground2 := player.global_position
		ground2.y = 0.0
		_spawn_rival(main, ground2 + ahead2 * 8.5)
		await _wait(0.3)
		if _trailer:
			_show_caption("DOUBLE-TAP B: HOMING SNOWBALL", 2.0, "bottom")
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.07)
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.22)
		if take_shots:
			await _shot("dungeon_homing")
		await _wait(0.95)

		# Second rival kid, knocked out with aimed throws.
		if _trailer:
			_show_caption("KNOCK OUT THE RIVAL KIDS", 2.0, "bottom")
		var ahead3 := _flat_dir(player.facing)
		var ground3 := player.global_position
		ground3.y = 0.0
		_spawn_rival(main, ground3 + ahead3 * 5.6)
		await _wait(0.5)
		var before2 := int(main.get("kos"))
		for attempt2 in 3:
			if _enemies_alive(main) == 0:
				break
			await _aim_and_throw(main, 1.1, false, "")
			await _wait(0.45)
			if int(main.get("kos")) > before2:
				break
		await _wait(0.6)

	## Snowball Mall chapter: lobby with shoppers, then the hidden shop pickup
	## banner inside a store on one of the 3-10 floors.
	func _mall_shot_capture(main: Node, take_shots: bool) -> void:
		var mall := main.call("_mall_complex") as MallComplex
		if mall == null:
			_fail("mall is not available in the Infinite Dungeon")
			return
		print("ITCH MEDIA mall seed=", mall.seed_value, " run_seed=", int(main.get("_run_seed_override")), " coop_seed=", int(main.get("_coop_seed")), " floors=", mall.floor_count(), " hidden_pickups=", mall.hidden_pickup_count())
		var entry := mall.entry_pos()
		var floor0 := mall.floor_y(0)
		if _stage_player(main, Vector3(entry.x, floor0, entry.z - 4.5), Vector3(0.0, 0.0, -1.0)) == null:
			_fail("mall capture has no player")
			return
		await _wait_camera_on(main, 4.0)
		await _wait(0.35)
		if _trailer:
			_show_caption("SNOWBALL MALL  •  SHOPS ON EVERY FLOOR", 2.2, "bottom")
		await _wait(1.0)
		if take_shots:
			await _shot("mall_interior")
		await _wait(2.2 if _trailer else 0.25)
		var pickups := mall.hidden_pickups()
		if pickups.is_empty():
			_fail("no hidden shop pickups in the mall")
			return
		var hud: Variant = main.get("hud")
		var candidates: Array[Dictionary] = []
		for p_variant: Variant in pickups:
			var rec: Dictionary = p_variant
			if str(rec.get("kind", "")) == "card":
				candidates.append(rec)
		for p_variant: Variant in pickups:
			var rec: Dictionary = p_variant
			if str(rec.get("kind", "")) != "card":
				candidates.append(rec)
		var chosen: Dictionary = {}
		var grabbed := false
		var title_text := ""
		for cand: Dictionary in candidates:
			var floor_try := int(cand["floor"])
			var ppos: Vector3 = cand["position"] as Vector3
			_stage_player(main, Vector3(ppos.x, mall.floor_y(floor_try), ppos.z), Vector3(0.0, 0.0, -1.0))
			grabbed = await _wait_until(func() -> bool: return hud != null and bool(hud.call("pickup_card_visible")), 1.2)
			if grabbed:
				chosen = cand
				title_text = str(hud.call("pickup_card_title")) if hud != null else ""
				break
		if chosen.is_empty():
			_fail("no hidden shop pickup collected in the mall")
			return
		var floor_i := int(chosen["floor"])
		print("ITCH MEDIA mall pickup kind=", str(chosen["kind"]), " card=", str(chosen["card_id"]), " floor=", floor_i, " banner=", grabbed, " title=", title_text)
		# Keep the banner on screen and step out to the nearest walkway on the same
		# floor for the shot, so the frame shows the mall and storefronts instead of
		# the inside of a tiny facade shop.
		var shop_floor_y := mall.floor_y(floor_i)
		var stepped_out := false
		for shopper_variant: Variant in mall.shoppers():
			var shopper := shopper_variant as MallShopper
			if shopper == null or not is_instance_valid(shopper) or shopper.waypoints.size() < 3:
				continue
			var wp0 := mall.to_global(shopper.waypoints[0])
			if absf(wp0.y - shop_floor_y) > 0.7:
				continue
			var wp1 := mall.to_global(shopper.waypoints[1])
			var wp2 := mall.to_global(shopper.waypoints[2])
			_stage_player(main, Vector3(wp1.x, shop_floor_y, wp1.z), Vector3(wp2.x - wp1.x, 0.0, wp2.z - wp1.z))
			await _wait_camera_on(main, 4.0)
			await _wait(0.4)
			stepped_out = true
			break
		if not stepped_out:
			print("ITCH MEDIA no floor shopper walkway on floor ", floor_i)
		if _trailer:
			_show_caption("HIDDEN SHOP CARDS  •  FIND THEM ALL", 2.25, "bottom")
		await _wait(0.45 if take_shots else 2.25)
		if take_shots:
			if not grabbed:
				_fail("mall pickup banner did not show")
			await _shot("mall_pickup")
		if hud != null:
			hud.call("clear_pickup_card")
		await _wait(0.3)

	## Solo Santa Hunt story intro: the letterboxed "THE STOLEN CHARITY FUND"
	## cinematic with the opening narrator line.
	func _santa_hunt_capture(take_shots: bool, caption: String) -> void:
		var old_id := 0
		var cur := get_tree().current_scene
		if cur != null:
			old_id = cur.get_instance_id()
		Game.start_solo("street", "coop", 12345)
		var main := await _wait_new_scene(old_id, "Main", 14.0)
		if main == null or main.name != "Main" or main.get_instance_id() == old_id:
			_fail("Santa Hunt story did not load")
			return
		var story: Variant = main.get("_story")
		var started := await _wait_until(func() -> bool: return story != null and is_instance_valid(story) and bool(story.call("cinematic_showing")), 7.0)
		if not started:
			_fail("Santa Hunt story intro did not start")
			return
		if _trailer and caption != "":
			_show_caption(caption, 3.4, "header")
		await _wait(3.1)
		if take_shots:
			await _shot("santa_hunt_intro")
		await _wait(0.4)

	func _solo_run(map_id: String, mode_id: String, caption: String, take_shots: bool) -> void:
		var old_id := 0
		var cur := get_tree().current_scene
		if cur != null:
			old_id = cur.get_instance_id()
		Game.start_solo(map_id, mode_id)
		var main := await _wait_new_scene(old_id, "Main", 14.0)
		if main == null or main.name != "Main" or main.get_instance_id() == old_id:
			_fail("solo run did not load: " + map_id)
			return
		await _wait(2.0)
		var player := main.get("player") as Player
		if player == null:
			_fail("solo run has no player: " + map_id)
			return
		if _trailer and caption != "":
			_show_caption(caption, 1.8, "bottom")
		_press("dpad_up", true)
		await _wait(1.1 if map_id == "street" else 0.85)
		_press("dpad_up", false)
		await _wait(0.12)
		var ahead := _flat_dir(player.facing)
		_spawn_rival(main, player.global_position + ahead * 7.5, true)
		await _wait(0.55)
		var kos0 := int(main.get("kos"))
		for attempt in 3:
			if _enemies_alive(main) == 0:
				break
			_press("button_b", true)
			await _wait(0.07)
			_press("button_b", false)
			await _wait(0.22)
			if take_shots and attempt == 0:
				await _shot(map_id + "_gameplay")
			await _wait(0.42)
			if int(main.get("kos")) > kos0:
				break
		await _wait(0.55)

	## Replays and the Play of the Game recap are multiplayer-only. Record a
	## short one-player FFA match on the Snowball Street arena through the normal multiplayer
	## match code (Game.mode = MULTIPLAYER and Main._enable_mp_sync, the same
	## setup the single-peer mode tests use), win two rounds of the best-of-3
	## with 3 KOs each, skip the victory ceremony, then let the real recap open
	## and the real replay save. Returns the saved replay path.
	func _mp_recap_capture(take_shots: bool) -> String:
		Game.mode = Game.Mode.MULTIPLAYER
		Game.map_id = "street"
		Game.game_mode = "ffa"
		get_tree().change_scene_to_file("res://main.tscn")
		var main := await _wait_scene("Main", 14.0)
		if main == null or main.name != "Main":
			_fail("multiplayer recap capture did not load Main")
			return ""
		main.call("_enable_mp_sync")
		var t_ready := _elapsed
		await _wait(0.9)
		var player := main.get("player") as Player
		if player == null:
			_fail("multiplayer recap capture has no player")
			return ""
		# Play a short round: stay on the open arena, move a little and throw, so
		# the replay and the Play of the Game recap show a kid in action without
		# walking behind the houses, cars and cover around the street arena.
		_press("dpad_left", true)
		await _wait(0.55)
		_press("dpad_left", false)
		await _wait(0.12)
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.45)
		_press("dpad_right", true)
		await _wait(0.7)
		_press("dpad_right", false)
		await _wait(0.12)
		_press("button_b", true)
		await _wait(0.65)
		_press("button_b", false)
		await _wait(0.45)
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.08)
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.5)
		_press("dpad_left", true)
		await _wait(0.45)
		_press("dpad_left", false)
		await _wait(0.12)
		_press("button_b", true)
		await _wait(0.07)
		_press("button_b", false)
		await _wait(0.4)
		# Keep the recording long enough for a 10-12 s Play of the Game clip.
		var run_len := _elapsed - t_ready
		if run_len < 11.2:
			await _wait(11.2 - run_len)
		# Best-of-3 FFA: win two rounds, 3 KOs each.
		for round_i in 2:
			if round_i > 0:
				var started := await _wait_until(func() -> bool: return bool(main.get("_round_active")) and int(main.get("_round_number")) >= 2, 6.0)
				if not started:
					_fail("the second FFA round did not start")
					return _saved_path
				await _wait(0.45)
			main.set("kos", GameModes.FFA_KO_TARGET - 1)
			main.call("_send_mp_state")
			main.call("_on_mp_hit", 1, 99, player.global_position + Vector3(0.0, 0.5, -1.0), true)
			await _wait(0.35)
		await _wait(0.35)
		_saved_path = str(main.get("_replay_saved_path"))
		var rw: Variant = main.get("_round_wins")
		var wins := 0
		if rw is Dictionary:
			wins = int((rw as Dictionary).get(1, 0))
		print("ITCH MEDIA mp recap saved=", _saved_path, " kos=", int(main.get("kos")), " round_wins=", wins, " duration=%.2f" % (_elapsed - t_ready))
		if _saved_path == "":
			_fail("the multiplayer recap match did not save a replay")
		var victory := main.get("_victory_cinematic") as VictoryCinematic
		if victory != null and is_instance_valid(victory):
			await _wait(0.55)
			victory.skip_now()
		await _wait(0.35)
		var potg: PotgOverlay = null
		var deadline := _elapsed + 6.0
		while _elapsed < deadline:
			potg = main.get("_potg_overlay") as PotgOverlay
			if potg != null:
				break
			await get_tree().process_frame
		if potg == null:
			_fail("Play of the Game overlay did not open")
			return _saved_path
		_mark("potg_start")
		await _wait(4.4 if take_shots else 5.7)
		if take_shots:
			await _shot("play_of_the_game")
		_mark("potg_skip")
		potg.skip_now()
		await _wait(0.65)
		return _saved_path


	## Tutorial level on the Training Yard: walk the first step so the HUD step
	## prompt is showing, then hold the frame for the screenshot or the caption.
	func _tutorial_run(caption: String, take_shots: bool) -> void:
		var old_id := 0
		var cur := get_tree().current_scene
		if cur != null:
			old_id = cur.get_instance_id()
		Game.start_solo("tutorial", "tutorial")
		var main := await _wait_new_scene(old_id, "Main", 14.0)
		if main == null or main.name != "Main" or main.get_instance_id() == old_id:
			_fail("tutorial did not load")
			return
		await _wait(1.9)
		if _trailer and caption != "":
			_show_caption(caption, 1.8, "bottom")
		_press("dpad_up", true)
		await _wait(1.2)
		_press("dpad_up", false)
		await _wait(0.6)
		if take_shots:
			await _shot("tutorial")
		await _wait(1.4)


	func _host_lobby(take_shots: bool) -> void:
		var mp := get_tree().current_scene
		if mp == null or mp.name != "MultiplayerMenu":
			_fail("multiplayer menu is not current for hosting")
			return
		var host_btn := mp.find_child("HostButton", true, false) as Button
		if host_btn == null:
			_fail("host button missing")
			return
		host_btn.pressed.emit()
		var hosted := await _wait_until(func() -> bool: return Net.in_lobby and Net.is_host, 24.0 if _trailer else 15.0)
		if not hosted:
			_fail("could not open a WebRTC lobby")
			return
		await _wait(0.5)
		_write_session(Net.session_id)
		_spawn_guest()
		var two := await _wait_until(func() -> bool: return Net.players.size() >= 2, 14.0 if _trailer else 15.0)
		print("ITCH MEDIA lobby session=", Net.session_id, " players=", Net.players.size(), " guest=", two)
		_mark("lobby_ready_%d" % Net.players.size())
		await _wait(0.7)
		if take_shots:
			await _shot("multiplayer_lobby")
		if _trailer:
			_show_caption("NO SERVER  •  SHARE A 5-LETTER CODE", 2.5, "header")
			await _wait(2.55)
		else:
			await _wait(0.2)
		Net.leave_game()
		await _wait(0.45)

	## Start the headless guest that joins the lobby as "Snow Kid". It reads the
	## session ID from the session file, so the lobby is a real two-player lobby.
	func _spawn_guest() -> void:
		if _guest_pid > 0 or session_file == "":
			return
		var stay := 60 if _trailer else 30
		_guest_pid = OS.create_process(OS.get_executable_path(), [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"res://tools/itch_guest.tscn", "--",
			"--session-file=" + session_file, "--name=Snow Kid", "--stay=%d" % stay,
		])
		print("ITCH MEDIA guest pid=", _guest_pid)

	func _write_session(sid: String) -> void:
		print("ITCH MEDIA session=", sid)
		if session_file == "":
			return
		var f := FileAccess.open(session_file, FileAccess.WRITE)
		if f != null:
			f.store_string(sid)
			f.close()

	func _start_fly_orbit(viewer: Node) -> void:
		var pb := viewer.call("playback") as ReplayPlayback
		if pb == null:
			_fail("replay viewer has no playback node")
			return
		viewer.call("_set_cam_mode", 2, true)
		viewer.set("_toast_time", 0.0)
		var toast := viewer.get("_toast_label") as Label
		if toast != null:
			toast.modulate.a = 0.0
		pb.fly_snap_to_focus()
		var focus := pb.focus_position()
		var p0 := pb.get("fly_pos") as Vector3
		var off := p0 - focus
		_fly_pb = pb
		_fly_radius0 = Vector2(off.x, off.z).length()
		_fly_angle0 = atan2(off.x, off.z)
		_fly_height0 = p0.y
		_fly_start = _elapsed
		_fly_orbit = true
