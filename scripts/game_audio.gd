class_name GameAudio
extends Node
## Tiny procedural synthesizer. Every sound is generated as 16-bit mono PCM at
## runtime, so the game needs no external audio files. Gameplay voices play on
## the "SFX" bus, the main menu tune plays on the "Music" bus (see Game).

const RATE := 22050
const VOICE_COUNT := 16

static var _menu_music_cache: AudioStreamWAV = null

var muted := false
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _next_voice := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bus_name := "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	for i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % i
		player.bus = bus_name
		add_child(player)
		_players.append(player)
	_build_streams()


func _build_streams() -> void:
	# Short whoosh + tone for throws.
	_streams["throw"] = _noise_burst(0.14, 0.20, 0.55)
	# Sparkling rising phrase for the homing snowball launch.
	_streams["homing"] = _sequence(0.30, [660.0, 880.0, 1100.0, 1320.0, 1760.0], 0.34, "triangle")
	# Low double blip when the homing shot is still cooling down.
	_streams["deny"] = _sequence(0.20, [180.0, 140.0], 0.30, "square")
	# Rising chirp for jump.
	_streams["jump"] = _tone(0.20, 320.0, 760.0, 0.36, "sine")
	# Quick down blip for crouch.
	_streams["crouch"] = _tone(0.10, 360.0, 180.0, 0.24, "triangle")
	# Soft "pok" when a snowball splats harmlessly on cover.
	_streams["block"] = _tone(0.10, 520.0, 220.0, 0.26, "triangle")
	# Snowy splat + low thud for taking a hit.
	_streams["hit"] = _mix([_noise_burst(0.24, 0.42, 0.35), _tone(0.24, 160.0, 65.0, 0.40, "sine")])
	# Bright ascending chime for knocking an enemy out.
	_streams["ko"] = _sequence(0.34, [660.0, 880.0, 1320.0], 0.38, "triangle")
	# Wave fanfare.
	_streams["wave"] = _sequence(0.44, [523.0, 659.0, 784.0, 1046.0], 0.34, "triangle")
	# Starting the game.
	_streams["start"] = _sequence(0.32, [392.0, 523.0, 784.0], 0.36, "triangle")
	# Snowbank shattering.
	_streams["crash"] = _noise_burst(0.34, 0.44, 0.25)
	# Descending game-over phrase.
	_streams["game_over"] = _sequence(0.95, [523.0, 440.0, 349.0, 262.0, 196.0], 0.40, "triangle")
	# Respawn chime in multiplayer.
	_streams["respawn"] = _sequence(0.36, [392.0, 523.0, 659.0, 880.0], 0.34, "triangle")
	# Health heart pickup.
	_streams["heart"] = _sequence(0.32, [784.0, 988.0, 1319.0, 1568.0], 0.34, "triangle")
	# Taking a flag.
	_streams["flag"] = _sequence(0.26, [523.0, 698.0, 880.0], 0.34, "triangle")
	# Capturing a flag.
	_streams["capture"] = _sequence(0.52, [523.0, 659.0, 784.0, 1046.0, 1319.0], 0.38, "triangle")
	# Winning a multiplayer match.
	_streams["win"] = _sequence(0.90, [523.0, 659.0, 784.0, 1046.0, 1319.0, 1568.0], 0.42, "triangle")
	# Car horn: two rising beeps with a warm body.
	_streams["honk"] = _mix([
		_sequence(0.38, [392.0, 392.0, 493.88, 493.88], 0.32, "square"),
		_sequence(0.38, [392.0, 392.0, 493.88, 493.88], 0.18, "triangle"),
	])
	# Snowball smacking a person.
	_streams["splat"] = _mix([_noise_burst(0.22, 0.48, 0.45), _tone(0.20, 220.0, 80.0, 0.34, "sine")])
	# Mall shopper reactions.
	_streams["shopper_gasp"] = _tone(0.22, 480.0, 980.0, 0.26, "sine")
	_streams["shopper_grunt"] = _tone(0.26, 210.0, 95.0, 0.30, "square")
	_streams["shopper_scream"] = _sequence(0.44, [784.0, 987.77, 1174.66, 987.77, 784.0], 0.22, "triangle")
	# Shove from an angry shopper.
	_streams["push"] = _mix([_noise_burst(0.24, 0.36, 0.28), _tone(0.20, 145.0, 70.0, 0.28, "sine")])
	# Menu and UI ticks.
	_streams["ui_move"] = _tone(0.07, 520.0, 600.0, 0.18, "triangle")
	_streams["ui_confirm"] = _sequence(0.16, [659.25, 987.77], 0.24, "triangle")
	_streams["ui_back"] = _sequence(0.16, [523.25, 392.0], 0.22, "triangle")
	# Minimap reveal ping.
	_streams["minimap_ping"] = _sequence(0.22, [880.0, 1318.51], 0.20, "sine")
	# Sliding doors and giant gates.
	_streams["door_open"] = _mix([_noise_burst(0.42, 0.24, 0.12), _tone(0.40, 150.0, 110.0, 0.18, "sine")])
	_streams["gate_open"] = _mix([_noise_burst(0.58, 0.30, 0.18), _tone(0.58, 90.0, 160.0, 0.24, "square")])
	# Holiday bell, coin pickup and high-score fanfare.
	_streams["bell"] = _mix([_tone(0.70, 1318.51, 1318.51, 0.20, "sine"), _tone(0.55, 1760.0, 1760.0, 0.11, "sine")])
	_streams["coin"] = _sequence(0.22, [1174.66, 1567.98], 0.24, "triangle")
	_streams["highscore"] = _sequence(0.80, [523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98], 0.34, "triangle")
	# Infinite Dungeon start sting.
	_streams["dungeon_start"] = _mix([
		_sequence(0.70, [196.0, 164.81, 123.47, 146.83], 0.32, "square"),
		_sequence(0.70, [392.0, 329.63, 246.94, 293.66], 0.14, "triangle"),
	])
	# Boss growl.
	_streams["boss_roar"] = _mix([_tone(0.75, 130.0, 48.0, 0.30, "square"), _noise_burst(0.75, 0.34, 0.14)])
	# Looping mall ambience (soft pad and distant crowd murmur).
	_streams["ambient_mall"] = _ambient_mall()


func stop_all() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null


func _exit_tree() -> void:
	# Stop every pooled voice so no playback outlives the scene on quit/restart.
	stop_all()
	_players.clear()
	_streams.clear()


func play(sound: String, pitch: float = 1.0) -> void:
	if muted or not _streams.has(sound):
		return
	if _players.is_empty():
		return
	var player := _players[_next_voice]
	_next_voice = (_next_voice + 1) % _players.size()
	player.stream = _streams[sound]
	player.pitch_scale = pitch
	player.play()


func set_muted(value: bool) -> void:
	muted = value
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


## Looping menu tune, generated once and cached. 100 BPM, 16 beats (~9.6 s):
## a triangle-wave melody over a soft sine bass with a quiet noise tick.
static func make_menu_music() -> AudioStreamWAV:
	if _menu_music_cache != null:
		return _menu_music_cache
	const BPM := 100.0
	var beat := 60.0 / BPM
	var total_beats := 16.0
	var count := int(total_beats * beat * float(RATE))
	var data := PackedByteArray()
	data.resize(count * 2)
	var melody: Array = [
		[659.25, 0.5], [783.99, 0.5], [880.0, 1.0], [783.99, 0.5], [659.25, 0.5], [587.33, 1.0],
		[523.25, 0.5], [587.33, 0.5], [659.25, 1.0], [783.99, 0.5], [659.25, 0.5], [587.33, 1.0],
		[659.25, 0.5], [783.99, 0.5], [880.0, 1.0], [987.77, 0.5], [880.0, 0.5], [783.99, 1.0],
		[659.25, 0.5], [587.33, 0.5], [523.25, 1.0], [493.88, 0.5], [523.25, 0.5], [659.25, 1.0],
	]
	var bass: Array[float] = [130.81, 130.81, 98.0, 98.0, 110.0, 110.0, 87.31, 98.0]
	var note_starts: Array[float] = []
	var note_ends: Array[float] = []
	var note_freqs: Array[float] = []
	var cursor := 0.0
	for note: Variant in melody:
		var pair: Array = note
		var dur := float(pair[1]) * beat
		note_starts.append(cursor)
		note_ends.append(cursor + dur)
		note_freqs.append(float(pair[0]))
		cursor += dur
	var melody_idx := 0
	var mel_phase := 0.0
	var bass_phase := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		while melody_idx < note_ends.size() - 1 and t >= note_ends[melody_idx]:
			melody_idx += 1
		var s := 0.0
		if melody_idx < note_ends.size():
			var freq := note_freqs[melody_idx]
			mel_phase += TAU * freq / float(RATE)
			var span := maxf(0.001, note_ends[melody_idx] - note_starts[melody_idx])
			var local := clampf((t - note_starts[melody_idx]) / span, 0.0, 1.0)
			var env := minf(1.0, local * 14.0) * pow(1.0 - local, 0.9)
			var tri := (2.0 / PI) * asin(sin(mel_phase))
			s += tri * env * 0.19
		var bass_index := mini(bass.size() - 1, int(t / (2.0 * beat)))
		bass_phase += TAU * bass[bass_index] / float(RATE)
		var bass_local := fposmod(t, 2.0 * beat) / (2.0 * beat)
		var bass_env := minf(1.0, bass_local * 12.0) * (1.0 - bass_local * 0.5) * minf(1.0, (1.0 - bass_local) * 10.0)
		s += sin(bass_phase) * bass_env * 0.15
		# Quiet brushed tick on every beat.
		var beat_local := fposmod(t, beat) / beat
		if beat_local < 0.10:
			var raw := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
			s += raw * (1.0 - beat_local / 0.10) * 0.028
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := _wrap(data)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	_menu_music_cache = wav
	return wav


## Soft looping mall ambience: a warm A-major pad with filtered crowd noise.
func _ambient_mall() -> AudioStreamWAV:
	var duration := 2.6
	var count := int(duration * float(RATE))
	var data := PackedByteArray()
	data.resize(count * 2)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	var murmur := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		# Fade the pad against the loop seam with a slow swell.
		var swell := 0.85 + 0.15 * sin(TAU * t / duration)
		p1 += TAU * 220.0 / float(RATE)
		p2 += TAU * 277.18 / float(RATE)
		p3 += TAU * 329.63 / float(RATE)
		var s := (sin(p1) + sin(p2) * 0.65 + sin(p3) * 0.45) * 0.055 * swell
		var raw := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
		murmur = lerpf(murmur, raw, 0.03)
		var chatter := 0.5 + 0.5 * sin(t * 5.3) * sin(t * 1.7)
		s += murmur * chatter * 0.09
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := _wrap(data)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav


static func _wrap(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _tone(duration: float, freq_start: float, freq_end: float, volume: float, wave: String) -> AudioStreamWAV:
	var count := maxi(1, int(duration * RATE))
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var u := float(i) / float(count)
		var freq := lerpf(freq_start, freq_end, u)
		phase += TAU * freq / float(RATE)
		var s := sin(phase)
		if wave == "square":
			s = 1.0 if s >= 0.0 else -1.0
		elif wave == "triangle":
			s = (2.0 / PI) * asin(sin(phase))
		var env := minf(1.0, u * 28.0) * pow(1.0 - u, 1.25)
		data.encode_s16(i * 2, int(clampf(s * env * volume, -1.0, 1.0) * 32767.0))
	return _wrap(data)


static func _noise_burst(duration: float, volume: float, smoothness: float) -> AudioStreamWAV:
	var count := maxi(1, int(duration * RATE))
	var data := PackedByteArray()
	data.resize(count * 2)
	var filtered := 0.0
	for i in count:
		var u := float(i) / float(count)
		var raw := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
		filtered = lerpf(filtered, raw, clampf(smoothness, 0.02, 1.0))
		var env := minf(1.0, u * 24.0) * pow(1.0 - u, 1.7)
		data.encode_s16(i * 2, int(clampf(filtered * env * volume, -1.0, 1.0) * 32767.0))
	return _wrap(data)


static func _sequence(duration: float, freqs: Array, volume: float, wave: String) -> AudioStreamWAV:
	var count := maxi(1, int(duration * RATE))
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var steps := freqs.size()
	for i in count:
		var u := float(i) / float(count)
		var idx := mini(steps - 1, int(u * float(steps)))
		var local_u := fposmod(u * float(steps), 1.0)
		var freq := float(freqs[idx])
		phase += TAU * freq / float(RATE)
		var s := sin(phase)
		if wave == "square":
			s = 1.0 if s >= 0.0 else -1.0
		elif wave == "triangle":
			s = (2.0 / PI) * asin(sin(phase))
		var env := minf(1.0, local_u * 16.0) * (1.0 - local_u * 0.45) * minf(1.0, (1.0 - u) * 24.0)
		data.encode_s16(i * 2, int(clampf(s * env * volume, -1.0, 1.0) * 32767.0))
	return _wrap(data)


static func _mix(parts: Array) -> AudioStreamWAV:
	var longest := 0
	for wav in parts:
		var stream := wav as AudioStreamWAV
		if stream != null:
			longest = maxi(longest, stream.data.size() / 2)
	var data := PackedByteArray()
	data.resize(longest * 2)
	for i in longest:
		var total := 0.0
		for wav in parts:
			var stream := wav as AudioStreamWAV
			if stream != null and i * 2 + 1 < stream.data.size():
				total += float(stream.data.decode_s16(i * 2)) / 32767.0
		data.encode_s16(i * 2, int(clampf(total, -1.0, 1.0) * 32767.0))
	return _wrap(data)
