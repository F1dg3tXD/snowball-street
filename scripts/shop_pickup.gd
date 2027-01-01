extends Node3D
## Hidden collectible tucked inside a small facade store in Snowball Mall.
## kind == "heart" restores one heart; kind == "card" grants an upgrade card
## (card_id from Upgrades.UPGRADE_IDS). Collection is delegated to the owning
## MallComplex so main.gd can decide whether the player can take it
## (`shop_pickup_handler`) and award the effect. Pickups have no colliders and
## never show on the mini-map; they spin and bob in place until taken.
## Loaded by MallComplex via preload (no class_name cache needed).

const PICKUP_RANGE := 1.05
const HEIGHT_TOLERANCE := 1.9

var kind := "heart"
var card_id := ""
var floor_index := 0
var mall: Node3D = null
var _time := 0.0
var _base_y := 0.0
var _taken := false


func setup(p_kind: String, p_card_id: String, p_mall: Node3D, p_floor: int = 0) -> void:
	kind = p_kind
	card_id = p_card_id
	mall = p_mall
	floor_index = p_floor


func _ready() -> void:
	_taken = false
	_base_y = position.y
	_build_visual()


func _build_visual() -> void:
	if kind == "card":
		var card := GameVisuals.box(self, Vector3(0.46, 0.6, 0.06), Vector3(0.0, 0.0, 0.0), Color("7c5cff"), Vector3.ZERO, "HiddenCardMesh")
		card.material_override = GameVisuals.mat(Color("a78bfa"), 0.3, 1.4)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var star := GameVisuals.box(self, Vector3(0.24, 0.24, 0.08), Vector3(0.0, 0.02, 0.0), Color("ffd166"), Vector3(0.0, 0.0, 45.0), "HiddenCardStar")
		star.material_override = GameVisuals.mat(Color("ffd166"), 0.3, 2.2)
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var trim := GameVisuals.box(self, Vector3(0.36, 0.08, 0.075), Vector3(0.0, -0.21, 0.0), Color("f8fafc"), Vector3.ZERO, "HiddenCardTrim")
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		for side: float in [-1.0, 1.0]:
			var lobe := GameVisuals.sphere(self, 0.17, Vector3(side * 0.11, 0.08, 0.0), Color("ff4d6d"), Vector3(1.0, 1.0, 0.6), "HiddenHeartLobe")
			lobe.material_override = GameVisuals.mat(Color("ff4d6d"), 0.3, 1.5)
			lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tip := GameVisuals.box(self, Vector3(0.3, 0.3, 0.16), Vector3(0.0, -0.1, 0.0), Color("ff4d6d"), Vector3(0.0, 0.0, 45.0), "HiddenHeartTip")
		tip.material_override = GameVisuals.mat(Color("ff4d6d"), 0.3, 1.5)
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if _taken:
		return
	_time += delta
	rotation.y = _time * 1.8
	position.y = _base_y + 0.07 * sin(_time * 2.7)


func _physics_process(_delta: float) -> void:
	if _taken or mall == null or not is_instance_valid(mall) or not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group("player"):
		var n3 := node as Node3D
		if n3 == null or not is_instance_valid(n3):
			continue
		var active_v: Variant = n3.get("active")
		if active_v != null and not bool(active_v):
			continue
		var downed_v: Variant = n3.get("downed")
		if downed_v != null and bool(downed_v):
			continue
		var diff := n3.global_position - global_position
		if absf(diff.y) > HEIGHT_TOLERANCE:
			continue
		if Vector2(diff.x, diff.z).length() > PICKUP_RANGE:
			continue
		if bool(mall.call("request_shop_pickup", self, kind, card_id)):
			_taken = true
			queue_free()
			return
