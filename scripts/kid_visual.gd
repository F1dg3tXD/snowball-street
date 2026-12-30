class_name KidVisual
extends RefCounted
## Builds the kid: the rigged models/kid.glb model (KidModel: mesh, skeleton,
## blend tree, held snowball and baked maps) and a flat ground shadow. The
## same builder is used for the player, every differently coloured rival and
## the menu diorama kids.

const SKIN_TONES := [
	Color("f6c8a8"),
	Color("e8b48f"),
	Color("cf9b77"),
	Color("f2c6a0"),
]


static func build(parent: Node3D, coat: Color, hat: Color, scarf: Color, skin: Color = Color("f6c8a8"), trim: Color = Color("fff4e6")) -> Dictionary:
	var shadow := GameVisuals.flat_shadow(parent, 0.48)

	var visual := Node3D.new()
	visual.name = "Visual"
	parent.add_child(visual)

	var model := KidModel.new()
	model.name = "KidModel"
	visual.add_child(model)
	model.ensure_built()
	model.apply_colors(coat, hat, scarf, skin, trim)

	return {
		"visual": visual,
		"shadow": shadow,
		"held_snowball": model.held_ball,
		"meshes": model.meshes,
		"animator": model,
	}
