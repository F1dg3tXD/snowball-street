class_name CreditsRoll
extends CanvasLayer
## Scrollable end credits shown after the Story Mode final cutscene.
##
## The screen dims over the frozen boss room (the kid is inactive and the HUD
## is hidden by StoryDirector), a dark scrim fades in and the credits roll
## upward. The roll auto-scrolls slowly; the player can scroll it with Up/Down,
## the D-pad, the mouse wheel or a touch drag, and Start / A / Enter or a tap
## skips to the end. When the roll reaches the bottom (or is skipped),
## `finished` is emitted and the game end screen takes over.
##
## The credits text lives in res://menuExamples/ATTRIBUTION.md (the same file
## the main menu Credits window reads) so there is one complete list of every
## asset, addon, library and tool the game uses. A built-in fallback list is
## kept in this script for builds where the file is missing.

signal finished

const CREDITS_PATH := "res://menuExamples/ATTRIBUTION.md"
const LAYER := 60
const DIM_COLOR := Color(0.015, 0.025, 0.06, 0.88)
const DIM_FADE_TIME := 0.55
## Pixels per second the roll moves on its own.
const AUTO_SCROLL_SPEED := 70.0
## Pixels per second while Up/Down or the D-pad is held.
const MANUAL_SCROLL_SPEED := 520.0
const WHEEL_STEP := 96
## Ignore skip input for this long after the roll opens, so the Start press
## that skipped the final dialogue cue does not also skip the credits.
const INPUT_GRACE := 0.35
const SCROLL_MARGIN_X := 140.0
const SCROLL_MARGIN_TOP := 78.0
const SCROLL_MARGIN_BOTTOM := 62.0

## Condensed mirror of ATTRIBUTION.md, used only when the markdown file is not
## packed (for example a custom export filter). Keeps every contributor and
## every third-party component named.
const FALLBACK_MARKDOWN := """# Attribution

## Snowball Street

### A game by F1dg3t
F1dg3t — linktr.ee/F1dg3t
Game design, prompts and project direction.

### Programming
F1dg3t with Freebuff
All game code, maps, menus, tests and tools were written by the AI (Freebuff) in a chat with F1dg3t, round by round.

### Heart model
F1dg3t — linktr.ee/F1dg3t
The health heart 3D model in ent/ (Heart.blend, Heart.glb), made by hand in Blender.

### Game icon
Meta Muse.ai
The Snowball Street icon (icon.svg) was made with Meta's Muse AI.

### 3D models, textures and animation
Blender 5.3.0 and the Python scripts in src/
Kid, Mall Santa, Mall Cop, giant keys, gates, mall doors, props, maps and baked textures were built with Blender by the Python scripts in src/.

### Music
LMMS and ffmpeg
The explore, combat and boss loops were composed in src/lmms_music/ and rendered with LMMS.

### Sound effects
Snowball Street code (procedural audio)
All sound effects are synthesized at runtime by scripts/game_audio.gd. The Godot XMB save menu plays its own bundled cursor, confirm and cancel cues.

### Sky shader
F1dg3t — linktr.ee/F1dg3t
shaders/dynamic_pixel_sky.gdshader comes from F1dg3t's own GunSword project.

### Opening logos
Godot Engine logo: Andrea Calabró — CC BY 4.0 International.
WebRTC logo with the Godot robot, and the F1dg3t logo.

## Addons and libraries

### Dialogue Manager
Author: Nathan Hoad and contributors — MIT License.

### Phantom Camera
Author: Marcus Skov — MIT License.

### Maaack's Godot Menus Template
Author: Marek Belski and contributors — MIT License.

### Clean Copy Examples
Author: Marek Belski — MIT License.

### Plugin Updater
Author: Marek Belski — MIT License.

### SimpleDungeons
Author: MajikayoGames — CC0 1.0 Universal.

### Tube
Author: Koop Myers — MIT License.

### Godot WebRTC Native
Author: Godot Engine contributors — MIT License. Bundled libs: libdatachannel, libjuice, mbedTLS, libsrtp, usrsctp, plog.

### Godot XMB
Author: F1dg3t — MIT License. Bundled SCE-PS3 Rodin LATIN Regular font by OnlineWebFonts.com, CC BY 4.0.

### Kenney Input Prompts
Author: Kenney — www.kenney.nl — CC0 1.0 Universal.

### Godot Editor MCP
Author: Johnny D (hybridindie) — MIT License.

## Tools

### Godot
Author: Juan Linietsky, Ariel Manzur, and contributors — MIT License.

### Git
Author: Linus Torvalds — GNU General Public License version 2.

### Blender
Author: Blender Foundation and contributors — GNU General Public License.

### LMMS
Author: LMMS developers and contributors — GNU General Public License.

### Freebuff
The AI coding agent that wrote the game code with F1dg3t.

### Meta Muse.ai
The AI tool that made the first HTML prototype and the game icon.
"""

var _root: Control
var _dim: ColorRect
var _title: Label
var _scroll: ScrollContainer
var _column: VBoxContainer
var _label: RichTextLabel
var _hint: RichTextLabel
var _dim_tween: Tween
var _icons: Node
var _source_md := ""
var _active := false
var _done := false
var _elapsed := 0.0
var _auto_acc := 0.0
var _touch_index := -1
var _touch_dist := 0.0


func _init() -> void:
	layer = LAYER
	name = "CreditsRoll"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _ready() -> void:
	_icons = get_tree().root.get_node_or_null("InputIcons")
	if _icons != null and _icons.has_signal("icons_changed") and not _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.connect(_refresh_hint)
	_refresh_hint()
	UiScale.wrap_layer_children(self)


func _exit_tree() -> void:
	if _is_modal_pushed():
		UiModal.pop(_root)
	if _icons != null and is_instance_valid(_icons) and _icons.has_signal("icons_changed") and _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.disconnect(_refresh_hint)


func _build() -> void:
	_root = Control.new()
	_root.name = "CreditsRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.set_meta("_ui_modal_no_pop", true)
	add_child(_root)

	_dim = ColorRect.new()
	_dim.name = "CreditsDim"
	_dim.color = Color(DIM_COLOR.r, DIM_COLOR.g, DIM_COLOR.b, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)

	_title = MenuStyle.label("CREDITS", 32, MenuStyle.SUNNY, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
	_title.name = "CreditsTitle"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.anchor_top = 0.0
	_title.anchor_bottom = 0.0
	_title.offset_top = 14.0
	_title.offset_bottom = 60.0
	_root.add_child(_title)

	_scroll = ScrollContainer.new()
	_scroll.name = "CreditsScroll"
	_scroll.anchor_left = 0.0
	_scroll.anchor_right = 1.0
	_scroll.anchor_top = 0.0
	_scroll.anchor_bottom = 1.0
	_scroll.offset_left = SCROLL_MARGIN_X
	_scroll.offset_right = -SCROLL_MARGIN_X
	_scroll.offset_top = SCROLL_MARGIN_TOP
	_scroll.offset_bottom = -SCROLL_MARGIN_BOTTOM
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_scroll)

	_column = VBoxContainer.new()
	_column.name = "CreditsColumn"
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_column)

	_label = RichTextLabel.new()
	_label.name = "CreditsLabel"
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.add_theme_font_size_override("normal_font_size", 20)
	_label.add_theme_color_override("default_color", MenuStyle.WHITE)
	_column.add_child(_label)

	_hint = RichTextLabel.new()
	_hint.name = "CreditsHint"
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 28.0
	_hint.offset_right = -28.0
	_hint.offset_top = -48.0
	_hint.offset_bottom = -14.0
	_hint.add_theme_font_size_override("normal_font_size", 18)
	_hint.add_theme_color_override("default_color", MenuStyle.ICE)
	_root.add_child(_hint)

	visible = false


func _refresh_hint() -> void:
	if _hint == null:
		return
	_hint.text = "[center]" + InputIconText.process("[input_dpad_up][input_dpad_down] / Wheel / Drag: Scroll    [input_start] / Tap: Skip credits", 18) + "[/center]"


## The markdown used for the credits: the shared attribution file when present,
## else the built-in fallback list.
static func markdown_text() -> String:
	var text := ""
	if FileAccess.file_exists(CREDITS_PATH):
		text = FileAccess.get_file_as_string(CREDITS_PATH)
	if text.strip_edges().is_empty():
		text = FALLBACK_MARKDOWN
	return text


## Convert the simple markdown of ATTRIBUTION.md into centered BBCode for the
## scrolling RichTextLabel. Links keep their label text, image lines are
## dropped, and headings become larger colored titles.
static func markdown_to_bbcode(md: String) -> String:
	var out := PackedStringArray()
	var link_re := RegEx.new()
	link_re.compile("\\[([^\\]]+)\\]\\([^)]*\\)")
	var image_re := RegEx.new()
	image_re.compile("!\\[[^\\]]*\\]\\([^)]*\\)")
	for raw_line: String in md.replace("\r", "").split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with("!["):
			continue
		if line.begins_with("# "):
			continue
		if line.begins_with("## "):
			out.append("")
			out.append("[font_size=42][color=#ffd166][b]%s[/b][/color][/font_size]" % _plain_md(line.substr(3), link_re, image_re))
			out.append("")
			continue
		if line.begins_with("### "):
			out.append("")
			out.append("[font_size=32][color=#9fd8ff][b]%s[/b][/color][/font_size]" % _plain_md(line.substr(4), link_re, image_re))
			continue
		if line.begins_with("#### "):
			out.append("[font_size=25][color=#ffffff][b]%s[/b][/color][/font_size]" % _plain_md(line.substr(5), link_re, image_re))
			continue
		if line.begins_with("---"):
			out.append("")
			continue
		if line == "":
			out.append("")
			continue
		out.append("[font_size=20]%s[/font_size]" % _plain_md(line, link_re, image_re))
	return "\n\n\n" + "\n".join(out) + "\n\n\n\n"


static func _plain_md(text: String, link_re: RegEx, image_re: RegEx) -> String:
	var s := image_re.sub(text, "", true)
	s = link_re.sub(s, "$1", true)
	s = s.replace("`", "")
	# Literal square brackets that are left must not be read as BBCode tags.
	s = s.replace("[", "[lb]")
	return s


## Start the roll over the frozen game scene. Call after the node is in tree.
func start() -> void:
	if _root == null:
		_build()
	_source_md = markdown_text()
	_label.text = markdown_to_bbcode(_source_md)
	_label.add_theme_color_override("default_color", MenuStyle.WHITE)
	visible = true
	_active = true
	_done = false
	_elapsed = 0.0
	_auto_acc = 0.0
	_touch_index = -1
	_touch_dist = 0.0
	_dim.color = Color(DIM_COLOR.r, DIM_COLOR.g, DIM_COLOR.b, 0.0)
	_title.modulate.a = 1.0
	_hint.modulate.a = 1.0
	_scroll.scroll_vertical = 0
	_refresh_hint()
	if is_inside_tree():
		UiModal.push(_root)
		if _dim_tween != null and _dim_tween.is_valid():
			_dim_tween.kill()
		_dim_tween = create_tween()
		_dim_tween.tween_property(_dim, "color:a", DIM_COLOR.a, DIM_FADE_TIME)


func _input(event: InputEvent) -> void:
	if not _active or _done:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _touch_index < 0:
				_touch_index = st.index
				_touch_dist = 0.0
		elif st.index == _touch_index:
			_touch_index = -1
			var tapped := _touch_dist < 24.0
			get_viewport().set_input_as_handled()
			if tapped and _elapsed >= INPUT_GRACE:
				finish_roll()
			return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_index < 0:
			_touch_index = sd.index
		_touch_dist += sd.relative.length()
		_scroll_by(-int(round(sd.relative.y)))
		_auto_acc = 0.0
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll_by(-WHEEL_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_by(WHEEL_STEP)
			get_viewport().set_input_as_handled()
		return
	# Skip on the button press event itself, like the cinematic balloon, so a
	# press is never lost between process frames or when the pad state is held.
	var pressed := false
	if event is InputEventKey:
		pressed = (event as InputEventKey).pressed and not (event as InputEventKey).echo
	elif event is InputEventJoypadButton:
		pressed = (event as InputEventJoypadButton).pressed
	elif event is InputEventAction:
		pressed = (event as InputEventAction).pressed
	if not pressed:
		return
	if event.is_action("start") or event.is_action("ui_accept") or event.is_action("button_a"):
		if _elapsed < INPUT_GRACE:
			return
		get_viewport().set_input_as_handled()
		finish_roll()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _active or _done:
		return
	_elapsed += delta
	var limit := max_scroll()
	if limit <= 0.0:
		# Short content (or a missing list) has no scrolling to do: finish as
		# soon as the opening input grace has passed.
		if _elapsed >= INPUT_GRACE:
			finish_roll()
		return
	var axis := 0.0
	if InputMap.has_action("ui_up") and InputMap.has_action("ui_down"):
		axis += Input.get_axis("ui_up", "ui_down")
	if InputMap.has_action("dpad_up") and InputMap.has_action("dpad_down"):
		axis += Input.get_axis("dpad_up", "dpad_down")
	axis = clampf(axis, -1.0, 1.0)
	if absf(axis) > 0.15:
		_scroll_by(int(signf(axis) * MANUAL_SCROLL_SPEED * delta))
		_auto_acc = 0.0
	else:
		_auto_acc += AUTO_SCROLL_SPEED * delta
		var step := int(_auto_acc)
		if step > 0:
			_auto_acc -= float(step)
			_scroll_by(step)
	if _elapsed >= INPUT_GRACE and _scroll.scroll_vertical >= int(limit) - 1:
		finish_roll()


func _scroll_by(px: int) -> void:
	if _scroll == null:
		return
	var limit := int(max_scroll())
	_scroll.scroll_vertical = clampi(_scroll.scroll_vertical + px, 0, limit)


## End the roll now (natural end, skip input or tests) and emit `finished`.
func finish_roll() -> void:
	if _done or not _active:
		return
	_done = true
	_active = false
	_touch_index = -1
	_touch_dist = 0.0
	if _dim_tween != null and _dim_tween.is_valid():
		_dim_tween.kill()
	if _is_modal_pushed():
		UiModal.pop(_root)
	visible = false
	finished.emit()


## Test/automation alias: jump straight to the end of the credits.
func skip_to_end() -> void:
	finish_roll()


func is_rolling() -> bool:
	return _active and not _done


func scroll_offset() -> int:
	return _scroll.scroll_vertical if _scroll != null else 0


## Highest scroll value the roll can reach (content height minus the window).
func max_scroll() -> float:
	if _scroll == null or not is_instance_valid(_scroll):
		return 0.0
	var bar := _scroll.get_v_scroll_bar()
	if bar == null:
		return 0.0
	return maxf(0.0, bar.max_value - bar.page)


func dim_alpha() -> float:
	return _dim.color.a if _dim != null else 0.0


func credits_text() -> String:
	return _source_md


func label_text() -> String:
	return _label.text if _label != null else ""


func root_control() -> Control:
	return _root


func _is_modal_pushed() -> bool:
	return _root != null and is_instance_valid(_root) and UiModal.top() == _root
