class_name TrainingDummy
extends Node3D
## Training dummy for the solo Tutorial on the Training Yard.
## It never dies: it has no health pool, takes any amount of damage, flashes
## and wobbles when a snowball hits it, and stays in the yard until Main
## clears the actors. Snowballs find it through the "training_dummies" group
## and the homing shot chases it like a rival kid.

## Group snowballs and the homing shot use to find training dummies.
const GROUP := "training_dummies"
## Body height range a snowball must pass through to hit the dummy.
const HIT_BOTTOM := 0.05
const HIT_TOP := 2.1
const HIT_FLASH_TIME := 0.16
const WOBBLE_TIME := 0.42

## How many snowballs have hit the dummy.
var hits_taken := 0
## Total damage the dummy has taken. It has no health pool to run out.
var damage_taken := 0
## The kid the dummy turns to face (set when Main places it).
var target: Node3D = null

var _hit_flash := 0.0
var _wobble_t := 0.0
var _wobble_side := 1.0
var _visual: Node3D = null


func _ready() -> void:
	add_to_group(GROUP)
	_build_visual()
	_build_body()


## Solid like a rival kid, so the kid cannot walk through the dummy. It sits on
## the character layer (4); snowballs hit the dummy by height, not by a ray.
func _build_body() -> void:
	var body := StaticBody3D.new()
	body.name = "DummyBody"
	body.collision_layer = 4
	body.collision_mask = 0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.7
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	cs.shape = shape
	cs.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(cs)
	add_child(body)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	# Blender training dummy model (snow body, bullseye, arms, hat, carrot nose).
	var model := StreetPropLibrary.spawn(_visual, "town_training_dummy", Vector3.ZERO, 0.0)
	if model != null:
		model.name = "DummyModel"
	GameVisuals.flat_shadow(self, 0.5)


## Put the dummy at `pos` in the yard and turn it toward the kid. The same
## dummy is reused for every lesson, so a hit target is never replaced.
func place(pos: Vector3, player_node: Node3D) -> void:
	global_position = pos
	target = player_node
	_hit_flash = 0.0
	_wobble_t = 0.0
	if _visual != null:
		_visual.rotation = Vector3.ZERO
		_visual.scale = Vector3.ONE
	if player_node != null and is_instance_valid(player_node):
		var to_player := player_node.global_position - pos
		to_player.y = 0.0
		if to_player.length() > 0.1:
			rotation.y = atan2(-to_player.x, -to_player.z)


## The dummy can take any damage: every hit counts and it stays standing.
func take_hit(damage: int, dir: Vector3) -> bool:
	hits_taken += 1
	damage_taken += maxi(damage, 0)
	_hit_flash = HIT_FLASH_TIME
	_wobble_t = WOBBLE_TIME
	_wobble_side = 1.0 if dir.z >= 0.0 else -1.0
	return true


## The dummy never falls, so it is never knocked out.
func is_knocked_out() -> bool:
	return false


func _process(delta: float) -> void:
	if _visual == null:
		return
	if target != null and is_instance_valid(target):
		var to_player := target.global_position - global_position
		to_player.y = 0.0
		if to_player.length() > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(-to_player.x, -to_player.z), 1.0 - exp(-8.0 * delta))
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if _wobble_t > 0.0:
		_wobble_t = maxf(0.0, _wobble_t - delta)
	var flash := clampf(_hit_flash / HIT_FLASH_TIME, 0.0, 1.0)
	_visual.scale = Vector3(1.0 + 0.09 * flash, 1.0 - 0.07 * flash, 1.0 + 0.09 * flash)
	var wobble := clampf(_wobble_t / WOBBLE_TIME, 0.0, 1.0)
	_visual.rotation.x = sin((1.0 - wobble) * TAU) * 0.12 * wobble * _wobble_side
