extends TabContainer
## Applies UI page up / page down and the game's Select action to tab
## switching, so the options tabs are reachable with D-pad + A/B + Start/Select
## alone (Select cycles to the next visible tab). Select is read in _input so
## it wins over the built-in Tab focus navigation. Keys are ignored while a
## text field has focus, so rebinding an action in the Controls tab types into
## its field instead of changing tabs.

func _input(event : InputEvent) -> void:
	if not event.is_action_pressed(&"select"):
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if (not is_visible_in_tree()) or tab_focus_mode == Control.FOCUS_NONE:
		return
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	_cycle_tab(1)
	get_viewport().set_input_as_handled()


func _unhandled_input(event : InputEvent) -> void:
	if (not is_visible_in_tree()) or tab_focus_mode == Control.FOCUS_NONE:
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed(&"ui_page_down"):
		_cycle_tab(1)
	elif event.is_action_pressed(&"ui_page_up"):
		_cycle_tab(-1)


func _cycle_tab(step : int) -> void:
	var is_first : bool = true
	while is_first or get("tab_%d/hidden" % current_tab):
		is_first = false
		current_tab = (current_tab + step + get_tab_count()) % get_tab_count()
