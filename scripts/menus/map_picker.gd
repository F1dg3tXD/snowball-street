extends Control
## Map picker overlay for the main menu (opened as a template sub-menu).
## Shows only the maps that can run the selected solo mode
## (GameMaps.maps_for_mode): the card strip is rebuilt whenever the mode row
## changes (Tutorial, Infinite Dungeon, Infinite Run, Santa Hunt). Tutorial is
## the first mode shown on a new game. A card shows
## the mod's own preview image when it has one, else a hand-drawn preview. The
## whole panel is sized for a 720 px tall canvas (the smallest canvas the
## stretch mode gives) and its width follows the visible card count up to a
## clamped cap.
## Pressing an enabled card starts a solo run on that map and mode. Backing out
## calls hide(), which emits Control's native "hidden" signal; the animated
## main menu listens for that signal (template sub-menu contract) and restores
## its buttons.

signal map_chosen(map_id: String, mode_id: String, map_seed: int)

const CARD_SIZE := Vector2(260.0, 300.0)
const PREVIEW_H := 96.0
## Height of the cards strip: card + inner padding + slim horizontal scrollbar.
const CARDS_STRIP_H := CARD_SIZE.y + 24.0
const COVER_WORDS := {
	"snowbank": "Snowbanks",
	"car": "Cars",
	"bin": "Bins",
	"bench": "Benches",
	"fort": "Forts",
	"gift": "Gifts",
}

var _buttons: Dictionary = {}
var _card_footers: Dictionary = {}
var _selected := "tutorial"
var _selected_mode := GameModes.TUTORIAL
var _chosen := false
var _back_button: Button
var _panel: PanelContainer
var _panel_margin: MarginContainer
var _mode_label: Label
var _mode_desc: Label
var _prev_mode_button: Button
var _next_mode_button: Button
var _card_scroll: ScrollContainer
var _cards: HBoxContainer = null
var _nav: MenuInput = null
var _seed_row: HBoxContainer = null
var _seed_edit: LineEdit = null
var _seed_type_button: Button = null
var _seed_random_button: Button = null


## Miniature painted scene for each map (sky, hills, scenery, road, center
## markings and snow drift) drawn with plain canvas primitives.
class MapPreview extends Control:
	var config: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0.0, 60.0)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 16.0 or h < 16.0:
			return
		var sky_top := _cfg_color("sky_top", Color("5aa9ff"))
		var sky_bottom := _cfg_color("sky_horizon", Color("d7edff"))
		var ground := _cfg_color("ground", Color("eef6ff"))
		var road := _cfg_color("road", Color("b6c8dd"))
		var edge := _cfg_color("edge_line", Color("f8fbff"))
		var accent := _cfg_color("accent", Color("3a86ff"))
		var ix := 4.0
		var iy := 4.0
		var iw := w - 8.0
		var ih := h - 8.0

		var base := StyleBoxFlat.new()
		base.bg_color = sky_bottom
		base.set_corner_radius_all(14)
		draw_style_box(base, Rect2(0.0, 0.0, w, h))

		var horizon := iy + ih * 0.50
		for i in 6:
			var t0 := float(i) / 6.0
			var t1 := float(i + 1) / 6.0
			draw_rect(Rect2(ix, iy + (horizon - iy) * t0, iw, (horizon - iy) * (t1 - t0) + 1.0), sky_top.lerp(sky_bottom, t0))
		# Distant hills.
		var hill := sky_bottom.lerp(Color("8fa8d8"), 0.45)
		draw_colored_polygon(PackedVector2Array([
			Vector2(ix, horizon + 1.0), Vector2(ix + iw * 0.20, horizon - ih * 0.14),
			Vector2(ix + iw * 0.42, horizon - ih * 0.03), Vector2(ix + iw * 0.68, horizon - ih * 0.13),
			Vector2(ix + iw * 0.86, horizon - ih * 0.05), Vector2(ix + iw, horizon - ih * 0.10),
			Vector2(ix + iw, horizon + 1.0),
		]), hill)
		# Snowy ground.
		draw_rect(Rect2(ix, horizon, iw, iy + ih - horizon), ground)

		# Scenery silhouettes sitting on the horizon.
		var scenery := str(config.get("scenery", "street"))
		if scenery == "park":
			_draw_pine(ix + iw * 0.13, horizon + 4.0, ih * 0.40, Color("2f9270"))
			_draw_pine(ix + iw * 0.29, horizon + 2.0, ih * 0.54, Color("3aa67f"))
			_draw_pine(ix + iw * 0.88, horizon + 4.0, ih * 0.44, Color("2f9270"))
			draw_set_transform(Vector2(ix + iw * 0.56, horizon + ih * 0.24), 0.0, Vector2(1.0, 0.36))
			draw_circle(Vector2.ZERO, iw * 0.13, Color("a9dcf5"))
			draw_circle(Vector2.ZERO, iw * 0.085, Color("d4f1ff"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif scenery == "plaza":
			_draw_stall(ix + iw * 0.06, horizon + 2.0, iw * 0.19, ih * 0.34, Color("ffe08a"), Color("e63946"))
			_draw_stall(ix + iw * 0.74, horizon + 2.0, iw * 0.19, ih * 0.36, Color("ffd6a5"), Color("2ec4b6"))
			for i in 7:
				var f := float(i) / 6.0
				var lx := ix + iw * (0.30 + 0.40 * f)
				var ly := horizon - ih * 0.36 - sin(f * PI) * ih * 0.09
				draw_circle(Vector2(lx, ly), 2.4, Color("fff3c4"))
		elif scenery == "tutorial":
			# Practice yard: fence posts, a snowbank on the left and a scarf
			# target post on the right.
			for i in 6:
				var fx := ix + iw * (0.06 + float(i) * 0.176)
				draw_rect(Rect2(fx, horizon - ih * 0.16, 2.2, ih * 0.16), Color("8a5a3c"))
			draw_circle(Vector2(ix + iw * 0.24, horizon - ih * 0.02), iw * 0.075, Color("cfe0f2"))
			draw_circle(Vector2(ix + iw * 0.20, horizon - ih * 0.06), iw * 0.042, Color("f6faff"))
			var tx := ix + iw * 0.74
			draw_rect(Rect2(tx, horizon - ih * 0.30, iw * 0.035, ih * 0.30), Color("8a947f"))
			draw_rect(Rect2(tx - iw * 0.02, horizon - ih * 0.26, iw * 0.075, ih * 0.045), Color("ffd166"))
			draw_circle(Vector2(tx + iw * 0.017, horizon - ih * 0.35), iw * 0.05, Color("e63946"))
		else:
			_draw_house(ix + iw * 0.06, horizon + 2.0, iw * 0.23, ih * 0.34)
			_draw_pine(ix + iw * 0.82, horizon + 3.0, ih * 0.42, Color("2f9270"))
			_draw_pine(ix + iw * 0.93, horizon + 4.0, ih * 0.30, Color("3aa67f"))

		# Road band with the map's center marking style.
		var road_y := horizon + ih * 0.10
		var road_h := ih * 0.25
		draw_rect(Rect2(ix, road_y, iw, road_h), road)
		draw_rect(Rect2(ix, road_y, iw, 1.5), edge)
		draw_rect(Rect2(ix, road_y + road_h - 1.5, iw, 1.5), edge)
		var style := str(config.get("center_style", "dashes"))
		if style == "ice":
			var ribbon := StyleBoxFlat.new()
			ribbon.bg_color = Color(0.80, 0.94, 1.0, 0.92)
			ribbon.border_color = Color(1.0, 1.0, 1.0, 0.85)
			ribbon.set_border_width_all(1)
			ribbon.set_corner_radius_all(int(road_h * 0.3))
			draw_style_box(ribbon, Rect2(ix + iw * 0.05, road_y + road_h * 0.24, iw * 0.9, road_h * 0.52))
			draw_rect(Rect2(ix + iw * 0.22, road_y + road_h * 0.40, iw * 0.16, 1.6), Color(1.0, 1.0, 1.0, 0.9))
			draw_rect(Rect2(ix + iw * 0.58, road_y + road_h * 0.56, iw * 0.2, 1.6), Color(1.0, 1.0, 1.0, 0.9))
		elif style == "pavers":
			for row in 2:
				for col in 8:
					var px := ix + iw * (0.07 + float(col) * 0.108) + (iw * 0.05 if row == 1 else 0.0)
					var py := road_y + road_h * (0.28 + float(row) * 0.30)
					draw_rect(Rect2(px, py, iw * 0.075, road_h * 0.16), Color(1.0, 0.97, 0.92, 0.85))
		elif style == "yard":
			# Training Yard: yellow lane marks.
			for i in 5:
				draw_rect(Rect2(ix + iw * (0.08 + float(i) * 0.185), road_y + road_h * 0.5 - 1.4, iw * 0.10, road_h * 0.12), Color("ffd166"))
		else:
			for i in 5:
				draw_rect(Rect2(ix + iw * (0.08 + float(i) * 0.185), road_y + road_h * 0.5 - 1.4, iw * 0.10, road_h * 0.12), edge)

		# Snow drift in front of the road.
		var drift := StyleBoxFlat.new()
		drift.bg_color = ground.lightened(0.25)
		drift.corner_radius_bottom_left = 13
		drift.corner_radius_bottom_right = 13
		drift.corner_radius_top_left = 6
		drift.corner_radius_top_right = 6
		draw_style_box(drift, Rect2(2.0, iy + ih - ih * 0.15, w - 4.0, ih * 0.15))

		var frame := StyleBoxFlat.new()
		frame.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		frame.border_color = Color(accent.r, accent.g, accent.b, 0.7)
		frame.set_border_width_all(2)
		frame.set_corner_radius_all(14)
		draw_style_box(frame, Rect2(1.0, 1.0, w - 2.0, h - 2.0))

	func _cfg_color(key: String, fallback: Color) -> Color:
		var value: Variant = config.get(key, fallback)
		if value is Color:
			return value as Color
		return fallback

	func _draw_pine(x: float, base_y: float, tree_h: float, color: Color) -> void:
		var trunk_h := tree_h * 0.16
		draw_rect(Rect2(x - tree_h * 0.05, base_y - trunk_h, tree_h * 0.10, trunk_h), Color("8a5a3c"))
		for tier in 3:
			var f := float(tier) / 3.0
			var half_w := tree_h * (0.24 - f * 0.055)
			var y0 := base_y - trunk_h - tree_h * 0.74 * f
			var y1 := y0 - tree_h * 0.36
			draw_colored_polygon(PackedVector2Array([Vector2(x - half_w, y0), Vector2(x, y1), Vector2(x + half_w, y0)]), color)
			var cap_w := half_w * 0.42
			var cap_y := y0 - (y0 - y1) * 0.5
			draw_colored_polygon(PackedVector2Array([Vector2(x - cap_w, cap_y), Vector2(x, y1), Vector2(x + cap_w, cap_y)]), Color("f6faff"))

	func _draw_house(x: float, base_y: float, house_w: float, house_h: float) -> void:
		var wall_h := house_h * 0.56
		draw_rect(Rect2(x, base_y - wall_h, house_w, wall_h), Color("f4a6a0"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - house_w * 0.08, base_y - wall_h + 1.0),
			Vector2(x + house_w * 0.5, base_y - house_h * 1.08),
			Vector2(x + house_w * 1.08, base_y - wall_h + 1.0),
		]), Color("d1495b"))
		draw_rect(Rect2(x + house_w * 0.40, base_y - wall_h * 0.62, house_w * 0.20, wall_h * 0.62), Color("6b4226"))
		draw_rect(Rect2(x + house_w * 0.12, base_y - wall_h * 0.82, house_w * 0.18, wall_h * 0.30), Color("ffe7a0"))
		draw_rect(Rect2(x + house_w * 0.70, base_y - wall_h * 0.82, house_w * 0.18, wall_h * 0.30), Color("ffe7a0"))

	func _draw_stall(x: float, base_y: float, stall_w: float, stall_h: float, body: Color, canopy: Color) -> void:
		draw_rect(Rect2(x, base_y - stall_h * 0.62, stall_w, stall_h * 0.62), body)
		draw_rect(Rect2(x + stall_w * 0.36, base_y - stall_h * 0.36, stall_w * 0.28, stall_h * 0.36), body.darkened(0.35))
		var aw := stall_w * 1.12
		var ax := x - stall_w * 0.06
		draw_colored_polygon(PackedVector2Array([
			Vector2(ax + aw * 0.14, base_y - stall_h * 1.12),
			Vector2(ax + aw * 0.86, base_y - stall_h * 1.12),
			Vector2(ax + aw, base_y - stall_h * 0.62),
			Vector2(ax, base_y - stall_h * 0.62),
		]), canopy)
		for i in 3:
			var sx := ax + aw * (0.16 + 0.26 * float(i))
			draw_colored_polygon(PackedVector2Array([
				Vector2(sx, base_y - stall_h * 1.12),
				Vector2(sx + aw * 0.12, base_y - stall_h * 1.12),
				Vector2(sx + aw * 0.16, base_y - stall_h * 0.62),
				Vector2(sx + aw * 0.04, base_y - stall_h * 0.62),
			]), Color("fff4e6"))
		draw_circle(Vector2(x + stall_w * 0.5, base_y - stall_h * 1.24), 2.6, Color("ffd166"))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_nav = MenuInput.new()
	_nav.name = "PickerNav"
	add_child(_nav)
	_nav.get_ring = Callable(self, "_nav_ring")
	_nav.on_back = Callable(self, "_cancel")
	UiScale.scale_screen_root(self)


## Controller ring: every compatible map card, the mode buttons, the seed
## field (procedural modes) and Back.
func _nav_ring() -> Array:
	var out: Array = []
	for id_variant: Variant in _buttons.keys():
		out.append(_buttons[id_variant])
	out.append_array([_prev_mode_button, _next_mode_button])
	if _seed_row != null and _seed_row.visible:
		out.append_array([_seed_edit, _seed_type_button, _seed_random_button])
	out.append(_back_button)
	return out


## Called by the main menu after the picker is added. A new game opens on the
## Tutorial mode (the first solo mode); the last map stays selected when the
## Tutorial supports it. Focuses the selected card.
func setup(selected_id: String) -> void:
	_selected_mode = GameModes.TUTORIAL
	if _seed_edit != null and is_instance_valid(_seed_edit):
		_seed_edit.text = ""
	var wanted := GameMaps.normalize(selected_id)
	if GameMaps.supports_mode(wanted, _selected_mode):
		_selected = wanted
	else:
		_selected = "tutorial"
	if _mode_label != null and _mode_label.is_inside_tree():
		_refresh_mode_row()
		_refresh_cards()
	_focus_selected.call_deferred()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.14, 0.60)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "PickerCenter"
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Panel width is clamped to the viewport (see _clamp_panel_width) so extra
	# cards scroll inside the strip instead of pushing the panel off screen.
	_panel = MenuStyle.panel(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.75), 4, 30)
	_panel.name = "PickerPanel"
	_panel.clip_contents = false
	center.add_child(_panel)
	var panel := _panel
	resized.connect(_clamp_panel_width)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(MenuStyle.margin(vbox, 30, 18))
	vbox.add_child(MenuStyle.label("CHOOSE YOUR MAP", 44, MenuStyle.WHITE, Color("1d4fae"), 10, HORIZONTAL_ALIGNMENT_CENTER))
	vbox.add_child(MenuStyle.label("Pick a solo mode, then a map. Start with Tutorial, survive the Infinite Dungeon or roam Santa Hunt.", 17, MenuStyle.ICE, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))

	# Solo mode selector: Tutorial, Infinite Dungeon, Infinite Run or Santa Hunt.
	var mode_panel := MenuStyle.panel(Color(0.09, 0.17, 0.36, 0.72), Color(0.62, 0.85, 1.0, 0.3), 2, 18, 0)
	vbox.add_child(mode_panel)
	var mode_col := VBoxContainer.new()
	mode_col.add_theme_constant_override("separation", 0)
	mode_panel.add_child(MenuStyle.margin(mode_col, 16, 6))
	var mode_row := HBoxContainer.new()
	mode_row.name = "ModeRow"
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 12)
	mode_col.add_child(mode_row)
	_prev_mode_button = MenuStyle.button("Prev Mode", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(140.0, 38.0), 18)
	_prev_mode_button.name = "PrevModeButton"
	_prev_mode_button.pressed.connect(_cycle_mode.bind(-1))
	mode_row.add_child(_prev_mode_button)
	_mode_label = MenuStyle.label("MODE:  TUTORIAL", 23, MenuStyle.SUNNY, MenuStyle.NAVY, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_mode_label.name = "ModeLabel"
	_mode_label.custom_minimum_size = Vector2(280.0, 0.0)
	_mode_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_row.add_child(_mode_label)
	_next_mode_button = MenuStyle.button("Next Mode", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(140.0, 38.0), 18)
	_next_mode_button.name = "NextModeButton"
	_next_mode_button.pressed.connect(_cycle_mode.bind(1))
	mode_row.add_child(_next_mode_button)
	_mode_desc = MenuStyle.label("", 15, MenuStyle.SOFT, MenuStyle.NAVY, 3, HORIZONTAL_ALIGNMENT_CENTER)
	_mode_desc.name = "ModeDescription"
	# Long mode descriptions wrap inside the clamped panel instead of forcing
	# the panel wider than the viewport.
	_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_desc.max_lines_visible = 2
	_mode_desc.custom_minimum_size = Vector2(0.0, 0.0)
	mode_col.add_child(_mode_desc)

	# Cards live in a horizontal scroll box so mod maps fit beside built-ins.
	_card_scroll = ScrollContainer.new()
	_card_scroll.name = "CardScroll"
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.custom_minimum_size = Vector2(0.0, CARDS_STRIP_H)
	_card_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_scroll.clip_contents = true
	_card_scroll.follow_focus = true
	_card_scroll.get_v_scroll_bar().visible = false
	_card_scroll.get_h_scroll_bar().modulate = Color(1, 1, 1, 1)
	vbox.add_child(_card_scroll)
	_style_scrollbars()
	# Inner padding keeps the card shadows and rounded corners clear of the
	# scroll edges and the horizontal scrollbar.
	var cards_pad := MarginContainer.new()
	cards_pad.name = "CardsPad"
	cards_pad.add_theme_constant_override("margin_left", 10)
	cards_pad.add_theme_constant_override("margin_right", 10)
	cards_pad.add_theme_constant_override("margin_top", 4)
	cards_pad.add_theme_constant_override("margin_bottom", 6)
	cards_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_scroll.add_child(cards_pad)
	_cards = HBoxContainer.new()
	_cards.name = "Cards"
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 14)
	cards_pad.add_child(_cards)

	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 14)
	vbox.add_child(footer)
	# Custom map seed for the procedural modes (Infinite Dungeon, Infinite Run,
	# Santa Hunt). Empty = random seed. Only shown when the mode uses a seed.
	_seed_row = HBoxContainer.new()
	_seed_row.name = "SeedRow"
	_seed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_seed_row.add_theme_constant_override("separation", 8)
	footer.add_child(_seed_row)
	var seed_caption := MenuStyle.label("SEED", 16, MenuStyle.SUNNY, MenuStyle.NAVY, 4)
	seed_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_row.add_child(seed_caption)
	_seed_edit = LineEdit.new()
	_seed_edit.name = "SeedEdit"
	_seed_edit.placeholder_text = "RANDOM"
	_seed_edit.max_length = 9
	_seed_edit.custom_minimum_size = Vector2(118.0, 38.0)
	_seed_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seed_edit.add_theme_font_size_override("font_size", 17)
	_seed_row.add_child(_seed_edit)
	_seed_edit.focus_entered.connect(func() -> void:
		if _seed_edit.has_method("edit"):
			_seed_edit.call("edit")
	)
	_seed_edit.gui_input.connect(_on_seed_gui_input)
	_seed_edit.text_changed.connect(_on_seed_text_changed)
	_seed_type_button = MenuStyle.button("Type", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(70.0, 38.0), 17)
	_seed_type_button.name = "SeedTypeButton"
	_seed_type_button.pressed.connect(_open_seed_keyboard)
	_seed_row.add_child(_seed_type_button)
	_seed_random_button = MenuStyle.button("Random", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(94.0, 38.0), 17)
	_seed_random_button.name = "SeedRandomButton"
	_seed_random_button.pressed.connect(_on_seed_random_pressed)
	_seed_row.add_child(_seed_random_button)
	_back_button = MenuStyle.button("Back", MenuStyle.ICE, Color(0.10, 0.20, 0.40, 0.95), Vector2(170.0, 42.0), 20)
	_back_button.name = "BackButton"
	_back_button.pressed.connect(_cancel)
	footer.add_child(_back_button)
	vbox.add_child(MenuStyle.label("D-pad: browse  •  A / Enter: start  •  Mode buttons: switch solo mode  •  B / Esc: back", 15, MenuStyle.SOFT, MenuStyle.NAVY, 4, HORIZONTAL_ALIGNMENT_CENTER))
	_refresh_mode_row()
	_refresh_cards()


## Clamp the picker panel to the viewport width so a row of compatible maps
## that grows past the screen stays on screen and scrolls horizontally inside
## CardScroll. With few cards the panel shrinks toward the card strip (up to
## its floor width), so it never stretches across a wide screen with one card.
func _clamp_panel_width() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	var vp_w := size.x
	if vp_w < 16.0 and is_inside_tree():
		vp_w = get_viewport_rect().size.x
	if vp_w < 16.0:
		return
	var max_w := clampf(vp_w - 48.0, 360.0, 1180.0)
	var count := GameMaps.maps_for_mode(_selected_mode).size()
	var natural := 0.0
	if count > 0:
		natural = float(count) * CARD_SIZE.x + float(count - 1) * 14.0 + 20.0 + 76.0
	var floor_w := minf(650.0, max_w)
	var clamped := clampf(maxf(natural, floor_w), 360.0, max_w)
	_panel.custom_minimum_size = Vector2(clamped, 0.0)
	if _card_scroll != null and is_instance_valid(_card_scroll):
		# Leave room for the panel margins and border so the whole panel stays
		# at or below the clamped width.
		_card_scroll.custom_minimum_size = Vector2(maxf(200.0, clamped - 76.0), CARDS_STRIP_H)


## Clamp the panel, wait a frame for the layout to settle, clamp again and
## scroll the selected card into the new, narrower strip.
func _reflow_cards() -> void:
	if not is_inside_tree():
		return
	_clamp_panel_width()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_clamp_panel_width()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_reveal_selected()


## Scroll strip diagnostics (used by tests and callers that check the clamp).
func panel_rect() -> Rect2:
	return _panel.get_global_rect() if _panel != null and is_instance_valid(_panel) else Rect2()


func card_scroll_node() -> ScrollContainer:
	return _card_scroll


## Slim horizontal scrollbar so it does not cover the cards.
func _style_scrollbars() -> void:
	var bar := _card_scroll.get_h_scroll_bar()
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.10, 0.22, 0.55)
	track.set_corner_radius_all(4)
	track.content_margin_top = 0.0
	track.content_margin_bottom = 0.0
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(0.62, 0.85, 1.0, 0.65)
	grabber.set_corner_radius_all(4)
	var grabber_hot := grabber.duplicate() as StyleBoxFlat
	grabber_hot.bg_color = Color(0.62, 0.85, 1.0, 0.9)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grabber)
	bar.add_theme_stylebox_override("grabber_highlight", grabber_hot)
	bar.add_theme_stylebox_override("grabber_pressed", grabber_hot)


func _make_card(id: String) -> Button:
	var config := GameMaps.get_map(id)
	var accent := GameMaps.color_of(config, "accent", Color("3a86ff"))
	var button := Button.new()
	button.name = "Card_" + id
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var base := MenuStyle.CARD_BG
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(20)
		sb.bg_color = base
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0.0, 0.03, 0.1, 0.35)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0.0, 4.0)
		if state == "hover":
			sb.bg_color = base.lightened(0.08)
			sb.border_color = accent
		elif state == "pressed":
			sb.bg_color = base.darkened(0.12)
			sb.border_color = accent.lightened(0.2)
		elif state == "focus":
			sb.bg_color = base.lightened(0.10)
			sb.border_color = MenuStyle.SUNNY
			sb.set_border_width_all(5)
		elif state == "disabled":
			sb.bg_color = base.darkened(0.28)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.18)
		button.add_theme_stylebox_override(state, sb)
	MenuStyle.add_focus_lift(button)
	button.focus_entered.connect(func() -> void: _selected = id)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.grab_focus()
	)
	button.pressed.connect(_choose.bind(id))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 13)
	pad.add_theme_constant_override("margin_right", 13)
	pad.add_theme_constant_override("margin_top", 11)
	pad.add_theme_constant_override("margin_bottom", 11)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(pad)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(col)

	# Preview box: the mod's own preview image when it has one, else the
	# hand-drawn miniature. clip_contents keeps the image inside the rounded
	# card area.
	var preview_box := Control.new()
	preview_box.custom_minimum_size = Vector2(0.0, PREVIEW_H)
	preview_box.clip_contents = true
	preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(preview_box)
	var preview_texture := GameMaps.preview_texture(id)
	if preview_texture != null:
		var image := TextureRect.new()
		image.name = "Preview"
		image.texture = preview_texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_box.add_child(image)
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var preview := MapPreview.new()
		preview.name = "Preview"
		preview.config = config
		preview_box.add_child(preview)
		preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var title_label := MenuStyle.label(str(config.get("name", id)), 23, MenuStyle.WHITE, MenuStyle.NAVY, 5)
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(title_label)
	col.add_child(MenuStyle.label("BY " + GameMaps.author_of(id).to_upper(), 11, Color("9fd8ff"), MenuStyle.NAVY, 3))

	var tagline := MenuStyle.label(str(config.get("tagline", "")), 13, MenuStyle.SOFT, MenuStyle.NAVY, 2)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tagline.max_lines_visible = 2
	tagline.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tagline.custom_minimum_size = Vector2(0.0, 32.0)
	col.add_child(tagline)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)

	col.add_child(MenuStyle.label("COVER:  " + _cover_summary(config), 12, Color("b9d7f5"), MenuStyle.NAVY, 3))
	var footer := MenuStyle.label("PLAY SOLO  »", 18, accent.lightened(0.25), MenuStyle.NAVY, 5)
	col.add_child(footer)
	_card_footers[id] = footer
	return button


func _cover_summary(config: Dictionary) -> String:
	var words: Array[String] = []
	var kinds: Variant = config.get("cover_kinds", {})
	if kinds is Dictionary:
		for key_variant: Variant in (kinds as Dictionary).keys():
			var key := str(key_variant)
			var word: String = str(COVER_WORDS.get(key, key.capitalize()))
			words.append(word)
			if words.size() >= 3:
				break
	return "  •  ".join(PackedStringArray(words))


## Cycle the solo mode (Tutorial -> Infinite Dungeon -> Infinite Run -> Santa Hunt).
func _cycle_mode(step: int) -> void:
	var modes: Array[String] = GameModes.SOLO_MODES
	var idx := maxi(0, modes.find(_selected_mode))
	idx = (idx + step + modes.size()) % modes.size()
	_selected_mode = modes[idx]
	_refresh_mode_row()
	_refresh_cards()


func _refresh_mode_row() -> void:
	if _seed_row != null and is_instance_valid(_seed_row):
		_seed_row.visible = GameModes.uses_map_seed(_selected_mode)
		# Infinite Run's empty seed is its classic default street; the
		# neighborhood modes roll a fresh random seed when the field is empty.
		_seed_edit.placeholder_text = "DEFAULT" if _selected_mode == GameModes.INFINITE else "RANDOM"
	if _mode_label != null:
		_mode_label.text = "MODE:  " + GameModes.display_name(_selected_mode).to_upper()
	if _mode_desc != null:
		var modes := GameMaps.maps_for_mode(_selected_mode)
		var line := "%s  •  %d map%s ready" % [GameModes.description(_selected_mode), modes.size(), "" if modes.size() == 1 else "s"]
		if _selected_mode == GameModes.DUNGEON:
			var best := Leaderboard.best_score()
			line += "  •  BEST %05d" % best if best > 0 else "  •  NO SCORES YET"
		_mode_desc.text = line


## Rebuild the card strip with only the maps compatible with the selected
## mode (GameMaps.maps_for_mode). Cards for other modes are not created at all.
func _refresh_cards() -> void:
	if _cards == null or not is_instance_valid(_cards):
		return
	var compatible := GameMaps.maps_for_mode(_selected_mode)
	var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_was_card := focus_owner is Button and _buttons.values().has(focus_owner)
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_card_footers.clear()
	if not compatible.has(_selected):
		_selected = compatible[0] if not compatible.is_empty() else ""
	var footer_text := "PLAY %s  »" % GameModes.display_name(_selected_mode).to_upper()
	var made: Array = []
	for id: String in compatible:
		var card := _make_card(id)
		_cards.add_child(card)
		_buttons[id] = card
		made.append(card)
		var footer := _card_footers.get(id) as Label
		if footer != null:
			footer.text = footer_text
	MenuStyle.stagger_in(made, 0.0, 0.045, 0.22, 0.96)
	# If the focused card was rebuilt away, move focus to a compatible card.
	if (focus_was_card or focus_owner == null) and not compatible.is_empty() and _nav != null:
		_focus_selected.call_deferred()
	# Wait for the clamped panel to reflow before scrolling the selected card
	# into view, so a longer/shorter mode row cannot hide a compatible card.
	_reflow_cards.call_deferred()


func _focus_selected() -> void:
	if not is_inside_tree():
		return
	var button := _buttons.get(_selected) as Button
	if button == null:
		for id_variant: Variant in _buttons.keys():
			var candidate := _buttons[str(id_variant)] as Button
			if candidate != null:
				_selected = str(id_variant)
				button = candidate
				break
	if button != null:
		button.grab_focus()
		return
	if _back_button != null:
		_back_button.grab_focus()


## Scroll the card strip to the selected compatible card.
func _reveal_selected() -> void:
	if not is_inside_tree() or _card_scroll == null:
		return
	var button := _buttons.get(_selected) as Button
	if button == null:
		for id_variant: Variant in _buttons.keys():
			var candidate := _buttons[str(id_variant)] as Button
			if candidate != null:
				_selected = str(id_variant)
				button = candidate
				break
		if button == null:
			return
	# Ensure the selected card is scrolled fully into the visible strip.
	_card_scroll.ensure_control_visible(button)


## Parse the seed field: empty or 0 means random (0).
func seed_value() -> int:
	if _seed_edit == null or not is_instance_valid(_seed_edit):
		return 0
	var txt := _seed_edit.text.strip_edges()
	if txt.is_empty():
		return 0
	return clampi(int(txt), 0, 999999999)


func _on_seed_text_changed(new_text: String) -> void:
	var digits := ""
	for i in new_text.length():
		var c := new_text[i]
		if c >= "0" and c <= "9":
			digits += c
		if digits.length() >= _seed_edit.max_length:
			break
	if _seed_edit.text != digits:
		var caret := _seed_edit.caret_column
		_seed_edit.text = digits
		_seed_edit.caret_column = mini(caret, digits.length())


func _on_seed_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			_seed_edit.release_focus()
			_seed_type_button.grab_focus.call_deferred()
			return
	var confirm := false
	if event is InputEventAction:
		var act := event as InputEventAction
		confirm = act.pressed and act.action == "ui_accept"
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		confirm = pad.pressed and not pad.is_echo() and pad.is_action("button_a")
	if confirm:
		get_viewport().set_input_as_handled()
		_open_seed_keyboard()


func _open_seed_keyboard() -> void:
	if _seed_edit == null or not is_instance_valid(_seed_edit):
		return
	if _nav != null:
		_nav.set_enabled(false)
	var keyboard := OnscreenKeyboard.new()
	keyboard.name = "OnscreenKeyboard"
	add_child(keyboard)
	keyboard.closed.connect(func() -> void:
		if _nav != null and is_instance_valid(_nav):
			_nav.set_enabled(true)
		if _seed_type_button != null and is_instance_valid(_seed_type_button) and is_inside_tree():
			_seed_type_button.grab_focus.call_deferred()
	)
	keyboard.open_for(_seed_edit, "MAP SEED", "seed", 9)


func _clear_seed() -> void:
	if _seed_edit != null and is_instance_valid(_seed_edit):
		_seed_edit.text = ""


## Fill the field with a random non-zero seed (works for every procedural
## mode; empty still means random neighborhood / default street).
func _on_seed_random_pressed() -> void:
	if _seed_edit == null or not is_instance_valid(_seed_edit):
		return
	_seed_edit.text = str(randi_range(1, 999999999))
	_seed_edit.caret_column = _seed_edit.text.length()


func _choose(map_id: String) -> void:
	if _chosen:
		return
	if not GameMaps.supports_mode(map_id, _selected_mode):
		return
	_chosen = true
	map_chosen.emit(map_id, _selected_mode, seed_value() if GameModes.uses_map_seed(_selected_mode) else 0)


func _cancel() -> void:
	if _chosen:
		return
	_chosen = true
	# Hiding emits the native CanvasItem "hidden" signal.
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if _chosen:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		# Keys in the focused seed field belong to the text field.
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_cancel()
