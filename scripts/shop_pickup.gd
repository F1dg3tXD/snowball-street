extends Node3D
## Hidden collectible tucked inside a small facade store in Snowball Mall.
## kind == "heart" restores one heart; kind == "card" grants an upgrade card
## (card_id from Upgrades.UPGRADE_IDS). Collection is delegated to the owning
## MallComplex so main.gd can decide whether the player can take it
## (`shop_pickup_handler`) and award the effect. Pickups never show on the
## mini-map; they spin and bob in place until taken.
##
## Collection triggers on real contact: an Area3D on the player collision
## layer (2) catches the kid walking into the pickup, and a contact-distance
## check against the "player" group covers non-physics player proxies (and
## the mall_check pickup probe). Both paths ask the mall handler first, so a
## refused pickup (full hearts / card already owned) stays in place.
## Loaded by MallComplex via preload (no class_name cache needed).

## Centre-to-centre horizontal contact range for the group fallback. The kid
## capsule radius is 0.36 m, so this triggers as the player touches the card.
const PICKUP_RANGE := 1.05
## Radius of the Area3D trigger sphere around the pickup. The player capsule
## (radius 0.36 m) touches the sphere before overlapping the pickup centre.
const TRIGGER_RADIUS := 0.72
const HEIGHT_TOLERANCE := 1.9

var kind := "heart"
var card_id := ""
var floor_index := 0
var mall: Node3D = null
var _time := 0.0
var _base_y := 0.0
var _taken := false
var _trigger: Area3D = null


func setup(p_kind: String, p_card_id: String, p_mall: Node3D, p_floor: int = 0) -> void:
	kind = p_kind
	card_id = p_card_id
	mall = p_mall
	floor_index = p_floor


func _ready() -> void:
	_taken = false
	_base_y = position.y
	_build_visual()
	_build_trigger()


func _build_visual() -> void:
	if kind == "card":
		var card := GameVisuals.box(self, Vector3(0.52, 0.68, 0.06), Vector3(0.0, 0.0, 0.0), Color("7c5cff"), Vector3.ZERO, "HiddenCardMesh")
		card.material_override = GameVisuals.mat(Color("a78bfa"), 0.3, 1.4)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var star := GameVisuals.box(self, Vector3(0.27, 0.27, 0.08), Vector3(0.0, 0.02, 0.0), Color("ffd166"), Vector3(0.0, 0.0, 45.0), "HiddenCardStar")
		star.material_override = GameVisuals.mat(Color("ffd166"), 0.3, 2.2)
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var trim := GameVisuals.box(self, Vector3(0.40, 0.09, 0.075), Vector3(0.0, -0.24, 0.0), Color("f8fafc"), Vector3.ZERO, "HiddenCardTrim")
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		for side: float in [-1.0, 1.0]:
			var lobe := GameVisuals.sphere(self, 0.17, Vector3(side * 0.11, 0.08, 0.0), Color("ff4d6d"), Vector3(1.0, 1.0, 0.6), "HiddenHeartLobe")
			lobe.material_override = GameVisuals.mat(Color("ff4d6d"), 0.3, 1.5)
			lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tip := GameVisuals.box(self, Vector3(0.3, 0.3, 0.16), Vector3(0.0, -0.1, 0.0), Color("ff4d6d"), Vector3(0.0, 0.0, 45.0), "HiddenHeartTip")
		tip.material_override = GameVisuals.mat(Color("ff4d6d"), 0.3, 1.5)
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Area3D on the player collision layer: walking into the pickup fires
## body_entered for the real CharacterBody3D kid.
func _build_trigger() -> void:
	_trigger = Area3D.new()
	_trigger.name = "PickupTrigger"
	_trigger.collision_layer = 0
	_trigger.collision_mask = 2
	_trigger.monitoring = true
	_trigger.monitorable = false
	var shape := CollisionShape3D.new()
	shape.name = "TriggerShape"
	var sphere := SphereShape3D.new()
	sphere.radius = TRIGGER_RADIUS
	shape.shape = sphere
	# Centre the sphere between the pickup (0.96 m up) and the kid's capsule
	# centre (0.66 m up) so floor-height differences never miss a touch.
	shape.position = Vector3(0.0, -0.18, 0.0)
	_trigger.add_child(shape)
	_trigger.body_entered.connect(_on_body_entered)
	add_child(_trigger)


func _process(delta: float) -> void:
	if _taken:
		return
	_time += delta
	rotation.y = _time * 1.8
	position.y = _base_y + 0.07 * sin(_time * 2.7)


func _on_body_entered(body: Node3D) -> void:
	if body != null and is_instance_valid(body) and body.is_in_group("player"):
		_try_collect_from(body)


## Contact fallback: any active, standing node in the "player" group within
## touching distance of the pickup centre consumes it.
func _physics_process(_delta: float) -> void:
	if _taken or mall == null or not is_instance_valid(mall) or not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group("player"):
		var n3 := node as Node3D
		if n3 == null or not is_instance_valid(n3):
			continue
		if _try_collect_from(n3):
			return


func _try_collect_from(n3: Node3D) -> bool:
	if _taken or mall == null or not is_instance_valid(mall) or not is_inside_tree():
		return false
	if n3 == null or not is_instance_valid(n3) or not n3.is_inside_tree():
		return false
	var active_v: Variant = n3.get("active")
	if active_v != null and not bool(active_v):
		return false
	var downed_v: Variant = n3.get("downed")
	if downed_v != null and bool(downed_v):
		return false
	var diff := n3.global_position - global_position
	if absf(diff.y) > HEIGHT_TOLERANCE:
		return false
	if Vector2(diff.x, diff.z).length() > PICKUP_RANGE:
		return false
	if bool(mall.call("request_shop_pickup", self, kind, card_id)):
		_taken = true
		queue_free()
		return true
	return false


## Remove this pickup because another peer already collected it. No handler is
## called and no effect is granted.
func despawn_remote() -> void:
	if _taken:
		return
	_taken = true
	queue_free()
