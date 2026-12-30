class_name SnowballDialogueBalloon
extends CanvasLayer
## Story balloon for the Dialogue Manager plugin. Built for the game's
## Gameboy/NES control set: D-pad not needed, A advances or finishes typing,
## B skips typing and Start skips a cinematic (or advances a normal line).
##
## Text tokens such as [input_button_a] become the right device icon through
## DialogueIconLabel + InputIconText. While a balloon is open the game tree is
## paused and the balloon is a UiModal, so the kid does not move and menus
## behind it stay silent.

signal finished(skipped: bool)

const PANEL_W := 1040.0
const PANEL_H := 214.0

var dialogue_resource: DialogueResource
## Set by cinematic callers before the deferred start runs: Start closes the
## whole dialogue at once instead of advancing one line.
var allow_skip := false

var _states: Array = []
var _dialogue_line: DialogueLine = null
var _was_paused := false
var _modal_open := false
var _busy := false
var _closing := false
var _root: Control
var _name_label: RichTextLabel
var _label: DialogueIconLabel
var _hint_label: RichTextLabel


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	UiScale.wrap_layer(self, _root)
	_root.visible = false
	var icons := get_tree().root.get_node_or_null("InputIcons")
	if icons != null and icons.has_signal("icons_changed"):
		icons.icons_changed.connect(_refresh_hint)


func _build() -> void:
	_root = Control.new()
	_root.name = "BalloonRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.gui_input.connect(_on_root_gui_input)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_style(MenuStyle.NAVY_PANEL, Color(0.62, 0.85, 1.0, 0.82), 4, 24, 18))
	_root.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_W * 0.5
	panel.offset_right = PANEL_W * 0.5
	panel.offset_top = -PANEL_H - 26.0
	panel.offset_bottom = -26.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(MenuStyle.margin(vbox, 30, 16))

	_name_label = RichTextLabel.new()
	_name_label.name = "CharacterLabel"
	_name_label.bbcode_enabled = true
	_name_label.fit_content = true
	_name_label.scroll_active = false
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_name_label.add_theme_font_size_override("normal_font_size", 22)
	_name_label.add_theme_color_override("default_color", MenuStyle.SUNNY)
	vbox.add_child(_name_label)

	_label = DialogueIconLabel.new()
	_label.name = "DialogueLabel"
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label.custom_minimum_size = Vector2(0.0, 88.0)
	_label.add_theme_font_size_override("normal_font_size", 25)
	_label.add_theme_color_override("default_color", MenuStyle.WHITE)
	vbox.add_child(_label)

	_hint_label = RichTextLabel.new()
	_hint_label.name = "HintLabel"
	_hint_label.bbcode_enabled = true
	_hint_label.fit_content = true
	_hint_label.scroll_active = false
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_label.add_theme_font_size_override("normal_font_size", 17)
	_hint_label.add_theme_color_override("default_color", MenuStyle.ICE)
	vbox.add_child(_hint_label)


## Called by DialogueManager.show_dialogue_balloon() through its deferred
## _start_balloon helper.
func start(resource: DialogueResource, cue: String = "", extra_game_states: Array = []) -> void:
	# The balloon was already skipped (or freed) before its deferred start ran.
	if _closing:
		return
	open_for(resource, cue, extra_game_states)
	if _closing:
		return
	var first: DialogueLine = null
	if resource != null:
		first = await resource.get_next_dialogue_line(cue, _states)
	if _closing:
		return
	if first == null:
		_finish(false)
		return
	_show_line(first)


## Push the modal, pause the game tree and reveal the balloon panel.
func open_for(resource: DialogueResource, cue: String = "", extra_game_states: Array = []) -> void:
	if _closing:
		return
	dialogue_resource = resource
	_states = [self] + extra_game_states
	_was_paused = get_tree().paused
	get_tree().paused = true
	_root.visible = true
	UiModal.push(_root)
	_modal_open = true
	_refresh_hint()


func _show_line(line: DialogueLine) -> void:
	_dialogue_line = line
	var speaker := str(line.character)
	_name_label.text = speaker
	_name_label.visible = not speaker.strip_edges().is_empty()
	_label.dialogue_line = line
	_label.type_out()
	_refresh_hint()


func _refresh_hint() -> void:
	if _hint_label == null:
		return
	var hint := "[input_button_a] Next    [input_button_b] Skip typing"
	if allow_skip:
		hint += "    [input_start] Skip cinematic"
	_hint_label.text = InputIconText.process(hint, 20)


func _unhandled_input(event: InputEvent) -> void:
	if _closing or not _modal_open or _dialogue_line == null:
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("button_a") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()
		return
	if event.is_action_pressed("button_b"):
		get_viewport().set_input_as_handled()
		_skip_typing()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("start"):
		get_viewport().set_input_as_handled()
		if allow_skip:
			_finish(true)
		else:
			_advance()


func _on_root_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance()


func _skip_typing() -> void:
	if _label != null and _label.is_typing:
		_label.skip_typing()


func _advance() -> void:
	if _closing or _busy or _dialogue_line == null:
		return
	if _label != null and _label.is_typing:
		_label.skip_typing()
		return
	_next_line()


func _next_line() -> void:
	_busy = true
	var next_id := str(_dialogue_line.next_id)
	var line: DialogueLine = null
	if dialogue_resource != null:
		line = await dialogue_resource.get_next_dialogue_line(next_id, _states)
	_busy = false
	if _closing:
		return
	if line == null:
		_finish(false)
	else:
		_show_line(line)


## Close the balloon at once. A cinematic skip uses this (Start): the story
## director awaiting finished() then moves on to the next beat.
func skip_to_end() -> void:
	_finish(true)


## Tests / scripts: act like a press of A.
func advance() -> void:
	_advance()


func current_line() -> DialogueLine:
	return _dialogue_line


func is_open() -> bool:
	return _modal_open and not _closing


func _finish(skipped: bool) -> void:
	if _closing:
		return
	_closing = true
	if _modal_open:
		_modal_open = false
		UiModal.pop(_root)
		var tree := get_tree()
		if tree != null:
			tree.paused = _was_paused
	if _root != null:
		_root.visible = false
	finished.emit(skipped)
	queue_free()


func _exit_tree() -> void:
	if _root != null:
		UiModal.pop(_root)
	if _modal_open:
		_modal_open = false
		var tree := get_tree()
		if tree != null:
			tree.paused = _was_paused
