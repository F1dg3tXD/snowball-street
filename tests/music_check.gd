extends SceneTree
## Soundtrack verification harness for Snowball Street (round 27 LMMS music).
##
## Run:  godot --headless --path . -s tests/music_check.gd
##       godot --headless --path . res://tests/music_check.tscn
## Prints `MUSIC_CHECK checks=<N> fails=<M>` and exits 0 only when all pass.

static func make_runner(tree: SceneTree) -> Variant:
	return MusicHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	await runner.run_all()
	quit(int(runner.exit_code))


class MusicHarness:
	extends RefCounted

	const CLIPS := [
		{"key": "explore", "bpm": 104.0, "bars": 48},
		{"key": "combat", "bpm": 146.0, "bars": 48},
		{"key": "boss", "bpm": 128.0, "bars": 48},
	]
	const MUSIC_DIR := "res://audio/music/"
	const LMMS_DIR := "res://src/lmms_music/"

	var tree: SceneTree
	var checks := 0
	var fails := 0
	var exit_code := 0

	func _init(p_tree: SceneTree) -> void:
		tree = p_tree

	func check(ok: bool, label: String) -> void:
		checks += 1
		if ok:
			print("PASS  ", label)
		else:
			fails += 1
			print("FAIL  ", label)

	func _expected_duration(def: Dictionary) -> float:
		return float(def["bars"]) * 4.0 * 60.0 / float(def["bpm"])

	func _stats(data: PackedByteArray) -> Dictionary:
		var samples := data.size() / 2
		var stride := 11
		var sum_sq := 0.0
		var n := 0
		var prev := 0
		var zc := 0
		var peak := 0
		var i := 0
		while i < samples:
			var s := data.decode_s16(i * 2)
			peak = maxi(peak, absi(s))
			if n > 0 and ((prev < 0 and s >= 0) or (prev >= 0 and s < 0)):
				zc += 1
			prev = s
			sum_sq += float(s) * float(s)
			n += 1
			i += stride
		var rms := sqrt(sum_sq / float(maxi(1, n))) / 32768.0
		var zcr := float(zc) / float(maxi(1, n))
		# Coarse loudness envelope in 0.25 s windows (for comparing clips).
		var windows: Array[float] = []
		var step := int(0.25 * 32000.0)
		var offset := 0
		while offset + step * 2 <= data.size() and windows.size() < 120:
			var wsum := 0.0
			var wcount := 0
			var j := offset
			while j < offset + step * 2:
				var v := data.decode_s16(j)
				wsum += float(v) * float(v)
				wcount += 1
				j += 14
			windows.append(sqrt(wsum / float(maxi(1, wcount))) / 32768.0)
			offset += step * 2
		return {"rms": rms, "zcr": zcr, "peak": float(peak) / 32768.0, "windows": windows, "samples": samples}

	func _check_wav_header(path: String) -> bool:
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() < 44:
			return false
		return raw.slice(0, 4).get_string_from_ascii() == "RIFF" and raw.slice(8, 12).get_string_from_ascii() == "WAVE"

	func run_all() -> void:
		# ---- 1. DynamicMusic builds the interactive stream from LMMS clips ----
		var dm := DynamicMusic.new()
		dm.name = "MusicCheckDM"
		tree.root.add_child(dm)
		await tree.process_frame
		dm.setup()
		var interactive := dm.stream as AudioStreamInteractive
		check(interactive != null, "DynamicMusic builds an AudioStreamInteractive stream")
		check(DynamicMusic.CLIP_NAMES.size() == 3 and DynamicMusic.CLIP_NAMES[0] == &"explore" and DynamicMusic.CLIP_NAMES[1] == &"combat" and DynamicMusic.CLIP_NAMES[2] == &"boss", "DynamicMusic keeps the explore / combat / boss clip names")
		check(interactive != null and interactive.get_clip_count() == 3, "interactive stream has exactly 3 clips")
		var final_stats: Array = []
		for i in 3:
			var key: String = str(DynamicMusic.CLIP_NAMES[i])
			var clip: AudioStreamWAV = null
			if interactive != null and interactive.get_clip_stream(i) is AudioStreamWAV:
				clip = interactive.get_clip_stream(i) as AudioStreamWAV
			check(clip != null, "%s clip is an AudioStreamWAV" % key)
			if clip == null:
				final_stats.append({})
				continue
			var def: Dictionary = CLIPS[i]
			var expected := _expected_duration(def)
			var length := clip.get_length()
			check(absf(length - expected) < 0.05, "%s clip length matches %d bars at %d BPM (%.3fs vs %.3fs)" % [key, int(def["bars"]), int(def["bpm"]), length, expected])
			check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and clip.loop_begin == 0 and clip.loop_end > expected * 30000.0, "%s clip loops over its whole bar-exact length (loop_end=%d)" % [key, clip.loop_end])
			check(DynamicMusic.clip_source(key) == "lmms", "%s clip comes from the rendered LMMS song" % key)
			var st := _stats(clip.data)
			final_stats.append(st)
			check(float(st["rms"]) > 0.08 and float(st["rms"]) < 0.30, "%s clip has real musical loudness (rms=%.3f)" % [key, float(st["rms"])])
			check(float(st["peak"]) < 0.99, "%s clip does not clip (peak=%.3f)" % [key, float(st["peak"])])
			check(float(st["zcr"]) > 0.0005, "%s clip has moving spectral content (zcr=%.4f)" % [key, float(st["zcr"])])
		# The three clips are clearly different pieces of music.
		var distinct_ok := true
		for a in 3:
			for b in range(a + 1, 3):
				var wa: Array = final_stats[a].get("windows", []) as Array
				var wb: Array = final_stats[b].get("windows", []) as Array
				var n := mini(wa.size(), wb.size())
				var diff := 0.0
				for k in n:
					diff = maxf(diff, absf(float(wa[k]) - float(wb[k])))
				if n == 0 or diff < 0.01:
					distinct_ok = false
		check(distinct_ok, "explore, combat and boss clips have different loudness envelopes")

		# ---- 2. State switching and stopping ----
		dm.set_state("combat")
		await tree.create_timer(0.35).timeout
		check(dm.current_state() == "combat" and dm.playing_clip_name() == "combat", "dynamic music switches to the combat clip")
		dm.set_state("boss")
		await tree.create_timer(0.35).timeout
		check(dm.current_state() == "boss" and dm.playing_clip_name() == "boss", "dynamic music switches to the boss clip")
		dm.set_state("explore")
		await tree.create_timer(0.35).timeout
		check(dm.current_state() == "explore" and dm.playing_clip_name() == "explore", "dynamic music switches back to the explore clip")
		dm.stop_music()
		check(not dm.playing and dm.playing_clip_name() == "", "stop_music stops playback")
		dm.queue_free()
		await tree.process_frame

		# ---- 3. LMMS project files ----
		for file_name: String in ["work.mmpz", "explore.mmpz", "combat.mmpz", "boss.mmpz"]:
			var path := LMMS_DIR + file_name
			var ok := _check_mmpz(path, file_name)
			check(ok, "%s inflates to valid LMMS XML with instrument tracks and pattern notes" % file_name)
		var work_xml := _read_mmpz(LMMS_DIR + "work.mmpz")
		check(_count(work_xml, "<track ") >= 20 and _count(work_xml, "<pattern ") >= 20 and _count(work_xml, "<note ") >= 1500, "work.mmpz holds all three clips' tracks and notes (tracks=%d patterns=%d notes=%d)" % [_count(work_xml, "<track "), _count(work_xml, "<pattern "), _count(work_xml, "<note ")])
		check(work_xml.contains("name=\"Explore Pad\"") and work_xml.contains("name=\"Combat Lead\"") and work_xml.contains("name=\"Boss Brass\"") and work_xml.contains("name=\"Boss Bell\""), "work.mmpz contains the named explore, combat and boss instrument tracks")
		check(work_xml.contains("SNOWBALL STREET SOUNDTRACK"), "work.mmpz project notes describe the soundtrack")
		check(_read_mmpz(LMMS_DIR + "explore.mmpz").contains("bpm=\"104\"") and _read_mmpz(LMMS_DIR + "combat.mmpz").contains("bpm=\"146\"") and _read_mmpz(LMMS_DIR + "boss.mmpz").contains("bpm=\"128\""), "single-clip projects carry their own tempo (104 / 146 / 128 BPM)")
		check(work_xml.contains("name=\"Explore Pad\"") and work_xml.contains("pos=\"9216\"") and work_xml.contains("pos=\"18432\""), "work.mmpz lays the clips out in sequence (patterns at bars 1, 49 and 97)")

		# ---- 4. MIDI files generated with the skill ----
		for def: Dictionary in CLIPS:
			var key: String = str(def["key"])
			var midi_ok := _check_midi(LMMS_DIR + key + ".mid", int(def["bars"]))
			check(midi_ok, "%s.mid is a valid multi-track SMF (format 1, PPQN 480, %d bars of notes)" % [key, int(def["bars"])])

		# ---- 5. Rendered audio files on disk ----
		for def2: Dictionary in CLIPS:
			var key2: String = str(def2["key"])
			var wav_path := MUSIC_DIR + key2 + ".wav"
			check(FileAccess.file_exists(wav_path), "audio/music/%s.wav exists" % key2)
			check(_check_wav_header(wav_path), "audio/music/%s.wav is a RIFF/WAVE file" % key2)
			check(ResourceLoader.exists(wav_path), "audio/music/%s.wav is imported as a Godot resource" % key2)
		check(DynamicMusic.clip_path("combat") == "res://audio/music/combat.wav", "DynamicMusic resolves clip paths under res://audio/music/")
		var dm_src := FileAccess.get_file_as_string("res://scripts/dynamic_music.gd")
		check(dm_src.contains("AudioStreamInteractive") and dm_src.contains("_load_rendered_clip") and dm_src.contains("_synth_fallback"), "DynamicMusic prefers the rendered LMMS clips and keeps the procedural fallback")
		print("MUSIC_CHECK checks=%d fails=%d" % [checks, fails])
		exit_code = 0 if fails == 0 else 1

	func _count(text: String, needle: String) -> int:
		return text.count(needle)

	func _read_mmpz(path: String) -> String:
		if not FileAccess.file_exists(path):
			return ""
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() < 8:
			return ""
		var size := (raw[0] << 24) | (raw[1] << 16) | (raw[2] << 8) | raw[3]
		var body := raw.slice(4)
		var xml_bytes := body.decompress(size, FileAccess.COMPRESSION_DEFLATE)
		if xml_bytes.is_empty():
			return ""
		return xml_bytes.get_string_from_utf8()

	func _check_mmpz(path: String, file_name: String) -> bool:
		if not FileAccess.file_exists(path):
			return false
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() < 8:
			return false
		var size := (raw[0] << 24) | (raw[1] << 16) | (raw[2] << 8) | raw[3]
		var xml := _read_mmpz(path)
		if xml == "" or xml_bytes_size(xml) != size:
			return false
		# Real XML parse: every opened tag must close cleanly.
		var parser := XMLParser.new()
		if parser.open_buffer(xml.to_utf8_buffer()) != OK:
			return false
		var depth := 0
		var saw_root := false
		while parser.read() == OK:
			var t := parser.get_node_type()
			if t == XMLParser.NODE_ELEMENT:
				saw_root = true
				if not parser.is_empty():
					depth += 1
			elif t == XMLParser.NODE_ELEMENT_END:
				depth -= 1
				if depth < 0:
					return false
		if not saw_root or depth != 0:
			return false
		if not xml.contains("<trackcontainer type=\"song\"") or not xml.contains("<lmms-project"):
			return false
		if _count(xml, "<instrumenttrack ") < 3 or _count(xml, "<note ") < 50:
			return false
		if file_name == "work.mmpz":
			if _count(xml, "<track ") < 20:
				return false
		return true

	func xml_bytes_size(xml: String) -> int:
		return xml.to_utf8_buffer().size()

	func _check_midi(path: String, bars: int) -> bool:
		if not FileAccess.file_exists(path):
			return false
		var data := FileAccess.get_file_as_bytes(path)
		if data.size() < 22 or data.slice(0, 4).get_string_from_ascii() != "MThd":
			return false
		var fmt := (data[8] << 8) | data[9]
		var ntracks := (data[10] << 8) | data[11]
		var division := (data[12] << 8) | data[13]
		if fmt != 1 or ntracks < 6 or division != 480:
			return false
		# Count note-on events by scanning MTrk chunks.
		var pos := 14
		var note_ons := 0
		var drums := 0
		for ti in ntracks:
			if pos + 8 > data.size() or data.slice(pos, pos + 4).get_string_from_ascii() != "MTrk":
				return false
			var len := (data[pos + 4] << 24) | (data[pos + 5] << 16) | (data[pos + 6] << 8) | data[pos + 7]
			var end := mini(data.size(), pos + 8 + len)
			var i := pos + 8
			var running := 0
			while i < end:
				# delta VLQ
				var b := data[i]
				while b & 0x80:
					i += 1
					b = data[i]
				i += 1
				if i >= end:
					break
				var status := data[i]
				if status & 0x80:
					running = status
					i += 1
				else:
					status = running
				if status == 0xFF:
					var meta := data[i]
					i += 1
					var ml := data[i]
					while ml & 0x80:
						i += 1
						ml = data[i]
					i += 1 + ml
					continue
				var kind := status >> 4
				var ch := status & 0x0F
				if kind == 0x9:
					if data[i + 1] > 0:
						note_ons += 1
						if ch == 9:
							drums += 1
					i += 2
				elif kind == 0x8:
					i += 2
				elif kind == 0xC or kind == 0xD:
					i += 1
				else:
					i += 2
			pos = end
		return note_ons >= bars * 12 and drums > 0 and pos == data.size()
