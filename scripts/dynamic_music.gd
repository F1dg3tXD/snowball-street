class_name DynamicMusic
extends AudioStreamPlayer
## Dynamic gameplay music powered by Godot's AudioStreamInteractive.
##
## One AudioStreamPlayer plays an AudioStreamInteractive resource with three
## looping procedural clips: "explore" (calm walking music), "combat" (fast
## fight music) and "boss" (heavy boss music). Main switches the state with
## set_state(); the interactive stream cross-fades between clips on beat
## boundaries using its built-in clip transitions. All clips are synthesized
## in code (no audio files), cached for the process and loop seamlessly.
##
## Like GameAudio, the player lives on the "Music" bus when the project has
## one, else Master, and stops cleanly when the node leaves the tree.

const RATE := 22050
const CLIP_NAMES: Array[StringName] = [&"explore", &"combat", &"boss"]
const BPM := {"explore": 104.0, "combat": 146.0, "boss": 128.0}
## LMMS-rendered looping clips (see src/lmms_music/build_music.js and
## render_music.sh). Each file is a real multi-track song arranged for its
## state: explore = "Snowfall Promenade" (F major, 104 BPM, 48 bars),
## combat = "Snowball Rush" (D minor, 146 BPM, 48 bars) and
## boss = "The Grotto Guard" (D minor, 128 BPM, 48 bars). Every song runs
## through several sections (intro, A/B themes, bridge and full return) with
## different melodies, instruments and drum grooves so the loop stays varied.
const CLIP_DIR := "res://audio/music/"
const CLIP_FILES := {
	"explore": "explore.wav",
	"combat": "combat.wav",
	"boss": "boss.wav",
}

## Cached clips shared by every DynamicMusic instance. Clips are the rendered
## LMMS WAV files when present, else the procedural fallback synth below.
static var _clip_cache: Dictionary = {}
static var _clip_sources: Dictionary = {}

var _interactive: AudioStreamInteractive = null
var _state := "explore"
var _setup_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	setup()


func _exit_tree() -> void:
	stop()
	stream = null


## Build the interactive stream (if needed), assign it and start the current
## state's clip. Safe to call more than once.
func setup() -> void:
	if _setup_done:
		return
	_setup_done = true
	_interactive = AudioStreamInteractive.new()
	_interactive.set_clip_count(CLIP_NAMES.size())
	for i in CLIP_NAMES.size():
		var key := String(CLIP_NAMES[i])
		_interactive.set_clip_name(i, CLIP_NAMES[i])
		_interactive.set_clip_stream(i, _clip_for(key))
		_interactive.set_clip_auto_advance(i, AudioStreamInteractive.AUTO_ADVANCE_DISABLED)
	_interactive.set_initial_clip(maxi(0, CLIP_NAMES.find(StringName(_state))))
	# explore <-> combat: quick crossfade into combat, calmer crossfade back.
	_add_transition(0, 1, AudioStreamInteractive.TRANSITION_FROM_TIME_IMMEDIATE, AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_CROSS, 0.35)
	_add_transition(1, 0, AudioStreamInteractive.TRANSITION_FROM_TIME_NEXT_BEAT, AudioStreamInteractive.TRANSITION_TO_TIME_SAME_POSITION, AudioStreamInteractive.FADE_CROSS, 1.0)
	# boss enters fast from either state and hands back on the next bar.
	for from_i in [0, 1]:
		_add_transition(from_i, 2, AudioStreamInteractive.TRANSITION_FROM_TIME_IMMEDIATE, AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_CROSS, 0.25)
		_add_transition(2, from_i, AudioStreamInteractive.TRANSITION_FROM_TIME_NEXT_BAR, AudioStreamInteractive.TRANSITION_TO_TIME_SAME_POSITION, AudioStreamInteractive.FADE_CROSS, 1.0)
	stream = _interactive
	play()


func _add_transition(from_i: int, to_i: int, from_time: int, to_time: int, fade_mode: int, fade_beats: float) -> void:
	if _interactive.has_method("add_transition"):
		_interactive.call("add_transition", from_i, to_i, from_time, to_time, fade_mode, fade_beats, false, -1, false)


## Switch the active music clip: "explore", "combat" or "boss".
func set_state(state: String) -> void:
	if not CLIP_NAMES.has(StringName(state)):
		return
	if state == _state and playing:
		return
	_state = state
	if not _setup_done:
		setup()
		return
	if _interactive == null:
		return
	var idx := maxi(0, CLIP_NAMES.find(StringName(state)))
	if not playing:
		_interactive.set_initial_clip(idx)
		play()
		return
	var playback: Variant = get_stream_playback()
	if playback != null and playback.has_method("switch_to_clip_by_name"):
		playback.call("switch_to_clip_by_name", StringName(state))
	else:
		# Fallback for unusual playback backends: restart on the new clip.
		stop()
		_interactive.set_initial_clip(idx)
		play()


func current_state() -> String:
	return _state


## Current clip name reported by the interactive playback ("" when stopped).
func playing_clip_name() -> String:
	if not playing:
		return ""
	var playback: Variant = get_stream_playback()
	if playback == null:
		return ""
	if playback.has_method("get_current_clip_index"):
		var idx := int(playback.call("get_current_clip_index"))
		if idx >= 0 and idx < CLIP_NAMES.size():
			return String(CLIP_NAMES[idx])
	return ""


func stop_music() -> void:
	stop()
	if _interactive != null:
		_interactive.set_initial_clip(maxi(0, CLIP_NAMES.find(StringName(_state))))


# -- Clip sources ---------------------------------------------------------------

## Res path of the LMMS-rendered WAV for a clip key.
static func clip_path(key: String) -> String:
	return CLIP_DIR + str(CLIP_FILES.get(key, key + ".wav"))


## "lmms" when the clip came from the rendered LMMS song, "synth" for the
## procedural fallback (only used when the WAV file is missing).
static func clip_source(key: String) -> String:
	_clip_for(key)
	return str(_clip_sources.get(key, "synth"))


## Looping AudioStreamWAV for a clip key (cached per process).
static func _clip_for(key: String) -> AudioStreamWAV:
	if _clip_cache.has(key):
		return _clip_cache[key] as AudioStreamWAV
	var wav := _load_rendered_clip(key)
	if wav == null:
		wav = _synth_fallback(key)
		_clip_sources[key] = "synth"
	else:
		_clip_sources[key] = "lmms"
	_clip_cache[key] = wav
	return wav


## Load the LMMS-rendered WAV as a seamless looping AudioStreamWAV.
static func _load_rendered_clip(key: String) -> AudioStreamWAV:
	var path := clip_path(key)
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if not (res is AudioStreamWAV):
		return null
	var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
	if wav == null:
		return null
	var frames := int(round(wav.get_length() * float(maxi(1, wav.mix_rate))))
	if wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.data.size() > 0:
		var bytes_per_frame := 2 * (2 if wav.stereo else 1)
		frames = wav.data.size() / bytes_per_frame
	if frames <= 0:
		return null
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav


static func _synth_fallback(key: String) -> AudioStreamWAV:
	match key:
		"combat":
			return _synth_combat()
		"boss":
			return _synth_boss()
	return _synth_explore()


static func _wrap_loop(data: PackedByteArray, frames: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav


static func _triangle(phase: float) -> float:
	return (2.0 / PI) * asin(sin(phase))


static func _square(phase: float) -> float:
	return 1.0 if sin(phase) >= 0.0 else -1.0


static func _saw(phase: float) -> float:
	return fposmod(phase / TAU, 1.0) * 2.0 - 1.0


static func _hash_noise(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0


## Explore: gentle triangle melody over a soft sine bass at 104 BPM, 8 beats.
static func _synth_explore() -> AudioStreamWAV:
	var beat := 60.0 / float(BPM["explore"])
	var total_beats := 8.0
	var frames := int(total_beats * beat * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var melody: Array = [
		[659.25, 0.5], [783.99, 0.5], [880.0, 1.0], [783.99, 0.5], [659.25, 0.5], [587.33, 1.0],
		[523.25, 0.5], [587.33, 0.5], [659.25, 1.0], [493.88, 0.5], [587.33, 0.5], [659.25, 1.0],
	]
	var starts: Array[float] = []
	var ends: Array[float] = []
	var freqs: Array[float] = []
	var cursor := 0.0
	for note_v: Variant in melody:
		var note: Array = note_v
		var dur := float(note[1]) * beat
		starts.append(cursor)
		ends.append(cursor + dur)
		freqs.append(float(note[0]))
		cursor += dur
	var bass: Array[float] = [130.81, 130.81, 110.0, 98.0]
	var mel_i := 0
	var mel_phase := 0.0
	var bass_phase := 0.0
	var pad_phase := 0.0
	var pad2_phase := 0.0
	var filtered := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		while mel_i < ends.size() - 1 and t >= ends[mel_i]:
			mel_i += 1
		var s := 0.0
		if mel_i < ends.size():
			mel_phase += TAU * freqs[mel_i] / float(RATE)
			var local := clampf((t - starts[mel_i]) / maxf(0.001, ends[mel_i] - starts[mel_i]), 0.0, 1.0)
			var env := minf(1.0, local * 12.0) * pow(1.0 - local, 0.8)
			s += _triangle(mel_phase) * env * 0.15
		var bar := int(t / (2.0 * beat)) % bass.size()
		bass_phase += TAU * bass[bar] / float(RATE)
		s += sin(bass_phase) * 0.11
		# Soft warm pad (open fifth) that swells across the loop.
		pad_phase += TAU * 196.0 / float(RATE)
		pad2_phase += TAU * 293.66 / float(RATE)
		s += (sin(pad_phase) + sin(pad2_phase) * 0.7) * 0.045 * (0.7 + 0.3 * sin(t * 0.9))
		# Quiet brushed tick on every beat.
		var bl := fposmod(t, beat) / beat
		if bl < 0.09:
			filtered = lerpf(filtered, _hash_noise(i), 0.35)
			s += filtered * (1.0 - bl / 0.09) * 0.016
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wrap_loop(data, frames)


## Combat: driving bass, kick thumps, off-beat hats and a minor hook at 146 BPM.
static func _synth_combat() -> AudioStreamWAV:
	var beat := 60.0 / float(BPM["combat"])
	var total_beats := 8.0
	var frames := int(total_beats * beat * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var hook: Array = [
		[440.0, 0.5], [523.25, 0.5], [659.25, 0.5], [587.33, 0.5], [440.0, 0.5], [523.25, 0.5], [392.0, 0.5], [440.0, 0.5],
		[440.0, 0.5], [523.25, 0.5], [783.99, 0.5], [659.25, 0.5], [587.33, 0.5], [523.25, 0.5], [493.88, 0.5], [440.0, 0.5],
	]
	var hook_f: Array[float] = []
	for n_v: Variant in hook:
		hook_f.append(float((n_v as Array)[0]))
	var bass_seq: Array[float] = [110.0, 110.0, 130.81, 130.81, 98.0, 98.0, 123.47, 123.47]
	var hook_phase := 0.0
	var bass_phase := 0.0
	var noise := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		var s := 0.0
		# Bass: eight beats, one note per beat, saw + sub.
		var bi := mini(bass_seq.size() - 1, int(t / beat))
		bass_phase += TAU * bass_seq[bi] / float(RATE)
		var b_local := fposmod(t, beat) / beat
		var b_env := minf(1.0, b_local * 30.0) * (1.0 - b_local * 0.45) * minf(1.0, (1.0 - b_local) * 16.0)
		s += (_saw(bass_phase) * 0.7 + sin(bass_phase) * 0.6) * b_env * 0.16
		# Hook: one note per half beat.
		var hi := mini(hook_f.size() - 1, int(t / (beat * 0.5)))
		hook_phase += TAU * hook_f[hi] / float(RATE)
		var h_local := fposmod(t, beat * 0.5) / (beat * 0.5)
		var h_env := minf(1.0, h_local * 18.0) * pow(1.0 - h_local, 0.7)
		s += _square(hook_phase) * h_env * 0.075
		# Kick on beats 1 and 3 of every bar, snare-ish noise on 2 and 4.
		var beat_pos := fposmod(t, 4.0 * beat) / beat
		var kick_pos := fposmod(beat_pos, 2.0)
		if kick_pos < 0.42:
			var k := kick_pos / 0.42
			s += sin(TAU * (72.0 + 60.0 * (1.0 - k)) * t) * pow(1.0 - k, 2.2) * 0.22
		var hit_pos := fposmod(beat_pos - 1.0, 2.0)
		if hit_pos < 0.22:
			noise = lerpf(noise, _hash_noise(i), 0.55)
			s += noise * pow(1.0 - hit_pos / 0.22, 2.0) * 0.10
		# Off-beat hats.
		var half_pos := fposmod(t, beat * 0.5) / (beat * 0.5)
		if half_pos > 0.55 and half_pos < 0.72:
			noise = lerpf(noise, _hash_noise(i), 0.8)
			s += noise * (1.0 - (half_pos - 0.55) / 0.17) * 0.035
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wrap_loop(data, frames)


## Boss: heavy low brass-like saw, timpani hits and a slow ominous bell.
static func _synth_boss() -> AudioStreamWAV:
	var beat := 60.0 / float(BPM["boss"])
	var total_beats := 8.0
	var frames := int(total_beats * beat * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var bass_seq: Array[float] = [73.42, 73.42, 87.31, 87.31, 65.41, 65.41, 61.74, 55.0]
	var bell_freqs: Array[float] = [587.33, 0.0, 622.25, 0.0, 523.25, 0.0, 466.16, 0.0]
	var bass_phase := 0.0
	var bass2_phase := 0.0
	var bell_phase := 0.0
	var noise := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		var s := 0.0
		var bi := mini(bass_seq.size() - 1, int(t / beat))
		bass_phase += TAU * bass_seq[bi] / float(RATE)
		bass2_phase += TAU * bass_seq[bi] * 1.5 / float(RATE)
		var b_local := fposmod(t, beat) / beat
		var b_env := minf(1.0, b_local * 20.0) * (1.0 - b_local * 0.35) * minf(1.0, (1.0 - b_local) * 12.0)
		s += (_saw(bass_phase) * 0.6 + _triangle(bass2_phase) * 0.45 + sin(bass_phase * 0.5) * 0.5) * b_env * 0.17
		# Big drums on every beat, extra hit on the "and".
		var d_local := fposmod(t, beat) / beat
		if d_local < 0.35:
			var d := d_local / 0.35
			s += sin(TAU * (55.0 + 45.0 * (1.0 - d)) * t) * pow(1.0 - d, 2.4) * 0.24
			noise = lerpf(noise, _hash_noise(i), 0.35)
			s += noise * pow(1.0 - d, 3.0) * 0.06
		var off_local := fposmod(t + beat * 0.5, beat) / beat
		if off_local < 0.16:
			noise = lerpf(noise, _hash_noise(i), 0.7)
			s += noise * pow(1.0 - off_local / 0.16, 2.0) * 0.05
		# Slow bell every 2 beats.
		var bell_f := bell_freqs[mini(bell_freqs.size() - 1, int(t / (beat * 0.5)))]
		if bell_f > 1.0:
			bell_phase += TAU * bell_f / float(RATE)
			var bell_local := fposmod(t, beat * 0.5) / (beat * 0.5)
			s += (sin(bell_phase) + sin(bell_phase * 2.76) * 0.35) * pow(1.0 - bell_local, 2.5) * 0.07
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wrap_loop(data, frames)
