class_name PlayerPawn
extends Node3D
## Reusable kid pawn: model, ground shadow, throw arm and held snowball. The
## local Player and every RemotePlayer use this same scene, so the kid is drawn
## and posed the same in solo and multiplayer. The model is built from
## primitives (KidVisual). Colours come from GameModes.PLAYER_PALETTES by the
## player's sorted peer index, so each player has a unique, synced colour.

var visual: Node3D
var shadow: MeshInstance3D
var throw_arm: Node3D
var held_ball: MeshInstance3D
## Palette index (sorted peer index, 0-7) that picks this pawn's colours.
var color_index := 0
## Team id (GameModes.TEAM_*) when a team colour is painted, else TEAM_NONE.
var team := GameModes.TEAM_NONE

var _built := false


func _ready() -> void:
	ensure_built()


## Build the model once (safe to call before or after entering the tree).
func ensure_built() -> void:
	if _built:
		return
	_built = true
	var palette := GameModes.player_palette(0)
	var rig := KidVisual.build(self, palette["coat"] as Color, palette["hat"] as Color, palette["scarf"] as Color, KidVisual.SKIN_TONES[0], Color("fff4e6"))
	visual = rig["visual"] as Node3D
	shadow = rig["shadow"] as MeshInstance3D
	throw_arm = rig["throw_arm"] as Node3D
	held_ball = rig["held_snowball"] as MeshInstance3D
	held_ball.visible = false
	apply_palette(color_index)


## Repaint the kid in one of the eight player palettes.
func apply_palette(index: int) -> void:
	color_index = index
	team = GameModes.TEAM_NONE
	ensure_built()
	var palette := GameModes.player_palette(index)
	_paint(palette["coat"] as Color, palette["hat"] as Color, palette["scarf"] as Color)


## Team mode: the coat takes the team colour; hat and scarf keep the player's
## own palette colour, so teammates still look different from each other.
func apply_team(team_id: int) -> void:
	team = team_id
	ensure_built()
	var palette := GameModes.player_palette(color_index)
	_paint(GameModes.team_color(team_id), palette["hat"] as Color, palette["scarf"] as Color)


func _paint(coat: Color, hat: Color, scarf: Color) -> void:
	_override(["Body", "ThrowArm/RightSleeve", "LeftArm/LeftSleeve"], coat, 0.82)
	_override(["Hat"], hat, 0.85)
	_override(["Scarf", "ScarfTail"], scarf, 0.90)


func _override(paths: Array[String], color: Color, rough: float) -> void:
	if visual == null:
		return
	var m := GameVisuals.mat(color, rough)
	for path: String in paths:
		var mi := visual.get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.material_override = m
