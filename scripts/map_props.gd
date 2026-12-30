class_name MapProps
extends RefCounted
## Prop builders shared by the infinite street streamer (scripts/world.gd) and
## the arena map scenes in res://maps (built by tools/build_maps.gd). Every
## prop is made from GameVisuals primitives; nothing here needs a texture.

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


static func build_house(wall_index: int, roof_index: int) -> Node3D:
	var house := Node3D.new()
	house.name = "House"
	var wall: Color = HOUSE_WALLS[wall_index % HOUSE_WALLS.size()]
	var roof_accent: Color = HOUSE_ROOFS[roof_index % HOUSE_ROOFS.size()]
	var trim := Color("fffaf0")
	var gable_color := wall.darkened(0.05)

	# Main wall block + front/back gables (local front is -Z).
	GameVisuals.box(house, Vector3(5.6, 3.0, 5.0), Vector3(0.0, 1.5, 0.0), wall, Vector3.ZERO, "Walls")
	for gz: float in [-2.42, 2.42]:
		var gable := MeshInstance3D.new()
		gable.name = "Gable"
		var prism := PrismMesh.new()
		prism.size = Vector3(5.6, 1.8, 0.26)
		prism.material = GameVisuals.mat(gable_color)
		gable.mesh = prism
		gable.position = Vector3(0.0, 3.9, gz)
		house.add_child(gable)

	# Snow-covered gable roof: two sloped white slabs meeting at a ridge.
	var slope_deg := rad_to_deg(atan2(1.7, 3.25))
	GameVisuals.box(house, Vector3(3.74, 0.26, 6.0), Vector3(1.62, 3.97, 0.0), SNOW_WHITE, Vector3(0.0, 0.0, -slope_deg), "RoofSlabR")
	GameVisuals.box(house, Vector3(3.74, 0.26, 6.0), Vector3(-1.62, 3.97, 0.0), SNOW_WHITE, Vector3(0.0, 0.0, slope_deg), "RoofSlabL")
	GameVisuals.box(house, Vector3(0.34, 0.16, 6.06), Vector3(0.0, 4.83, 0.0), roof_accent, Vector3.ZERO, "RoofRidge")
	# Coloured eaves under the snow give each house a bright outline.
	GameVisuals.box(house, Vector3(0.18, 0.18, 6.04), Vector3(3.2, 3.10, 0.0), roof_accent, Vector3.ZERO, "EaveR")
	GameVisuals.box(house, Vector3(0.18, 0.18, 6.04), Vector3(-3.2, 3.10, 0.0), roof_accent, Vector3.ZERO, "EaveL")

	# Chimney with a snow cap.
	GameVisuals.box(house, Vector3(0.66, 1.5, 0.66), Vector3(1.55, 4.42, 1.25), Color("b5654f"), Vector3.ZERO, "Chimney")
	GameVisuals.box(house, Vector3(0.80, 0.15, 0.80), Vector3(1.55, 5.23, 1.25), SNOW_WHITE, Vector3.ZERO, "ChimneySnow")

	# Front door, frame, step and knob.
	GameVisuals.box(house, Vector3(1.22, 2.1, 0.10), Vector3(0.0, 1.1, -2.52), trim, Vector3.ZERO, "DoorFrame")
	GameVisuals.box(house, Vector3(0.96, 1.92, 0.12), Vector3(0.0, 0.96, -2.56), Color("6b4226"), Vector3.ZERO, "Door")
	GameVisuals.sphere(house, 0.065, Vector3(0.31, 1.0, -2.64), Color("ffd166"), Vector3.ONE, "DoorKnob")
	GameVisuals.box(house, Vector3(1.35, 0.12, 0.6), Vector3(0.0, 0.06, -2.82), Color("cbd5e1"), Vector3.ZERO, "DoorStep")
	GameVisuals.box(house, Vector3(1.5, 0.14, 0.7), Vector3(0.0, 2.2, -2.78), roof_accent, Vector3.ZERO, "DoorAwning")
	var lamp := GameVisuals.sphere(house, 0.11, Vector3(0.85, 2.05, -2.6), Color("fff3b0"), Vector3.ONE, "PorchLamp")
	lamp.material_override = GameVisuals.mat(Color("fff3b0"), 0.4, 0.9)

	# Two glowing front windows with frames, muntins and shutters.
	var window_mat := GameVisuals.mat(Color("ffe7a0"), 0.5, 0.55)
	for wx: float in [-1.75, 1.75]:
		GameVisuals.box(house, Vector3(1.12, 1.12, 0.10), Vector3(wx, 1.72, -2.52), trim, Vector3.ZERO, "WindowFrame")
		var glass := GameVisuals.box(house, Vector3(0.90, 0.90, 0.08), Vector3(wx, 1.72, -2.57), Color("ffe7a0"), Vector3.ZERO, "WindowGlass")
		glass.material_override = window_mat
		GameVisuals.box(house, Vector3(0.075, 0.92, 0.06), Vector3(wx, 1.72, -2.61), trim, Vector3.ZERO, "WindowBarV")
		GameVisuals.box(house, Vector3(0.92, 0.075, 0.06), Vector3(wx, 1.72, -2.61), trim, Vector3.ZERO, "WindowBarH")
		GameVisuals.box(house, Vector3(0.26, 0.98, 0.08), Vector3(wx - 0.74, 1.72, -2.53), roof_accent, Vector3.ZERO, "ShutterOuter")
		GameVisuals.box(house, Vector3(0.26, 0.98, 0.08), Vector3(wx + 0.74, 1.72, -2.53), roof_accent, Vector3.ZERO, "ShutterInner")

	add_house_occluder(house)
	return house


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


static func build_tree(scale_factor: float) -> Node3D:
	var tree := Node3D.new()
	tree.name = "SnowyPine"
	tree.scale = Vector3.ONE * scale_factor
	GameVisuals.cylinder(tree, 0.16, 0.22, 1.3, Vector3(0.0, 0.65, 0.0), Color("8a5a3c"), Vector3.ZERO, "Trunk")
	var green_a := Color("2f9270")
	var green_b := Color("3aa67f")
	# Stacked green cones with white snow caps.
	GameVisuals.cone(tree, 1.15, 1.65, Vector3(0.0, 1.80, 0.0), green_a, Vector3.ZERO, "Tier1")
	GameVisuals.cone(tree, 0.88, 0.82, Vector3(0.0, 2.34, 0.0), SNOW_WHITE, Vector3.ZERO, "Snow1")
	GameVisuals.cone(tree, 0.90, 1.45, Vector3(0.0, 2.62, 0.0), green_b, Vector3.ZERO, "Tier2")
	GameVisuals.cone(tree, 0.62, 0.68, Vector3(0.0, 3.08, 0.0), SNOW_WHITE, Vector3.ZERO, "Snow2")
	GameVisuals.cone(tree, 0.64, 1.20, Vector3(0.0, 3.32, 0.0), green_a, Vector3.ZERO, "Tier3")
	GameVisuals.cone(tree, 0.38, 0.48, Vector3(0.0, 3.66, 0.0), SNOW_WHITE, Vector3.ZERO, "Snow3")
	GameVisuals.sphere(tree, 0.13, Vector3(0.0, 3.95, 0.0), SNOW_WHITE, Vector3.ONE, "SnowTip")
	return tree


static func build_lamp(glow_color: Color) -> Node3D:
	var lamp := Node3D.new()
	lamp.name = "LampPost"
	var iron := Color("2b3a55")
	GameVisuals.cylinder(lamp, 0.13, 0.20, 0.24, Vector3(0.0, 0.12, 0.0), iron, Vector3.ZERO, "LampBase")
	GameVisuals.cylinder(lamp, 0.06, 0.075, 3.3, Vector3(0.0, 1.82, 0.0), iron, Vector3.ZERO, "LampPole")
	GameVisuals.box(lamp, Vector3(0.08, 0.08, 0.62), Vector3(0.0, 3.46, -0.26), iron, Vector3.ZERO, "LampArm")
	GameVisuals.cylinder(lamp, 0.12, 0.22, 0.16, Vector3(0.0, 3.58, -0.52), iron, Vector3.ZERO, "LampHood")
	var bulb := GameVisuals.sphere(lamp, 0.17, Vector3(0.0, 3.40, -0.52), glow_color, Vector3(1.0, 1.1, 1.0), "LampBulb")
	bulb.material_override = GameVisuals.mat(glow_color, 0.4, 1.6)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lamp


static func build_snowman(scale_factor: float) -> Node3D:
	var man := Node3D.new()
	man.name = "Snowman"
	man.scale = Vector3.ONE * scale_factor
	GameVisuals.sphere(man, 0.55, Vector3(0.0, 0.48, 0.0), SNOW_WHITE, Vector3(1.0, 0.9, 1.0), "SnowBody")
	GameVisuals.sphere(man, 0.40, Vector3(0.0, 1.18, 0.0), SNOW_WHITE, Vector3.ONE, "SnowTorso")
	GameVisuals.sphere(man, 0.28, Vector3(0.0, 1.74, 0.0), SNOW_WHITE, Vector3.ONE, "SnowHead")
	# Face looks toward local -Z.
	GameVisuals.sphere(man, 0.04, Vector3(-0.09, 1.80, -0.25), Color("1f2937"), Vector3.ONE, "SnowmanEyeL")
	GameVisuals.sphere(man, 0.04, Vector3(0.09, 1.80, -0.25), Color("1f2937"), Vector3.ONE, "SnowmanEyeR")
	GameVisuals.cone(man, 0.07, 0.34, Vector3(0.0, 1.72, -0.42), Color("ff8c1a"), Vector3(-90.0, 0.0, 0.0), "SnowmanNose")
	var scarf := GameVisuals.cylinder(man, 0.30, 0.34, 0.12, Vector3(0.0, 1.48, 0.0), Color("e63946"), Vector3.ZERO, "SnowmanScarf")
	scarf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GameVisuals.box(man, Vector3(0.14, 0.4, 0.08), Vector3(0.22, 1.24, -0.26), Color("e63946"), Vector3(0.0, 0.0, -8.0), "SnowmanScarfTail")
	GameVisuals.cylinder(man, 0.20, 0.26, 0.22, Vector3(0.0, 2.0, 0.0), Color("2b3a55"), Vector3.ZERO, "SnowmanHat")
	GameVisuals.cylinder(man, 0.34, 0.34, 0.05, Vector3(0.0, 1.90, 0.0), Color("2b3a55"), Vector3.ZERO, "SnowmanHatBrim")
	GameVisuals.box(man, Vector3(0.08, 0.08, 0.8), Vector3(-0.52, 1.32, -0.1), Color("8a5a3c"), Vector3(8.0, 0.0, 26.0), "SnowmanArmL")
	GameVisuals.box(man, Vector3(0.08, 0.08, 0.8), Vector3(0.52, 1.32, -0.1), Color("8a5a3c"), Vector3(8.0, 0.0, -26.0), "SnowmanArmR")
	GameVisuals.sphere(man, 0.05, Vector3(0.0, 1.12, -0.40), Color("1f2937"), Vector3.ONE, "SnowmanButton1")
	GameVisuals.sphere(man, 0.05, Vector3(0.0, 0.94, -0.48), Color("1f2937"), Vector3.ONE, "SnowmanButton2")
	return man


static func build_deco_gift(color_index: int) -> Node3D:
	var gift := Node3D.new()
	gift.name = "DecoGift"
	var wrap: Color = STALL_AWNINGS[color_index % STALL_AWNINGS.size()]
	var ribbon := Color("fff4d6")
	GameVisuals.box(gift, Vector3(0.94, 0.74, 0.94), Vector3(0.0, 0.37, 0.0), wrap, Vector3.ZERO, "GiftBig")
	GameVisuals.box(gift, Vector3(0.20, 0.76, 0.96), Vector3(0.0, 0.38, 0.0), ribbon, Vector3.ZERO, "GiftRibbonX")
	GameVisuals.box(gift, Vector3(0.96, 0.76, 0.20), Vector3(0.0, 0.38, 0.0), ribbon, Vector3.ZERO, "GiftRibbonZ")
	GameVisuals.box(gift, Vector3(0.56, 0.44, 0.56), Vector3(0.06, 0.96, -0.04), wrap.darkened(0.08), Vector3.ZERO, "GiftTop")
	GameVisuals.box(gift, Vector3(0.12, 0.46, 0.58), Vector3(0.06, 0.97, -0.04), ribbon, Vector3.ZERO, "GiftTopRibbonX")
	GameVisuals.box(gift, Vector3(0.58, 0.46, 0.12), Vector3(0.06, 0.97, -0.04), ribbon, Vector3.ZERO, "GiftTopRibbonZ")
	GameVisuals.sphere(gift, 0.11, Vector3(-0.06, 1.22, -0.04), ribbon, Vector3(1.2, 0.75, 0.9), "GiftBowL")
	GameVisuals.sphere(gift, 0.11, Vector3(0.18, 1.22, -0.04), ribbon, Vector3(1.2, 0.75, 0.9), "GiftBowR")
	GameVisuals.sphere(gift, 0.10, Vector3(-0.20, 1.21, 0.05), SNOW_WHITE, Vector3(1.3, 0.5, 1.2), "GiftSnow")
	return gift


static func build_stall(color_index: int) -> Node3D:
	var stall := Node3D.new()
	stall.name = "MarketStall"
	var awning: Color = STALL_AWNINGS[color_index % STALL_AWNINGS.size()]
	var wood := Color("a8713f")
	var wood_dark := Color("7d5029")
	var trim := Color("fff4e6")
	# Counter and back wall.
	GameVisuals.box(stall, Vector3(3.0, 0.9, 1.5), Vector3(0.0, 0.45, 0.0), wood, Vector3.ZERO, "StallCounter")
	GameVisuals.box(stall, Vector3(3.1, 0.1, 1.62), Vector3(0.0, 0.94, 0.0), wood_dark, Vector3.ZERO, "StallTop")
	GameVisuals.box(stall, Vector3(3.0, 1.5, 0.14), Vector3(0.0, 1.6, 0.68), wood_dark, Vector3.ZERO, "StallBack")
	# Four posts.
	for px: float in [-1.42, 1.42]:
		for pz: float in [-0.62, 0.62]:
			GameVisuals.box(stall, Vector3(0.12, 2.4, 0.12), Vector3(px, 1.2, pz), wood_dark, Vector3.ZERO, "StallPost")
	# Striped awning sloping toward the road (local -Z is the front).
	for i in 6:
		var stripe_color := awning if i % 2 == 0 else trim
		GameVisuals.box(stall, Vector3(0.54, 0.10, 2.0), Vector3(-1.38 + float(i) * 0.55, 2.44, -0.22), stripe_color, Vector3(-13.0, 0.0, 0.0), "AwningStripe")
	# Snow blanket on the awning and scalloped front edge.
	GameVisuals.box(stall, Vector3(3.2, 0.09, 1.1), Vector3(0.0, 2.60, 0.16), SNOW_WHITE, Vector3(-13.0, 0.0, 0.0), "AwningSnow")
	for i in 6:
		GameVisuals.sphere(stall, 0.16, Vector3(-1.38 + float(i) * 0.55, 2.22, -1.14), awning if i % 2 == 0 else trim, Vector3(1.0, 0.80, 0.5), "AwningScallop")
	# Goods on the counter: little boxes and a lantern.
	GameVisuals.box(stall, Vector3(0.45, 0.34, 0.45), Vector3(-0.9, 1.16, -0.1), Color("ef476f"), Vector3(0.0, 12.0, 0.0), "GoodsA")
	GameVisuals.box(stall, Vector3(0.38, 0.28, 0.38), Vector3(-0.35, 1.13, 0.12), Color("3a86ff"), Vector3.ZERO, "GoodsB")
	GameVisuals.cylinder(stall, 0.12, 0.14, 0.3, Vector3(0.7, 1.14, -0.05), Color("2ec4b6"), Vector3.ZERO, "GoodsC")
	var lantern := GameVisuals.sphere(stall, 0.16, Vector3(0.0, 2.0, -1.05), Color("ffd98a"), Vector3.ONE, "StallLantern")
	lantern.material_override = GameVisuals.mat(Color("ffd98a"), 0.4, 1.5)
	lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return stall
