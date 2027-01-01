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
## Emitted on every peer when a finished round is over and the lobby is back
## (host: after return_to_lobby; clients: when the host sends everyone back).
signal returned_to_lobby
## Emitted when a match could not start (mod map missing, web player, timeout).
signal start_failed(reason: String)
## Emitted when the mod map transfer progress changes (lobby refreshes).
signal start_progress_changed

const TUBE_CONTEXT_PATH := "res://scripts/net/tube_context.tres"
const TURN_URL := "https://api.androodev.com/turn_complete"
const MAX_PLAYERS := GameModes.MAX_PLAYERS
const HOST_TIMEOUT := 10.0
const JOIN_TIMEOUT := 25.0
const CREATE_FAIL_TEXT := "Could not create a session. Check your internet connection and try again."
const JOIN_FAIL_TEXT := "Could not join that session. Check the session ID and try again."
const HOST_ENDED_TEXT := "The host ended the session."
const HOST_CLOSED_TEXT := "The host closed the lobby."
## Host -> client mod map transfer: chunk size and limits.
const MOD_CHUNK_SIZE := 8192
const MAX_MOD_BYTES := 64 * 1024 * 1024
const MOD_START_TIMEOUT := 45.0

var players: Dictionary = {}
## Display info of the lobby map sent by the host, so clients can name a host
## mod map before they have downloaded it.
var map_meta: Dictionary = {"name": "", "author": ""}
## True right after a round returns everyone to the lobby (menu shows a note).
var just_returned := false
var map_id := "street"
## Multiplayer mode chosen by the host (ffa, tdm, koth, ctf, coop).
var mode_id := "ffa"
## Host-chosen custom map seed for procedural modes (0 = random).
var match_seed := 0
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
# Host side of a mod-map match start.
var _start_busy := false
var _start_started_msec := 0
var _mod_pck_bytes := PackedByteArray()
var _mod_ready_peers: Dictionary = {}
# Client side: {id, total, received, chunks: Array[PackedByteArray], hash}
var _mod_transfer: Dictionary = {}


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
	if _start_busy and Time.get_ticks_msec() - _start_started_msec > int(MOD_START_TIMEOUT * 1000.0):
		_abort_start("The mod map transfer timed out.")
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


## Map title for the lobby and HUD. Host mod maps the client has not
## downloaded yet use the name sent by the host.
func has_web_players() -> bool:
	for id_variant: Variant in players.keys():
		if int(id_variant) == 1:
			continue
		var info: Dictionary = players[id_variant]
		if bool(info.get("web", false)):
			return true
	return false


func map_title() -> String:
	if GameMaps.has_map(map_id):
		return GameMaps.display_name(map_id)
	var sent_name := str(map_meta.get("name", ""))
	if sent_name != "":
		return sent_name
	return GameMaps.label_for(map_id)


func map_author() -> String:
	if GameMaps.has_map(map_id):
		return GameMaps.author_of(map_id)
	return str(map_meta.get("author", ""))


## True when the lobby map is a host mod map that is not installed here yet.
func map_needs_download() -> bool:
	return map_id != "" and not GameMaps.has_map(map_id)


## True while the host is sending a mod map to the other players.
func is_start_busy() -> bool:
	return _start_busy


func is_receiving_mod() -> bool:
	return not _mod_transfer.is_empty()


func mod_transfer_progress() -> float:
	if _mod_transfer.is_empty():
		return 0.0
	return clampf(float(_mod_transfer.get("received", 0)) / maxf(1.0, float(_mod_transfer.get("total", 1))), 0.0, 1.0)


## Lobby status line while a mod map transfer is running ("" when idle).
func start_progress_text() -> String:
	if _start_busy:
		var total := maxi(0, players.size() - 1)
		var ready := 0
		for id_variant: Variant in _mod_ready_peers.keys():
			if int(id_variant) != 1:
				ready += 1
		return "Sending the mod map to the other players...  (%d / %d ready)" % [mini(ready, total), total]
	if not _mod_transfer.is_empty():
		var received := int(_mod_transfer.get("received", 0))
		var total_bytes := maxi(1, int(_mod_transfer.get("total", 1)))
		return "Downloading the host's mod map...  %d / %d KB" % [received / 1024, total_bytes / 1024]
	return ""


func _set_map_meta(map_name_text: String, map_author_text: String) -> void:
	map_meta = {"name": map_name_text, "author": map_author_text}
	if map_author_text == "" and GameMaps.has_map(map_id):
		map_meta["author"] = GameMaps.author_of(map_id)
	if map_name_text == "" and GameMaps.has_map(map_id):
		map_meta["name"] = GameMaps.display_name(map_id)


## Host only: change the lobby map and tell every client. Any installed mod
## map can be picked: when the match starts the host sends its .pck to the
## other players automatically.
func set_map(id: String) -> void:
	if not is_host or not in_lobby or _start_busy:
		return
	var next_id := GameMaps.normalize(id)
	if next_id == map_id:
		return
	map_id = next_id
	mode_id = _valid_mode(map_id, mode_id)
	if GameMaps.has_map(map_id):
		_set_map_meta(GameMaps.display_name(map_id), GameMaps.author_of(map_id))
	rpc("receive_map", map_id, str(map_meta.get("name", "")), str(map_meta.get("author", "")), mode_id)
	roster_changed.emit()


## Host only: change the lobby mode and tell every client.
func set_mode(id: String) -> void:
	if not is_host or not in_lobby or _start_busy:
		return
	var next_mode := _valid_mode(map_id, id)
	if next_mode == mode_id:
		return
	mode_id = next_mode
	rpc("receive_mode", mode_id)
	roster_changed.emit()


## Host only: choose the custom map seed for procedural modes (0 = random)
## and share it with every client right away.
func set_match_seed(value: int) -> void:
	if not is_host or not in_lobby or _start_busy:
		return
	var next_seed := clampi(value, 0, 999999999)
	if next_seed == match_seed:
		return
	match_seed = next_seed
	rpc("receive_seed", match_seed)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func receive_seed(new_seed: int) -> void:
	if is_host:
		return
	match_seed = clampi(new_seed, 0, 999999999)
	roster_changed.emit()


## Host only: begin the match on every peer. Built-in maps start at once;
## mod maps first send the host's .pck and a SHA-256 fingerprint of the mod
## files to every client (see client_mod_begin / client_mod_request /
## client_mod_chunk / client_mod_ready) and start as soon as all of them are
## ready. A client with a same-id mod compares its own files to the
## fingerprint and refuses a different version instead of desyncing.
func start_match() -> void:
	if _start_busy or not is_host or not in_lobby or players.size() < 2:
		return
	mode_id = _valid_mode(map_id, mode_id)
	if mode_id == GameModes.COOP or not GameMaps.is_mod(map_id):
		_launch_match()
		return
	if OS.has_feature("web"):
		# The web build has no access to user mod folders and cannot load a
		# mod pack sent by a desktop host either.
		start_failed.emit("Mod maps are not available in the web version.")
		return
	for id_variant: Variant in players.keys():
		var id := int(id_variant)
		if id == 1:
			continue
		var info: Dictionary = players[id]
		if bool(info.get("web", false)):
			start_failed.emit("Can't start on a mod map: %s is on the web version, which cannot load mod maps." % player_name(id))
			return
	var packed := GameMaps.mod_pack_bytes(map_id)
	if not bool(packed.get("ok", false)):
		start_failed.emit("Could not prepare the mod map: %s" % str(packed.get("error", "unknown error")))
		return
	_mod_pck_bytes = packed.get("bytes", PackedByteArray()) as PackedByteArray
	if _mod_pck_bytes.is_empty():
		start_failed.emit("Could not prepare the mod map: the .pck file is empty.")
		return
	var pack_hash := GameMaps.mod_content_fingerprint(map_id)
	if pack_hash == "":
		start_failed.emit("Could not prepare the mod map: its files could not be read.")
		return
	_start_busy = true
	_start_started_msec = Time.get_ticks_msec()
	_mod_ready_peers.clear()
	_mod_ready_peers[1] = true
	var sent_name := str(map_meta.get("name", GameMaps.display_name(map_id)))
	var sent_author := str(map_meta.get("author", GameMaps.author_of(map_id)))
	for id_variant: Variant in players.keys():
		var id := int(id_variant)
		if id == 1:
			continue
		rpc_id(id, "client_mod_begin", map_id, mode_id, sent_name, sent_author, _mod_pck_bytes.size(), pack_hash)
	start_progress_changed.emit()


func _launch_match() -> void:
	_start_busy = false
	_mod_pck_bytes = PackedByteArray()
	_mod_ready_peers.clear()
	in_lobby = false
	in_match = true
	_match_ready_peers.clear()
	rpc("client_start_match", map_id, mode_id, str(map_meta.get("name", "")), str(map_meta.get("author", "")), match_seed)
	start_progress_changed.emit()
	match_started.emit(map_id, mode_id, true)


func _abort_start(reason: String, notify_clients: bool = true) -> void:
	if not _start_busy:
		if reason != "":
			start_failed.emit(reason)
		return
	_start_busy = false
	_mod_pck_bytes = PackedByteArray()
	_mod_ready_peers.clear()
	if notify_clients and in_lobby:
		rpc("client_mod_abort", reason)
	start_progress_changed.emit()
	start_failed.emit(reason)


func _check_mod_start_complete() -> void:
	if not is_host or not _start_busy:
		return
	if players.size() < 2:
		_abort_start("Everyone else left the lobby.")
		return
	for id_variant: Variant in players.keys():
		if not _mod_ready_peers.has(int(id_variant)):
			return
	_launch_match()


## Everyone goes back to the lobby after a finished round instead of the main
## menu: the Tube session stays alive, so the host can pick the next map/mode
## and start the next round right away. Host only (clients follow the RPC).
func return_to_lobby() -> void:
	if not is_host or not in_match:
		return
	rpc("client_return_to_lobby")
	_enter_lobby_after_match()


@rpc("authority", "call_remote", "reliable")
func client_return_to_lobby() -> void:
	if is_host or not in_match:
		return
	_enter_lobby_after_match()


## Client: the PLAY AGAIN button on the result screen asks the host to return
## everyone to the lobby now instead of waiting for the recap timer.
func request_return_to_lobby() -> void:
	if is_host or not in_match:
		return
	rpc_id(1, "host_request_return_to_lobby")


@rpc("any_peer", "call_remote", "reliable")
func host_request_return_to_lobby() -> void:
	if not is_host or not in_match:
		return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1:
		return
	return_to_lobby()


func _enter_lobby_after_match() -> void:
	in_match = false
	in_lobby = true
	just_returned = true
	_match_ready_peers.clear()
	_start_busy = false
	_mod_pck_bytes = PackedByteArray()
	_mod_ready_peers.clear()
	_mod_transfer.clear()
	returned_to_lobby.emit()
	start_progress_changed.emit()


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
	_mod_ready_peers.clear()
	_mod_transfer.clear()
	_mod_pck_bytes = PackedByteArray()
	_start_busy = false
	_start_started_msec = 0
	map_meta = {"name": "", "author": ""}
	just_returned = false
	in_lobby = false
	in_match = false
	is_host = false
	_pending = ""
	_pending_since_msec = 0
	session_id = ""
	mode_id = "ffa"
	match_seed = 0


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
	_set_map_meta(GameMaps.display_name(map_id), GameMaps.author_of(map_id))
	players = {1: {"name": local_name, "web": OS.has_feature("web")}}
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
				if _start_busy:
					_check_mod_start_complete()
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
	rpc_id(1, "register_player", local_name, OS.has_feature("web"))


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
func register_player(username: String, web: bool = false) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0 or id == 1:
		return
	if not in_lobby or in_match or _start_busy:
		# No late joins: a new peer would corrupt the running match.
		rpc_id(id, "rejected", "That game is already in a match.")
		return
	if players.size() >= MAX_PLAYERS:
		rpc_id(id, "rejected", "The lobby is full.")
		return
	if web and GameMaps.is_mod(map_id):
		rpc_id(id, "rejected", "The host picked a mod map. Mod maps cannot be loaded in the web version.")
		return
	players[id] = {"name": _unique_name(_clean_name(username)), "web": web}
	_broadcast_roster()
	roster_changed.emit()
	peer_joined.emit(id, player_name(id))


@rpc("authority", "call_remote", "reliable")
func rejected(reason: String) -> void:
	_cleanup_after_failure()
	join_failed.emit(reason)


@rpc("authority", "call_remote", "reliable")
func receive_roster(new_players: Dictionary, new_map: String, new_mode: String = "ffa", map_name: String = "", map_author: String = "", new_seed: int = 0) -> void:
	if in_match or is_host:
		return
	var first_time := not in_lobby
	players = new_players.duplicate(true)
	map_id = _accept_map_id(new_map)
	_set_map_meta(map_name, map_author)
	mode_id = _valid_mode(map_id, new_mode)
	match_seed = clampi(new_seed, 0, 999999999)
	in_lobby = true
	_pending = ""
	_pending_since_msec = 0
	roster_changed.emit()
	if first_time:
		lobby_joined.emit()


@rpc("authority", "call_remote", "reliable")
func receive_map(new_map: String, map_name: String = "", map_author: String = "", new_mode: String = "") -> void:
	if not in_lobby or in_match or is_host:
		return
	map_id = _accept_map_id(new_map)
	_set_map_meta(map_name, map_author)
	mode_id = _valid_mode(map_id, new_mode if new_mode != "" else mode_id)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func receive_mode(new_mode: String) -> void:
	if not in_lobby or is_host:
		return
	mode_id = _valid_mode(map_id, new_mode)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func client_start_match(new_map: String, new_mode: String = "ffa", map_name: String = "", map_author: String = "", new_seed: int = 0) -> void:
	map_id = _accept_map_id(new_map)
	_set_map_meta(map_name, map_author)
	mode_id = _valid_mode(map_id, new_mode)
	match_seed = clampi(new_seed, 0, 999999999)
	_mod_transfer.clear()
	in_lobby = false
	in_match = true
	match_started.emit(map_id, mode_id, false)


# -- Mod map transfer (host -> clients) ----------------------------------------

## Error text for client_mod_ready when this client's own copy of `mod_id`
## does not match the host's mod fingerprint, or "" when it matches (or the
## check does not apply: built-in maps, unknown maps, empty hash).
func _mod_mismatch_error(mod_id: String, pack_hash: String) -> String:
	if pack_hash == "" or not GameMaps.has_map(mod_id) or not GameMaps.is_mod(mod_id):
		return ""
	if GameMaps.mod_content_fingerprint(mod_id) == pack_hash:
		return ""
	return "different version of the mod map '%s' on this PC; update or remove your local copy and restart the game" % mod_id


## Host tells a client a mod map match is starting. If the client already has
## the mod, it checks that its copy has the same files as the host's (the
## SHA-256 fingerprint `pack_hash`) and answers ready, or refuses instead of
## playing on a different same-id version. Otherwise it requests the .pck
## chunks.
@rpc("authority", "call_remote", "reliable")
func client_mod_begin(mod_id: String, new_mode: String, map_name: String, map_author: String, total_bytes: int, pack_hash: String) -> void:
	if is_host or not in_lobby or in_match:
		return
	map_id = _accept_map_id(mod_id)
	_set_map_meta(map_name, map_author)
	mode_id = GameModes.normalize(new_mode, true) if not GameMaps.has_map(mod_id) else _valid_mode(mod_id, new_mode)
	if GameMaps.has_map(mod_id):
		var mismatch := _mod_mismatch_error(mod_id, pack_hash)
		if mismatch != "":
			rpc_id(1, "client_mod_ready", false, mismatch, 0)
			return
		rpc_id(1, "client_mod_ready", true, "", 0)
		return
	if OS.has_feature("web"):
		rpc_id(1, "client_mod_ready", false, "mod maps cannot be loaded in the web version", 0)
		return
	if total_bytes <= 0 or total_bytes > MAX_MOD_BYTES:
		rpc_id(1, "client_mod_ready", false, "invalid mod file size", 0)
		return
	_mod_transfer = {"id": mod_id, "total": total_bytes, "received": 0, "chunks": [], "hash": pack_hash}
	start_progress_changed.emit()
	rpc_id(1, "client_mod_request", 0)


## Host answers a chunk request with the bytes at `offset`.
@rpc("any_peer", "call_remote", "reliable")
func client_mod_request(offset: int) -> void:
	if not is_host or not in_lobby or not _start_busy:
		return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1 or not players.has(id):
		return
	if offset < 0 or offset >= _mod_pck_bytes.size():
		return
	var end := mini(offset + MOD_CHUNK_SIZE, _mod_pck_bytes.size())
	var chunk := _mod_pck_bytes.slice(offset, end)
	rpc_id(id, "client_mod_chunk", offset, chunk)


@rpc("authority", "call_remote", "reliable")
func client_mod_chunk(offset: int, chunk: PackedByteArray) -> void:
	if _mod_transfer.is_empty() or chunk.is_empty():
		return
	var total := int(_mod_transfer.get("total", 0))
	var received := int(_mod_transfer.get("received", 0))
	if offset != received or received + chunk.size() > total:
		_mod_transfer.clear()
		rpc_id(1, "client_mod_ready", false, "the mod file transfer was corrupted", 0)
		start_progress_changed.emit()
		return
	(_mod_transfer["chunks"] as Array).append(chunk)
	received += chunk.size()
	_mod_transfer["received"] = received
	start_progress_changed.emit()
	if received < total:
		rpc_id(1, "client_mod_request", received)
		return
	var mod_id := str(_mod_transfer.get("id", ""))
	var chunks: Array = _mod_transfer.get("chunks", [])
	var expected_hash := str(_mod_transfer.get("hash", ""))
	_mod_transfer.clear()
	var bytes := PackedByteArray()
	for chunk_variant: Variant in chunks:
		bytes.append_array(chunk_variant as PackedByteArray)
	var result: Dictionary
	if bytes.size() != total:
		result = {"ok": false, "error": "the mod file transfer was incomplete", "path": ""}
	else:
		result = GameMaps.install_received_pck(mod_id, bytes)
	if bool(result.get("ok", false)) and expected_hash != "" and GameMaps.mod_content_fingerprint(mod_id) != expected_hash:
		# The pack did not unpack to the host's files: remove the bad pack
		# again so it cannot block later joins with a same-id mismatch.
		var bad_path := str(result.get("path", ""))
		if bad_path != "" and FileAccess.file_exists(bad_path):
			DirAccess.remove_absolute(bad_path)
		GameMaps.reload_mods()
		result = {"ok": false, "error": "the installed mod map does not match the host's copy", "path": bad_path}
	start_progress_changed.emit()
	if bool(result.get("ok", false)):
		rpc_id(1, "client_mod_ready", true, "", total)
	else:
		rpc_id(1, "client_mod_ready", false, str(result.get("error", "could not install the mod")), total)


@rpc("any_peer", "call_remote", "reliable")
func client_mod_ready(has_mod: bool, error_text: String = "", _bytes_count: int = 0) -> void:
	if not is_host or not _start_busy:
		return
	var id := multiplayer.get_remote_sender_id()
	if id <= 1 or not players.has(id):
		return
	if not has_mod:
		_abort_start("Could not send the mod map to %s: %s" % [player_name(id), error_text if error_text != "" else "unknown error"])
		return
	_mod_ready_peers[id] = true
	start_progress_changed.emit()
	_check_mod_start_complete()


@rpc("authority", "call_remote", "reliable")
func client_mod_abort(reason: String) -> void:
	_mod_transfer.clear()
	start_progress_changed.emit()
	if reason != "":
		start_failed.emit(reason)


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
		rpc_id(id, "receive_roster", players, map_id, mode_id, str(map_meta.get("name", "")), str(map_meta.get("author", "")), match_seed)


## Keep a map id as sent by the host, even when this client does not have the
## mod yet (the mod is downloaded when the match starts).
func _accept_map_id(raw: String) -> String:
	if raw == "":
		return map_id
	return raw


## Keep the mode valid for the map: fall back to the first multiplayer mode the
## map supports (built-in arena scenes support all four). A host mod map this
## client does not have uses the host's mode as-is.
func _valid_mode(map: String, id: String) -> String:
	var wanted := GameModes.normalize(id, true)
	if not GameMaps.has_map(map):
		return wanted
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
