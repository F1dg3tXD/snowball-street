class_name EnvSign
extends RefCounted
## Environment signs are real 3D text built with Label3D (see the Godot docs
## "3D text": Label3D is the recommended node for text in a 3D scene). Each
## sign sits flat on the geometry it belongs to, facing outward with no
## billboard, so it reads as painted/raised lettering on the wall or shop
## front. Signs are unshaded, outlined and can cast a soft coloured light.

## Display text for the named signs used across the mall and neighborhood.
const ID_TEXT := {
	"snowball_mall": "SNOWBALL MALL",
	"mall_sub": "3 FLOORS OF SHOPS",
	"directory": "DIRECTORY",
	"upgrade_shop": "UPGRADE SHOP",
	"santas_grotto": "SANTA'S GROTTO",
	"stairs": "STAIRS",
	"escalator": "ESCALATOR",
	"elevator": "ELEVATOR",
	"floor_1": "FLOOR 1",
	"floor_2": "FLOOR 2",
	"floor_3": "FLOOR 3",
	"floor_4": "FLOOR 4",
	"floor_5": "FLOOR 5",
	"floor_6": "FLOOR 6",
	"floor_7": "FLOOR 7",
	"floor_8": "FLOOR 8",
	"floor_9": "FLOOR 9",
	"floor_10": "FLOOR 10",
	"restrooms": "RESTROOMS",
	"food_court": "FOOD COURT",
}
const FONT_SIZE := 96
## Cap height of the default font is about 0.72 of the font size in pixels.
const CAP_RATIO := 0.72
const OUTLINE_SIZE := 22
const OUTLINE_COLOR := Color("0b1730")
const LIGHT_ENERGY := 1.2


## Text a named sign shows.
static func display_text(id: String) -> String:
	if ID_TEXT.has(id):
		return str(ID_TEXT[id])
	return id.replace("_", " ").to_upper()


## Pixel size that makes the cap height of the text `letter_height` metres.
static func pixel_size_for(letter_height: float) -> float:
	return maxf(letter_height, 0.05) / (float(FONT_SIZE) * CAP_RATIO)


## Build one named sign under `parent`. `letter_height` is the cap height in
## metres. Kept as the shared entry point used by the mall, the shop rooms and
## the neighborhood.
static func make(parent: Node3D, id: String, pos: Vector3, yaw: float = 0.0, letter_height: float = 0.5, color: Color = Color("ffd166"), with_light: bool = true) -> Node3D:
	return make_text(parent, "EnvSign_" + id, display_text(id), pos, yaw, letter_height, color, with_light)


## Build a named 3D text sign with any text (for example a rolled shop name)
## and an explicit root node name.
static func make_text(parent: Node3D, node_name: String, text: String, pos: Vector3, yaw: float = 0.0, letter_height: float = 0.5, color: Color = Color("ffd166"), with_light: bool = true) -> Node3D:
	if parent == null:
		return null
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation.y = yaw
	var label := Label3D.new()
	label.name = "Text"
	label.text = text.to_upper()
	label.font_size = FONT_SIZE
	label.pixel_size = pixel_size_for(letter_height)
	label.outline_size = OUTLINE_SIZE
	label.modulate = color
	label.outline_modulate = OUTLINE_COLOR
	# Flat 3D text on the geometry: never turns toward the camera and is
	# occluded by walls like real lettering. Alpha cut avoids the transparent
	# sorting problems Label3D can show (see the 3D text docs).
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.no_depth_test = false
	label.shaded = false
	label.fixed_size = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.alpha_scissor_threshold = 0.45
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(label)
	if with_light:
		var light := OmniLight3D.new()
		light.name = "SignGlow"
		light.light_color = color.lerp(Color(1.0, 1.0, 1.0), 0.35)
		light.light_energy = LIGHT_ENERGY
		light.omni_range = clampf(text.length() * letter_height * 0.45 + 2.4, 3.4, 14.0)
		light.position = Vector3(0.0, 0.0, 0.55)
		root.add_child(light)
	parent.add_child(root)
	return root


## Width of a sign in metres (rough estimate used to fit signs and lights).
static func estimate_width(text: String, letter_height: float) -> float:
	return float(text.length()) * letter_height * 0.68
