class_name DialogBack
extends RefCounted
## Shared Back handling for the game's embedded FileDialogs.
##
## A FileDialog is a Window, so while it is open it gets the input itself and
## the screen behind it does not. attach(dialog, on_back) catches controller B
## and Escape on the dialog and calls on_back() to close it (the dialog must
## already be in the tree). Other keys, including Z and J which are also game
## actions, still type in the file name field.


static func attach(dialog: Window, on_back: Callable) -> void:
	if dialog == null:
		return
	dialog.window_input.connect(func(event: InputEvent) -> void:
		if not dialog.visible:
			return
		if is_back_event(event):
			dialog.set_input_as_handled()
			if on_back.is_valid():
				on_back.call()
	)


## True for a pressed pad B or Escape key press (not key repeats, not Z/J).
static func is_back_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		return jb.pressed and jb.is_action("button_b")
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE)
	return false
