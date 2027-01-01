class_name GameModes
extends RefCounted
## Game mode registry for Snowball Street. Every arena map mode id matches the
## names listed in mods/ModHelp.txt (MapTypes): infinite, arena, koth, ctf,
## tdm, ffa. Arena is still a map type for mods and multiplayer maps, but it
## is no longer offered as a solo mode.
##
## Solo modes:  tutorial (guided practice in the Training Yard map, the first
##              mode shown on a new game), dungeon (Infinite Dungeon: one
##              life, endless waves on the generated Santa Hunt neighborhood,
##              high scores and a leaderboard), infinite (endless streamed
##              street) and coop (Santa Hunt: "The Stolen Charity Fund" on a
##              generated neighborhood, with the full story, in solo or
##              co-op).
## Multiplayer: ffa (free for all), tdm (team deathmatch), koth (king of the
##              hill), ctf (capture the flag) and coop (co-op Santa Hunt, a
##              generated neighborhood run; the host shares its seed). Versus
##              modes play on the finite free-area arena scenes in res://maps.

const INFINITE := "infinite"
const ARENA := "arena"
const DUNGEON := "dungeon"
const TUTORIAL := "tutorial"
const KOTH := "koth"
const CTF := "ctf"
const TDM := "tdm"
const FFA := "ffa"
const COOP := "coop"
## Legacy id from before Story Mode and Santa Hunt were merged into COOP.
## It is no longer a listed mode; normalize() maps it to COOP.
const STORY := "story"

## The six arena map modes from mods/ModHelp.txt (used for mods and maps).
const ALL: Array[String] = [INFINITE, ARENA, KOTH, CTF, TDM, FFA]
## Every mode the game knows, including the solo-only Tutorial and Dungeon.
const KNOWN: Array[String] = [TUTORIAL, DUNGEON, INFINITE, ARENA, KOTH, CTF, TDM, FFA, COOP]
## Tutorial is first so a new game shows it first in the solo mode picker.
const SOLO_MODES: Array[String] = [TUTORIAL, DUNGEON, INFINITE, COOP]
const MULTIPLAYER_MODES: Array[String] = [FFA, TDM, KOTH, CTF, COOP]
## Versus modes are played in rounds; after each round the losing players pick
## upgrade cards and the round winners get nothing.
const VERSUS_MODES: Array[String] = [FFA, TDM, KOTH, CTF]
## Rounds a player or team must win to take a versus match.
const ROUNDS_TO_WIN := 2

const TEAM_NONE := -1
const TEAM_RED := 0
const TEAM_BLUE := 1

## Per-round score targets for versus matches (best of 3 rounds; the round
## targets used by Main are ROUND_TARGET_FFA/TDM/KOTH/CTF with the same values).
const FFA_KO_TARGET := 3
const TDM_KO_TARGET := 8
const KOTH_TARGET := 10.0
const CTF_CAPTURE_TARGET := 1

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
	ARENA: "Free-area arena map type for mods.",
	DUNGEON: "Infinite Dungeon: one life, endless rival waves on the generated Snowball Street neighborhood from Santa Hunt. Survive, score high and climb the leaderboard.",
	TUTORIAL: "Coach Frost teaches you the controls step by step in a quiet training yard: move, jump, cover, throw, aim, homing shot and lob.",
	FFA: "Every player for themselves. Best of 3 rounds; first to 3 knockouts takes a round. Losers pick a modifier card.",
	TDM: "Red against blue. Best of 3 rounds; first team to 8 knockouts takes a round. Losers pick a modifier card.",
	KOTH: "Hold the hill. Stand alone on the hill to score; first to 10 s takes a round in a best-of-3. Losers pick a modifier card.",
	CTF: "Steal the other team's flag and bring it home. Best of 3 rounds; first team to 1 capture takes a round. Losers pick a modifier card.",
	COOP: "Solo Santa Hunt: The Stolen Charity Fund. Clear districts, take giant keys, open gates, talk to witnesses for optional clues, find Santa's hidden hideout and bring the charity fund back from the Mall Santa and his Mall Cops. Solo play runs the full story; in co-op the host shares the map seed and the team hunts Santa and his Mall Cops together.",
}


static func is_id(id: String) -> bool:
	return KNOWN.has(id)


## Clamp an unknown id to the default mode for solo (infinite) or multiplayer (ffa).
static func normalize(id: String, multiplayer: bool = false) -> String:
	if multiplayer:
		return id if MULTIPLAYER_MODES.has(id) else FFA
	if id == STORY:
		return COOP
	# Arena is no longer a listed solo mode: only the mods menu still runs a
	# mod's arena map with it. Every unlisted mode falls back to Infinite Run.
	if id == ARENA:
		return ARENA
	return id if SOLO_MODES.has(id) else INFINITE


## True when the mode builds its world from a seed the player may choose:
## Infinite Dungeon and Santa Hunt (generated Snowball Street neighborhood)
## and Infinite Run (streamed procedural street). Static arenas and the
## tutorial do not use a map seed.
static func uses_map_seed(id: String) -> bool:
	return id == DUNGEON or id == INFINITE or id == COOP


## True for the generated Snowball Street neighborhood modes.
static func is_neighborhood_mode(id: String) -> bool:
	return id == DUNGEON or id == COOP


static func is_team_mode(id: String) -> bool:
	return id == TDM or id == CTF


static func is_multiplayer_mode(id: String) -> bool:
	return MULTIPLAYER_MODES.has(id)


static func is_versus_mode(id: String) -> bool:
	return VERSUS_MODES.has(id)


static func display_name(id: String) -> String:
	match id:
		INFINITE:
			return "Infinite Run"
		ARENA:
			return "Arena Survival"
		DUNGEON:
			return "Infinite Dungeon"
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
		COOP, STORY:
			return "Santa Hunt"
	return id.capitalize()


static func short_name(id: String) -> String:
	match id:
		INFINITE:
			return "INFINITE RUN"
		ARENA:
			return "ARENA SURVIVAL"
		DUNGEON:
			return "INFINITE DUNGEON"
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
		COOP, STORY:
			return "SANTA HUNT"
	return id.to_upper()


static func description(id: String) -> String:
	var key := COOP if id == STORY else id
	return str(DESCRIPTIONS.get(key, ""))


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
		COOP, STORY:
			return "FIND AND DEFEAT MALL SANTA"
		ARENA:
			return "ARENA SURVIVAL"
		DUNGEON:
			return "INFINITE DUNGEON"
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
		DUNGEON:
			# Infinite Dungeon builds the same generated neighborhood as Santa
			# Hunt, so it needs no entities from the map scene.
			return []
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
		COOP:
			# Santa Hunt builds its own neighborhood instead of loading the map's
			# arena scene, so it needs no map entities and runs on any map.
			return []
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
