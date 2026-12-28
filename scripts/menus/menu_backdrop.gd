class_name MenuBackdrop
extends RefCounted
## Adds a live 3D AI-vs-AI snowball fight behind a menu: a SubViewportContainer
## with its own World3D running MenuBattle, placed as the first child so the
## menu controls draw on top. Returns the container (also named "BattleBackdrop").


static func create(parent: Control, shrink: int = 2) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.name = "BattleBackdrop"
	container.stretch = true
	container.stretch_shrink = shrink
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(container)
	parent.move_child(container, 0)

	var viewport := SubViewport.new()
	viewport.name = "BattleViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.handle_input_locally = false
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)

	var battle := Node3D.new()
	battle.name = "MenuBattle"
	battle.set_script(load("res://scripts/menu_battle.gd"))
	viewport.add_child(battle)
	return container


## Soft gradient that darkens the left part of the screen so menu text stays
## readable over the 3D fight. Added under the menu controls, above the backdrop.
static func add_left_scrim(parent: Control, width_ratio: float = 0.5, alpha: float = 0.88) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.06, 0.16, alpha))
	grad.set_color(1, Color(0.02, 0.06, 0.16, 0.0))
	grad.add_point(0.5, Color(0.02, 0.06, 0.16, alpha * 0.82))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 8
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(1.0, 0.0)
	var scrim := TextureRect.new()
	scrim.name = "LeftScrim"
	scrim.texture = tex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.anchor_left = 0.0
	scrim.anchor_right = width_ratio
	scrim.anchor_top = 0.0
	scrim.anchor_bottom = 1.0
	parent.add_child(scrim)
	parent.move_child(scrim, 1)
	return scrim
