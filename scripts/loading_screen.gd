extends CanvasLayer
## Custom loading screen. Shown by Game.goto_scene() while the target scene is
## loaded on a thread. Draws a rolling snowball, a progress bar, rotating tips
## and the name of what is loading. Keeps itself on top of the scene tree root
## until the new scene is ready and has faded in.

signal load_finished

const TIPS: Array[String] = [
	"Crouch beside a snowbank, car or bin to block snowballs.",
	"Double-tap B to fire a homing snowball. Watch its cooldown gauge.",
	"Hold B to line up a shot. D-pad left/right looks, up/down tilts the aim arc.",
	"While aiming, hold A too to strafe left and right with the D-pad.",
	"Tap A to crouch, double-tap A to jump, hold A to run.",
	"Knock out rival kids in solo modes to make them drop health hearts.",
	"Jumping lets snowballs pass under your feet.",
	"In multiplayer, Select opens the scoreboard.",
]

var _art: LoadingArt
var _fade_nodes: Array[CanvasItem] = []
var _subtitle_label: Label
var _tip_label: Label
var _percent_label: Label
var _tip_index := 0
var _tip_timer := 0.0
var _loading := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	UiScale.wrap_layer_children(self, [_art])


func _label(text: String, font_size: int, color: Color, outline_color: Color, outline: int, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline_color)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build() -> void:
	_art = LoadingArt.new()
	_art.name = "LoadingArt"
	add_child(_art)

	var title := _label("SNOWBALL STREET", 84, Color("ffffff"), Color("17346b"), 18, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 70.0
	title.offset_bottom = 184.0

	var tag := _label("TOP-DOWN SNOWBALL SURVIVAL", 24, Color("ffd166"), Color("17346b"), 6, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(tag)
	tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tag.offset_top = 180.0
	tag.offset_bottom = 216.0

	_subtitle_label = _label("Loading...", 30, Color("f8fbff"), Color("17346b"), 7, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_subtitle_label)
	_subtitle_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_subtitle_label.offset_top = 244.0
	_subtitle_label.offset_bottom = 290.0

	_tip_label = _label("", 21, Color("cfe3ff"), Color("17346b"), 5, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_tip_label)
	_tip_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_tip_label.offset_left = 40.0
	_tip_label.offset_right = -40.0
	_tip_label.offset_top = -152.0
	_tip_label.offset_bottom = -112.0

	_percent_label = _label("0%", 20, Color("fff3c4"), Color("17346b"), 5, HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_percent_label)
	_percent_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_percent_label.offset_left = -140.0
	_percent_label.offset_right = -28.0
	_percent_label.offset_top = -84.0
	_percent_label.offset_bottom = -56.0

	_fade_nodes = [title, tag, _subtitle_label, _tip_label, _percent_label]
	_show_tip()


func _process(delta: float) -> void:
	if not _loading:
		return
	_tip_timer += delta
	if _tip_timer >= 2.6:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_show_tip()


func _show_tip() -> void:
	_tip_label.text = "TIP:  " + TIPS[_tip_index % TIPS.size()]


func set_progress(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	_art.progress = clamped
	_percent_label.text = "%d%%" % int(round(clamped * 100.0))


func _set_tip(tip: String) -> void:
	_tip_label.text = tip


## Load a scene on a thread while this screen is visible. When the scene is
## ready (and min_time seconds have passed) the scene tree switches to it.
func load_scene(path: String, subtitle: String = "", min_time: float = 0.9) -> void:
	_loading = true
	if subtitle != "":
		_subtitle_label.text = subtitle
	_set_tip("TIP:  " + TIPS[_tip_index % TIPS.size()])
	var err := ResourceLoader.load_threaded_request(path, "PackedScene", true)
	if err != OK:
		push_error("LoadingScreen: cannot start loading " + path)
		_loading = false
		load_finished.emit()
		return
	var progress: Array = []
	var elapsed := 0.0
	var loaded := false
	while true:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		elapsed += get_process_delta_time()
		progress.clear()
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		var p := 0.0
		if progress.size() > 0:
			p = float(progress[0])
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			p = 1.0
		set_progress(p)
		if status == ResourceLoader.THREAD_LOAD_LOADED and elapsed >= min_time:
			loaded = true
			break
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("LoadingScreen: failed to load " + path)
			break
	_loading = false
	if not loaded:
		load_finished.emit()
		return
	var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
	set_progress(1.0)
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	if not is_inside_tree():
		return
	# Brief fade-out of the overlay so the scene swap is not a hard cut.
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_art, "modulate:a", 0.0, 0.22)
	for node: CanvasItem in _fade_nodes:
		if is_instance_valid(node):
			tw.tween_property(node, "modulate:a", 0.0, 0.22)
	await tw.finished
	load_finished.emit()
	queue_free()
