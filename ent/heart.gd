class_name HeartPickup
extends Node3D
## Health pickup built on the Heart model (res://ent/heart.tscn and Heart.glb,
## the one 3D model made by hand for this project). Defines how many hearts it
## restores: in solo modes a rival kid can drop one, and standing next to it
## with room for another heart collects it. The model floats, spins and blinks
## out after `lifetime` seconds.

signal collected(heal_amount: int)

const PICKUP_RANGE := 0.95
const PICKUP_HEIGHT := 1.7
const HEART_SCALE := 0.4
const BLINK_TIME := 3.5

@export var heal_amount := 1
@export var lifetime := 16.0

var _time := 0.0
var _base_y := 0.0
var _taken := false


func _ready() -> void:
	add_to_group("heart_pickups")
	add_to_group("map_entity")
	_taken = false
	_base_y = position.y
	scale = Vector3.ONE * HEART_SCALE
	# The exported model root is a RigidBody3D. Freeze it so the heart stays
	# where it was dropped, lift the model so it sits on the snow, and turn off
	# its physics so it cannot push players or snowballs.
	var body := find_child("Heart_rigid", true, false) as RigidBody3D
	if body == null:
		# The exported Heart.glb root is a RigidBody3D child; older exports
		# named it Heart_rigid and newer ones name it Heart.
		for node: Node in find_children("*", "RigidBody3D", true, false):
			body = node as RigidBody3D
			break
	if body != null:
		body.freeze = true
		body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		body.collision_layer = 0
		body.collision_mask = 0
		body.gravity_scale = 0.0
		body.position.y += 1.0
		var shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if shape != null:
			shape.set_deferred("disabled", true)


func _process(delta: float) -> void:
	if _taken:
		return
	_time += delta
	if _time >= lifetime:
		_expire()
		return
	rotation.y = _time * 1.9
	position.y = _base_y + 0.05 + 0.06 * sin(_time * 2.8)
	if lifetime - _time < BLINK_TIME:
		visible = fmod(_time, 0.22) < 0.14


func _physics_process(_delta: float) -> void:
	if _taken:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or not player.active or player.downed:
		return
	if player.hearts >= player.max_hearts:
		return
	var flat := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	if flat <= PICKUP_RANGE + 0.36 and absf(player.global_position.y - _base_y) <= PICKUP_HEIGHT:
		_take()


func _take() -> void:
	if _taken:
		return
	_taken = true
	collected.emit(heal_amount)
	queue_free()


func _expire() -> void:
	if _taken:
		return
	_taken = true
	queue_free()
