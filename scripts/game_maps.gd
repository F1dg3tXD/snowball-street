class_name GameMaps
extends RefCounted
## Registry of playable maps. Built-in maps have two parts: a theme (sky,
## ground, cover mix and scenery used by the infinite streamed lane) and a real
## arena scene stored in res://maps/<id>.tscn (the free-area map used by
## multiplayer and arena survival).
##
## Mod maps live in res://mods/<folder>/ and follow mods/ModHelp.txt: a scene
## file plus a map.gd text file with MapName, MapAuthor, MapScene and MapTypes.
## A mod map is offered for a mode when the mode is listed in MapTypes AND the
## scene holds the entities that mode needs (see GameModes.required_features).

const ORDER: Array[String] = ["street", "park", "plaza"]
const MODS_DIR := "res://mods"

const MAPS := {
	"street": {
		"name": "Snowball Street",
		"tagline": "A snowy neighborhood block: crossroad, parked cars, snowbanks and houses all around.",
		"scene": "res://maps/street.tscn",
		"author": "Built-in (AI-built)",
		"types": ["infinite", "arena", "koth", "ctf", "tdm", "ffa"],
		"accent": Color("3a86ff"),
		"sky_top": Color("5aa9ff"),
		"sky_horizon": Color("d7edff"),
		"ground_horizon": Color("eef6ff"),
		"ground_bottom": Color("dbe9fb"),
		"ambient": Color(0.78, 0.87, 1.0),
		"ambient_energy": 0.72,
		"fog": Color(0.84, 0.93, 1.0),
		"fog_density": 0.006,
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.25,
		"snow_tint": Color(1.0, 1.0, 1.0, 0.95),
		"ground": Color("eef6ff"),
		"road": Color("b6c8dd"),
		"tracks": true,
		"track": Color("a7b9ce"),
		"sidewalk": Color("e6edf5"),
		"curb": Color("a3b4c8"),
		"edge_line": Color("f8fbff"),
		"center_style": "dashes",
		"center_width": 10.0,
		"scenery": "street",
		"cover_kinds": {"snowbank": 46, "car": 30, "bin": 24},
		"extra_covers": 2,
	},
	"park": {
		"name": "Frozen Park",
		"tagline": "A pine park block around a frozen pond: snow forts, benches and snowy trails.",
		"scene": "res://maps/park.tscn",
		"author": "Built-in (AI-built)",
		"types": ["infinite", "arena", "koth", "ctf", "tdm", "ffa"],
		"accent": Color("2ec4b6"),
		"sky_top": Color("6d7ce0"),
		"sky_horizon": Color("ffd9ec"),
		"ground_horizon": Color("e9f6f4"),
		"ground_bottom": Color("cfe9ea"),
		"ambient": Color(0.86, 0.86, 1.0),
		"ambient_energy": 0.70,
		"fog": Color(0.93, 0.88, 0.98),
		"fog_density": 0.007,
		"sun_color": Color(1.0, 0.86, 0.82),
		"sun_energy": 1.15,
		"snow_tint": Color(1.0, 0.98, 1.0, 0.95),
		"ground": Color("e6f5f2"),
		"road": Color("bfe0ee"),
		"tracks": false,
		"track": Color("a9d2e6"),
		"sidewalk": Color("dff1ee"),
		"curb": Color("9cc9c4"),
		"edge_line": Color("f8fbff"),
		"center_style": "ice",
		"center_width": 9.0,
		"scenery": "park",
		"cover_kinds": {"snowbank": 34, "fort": 28, "bench": 24, "bin": 14},
		"extra_covers": 2,
	},
	"plaza": {
		"name": "Festival Plaza",
		"tagline": "A winter market square with gift stacks, snow forts and glowing stalls.",
		"scene": "res://maps/plaza.tscn",
		"author": "Built-in (AI-built)",
		"types": ["infinite", "arena", "koth", "ctf", "tdm", "ffa"],
		"accent": Color("ff9f1c"),
		"sky_top": Color("5b4b9e"),
		"sky_horizon": Color("ffb37b"),
		"ground_horizon": Color("fff0df"),
		"ground_bottom": Color("f2d9c4"),
		"ambient": Color(1.0, 0.88, 0.82),
		"ambient_energy": 0.68,
		"fog": Color(1.0, 0.86, 0.74),
		"fog_density": 0.007,
		"sun_color": Color(1.0, 0.84, 0.66),
		"sun_energy": 1.2,
		"snow_tint": Color(1.0, 0.97, 0.92, 0.95),
		"ground": Color("f6e7d8"),
		"road": Color("d9b99b"),
		"tracks": false,
		"track": Color("c8a688"),
		"sidewalk": Color("f3e3d3"),
		"curb": Color("b88f72"),
		"edge_line": Color("fff6ea"),
		"center_style": "pavers",
		"center_width": 11.0,
		"scenery": "plaza",
		"cover_kinds": {"snowbank": 26, "gift": 30, "fort": 26, "bin": 18},
		"extra_covers": 2,
	},
}

const EMPTY_FEATURES := {
	"ok": false,
	"stream": false,
	"ffa_spawn": 0,
	"team_spawn_red": 0,
	"team_spawn_blue": 0,
	"flag_red": 0,
	"flag_blue": 0,
	"hill": 0,
	"covers": 0,
}

static var _mods: Dictionary = {}
static var _mod_order: Array[String] = []
static var _mods_loaded := false
static var _features_cache: Dictionary = {}


# -- Built-in access ----------------------------------------------------------

static func ids() -> Array[String]:
	var out: Array[String] = ORDER.duplicate()
	_ensure_mods()
	out.append_array(_mod_order)
	return out


static func has_map(id: String) -> bool:
	_ensure_mods()
	return MAPS.has(id) or _mods.has(id)


static func is_mod(id: String) -> bool:
	_ensure_mods()
	return _mods.has(id) and not MAPS.has(id)


static func normalize(id: String) -> String:
	if has_map(id):
		return id
	return ORDER[0]


static func _default_theme() -> Dictionary:
	return {
		"accent": Color("7c5cff"),
		"sky_top": Color("5aa9ff"),
		"sky_horizon": Color("d7edff"),
		"ground_horizon": Color("eef6ff"),
		"ground_bottom": Color("dbe9fb"),
		"ambient": Color(0.82, 0.87, 1.0),
		"ambient_energy": 0.72,
		"fog": Color(0.86, 0.92, 1.0),
		"fog_density": 0.006,
		"sun_color": Color(1.0, 0.96, 0.9),
		"sun_energy": 1.2,
		"snow_tint": Color(1.0, 1.0, 1.0, 0.95),
		"ground": Color("eef6ff"),
		"road": Color("b6c8dd"),
		"tracks": false,
		"track": Color("a7b9ce"),
		"sidewalk": Color("e6edf5"),
		"curb": Color("a3b4c8"),
		"edge_line": Color("f8fbff"),
		"center_style": "dashes",
		"center_width": 10.0,
		"scenery": "street",
		"cover_kinds": {"snowbank": 40, "bin": 30, "bench": 30},
		"extra_covers": 2,
	}


## Theme + metadata for a built-in map, or a mod map merged over a neutral theme.
static func get_map(id: String) -> Dictionary:
	var key := normalize(id)
	if MAPS.has(key):
		return MAPS[key]
	if _mods.has(key):
		var merged := _default_theme()
		var mod_cfg: Dictionary = _mods[key]
		for k: Variant in mod_cfg.keys():
			merged[k] = mod_cfg[k]
		return merged
	return MAPS[ORDER[0]]


static func display_name(id: String) -> String:
	var config := get_map(id)
	return str(config.get("name", id))


static func author_of(id: String) -> String:
	return str(get_map(id).get("author", "Unknown"))


static func scene_path(id: String) -> String:
	return str(get_map(id).get("scene", ""))


static func color_of(config: Dictionary, key: String, fallback: Color = Color.WHITE) -> Color:
	var value: Variant = config.get(key, fallback)
	if value is Color:
		return value as Color
	return fallback


static func float_of(config: Dictionary, key: String, fallback: float = 0.0) -> float:
	var value: Variant = config.get(key, fallback)
	if value is float or value is int:
		return float(value)
	return fallback


# -- Modes --------------------------------------------------------------------

## Which modes a map can play. Built-in modes also need their key entities.
static func modes_for_map(id: String) -> Array[String]:
	var out: Array[String] = []
	if not has_map(id):
		return out
	var declared: Array = get_map(id).get("types", [])
	var features := features_of(id)
	for mode_id: String in GameModes.ALL:
		if not declared.has(mode_id):
			continue
		if GameModes.supported_by_features(mode_id, features):
			out.append(mode_id)
	return out


static func supports_mode(id: String, mode_id: String) -> bool:
	return modes_for_map(id).has(mode_id)


static func maps_for_mode(mode_id: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in ids():
		if supports_mode(id, mode_id):
			out.append(id)
	return out


# -- Scene analysis -----------------------------------------------------------

static func features_of(id: String) -> Dictionary:
	if not has_map(id):
		return EMPTY_FEATURES.duplicate()
	if _features_cache.has(id):
		return _features_cache[id]
	var features := analyze_scene(scene_path(id))
	features["stream"] = MAPS.has(id)
	_features_cache[id] = features
	return features


## Instantiate a map scene once and count its gameplay entities.
static func analyze_scene(path: String) -> Dictionary:
	var out := EMPTY_FEATURES.duplicate()
	if path == "" or not ResourceLoader.exists(path):
		return out
	var packed := load(path) as PackedScene
	if packed == null:
		return out
	var root := packed.instantiate()
	if root == null:
		return out
	out["ok"] = true
	for node: Node in root.find_children("*", "", true, false):
		if node is FfaSpawn:
			out["ffa_spawn"] = int(out["ffa_spawn"]) + 1
		elif node is TeamSpawn:
			if int((node as TeamSpawn).team) == GameModes.TEAM_BLUE:
				out["team_spawn_blue"] = int(out["team_spawn_blue"]) + 1
			else:
				out["team_spawn_red"] = int(out["team_spawn_red"]) + 1
		elif node is FlagPoint:
			if int((node as FlagPoint).team) == GameModes.TEAM_BLUE:
				out["flag_blue"] = int(out["flag_blue"]) + 1
			else:
				out["flag_red"] = int(out["flag_red"]) + 1
		elif node is HillZone:
			out["hill"] = int(out["hill"]) + 1
		elif node is Cover:
			out["covers"] = int(out["covers"]) + 1
	root.free()
	return out


# -- Mod loading --------------------------------------------------------------

## Read a mod map.gd text file in the ModHelp.txt format:
##   MapName: "name"
##   MapAuthor: "author"
##   MapScene: "scene.tscn"
##   MapTypes: "infinite, arena, koth, ctf, tdm, ffa"
static func parse_meta(text: String) -> Dictionary:
	var meta := {"name": "", "author": "", "scene": "", "types": []}
	var types: Array[String] = []
	for raw_line: String in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("#") or line.begins_with("//") or line.begins_with("```"):
			continue
		if line.begins_with("const "):
			line = line.substr(6).strip_edges()
		var sep := line.find(":")
		if sep <= 0:
			continue
		var key := line.substr(0, sep).strip_edges().to_lower()
		var value := line.substr(sep + 1).strip_edges()
		if value.begins_with("="):
			value = value.substr(1).strip_edges()
		if value.ends_with(","):
			value = value.substr(0, value.length() - 1).strip_edges()
		value = value.trim_prefix("\"").trim_suffix("\"").strip_edges()
		match key:
			"mapname":
				meta["name"] = value
			"mapauthor":
				meta["author"] = value
			"mapscene":
				meta["scene"] = value
			"maptypes":
				for item: String in value.split(","):
					var mode_id := item.strip_edges().to_lower()
					if mode_id != "" and not types.has(mode_id):
						types.append(mode_id)
	meta["types"] = types
	return meta


static func _ensure_mods() -> void:
	if not _mods_loaded:
		reload_mods()


## Scan res://mods (and a mods folder next to the game executable) for mods.
static func reload_mods() -> void:
	_mods_loaded = true
	_mods.clear()
	_mod_order.clear()
	_features_cache.clear()
	var roots: Array[String] = []
	if DirAccess.dir_exists_absolute(MODS_DIR):
		roots.append(MODS_DIR)
	var exe_mods := OS.get_executable_path().get_base_dir().path_join("mods")
	if exe_mods != MODS_DIR and DirAccess.dir_exists_absolute(exe_mods):
		roots.append(exe_mods)
	for root_dir: String in roots:
		_scan_mod_root(root_dir)
	_mod_order.sort()


static func _scan_mod_root(root_dir: String) -> void:
	var dir := DirAccess.open(root_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with(".") and not entry.begins_with("__"):
			_load_mod(root_dir.path_join(entry), entry)
		entry = dir.get_next()
	dir.list_dir_end()


static func _load_mod(folder: String, folder_name: String) -> void:
	var meta_path := folder.path_join("map.gd")
	if not FileAccess.file_exists(meta_path):
		return
	var file := FileAccess.open(meta_path, FileAccess.READ)
	if file == null:
		return
	var meta := parse_meta(file.get_as_text())
	file.close()
	var map_name := str(meta.get("name", ""))
	var scene_file := str(meta.get("scene", ""))
	if map_name == "" or scene_file == "":
		return
	var scene_path_value := folder.path_join(scene_file)
	if not ResourceLoader.exists(scene_path_value) and not FileAccess.file_exists(scene_path_value):
		return
	var id := folder_name.to_lower().replace(" ", "_")
	if MAPS.has(id) or _mods.has(id):
		id = "mod_" + id
	var features := analyze_scene(scene_path_value)
	features["stream"] = false
	var declared: Array = meta.get("types", [])
	var types: Array[String] = []
	for mode_id: String in declared:
		if GameModes.is_id(mode_id) and GameModes.supported_by_features(mode_id, features):
			types.append(mode_id)
	var config := _default_theme()
	config["name"] = map_name
	config["tagline"] = "Mod map by %s." % (str(meta.get("author", "")) if str(meta.get("author", "")) != "" else "Unknown")
	config["author"] = str(meta.get("author", ""))
	config["scene"] = scene_path_value
	config["types"] = types
	config["declared_types"] = declared
	config["is_mod"] = true
	config["mod_dir"] = folder
	config["features"] = features
	_mods[id] = config
	_features_cache[id] = features
	_mod_order.append(id)
