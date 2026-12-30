class_name ReplayStore
extends RefCounted
## Replay files live in the user folder under "replays":
##   user://replays  ->  <user data>/replays  (e.g. ~/.local/share/snowball_street/replays)
##
## Files are Godot Resources (ReplayData saved as .res) named
## replay_<unix>_<id>.res, e.g. replay_1767225600_a1b2c3.res. They expire and
## are deleted automatically 30 days after they were recorded
## (ReplayData.expires_unix). "Save Replay" copies a file out of this folder
## to a folder the player picks, so the copy never expires.
##
## On the web user:// lives in the browser's IndexedDB storage, so replays still
## work for the session; the Save Replay button downloads the file to the
## player's computer and video rendering is disabled.

const REPLAYS_DIR := "user://replays"
const HIGHLIGHTS_DIR := "user://highlights"
const DAYS_KEPT := 30
const SECONDS_KEPT := DAYS_KEPT * 24 * 60 * 60

## Tests point this at a temp folder so they never touch the real replays.
static var dir_override := ""
static var highlights_dir_override := ""
## Tests point this at a temp folder so Save Replay Copy never writes to the
## player's real Documents folder.
static var exports_dir_override := ""


static func is_web() -> bool:
	return OS.has_feature("web")


static func replays_dir() -> String:
	if dir_override != "":
		return dir_override
	return REPLAYS_DIR


static func highlights_dir() -> String:
	if highlights_dir_override != "":
		return highlights_dir_override
	return HIGHLIGHTS_DIR


## Absolute path shown to the player (the user folder's replays folder).
static func replays_dir_absolute() -> String:
	var dir_path := replays_dir()
	if dir_path == "":
		return ""
	return ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("user://") else dir_path


static func highlights_dir_absolute() -> String:
	var dir_path := highlights_dir()
	if dir_path == "":
		return ""
	return ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("user://") else dir_path


## Folder for Save Replay Copy files. The whole game is playable with
## D-pad + A/B + Start/Select (no folder picker), so copies go straight to
## Documents/SnowballStreet/Replays on desktop (user://exports as fallback).
static func exports_dir() -> String:
	if exports_dir_override != "":
		return exports_dir_override
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs != "":
		return docs.path_join("SnowballStreet").path_join("Replays")
	return "user://exports"


static func exports_dir_absolute() -> String:
	var dir_path := exports_dir()
	if dir_path == "":
		return ""
	return ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("user://") else dir_path


static func ensure_dir(path: String) -> bool:
	if path == "":
		return false
	if not DirAccess.dir_exists_absolute(path):
		var err := DirAccess.make_dir_recursive_absolute(path)
		if err != OK:
			return false
	return true


## Delete replay files that are past their 30-day expiry. Safe to call on
## every menu open. Returns how many files were removed.
static func purge_expired(now_unix: int = -1) -> int:
	var dir_path := replays_dir()
	if dir_path == "" or not DirAccess.dir_exists_absolute(dir_path):
		return 0
	var now := now_unix if now_unix > 0 else int(Time.get_unix_time_from_system())
	var removed := 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and (entry.ends_with(".res") or entry.ends_with(".tres")):
			var full := dir_path.path_join(entry)
			if _is_expired_file(full, now):
				if DirAccess.remove_absolute(full) == OK:
					removed += 1
		entry = dir.get_next()
	dir.list_dir_end()
	return removed


static func _is_expired_file(path: String, now_unix: int) -> bool:
	var expires := 0
	var data := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as ReplayData
	if data != null:
		expires = data.expires_unix
		if expires <= 0 and data.created_unix > 0:
			expires = data.created_unix + SECONDS_KEPT
	if expires <= 0:
		expires = int(FileAccess.get_modified_time(path)) + SECONDS_KEPT
	return expires > 0 and expires <= now_unix


static func replay_id_for(now_unix: int, salt: String = "") -> String:
	var suffix := salt
	if suffix == "":
		suffix = "%06x" % (randi() & 0xFFFFFF)
	return "%d_%s" % [now_unix, suffix]


## Save a ReplayData Resource into the replays folder (or to `path` when
## given). Returns {ok, path, error}.
static func save_replay(data: ReplayData, path: String = "") -> Dictionary:
	if data == null:
		return {"ok": false, "path": "", "error": "No replay data."}
	var target := path
	if target == "":
		var dir_path := replays_dir()
		if not ensure_dir(dir_path):
			return {"ok": false, "path": "", "error": "Could not create the replays folder."}
		target = dir_path.path_join("replay_%s.res" % data.replay_id)
	var err := ResourceSaver.save(data, target, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		return {"ok": false, "path": target, "error": "Could not save the replay (error %d)." % err}
	return {"ok": true, "path": target, "error": ""}


static func load_replay(path: String) -> ReplayData:
	if path == "" or not FileAccess.file_exists(path):
		return null
	var res := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res is ReplayData:
		return res as ReplayData
	return null


## Newest-first list of saved replay files: [{path, file, modified, data}]
## data is loaded lazily by the caller through load_replay(path); metadata is
## read here so the library can sort and filter without keeping everything.
static func list_replays() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir_path := replays_dir()
	if dir_path == "" or not DirAccess.dir_exists_absolute(dir_path):
		return out
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and (entry.ends_with(".res") or entry.ends_with(".tres")):
			var full := dir_path.path_join(entry)
			out.append({"path": full, "file": entry, "modified": int(FileAccess.get_modified_time(full))})
		entry = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["modified"]) != int(b["modified"]):
			return int(a["modified"]) > int(b["modified"])
		return str(a["file"]) > str(b["file"])
	)
	return out


static func delete_replay(path: String) -> bool:
	if path == "":
		return false
	if DirAccess.remove_absolute(path) != OK:
		return false
	return true


## Make a copy of a replay file in a folder the player chose (desktop Save
## Replay). The copy is outside the replays folder and never expires.
static func copy_replay(source_path: String, target_path: String) -> Dictionary:
	if source_path == "" or not FileAccess.file_exists(source_path):
		return {"ok": false, "error": "The replay file was not found."}
	if target_path == "":
		return {"ok": false, "error": "No destination was chosen."}
	if source_path == target_path:
		return {"ok": true, "error": "", "path": target_path}
	var target_dir := target_path.get_base_dir()
	if target_dir != "" and not DirAccess.dir_exists_absolute(target_dir):
		var mk := DirAccess.make_dir_recursive_absolute(target_dir)
		if mk != OK:
			return {"ok": false, "error": "Could not create the destination folder."}
	var bytes := FileAccess.get_file_as_bytes(source_path)
	if bytes.is_empty():
		return {"ok": false, "error": "Could not read the replay file."}
	var file := FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write to the chosen folder."}
	file.store_buffer(bytes)
	file.close()
	return {"ok": true, "error": "", "path": target_path}


static func default_export_name(data: ReplayData, source_path: String = "") -> String:
	if source_path != "":
		return source_path.get_file()
	if data != null and data.replay_id != "":
		return "snowball_street_replay_%s.res" % data.replay_id
	return "snowball_street_replay.res"


## Save Replay / Save Replay Copy without a file dialog: copies the replay
## into exports_dir() under its default export name (a numeric suffix is added
## when a file with that name already exists). Returns {ok, path, error}.
static func save_copy_export(source_path: String, data: ReplayData) -> Dictionary:
	if source_path == "":
		return {"ok": false, "path": "", "error": "No replay file to copy."}
	var dir_path := exports_dir()
	if not ensure_dir(dir_path):
		return {"ok": false, "path": "", "error": "Could not create the exports folder."}
	var file_name := default_export_name(data, source_path)
	var target := dir_path.path_join(file_name)
	if FileAccess.file_exists(target):
		var base := file_name.get_basename()
		var ext := file_name.get_extension()
		var n := 2
		while FileAccess.file_exists(dir_path.path_join("%s_%d.%s" % [base, n, ext])):
			n += 1
		target = dir_path.path_join("%s_%d.%s" % [base, n, ext])
	var result := copy_replay(source_path, target)
	if bool(result.get("ok", false)):
		return {"ok": true, "path": target, "error": ""}
	return {"ok": false, "path": target, "error": str(result.get("error", "Unknown error"))}


static func export_bytes_to_path(path: String) -> PackedByteArray:
	if path == "" or not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)
