class_name MoneyPickup
extends Node3D
## Coin drop from a knocked-out rival. Walks over the kid to collect; the
## Mall's shop cell takes the money for upgrade cards.

const GROUP := "money_pickups"
const PICKUP_RANGE := 1.55

var value := 1
var collected_flag := false
var _t := 0.0
var _visual: Node3D


func setup(p_value: int) -> void:
	value = maxi(1, p_value)
	name = "MoneyPickup_%d" % value


func _ready() -> void:
	add_to_group(GROUP)
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var coin := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.24
	cyl.height = 0.06
	cyl.radial_segments = 16
	cyl.material = GameVisuals.mat(Color("ffd166"), 0.3, 1.6)
	coin.mesh = cyl
	coin.rotation.x = deg_to_rad(90.0)
	_visual.add_child(coin)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.28
	rim_mesh.bottom_radius = 0.28
	rim_mesh.height = 0.025
	rim_mesh.radial_segments = 16
	rim_mesh.material = GameVisuals.mat(Color("c98a14"), 0.45, 0.8)
	rim.mesh = rim_mesh
	rim.rotation.x = deg_to_rad(90.0)
	_visual.add_child(rim)
	GameVisuals.box(_visual, Vector3(0.09, 0.17, 0.075), Vector3.ZERO, Color("fff3b0")).name = "Dollar"
	_visual.position.y = 0.12


func _process(delta: float) -> void:
	_t += delta
	if _visual != null and is_instance_valid(_visual):
		_visual.rotation.y = _t * 2.6
		_visual.position.y = 0.12 + sin(_t * 3.4) * 0.07


func collect() -> void:
	collected_flag = true
	queue_free()
