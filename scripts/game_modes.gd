class_name GameModes
extends RefCounted
## Game mode registry for Snowball Street. Every mode id matches the names
## listed in mods/ModHelp.txt (MapTypes): infinite, arena, koth, ctf, tdm, ffa.
##
## Solo modes:  infinite (endless streamed street), arena (waves in an arena),
##              tutorial (guided practice in the Training Yard map).
## Multiplayer: ffa (free for all), tdm (team deathmatch), koth (king of the
##              hill), ctf (capture the flag). All multiplayer modes play on the
##              finite free-area arena scenes stored in res://maps.

const INFINITE := "infinite"
const ARENA := "arena"
const TUTORIAL := "tutorial"
const KOTH := "koth"
const CTF := "ctf"
const TDM := "tdm"
const FFA := "ffa"

## The six arena map modes from mods/ModHelp.txt (used for mods and maps).
const ALL: Array[String] = [INFINITE, ARENA, KOTH, CTF, TDM, FFA]
## Every mode the game knows, including the solo-only Tutorial.
const KNOWN: Array[String] = [TUTORIAL, INFINITE, ARENA, KOTH, CTF, TDM, FFA]
const SOLO_MODES: Array[String] = [INFINITE, ARENA, TUTORIAL]
const MULTIPLAYER_MODES: Array[String] = [FFA, TDM, KOTH, CTF]

const TEAM_NONE := -1
const TEAM_RED := 0
const TEAM_BLUE := 1

## Score targets that end a multiplayer match.
const FFA_KO_TARGET := 10
const TDM_KO_TARGET := 20
const KOTH_TARGET := 20.0
const CTF_CAPTURE_TARGET := 3

## Largest multiplayer lobby. Every player gets one of these palettes, picked
## from the player's sorted peer index so all peers show the same colours.
const MAX_PLAYERS := 8
const PLAYER_PALETTES: Array[Dictionary] = [
	{"coat": Color("e63946"), "hat": Color("b5172b"), "scarf": Color("ffd166")},  # red
	{"coat": Color("3a86ff"), "hat": Color("1d4ed8"), "scarf": Color("e0f2fe")},  # blue
	{"coat": Color("2ec4b6"), "hat": Color("0f766e"), "scarf": Color("fef3c7")},  # teal
	{"coat": Color("9b5de5"), "hat": Color("6d28d9"), "scarf": Color("fde68a")},  # purple
	{"coat": Color("ff9f1c"), "hat": Color("c2410c"), "scarf": Color("e0f2fe")},  # orange
	{"coat": Color("ff70a6"), "hat": Color("be185d"), "scarf": Color("e0f2fe")},  # pink
	{"coat": Color("6a994e"), "hat": Color("3f6212"), "scarf": Color("fef9c3")},  # green
	{"coat": Color("ffd166"), "hat": Color("b45309"), "scarf": Color("1d4ed8")},  # gold
]

const DESCRIPTIONS := {
	INFINITE: "Endless streamed street. Survive waves of rival kids and run as far as you can.",
	ARENA: "Free-area arena survival. Fight waves of rival kids around the whole map.",
	TUTORIAL: "Learn the controls step by step in a quiet training yard: move, jump, cover, throw, aim, homing shot and lob.",
	FFA: "Every player for themselves. First to 10 knockouts wins.",
	TDM: "Red against blue. First team to 20 knockouts wins.",
	KOTH: "Hold the hill. Stand alone on the hill to score; first to 20 wins.",
	CTF: "Steal the other team's flag and bring it home. First team to 3 captures wins.",
}


static func is_id(id: String) -> bool:
	return KNOWN.has(id)


## Clamp an unknown id to the default mode for solo (infinite) or multiplayer (ffa).
static func normalize(id: String, multiplayer: bool = false) -> String:
	if multiplayer:
		return id if MULTIPLAYER_MODES.has(id) else FFA
	return id if SOLO_MODES.has(id) else INFINITE


static func is_team_mode(id: String) -> bool:
	return id == TDM or id == CTF


static func is_multiplayer_mode(id: String) -> bool:
	return MULTIPLAYER_MODES.has(id)


static func display_name(id: String) -> String:
	match id:
		INFINITE:
			return "Infinite Run"
		ARENA:
			return "Arena Survival"
		TUTORIAL:
			return "Tutorial"
		FFA:
			return "Free For All"
		TDM:
			return "Team Deathmatch"
		KOTH:
			return "King of the Hill"
		CTF:
			return "Capture the Flag"
	return id.capitalize()


static func short_name(id: String) -> String:
	match id:
		INFINITE:
			return "INFINITE RUN"
		ARENA:
			return "ARENA SURVIVAL"
		TUTORIAL:
			return "TUTORIAL"
		FFA:
			return "FFA"
		TDM:
			return "TDM"
		KOTH:
			return "KOTH"
		CTF:
			return "CTF"
	return id.to_upper()


static func description(id: String) -> String:
	return str(DESCRIPTIONS.get(id, ""))


## Score needed to win (knockouts / hill seconds / captures). 0 = endless mode.
static func target(id: String) -> int:
	match id:
		FFA:
			return FFA_KO_TARGET
		TDM:
			return TDM_KO_TARGET
		KOTH:
			return int(KOTH_TARGET)
		CTF:
			return CTF_CAPTURE_TARGET
	return 0


## Text shown in the HUD round line for multiplayer modes.
static func round_title(id: String) -> String:
	match id:
		FFA:
			return "FIRST TO %d KOs" % FFA_KO_TARGET
		TDM:
			return "RED vs BLUE  •  FIRST TO %d KOs" % TDM_KO_TARGET
		KOTH:
			return "HOLD THE HILL  •  %d s TO WIN" % int(KOTH_TARGET)
		CTF:
			return "CAPTURE THE FLAG  •  FIRST TO %d" % CTF_CAPTURE_TARGET
		ARENA:
			return "ARENA SURVIVAL"
		INFINITE:
			return "INFINITE RUN"
		TUTORIAL:
			return "TUTORIAL"
	return id.to_upper()


static func team_for_index(index: int) -> int:
	return TEAM_RED if (index % 2) == 0 else TEAM_BLUE


## Coat/hat/scarf colours for a player's sorted peer index (0-7).
static func player_palette(index: int) -> Dictionary:
	return PLAYER_PALETTES[posmod(index, PLAYER_PALETTES.size())]


static func player_color(index: int) -> Color:
	return player_palette(index)["coat"] as Color


static func team_name(team: int) -> String:
	match team:
		TEAM_RED:
			return "RED"
		TEAM_BLUE:
			return "BLUE"
	return "—"


static func team_color(team: int) -> Color:
	match team:
		TEAM_RED:
			return Color("e63946")
		TEAM_BLUE:
			return Color("3a86ff")
	return Color("cbd5e1")


## Entity keys that must exist in a map scene for the mode to work there.
## Features come from GameMaps.analyze_scene(): ffa_spawn, team_spawn_red,
## team_spawn_blue, flag_red, flag_blue, hill, stream.
static func required_features(id: String) -> Array[String]:
	match id:
		INFINITE:
			return ["stream"]
		ARENA:
			return ["any_spawn"]
		TUTORIAL:
			return ["any_spawn"]
		FFA:
			return ["ffa_spawn"]
		TDM:
			return ["team_spawn_red", "team_spawn_blue"]
		KOTH:
			return ["hill"]
		CTF:
			return ["flag_red", "flag_blue", "team_spawn_red", "team_spawn_blue"]
	return []


static func supported_by_features(id: String, features: Dictionary) -> bool:
	for need: String in required_features(id):
		if need == "any_spawn":
			if int(features.get("ffa_spawn", 0)) + int(features.get("team_spawn_red", 0)) + int(features.get("team_spawn_blue", 0)) < 1:
				return false
		elif need == "stream":
			if not bool(features.get("stream", false)):
				return false
		elif int(features.get(need, 0)) < 1:
			return false
	return true
