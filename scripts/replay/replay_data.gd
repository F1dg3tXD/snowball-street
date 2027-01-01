class_name ReplayData
extends Resource
## One recorded match (solo or multiplayer) stored as a .res Resource in the
## user's replays folder (user://replays -> <user data>/replays).
##
## The big per-tick history lives in `payload` (a PackedByteArray written by
## ReplayRecorder.encode_payload / decode_payload) so the Resource stays small
## and quick to save, while the fields below can be read directly by menus and
## the viewer. The payload holds:
##   header   magic "SSRP", version, tick rate, player count
##   players  peer id, name, color, team, is_local
##   ticks    at 20 Hz: time, per player [pos, yaw, jump_t, input mask,
##            hearts, flags, score], per enemy [id, pos, yaw, flags]
##   events   throw / hit / capture / heart, each with a time and arguments
##
## The ReplayData Resource itself stores the metadata, event list, result and
## generated highlights, so a replay stays a normal Godot Resource that can be
## copied, shared and loaded with ResourceLoader.load().

const FORMAT_VERSION := 1
const MAGIC := "SSRP"
const TICK_RATE := 20.0
const HIGHLIGHT_MIN := 10.0
const HIGHLIGHT_MAX := 30.0
const HIGHLIGHT_DEFAULT := 12.0

## Input bit mask stored per player tick (matches InputStateMachine).
const INPUT_UP := 1
const INPUT_DOWN := 2
const INPUT_LEFT := 4
const INPUT_RIGHT := 8
const INPUT_A := 16
const INPUT_B := 32
const INPUT_AIM := 64

@export var format_version := FORMAT_VERSION
@export var replay_id := ""
@export var created_unix := 0
@export var expires_unix := 0
@export var game_version := "1.0"
@export var map_id := "street"
@export var map_name := ""
@export var game_mode := "infinite"
## World seed of a generated (procedural) map, e.g. the Santa Hunt /
## Infinite Dungeon neighborhood seed; 0 for static maps.
@export var map_seed := 0
@export var is_multiplayer := false
## [{peer, name, color, team, is_local}]
@export var players: Array = []
## Header metadata for the saved match.
@export var score := 0
@export var kos := 0
@export var distance := 0.0
@export var duration := 0.0
@export var result_title := ""
@export var result_detail := ""
@export var winner_peer := -1
@export var win := false
## [{t, kind, peer, victim, pos, dir, mode, value}] sorted by time.
@export var events: Array = []
## [{start, end, focus_peer, focus_name, title, reason, score}]
@export var highlights: Array = []
@export var potg_index := 0
## ReplayRecorder.encode_payload output: ticks + events in compact binary form.
@export var payload := PackedByteArray()

var _ticks_cache: Array = []
var _ticks_decoded := false


func player_index(peer: int) -> int:
	for i in players.size():
		if int((players[i] as Dictionary).get("peer", 0)) == peer:
			return i
	return -1


func player_name(peer: int) -> String:
	var idx := player_index(peer)
	if idx >= 0:
		return str((players[idx] as Dictionary).get("name", "Player"))
	return "Player %d" % peer


func local_peer() -> int:
	for entry_variant: Variant in players:
		var entry: Dictionary = entry_variant
		if bool(entry.get("is_local", false)):
			return int(entry.get("peer", 0))
	if not players.is_empty():
		return int((players[0] as Dictionary).get("peer", 0))
	return 1


## Decoded tick snapshots (cached): [{t, players: [{pos, yaw, jump_t, input,
## hearts, flags, score}], enemies: [{id, pos, yaw, flags}]}]
func ticks() -> Array:
	if _ticks_decoded:
		return _ticks_cache
	_ticks_cache = decode_ticks(payload)
	_ticks_decoded = true
	return _ticks_cache


func set_ticks_cache_empty() -> void:
	_ticks_cache = []
	_ticks_decoded = false


## Index of the last tick at or before time t (-1 when t is before the first).
static func tick_index_at(ticks_list: Array, t: float) -> int:
	if ticks_list.is_empty():
		return -1
	var lo := 0
	var hi := ticks_list.size() - 1
	if t < float((ticks_list[0] as Dictionary).get("t", 0.0)):
		return -1
	if t >= float((ticks_list[hi] as Dictionary).get("t", 0.0)):
		return hi
	while lo <= hi:
		var mid := (lo + hi) / 2
		var mid_t := float((ticks_list[mid] as Dictionary).get("t", 0.0))
		if mid_t <= t:
			lo = mid + 1
		else:
			hi = mid - 1
	return hi


## Input bit mask of a player at time t (from the nearest tick at or before t).
func input_at(peer: int, t: float) -> int:
	var idx := player_index(peer)
	if idx < 0:
		return 0
	var ticks_list := ticks()
	var ti := tick_index_at(ticks_list, t)
	if ti < 0:
		return 0
	var snap: Dictionary = ticks_list[ti]
	var list: Array = snap.get("players", [])
	if idx < list.size():
		return int((list[idx] as Dictionary).get("input", 0))
	return 0


# -- payload decoding ----------------------------------------------------------

static func _read_u8(buf: PackedByteArray, pos: int) -> int:
	if pos < 0 or pos >= buf.size():
		return 0
	return buf[pos]


static func _read_u16(buf: PackedByteArray, pos: int) -> int:
	if pos + 2 > buf.size():
		return 0
	return buf[pos] | (buf[pos + 1] << 8)


static func decode_ticks(data: PackedByteArray) -> Array:
	var out: Array = []
	var size := data.size()
	if size < 16 or data.slice(0, 4).get_string_from_ascii() != MAGIC:
		return out
	var pos := 4
	var _version := _read_u16(data, pos)
	pos += 2
	var _rate := _read_u16(data, pos)
	pos += 2
	var player_count := _read_u16(data, pos)
	pos += 2
	var enemy_count := _read_u16(data, pos)
	pos += 2
	pos += 4 # reserved
	# Players
	for i in player_count:
		if pos + 8 > size:
			return out
		pos += 8 # peer, color, team, flags
		var name_len := _read_u16(data, pos)
		pos += 2
		pos += name_len
	# Ticks
	if pos + 4 > size:
		return out
	var tick_count := data.decode_u32(pos)
	pos += 4
	for ti in tick_count:
		if pos + 2 > size:
			break
		var t := float(_read_u16(data, pos)) * 0.05
		pos += 2
		var pcount := _read_u8(data, pos)
		pos += 1
		var players_list: Array = []
		for pi in pcount:
			if pos + 20 > size:
				return out
			var px := data.decode_float(pos)
			var py := data.decode_float(pos + 4)
			var pz := data.decode_float(pos + 8)
			var yaw := float(data.decode_u16(pos + 12)) * 0.0001
			var jump_t := float(_read_u8(data, pos + 14)) / 255.0
			var input := _read_u8(data, pos + 15)
			var hearts := _read_u8(data, pos + 16)
			var flags := _read_u8(data, pos + 17)
			var score := _read_u16(data, pos + 18)
			pos += 20
			players_list.append({
				"pos": Vector3(px, py, pz),
				"yaw": yaw,
				"jump_t": jump_t,
				"input": input,
				"hearts": hearts,
				"flags": flags,
				"score": score,
			})
		var ecount := _read_u8(data, pos)
		pos += 1
		var enemies_list: Array = []
		for ei in ecount:
			if pos + 15 > size:
				return out
			var eid := _read_u8(data, pos)
			var ex := data.decode_float(pos + 1)
			var ey := data.decode_float(pos + 5)
			var ez := data.decode_float(pos + 9)
			var eyaw := float(_read_u16(data, pos + 13)) * 0.0001
			pos += 15
			enemies_list.append({
				"id": eid,
				"pos": Vector3(ex, ey, ez),
				"yaw": eyaw,
				"flags": 0,
			})
		out.append({"t": t, "players": players_list, "enemies": enemies_list})
	return out


## Encode ticks + events into the compact binary payload. Used by
## ReplayRecorder and by tests to build sample replays.
static func encode_payload(meta: Dictionary, tick_list: Array, event_list: Array) -> PackedByteArray:
	var players_list: Array = meta.get("players", [])
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_data(MAGIC.to_ascii_buffer())
	buf.put_u16(FORMAT_VERSION)
	buf.put_u16(int(meta.get("tick_rate", TICK_RATE)))
	buf.put_u16(players_list.size())
	buf.put_u16(0)
	buf.put_u32(int(meta.get("created_unix", 0)))
	for entry_variant: Variant in players_list:
		var entry: Dictionary = entry_variant
		buf.put_u32(int(entry.get("peer", 0)))
		buf.put_u8(int(entry.get("color", 0)))
		buf.put_u8(int(entry.get("team", -1)))
		buf.put_u8(1 if bool(entry.get("is_local", false)) else 0)
		buf.put_u8(0)
		var name_bytes := str(entry.get("name", "Player")).to_utf8_buffer()
		buf.put_u16(name_bytes.size())
		buf.put_data(name_bytes)
	buf.put_u32(tick_list.size())
	for tick_variant: Variant in tick_list:
		var tick: Dictionary = tick_variant
		buf.put_u16(clampi(int(round(float(tick.get("t", 0.0)) * 20.0)), 0, 65535))
		var t_players: Array = tick.get("players", [])
		buf.put_u8(t_players.size())
		for p_variant: Variant in t_players:
			var p: Dictionary = p_variant
			var pos: Vector3 = p.get("pos", Vector3.ZERO) as Vector3
			buf.put_float(pos.x)
			buf.put_float(pos.y)
			buf.put_float(pos.z)
			# Yaw is an angle; store it wrapped into [0, 2*PI) so negative
			# headings (the whole left / back half-circle) survive the trip.
			buf.put_u16(clampi(int(round(fposmod(float(p.get("yaw", 0.0)), TAU) * 10000.0)), 0, 65535))
			buf.put_u8(clampi(int(round(float(p.get("jump_t", 0.0)) * 255.0)), 0, 255))
			buf.put_u8(clampi(int(p.get("input", 0)), 0, 255))
			buf.put_u8(clampi(int(p.get("hearts", 0)), 0, 255))
			buf.put_u8(clampi(int(p.get("flags", 0)), 0, 255))
			buf.put_u16(clampi(int(p.get("score", 0)), 0, 65535))
		var enemies: Array = tick.get("enemies", [])
		buf.put_u8(enemies.size())
		for e_variant: Variant in enemies:
			var e: Dictionary = e_variant
			var epos: Vector3 = e.get("pos", Vector3.ZERO) as Vector3
			buf.put_u8(clampi(int(e.get("id", 0)), 0, 255))
			buf.put_float(epos.x)
			buf.put_float(epos.y)
			buf.put_float(epos.z)
			buf.put_u16(clampi(int(round(fposmod(float(e.get("yaw", 0.0)), TAU) * 10000.0)), 0, 65535))
	buf.put_u32(event_list.size())
	for ev_variant: Variant in event_list:
		var ev: Dictionary = ev_variant
		buf.put_u16(clampi(int(round(float(ev.get("t", 0.0)) * 20.0)), 0, 65535))
		var kind := str(ev.get("kind", ""))
		buf.put_u8(_kind_id(kind))
		buf.put_u16(_u16_id(int(ev.get("peer", 0))))
		buf.put_u16(_u16_id(int(ev.get("victim", 0))))
		var v: Vector3 = ev.get("v", Vector3.ZERO) as Vector3
		buf.put_float(v.x)
		buf.put_float(v.y)
		buf.put_float(v.z)
		var v2: Vector3 = ev.get("v2", Vector3.ZERO) as Vector3
		buf.put_float(v2.x)
		buf.put_float(v2.y)
		buf.put_float(v2.z)
		buf.put_float(float(ev.get("speed", 14.0)))
		buf.put_u8(clampi(int(ev.get("value", 0)), 0, 255))
		buf.put_u8(_mode_id(str(ev.get("mode", "normal"))))
	return buf.data_array


static func decode_events(data: PackedByteArray) -> Array:
	var out: Array = []
	var size := data.size()
	if size < 16 or data.slice(0, 4).get_string_from_ascii() != MAGIC:
		return out
	var pos := 4
	pos += 2
	pos += 2
	var player_count := _read_u16(data, pos)
	pos += 2
	pos += 2
	pos += 4
	for i in player_count:
		if pos + 8 > size:
			return out
		pos += 8
		var name_len := _read_u16(data, pos)
		pos += 2 + name_len
	if pos + 4 > size:
		return out
	var tick_count := data.decode_u32(pos)
	pos += 4
	for ti in tick_count:
		if pos + 3 > size:
			return out
		pos += 2
		var pcount := _read_u8(data, pos)
		pos += 1 + pcount * 20
		if pos >= size:
			return out
		var ecount := _read_u8(data, pos)
		pos += 1 + ecount * 15
	if pos + 4 > size:
		return out
	var event_count := data.decode_u32(pos)
	pos += 4
	var names := ["throw", "hit", "capture", "heart", "ko"]
	var modes := ["normal", "aimed", "homing", "lob"]
	for i in event_count:
		if pos + 37 > size:
			break
		var t := float(_read_u16(data, pos)) * 0.05
		pos += 2
		var kind_idx := _read_u8(data, pos)
		pos += 1
		var peer := _read_u16(data, pos)
		pos += 2
		var victim := _read_u16(data, pos)
		pos += 2
		var v := Vector3(data.decode_float(pos), data.decode_float(pos + 4), data.decode_float(pos + 8))
		pos += 12
		var v2 := Vector3(data.decode_float(pos), data.decode_float(pos + 4), data.decode_float(pos + 8))
		pos += 12
		var speed := data.decode_float(pos)
		pos += 4
		var value := _read_u8(data, pos)
		pos += 1
		var mode_idx := _read_u8(data, pos)
		pos += 1
		# Stored peers are 16-bit signed-like values; -1 arrives as 65535.
		if peer > 32767:
			peer -= 65536
		if victim > 32767:
			victim -= 65536
		out.append({
			"t": t,
			"kind": names[clampi(kind_idx, 0, names.size() - 1)],
			"peer": peer,
			"victim": victim,
			"v": v,
			"v2": v2,
			"speed": speed,
			"value": value,
			"mode": modes[clampi(mode_idx, 0, modes.size() - 1)],
		})
	return out


static func _u16_id(value: int) -> int:
	if value < 0:
		return 65536 + value
	return clampi(value, 0, 65535)


static func _kind_id(kind: String) -> int:
	match kind:
		"hit":
			return 1
		"capture":
			return 2
		"heart":
			return 3
		"ko":
			return 4
	return 0


static func _mode_id(mode_name: String) -> int:
	match mode_name:
		"aimed":
			return 1
		"homing":
			return 2
		"lob":
			return 3
	return 0
