extends Node
## 3D text sign font-size fitting checks for EnvSign.make_text().
## Verifies measured Label3D bounds fit the requested sign box, short names
## keep their cap height, and the default (no box) behavior is unchanged.
## Run: godot --headless --path . res://tests/sign_fit_check.tscn

const BOXES: Array[Vector2] = [
	Vector2(2.3, 0.5),
	Vector2(5.0, 0.56),
	Vector2(7.8, 0.56),
	Vector2(5.1, 0.6),
]
const LONG_NAMES: Array[String] = [
	"CHRISTMAS CANDLE EMPORIUM",
	"FROSTY LANTERN",
	"MERRY MARKET",
	"SWEET TREATS",
]

var checks := 0
var fails := 0


func _check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		fails += 1
		print("FAIL: " + what)


func _wait_frames(count: int = 2) -> void:
	for i in count:
		await get_tree().process_frame


func _make(holder: Node3D, text: String, letter_height: float, max_w: float = 0.0, max_h: float = 0.0, with_light: bool = false) -> Node3D:
	return EnvSign.make_text(holder, "Sign", text, Vector3.ZERO, 0.0, letter_height, Color("ffd166"), with_light, max_w, max_h)


func _label_of(root: Node3D) -> Label3D:
	return root.get_node_or_null("Text") as Label3D


func _run_boxes() -> void:
	var holder := Node3D.new()
	add_child(holder)
	for box: Vector2 in BOXES:
		for name_text: String in LONG_NAMES:
			var root := _make(holder, name_text, 0.5, box.x, box.y)
			await _wait_frames()
			var label := _label_of(root)
			_check(root != null and label != null, "sign builds Label3D for %s in %.1fx%.2f box" % [name_text, box.x, box.y])
			if label == null:
				continue
			var font: Font = ThemeDB.fallback_font
			var adv: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
			var with_outline := adv + float(label.outline_size) * 2.0 * label.pixel_size
			var aabb := label.get_aabb()
			var cap := float(label.font_size) * EnvSign.CAP_RATIO * label.pixel_size
			var full_h := EnvSign.text_height_px(label.font_size, label.outline_size) * label.pixel_size
			_check(label.text == name_text.to_upper() and label.billboard == BaseMaterial3D.BILLBOARD_DISABLED and label.alpha_cut == Label3D.ALPHA_CUT_DISCARD and not label.shaded, "%s keeps flat uppercase styling in %.1fx%.2f box" % [name_text, box.x, box.y])
			_check(label.font_size <= EnvSign.FONT_SIZE, "%s font size never grows past default in %.1fx%.2f box (fs %d)" % [name_text, box.x, box.y, label.font_size])
			_check(aabb.size.x <= box.x + 0.001, "%s rendered Label3D AABB width %.3f fits box width %.2f" % [name_text, aabb.size.x, box.x])
			_check(absf(aabb.size.x - adv) <= 0.02, "%s Label3D rendered width matches real font metrics (%.3f vs %.3f)" % [name_text, aabb.size.x, adv])
			_check(with_outline <= box.x + 0.001, "%s measured width with outline %.3f fits box width %.2f" % [name_text, with_outline, box.x])
			_check(cap <= box.y + 0.001, "%s cap height %.3f fits box height %.2f" % [name_text, cap, box.y])
			_check(full_h <= box.y + 0.001, "%s cap + top/bottom outline height %.3f fits box height %.2f" % [name_text, full_h, box.y])
			_check(label.outline_size == EnvSign.fitted_outline_size(label.font_size), "%s outline shrinks with its fitted font size (%d px for fs %d)" % [name_text, label.outline_size, label.font_size])
			_check(not label.text.is_empty() and label.pixel_size > 0.0 and label.font_size > 0, "%s has valid font size and pixel size" % name_text)
			root.queue_free()
	await _wait_frames()
	holder.queue_free()
	await _wait_frames()


func _run_short_and_default() -> void:
	var holder := Node3D.new()
	add_child(holder)
	# Short name in a generous box keeps the full requested cap height.
	var short_root := _make(holder, "CAFE", 0.5, 5.0, 0.9)
	await _wait_frames()
	var short_label := _label_of(short_root)
	_check(short_label != null and short_label.font_size == EnvSign.FONT_SIZE, "short name CAFE keeps the full default font size in a 5.0x0.9 box")
	_check(short_label != null and is_equal_approx(short_label.pixel_size, EnvSign.pixel_size_for(0.5)), "short name CAFE keeps pixel_size for the requested 0.5 m cap height")
	if short_label != null:
		var cap := float(short_label.font_size) * EnvSign.CAP_RATIO * short_label.pixel_size
		_check(absf(cap - 0.5) < 0.001, "short name CAFE renders at the requested 0.5 m cap height (%.3f)" % cap)
		_check(short_label.get_aabb().size.x <= 5.0, "short name CAFE fits the 5.0 m box width")
		var short_full_h := EnvSign.text_height_px(short_label.font_size, short_label.outline_size) * short_label.pixel_size
		_check(short_full_h <= 0.9 + 0.001, "short name CAFE outlined height %.3f fits the 0.9 m box" % short_full_h)
	short_root.queue_free()

	# A short name in a tight sign band shrinks so the outline also fits.
	var kiosk_root := _make(holder, "SHOP", 0.45, 2.3, 0.5)
	await _wait_frames()
	var kiosk_label := _label_of(kiosk_root)
	_check(kiosk_label != null and kiosk_label.font_size < EnvSign.FONT_SIZE, "short kiosk name SHOP shrinks to fit a 2.3x0.5 box including its outline")
	if kiosk_label != null:
		_check(kiosk_label.get_aabb().size.x <= 2.3, "short kiosk name SHOP fits the 2.3 m box width")
		var kiosk_full_h := EnvSign.text_height_px(kiosk_label.font_size, kiosk_label.outline_size) * kiosk_label.pixel_size
		_check(kiosk_full_h <= 0.5 + 0.001, "short kiosk name SHOP outlined height %.3f fits 0.5 m" % kiosk_full_h)
	kiosk_root.queue_free()

	# A long name in a tight box must actually shrink its font size.
	var long_root := _make(holder, "CHRISTMAS CANDLE EMPORIUM", 0.5, 2.3, 0.5)
	await _wait_frames()
	var long_label := _label_of(long_root)
	_check(long_label != null and long_label.font_size < EnvSign.FONT_SIZE, "long name shrinks its Label3D font size in a 2.3 m box")
	if long_label != null:
		var long_full_h := EnvSign.text_height_px(long_label.font_size, long_label.outline_size) * long_label.pixel_size
		_check(long_label.get_aabb().size.x <= 2.3 and long_full_h <= 0.5 + 0.001, "long name's full outlined size fits the 2.3x0.5 box (height %.3f)" % long_full_h)
	long_root.queue_free()

	var market_root := _make(holder, "MERRY MARKET", 0.5, 5.0, 0.56)
	await _wait_frames()
	var market_label := _label_of(market_root)
	_check(market_label != null and market_label.font_size < EnvSign.FONT_SIZE, "MERRY MARKET shrinks to fit the 5.0 m storefront box")
	if market_label != null:
		_check(market_label.get_aabb().size.x <= 5.0, "MERRY MARKET rendered width fits 5.0 m")
		var market_full_h := EnvSign.text_height_px(market_label.font_size, market_label.outline_size) * market_label.pixel_size
		_check(market_full_h <= 0.56 + 0.001, "MERRY MARKET outlined height %.3f fits 0.56 m" % market_full_h)
	market_root.queue_free()

	# Height limit shrinks a too-tall cap height but never enlarges a small one.
	var tall_root := _make(holder, "TALL", 0.9, 5.0, 0.56)
	await _wait_frames()
	var tall_label := _label_of(tall_root)
	_check(tall_label != null and tall_label.font_size < EnvSign.FONT_SIZE, "height box shrinks a 0.9 m letter height to fit 0.56 m")
	if tall_label != null:
		var tall_cap := float(tall_label.font_size) * EnvSign.CAP_RATIO * tall_label.pixel_size
		_check(tall_cap <= 0.56 + 0.001, "height-fitted cap height %.3f fits the 0.56 m box" % tall_cap)
		var tall_full_h := EnvSign.text_height_px(tall_label.font_size, tall_label.outline_size) * tall_label.pixel_size
		_check(tall_full_h <= 0.56 + 0.001, "height-fitted outlined height %.3f fits the 0.56 m box" % tall_full_h)
	tall_root.queue_free()

	var small_root := _make(holder, "HI", 0.2, 5.0, 0.9)
	await _wait_frames()
	var small_label := _label_of(small_root)
	_check(small_label != null and small_label.font_size == EnvSign.FONT_SIZE and is_equal_approx(small_label.pixel_size, EnvSign.pixel_size_for(0.2)), "small letter height is never enlarged by a max box")
	small_root.queue_free()

	# Default behavior without a box is unchanged.
	var plain_root := _make(holder, "Frosty Lantern", 0.5)
	await _wait_frames()
	var plain_label := _label_of(plain_root)
	_check(plain_label != null and plain_label.text == "FROSTY LANTERN", "default make_text still uppercases text")
	_check(plain_label != null and plain_label.font_size == EnvSign.FONT_SIZE and is_equal_approx(plain_label.pixel_size, EnvSign.pixel_size_for(0.5)), "default make_text keeps FONT_SIZE and pixel_size unchanged")
	_check(plain_root != null and plain_root.get_node_or_null("SignGlow") == null, "default make_text without light adds no SignGlow")
	_check(plain_label != null and plain_label.billboard == BaseMaterial3D.BILLBOARD_DISABLED and plain_label.alpha_cut == Label3D.ALPHA_CUT_DISCARD and plain_label.outline_size == EnvSign.OUTLINE_SIZE, "default make_text keeps flat text styling and outline")
	plain_root.queue_free()

	var lit_root := _make(holder, "SWEET TREATS", 0.4, 5.0, 0.6, true)
	await _wait_frames()
	var lit_label := _label_of(lit_root)
	_check(lit_root != null and lit_root.get_node_or_null("SignGlow") is OmniLight3D, "fitted sign with light keeps its SignGlow")
	_check(lit_label != null and lit_label.get_aabb().size.x <= 5.0, "fitted lit sign still fits the box")
	if lit_label != null:
		var lit_full_h := EnvSign.text_height_px(lit_label.font_size, lit_label.outline_size) * lit_label.pixel_size
		_check(lit_full_h <= 0.6 + 0.001, "fitted lit sign outlined height %.3f fits 0.6 m" % lit_full_h)
	lit_root.queue_free()
	await _wait_frames()
	holder.queue_free()
	await _wait_frames()


func _run_estimate() -> void:
	var measured := EnvSign.measure_text("MERRY MARKET", 0.5)
	var estimate := EnvSign.estimate_width("MERRY MARKET", 0.5)
	_check(measured.x > 4.0 and absf(estimate - measured.x) < 0.001, "estimate_width uses the measured font width (%.3f m)" % estimate)
	_check(measured.y > 0.49 and measured.y < 0.51, "measure_text reports the 0.5 m cap height (%.3f)" % measured.y)
	var tiny := EnvSign.measure_text("A", 0.1)
	_check(tiny.x > 0.0 and tiny.y < 0.11, "measure_text scales with letter height")
	_check(EnvSign.fitted_outline_size(EnvSign.FONT_SIZE) == EnvSign.OUTLINE_SIZE and EnvSign.fitted_outline_size(48) < EnvSign.OUTLINE_SIZE, "fitted outline shrinks proportionally with the font size")


func _run_cell_sign() -> void:
	var packed := load("res://scenes/dungeon_rooms/mall_shop_cell.tscn") as PackedScene
	_check(packed != null, "mall shop cell scene loads")
	if packed == null:
		return
	var holder := Node3D.new()
	add_child(holder)
	var room := packed.instantiate() as Node3D
	holder.add_child(room)
	await _wait_frames(2)
	var max_w: float = float(room.call("_cell_sign_max_width"))
	room.call("set_cell_sign", "CHRISTMAS CANDLE EMPORIUM", 1, {"trim": Color("ffd166")})
	await _wait_frames(2)
	var sign_root := room.get_node_or_null("CellSign") as Node3D
	var label := _label_of(sign_root) if sign_root != null else null
	_check(label != null, "mall shop cell cell sign builds for a long rolled name")
	if label != null:
		var sv: Vector3i = room.get("size_in_voxels") as Vector3i
		var room_width := float(sv.x) * 12.0
		_check(max_w >= 2.4 and max_w < room_width, "cell sign max width follows the room width (%.2f of %.2f m)" % [max_w, room_width])
		_check(label.get_aabb().size.x <= max_w + 0.001, "cell sign text width %.3f fits its %.2f m wall box" % [label.get_aabb().size.x, max_w])
		var cap := float(label.font_size) * EnvSign.CAP_RATIO * label.pixel_size
		_check(cap <= 0.62 + 0.001, "cell sign cap height %.3f fits the sign box height" % cap)
		var full_h := EnvSign.text_height_px(label.font_size, label.outline_size) * label.pixel_size
		_check(full_h <= 0.62 + 0.001, "cell sign outlined height %.3f fits the sign box height" % full_h)
		_check(label.text == "CHRISTMAS CANDLE EMPORIUM", "cell sign keeps the uppercase rolled shop name")
	holder.queue_free()
	await _wait_frames()


func _ready() -> void:
	await _wait_frames()
	await _run_boxes()
	await _run_short_and_default()
	_run_estimate()
	await _run_cell_sign()
	print("SIGN_FIT checks=%d fails=%d" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)
