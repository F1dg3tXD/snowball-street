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
## Fraction of a sign's max box a fitted name may fill. The 5% spare keeps a
## faint pixel of outline/shape rounding from touching the box edge.
const FIT_MARGIN := 0.95
## Smallest Label3D font size auto-fit may pick (still readable up close).
const MIN_FONT_SIZE := 8


## Text a named sign shows.
static func display_text(id: String) -> String:
	if ID_TEXT.has(id):
		return str(ID_TEXT[id])
	return id.replace("_", " ").to_upper()


## Pixel size that makes the cap height of the text `letter_height` metres.
static func pixel_size_for(letter_height: float) -> float:
	return maxf(letter_height, 0.05) / (float(FONT_SIZE) * CAP_RATIO)


## Font Label3D uses when no override is set: the project's fallback font.
static func metrics_font(label: Label3D = null) -> Font:
	if label != null and label.font != null:
		return label.font
	return ThemeDB.fallback_font


## Width in pixels of the uppercase text at `font_size`, including the
## outline glyphs that Label3D draws around the letters.
static func text_width_px(text: String, font: Font, font_size: int, outline_size: int = OUTLINE_SIZE) -> float:
	var use_font := font if font != null else ThemeDB.fallback_font
	var measured := use_font.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(font_size, 1))
	return measured.x + float(maxi(outline_size, 0)) * 2.0


## Measured size of a sign in metres at `font_size` (default full FONT_SIZE):
## x = rendered width (advance + outline), y = cap height of the letters.
static func measure_text(text: String, letter_height: float, font_size: int = FONT_SIZE, outline_size: int = OUTLINE_SIZE, font: Font = null) -> Vector2:
	var px := pixel_size_for(letter_height)
	var use_font := font if font != null else ThemeDB.fallback_font
	var width_m := text_width_px(text, use_font, font_size, outline_size) * px
	var cap_m := float(maxi(font_size, 1)) * CAP_RATIO * px
	return Vector2(width_m, cap_m)


## Outline thickness in pixels for a fitted font size. Label3D's outline is
## fixed in pixels, so keep it proportional when auto-fit shrinks the letters;
## otherwise a small fitted name gets an oversized outline and cannot fit the
## sign box height.
static func fitted_outline_size(font_size: int, base_outline: int = OUTLINE_SIZE) -> int:
	if base_outline <= 0:
		return 0
	if font_size >= FONT_SIZE:
		return base_outline
	return maxi(1, roundi(float(base_outline) * float(maxi(font_size, 1)) / float(FONT_SIZE)))


## Full rendered height in pixels of the uppercase glyphs plus the outline
## drawn on top and bottom (unlike Label3D.get_aabb(), which also includes the
## font's blank line box).
static func text_height_px(font_size: int, outline_size: int = OUTLINE_SIZE) -> float:
	return float(maxi(font_size, 1)) * CAP_RATIO + float(maxi(outline_size, 0)) * 2.0


## Label3D font size that fits the measured uppercase text (advance + outline
## width, cap height + top/bottom outline height) inside a sign box of
## `max_width` x `max_height` metres (0 or less = no limit on that axis).
## Never grows past FONT_SIZE; short names keep the requested cap height.
static func fit_font_size(text: String, letter_height: float, max_width: float = 0.0, max_height: float = 0.0, font: Font = null, outline_size: int = OUTLINE_SIZE) -> int:
	if max_width <= 0.0 and max_height <= 0.0:
		return FONT_SIZE
	var use_font := font if font != null else ThemeDB.fallback_font
	var px := pixel_size_for(letter_height)
	var upper := text.to_upper()
	var full_w := text_width_px(upper, use_font, FONT_SIZE, outline_size) * px
	var full_h := text_height_px(FONT_SIZE, outline_size) * px
	var scale := 1.0
	if max_width > 0.0 and full_w > 0.0001:
		scale = minf(scale, (max_width * FIT_MARGIN) / full_w)
	if max_height > 0.0 and full_h > 0.0001:
		scale = minf(scale, (max_height * FIT_MARGIN) / full_h)
	var size := clampi(int(floor(float(FONT_SIZE) * scale)), MIN_FONT_SIZE, FONT_SIZE)
	# Font metrics are integer-rounded per size: step down until the actual
	# requested font size (and its proportional outline) fits the raw box,
	# never just the margin.
	while size > MIN_FONT_SIZE:
		var outline_px := fitted_outline_size(size, outline_size)
		var w := text_width_px(upper, use_font, size, outline_px) * px
		var h := text_height_px(size, outline_px) * px
		var fits_w := max_width <= 0.0 or w <= max_width
		var fits_h := max_height <= 0.0 or h <= max_height
		if fits_w and fits_h:
			break
		size -= 1
	return size


## Build one named sign under `parent`. `letter_height` is the cap height in
## metres. Kept as the shared entry point used by the mall, the shop rooms and
## the neighborhood.
static func make(parent: Node3D, id: String, pos: Vector3, yaw: float = 0.0, letter_height: float = 0.5, color: Color = Color("ffd166"), with_light: bool = true) -> Node3D:
	return make_text(parent, "EnvSign_" + id, display_text(id), pos, yaw, letter_height, color, with_light)


## Build a named 3D text sign with any text (for example a rolled shop name)
## and an explicit root node name. When `max_width` and/or `max_height` are
## above zero (metres), the Label3D font size is reduced so the measured text
## (real font metrics + outline) fits that sign box; it never gets larger than
## `letter_height`.
static func make_text(parent: Node3D, node_name: String, text: String, pos: Vector3, yaw: float = 0.0, letter_height: float = 0.5, color: Color = Color("ffd166"), with_light: bool = true, max_width: float = 0.0, max_height: float = 0.0) -> Node3D:
	if parent == null:
		return null
	var upper := text.to_upper()
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation.y = yaw
	var label := Label3D.new()
	label.name = "Text"
	label.text = upper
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
	if max_width > 0.0 or max_height > 0.0:
		# Keep pixel_size fixed: changing the font size changes the physical
		# letter size by the same factor, and the text stays crisp and flat.
		# The outline shrinks with the font so both width and full outline
		# height stay inside the sign box.
		label.font_size = fit_font_size(upper, letter_height, max_width, max_height, label.font, label.outline_size)
		label.outline_size = fitted_outline_size(label.font_size, OUTLINE_SIZE)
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


## Width of a sign in metres, measured with the real default font (advance
## plus outline) at the requested letter height.
static func estimate_width(text: String, letter_height: float) -> float:
	return measure_text(text, letter_height, FONT_SIZE, OUTLINE_SIZE).x
