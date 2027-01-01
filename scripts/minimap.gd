class_name Minimap
extends Control
## HUD mini-map for the procedural neighborhood grid (29 x 29 cells of 16 m).
##
## Everything is drawn with CanvasItem primitives, so the widget needs no
## textures and works headless. Cell states (keys are Vector2i grid cells,
## north = -Z = top row):
##   - undiscovered: grey
##   - revealed / visited: light blue-grey
##   - completed: green
##   - danger: red (an incomplete cell where the player died and enemies
##     still remain); completed wins over danger, danger wins over revealed.
## Newly revealed cells fade and scale in over REVEAL_TIME (ease-out). The
## widget only redraws when the state or the player marker changes and only
## runs `_process` while a reveal animation is active.

## Side length of the drawn neighborhood grid (cells). Main's neighborhood is
## 29 x 29 cells; tests may use smaller layouts with the same widget.
var grid_size := 29
const REVEAL_TIME := 0.25
const PAD := 8.0
const TITLE_H := 20.0
const MIN_SIDE := 32.0

const COLOR_UNDISCOVERED := Color(0.28, 0.32, 0.40, 0.85)
const COLOR_VISITED := Color(0.58, 0.68, 0.80)
const COLOR_COMPLETED := Color(0.22, 0.80, 0.42)
const COLOR_DANGER := Color(0.92, 0.28, 0.30)
const COLOR_PLAYER := Color(1.0, 0.82, 0.40)
const COLOR_PANEL := Color(0.05, 0.10, 0.22, 0.88)
const COLOR_BORDER := Color(0.65, 0.82, 1.0, 0.55)
const COLOR_TITLE := Color(0.93, 0.96, 1.0)
const COLOR_GRID_BG := Color(0.04, 0.08, 0.17, 0.85)
## Mall floor-plan colours (mall mode). Cleared combat stores turn green like
## cleared neighborhood cells; boss rooms use a light label for contrast.
const COLOR_MALL_COMBAT := Color(0.95, 0.72, 0.32)
const COLOR_MALL_COMBAT_CLEARED := Color(0.22, 0.80, 0.42)
const COLOR_MALL_LABEL_DARK := Color(0.03, 0.07, 0.16, 0.92)
const COLOR_MALL_LABEL_LIGHT := Color(0.96, 0.98, 1.0, 0.96)
## Building entrance arrows on the mall floor plan: bright ice cyan with a
## dark outline so they read on every floor colour (stores, rooms, walkway).
const COLOR_MALL_ENTRANCE := Color(0.62, 0.95, 1.0)
const MALL_KIND_COLORS := {
	"walk": Color(0.58, 0.68, 0.80),
	"lobby": Color(0.93, 0.86, 0.74),
	"shop": Color(0.66, 0.80, 0.92),
	"store": Color(0.46, 0.56, 0.70),
	"combat": Color(0.95, 0.72, 0.32),
	"upgrade": Color(1.0, 0.84, 0.42),
	"boss": Color(0.92, 0.28, 0.30),
	"stair": Color(0.30, 0.80, 0.92),
	"escalator": Color(0.30, 0.80, 0.92),
	"elevator": Color(0.66, 0.74, 0.84),
	"hole": Color(0.10, 0.14, 0.24),
}
## Paint order so walkways sit under stores and stores under rooms.
const MALL_DRAW_ORDER: Array[String] = [
	"hole", "walk", "lobby", "shop", "store", "elevator", "stair", "escalator", "upgrade", "combat", "boss",
]
const DEFAULT_MALL_BOUNDS := Rect2(-48.0, -60.0, 96.0, 120.0)

var _revealed: Dictionary = {}
var _completed: Dictionary = {}
var _danger: Dictionary = {}
var _labels: Dictionary = {}
var _player_cell := Vector2i(-1, -1)
var _player_yaw := 0.0
var _has_player := false
## Vector2i -> progress 0..1 for cells that just became visible.
var _reveal_anim: Dictionary = {}
var _panel_style: StyleBoxFlat = null
## Mall floor mode: while active the widget draws the mall floor plan fed by
## set_mall_state() instead of the neighborhood grid.
var _mall_mode := false
var _mall_layout: Dictionary = {}
var _mall_player_local := Vector2.ZERO
var _mall_player_yaw := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(176.0, 176.0)
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(not _reveal_anim.is_empty())


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# -- Public API ---------------------------------------------------------------

## Update the whole map state. Cheap to call every frame: it normalizes the
## sets, only queues a redraw when something changed, and starts a reveal
## animation for cells that were not visible before.
## `player_yaw` is the kid's facing angle around +Y (Godot rotation.y).
## `labels` maps grid cells to tiny district labels drawn once revealed.
func set_state(revealed: Dictionary, completed: Dictionary, danger: Dictionary, player_cell: Vector2i, player_yaw: float = 0.0, labels: Dictionary = {}) -> void:
	# Neighborhood state always leaves mall mode, even when the grid state is
	# unchanged from the last neighborhood update.
	var was_mall := _mall_mode
	if was_mall:
		_mall_mode = false
		_mall_layout = {}
		_mall_player_local = Vector2.ZERO
		_mall_player_yaw = 0.0
	var next_revealed := _keys_of(revealed)
	var next_completed := _keys_of(completed)
	var next_danger := _keys_of(danger)
	var next_labels := labels.duplicate()
	var changed := was_mall or not _same_keys(_revealed, next_revealed) \
		or not _same_keys(_completed, next_completed) \
		or not _same_keys(_danger, next_danger) \
		or _player_cell != player_cell \
		or not is_equal_approx(_player_yaw, player_yaw) \
		or not _same_labels(_labels, next_labels)
	if not changed:
		return
	# Cells that were hidden before and are visible now get a reveal animation.
	var visible_now := _visible_union(next_revealed, next_completed, next_danger)
	for cell: Vector2i in visible_now:
		if not _is_visible(_revealed, _completed, _danger, cell) and not _reveal_anim.has(cell):
			_reveal_anim[cell] = 0.0
	_revealed = next_revealed
	_completed = next_completed
	_danger = next_danger
	_labels = next_labels
	_player_cell = player_cell
	_player_yaw = player_yaw
	_has_player = player_cell.x >= 0 and player_cell.y >= 0
	if not _reveal_anim.is_empty():
		set_process(true)
	queue_redraw()


## Reveal one cell immediately (with the reveal animation).
func reveal_cell(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_size or cell.y >= grid_size:
		return
	if _revealed.has(cell):
		return
	_revealed[cell] = true
	if not _completed.has(cell) and not _danger.has(cell):
		_reveal_anim[cell] = 0.0
		set_process(true)
	queue_redraw()


## Move the player marker. `yaw` is the kid's facing angle around +Y.
func set_player(cell: Vector2i, yaw: float = 0.0) -> void:
	if _has_player and _player_cell == cell and is_equal_approx(_player_yaw, yaw):
		return
	_player_cell = cell
	_player_yaw = yaw
	_has_player = cell.x >= 0 and cell.y >= 0 and cell.x < grid_size and cell.y < grid_size
	queue_redraw()


## Remove every mark (new run / hidden map). Clears both the neighborhood
## grid state and the mall floor plan.
func clear() -> void:
	var had_mall := _mall_mode or not _mall_layout.is_empty()
	_mall_mode = false
	_mall_layout = {}
	_mall_player_local = Vector2.ZERO
	_mall_player_yaw = 0.0
	if _revealed.is_empty() and _completed.is_empty() and _danger.is_empty() and _labels.is_empty() and not _has_player and _reveal_anim.is_empty() and not had_mall:
		return
	_revealed.clear()
	_completed.clear()
	_danger.clear()
	_labels.clear()
	_reveal_anim.clear()
	_player_cell = Vector2i(-1, -1)
	_player_yaw = 0.0
	_has_player = false
	set_process(false)
	queue_redraw()


# -- Mall floor mode ----------------------------------------------------------

## Show the mall floor plan for one floor. `layout` holds: floor (0-based),
## floor_count, bounds (Rect2 in mall-local XZ metres), rects (Array of
## {kind, x0, z0, x1, z1, label, cleared}) and entrances (Array of
## {x, z, dx, dz, kind, label}: doorway centre in mall-local metres plus the
## unit direction pointing into the building, drawn as an arrow).
## `player_local` is the player position in the same mall-local XZ metres;
## `player_yaw_local` is the kid's rotation.y relative to the mall yaw
## (0 faces -Z = up on the map).
func set_mall_state(layout: Dictionary, player_local: Vector2, player_yaw_local: float = 0.0) -> void:
	var next := _normalize_mall_layout(layout)
	var changed := not _mall_mode \
		or not _same_mall_layout(_mall_layout, next) \
		or not _mall_player_local.is_equal_approx(player_local) \
		or not is_equal_approx(_mall_player_yaw, player_yaw_local)
	if not changed:
		return
	_mall_mode = true
	_mall_layout = next
	_mall_player_local = player_local
	_mall_player_yaw = player_yaw_local
	# The grid reveal animation is paused while the mall floor is shown.
	if not _reveal_anim.is_empty():
		_reveal_anim.clear()
	set_process(false)
	queue_redraw()


## Leave mall mode. The neighborhood grid state is kept so the next
## set_state() (or the last one) draws normally again.
func clear_mall_state() -> void:
	if not _mall_mode and _mall_layout.is_empty():
		return
	_mall_mode = false
	_mall_layout = {}
	_mall_player_local = Vector2.ZERO
	_mall_player_yaw = 0.0
	queue_redraw()


func is_mall_mode() -> bool:
	return _mall_mode


func mall_layout() -> Dictionary:
	return _mall_layout.duplicate(true)


func mall_player_local() -> Vector2:
	return _mall_player_local


func mall_player_yaw_local() -> float:
	return _mall_player_yaw


func mall_floor() -> int:
	return int(_mall_layout.get("floor", 0))


## Entrance arrows of the active mall floor ({x, z, dx, dz, kind, label}).
func mall_entrances() -> Array:
	var entries: Variant = _mall_layout.get("entrances", [])
	if entries is Array:
		return (entries as Array).duplicate(true)
	return []


## Arrow polygon (map pixels) for a mall entrance marker: a swallow-tail
## arrow around `center` pointing along `dir` (mall-local XZ maps 1:1 to map
## pixels: +x right, +z down). Zero directions default to up (-Z).
static func mall_arrow_points(center: Vector2, dir: Vector2, length: float) -> PackedVector2Array:
	var d := dir
	if d.length() < 0.0001:
		d = Vector2(0.0, -1.0)
	d = d.normalized()
	var side := Vector2(-d.y, d.x)
	var tip := center + d * (length * 1.20)
	var tail := center - d * (length * 0.80)
	var half := length * 0.72
	var notch := tail + d * (length * 0.42)
	return PackedVector2Array([tip, tail + side * half, notch, tail - side * half])


## Fill colour for one mall rect kind; a cleared combat store turns green.
static func mall_kind_color(kind: String, cleared: bool = false) -> Color:
	if kind == "combat" and cleared:
		return COLOR_MALL_COMBAT_CLEARED
	if MALL_KIND_COLORS.has(kind):
		return MALL_KIND_COLORS[kind] as Color
	return MALL_KIND_COLORS["walk"] as Color


## True while any newly revealed cell is still fading in.
func is_animating() -> bool:
	return not _reveal_anim.is_empty()


## State of one cell: "undiscovered", "revealed", "completed" or "danger".
func cell_state(cell: Vector2i) -> String:
	if _completed.has(cell):
		return "completed"
	if _danger.has(cell):
		return "danger"
	if _revealed.has(cell):
		return "revealed"
	return "undiscovered"


## State of one cell using the same precedence as the drawing code.
func state_at(cell: Vector2i) -> String:
	return cell_state(cell)


static func cell_color(state: String) -> Color:
	match state:
		"completed", "green":
			return COLOR_COMPLETED
		"danger", "red":
			return COLOR_DANGER
		"visited", "revealed", "explored":
			return COLOR_VISITED
		"undiscovered", "grey", "gray":
			return COLOR_UNDISCOVERED
	return COLOR_UNDISCOVERED


## Legend colours for the HUD: undiscovered, visited, completed, danger, player.
static func legend_color(kind: String) -> Color:
	match kind:
		"undiscovered", "grey", "gray":
			return COLOR_UNDISCOVERED
		"visited", "revealed", "explored":
			return COLOR_VISITED
		"completed", "green":
			return COLOR_COMPLETED
		"danger", "red":
			return COLOR_DANGER
		"player", "you":
			return COLOR_PLAYER
	return COLOR_UNDISCOVERED


# -- Internals ----------------------------------------------------------------

func _keys_of(source: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key_variant: Variant in source.keys():
		if key_variant is Vector2i:
			var cell := key_variant as Vector2i
			if cell.x >= 0 and cell.y >= 0 and cell.x < grid_size and cell.y < grid_size:
				# Keep only truthy marks: a false entry removes the mark.
				var value: Variant = source[key_variant]
				if value is bool and not bool(value):
					continue
				out[cell] = true
		elif key_variant is Vector2:
			var v := key_variant as Vector2
			var cell2 := Vector2i(int(v.x), int(v.y))
			if cell2.x >= 0 and cell2.y >= 0 and cell2.x < grid_size and cell2.y < grid_size:
				out[cell2] = true
	return out


func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for cell: Vector2i in a.keys():
		if not b.has(cell):
			return false
	return true


func _same_labels(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for cell: Vector2i in a.keys():
		if str(a[cell]) != str(b.get(cell, "")):
			return false
	return true


func _bounds_of(layout: Dictionary) -> Rect2:
	var bv: Variant = layout.get("bounds", null)
	if bv is Rect2:
		var r: Rect2 = bv
		return r
	return DEFAULT_MALL_BOUNDS


func _normalize_mall_layout(layout: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"floor": int(layout.get("floor", 0)),
		"floor_count": int(layout.get("floor_count", 3)),
		"bounds": _bounds_of(layout),
		"rects": [],
		"entrances": [],
	}
	var out_rects: Array = out["rects"] as Array
	var rects_v: Variant = layout.get("rects", [])
	if rects_v is Array:
		for rv: Variant in rects_v as Array:
			if not (rv is Dictionary):
				continue
			var r := rv as Dictionary
			out_rects.append({
				"kind": str(r.get("kind", "walk")),
				"x0": float(r.get("x0", 0.0)),
				"z0": float(r.get("z0", 0.0)),
				"x1": float(r.get("x1", 0.0)),
				"z1": float(r.get("z1", 0.0)),
				"label": str(r.get("label", "")),
				"cleared": bool(r.get("cleared", false)),
			})
	var out_entrances: Array = out["entrances"] as Array
	var entrances_v: Variant = layout.get("entrances", [])
	if entrances_v is Array:
		for ev: Variant in entrances_v as Array:
			var entry := _normalize_entrance(ev)
			if not entry.is_empty():
				out_entrances.append(entry)
	return out


## Keep one entrance entry ({x, z, dx, dz, kind, label}) with a unit arrow
## direction; a zero direction points up (-Z) and malformed entries are dropped.
static func _normalize_entrance(entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		return {}
	var e := entry as Dictionary
	var x := float(e.get("x", 0.0))
	var z := float(e.get("z", 0.0))
	var dx := float(e.get("dx", 0.0))
	var dz := float(e.get("dz", -1.0))
	if not (is_finite(x) and is_finite(z) and is_finite(dx) and is_finite(dz)):
		return {}
	var dir_len := sqrt(dx * dx + dz * dz)
	if dir_len > 0.0001:
		dx /= dir_len
		dz /= dir_len
	else:
		dx = 0.0
		dz = -1.0
	return {
		"x": x, "z": z, "dx": dx, "dz": dz,
		"kind": str(e.get("kind", "store")),
		"label": str(e.get("label", "")),
	}


func _same_rect(a: Rect2, b: Rect2) -> bool:
	return is_equal_approx(a.position.x, b.position.x) and is_equal_approx(a.position.y, b.position.y) and is_equal_approx(a.size.x, b.size.x) and is_equal_approx(a.size.y, b.size.y)


func _same_mall_layout(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	if int(a.get("floor", 0)) != int(b.get("floor", 0)) or int(a.get("floor_count", 0)) != int(b.get("floor_count", 0)):
		return false
	if not _same_rect(_bounds_of(a), _bounds_of(b)):
		return false
	var ra: Array = a.get("rects", []) as Array
	var rb: Array = b.get("rects", []) as Array
	if ra.size() != rb.size():
		return false
	for i in ra.size():
		var x := ra[i] as Dictionary
		var y := rb[i] as Dictionary
		if str(x.get("kind", "")) != str(y.get("kind", "")) or str(x.get("label", "")) != str(y.get("label", "")) or bool(x.get("cleared", false)) != bool(y.get("cleared", false)):
			return false
		if not is_equal_approx(float(x.get("x0", 0.0)), float(y.get("x0", 0.0))) \
				or not is_equal_approx(float(x.get("z0", 0.0)), float(y.get("z0", 0.0))) \
				or not is_equal_approx(float(x.get("x1", 0.0)), float(y.get("x1", 0.0))) \
				or not is_equal_approx(float(x.get("z1", 0.0)), float(y.get("z1", 0.0))):
			return false
	var ea_v: Variant = a.get("entrances", [])
	var eb_v: Variant = b.get("entrances", [])
	var ea: Array = ea_v as Array if ea_v is Array else []
	var eb: Array = eb_v as Array if eb_v is Array else []
	if ea.size() != eb.size():
		return false
	for i in ea.size():
		if not (ea[i] is Dictionary) or not (eb[i] is Dictionary):
			return false
		var p := ea[i] as Dictionary
		var q := eb[i] as Dictionary
		if str(p.get("kind", "")) != str(q.get("kind", "")) or str(p.get("label", "")) != str(q.get("label", "")):
			return false
		if not is_equal_approx(float(p.get("x", 0.0)), float(q.get("x", 0.0))) \
				or not is_equal_approx(float(p.get("z", 0.0)), float(q.get("z", 0.0))) \
				or not is_equal_approx(float(p.get("dx", 0.0)), float(q.get("dx", 0.0))) \
				or not is_equal_approx(float(p.get("dz", 0.0)), float(q.get("dz", 0.0))):
			return false
	return true


func _visible_union(revealed: Dictionary, completed: Dictionary, danger: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for cell: Vector2i in revealed.keys():
		out[cell] = true
	for cell2: Vector2i in completed.keys():
		out[cell2] = true
	for cell3: Vector2i in danger.keys():
		out[cell3] = true
	return out


func _is_visible(revealed: Dictionary, completed: Dictionary, danger: Dictionary, cell: Vector2i) -> bool:
	return revealed.has(cell) or completed.has(cell) or danger.has(cell)


func _process(delta: float) -> void:
	if _reveal_anim.is_empty():
		set_process(false)
		return
	var step := delta / REVEAL_TIME
	var finished: Array[Vector2i] = []
	for cell: Vector2i in _reveal_anim.keys():
		var t := minf(1.0, float(_reveal_anim[cell]) + step)
		_reveal_anim[cell] = t
		if t >= 1.0:
			finished.append(cell)
	for cell: Vector2i in finished:
		_reveal_anim.erase(cell)
	queue_redraw()
	if _reveal_anim.is_empty():
		set_process(false)


func _grid_rect() -> Rect2:
	var side := minf(size.x - PAD * 2.0, size.y - TITLE_H - PAD * 2.0)
	if side < MIN_SIDE:
		return Rect2()
	var x0 := (size.x - side) * 0.5
	return Rect2(x0, TITLE_H + PAD, side, side)


func _draw() -> void:
	if size.x < MIN_SIDE or size.y < MIN_SIDE:
		return
	if _panel_style == null:
		_panel_style = StyleBoxFlat.new()
		_panel_style.bg_color = COLOR_PANEL
		_panel_style.border_color = COLOR_BORDER
		_panel_style.set_border_width_all(2)
		_panel_style.set_corner_radius_all(12)
		_panel_style.shadow_color = Color(0.0, 0.03, 0.1, 0.38)
		_panel_style.shadow_size = 8
		_panel_style.shadow_offset = Vector2(0.0, 4.0)
	draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))

	var font := ThemeDB.fallback_font
	if _mall_mode:
		_draw_mall(font)
		return
	# Title row: "MAP", three legend dots, compass "N" with an up arrow.
	draw_string(font, Vector2(PAD + 2.0, 15.0), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_TITLE)
	var dot_y := 11.0
	var dot_x := PAD + 42.0
	for kind: String in ["completed", "undiscovered", "danger"]:
		draw_circle(Vector2(dot_x, dot_y), 3.0, legend_color(kind))
		dot_x += 9.0
	var north_x := size.x - PAD - 9.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(north_x, 3.0), Vector2(north_x - 3.5, 8.0), Vector2(north_x + 3.5, 8.0),
	]), COLOR_TITLE)
	draw_string(font, Vector2(north_x - 12.0, 17.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 24.0, 9, COLOR_BORDER)

	var area := _grid_rect()
	if area.size.x < MIN_SIDE:
		return
	# Dark well behind the cells so gaps read as streets.
	draw_rect(area.grow(2.0), COLOR_GRID_BG, true)
	var pitch := area.size.x / float(grid_size)
	var gap := maxf(0.8, pitch * 0.09)
	var cell_size := pitch - gap
	# Reveal animation progress (ease-out) for cells still animating.
	var anim_k: Dictionary = {}
	for cell: Vector2i in _reveal_anim.keys():
		var t := clampf(float(_reveal_anim[cell]), 0.0, 1.0)
		anim_k[cell] = 1.0 - pow(1.0 - t, 3.0)

	for gz in grid_size:
		for gx in grid_size:
			var cell := Vector2i(gx, gz)
			var state := cell_state(cell)
			var color := cell_color(state)
			var inset := gap * 0.5
			var k := 1.0
			if anim_k.has(cell):
				# Invisible until the animation finishes for completed/danger
				# cells; revealed cells fade and pop in from the cell centre.
				k = float(anim_k[cell])
				color.a *= k
				inset += cell_size * 0.5 * (1.0 - lerpf(0.55, 1.0, k))
			var x := area.position.x + float(gx) * pitch + inset
			var y := area.position.y + float(gz) * pitch + inset
			var s := maxf(0.5, cell_size - inset * 2.0)
			draw_rect(Rect2(x, y, s, s), color, true)
			if state == "completed" or state == "danger":
				# Bright inner highlight so complete and danger cells pop.
				var hl := Color(1.0, 1.0, 1.0, 0.22 * color.a)
				draw_rect(Rect2(x, y, s, maxf(1.0, s * 0.16)), hl, true)
			if anim_k.has(cell) and k < 1.0:
				continue
			if _labels.has(cell) and state != "undiscovered":
				var text := str(_labels[cell])
				if text != "":
					var fs := clampi(int(pitch * 0.62), 6, 10)
					var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					var tx := area.position.x + float(gx) * pitch + (pitch - tw) * 0.5
					var ty := area.position.y + float(gz) * pitch + pitch * 0.5 + float(fs) * 0.36
					draw_string(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.03, 0.07, 0.16, 0.92))

	# Player marker: gold disc with a facing arrow (yaw 0 faces -Z = up).
	if _has_player and _player_cell.x >= 0 and _player_cell.y >= 0 and _player_cell.x < grid_size and _player_cell.y < grid_size:
		var center := Vector2(
			area.position.x + (float(_player_cell.x) + 0.5) * pitch,
			area.position.y + (float(_player_cell.y) + 0.5) * pitch
		)
		var dir := Vector2(-sin(_player_yaw), -cos(_player_yaw))
		if dir.length() < 0.01:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		var side := Vector2(-dir.y, dir.x)
		var tip := center + dir * pitch * 0.72
		var base_l := center + side * pitch * 0.24 - dir * pitch * 0.18
		var base_r := center - side * pitch * 0.24 - dir * pitch * 0.18
		draw_colored_polygon(PackedVector2Array([tip, base_l, base_r]), Color(0.04, 0.08, 0.17, 0.95))
		draw_circle(center, maxf(2.0, pitch * 0.24), COLOR_PLAYER)
		draw_arc(center, maxf(2.0, pitch * 0.24), 0.0, TAU, 16, Color(0.04, 0.08, 0.17, 0.85), 1.0, true)


# -- Mall floor drawing -------------------------------------------------------

## Fitted rectangle (widget pixels) for the mall's local XZ bounds inside the
## square map well, centred and aspect-preserving (96 x 120 m is taller).
func _mall_map_rect() -> Rect2:
	var area := _grid_rect()
	if area.size.x < MIN_SIDE:
		return Rect2()
	var bounds := _bounds_of(_mall_layout)
	var bw := maxf(bounds.size.x, 0.01)
	var bh := maxf(bounds.size.y, 0.01)
	var pad := 2.0
	var scale := minf((area.size.x - pad * 2.0) / bw, (area.size.y - pad * 2.0) / bh)
	var draw_size := Vector2(bw, bh) * scale
	var origin := area.position + (area.size - draw_size) * 0.5
	return Rect2(origin, draw_size)


func _mall_point(local_xz: Vector2, bounds: Rect2, map_rect: Rect2, scale: float) -> Vector2:
	return Vector2(
		map_rect.position.x + (local_xz.x - bounds.position.x) * scale,
		map_rect.position.y + (local_xz.y - bounds.position.y) * scale
	)


func _draw_mall(font: Font) -> void:
	# Title row: "MALL FLOOR n", combat/cleared legend dots, compass "N".
	var floor_n := int(_mall_layout.get("floor", 0)) + 1
	draw_string(font, Vector2(PAD + 2.0, 15.0), "MALL FLOOR %d" % floor_n, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_TITLE)
	draw_circle(Vector2(PAD + 86.0, 11.0), 3.0, COLOR_MALL_COMBAT_CLEARED)
	draw_circle(Vector2(PAD + 95.0, 11.0), 3.0, COLOR_MALL_COMBAT)
	# Tiny entrance-arrow legend next to the dots.
	if size.x > PAD + 136.0:
		draw_colored_polygon(mall_arrow_points(Vector2(PAD + 108.0, 11.4), Vector2(0.6, -0.8), 3.6), COLOR_MALL_LABEL_DARK)
		draw_colored_polygon(mall_arrow_points(Vector2(PAD + 108.0, 11.4), Vector2(0.6, -0.8), 2.8), COLOR_MALL_ENTRANCE)
	var north_x := size.x - PAD - 9.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(north_x, 3.0), Vector2(north_x - 3.5, 8.0), Vector2(north_x + 3.5, 8.0),
	]), COLOR_TITLE)
	draw_string(font, Vector2(north_x - 12.0, 17.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 24.0, 9, COLOR_BORDER)

	var map_rect := _mall_map_rect()
	if map_rect.size.x < MIN_SIDE:
		return
	var bounds := _bounds_of(_mall_layout)
	var scale := map_rect.size.x / maxf(bounds.size.x, 0.01)
	draw_rect(map_rect.grow(2.0), COLOR_GRID_BG, true)
	draw_rect(map_rect.grow(2.0), COLOR_BORDER, false, 1.0)

	var rects_v: Variant = _mall_layout.get("rects", [])
	var rects: Array = rects_v as Array if rects_v is Array else []
	# Bucket rects by kind so walkways sit under stores, and stores under rooms.
	var buckets: Dictionary = {}
	for rv: Variant in rects:
		if not (rv is Dictionary):
			continue
		var r := rv as Dictionary
		var kind := str(r.get("kind", "walk"))
		if not buckets.has(kind):
			buckets[kind] = []
		(buckets[kind] as Array).append(r)
	var order: Array[String] = []
	for k: String in MALL_DRAW_ORDER:
		order.append(k)
	for k2_v: Variant in buckets.keys():
		var k2 := str(k2_v)
		if not order.has(k2):
			order.append(k2)
	for kind2: String in order:
		if not buckets.has(kind2):
			continue
		for rv2: Variant in buckets[kind2] as Array:
			var r2 := rv2 as Dictionary
			var x0 := float(r2.get("x0", 0.0))
			var z0 := float(r2.get("z0", 0.0))
			var x1 := float(r2.get("x1", 0.0))
			var z1 := float(r2.get("z1", 0.0))
			if x1 <= x0 or z1 <= z0:
				continue
			var a := _mall_point(Vector2(x0, z0), bounds, map_rect, scale)
			var b := _mall_point(Vector2(x1, z1), bounds, map_rect, scale)
			var rr := Rect2(a, b - a)
			var col := mall_kind_color(kind2, bool(r2.get("cleared", false)))
			draw_rect(rr, col, true)
			if kind2 != "hole":
				draw_rect(rr, COLOR_MALL_LABEL_DARK, false, 0.8)
			if kind2 == "combat" and bool(r2.get("cleared", false)):
				# Bright top strip so cleared big stores pop like green cells.
				draw_rect(Rect2(rr.position, Vector2(rr.size.x, maxf(1.0, rr.size.y * 0.18))), Color(1.0, 1.0, 1.0, 0.24), true)

	# Labels last so no later rect paints over them.
	var label_kinds: Array[String] = ["lobby", "elevator", "stair", "escalator", "upgrade", "boss", "combat"]
	for kind3: String in label_kinds:
		if not buckets.has(kind3):
			continue
		for rv3: Variant in buckets[kind3] as Array:
			var r3 := rv3 as Dictionary
			var text := str(r3.get("label", "")).strip_edges()
			if text == "":
				continue
			var a2 := _mall_point(Vector2(float(r3.get("x0", 0.0)), float(r3.get("z0", 0.0))), bounds, map_rect, scale)
			var b2 := _mall_point(Vector2(float(r3.get("x1", 0.0)), float(r3.get("z1", 0.0))), bounds, map_rect, scale)
			if b2.x - a2.x < 18.0 or b2.y - a2.y < 7.0:
				continue
			var fs := clampi(int((b2.y - a2.y) * 0.34), 6, 8)
			var draw_text := text
			var tw := font.get_string_size(draw_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			while draw_text.length() > 2 and tw > (b2.x - a2.x) - 4.0:
				draw_text = draw_text.substr(0, draw_text.length() - 1)
				tw = font.get_string_size(draw_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if tw > (b2.x - a2.x) - 2.0:
				continue
			var tx := (a2.x + b2.x - tw) * 0.5
			var ty := (a2.y + b2.y) * 0.5 + float(fs) * 0.36
			draw_string(font, Vector2(tx, ty), draw_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COLOR_MALL_LABEL_LIGHT if kind3 == "boss" else COLOR_MALL_LABEL_DARK)

	# Building entrance arrows (stores, lobby, upgrade shop, boss room, stairs
	# and escalator doors), drawn on top of the floor plan: a dark door tick
	# across the threshold plus a bright arrow pointing into the building.
	var entrances_v: Variant = _mall_layout.get("entrances", [])
	if entrances_v is Array:
		var arrow_len := clampf(map_rect.size.x * 0.05, 3.5, 6.5)
		for ev: Variant in entrances_v as Array:
			if not (ev is Dictionary):
				continue
			var e := ev as Dictionary
			var door_pos := _mall_point(Vector2(float(e.get("x", 0.0)), float(e.get("z", 0.0))), bounds, map_rect, scale)
			if not map_rect.grow(4.0).has_point(door_pos):
				continue
			var edir := Vector2(float(e.get("dx", 0.0)), float(e.get("dz", -1.0)))
			if edir.length() < 0.01:
				edir = Vector2(0.0, -1.0)
			edir = edir.normalized()
			var eside := Vector2(-edir.y, edir.x)
			var tick_c := door_pos - edir * arrow_len * 0.12
			draw_line(tick_c - eside * arrow_len * 0.80, tick_c + eside * arrow_len * 0.80, COLOR_MALL_LABEL_DARK, maxf(1.2, arrow_len * 0.30))
			draw_colored_polygon(mall_arrow_points(door_pos, edir, arrow_len * 1.32), COLOR_MALL_LABEL_DARK)
			draw_colored_polygon(mall_arrow_points(door_pos, edir, arrow_len), COLOR_MALL_ENTRANCE)

	# Player marker in mall-local metres: local +x right, +z down, yaw 0 faces
	# -Z (up) relative to the mall yaw.
	var ppos := _mall_point(_mall_player_local, bounds, map_rect, scale)
	ppos.x = clampf(ppos.x, map_rect.position.x + 2.0, map_rect.end.x - 2.0)
	ppos.y = clampf(ppos.y, map_rect.position.y + 2.0, map_rect.end.y - 2.0)
	var dir := Vector2(-sin(_mall_player_yaw), -cos(_mall_player_yaw))
	if dir.length() < 0.01:
		dir = Vector2(0.0, -1.0)
	dir = dir.normalized()
	var side := Vector2(-dir.y, dir.x)
	var mark := clampf(map_rect.size.x * 0.055, 4.0, 7.5)
	var tip := ppos + dir * mark * 1.45
	var base_l := ppos + side * mark * 0.66 - dir * mark * 0.36
	var base_r := ppos - side * mark * 0.66 - dir * mark * 0.36
	draw_colored_polygon(PackedVector2Array([tip, base_l, base_r]), Color(0.04, 0.08, 0.17, 0.95))
	draw_circle(ppos, maxf(2.0, mark * 0.6), COLOR_PLAYER)
	draw_arc(ppos, maxf(2.0, mark * 0.6), 0.0, TAU, 16, Color(0.04, 0.08, 0.17, 0.85), 1.0, true)
