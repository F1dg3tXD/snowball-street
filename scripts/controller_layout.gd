class_name ControllerLayout
extends RefCounted
## Xbox-style vs Nintendo-style face buttons.
##
## Godot numbers gamepad buttons by position: 0 is the bottom face button and 1
## is the right face button. On an Xbox pad the bottom button is "A" and the
## right button is "B"; on a Nintendo pad (Switch Pro, Joy-Con, many third-party
## Switch pads) the bottom button is "B" and the right button is "A". The game
## actions button_a / button_b (and ui_accept / ui_cancel) therefore feel
## swapped on a Nintendo pad.
##
## This helper swaps joypad buttons 0 and 1 in every action that uses them,
## either automatically for connected Nintendo-named pads (layout "auto") or
## when the player picks a layout in Options > Controller
## (CustomSettings/GamepadLayout = auto / xbox / nintendo). The swap is applied
## to InputMap at runtime, so keyboard bindings and remapped game actions are
## left untouched, and it can be undone when the setting or pad changes.

const SECTION := "CustomSettings"
const KEY := "GamepadLayout"
const AUTO := "auto"
const XBOX := "xbox"
const NINTENDO := "nintendo"
const NINTENDO_NAME_HINTS: Array[String] = ["nintendo", "switch", "joy-con", "joycon", "pro controller"]

## Snapshots of the joypad buttons of every action we swapped, so the swap can
## be detected and reversed (or forgotten when a remap replaced the events).
static var _swapped_buttons: Dictionary = {}


static func get_layout() -> String:
	var raw: Variant = PlayerConfig.get_config(SECTION, KEY, AUTO)
	var value := str(raw).strip_edges().to_lower()
	if value != XBOX and value != NINTENDO:
		return AUTO
	return value


static func set_layout(value: String) -> void:
	var clean := value.strip_edges().to_lower()
	if clean != XBOX and clean != NINTENDO:
		clean = AUTO
	PlayerConfig.set_config(SECTION, KEY, clean)
	apply()


static func layout_label(value: String) -> String:
	match value:
		XBOX:
			return "Xbox style (A bottom, B right)"
		NINTENDO:
			return "Nintendo style (B bottom, A right)"
	return "Auto-detect"


static func is_nintendo_pad(pad_name: String) -> bool:
	var lower := pad_name.to_lower()
	for hint: String in NINTENDO_NAME_HINTS:
		if lower.contains(hint):
			return true
	return false


## Names of the gamepads Godot currently sees (empty when none are connected).
static func connected_pad_names() -> Array[String]:
	var out: Array[String] = []
	for id: int in Input.get_connected_joypads():
		var pad_name := Input.get_joy_name(id)
		if pad_name != "" and not out.has(pad_name):
			out.append(pad_name)
	return out


static func wants_nintendo_layout() -> bool:
	var layout := get_layout()
	if layout == NINTENDO:
		return true
	if layout == XBOX:
		return false
	for pad_name: String in connected_pad_names():
		if is_nintendo_pad(pad_name):
			return true
	return false


static func _joy_buttons(action: StringName) -> Array[int]:
	var out: Array[int] = []
	if not InputMap.has_action(action):
		return out
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			out.append((ev as InputEventJoypadButton).button_index)
	return out


static func _still_swapped() -> bool:
	if _swapped_buttons.is_empty():
		return false
	for action_v: Variant in _swapped_buttons.keys():
		var action := StringName(str(action_v))
		if not InputMap.has_action(action):
			return false
		if _joy_buttons(action) != _swapped_buttons[action]:
			return false
	return true


## Swap joypad buttons 0 and 1 in one action. Returns true when it changed.
static func _swap_action(action: StringName) -> bool:
	var events := InputMap.action_get_events(action)
	var changed := false
	for ev: InputEvent in events:
		if ev is InputEventJoypadButton:
			var jb := ev as InputEventJoypadButton
			if jb.button_index == JOY_BUTTON_A:
				jb.button_index = JOY_BUTTON_B
				changed = true
			elif jb.button_index == JOY_BUTTON_B:
				jb.button_index = JOY_BUTTON_A
				changed = true
	if not changed:
		return false
	InputMap.action_erase_events(action)
	for ev: InputEvent in events:
		InputMap.action_add_event(action, ev)
	return true


static func _restore() -> void:
	for action_v: Variant in _swapped_buttons.keys():
		var action := StringName(str(action_v))
		if not InputMap.has_action(action):
			continue
		# Only undo our own swap; a remap from the Options menu leaves the
		# fresh binding alone.
		if _joy_buttons(action) != _swapped_buttons[action]:
			continue
		_swap_action(action)
	_swapped_buttons.clear()


## Bring InputMap in line with the layout choice and connected controllers.
## Safe to call often: it does nothing when the swap is already in place.
static func apply() -> void:
	var want := wants_nintendo_layout()
	if _still_swapped():
		if want:
			return
		_restore()
		return
	if not _swapped_buttons.is_empty():
		# The bindings changed under us (Options remap or reset): start fresh.
		_swapped_buttons.clear()
	if not want:
		return
	var snapshot: Dictionary = {}
	for action_v: Variant in InputMap.get_actions():
		var action := StringName(str(action_v))
		var has_face := false
		for button: int in _joy_buttons(action):
			if button == JOY_BUTTON_A or button == JOY_BUTTON_B:
				has_face = true
				break
		if not has_face:
			continue
		if _swap_action(action):
			snapshot[action] = _joy_buttons(action)
	_swapped_buttons = snapshot


## True while the 0/1 swap is active (used by tests and the options tab).
static func is_swapped() -> bool:
	return _still_swapped()
