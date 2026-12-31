class_name PlayerPawn
extends Node3D
## Reusable kid pawn: the rigged GLB model (KidModel), ground shadow and the
## snowball held in the throw hand. The local Player and every RemotePlayer use
## this same scene, so the kid looks and animates the same in solo and
## multiplayer. Colours come from GameModes.PLAYER_PALETTES by the player's
## sorted peer index, so each player has a unique, synced colour.

var visual: Node3D
var model: KidModel
var shadow: MeshInstance3D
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
	model = rig["animator"] as KidModel
	shadow = rig["shadow"] as MeshInstance3D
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
	model.apply_colors(coat, hat, scarf, KidVisual.SKIN_TONES[0], Color("fff4e6"))


## Painted colour of a palette part ("coat", "hat", "scarf", "skin").
func part_color(part: String) -> Color:
	return model.part_color(part)


# -- Blend tree control -------------------------------------------------------

## move 0 = Idle, 1 = Run; crouch and aim 0/1 blend toward their loops.
func drive_anim(move: float, crouch: float, aim: float) -> void:
	model.drive_anim(move, crouch, aim)


## Eased version of drive_anim() for every-frame calls (see KidModel).
func drive_anim_smooth(move: float, crouch: float, aim: float, delta: float, rate: float = 1.0) -> void:
	model.drive_anim_smooth(move, crouch, aim, delta, rate)


func play_throw() -> void:
	model.play_throw()


func play_jump() -> void:
	model.play_jump()


func play_hit() -> void:
	model.play_hit()


func set_knockout(amount: float) -> void:
	model.set_knockout(amount)


func reset_anim() -> void:
	model.reset_anim()


# -- Leg IK -------------------------------------------------------------------

## Ground-adaptive leg IK: ground query called with each foot's world position
## (see KidModel.set_leg_ground). The local Player wires its floor provider.
func set_leg_ground(ground_at: Callable) -> void:
	model.set_leg_ground(ground_at)


## Turns leg IK on or off (off while jumping, knocked out or inactive).
func set_leg_ik_enabled(enabled: bool) -> void:
	model.set_leg_ik_enabled(enabled)


func leg_ik() -> TwoBoneIK3D:
	return model.leg_ik


# -- Ragdoll ------------------------------------------------------------------

## Knock-out ragdoll: launch velocity (m/s) and base spin (rad/s).
func start_ragdoll(velocity: Vector3 = Vector3.ZERO, spin: Vector3 = Vector3.ZERO) -> bool:
	return model.start_ragdoll(velocity, spin)


func stop_ragdoll() -> void:
	model.stop_ragdoll()


func is_ragdolled() -> bool:
	return model.is_ragdolled()


func ragdoll_hip_position() -> Vector3:
	return model.ragdoll_hip_position()
