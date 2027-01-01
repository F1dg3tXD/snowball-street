class_name ReplayRecorder
extends RefCounted
## Records one match into a ReplayData Resource: every player's position,
## facing, pose, current input mask, hearts and score at 20 Hz, AI enemy poses
## in solo, plus gameplay events (throws, hits/KOs, captures, hearts).
##
## No server holds the data: every peer records its own copy of the match
## from the state packets it receives, so every player ends up with a replay
## file of the same round in their own replays folder.

const SAMPLE_INTERVAL := 0.05
const MAX_TICKS := 60000
const MAX_EVENTS := 4000

var active := false
var replay_id := ""
var created_unix := 0
var elapsed := 0.0
var players: Array = []
var ticks: Array = []
var events: Array = []
var _accum := 0.0
var _last_tick_elapsed := -1.0


func begin(meta: Dictionary) -> void:
	active = true
	created_unix = int(meta.get("created_unix", int(Time.get_unix_time_from_system())))
	replay_id = str(meta.get("replay_id", ReplayStore.replay_id_for(created_unix)))
	elapsed = 0.0
	_accum = 0.0
	_last_tick_elapsed = -1.0
	ticks.clear()
	events.clear()
	players.clear()
	for entry_variant: Variant in (meta.get("players", []) as Array):
		var entry: Dictionary = entry_variant
		players.append({
			"peer": int(entry.get("peer", 1)),
			"name": str(entry.get("name", "Player")),
			"color": int(entry.get("color", 0)),
			"team": int(entry.get("team", -1)),
			"is_local": bool(entry.get("is_local", false)),
		})


## Advance the recording clock and take a 20 Hz snapshot when due.
func tick(delta: float, players_state: Array, enemies_state: Array) -> void:
	if not active:
		return
	elapsed += maxf(0.0, delta)
	if elapsed > 3000.0:
		active = false
		return
	_accum += delta
	var guard := 0
	while _accum >= SAMPLE_INTERVAL and guard < 8:
		guard += 1
		_accum -= SAMPLE_INTERVAL
		if ticks.size() < MAX_TICKS:
			_append_tick(elapsed, players_state, enemies_state)


## Force one last snapshot (for example on the frame the match ends).
func snapshot_now(players_state: Array, enemies_state: Array) -> void:
	if not active or ticks.size() >= MAX_TICKS:
		return
	if absf(elapsed - _last_tick_elapsed) < 0.001:
		return
	_append_tick(elapsed, players_state, enemies_state)


func _append_tick(t: float, players_state: Array, enemies_state: Array) -> void:
	var p_out: Array = []
	for p_variant: Variant in players_state:
		var p: Dictionary = p_variant
		p_out.append({
			"pos": p.get("pos", Vector3.ZERO) as Vector3,
			"yaw": float(p.get("yaw", 0.0)),
			"jump_t": clampf(float(p.get("jump_t", 0.0)), 0.0, 1.0),
			"input": clampi(int(p.get("input", 0)), 0, 255),
			"hearts": clampi(int(p.get("hearts", 0)), 0, 255),
			"flags": clampi(int(p.get("flags", 0)), 0, 255),
			"score": clampi(int(p.get("score", 0)), 0, 65535),
		})
	var e_out: Array = []
	for e_variant: Variant in enemies_state:
		var e: Dictionary = e_variant
		e_out.append({
			"id": clampi(int(e.get("id", 0)), 0, 255),
			"pos": e.get("pos", Vector3.ZERO) as Vector3,
			"yaw": float(e.get("yaw", 0.0)),
		})
	ticks.append({"t": t, "players": p_out, "enemies": e_out})
	_last_tick_elapsed = t


## Record a gameplay event at the current recording time.
func add_event(kind: String, fields: Dictionary = {}) -> void:
	if not active or events.size() >= MAX_EVENTS:
		return
	var ev := fields.duplicate(true)
	ev["t"] = elapsed
	ev["kind"] = kind
	events.append(ev)


## Build the finished ReplayData Resource (highlights computed and stored).
func finalize(meta: Dictionary = {}) -> ReplayData:
	active = false
	var data := ReplayData.new()
	data.format_version = ReplayData.FORMAT_VERSION
	data.replay_id = replay_id
	data.created_unix = created_unix
	data.expires_unix = created_unix + ReplayStore.SECONDS_KEPT
	data.map_id = str(meta.get("map_id", "street"))
	data.map_name = str(meta.get("map_name", data.map_id.capitalize()))
	data.game_mode = str(meta.get("game_mode", "ffa"))
	data.map_seed = int(meta.get("map_seed", 0))
	data.is_multiplayer = bool(meta.get("is_multiplayer", false))
	data.players = players.duplicate(true)
	data.score = int(meta.get("score", 0))
	data.kos = int(meta.get("kos", 0))
	data.distance = float(meta.get("distance", 0.0))
	data.result_title = str(meta.get("result_title", ""))
	data.result_detail = str(meta.get("result_detail", ""))
	data.winner_peer = int(meta.get("winner_peer", -1))
	data.win = bool(meta.get("win", false))
	var sorted_events := events.duplicate(true)
	sorted_events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	data.events = sorted_events
	var header := {
		"tick_rate": ReplayData.TICK_RATE,
		"created_unix": created_unix,
		"players": players,
	}
	data.payload = ReplayData.encode_payload(header, ticks, data.events)
	data.duration = 0.0
	if not ticks.is_empty():
		data.duration = float((ticks[ticks.size() - 1] as Dictionary).get("t", 0.0))
	data.duration = maxf(data.duration, elapsed if elapsed < 3000.0 else 0.0)
	data.set_ticks_cache_empty()
	ReplayHighlights.compute(data)
	return data

## Build a short standalone clip from the last `window_seconds` of the live
## recording (the death replay: watch how you died). The live recorder keeps
## running untouched. Returns null when nothing was recorded yet.
func build_clip(window_seconds: float = 4.5, meta: Dictionary = {}) -> ReplayData:
	if ticks.is_empty():
		return null
	var cutoff := maxf(0.0, elapsed - maxf(0.5, window_seconds))
	var picked: Array = []
	var first_t := -1.0
	for t_variant: Variant in ticks:
		var tick: Dictionary = t_variant
		if float(tick.get("t", 0.0)) < cutoff:
			continue
		picked.append(tick)
		if first_t < 0.0:
			first_t = float(tick.get("t", 0.0))
	if picked.is_empty():
		var last: Dictionary = ticks[ticks.size() - 1]
		picked.append(last)
		first_t = float(last.get("t", 0.0))
	var rebased_ticks: Array = []
	for t_variant: Variant in picked:
		var tick: Dictionary = (t_variant as Dictionary).duplicate(true)
		tick["t"] = maxf(0.0, float(tick.get("t", 0.0)) - first_t)
		rebased_ticks.append(tick)
	var rebased_events: Array = []
	for ev_variant: Variant in events:
		var ev: Dictionary = (ev_variant as Dictionary).duplicate(true)
		var ev_t := float(ev.get("t", 0.0))
		if ev_t < cutoff:
			continue
		ev["t"] = maxf(0.0, ev_t - first_t)
		rebased_events.append(ev)
	var data := ReplayData.new()
	data.format_version = ReplayData.FORMAT_VERSION
	data.replay_id = replay_id + "-down"
	data.created_unix = created_unix
	data.expires_unix = created_unix + ReplayStore.SECONDS_KEPT
	data.map_id = str(meta.get("map_id", "street"))
	data.map_name = str(meta.get("map_name", data.map_id.capitalize()))
	data.game_mode = str(meta.get("game_mode", "ffa"))
	data.map_seed = int(meta.get("map_seed", 0))
	data.is_multiplayer = true
	data.players = players.duplicate(true)
	data.score = int(meta.get("score", 0))
	data.kos = int(meta.get("kos", 0))
	data.distance = float(meta.get("distance", 0.0))
	data.result_title = str(meta.get("result_title", ""))
	data.result_detail = str(meta.get("result_detail", ""))
	data.winner_peer = int(meta.get("winner_peer", -1))
	data.win = false
	data.events = rebased_events
	var header := {
		"tick_rate": ReplayData.TICK_RATE,
		"created_unix": created_unix,
		"players": players,
	}
	data.payload = ReplayData.encode_payload(header, rebased_ticks, rebased_events)
	data.duration = float((rebased_ticks[rebased_ticks.size() - 1] as Dictionary).get("t", 0.0))
	data.duration = maxf(data.duration, 0.1)
	data.set_ticks_cache_empty()
	return data
