class_name MobileControls
extends CanvasLayer
## Touch controls that appear only while playing the game on mobile (Android,
## iOS) or a touchscreen web browser. Follows the device check from F1dg3t's
## GunSword project (UI/mobile_controls.gd):
##   OS.has_feature("mobile") or OS.has_feature("web_ios")
##   or OS.has_feature("web_android")
## (plus a web touchscreen check), and only while the map is live - never in
## menus, while paused, on the result screen or during the Play of the Game.
##
## Built from code with custom drawing:
##   - bottom-left: floating virtual joystick -> dpad_left/right/up/down
##   - bottom-right: B (throw / aim / homing) and A (crouch / jump / run)
##   - top-right: SELECT (help / mute / scoreboard) and START (pause)
## Multitouch is handled per finger index, so the player can move with one
## thumb and throw with the other. A finger that lands on A or B can slide to
## the other one without lifting: B stays held while the finger is on A, so
## one thumb can hold B + A (aim or lob). On release/hide every held action is
## released so the kid never keeps walking.
##
## On the single-player result screen the controls switch to a result mode
## that draws only the START button, so a touch player can always play again.
## The PLAY AGAIN / MAIN MENU buttons on the result panel are normal tap
## targets too (touches that miss START pass through to the HUD controls).

const NAVY := Color(0.06, 0.12, 0.27, 0.55)
const NAVY_PRESSED := Color(0.15, 0.36, 0.74, 0.82)
const OUTLINE := Color(0.65, 0.82, 1.0, 0.65)
const OUTLINE_ACTIVE := Color(1.0, 0.82, 0.4, 0.95)
const WHITE := Color(0.97, 0.985, 1.0, 0.96)

## Tests (and a windowed preview launch with `-- --mobile-ui`) force the UI on.
static var force_for_tests := false

var _active := false
var _canvas: Control
var _joy_radius := 84.0
var _joy_home := Vector2.ZERO
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_touch := -2
var _joy_active := false
var _button_touches: Dictionary = {}
## Finger index -> button currently held by sliding onto it (A <-> B).
var _slide_touches: Dictionary = {}
## Result screen mode: only the START button is drawn and touchable.
var _result_only := false
var _pressed := {"a": false, "b": false, "start": false, "select": false}
var _held_actions: Dictionary = {}
var _centers: Dictionary = {}
var _radii: Dictionary = {}
var _mouse_active := false
var _font: Font


static func is_mobile_device() -> bool:
	if force_for_tests:
		return true
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--mobile-ui":
			return true
	for arg: String in OS.get_cmdline_args():
		if arg == "--mobile-ui":
			return true
	if OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android"):
		return true
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		return true
	return false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = ThemeDB.fallback_font
	_canvas = Control.new()
	_canvas.name = "TouchCanvas"
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	visible = false


func is_active() -> bool:
	return _active


## Main calls this every frame: true while the match is live and unpaused.
## result_only switches to the result-screen mode (only START is usable).
func set_active(active: bool, result_only: bool = false) -> void:
	var want := active and is_mobile_device()
	if want == _active and result_only == _result_only:
		if want and visible != want:
			visible = true
		return
	var mode_changed := want and _active and result_only != _result_only
	_result_only = result_only
	_active = want
	visible = want
	if not want or mode_changed:
		_release_all()
	if _canvas != null:
		_canvas.queue_redraw()


## True while the touch controls are in result-screen mode (only START drawn).
func is_result_mode() -> bool:
	return _result_only and _active


func _process(_delta: float) -> void:
	if _active and _canvas != null:
		_canvas.queue_redraw()


# -- Layout and drawing --------------------------------------------------------

func _layout() -> void:
	var size := _canvas.size if _canvas != null else Vector2(1280.0, 720.0)
	if size.x < 10.0 or size.y < 10.0:
		size = Vector2(1280.0, 720.0)
	_joy_radius = clampf(minf(size.x, size.y) * 0.125, 56.0, 104.0)
	# Lift the resting joystick above the bottom HUD strip (status panel,
	# tutorial panel) so the thumb pad never hides the hearts or score.
	_joy_home = Vector2(_joy_radius + 44.0, size.y - _joy_radius - 140.0)
	# A and B sit above the bottom-right HUD homing gauge so the gauge never
	# covers a touch button.
	_centers = {
		"b": Vector2(size.x - 92.0, size.y - 212.0),
		"a": Vector2(size.x - 196.0, size.y - 256.0),
		"start": Vector2(size.x - 58.0, 118.0),
		"select": Vector2(size.x - 128.0, 118.0),
	}
	_radii = {
		"b": 52.0,
		"a": 44.0,
		"start": 27.0,
		"select": 27.0,
	}


func _draw_controls() -> void:
	if _canvas == null:
		return
	_layout()
	if not _result_only:
		# Virtual joystick base and knob.
		var base_center := _joy_origin if _joy_active else _joy_home
		_canvas.draw_circle(base_center, _joy_radius, NAVY)
		_canvas.draw_arc(base_center, _joy_radius, 0.0, TAU, 48, OUTLINE_ACTIVE if _joy_active else OUTLINE, 4.0, true)
		var inner := _joy_radius * 0.62
		_canvas.draw_arc(base_center, inner, 0.0, TAU, 36, Color(0.65, 0.82, 1.0, 0.22), 2.0, true)
		var knob := base_center + _joy_vec * _joy_radius * 0.72
		_canvas.draw_circle(knob, _joy_radius * 0.42, Color(0.55, 0.78, 1.0, 0.42))
		_canvas.draw_circle(knob, _joy_radius * 0.34, Color(0.82, 0.92, 1.0, 0.85))
		_canvas.draw_arc(knob, _joy_radius * 0.34, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.75), 3.0, true)

	var labels := {"a": "A", "b": "B", "start": "START", "select": "SELECT"}
	var font_sizes := {"a": 34, "b": 40, "start": 13, "select": 12}
	var order: Array = ["start"] if _result_only else ["select", "start", "a", "b"]
	for id: String in order:
		var center: Vector2 = _centers[id]
		var radius: float = _radii[id]
		var down := bool(_pressed.get(id, false))
		_canvas.draw_circle(center, radius, NAVY_PRESSED if down else NAVY)
		_canvas.draw_arc(center, radius, 0.0, TAU, 40, OUTLINE_ACTIVE if down else OUTLINE, 4.0, true)
		var text: String = labels[id]
		var font_size: int = font_sizes[id]
		var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var pos := center - Vector2(text_size.x * 0.5, -text_size.y * 0.30)
		_canvas.draw_string(_font, pos + Vector2(0.0, 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.03, 0.07, 0.17, 0.85))
		_canvas.draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, WHITE)


# -- Input ---------------------------------------------------------------------

func _hit_button(pos: Vector2) -> String:
	_layout()
	var order: Array = ["start"] if _result_only else ["b", "a", "start", "select"]
	for id: String in order:
		var center: Vector2 = _centers[id]
		var radius: float = float(_radii[id]) + 14.0
		if pos.distance_to(center) <= radius:
			return id
	return ""


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touch_down(touch.index, touch.position)
		else:
			_touch_up(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_touch_drag(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_mouse_active = true
			_touch_down(-1, mb.position)
		elif _mouse_active:
			_mouse_active = false
			_touch_up(-1)
	elif event is InputEventMouseMotion and _mouse_active:
		_touch_drag(-1, (event as InputEventMouseMotion).position)


func _touch_down(index: int, pos: Vector2) -> void:
	_layout()
	var hit := _hit_button(pos)
	if hit != "":
		_button_touches[index] = hit
		_slide_touches.erase(index)
		_set_button(hit, true)
		if _canvas != null:
			_canvas.queue_redraw()
		return
	if _result_only:
		return
	# Left / lower part of the screen: floating joystick.
	var size := _canvas.size if _canvas != null else Vector2(1280.0, 720.0)
	if index == _joy_touch:
		return
	if pos.x < size.x * 0.55 and pos.y > size.y * 0.30 and not _joy_active:
		_joy_touch = index
		_joy_active = true
		_joy_origin = pos
		_joy_vec = Vector2.ZERO
		_canvas.queue_redraw()


func _touch_drag(index: int, pos: Vector2) -> void:
	if _button_touches.has(index):
		_slide_drag(index, pos)
		return
	if index != _joy_touch or not _joy_active:
		return
	var offset := pos - _joy_origin
	var vec := offset / maxf(_joy_radius * 0.8, 1.0)
	if vec.length() > 1.0:
		vec = vec.normalized()
	_joy_vec = vec
	_update_dpad_actions()
	if _canvas != null:
		_canvas.queue_redraw()


func _touch_up(index: int) -> void:
	if index == _joy_touch:
		_joy_touch = -2
		_joy_active = false
		_joy_vec = Vector2.ZERO
		_update_dpad_actions()
		if _canvas != null:
			_canvas.queue_redraw()
		return
	if _button_touches.has(index):
		var id := str(_button_touches[index])
		var overlay := str(_slide_touches.get(index, ""))
		_button_touches.erase(index)
		_slide_touches.erase(index)
		# Release the slid-onto button first, then the button the finger landed
		# on, unless another finger still holds it.
		if overlay != "" and not _button_held_by_other(overlay, index):
			_set_button(overlay, false)
		if not _button_held_by_other(id, index):
			_set_button(id, false)
		if _canvas != null:
			_canvas.queue_redraw()


## A finger that landed on A or B slides to the other button without lifting:
## the first button (for example B while aiming) stays held and the other one
## (A) goes down while the finger is over it. Sliding back lets go of it again.
func _slide_drag(index: int, pos: Vector2) -> void:
	var anchor := str(_button_touches[index])
	var overlay := str(_slide_touches.get(index, ""))
	var hit := _hit_button(pos)
	var next := ""
	if (anchor == "a" or anchor == "b") and (hit == "a" or hit == "b") and hit != anchor:
		next = hit
	if next == overlay:
		return
	_slide_touches[index] = next
	if overlay != "" and not _button_held_by_other(overlay, index):
		_set_button(overlay, false)
	if next != "":
		_set_button(next, true)
	if _canvas != null:
		_canvas.queue_redraw()


func _button_held_by_other(id: String, index: int) -> bool:
	for key: Variant in _button_touches.keys():
		if int(key) != index and str(_button_touches[key]) == id:
			return true
	for key: Variant in _slide_touches.keys():
		if int(key) != index and str(_slide_touches[key]) == id:
			return true
	return false


func _update_dpad_actions() -> void:
	var dead := 0.28
	_set_action("dpad_left", _joy_vec.x < -dead)
	_set_action("dpad_right", _joy_vec.x > dead)
	_set_action("dpad_up", _joy_vec.y < -dead)
	_set_action("dpad_down", _joy_vec.y > dead)


func _set_action(action: String, pressed: bool) -> void:
	var was := bool(_held_actions.get(action, false))
	if pressed == was:
		return
	_held_actions[action] = pressed
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _set_button(id: String, down: bool) -> void:
	if bool(_pressed.get(id, false)) == down:
		return
	_pressed[id] = down
	match id:
		"a":
			_set_action("button_a", down)
		"b":
			_set_action("button_b", down)
		"select":
			_set_action("select", down)
		"start":
			# Start is read as an input event by Main and the pause menu, so
			# send a real action event instead of only pressing the action.
			_emit_action_event("start", down)


func _emit_action_event(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0
	Input.parse_input_event(ev)


func _release_all() -> void:
	_joy_active = false
	_joy_touch = -2
	_joy_vec = Vector2.ZERO
	_button_touches.clear()
	_slide_touches.clear()
	_mouse_active = false
	for action_variant: Variant in _held_actions.keys():
		var action := str(action_variant)
		if bool(_held_actions[action]):
			Input.action_release(action)
		_held_actions[action] = false
	for id: String in _pressed.keys():
		_pressed[id] = false
	if _canvas != null:
		_canvas.queue_redraw()


# -- Tests / helpers -----------------------------------------------------------

func joystick_center() -> Vector2:
	_layout()
	return _joy_home


func joystick_radius() -> float:
	_layout()
	return _joy_radius


func button_center(id: String) -> Vector2:
	_layout()
	return _centers.get(id, Vector2.ZERO)


func pressed_state(id: String) -> bool:
	return bool(_pressed.get(id, false))
