extends Node
## Autoload "InputIcons": looks up the Kenney input prompt icon for one of the
## game's Gameboy/NES controls: D-pad, A, B, Start and Select.
##
## The icon set follows the active input device (the last device used, or a
## connected gamepad at start) and ControllerLayout (Xbox-style vs Nintendo-
## style face buttons, so A and B always show the button with that label on
## the player's pad). The game's dialogue text references icons with
## [input_<action>] tokens, replaced by InputIconText.

signal icons_changed

const XBOX_DIR := "res://menuExamples/assets/kenney_input-prompts/Xbox Series/Vector/"
const SWITCH_DIR := "res://menuExamples/assets/kenney_input-prompts/Nintendo Switch/Vector/"
const KEYBOARD_DIR := "res://menuExamples/assets/kenney_input-prompts/Keyboard & Mouse/Vector/"

const XBOX_ICONS := {
	"dpad_up": "xbox_dpad_up.svg",
	"dpad_down": "xbox_dpad_down.svg",
	"dpad_left": "xbox_dpad_left.svg",
	"dpad_right": "xbox_dpad_right.svg",
	"dpad_all": "xbox_dpad_all.svg",
	"dpad_horizontal": "xbox_dpad_horizontal.svg",
	"dpad_vertical": "xbox_dpad_vertical.svg",
	"button_a": "xbox_button_a.svg",
	"button_b": "xbox_button_b.svg",
	"start": "xbox_button_menu.svg",
	"select": "xbox_button_view.svg",
}

const SWITCH_ICONS := {
	"dpad_up": "switch_dpad_up.svg",
	"dpad_down": "switch_dpad_down.svg",
	"dpad_left": "switch_dpad_left.svg",
	"dpad_right": "switch_dpad_right.svg",
	"dpad_all": "switch_dpad_all.svg",
	"dpad_horizontal": "switch_dpad_horizontal.svg",
	"dpad_vertical": "switch_dpad_vertical.svg",
	"button_a": "switch_button_a.svg",
	"button_b": "switch_button_b.svg",
	"start": "switch_button_plus.svg",
	"select": "switch_button_minus.svg",
}

const KEYBOARD_ICONS := {
	"dpad_up": "keyboard_arrow_up.svg",
	"dpad_down": "keyboard_arrow_down.svg",
	"dpad_left": "keyboard_arrow_left.svg",
	"dpad_right": "keyboard_arrow_right.svg",
	"dpad_all": "keyboard_arrows.svg",
	"dpad_horizontal": "keyboard_arrows_horizontal.svg",
	"dpad_vertical": "keyboard_arrows_vertical.svg",
	"button_a": "keyboard_x.svg",
	"button_b": "keyboard_z.svg",
	"start": "keyboard_enter.svg",
	"select": "keyboard_shift.svg",
}

## Friendly token aliases accepted in dialogue text next to the action names.
const ALIASES := {
	"a": "button_a",
	"confirm": "button_a",
	"jump": "button_a",
	"ui_accept": "button_a",
	"b": "button_b",
	"throw": "button_b",
	"cancel": "button_b",
	"back": "button_b",
	"ui_cancel": "button_b",
	"dpad": "dpad_all",
	"move": "dpad_all",
	"pause": "start",
	"help": "select",
}

var _pad_active := false
var _had_pad := false
var _was_swapped := false
var _poll := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_had_pad = not Input.get_connected_joypads().is_empty()
	_pad_active = _had_pad or OS.has_feature("mobile")
	_was_swapped = ControllerLayout.is_swapped()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_poll += delta
	if _poll < 0.3:
		return
	_poll = 0.0
	var changed := false
	var had_pad := not Input.get_connected_joypads().is_empty()
	if had_pad != _had_pad:
		_had_pad = had_pad
		# A pad was plugged in or removed: follow it unless the player has
		# already used a device since.
		_pad_active = had_pad
		changed = true
	var swapped := ControllerLayout.is_swapped()
	if swapped != _was_swapped:
		_was_swapped = swapped
		changed = true
	if changed:
		icons_changed.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		_set_pad(true)
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		_set_pad(true)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		_set_pad(false)


func _set_pad(value: bool) -> void:
	if _pad_active == value:
		return
	_pad_active = value
	icons_changed.emit()


## True while prompts show gamepad icons (the default when a pad is connected
## or on a touch device). Any pad button switches to pad icons; any keyboard
## key switches back to keyboard icons.
func using_pad() -> bool:
	return _pad_active


## Test helper: force the icon set and tell every listener to refresh.
func set_pad_for_tests(value: bool) -> void:
	_pad_active = value
	icons_changed.emit()


## Canonical action name for a token, or "" when the token is unknown.
func normalize_action(action: String) -> String:
	var key := action.strip_edges().to_lower()
	if key.begins_with("input_"):
		key = key.substr(6)
	if ALIASES.has(key):
		key = str(ALIASES[key])
	if XBOX_ICONS.has(key):
		return key
	return ""


## res:// path of the icon for an action token, or "" when it is unknown.
func icon_path(action: String) -> String:
	var key := normalize_action(action)
	if key == "":
		return ""
	if _pad_active:
		var table: Dictionary = SWITCH_ICONS if ControllerLayout.is_swapped() else XBOX_ICONS
		var base_dir := SWITCH_DIR if ControllerLayout.is_swapped() else XBOX_DIR
		return base_dir + str(table.get(key, ""))
	return KEYBOARD_DIR + str(KEYBOARD_ICONS.get(key, ""))


func icon(action: String) -> Texture2D:
	var path := icon_path(action)
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
