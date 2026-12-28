extends Node
## Autoload "Net": WebRTC peer-to-peer networking built on the Tube addon
## (addons/tube) and the webrtc_native GDExtension, set up the same way as the
## AndrooDev "Godot Multiplayer Friendslop Co-Op" tutorial playlist:
##   - TubeClient lives under /root and installs Tube's MultiplayerAPI on the
##     scene tree root, so the normal @rpc / rpc() / rpc_id() calls work.
##   - The host creates a session (TubeClient.create_session) and shares the
##     5-character session ID. Friends join with that ID
##     (TubeClient.join_session).
##   - TubeContext (res://scripts/net/tube_context.tres) holds the app id, the
##     session ID character set, the tracker (wss://tracker.androodev.com) and
##     the STUN servers. A TURN relay from https://api.androodev.com/turn_complete
##     can be switched on for strict networks (turn_enabled).
##
## The host is the WebRTC server (peer id 1). Clients connect to the host, who
## relays match messages (see MatchSync). The same node path exists on every
## peer, so the lobby RPCs below work without extra setup.

signal roster_changed
signal lobby_joined
signal join_failed(reason: String)
signal lobby_left
signal match_started(map_id: String, mode_id: String, by_host: bool)
signal connection_lost(reason: String)
signal peer_left(peer_id: int, player_name: String)
signal peer_joined(peer_id: int, player_name: String)
## Emitted on every peer once all lobby members have loaded the match scene.
signal all_players_ready
## Emitted after the TURN relay request finishes (ok = servers are ready).
signal turn_ready(ok: bool)

const TUBE_CONTEXT_PATH := "res://scripts/net/tube_context.tres"
const TURN_URL := "https://api.androodev.com/turn_complete"
const MAX_PLAYERS := GameModes.MAX_PLAYERS
const HOST_TIMEOUT := 10.0
const JOIN_TIMEOUT := 25.0
const CREATE_FAIL_TEXT := "Could not create a session. Check your internet connection and try again."
const JOIN_FAIL_TEXT := "Could not join that session. Check the session ID and try again."
const HOST_ENDED_TEXT := "The host ended the session."
const HOST_CLOSED_TEXT := "The host closed the lobby."

var players: Dictionary = {}
var map_id := "street"
## Multiplayer mode chosen by the host (ffa, tdm, koth, ctf).
var mode_id := "ffa"
var in_lobby := false
var in_match := false
var is_host := false
var local_name := "Snow Kid"
var session_id := ""
var tube_client: TubeClient = null
var turn_enabled := false

## "" when idle, "host" while Tube creates a session, "join" until the lobby
## roster (or a rejection) arrives.
var _pending := ""
var _pending_since_msec := 0
var _leaving := false
var _match_ready_peers: Dictionary = {}
var _turn_http: HTTPRequest = null
var _turn_servers: Array[Dictionary] = []
var _turn_waiting := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Same setup as the tutorial: one TubeClient under /root, configured by a
	# TubeContext resource. It replaces the tree's MultiplayerAPI with Tube's
	# WebRTC peer, so every node's multiplayer/rpc uses WebRTC from here on.
	tube_client = TubeClient.new()
	tube_client.name = "TubeClient"
	tube_client.context = load(TUBE_CONTEXT_PATH) as TubeContext
	# Root is still setting up children during autoload _ready; add deferred
	# like the tutorial does.
	get_tree().root.add_child.call_deferred(tube_client)
	tube_client.session_created.connect(_on_session_created)
	tube_client.session_left.connect(_on_session_left)
	tube_client.error_raised.connect(_on_tube_error)
	# TubeClient creates its MultiplayerAPI in _init and installs it on the tree
	# root in _ready, so connect the peer signals on that same object now.
	var mp_api: MultiplayerAPI = tube_client.multiplayer_api
	mp_api.peer_disconnected.connect(_on_peer_disconnected)
	mp_api.connected_to_server.connect(_on_connected_to_server)
	mp_api.connection_failed.connect(_on_connection_failed)
	mp_api.server_disconnected.connect(_handle_host_gone)
	_turn_http = HTTPRequest.new()
	_turn_http.name = "TurnRequest"
	_turn_http.timeout = 8.0
	add_child(_turn_http)
	_turn_http.request_completed.connect(_on_turn_request_completed)


func _process(_delta: float) -> void:
	if _pending == "" or _pending_since_msec == 0:
		return
	var limit := HOST_TIMEOUT if _pending == "host" else JOIN_TIMEOUT
	if Time.get_ticks_msec() - _pending_since_msec < int(limit * 1000.0):
		return
	_fail_pending(_pending == "host")


func is_online() -> bool:
	if tube_client == null:
		return false
	return (in_lobby or in_match) and tube_client.state != TubeClient.State.IDLE


func my_id() -> int:
	if is_host:
		return 1
	if tube_client != null and (in_lobby or in_match or _pending != ""):
		return tube_client.peer_id
	return 1


func _context() -> TubeContext:
	if tube_client == null:
		return null
	return tube_client.context


## True when the text is 5 characters from the session ID character set.
func is_session_id_format_valid(raw: String) -> bool:
	var text := raw.strip_edges().to_upper()
	if text.length() != 5:
		return false
	var ctx := _context()
	if ctx == null or ctx.session_id_characters_set.is_empty():
		return true
	for i in 5:
		if ctx.session_id_characters_set.find(text[i]) == -1:
			return false
	return true


## Create a WebRTC session and enter the lobby. Returns "" when Tube accepted
## the request (the lobby opens on session_created) or an error text.
func host_game(username: String) -> String:
	if _pending != "":
		return "Please wait..."
	leave_game()
	if not TubeClient.is_webrtc_available():
		return "WebRTC is not available on this computer. Check the webrtc_native addon."
	local_name = _clean_name(username)
	is_host = true
	in_lobby = false
	in_match = false
	_apply_turn_servers()
	_begin_pending("host")
	tube_client.create_session()
	if _pending == "host":
		# Tube accepted the request; session_created fires when a tracker answers.
		session_id = tube_client.session_id
		return ""
	if in_lobby and is_host:
		# Local-network signaling only: Tube created the session at once.
		return ""
	return CREATE_FAIL_TEXT


## Join a session by its 5-character ID. Returns "" when the attempt started.
func join_game(raw_session_id: String, username: String) -> String:
	if _pending != "":
		return "Please wait..."
	leave_game()
	var clean_id := raw_session_id.strip_edges().to_upper()
	if clean_id.is_empty():
		return "Enter the session ID from the host."
	if clean_id.length() != 5:
		return "Session IDs have 5 characters (A-Z and 1-9)."
	if not is_session_id_format_valid(clean_id):
		return "Session IDs use only A-Z and 1-9 (no 0 or O)."
	if not TubeClient.is_webrtc_available():
		return "WebRTC is not available on this computer. Check the webrtc_native addon."
	local_name = _clean_name(username)
	is_host = false
	in_lobby = false
	in_match = false
	_apply_turn_servers()
	session_id = clean_id
	_begin_pending("join")
	tube_client.join_session(clean_id)
	if _pending == "join" and (tube_client.state == TubeClient.State.JOINING_SESSION or tube_client.state == TubeClient.State.SESSION_JOINED):
		return ""
	if in_lobby:
		return ""
	return JOIN_FAIL_TEXT


## Leave the lobby or match and close the WebRTC session.
func leave_game() -> void:
	var was_in_lobby := in_lobby
	if tube_client != null and tube_client.state != TubeClient.State.IDLE:
		_leaving = true
		tube_client.leave_session()
		_leaving = false
	_reset_local_state()
	if was_in_lobby:
		lobby_left.emit()


func get_player_list() -> Array[Dictionary]:
	var ids: Array[int] = []
	for key: Variant in players.keys():
		ids.append(int(key))
	ids.sort()
	var result: Array[Dictionary] = []
	for id: int in ids:
		var info: Dictionary = players[id]
		result.append({"id": id, "name": str(info.get("name", "Player"))})
	return result


func player_name(peer_id: int) -> String:
	if players.has(peer_id):
		var info: Dictionary = players[peer_id]
		return str(info.get("name", "Player"))
	return "Player %d" % peer_id


## Host only: change the lobby map and tell every client.
func set_map(id: String) -> void:
	if not is_host or not in_lobby:
		return
	var next_id := GameMaps.normalize(id)
	if next_id == map_id:
		return
	map_id = next_id
	mode_id = _valid_mode(map_id, mode_id)
	rpc("receive_map", map_id)
	roster_changed.emit()


## Host only: change the lobby mode and tell every client.
func set_mode(id: String) -> void:
	if not is_host or not in_lobby:
		return
	var next_mode := _valid_mode(map_id, id)
	if next_mode == mode_id:
		return
	mode_id = next_mode
	rpc("receive_mode", mode_id)
	roster_changed.emit()


## Host only: begin the match on every peer.
func start_match() -> void:
	if not is_host or not in_lobby or players.is_empty():
		return
	mode_id = _valid_mode(map_id, mode_id)
	in_lobby = false
	in_match = true
	_match_ready_peers.clear()
	rpc("client_start_match", map_id, mode_id)
	match_started.emit(map_id, mode_id, true)


## Called by Main once the match scene is loaded. When every peer has reported
## in, the host tells everyone to begin syncing (all_players_ready).
func mark_match_ready() -> void:
	if not in_match:
		return
	if is_host:
		_match_ready_peers[1] = true
		_check_match_ready()
	else:
		rpc_id(1, "client_match_ready")


func _check_match_ready() -> void:
	if not is_host or not in_match:
		return
	for id: Variant in players.keys():
		if not _match_ready_peers.has(int(id)):
			return
	_match_ready_peers.clear()
	rpc("all_ready_rpc")
	all_players_ready.emit()


## TURN relay: when on, the ICE config includes TURN servers from the tutorial's
## API (https://api.androodev.com/turn_complete) for players behind strict NATs.
func set_turn_enabled(enabled: bool) -> void:
	turn_enabled = enabled
	if not enabled:
		_apply_turn_servers()
		return
	if not _turn_servers.is_empty():
		_apply_turn_servers()
		turn_ready.emit(true)
		return
	if _turn_waiting or _turn_http == null:
		return
	_turn_waiting = true
	var err := _turn_http.request(TURN_URL)
	if err != OK:
		_turn_waiting = false
		turn_ready.emit(false)


func _apply_turn_servers() -> void:
	var ctx := _context()
	if ctx == null:
		return
	ctx.turn_servers.clear()
	if turn_enabled:
		for entry: Dictionary in _turn_servers:
			ctx.turn_servers.append(entry)


func _on_turn_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_turn_waiting = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		turn_ready.emit(false)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		turn_ready.emit(false)
		return
	var servers: Variant = (parsed as Dictionary).get("iceServers", [])
	if not (servers is Array):
		turn_ready.emit(false)
		return
	_turn_servers.clear()
	for entry: Variant in servers as Array:
		if entry is Dictionary:
			_turn_servers.append(entry as Dictionary)
	if _turn_servers.is_empty():
		turn_ready.emit(false)
		return
	_apply_turn_servers()
	turn_ready.emit(true)


# -- Tube callbacks -----------------------------------------------------------

func _begin_pending(mode: String) -> void:
	_pending = mode
	_pending_since_msec = Time.get_ticks_msec()


func _reset_local_state() -> void:
	players.clear()
	_match_ready_peers.clear()
	in_lobby = false
	in_match = false
	is_host = false
	_pending = ""
	_pending_since_msec = 0
	session_id = ""
	mode_id = "ffa"


func _fail_pending(was_host: bool) -> void:
	_cleanup_after_failure()
	join_failed.emit(CREATE_FAIL_TEXT if was_host else JOIN_FAIL_TEXT)


func _cleanup_after_failure() -> void:
	var failed_session_id := tube_client.session_id if tube_client != null else ""
	_reset_local_state()
	# Tube may still be inside its own error handling, so close the session
	# after that code has finished. The ID check skips the call if a new
	# session was started in the meantime.
	_release_tube_session.call_deferred(failed_session_id)


func _release_tube_session(expected_session_id: String) -> void:
	if tube_client != null and tube_client.state != TubeClient.State.IDLE and tube_client.session_id == expected_session_id:
		_leaving = true
		tube_client.leave_session()
		_leaving = false


func _on_session_created() -> void:
	if _pending != "host":
		return
	_pending = ""
	_pending_since_msec = 0
	session_id = tube_client.session_id
	is_host = true
	in_lobby = true
	in_match = false
	map_id = GameMaps.normalize(Game.map_id)
	mode_id = _default_mode_for(map_id)
	players = {1: {"name": local_name}}
	roster_changed.emit()
	lobby_joined.emit()


func _on_session_left() -> void:
	if _leaving:
		return
	# The host closed the session, or the link to the host dropped.
	_handle_host_gone()


func _on_tube_error(code: int, _message: String) -> void:
	if _pending == "" or code == TubeClient.SessionError.KICK_PEER_FAILED:
		return
	_fail_pending(_pending == "host")


func _handle_host_gone() -> void:
	if _leaving:
		return
	var was_match := in_match
	var was_lobby := in_lobby
	var was_pending := _pending
	if not was_match and not was_lobby and was_pending == "":
		return
	_reset_local_state()
	if was_match:
		connection_lost.emit(HOST_ENDED_TEXT)
	elif was_lobby:
		join_failed.emit(HOST_CLOSED_TEXT)
	elif was_pending == "join":
		join_failed.emit(JOIN_FAIL_TEXT)


# -- WebRTC peer callbacks ----------------------------------------------------

func _on_peer_disconnected(id: int) -> void:
	if not is_host and id == 1:
		# The host peer went away: TubeClient emits session_left for this too.
		_handle_host_gone()
		return
	if is_host:
		if players.has(id):
			var old_name := player_name(id)
			players.erase(id)
			if in_lobby:
				_broadcast_roster()
				roster_changed.emit()
			elif in_match:
				_match_ready_peers.erase(id)
				peer_left.emit(id, old_name)
				rpc("peer_left_notice", id, old_name)
				_check_match_ready()
	else:
		if in_lobby or in_match:
			var lost_name := player_name(id)
			players.erase(id)
			if in_lobby:
				roster_changed.emit()
			elif in_match:
				peer_left.emit(id, lost_name)


func _on_connected_to_server() -> void:
	if is_host:
		return
	# Same as the tutorial: announce the username to the host (peer 1).
	rpc_id(1, "register_player", local_name)


func _on_connection_failed() -> void:
	if _pending != "join":
		return
	_fail_pending(false)


# -- Lobby RPCs ---------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func client_match_ready() -> void:
	if not is_host or not in_match:
		return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1:
		return
	_match_ready_peers[id] = true
	_check_match_ready()


@rpc("authority", "call_remote", "reliable")
func all_ready_rpc() -> void:
	all_players_ready.emit()


@rpc("any_peer", "call_remote", "reliable")
func register_player(username: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0 or id == 1:
		return
	if not in_lobby or in_match:
		# No late joins: a new peer would corrupt the running match.
		rpc_id(id, "rejected", "That game is already in a match.")
		return
	if players.size() >= MAX_PLAYERS:
		rpc_id(id, "rejected", "The lobby is full.")
		return
	players[id] = {"name": _unique_name(_clean_name(username))}
	_broadcast_roster()
	roster_changed.emit()
	peer_joined.emit(id, player_name(id))


@rpc("authority", "call_remote", "reliable")
func rejected(reason: String) -> void:
	_cleanup_after_failure()
	join_failed.emit(reason)


@rpc("authority", "call_remote", "reliable")
func receive_roster(new_players: Dictionary, new_map: String, new_mode: String = "ffa") -> void:
	if in_match or is_host:
		return
	var first_time := not in_lobby
	players = new_players.duplicate(true)
	map_id = GameMaps.normalize(new_map)
	mode_id = _valid_mode(map_id, new_mode)
	in_lobby = true
	_pending = ""
	_pending_since_msec = 0
	roster_changed.emit()
	if first_time:
		lobby_joined.emit()


@rpc("authority", "call_remote", "reliable")
func receive_map(new_map: String) -> void:
	map_id = GameMaps.normalize(new_map)
	mode_id = _valid_mode(map_id, mode_id)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func receive_mode(new_mode: String) -> void:
	if not in_lobby or is_host:
		return
	mode_id = _valid_mode(map_id, new_mode)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func client_start_match(new_map: String, new_mode: String = "ffa") -> void:
	map_id = GameMaps.normalize(new_map)
	mode_id = _valid_mode(map_id, new_mode)
	in_lobby = false
	in_match = true
	match_started.emit(map_id, mode_id, false)


@rpc("authority", "call_remote", "reliable")
func peer_left_notice(peer_id: int, player_name_text: String) -> void:
	players.erase(peer_id)
	peer_left.emit(peer_id, player_name_text)
	roster_changed.emit()


func _broadcast_roster() -> void:
	if not is_host or not in_lobby:
		return
	for id: int in players.keys():
		if id == 1:
			continue
		rpc_id(id, "receive_roster", players, map_id, mode_id)


## Keep the mode valid for the map: fall back to the first multiplayer mode the
## map supports (built-in arena scenes support all four).
func _valid_mode(map: String, id: String) -> String:
	var wanted := GameModes.normalize(id, true)
	if GameMaps.supports_mode(map, wanted):
		return wanted
	return _default_mode_for(map)


func _default_mode_for(map: String) -> String:
	for candidate: String in GameModes.MULTIPLAYER_MODES:
		if GameMaps.supports_mode(map, candidate):
			return candidate
	return GameModes.FFA


func _clean_name(raw: String) -> String:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		return "Snow Kid"
	if trimmed.length() > 16:
		trimmed = trimmed.substr(0, 16)
	return trimmed


func _unique_name(base: String) -> String:
	var taken := false
	for info_variant: Variant in players.values():
		var info: Dictionary = info_variant
		if str(info.get("name", "")) == base:
			taken = true
			break
	if not taken:
		return base
	for n: int in range(2, 100):
		var candidate := "%s %d" % [base, n]
		var used := false
		for info_variant: Variant in players.values():
			var info: Dictionary = info_variant
			if str(info.get("name", "")) == candidate:
				used = true
				break
		if not used:
			return candidate
	return base
