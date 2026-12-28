class_name MatchSync
extends Node
## In-match RPC relay for multiplayer. Lives at /root/Main/MatchSync on every
## peer. Clients send to the host (peer 1); the host applies the message
## locally, relays it to the other clients and emits the matching signal.
##
## Messages:
##   state  - 20 Hz player state (position, pose flags, hearts, score)
##   throw  - a snowball throw that every peer spawns
##   hit    - a confirmed hit on a player: attacker +100 score if ko is true
##   event  - a match event such as "capture" (team = the scoring team) or
##            "match_over" (team = winner team, value = winner peer id)

signal state_received(peer_id: int, state: Dictionary)
signal throw_received(peer_id: int, mode_name: String, origin: Vector3, dir: Vector3)
signal hit_received(attacker: int, victim: int, pos: Vector3, ko: bool)
signal event_received(sender: int, kind: String, team: int, value: int)
## Free-form reliable data from the host (used for the Play of the Game clip
## choice: kind = "potg", data = {tail, length, focus_peer, title, reason}).
signal data_received(sender: int, kind: String, data: Dictionary)

var active := false


func _my_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


func _is_server() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	return multiplayer.is_server()


func _has_peer() -> bool:
	return multiplayer.has_multiplayer_peer()


func broadcast_state(state: Dictionary) -> void:
	if not active or not _has_peer():
		return
	var my := _my_id()
	state["peer"] = my
	if _is_server():
		rpc("state_rpc", my, state)
	else:
		rpc_id(1, "state_rpc", 0, state)


func broadcast_throw(mode_name: String, origin: Vector3, dir: Vector3) -> void:
	if not active or not _has_peer():
		return
	var my := _my_id()
	if _is_server():
		throw_received.emit(my, mode_name, origin, dir)
		rpc("throw_rpc", my, mode_name, origin, dir)
	else:
		rpc_id(1, "throw_rpc", 0, mode_name, origin, dir)


func broadcast_hit(attacker: int, victim: int, pos: Vector3, ko: bool) -> void:
	if not active or not _has_peer():
		return
	if _is_server():
		hit_received.emit(attacker, victim, pos, ko)
		rpc("hit_rpc", attacker, victim, pos, ko)
	else:
		rpc_id(1, "hit_rpc", attacker, victim, pos, ko)


## Match events (for example a CTF capture). Relayed by the host like hits.
## Works without a network peer too (single-peer host tests emit locally).
func broadcast_event(kind: String, team: int, value: int = 0) -> void:
	var my := _my_id()
	if not _has_peer():
		event_received.emit(my, kind, team, value)
		return
	if not active:
		return
	if _is_server():
		event_received.emit(my, kind, team, value)
		rpc("event_rpc", my, kind, team, value)
	else:
		rpc_id(1, "event_rpc", 0, kind, team, value)


## Reliable host-to-clients data message (relayed like events).
func broadcast_data(kind: String, data: Dictionary) -> void:
	if not active or not _has_peer():
		return
	var my := _my_id()
	if _is_server():
		data_received.emit(my, kind, data)
		rpc("data_rpc", my, kind, data)
	else:
		rpc_id(1, "data_rpc", 0, kind, data)


@rpc("any_peer", "call_remote", "reliable")
func data_rpc(sender: int, kind: String, data: Dictionary) -> void:
	if not active:
		return
	var from := sender
	if _is_server():
		from = multiplayer.get_remote_sender_id()
		if from <= 1:
			return
		rpc("data_rpc", from, kind, data)
	data_received.emit(from, kind, data)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func state_rpc(sender: int, state: Dictionary) -> void:
	if not active:
		return
	var from := sender
	if _is_server():
		from = multiplayer.get_remote_sender_id()
		if from <= 1:
			return
		state["peer"] = from
		rpc("state_rpc", from, state)
	state_received.emit(from, state)


@rpc("any_peer", "call_remote", "reliable")
func throw_rpc(sender: int, mode_name: String, origin: Vector3, dir: Vector3) -> void:
	if not active:
		return
	var from := sender
	if _is_server():
		from = multiplayer.get_remote_sender_id()
		if from <= 1:
			return
		rpc("throw_rpc", from, mode_name, origin, dir)
	throw_received.emit(from, mode_name, origin, dir)


@rpc("any_peer", "call_remote", "reliable")
func hit_rpc(attacker: int, victim: int, pos: Vector3, ko: bool) -> void:
	if not active:
		return
	if _is_server():
		rpc("hit_rpc", attacker, victim, pos, ko)
	hit_received.emit(attacker, victim, pos, ko)


@rpc("any_peer", "call_remote", "reliable")
func event_rpc(sender: int, kind: String, team: int, value: int) -> void:
	if not active:
		return
	var from := sender
	if _is_server():
		from = multiplayer.get_remote_sender_id()
		if from <= 1:
			return
		rpc("event_rpc", from, kind, team, value)
	event_received.emit(from, kind, team, value)
