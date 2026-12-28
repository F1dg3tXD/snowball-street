class_name ReplayHighlights
extends RefCounted
## Turns a ReplayData into Play of the Game + highlight clips.
##
## Every event recorded in the replay (KOs/hits, captures, heart pickups) and
## the score changes between ticks are scored inside sliding 10-30 second
## windows. The best window is the Play of the Game; the next different
## windows become the other highlights. A replay shorter than 10 seconds
## becomes one clip of its whole length.
##
## Each highlight: {start, end, focus_peer, focus_name, title, reason, score}
## start/end are seconds from the start of the replay, end - start <= 30.

const WINDOW_DEFAULT := 12.0
const WINDOW_MIN := 10.0
const WINDOW_MAX := 30.0
const MAX_HIGHLIGHTS := 4


## Find highlights and store them on the replay (plus potg_index = 0).
static func compute(replay: ReplayData) -> Array:
	var out: Array = []
	if replay == null:
		return out
	if replay.events.is_empty() and replay.highlights.is_empty():
		var decoded := ReplayData.decode_events(replay.payload)
		if not decoded.is_empty():
			replay.events = decoded
	out = generate(replay)
	replay.highlights = out.duplicate(true)
	replay.potg_index = 0
	return out


static func generate(replay: ReplayData) -> Array:
	var out: Array = []
	if replay == null:
		return out
	var duration := maxf(replay.duration, 0.0)
	var ticks := replay.ticks()
	if duration <= 0.0 and not ticks.is_empty():
		duration = float((ticks[ticks.size() - 1] as Dictionary).get("t", 0.0))
	if duration <= 0.0:
		return out
	if duration <= WINDOW_MIN + 0.01:
		# Too short for a 10 s window: the whole replay is the clip.
		var focus := _default_focus(replay)
		out.append(_make_clip(replay, 0.0, duration, focus, "PLAY OF THE GAME", _summary(replay), 1.0))
		return out

	var events: Array = replay.events
	# Collect scoring candidates: events plus per-player score gains between
	# ticks (covers KOs whose event was not recorded or arrived out of order).
	var candidates: Array = []
	for ev_variant: Variant in events:
		var ev: Dictionary = ev_variant
		var kind := str(ev.get("kind", ""))
		var t := float(ev.get("t", 0.0))
		if t < 0.0 or t > duration:
			continue
		if kind == "hit" or kind == "ko":
			var value := int(ev.get("value", 1))
			candidates.append({"t": t, "kind": "hit", "peer": int(ev.get("peer", 0)), "victim": int(ev.get("victim", -1)), "weight": 6.0 if value >= 2 else 3.5})
		elif kind == "capture":
			candidates.append({"t": t, "kind": "capture", "peer": int(ev.get("peer", 0)), "weight": 10.0})
		elif kind == "heart":
			candidates.append({"t": t, "kind": "heart", "peer": int(ev.get("peer", 0)), "weight": 1.0})
	if replay.is_multiplayer:
		var last_scores: Dictionary = {}
		for tick_variant: Variant in ticks:
			var tick: Dictionary = tick_variant
			var t := float(tick.get("t", 0.0))
			var plist: Array = tick.get("players", [])
			for pi in plist.size():
				var p: Dictionary = plist[pi]
				if pi >= replay.players.size():
					continue
				var peer := int((replay.players[pi] as Dictionary).get("peer", 0))
				var sc := int(p.get("score", 0))
				var prev := int(last_scores.get(peer, sc))
				if sc > prev:
					candidates.append({"t": t, "kind": "hit", "peer": peer, "victim": -1, "weight": 3.0})
				last_scores[peer] = maxi(prev, sc)
	if candidates.is_empty():
		# Nothing scored: show the final stretch with the local player.
		var focus := _default_focus(replay)
		var start := maxf(0.0, duration - WINDOW_DEFAULT)
		out.append(_make_clip(replay, start, duration, focus, "PLAY OF THE GAME", "Best moment of the match", 0.1))
		return out
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))

	# Try every candidate as a window start anchor. Windows are placed so the
	# key event sits near the middle when possible, and always inside
	# [0, duration] with length 10-30 s (12 s preferred, longer when the best
	# chain of events needs it up to 30 s).
	var best: Dictionary = {}
	var best_score := -1.0
	var windows: Array = []
	for anchor_variant: Variant in candidates:
		var anchor: Dictionary = anchor_variant
		var t0 := float(anchor["t"])
		for length_variant: float in [WINDOW_DEFAULT, 18.0, 24.0, WINDOW_MAX]:
			var length := minf(length_variant, duration)
			var start := clampf(t0 - length * 0.5, 0.0, maxf(0.0, duration - length))
			var end := start + length
			if end - start > WINDOW_MAX + 0.001:
				start = end - WINDOW_MAX
			var window := _score_window(replay, candidates, start, end)
			var key := "%.2f|%.2f|%d" % [start, end, int(window["focus"])]
			var existing := -1
			for wi in windows.size():
				var w: Dictionary = windows[wi]
				if str(w["key"]) == key:
					existing = wi
					break
			if existing >= 0:
				continue
			window["key"] = key
			window["start"] = start
			window["end"] = end
			windows.append(window)
			# Slight preference for shorter windows so a 12 s burst beats a
			# 30 s clip with the same score.
			var rank := float(window["score"]) * (1.0 + 0.08 * (1.0 - length / WINDOW_MAX))
			if rank > best_score:
				best_score = rank
				best = window
	windows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	if best.is_empty():
		best = windows[0]
	var chosen: Array = []
	for w_variant: Variant in windows:
		var w: Dictionary = w_variant
		if chosen.size() >= MAX_HIGHLIGHTS:
			break
		var overlaps := false
		for c_variant: Variant in chosen:
			var c: Dictionary = c_variant
			var a0 := float(c["start"])
			var a1 := float(c["end"])
			var b0 := float(w["start"])
			var b1 := float(w["end"])
			var overlap := minf(a1, b1) - maxf(a0, b0)
			var shorter := minf(a1 - a0, b1 - b0)
			# Clips with the same star and heavy overlap are duplicates.
			if int(c["focus"]) == int(w["focus"]) and overlap > shorter * 0.45:
				overlaps = true
				break
		if overlaps:
			continue
		chosen.append(w)
	# Make sure the overall best window is always the first (Play of the Game).
	for i in chosen.size():
		if str((chosen[i] as Dictionary)["key"]) == str(best["key"]):
			if i > 0:
				var best_window: Dictionary = chosen[i]
				chosen.remove_at(i)
				chosen.push_front(best_window)
			break
	for i in chosen.size():
		var w: Dictionary = chosen[i]
		var focus := int(w["focus"])
		var title := "PLAY OF THE GAME" if i == 0 else _title_for(w)
		out.append(_make_clip(replay, float(w["start"]), float(w["end"]), focus, title, str(w["reason"]), float(w["score"])))
	return out


static func _score_window(replay: ReplayData, candidates: Array, start: float, end: float) -> Dictionary:
	var score_by_peer: Dictionary = {}
	var events_by_peer: Dictionary = {}
	var total := 0.0
	for c_variant: Variant in candidates:
		var c: Dictionary = c_variant
		var t := float(c["t"])
		if t < start - 0.001 or t > end + 0.001:
			continue
		var peer := int(c["peer"])
		var dist := absf(t - (start + end) * 0.5)
		var recency := 1.0 - 0.35 * clampf(dist / maxf((end - start), 0.01), 0.0, 1.0)
		var pts := float(c["weight"]) * recency
		# Events that chain close together are worth more (multi-KO).
		score_by_peer[peer] = float(score_by_peer.get(peer, 0.0)) + pts
		total += pts
		if not events_by_peer.has(peer):
			events_by_peer[peer] = []
		(events_by_peer[peer] as Array).append(c)
	var focus := _default_focus(replay)
	var best_peer_score := -1.0
	for peer_variant: Variant in score_by_peer.keys():
		var peer := int(peer_variant)
		var sc := float(score_by_peer[peer])
		if sc > best_peer_score:
			best_peer_score = sc
			focus = peer
	# Prefer the player who actually won when scores are close.
	if replay.winner_peer >= 0 and score_by_peer.has(replay.winner_peer):
		var win_score := float(score_by_peer[replay.winner_peer])
		if win_score >= best_peer_score * 0.72:
			focus = replay.winner_peer
			best_peer_score = win_score
	var own: Array = events_by_peer.get(focus, [])
	# A small bonus when the window's star has several scoring events.
	var chain_bonus := 1.0 + 0.12 * maxf(0.0, float(own.size() - 1.0))
	var reason := _reason_for(replay, focus, own)
	var own_hits := 0
	var own_caps := 0
	for ev_variant: Variant in own:
		var ev: Dictionary = ev_variant
		match str(ev.get("kind", "")):
			"hit", "ko":
				own_hits += 1
			"capture":
				own_caps += 1
	return {"score": best_peer_score * chain_bonus + total * 0.15, "focus": focus, "reason": reason, "hits": own_hits, "caps": own_caps}


static func _reason_for(replay: ReplayData, focus: int, own_events: Array) -> String:
	var hits := 0
	var caps := 0
	var hearts := 0
	for ev_variant: Variant in own_events:
		var ev: Dictionary = ev_variant
		match str(ev.get("kind", "")):
			"hit", "ko":
				hits += 1
			"capture":
				caps += 1
			"heart":
				hearts += 1
	var parts: Array[String] = []
	if caps > 0:
		parts.append("%d flag capture%s" % [caps, "" if caps == 1 else "s"])
	if hits > 0:
		parts.append("%d knockout%s" % [hits, "" if hits == 1 else "s"])
	if hits == 0 and caps == 0 and hearts > 0:
		parts.append("stayed in the fight")
	if parts.is_empty():
		parts.append("top plays of the match")
	return "  •  ".join(PackedStringArray(parts))


static func _title_for(window: Dictionary) -> String:
	if int(window.get("caps", 0)) > 0:
		return "FLAG HERO"
	var hits := int(window.get("hits", 0))
	if hits >= 2:
		return "MULTI-KNOCKOUT"
	if hits == 1:
		return "BIG KNOCKOUT"
	return "HIGHLIGHT"


static func _summary(replay: ReplayData) -> String:
	var parts: Array[String] = []
	if replay.kos > 0:
		parts.append("%d KO%s" % [replay.kos, "" if replay.kos == 1 else "s"])
	if replay.score > 0:
		parts.append("%d points" % replay.score)
	if parts.is_empty():
		parts.append("Full replay")
	return "  •  ".join(PackedStringArray(parts))


static func _default_focus(replay: ReplayData) -> int:
	var local := replay.local_peer()
	if replay.player_index(local) >= 0:
		return local
	if replay.winner_peer >= 0 and replay.player_index(replay.winner_peer) >= 0:
		return replay.winner_peer
	if not replay.players.is_empty():
		return int((replay.players[0] as Dictionary).get("peer", 1))
	return 1


static func _make_clip(replay: ReplayData, start: float, end: float, focus_peer: int, title: String, reason: String, score: float) -> Dictionary:
	var clamped_start := clampf(start, 0.0, maxf(0.0, replay.duration))
	var clamped_end := clampf(end, clamped_start, minf(replay.duration, clamped_start + WINDOW_MAX))
	if clamped_end <= clamped_start:
		clamped_end = minf(replay.duration, clamped_start + WINDOW_MAX)
	return {
		"start": clamped_start,
		"end": clamped_end,
		"focus_peer": focus_peer,
		"focus_name": replay.player_name(focus_peer),
		"title": title,
		"reason": reason,
		"score": score,
	}
