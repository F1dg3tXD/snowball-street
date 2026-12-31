class_name Leaderboard
extends RefCounted
## Local high score table for Infinite Dungeon. Top 10 runs are saved as JSON in
## user://leaderboard.cfg (tests point path_override at a temp file). Rank 0 is
## the best score; submit() returns the saved entry's rank, or -1 when the run
## did not make the table.

const DEFAULT_PATH := "user://leaderboard.cfg"
const MAX_ENTRIES := 10

static var path_override := ""


static func _path() -> String:
	return path_override if path_override != "" else DEFAULT_PATH


static func _sort(entries: Array[Dictionary]) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a.get("score", 0))
		var sb := int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		var wa := int(a.get("wave", 1))
		var wb := int(b.get("wave", 1))
		if wa != wb:
			return wa > wb
		return int(a.get("time", 0)) > int(b.get("time", 0))
	)


## Saved entries, best first (up to MAX_ENTRIES).
static func load_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := _path()
	if not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var raw := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Array):
		return out
	for item: Variant in parsed as Array:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		out.append({
			"name": str(d.get("name", "Snow Kid")),
			"score": maxi(0, int(d.get("score", 0))),
			"wave": maxi(1, int(d.get("wave", 1))),
			"kos": maxi(0, int(d.get("kos", 0))),
			"time": maxi(0, int(d.get("time", 0))),
			"date": str(d.get("date", "")),
		})
	_sort(out)
	if out.size() > MAX_ENTRIES:
		out.resize(MAX_ENTRIES)
	return out


## Add a run to the table and save it. Returns its 0-based rank (0 = best) or
## -1 when the run did not beat the table (or the file could not be saved).
static func submit(player_name: String, score: int, wave_num: int, kos: int, seconds: int) -> int:
	var entries := load_entries()
	var clean_name := player_name.strip_edges()
	if clean_name == "":
		clean_name = "Snow Kid"
	var entry := {
		"name": clean_name.substr(0, 16),
		"score": maxi(0, score),
		"wave": maxi(1, wave_num),
		"kos": maxi(0, kos),
		"time": maxi(0, seconds),
		"date": Time.get_date_string_from_system(),
	}
	entries.append(entry)
	_sort(entries)
	var rank := entries.find(entry)
	if rank >= MAX_ENTRIES:
		return -1
	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)
	if not _save(entries):
		return -1
	return rank


static func best_score() -> int:
	var entries := load_entries()
	return int(entries[0]["score"]) if not entries.is_empty() else 0


static func best_entry() -> Dictionary:
	var entries := load_entries()
	return entries[0] if not entries.is_empty() else {}


static func clear() -> void:
	var path := _path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _save(entries: Array[Dictionary]) -> bool:
	var file := FileAccess.open(_path(), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(entries, "\t"))
	file.close()
	return true
