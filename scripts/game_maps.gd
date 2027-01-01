class_name GameMaps
extends RefCounted
## Registry of playable maps. Built-in maps have two parts: a theme (sky,
## ground, cover mix and scenery used by the infinite streamed lane) and a real
## arena scene stored in res://maps/<id>.tscn (the free-area map used by
## multiplayer, arena survival and the tutorial).
##
## Mods are single maps (no map packs), adapted from the Corpse Tools modding
## system: each mod is one folder with a map scene, a map.gd info file, a
## preview image and a description. Mods can live in:
##   - the user mods folder (<user data>/mods, where the user data folder is
##     snowball_street), created by the game on first start
##     (ensure_user_mods_dir) and holding shared .pck files
##     exported from the editor or plain folders for testing;
##   - the project folder res://mods/<folder>/ (the editor template and your
##     work-in-progress mods), which can be exported with export_mod_pck.
## A mod map is offered for a mode when the mode is listed in MapTypes AND the
## scene holds the entities that mode needs (see GameModes.required_features).

const ORDER: Array[String] = ["street", "park", "plaza", "tutorial"]
const MODS_DIR := "res://mods"
## Folder inside the user data dir (snowball_street) that holds the user's mods.
const USER_MODS_FOLDER := "mods"
const MOD_HELP_FILE := "ModHelp.txt"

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
	"tutorial": {
		"name": "Training Yard",
		"tagline": "A quiet practice yard: move, jump, cover, throw, aim, homing shot and lob.",
		"scene": "res://maps/tutorial.tscn",
		"author": "Built-in (AI-built)",
		"types": ["tutorial"],
		"accent": Color("ffd166"),
		"sky_top": Color("4aa3ff"),
		"sky_horizon": Color("dff1ff"),
		"ground_horizon": Color("f3f9ff"),
		"ground_bottom": Color("dcebfa"),
		"ambient": Color(0.82, 0.9, 1.0),
		"ambient_energy": 0.74,
		"fog": Color(0.88, 0.95, 1.0),
		"fog_density": 0.005,
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.28,
		"snow_tint": Color(1.0, 1.0, 1.0, 0.95),
		"ground": Color("f3f9ff"),
		"road": Color("cfe0f2"),
		"tracks": false,
		"track": Color("bccfe4"),
		"sidewalk": Color("e4eef9"),
		"curb": Color("a9bcd2"),
		"edge_line": Color("f8fbff"),
		"center_style": "yard",
		"center_width": 8.0,
		"scenery": "tutorial",
		"cover_kinds": {"snowbank": 50, "fort": 30, "bench": 20},
		"extra_covers": 0,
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

## Text written into the user mods folder (ModHelp.txt) so the folder explains
## itself. Keep it in sync with mods/ModHelp.txt.
const MOD_HELP_TEXT := """SNOWBALL STREET MODS
====================

Mods are single maps (no map packs). One mod = one folder with:
  map.gd         map info (name, author, scene, preview, description, modes)
  <scene>.tscn   the map scene
  preview.png    a preview image shown in the Mods menu and map picker

MAKE A MOD IN THE EDITOR
1. Copy the example mod in the project at res://mods/example_arena to a new
   folder in res://mods (for example res://mods/my_map).
2. Edit my_map/map.gd. Keep the fields as const lines:

   const MapName = \"My Snow Map\"
   const MapAuthor = \"Your name\"
   const MapScene = \"my_map.tscn\"
   const MapPreview = \"preview.png\"
   const MapDescription = \"One sentence about the map.\"
   const MapTypes = [\"arena\", \"koth\", \"ctf\", \"tdm\", \"ffa\"]

   MapTypes may also be a string: MapTypes: \"arena, ffa\". If MapPreview is
   left out, a preview.png (or .jpg/.webp) next to map.gd is used.
3. Build my_map/my_map.tscn in the same folder. Drag entities from res://ent/
   into the scene: FfaSpawn, TeamSpawn (team 0 red / 1 blue), FlagPoint
   (team 0 red / 1 blue), HillZone and Cover. A mode is offered only when it
   is listed in MapTypes AND the scene has its entities:
     arena, ffa    at least 1 FfaSpawn
     koth          HillZone + FfaSpawn
     tdm           TeamSpawn red and blue + FfaSpawn
     ctf           FlagPoint red and blue + TeamSpawn red and blue + FfaSpawn
   Infinite Run only runs on the built-in streamed maps.

PLAY YOUR MOD
Press F5 and open Mods on the main menu, or pick your map in the map picker.
The Mods menu shows your mod with its preview image, description and modes.

SHARE YOUR MOD AS A .pck FILE
1. Open Mods on the main menu, select your mod from res://mods and press
   \"Export .pck\". The game packs the folder into a .pck file in your mods
   folder (the Open Mods Folder button shows where it is).
2. Send the .pck file to other players. They drop it into their own mods
   folder and it shows up in Mods and in the map picker. A .pck file must keep
   the mod folder name inside it (res://mods/<mod folder>/...); the export
   button names the file to match.

PLAY YOUR MOD IN MULTIPLAYER (HOST)
In the multiplayer lobby the host can pick any installed mod map with Prev Map
/ Next Map. When the match starts, the game packs the mod and sends it to the
other players automatically (a short "Sending the mod map..." note shows while
it transfers). Players on the web version cannot load mod maps, so they cannot
join a mod map match.

YOUR MODS FOLDER
The game creates it on first start:
  <user data>/mods  (the game's user data folder is named snowball_street)
On Linux:   ~/.local/share/snowball_street/mods
On Windows: %APPDATA%/snowball_street/mods
On macOS:   ~/Library/Application Support/snowball_street/mods
It can hold .pck files exported by you or other players, and plain folders
with map.gd + scene + preview for quick testing in the editor (when testing a
folder that uses imported textures or models, press \"Export .pck\" first and
use that, or copy the .import files too).
"""

static var _mods: Dictionary = {}
static var _mod_order: Array[String] = []
static var _mods_loaded := false
static var _features_cache: Dictionary = {}
static var _preview_cache: Dictionary = {}
static var _loaded_packs: Dictionary = {}
static var _loaded_folders: Dictionary = {}
## Packs written by export_mod_pck in this session: target .pck path -> source
## folder (absolute). Only these packs may be overwritten by a later export.
static var _own_exports: Dictionary = {}
## Tests point this at a temp folder so they never touch the real mods folder.
static var user_mods_dir_override := ""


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
		return _mods[key]
	return MAPS[ORDER[0]]


static func display_name(id: String) -> String:
	var config := get_map(id)
	return str(config.get("name", id))


## Display name for any map id, even a mod map that is not installed here
## (for example a host's mod map in the lobby before it is downloaded).
static func label_for(id: String) -> String:
	if id == "":
		return "Unknown Map"
	if has_map(id):
		return display_name(id)
	return id.replace("_", " ").capitalize()


## The game cannot load mods from user folders in the web version.
static func is_web() -> bool:
	return OS.has_feature("web")


static func author_of(id: String) -> String:
	return str(get_map(id).get("author", "Unknown"))


static func scene_path(id: String) -> String:
	return str(get_map(id).get("scene", ""))


## One-line description shown in the Mods menu and map picker.
static func description_of(id: String) -> String:
	return str(get_map(id).get("description", ""))


## File path of the mod's preview image (empty when the mod has none).
static func preview_of(id: String) -> String:
	return str(get_map(id).get("preview", ""))


## How a mod was found: "builtin", "project" (res://mods), "pck" or "folder"
## (user mods folder). Built-in maps return "builtin".
static func source_of(id: String) -> String:
	_ensure_mods()
	if MAPS.has(id):
		return "builtin"
	if _mods.has(id):
		return str(_mods[id].get("source", "project"))
	return ""


## Where export_mod_pck(id) writes the shared pack.
static func _export_target(id: String) -> String:
	return ensure_user_mods_dir().path_join(id + ".pck")


## Empty string when the mod can be packed into a .pck file, otherwise the
## reason why the Export button is off (also used as its tooltip).
static func export_block_reason(id: String) -> String:
	_ensure_mods()
	if is_web():
		return "Mods cannot be exported in the web version."
	if MAPS.has(id):
		return "Built-in maps cannot be exported."
	if not _mods.has(id):
		return "This mod is not loaded."
	var cfg: Dictionary = _mods[id]
	var source := str(cfg.get("source", ""))
	var target := _export_target(id)
	var own_export := _own_exports.has(target) and source == "pck"
	if own_export:
		if DirAccess.dir_exists_absolute(str(_own_exports[target])):
			return ""
		return "The source folder of this export is gone."
	if source != "project" and source != "folder":
		if source == "pck":
			return "Shared .pck mods from the mods folder cannot be packed again."
		return "This mod cannot be exported."
	# Never overwrite a .pck this session did not write itself (a pack from
	# another player can have the same folder name as a project mod).
	if FileAccess.file_exists(target):
		return "A different %s.pck already exists in the mods folder." % id
	return ""


## True when the mod can be packed into a .pck file (project or user folder
## mods, and packs this session exported itself). Shared packs received from
## other players can only be played, never overwritten by an export.
static func can_export(id: String) -> bool:
	return export_block_reason(id) == ""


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
	for mode_id: String in GameModes.KNOWN:
		if mode_id == GameModes.COOP or mode_id == GameModes.DUNGEON:
			continue
		if not declared.has(mode_id):
			continue
		if GameModes.supported_by_features(mode_id, features):
			out.append(mode_id)
	# The Training Yard is tutorial-only: its open practice yard has no streets
	# or rival spawn slots, so the neighborhood modes (Santa Hunt and Infinite
	# Dungeon) cannot run on it.
	if id == "tutorial":
		return out
	# Santa Hunt and Infinite Dungeon build their own neighborhood, so any
	# other installed map can host them (the map's arena scene is not loaded).
	if GameModes.supported_by_features(GameModes.COOP, features):
		out.append(GameModes.COOP)
	if GameModes.supported_by_features(GameModes.DUNGEON, features):
		out.append(GameModes.DUNGEON)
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
	if path == "" or not (ResourceLoader.exists(path) or FileAccess.file_exists(path)):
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


# -- Preview images -----------------------------------------------------------

## Texture for a map's preview image, or null when it has none. The image is
## loaded straight from the file bytes (PNG, JPG or WebP), so it works for
## project mods, user folders and .pck files without needing Godot's import
## cache.
static func preview_texture(id: String) -> Texture2D:
	var path := preview_of(id)
	if path == "":
		return null
	if _preview_cache.has(path):
		return _preview_cache[path] as Texture2D
	var tex := _load_image_texture(path)
	_preview_cache[path] = tex
	return tex


static func _load_image_texture(path: String) -> Texture2D:
	if path == "" or not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	var lower := path.to_lower()
	var err := ERR_UNAVAILABLE
	if lower.ends_with(".png"):
		err = img.load_png_from_buffer(bytes)
	elif lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
		err = img.load_jpg_from_buffer(bytes)
	elif lower.ends_with(".webp"):
		err = img.load_webp_from_buffer(bytes)
	else:
		err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


# -- Mod loading --------------------------------------------------------------

## Read a mod map.gd info file. Two styles are accepted:
##   MapName: "My Map"                      (plain text, as in ModHelp.txt)
##   const MapName = "My Map"               (script style)
##   var MapTypes = ["arena", "ffa"]        (arrays are accepted too)
## Keys: MapName, MapAuthor, MapScene, MapTypes, MapPreview, MapDescription.
static func parse_meta(text: String) -> Dictionary:
	var meta := {"name": "", "author": "", "scene": "", "types": [], "preview": "", "description": ""}
	var types: Array[String] = []
	for raw_line: String in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("#") or line.begins_with("//") or line.begins_with("```"):
			continue
		if line.begins_with("extends ") or line.begins_with("class_name ") or line.begins_with("@"):
			continue
		for prefix: String in ["static var ", "export var ", "const ", "var "]:
			if line.begins_with(prefix):
				line = line.substr(prefix.length()).strip_edges()
				break
		var key := ""
		var value := ""
		var eq := line.find("=")
		if eq > 0:
			var lhs := line.substr(0, eq).strip_edges()
			var colon := lhs.find(":")
			key = (lhs.substr(0, colon) if colon > 0 else lhs).strip_edges()
			value = line.substr(eq + 1).strip_edges()
		else:
			var sep := line.find(":")
			if sep <= 0:
				continue
			key = line.substr(0, sep).strip_edges()
			value = line.substr(sep + 1).strip_edges()
		key = key.trim_suffix(":").strip_edges().to_lower()
		value = _clean_value(value)
		match key:
			"mapname":
				meta["name"] = value
			"mapauthor":
				meta["author"] = value
			"mapscene":
				meta["scene"] = value
			"mappreview":
				meta["preview"] = value
			"mapdescription":
				meta["description"] = value
			"maptypes":
				for item: String in value.split(","):
					var mode_id := item.strip_edges().to_lower()
					if mode_id != "" and not types.has(mode_id):
						types.append(mode_id)
	meta["types"] = types
	return meta


static func _clean_value(raw: String) -> String:
	var value := _strip_comment(raw).strip_edges()
	if value.ends_with(","):
		value = value.substr(0, value.length() - 1).strip_edges()
	if value.begins_with("[") and value.ends_with("]"):
		# Array style: ["arena", "koth"] -> arena, koth (quotes removed).
		return value.substr(1, value.length() - 2).replace("\"", "").replace("'", "").strip_edges()
	if value.begins_with("\"") and value.ends_with("\"") and value.length() >= 2:
		return value.substr(1, value.length() - 2)
	if value.begins_with("'") and value.ends_with("'") and value.length() >= 2:
		return value.substr(1, value.length() - 2)
	return value


## Drop a trailing "# comment" that is not inside quotes.
static func _strip_comment(value: String) -> String:
	var quote := ""
	for i in value.length():
		var c := value[i]
		if quote == "":
			if c == "\"" or c == "'":
				quote = c
			elif c == "#":
				return value.substr(0, i)
		elif c == quote:
			quote = ""
	return value


static func _ensure_mods() -> void:
	if not _mods_loaded:
		reload_mods()


# -- User mods folder ---------------------------------------------------------

## The user's mods folder: <user data>/snowball_street/mods. The game sets it
## up by itself; users drop .pck files from other players in here.
static func user_mods_dir() -> String:
	if user_mods_dir_override != "":
		return user_mods_dir_override
	return OS.get_user_data_dir().path_join(USER_MODS_FOLDER)


## Create the user mods folder if it is missing and write ModHelp.txt into it.
## Returns the folder path.
static func ensure_user_mods_dir() -> String:
	if is_web():
		return ""
	var dir_path := user_mods_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var help_path := dir_path.path_join(MOD_HELP_FILE)
	if not FileAccess.file_exists(help_path):
		var file := FileAccess.open(help_path, FileAccess.WRITE)
		if file != null:
			file.store_string(MOD_HELP_TEXT)
			file.close()
	return dir_path


## Open the user mods folder in the system file manager (Mods menu button).
static func open_user_mods_folder() -> void:
	if is_web():
		return
	var dir_path := ensure_user_mods_dir()
	if dir_path != "":
		OS.shell_open(dir_path)


# -- Scanning -----------------------------------------------------------------

## Scan the user mods folder (.pck files first, then plain folders) and the
## project's res://mods folder for mods.
static func reload_mods() -> void:
	_mods_loaded = true
	_mods.clear()
	_mod_order.clear()
	_features_cache.clear()
	_preview_cache.clear()
	_loaded_folders.clear()
	ensure_user_mods_dir()
	_scan_user_mods()
	_scan_project_mods()
	_mod_order.sort()


static func _scan_user_mods() -> void:
	if is_web():
		return
	var root := user_mods_dir()
	_unload_user_packs(root)
	var dir := DirAccess.open(root)
	if dir == null:
		return
	# Read the folder first, then load .pck files (sorted) before plain
	# folders, so a shared pack wins over a folder with the same mod name.
	var pack_files: Array[String] = []
	var folders: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with(".") and not entry.begins_with("_"):
			if dir.current_is_dir():
				folders.append(entry)
			elif entry.to_lower().ends_with(".pck"):
				pack_files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	pack_files.sort()
	folders.sort()
	for pack_name: String in pack_files:
		_load_pck_mod(root.path_join(pack_name))
	for folder_name: String in folders:
		_load_mod(root.path_join(folder_name), folder_name, "folder")


## A .pck exported by the game stores its files under res://mods/<mod folder>/.
## The file is named <mod folder>.pck, so the folder is found from the file name.
static func _load_pck_mod(pck_path: String) -> bool:
	var abs_path := ProjectSettings.globalize_path(pck_path) if pck_path.begins_with("res://") else pck_path
	if not FileAccess.file_exists(abs_path):
		return false
	if not _loaded_packs.has(abs_path):
		if not ProjectSettings.load_resource_pack(abs_path, true):
			push_warning("Snowball Street: could not load mod pack %s" % abs_path)
			return false
		_loaded_packs[abs_path] = true
	var pck_id := abs_path.get_file().get_basename().to_lower().replace(" ", "_")
	var folder := MODS_DIR.path_join(pck_id)
	if not FileAccess.file_exists(folder.path_join("map.gd")):
		push_warning("Snowball Street: %s has no res://mods/%s/map.gd" % [abs_path, pck_id])
		return false
	return _load_mod(folder, pck_id, "pck", abs_path)


static func _unload_user_packs(root: String) -> void:
	# Packs stay loaded for the life of the process (Godot cannot unload one);
	# forget packs whose files were removed so a re-added file loads again.
	for pck_path: String in _loaded_packs.keys():
		if not FileAccess.file_exists(pck_path) or not pck_path.begins_with(root):
			_loaded_packs.erase(pck_path)


static func _scan_project_mods() -> void:
	var entries: Array[String] = []
	var dir := DirAccess.open(MODS_DIR)
	if dir != null:
		entries = _sub_folders(dir)
	# A mounted mod .pck takes over res://mods in DirAccess, so a game that
	# runs from a project folder (Godot editor) would not see the loose mod
	# folders in res://mods any more. List that folder on disk as well.
	var disk_dir := _project_mods_dir_on_disk()
	if disk_dir != "":
		var disk := DirAccess.open(disk_dir)
		if disk != null:
			for folder_name: String in _sub_folders(disk):
				if not entries.has(folder_name):
					entries.append(folder_name)
	entries.sort()
	for folder_name: String in entries:
		_load_mod(MODS_DIR.path_join(folder_name), folder_name, "project")


## Sub-folder names of an open folder, skipping hidden and private ("_") ones.
static func _sub_folders(dir: DirAccess) -> Array[String]:
	var out: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with(".") and not entry.begins_with("_"):
			out.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	return out


## The project's mods folder on disk when the game runs from a project folder
## (editor build), otherwise "". An exported game has res:// packed, so its
## project mods come from the pack listing of MODS_DIR instead.
static func _project_mods_dir_on_disk() -> String:
	if not FileAccess.file_exists("res://project.godot"):
		return ""
	var abs_dir := ProjectSettings.globalize_path(MODS_DIR)
	if abs_dir == "" or abs_dir == MODS_DIR or not DirAccess.dir_exists_absolute(abs_dir):
		return ""
	return abs_dir


## Canonical mod id for a folder name: lower case with spaces turned into
## underscores. A name that matches a built-in map gets a "mod_" prefix. A
## project folder "My Map" and its exported pack "my_map.pck" give the same id,
## so the project copy and the shared copy dedupe into one mod.
static func canonical_mod_id(folder_name: String) -> String:
	var id := folder_name.strip_edges().to_lower().replace(" ", "_")
	if id == "":
		return ""
	if MAPS.has(id):
		id = "mod_" + id
	return id


## Load one mod folder. `folder` is a res:// path (project mod or pack) or an
## absolute path (user mods folder). Returns true when the mod was registered.
static func _load_mod(folder: String, folder_name: String, source: String, pck_path: String = "") -> bool:
	var meta_path := folder.path_join("map.gd")
	if not FileAccess.file_exists(meta_path):
		return false
	var file := FileAccess.open(meta_path, FileAccess.READ)
	if file == null:
		return false
	var meta := parse_meta(file.get_as_text())
	file.close()
	var map_name := str(meta.get("name", ""))
	var scene_file := str(meta.get("scene", ""))
	if map_name == "" or scene_file == "":
		return false
	var scene_path_value := folder.path_join(scene_file)
	if not ResourceLoader.exists(scene_path_value) and not FileAccess.file_exists(scene_path_value):
		return false
	# The same mod folder name from two places is one mod: the user copy wins
	# (shared .pck or user folder first, then the project copy). Space and
	# underscore names compare equal so "My Map" and "my_map.pck" dedupe too.
	var folder_key := folder_name.strip_edges().to_lower().replace(" ", "_")
	if _loaded_folders.has(folder_key):
		return false
	var id := canonical_mod_id(folder_name)
	if id == "" or _mods.has(id) or MAPS.has(id):
		return false
	var features := analyze_scene(scene_path_value)
	features["stream"] = false
	var declared: Array = meta.get("types", [])
	var types: Array[String] = []
	for mode_id: String in declared:
		if GameModes.is_id(mode_id) and GameModes.supported_by_features(mode_id, features):
			types.append(mode_id)
	var author := str(meta.get("author", ""))
	var preview_file := str(meta.get("preview", ""))
	var preview_path := ""
	if preview_file != "":
		var candidate := folder.path_join(preview_file)
		if FileAccess.file_exists(candidate):
			preview_path = candidate
	if preview_path == "":
		for fallback_name: String in ["preview.png", "preview.jpg", "preview.jpeg", "preview.webp"]:
			var candidate := folder.path_join(fallback_name)
			if FileAccess.file_exists(candidate):
				preview_path = candidate
				break
	var description := str(meta.get("description", ""))
	if description == "":
		description = "Single-map mod by %s." % (author if author != "" else "Unknown")
	var config := _default_theme()
	config["name"] = map_name
	config["tagline"] = description
	config["description"] = description
	config["author"] = author
	config["scene"] = scene_path_value
	config["preview"] = preview_path
	config["types"] = types
	config["declared_types"] = declared
	config["is_mod"] = true
	config["source"] = source
	config["folder_name"] = folder_name
	config["mod_dir"] = folder
	config["pck_path"] = pck_path
	config["features"] = features
	_mods[id] = config
	_features_cache[id] = features
	_mod_order.append(id)
	_loaded_folders[folder_key] = true
	return true


# -- Multiplayer mod transfer --------------------------------------------------

## Read the .pck bytes of a mod map so the host can send it to the other
## players when a match starts on that mod. User .pck mods are read straight
## from disk; project and folder mods are packed first with export_mod_pck.
## Returns {ok, bytes, error}.
static func mod_pack_bytes(id: String) -> Dictionary:
	_ensure_mods()
	if not _mods.has(id) or MAPS.has(id):
		return {"ok": false, "bytes": PackedByteArray(), "error": "This map is not a mod."}
	var cfg: Dictionary = _mods[id]
	var source := str(cfg.get("source", ""))
	var pck_path := ""
	if source == "pck":
		pck_path = str(cfg.get("pck_path", ""))
	else:
		var exported := export_mod_pck(id)
		if not bool(exported.get("ok", false)):
			return {"ok": false, "bytes": PackedByteArray(), "error": str(exported.get("error", "Could not pack the mod."))}
		pck_path = str(exported.get("path", ""))
	if pck_path == "" or not FileAccess.file_exists(pck_path):
		return {"ok": false, "bytes": PackedByteArray(), "error": "The mod .pck file was not found."}
	var bytes := FileAccess.get_file_as_bytes(pck_path)
	if bytes.is_empty():
		return {"ok": false, "bytes": PackedByteArray(), "error": "The mod .pck file is empty."}
	return {"ok": true, "bytes": bytes, "error": ""}


## SHA-256 fingerprint of the files in a loaded mod folder (sorted relative
## paths and bytes; dot entries skipped). The host sends it when a mod match
## starts so a client with a same-id mod can prove it has the same files, and
## the client checks the installed pack against it. Works for project mods,
## user folder mods and mounted .pck mods. Returns "" for built-in or unknown
## maps.
static func mod_content_fingerprint(id: String) -> String:
	_ensure_mods()
	if not _mods.has(id) or MAPS.has(id):
		return ""
	var folder := str((_mods[id] as Dictionary).get("mod_dir", ""))
	if folder == "":
		return ""
	var files: Array[String] = []
	_collect_mod_files(folder, "", files)
	if files.is_empty():
		return ""
	files.sort()
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	for rel: String in files:
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(rel))
		ctx.update(("%s:%d\n" % [rel, bytes.size()]).to_utf8_buffer())
		ctx.update(bytes)
	return ctx.finish().hex_encode()


static func _collect_mod_files(dir_path: String, sub: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var rel := entry if sub == "" else sub + "/" + entry
		if dir.current_is_dir():
			_collect_mod_files(dir_path.path_join(entry), rel, out)
		else:
			out.append(rel)
		entry = dir.get_next()
	dir.list_dir_end()


## Install a .pck received from the match host into the user mods folder
## (<user mods>/<id>.pck) and rescan the mods so the map can load. Returns
## {ok, error, path}.
static func install_received_pck(id: String, bytes: PackedByteArray) -> Dictionary:
	if is_web():
		return {"ok": false, "error": "Mod maps cannot be loaded in the web version.", "path": ""}
	var clean_id := canonical_mod_id(id)
	if clean_id == "" or clean_id != id or clean_id.contains("/") or clean_id.contains("\\"):
		return {"ok": false, "error": "Invalid mod id.", "path": ""}
	if MAPS.has(clean_id):
		return {"ok": false, "error": "A built-in map cannot be replaced by a mod.", "path": ""}
	if bytes.is_empty():
		return {"ok": false, "error": "The received mod file is empty.", "path": ""}
	var dir_path := ensure_user_mods_dir()
	if dir_path == "":
		return {"ok": false, "error": "Could not open the mods folder.", "path": ""}
	var target := dir_path.path_join(clean_id + ".pck")
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write the mod file to the mods folder.", "path": target}
	file.store_buffer(bytes)
	file.close()
	_loaded_packs.erase(target)
	reload_mods()
	if not _mods.has(clean_id):
		return {"ok": false, "error": "The received mod file could not be loaded.", "path": target}
	return {"ok": true, "error": "", "path": target}


# -- PCK export ---------------------------------------------------------------

## Pack a project mod (res://mods/<folder>) or a user folder mod into
## <user mods folder>/<id>.pck so it can be shared. The pack stores files as
## res://mods/<id>/... so other players just drop it into their mods folder.
## A pack this session exported can be exported again (overwritten); any other
## .pck with the same name in the mods folder is left alone.
## Returns {ok, path, error, files}.
static func export_mod_pck(id: String) -> Dictionary:
	var reason := export_block_reason(id)
	if reason != "":
		return {"ok": false, "error": reason, "path": "", "files": 0}
	var cfg: Dictionary = _mods[id]
	var target := _export_target(id)
	var abs_source := ""
	if _own_exports.has(target) and str(cfg.get("source", "")) == "pck":
		# Exporting our own earlier pack again: pack its source folder.
		abs_source = str(_own_exports[target])
	else:
		abs_source = ProjectSettings.globalize_path(str(cfg.get("mod_dir", "")))
	if not DirAccess.dir_exists_absolute(abs_source):
		return {"ok": false, "error": "The mod folder was not found on disk: %s" % abs_source, "path": "", "files": 0}
	if not FileAccess.file_exists(abs_source.path_join("map.gd")):
		return {"ok": false, "error": "map.gd is missing in %s." % abs_source, "path": "", "files": 0}
	ensure_user_mods_dir()
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	var packer := PCKPacker.new()
	var start_err := packer.pck_start(target, 32)
	if start_err != OK:
		return {"ok": false, "error": "Could not create %s (error %d)." % [target, start_err], "path": target, "files": 0}
	var packed_files := _pck_add_folder(packer, abs_source, MODS_DIR.path_join(id))
	var flush_err := packer.flush(false)
	if flush_err != OK:
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		return {"ok": false, "error": "Could not write %s (error %d)." % [target, flush_err], "path": target, "files": 0}
	# Remember this pack as our own export (a later export may overwrite it),
	# then load it and rescan so the shared mod shows up at once.
	_own_exports[target] = abs_source
	_loaded_packs.erase(target)
	reload_mods()
	return {"ok": true, "error": "", "path": target, "files": packed_files}


static func _pck_add_folder(packer: PCKPacker, abs_dir: String, res_base: String, sub: String = "") -> int:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return 0
	var count := 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var abs_path := abs_dir.path_join(entry)
		var res_path := res_base.path_join(entry) if sub == "" else res_base.path_join(sub).path_join(entry)
		if dir.current_is_dir():
			count += _pck_add_folder(packer, abs_path, res_base, entry if sub == "" else sub + "/" + entry)
		else:
			packer.add_file(res_path, abs_path)
			count += 1
			if entry.to_lower().ends_with(".import"):
				count += _pck_add_import_target(packer, abs_path)
		entry = dir.get_next()
	dir.list_dir_end()
	return count


## When a mod uses an imported file (texture, model, sound), also add the
## imported result from .godot/imported so the scene still loads from the pack.
static func _pck_add_import_target(packer: PCKPacker, import_path: String) -> int:
	var text := FileAccess.get_file_as_string(import_path)
	for raw_line: String in text.split("\n"):
		var line := raw_line.strip_edges()
		if not line.begins_with("path="):
			continue
		var target_res := line.substr(5).strip_edges().trim_prefix("\"").trim_suffix("\"")
		if not target_res.begins_with("res://"):
			continue
		var target_abs := ProjectSettings.globalize_path(target_res)
		if FileAccess.file_exists(target_abs):
			packer.add_file(target_res, target_abs)
			return 1
	return 0
