class_name UiScale
extends RefCounted
## Shared compact UI scaling. Round 22 shrank the in-game HUD into a lower
## strip; every other menu, overlay and modal follows the same smaller scale
## here. A CanvasLayer's content root stays a normal Control (all existing
## node paths and UiModal roots keep working) but lives under a full-screen
## host and is scaled down uniformly: its logical size grows by 1 / FACTOR so
## anchored controls still fill the screen and input maps through the scale.
## Scene-root menus are scaled the same way by growing their layout size.

const FACTOR := 0.84


## Wrap a CanvasLayer's content Control (anchored full screen) under a scaled
## host. Safe to call once; repeated calls return the existing content.
static func wrap_layer(layer: CanvasLayer, content: Control) -> Control:
	if layer == null or content == null or content.has_meta("ui_scaled"):
		return content
	if not content.is_inside_tree():
		return content
	var host := _make_host(layer)
	if host == null:
		return content
	if content.get_parent() != null:
		content.get_parent().remove_child(content)
	host.add_child(content)
	content.set_meta("ui_scaled", true)
	content.anchor_left = 0.0
	content.anchor_top = 0.0
	content.anchor_right = 0.0
	content.anchor_bottom = 0.0
	content.grow_horizontal = Control.GROW_DIRECTION_END
	content.grow_vertical = Control.GROW_DIRECTION_END
	content.position = Vector2.ZERO
	content.scale = Vector2(FACTOR, FACTOR)
	content.pivot_offset = Vector2.ZERO
	host.resized.connect(func() -> void: _fit_content(content, host))
	if host.is_inside_tree():
		_fit_content.call_deferred(content, host)
	return content


## Wrap every direct CanvasItem child of a CanvasLayer (except excluded nodes)
## under one scaled content Control. Used by overlays that build loose controls
## directly on their layer (cinematic letterbox, loading screen, POTG recap).
static func wrap_layer_children(layer: CanvasLayer, exclude: Array = []) -> Control:
	if layer == null:
		return null
	var host := Control.new()
	host.name = "ScaleContent"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.set_meta("ui_scaled", true)
	layer.add_child(host)
	host.anchor_left = 0.0
	host.anchor_top = 0.0
	host.anchor_right = 0.0
	host.anchor_bottom = 0.0
	host.grow_horizontal = Control.GROW_DIRECTION_END
	host.grow_vertical = Control.GROW_DIRECTION_END
	host.position = Vector2.ZERO
	host.scale = Vector2(FACTOR, FACTOR)
	host.pivot_offset = Vector2.ZERO
	var children: Array[Node] = []
	for child: Node in layer.get_children():
		if child == host or exclude.has(child) or not (child is CanvasItem):
			continue
		children.append(child)
	for child: Node in children:
		layer.remove_child(child)
		host.add_child(child)
	var fit := func() -> void:
		if not is_instance_valid(host):
			return
		var vp := host.get_viewport_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			host.size = vp / FACTOR
			host.position = Vector2.ZERO
	host.resized.connect(fit)
	if host.is_inside_tree():
		var vp := host.get_viewport()
		if vp != null and not vp.size_changed.is_connected(fit):
			vp.size_changed.connect(fit)
		fit.call_deferred()
	return host


## Scale a scene-root Control menu down so it fills the screen with a larger
## logical layout (child anchors keep working). Does nothing when an ancestor
## is already scaled, so sub-menus opened inside the main menu scale once.
static func scale_screen_root(root: Control) -> void:
	if root == null or root.has_meta("ui_scaled") or _has_scaled_ancestor(root):
		return
	root.set_meta("ui_scaled", true)
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 0.0
	root.anchor_bottom = 0.0
	root.grow_horizontal = Control.GROW_DIRECTION_END
	root.grow_vertical = Control.GROW_DIRECTION_END
	root.position = Vector2.ZERO
	root.scale = Vector2(FACTOR, FACTOR)
	root.pivot_offset = Vector2.ZERO
	var fit := func() -> void:
		if not is_instance_valid(root):
			return
		var vp := root.get_viewport_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			root.size = vp / FACTOR
			root.position = Vector2.ZERO
	root.resized.connect(fit)
	if root.is_inside_tree():
		fit.call_deferred()
		var vp := root.get_viewport()
		if vp != null and not vp.size_changed.is_connected(fit):
			vp.size_changed.connect(fit)


## True when node or one of its ancestors already carries the UI scale.
static func is_scaled(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.has_meta("ui_scaled"):
			return true
		cur = cur.get_parent()
	return false


static func _has_scaled_ancestor(root: Control) -> bool:
	var cur := root.get_parent()
	while cur != null:
		if cur.has_meta("ui_scaled"):
			return true
		cur = cur.get_parent()
	return false


static func _make_host(layer: CanvasLayer) -> Control:
	for child: Node in layer.get_children():
		if child.name == "ScaleHost" and child is Control:
			return child as Control
	var host := Control.new()
	host.name = "ScaleHost"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(host)
	layer.move_child(host, 0)
	return host


static func _fit_content(content: Control, host: Control) -> void:
	if content == null or not is_instance_valid(content) or host == null or not is_instance_valid(host):
		return
	var base := host.size
	if base.x <= 1.0 or base.y <= 1.0:
		base = host.get_viewport_rect().size
	if base.x > 1.0 and base.y > 1.0:
		content.size = base / FACTOR
		content.position = Vector2.ZERO
