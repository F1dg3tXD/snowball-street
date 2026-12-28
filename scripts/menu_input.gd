class_name MenuInput
extends Node
## Controller (and keyboard) navigation for the game's menus.
##
## Godot's built-in focus navigation only knows the default joypad mapping. The
## game's own actions (dpad_up / dpad_down / dpad_left / dpad_right, button_a,
## button_b, start) can be rebound by the player in Options > Controls, so this
## node drives focus with those actions instead:
##   - D-pad buttons and the left stick move through a ring of controls
##     (left/up = previous, right/down = next, wrapping at both ends).
##   - Horizontal sliders change value with left/right instead of moving on.
##   - button_a confirms. When button_a is still mapped to ui_accept (the
##     default and the swapped Nintendo layout) the focused button handles the
##     event itself; when the player remapped button_a, a ui_accept action is
##     synthesized so every button, checkbox, option button and window still
##     reacts.
##   - button_b calls on_back when one is given (otherwise the screen's own
##     _unhandled_input handles B / Esc / Start).
## Events are consumed in _input so Godot's built-in ui_* navigation does not
## also move focus.

## Returns the Array of Controls in navigation order. Called on every move so
## it always reflects the current screen / disabled / visible state.
var get_ring: Callable = Callable()
## Optional: called when the controller B button is pressed (not Esc / Start).
var on_back: Callable = Callable()
var enabled := true

var _synth_accept_down := false
var _stick_x := 0
var _stick_y := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func set_enabled(value: bool) -> void:
	enabled = value
	_synth_accept_down = false
	_stick_x = 0
	_stick_y = 0


## Custom handlers (for example a 2D key grid) can replace the linear ring
## move: callable(step: int, horizontal: bool).
var custom_move := Callable()


func _apply_step(step: int, horizontal: bool) -> void:
	if custom_move.is_valid():
		custom_move.call(step, horizontal)
	else:
		_step_focus(step, horizontal)


## Public for tests and scripts: move focus through the ring by one step.
func move_focus(step: int) -> bool:
	var ring := _ring()
	if ring.is_empty():
		return false
	var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var idx := ring.find(focus_owner)
	var target: Control = null
	if idx < 0:
		target = ring[0] if step >= 0 else ring[ring.size() - 1]
	else:
		target = ring[posmod(idx + step, ring.size())]
	if target == null or not is_instance_valid(target):
		return false
	target.grab_focus()
	return true


func _ring() -> Array[Control]:
	var out: Array[Control] = []
	if not get_ring.is_valid():
		return out
	var raw: Variant = get_ring.call()
	if not (raw is Array):
		return out
	for item: Variant in raw as Array:
		if not (item is Control):
			continue
		var control := item as Control
		if not is_instance_valid(control) or not control.is_inside_tree() or not control.is_visible_in_tree():
			continue
		if control.focus_mode == Control.FOCUS_NONE:
			continue
		if control is BaseButton and (control as BaseButton).disabled:
			continue
		if not out.has(control):
			out.append(control)
	return out


func _consume() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _parent_hidden() -> bool:
	var parent := get_parent()
	if parent is CanvasItem:
		return not (parent as CanvasItem).is_visible_in_tree()
	return false


func _input(event: InputEvent) -> void:
	if not enabled or not is_inside_tree() or _parent_hidden():
		return
	if event is InputEventAction or event is InputEventMouse:
		return
	if event is InputEventJoypadButton:
		_handle_joy_button(event as InputEventJoypadButton)
		return
	if event is InputEventJoypadMotion:
		_handle_joy_motion(event as InputEventJoypadMotion)


func _handle_joy_button(jb: InputEventJoypadButton) -> void:
	# Back (controller B action) when the screen gave us a back handler.
	if on_back.is_valid() and jb.pressed and jb.is_action("button_b") and not InputMap.event_is_action(jb, "ui_cancel"):
		_consume()
		on_back.call()
		return
	# Confirm: honor a remapped button_a that is no longer bound to ui_accept.
	if jb.is_action("button_a") and not InputMap.event_is_action(jb, "ui_accept"):
		if jb.pressed:
			_synth_accept_down = true
			_parse_action("ui_accept", true)
			_consume()
		elif _synth_accept_down:
			_synth_accept_down = false
			_parse_action("ui_accept", false)
			_consume()
		return
	var horizontal := false
	var step := 0
	if jb.is_action("dpad_right"):
		horizontal = true
		if jb.pressed:
			step = 1
	elif jb.is_action("dpad_left"):
		horizontal = true
		if jb.pressed:
			step = -1
	elif jb.is_action("dpad_down"):
		if jb.pressed:
			step = 1
	elif jb.is_action("dpad_up"):
		if jb.pressed:
			step = -1
	else:
		return
	# Swallow press and release of the D-pad actions so the built-in ui_*
	# navigation does not move focus a second time.
	_consume()
	if step != 0:
		_apply_step(step, horizontal)


func _handle_joy_motion(motion: InputEventJoypadMotion) -> void:
	if motion.axis == JOY_AXIS_LEFT_X:
		_consume()
		var value := motion.axis_value
		if absf(value) < 0.3:
			_stick_x = 0
		elif absf(value) >= 0.55 and _stick_x == 0:
			_stick_x = 1 if value > 0.0 else -1
			_apply_step(_stick_x, true)
	elif motion.axis == JOY_AXIS_LEFT_Y:
		_consume()
		var value := motion.axis_value
		if absf(value) < 0.3:
			_stick_y = 0
		elif absf(value) >= 0.55 and _stick_y == 0:
			_stick_y = 1 if value > 0.0 else -1
			_apply_step(_stick_y, false)


func _step_focus(step: int, horizontal: bool) -> void:
	# Left / right on a focused slider changes its value instead of leaving it.
	if horizontal and is_inside_tree():
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is Range:
			var slider := focus_owner as Range
			var span := slider.max_value - slider.min_value
			var delta := slider.step if slider.step > 0.0 else span * 0.05
			if delta <= 0.0:
				delta = 1.0
			slider.value = clampf(slider.value + delta * float(step), slider.min_value, slider.max_value)
			return
		if focus_owner is OptionButton:
			var option := focus_owner as OptionButton
			if option.item_count > 0:
				var selected := option.selected
				if selected < 0:
					selected = 0
				selected = clampi(selected + step, 0, option.item_count - 1)
				if selected != option.selected:
					option.select(selected)
					option.item_selected.emit(selected)
				return
	move_focus(step)


func _parse_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0
	Input.parse_input_event(ev)
