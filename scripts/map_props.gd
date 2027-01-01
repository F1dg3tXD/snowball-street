class_name MapProps
extends RefCounted
## Prop builders shared by the infinite street streamer (scripts/world.gd) and
## the arena map scenes in res://maps (built by tools/build_maps.gd). Every
## prop is a full 3D Blender GLB model from res://models/props (town_* and
## street_* kits), recoloured per variant through surface material overrides.

const HOUSE_WALLS := [
	Color("f4a6a0"),
	Color("9ad9c7"),
	Color("ffe08a"),
	Color("c9b6f2"),
	Color("a9d6f5"),
	Color("ffc8a2"),
]
const HOUSE_ROOFS := [
	Color("d1495b"),
	Color("2a9d8f"),
	Color("4d6bfe"),
	Color("f4a261"),
	Color("7b5cd6"),
	Color("e76f51"),
]
const STALL_AWNINGS := [
	Color("ef476f"),
	Color("2ec4b6"),
	Color("7c5cff"),
	Color("ff9f1c"),
	Color("3a86ff"),
]
const SNOW_WHITE := Color("f6faff")
const SNOW_SHADE := Color("d9e8f8")
const HOUSE_MODELS: Array[String] = ["town_house_a", "town_house_b", "town_house_c"]


## Full 3D house model (walls, snow roof, chimney, door, windows) recoloured
## to the wall and roof accent colours. Front (door) faces local -Z.
static func build_house(wall_index: int, roof_index: int) -> Node3D:
	var house := Node3D.new()
	house.name = "House"
	var wall: Color = HOUSE_WALLS[wall_index % HOUSE_WALLS.size()] as Color
	var roof_accent: Color = HOUSE_ROOFS[roof_index % HOUSE_ROOFS.size()] as Color
	var variant := HOUSE_MODELS[posmod(wall_index + roof_index, HOUSE_MODELS.size())]
	var model := StreetPropLibrary.spawn(house, variant, Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
		style_house_model(model, wall, roof_accent)
	add_house_occluder(house)
	return house


## Recolour a town_house_* / save house GLB shell to a wall and roof colour.
static func style_house_model(model: Node, wall: Color, roof_accent: Color) -> void:
	if model == null:
		return
	StreetPropLibrary.override_surface(model, "HouseWall", GameVisuals.mat(wall, 0.85))
	StreetPropLibrary.override_surface(model, "HouseGable", GameVisuals.mat(wall.darkened(0.05), 0.85))
	StreetPropLibrary.override_surface(model, "HouseRoof", GameVisuals.mat(roof_accent, 0.70))


## Box occluder that matches the solid house block. With occlusion culling
## enabled the house hides scenery behind it from the camera. Called by
## build_house and by the arena loader for houses saved in map scenes.
static func add_house_occluder(house: Node3D) -> void:
	if house == null or house is OccluderInstance3D or house.has_node("HouseOccluder"):
		return
	var occ := OccluderInstance3D.new()
	occ.name = "HouseOccluder"
	var box := BoxOccluder3D.new()
	box.size = Vector3(5.5, 4.7, 4.9)
	occ.occluder = box
	occ.position = Vector3(0.0, 2.35, 0.0)
	house.add_child(occ)


## Snowy pine from the Blender street kit, scaled by `scale_factor`.
static func build_tree(scale_factor: float) -> Node3D:
	var tree := Node3D.new()
	tree.name = "SnowyPine"
	var variant := "street_pine_a" if scale_factor >= 1.0 else "street_pine_b"
	var model := StreetPropLibrary.spawn(tree, variant, Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
	tree.scale = Vector3.ONE * scale_factor
	return tree


## Street lamp from the Blender street kit with a recoloured glowing lantern.
static func build_lamp(glow_color: Color) -> Node3D:
	var lamp := Node3D.new()
	lamp.name = "LampPost"
	var model := StreetPropLibrary.spawn(lamp, "street_lamp", Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
		StreetPropLibrary.override_surface(model, "LampGlow", GameVisuals.mat(glow_color, 0.4, 1.6))
	return lamp


## Snowman from the Blender street kit, scaled by `scale_factor`.
static func build_snowman(scale_factor: float) -> Node3D:
	var man := Node3D.new()
	man.name = "Snowman"
	var model := StreetPropLibrary.spawn(man, "street_snowman", Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
	man.scale = Vector3.ONE * scale_factor
	return man


## Decorative gift stack recoloured with the festive stall palette.
static func build_deco_gift(color_index: int) -> Node3D:
	var gift := Node3D.new()
	gift.name = "DecoGift"
	var wrap: Color = STALL_AWNINGS[color_index % STALL_AWNINGS.size()] as Color
	var model := StreetPropLibrary.spawn(gift, "town_cover_gift", Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
		StreetPropLibrary.override_surface(model, "GiftWrap", GameVisuals.mat(wrap, 0.6))
		StreetPropLibrary.override_surface(model, "GiftWrapDark", GameVisuals.mat(wrap.darkened(0.12), 0.6))
	return gift


## Market stall with a striped awning recoloured from the stall palette.
static func build_stall(color_index: int) -> Node3D:
	var stall := Node3D.new()
	stall.name = "MarketStall"
	var awning: Color = STALL_AWNINGS[color_index % STALL_AWNINGS.size()] as Color
	var model := StreetPropLibrary.spawn(stall, "town_market_stall", Vector3.ZERO, 0.0)
	if model != null:
		model.name = "Model"
		StreetPropLibrary.override_surface(model, "AwningA", GameVisuals.mat(awning, 0.62))
	return stall
