class_name HeartBar
extends Control
## Draws the player's hearts with simple shapes, so it needs no font glyphs or
## external textures. Compact size for the bottom HUD strip.

var hearts := 5
var max_hearts := 5


func _ready() -> void:
	custom_minimum_size = Vector2(104.0, 20.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_hearts(value: int, maximum: int = 5) -> void:
	max_hearts = maxi(1, maximum)
	hearts = clampi(value, 0, max_hearts)
	queue_redraw()


func _draw() -> void:
	var gap := 2.0
	# Five hearts use 18 px cells; bigger life bars (upgrade cards) shrink the
	# cells so every heart stays inside the compact bar.
	var fit := (size.x - gap * float(maxi(0, max_hearts - 1))) / float(max_hearts)
	var cell := clampf(fit, 7.0, 18.0)
	for i in max_hearts:
		var center := Vector2(i * (cell + gap) + cell * 0.5, size.y * 0.5)
		_draw_heart(center, cell * 0.48, i < hearts)


func _draw_heart(center: Vector2, r: float, full: bool) -> void:
	var color := Color("ef476f") if full else Color(0.16, 0.22, 0.36, 0.65)
	var shade := Color("c92f57") if full else Color(0.11, 0.15, 0.26, 0.65)
	# Lower point of the heart.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-0.98 * r, -0.02 * r),
		center + Vector2(0.98 * r, -0.02 * r),
		center + Vector2(0.0, 0.98 * r),
	]), color)
	# Two rounded lobes.
	draw_circle(center + Vector2(-0.50 * r, -0.20 * r), 0.52 * r, color)
	draw_circle(center + Vector2(0.50 * r, -0.20 * r), 0.52 * r, color)
	# Soft lower shade for depth.
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-0.42 * r, 0.30 * r),
		center + Vector2(0.42 * r, 0.30 * r),
		center + Vector2(0.0, 0.96 * r),
	]), shade)
	if full:
		draw_circle(center + Vector2(-0.48 * r, -0.34 * r), 0.15 * r, Color(1.0, 1.0, 1.0, 0.75))
	draw_arc(center + Vector2(0.0, -0.02 * r), 1.02 * r, 0.0, TAU, 20, Color(0.08, 0.12, 0.24, 0.55), 1.5, true)
