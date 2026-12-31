class_name Minimap
extends Control
## HUD mini-map for the 13 x 13 procedural neighborhood grid (16 m cells).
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

const GRID_SIZE := 13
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
	var next_revealed := _keys_of(revealed)
	var next_completed := _keys_of(completed)
	var next_danger := _keys_of(danger)
	var next_labels := labels.duplicate()
	var changed := not _same_keys(_revealed, next_revealed) \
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
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_SIZE or cell.y >= GRID_SIZE:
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
	_has_player = cell.x >= 0 and cell.y >= 0 and cell.x < GRID_SIZE and cell.y < GRID_SIZE
	queue_redraw()


## Remove every mark (new run / hidden map).
func clear() -> void:
	if _revealed.is_empty() and _completed.is_empty() and _danger.is_empty() and _labels.is_empty() and not _has_player and _reveal_anim.is_empty():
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
			if cell.x >= 0 and cell.y >= 0 and cell.x < GRID_SIZE and cell.y < GRID_SIZE:
				# Keep only truthy marks: a false entry removes the mark.
				var value: Variant = source[key_variant]
				if value is bool and not bool(value):
					continue
				out[cell] = true
		elif key_variant is Vector2:
			var v := key_variant as Vector2
			var cell2 := Vector2i(int(v.x), int(v.y))
			if cell2.x >= 0 and cell2.y >= 0 and cell2.x < GRID_SIZE and cell2.y < GRID_SIZE:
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
	var pitch := area.size.x / float(GRID_SIZE)
	var gap := maxf(0.8, pitch * 0.09)
	var cell_size := pitch - gap
	# Reveal animation progress (ease-out) for cells still animating.
	var anim_k: Dictionary = {}
	for cell: Vector2i in _reveal_anim.keys():
		var t := clampf(float(_reveal_anim[cell]), 0.0, 1.0)
		anim_k[cell] = 1.0 - pow(1.0 - t, 3.0)

	for gz in GRID_SIZE:
		for gx in GRID_SIZE:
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
	if _has_player and _player_cell.x >= 0 and _player_cell.y >= 0 and _player_cell.x < GRID_SIZE and _player_cell.y < GRID_SIZE:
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
