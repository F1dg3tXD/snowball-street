class_name UiModal
extends RefCounted
## Modal UI stack. A modal screen (a sub-menu window, options window, upgrade
## picker, death replay, victory cinematic, Play of the Game recap, on-screen
## keyboard...) is pushed while it is in focus and popped when it closes.
##
## While a modal is on top:
##   - a full-screen invisible mouse blocker is placed behind it in the same
##     parent, so mouse clicks can never reach a button of the menu behind it;
##   - MenuInput stops handling controller / keyboard navigation for any screen
##     that is not the modal itself or a child of it (UiModal.blocks());
##   - Main ignores Start / Select (UiModal.any()).
## The menu in focus must be dismissed (popped) before anything behind it can
## be used again.

static var _entries: Array[Dictionary] = []


static func _prune() -> void:
	for i in range(_entries.size() - 1, -1, -1):
		var entry: Dictionary = _entries[i]
		var control: Variant = entry.get("control")
		var blocker: Variant = entry.get("blocker")
		var drop := false
		if control == null or not is_instance_valid(control):
			drop = true
		elif (control as Node).is_queued_for_deletion():
			drop = true
		if drop:
			if blocker != null and is_instance_valid(blocker):
				(blocker as Node).queue_free()
			_entries.remove_at(i)


## Push a modal control. Safe to call twice. A full-rect mouse blocker is put
## behind the control (as its previous sibling) so clicks cannot leak to the
## screen behind it.
static func push(control: Control) -> void:
	if control == null or not is_instance_valid(control):
		return
	_prune()
	for entry: Dictionary in _entries:
		if entry.get("control") == control:
			return
	var blocker: Control = null
	var parent := control.get_parent()
	if parent != null:
		blocker = Control.new()
		blocker.name = "ModalBlocker"
		blocker.mouse_filter = Control.MOUSE_FILTER_STOP
		blocker.focus_mode = Control.FOCUS_NONE
		parent.add_child(blocker)
		blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var idx := control.get_index()
		if blocker.get_index() != idx:
			parent.move_child(blocker, idx)
	_entries.append({"control": control, "blocker": blocker})
	_animate_in(control)


## Fade a new modal in (full-screen roots fade only; compact panels get a
## subtle 0.97 -> 1.0 pop). Uses MenuStyle so it runs while the tree is paused
## and kills any earlier modal tween before starting.
static func _animate_in(control: Control) -> void:
	if control == null or not is_instance_valid(control) or control.has_meta("_ui_modal_no_pop"):
		return
	var tw := MenuStyle.fresh_tween(control, "modal_pop")
	if tw == null:
		return
	var vp := control.get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	var rect_size := control.size
	var full := rect_size.x >= vp_size.x * 0.85 and rect_size.y >= vp_size.y * 0.85
	# Template windows (Options, Credits) set their own UI scale a frame later.
	var is_window := control.name.ends_with("Window")
	control.modulate.a = 0.0
	if full or is_window or rect_size.x < 4.0 or rect_size.y < 4.0:
		tw.tween_property(control, "modulate:a", 1.0, 0.18)
		return
	var final_scale := control.scale
	control.pivot_offset = control.size * 0.5
	control.scale = final_scale * 0.97
	tw.tween_property(control, "modulate:a", 1.0, 0.2)
	tw.parallel().tween_property(control, "scale", final_scale, 0.2)


## Remove a modal from the stack and free its mouse blocker.
static func pop(control: Control) -> void:
	if control == null:
		return
	for i in range(_entries.size() - 1, -1, -1):
		var entry: Dictionary = _entries[i]
		if entry.get("control") == control:
			var blocker: Variant = entry.get("blocker")
			if blocker != null and is_instance_valid(blocker):
				(blocker as Node).queue_free()
			_entries.remove_at(i)
			if is_instance_valid(control):
				MenuStyle.cancel_tween(control, "modal_pop")
				control.modulate.a = 1.0


## The modal control currently in focus, or null when no modal is open.
static func top() -> Control:
	_prune()
	for i in range(_entries.size() - 1, -1, -1):
		var control: Variant = _entries[i].get("control")
		if control is Control and is_instance_valid(control):
			var c := control as Control
			if c.is_inside_tree() and c.is_visible_in_tree():
				return c
			if not c.is_inside_tree() and c.visible:
				return c
	_prune()
	# Fall back to the last valid control (a modal that is not in the tree yet
	# during its own _ready still counts as open).
	for i in range(_entries.size() - 1, -1, -1):
		var control: Variant = _entries[i].get("control")
		if control is Control and is_instance_valid(control):
			return control as Control
	return null


static func any() -> bool:
	return top() != null


## True when `node` is not inside the top modal, so its input must be ignored.
static func blocks(node: Node) -> bool:
	var modal := top()
	if modal == null:
		return false
	if modal == node or modal.is_ancestor_of(node):
		return false
	return true


static func is_top(control: Control) -> bool:
	return top() == control


## Drop every modal (new scene, test cleanup).
static func reset() -> void:
	for entry: Dictionary in _entries:
		var blocker: Variant = entry.get("blocker")
		if blocker != null and is_instance_valid(blocker):
			(blocker as Node).free()
	_entries.clear()
