class_name CinematicOverlay
extends CanvasLayer
## Letterbox bars, title and the Start-skip hint used by Story Mode and the
## solo Santa Hunt cinematics. The overlay is a CanvasLayer so it stays above
## the HUD while the game tree is paused for the Dialogue Manager balloon.

var _top: ColorRect
var _bottom: ColorRect
var _title: Label
var _hint: RichTextLabel
var _tween: Tween
var _icons: Node
var _showing := false


func _init() -> void:
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "CinematicOverlay"
	_build()


func _ready() -> void:
	_icons = get_tree().root.get_node_or_null("InputIcons")
	if _icons != null and _icons.has_signal("icons_changed") and not _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.connect(_refresh_hint)
	_refresh_hint()
	UiScale.wrap_layer_children(self)


func _exit_tree() -> void:
	if _icons != null and is_instance_valid(_icons) and _icons.has_signal("icons_changed") and _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.disconnect(_refresh_hint)


func _build() -> void:
	_top = ColorRect.new()
	_top.name = "LetterboxTop"
	_top.color = Color(0.02, 0.04, 0.10, 1.0)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	_top.anchor_left = 0.0
	_top.anchor_right = 1.0
	_top.anchor_top = 0.0
	_top.anchor_bottom = 0.0
	_top.offset_top = 0.0
	_top.offset_bottom = 0.0

	_bottom = ColorRect.new()
	_bottom.name = "LetterboxBottom"
	_bottom.color = Color(0.02, 0.04, 0.10, 1.0)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)
	_bottom.anchor_left = 0.0
	_bottom.anchor_right = 1.0
	_bottom.anchor_top = 1.0
	_bottom.anchor_bottom = 1.0
	_bottom.offset_top = 0.0
	_bottom.offset_bottom = 0.0

	_title = MenuStyle.label("", 32, MenuStyle.SUNNY, MenuStyle.NAVY, 8, HORIZONTAL_ALIGNMENT_CENTER)
	_title.name = "CinematicTitle"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.anchor_top = 0.0
	_title.anchor_bottom = 0.0
	_title.offset_top = 16.0
	_title.offset_bottom = 62.0
	_title.visible = false

	_hint = RichTextLabel.new()
	_hint.name = "CinematicHint"
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.add_theme_font_size_override("normal_font_size", 18)
	_hint.add_theme_color_override("default_color", MenuStyle.ICE)
	add_child(_hint)
	_hint.anchor_left = 1.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -340.0
	_hint.offset_right = -28.0
	_hint.offset_top = -62.0
	_hint.offset_bottom = -26.0
	_hint.visible = false

	visible = false
	_refresh_hint()


func _refresh_hint() -> void:
	if _hint != null:
		_hint.text = "[right]" + InputIconText.process("[input_start] Skip cinematic", 18) + "[/right]"


## Bring the letterbox bars and title in.
func show_title(title: String) -> void:
	_showing = true
	visible = true
	_title.text = title
	_title.visible = true
	_title.modulate.a = 0.0
	_hint.visible = true
	_hint.modulate.a = 0.0
	_refresh_hint()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_top, "offset_bottom", 76.0, 0.35)
	_tween.tween_property(_bottom, "offset_top", -76.0, 0.35)
	_tween.tween_property(_title, "modulate:a", 1.0, 0.35)
	_tween.tween_property(_hint, "modulate:a", 1.0, 0.35)


## Hide the bars, title and hint at once.
func hide_now() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_showing = false
	visible = false
	_top.offset_bottom = 0.0
	_bottom.offset_top = 0.0
	_title.visible = false
	_hint.visible = false


## True while the letterbox bars and cinematic title are on screen.
func is_showing() -> bool:
	return _showing and visible


func title_text() -> String:
	return _title.text if _title != null else ""


func hint_text() -> String:
	return _hint.text if _hint != null else ""
