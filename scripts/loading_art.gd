class_name LoadingArt
extends Control
## Custom-drawn backdrop for the loading screen: night-blue sky, snowy hills,
## drifting snowflakes, a rolling snowball and a progress bar. No image assets.

var progress := 0.0
var time := 0.0

var _flakes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 20261227
	for i in 80:
		_flakes.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"s": _rng.randf_range(0.004, 0.012),
			"v": _rng.randf_range(0.05, 0.16),
			"p": _rng.randf_range(0.0, TAU),
		})


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return

	# Sky gradient in bands.
	var sky_top := Color("12224f")
	var sky_bottom := Color("3f6fc4")
	for i in 16:
		var t0 := float(i) / 16.0
		var t1 := float(i + 1) / 16.0
		draw_rect(Rect2(0.0, h * t0, w, h * (t1 - t0) + 1.0), sky_top.lerp(sky_bottom, t0))

	# Moon and distant hills.
	var moon_center := Vector2(w * 0.90, h * 0.40)
	draw_circle(moon_center, h * 0.085, Color(1.0, 0.96, 0.82, 0.16))
	draw_circle(moon_center, h * 0.062, Color("fff3c4"))
	_draw_hill(w, h, 0.64, Color("2c4a8c"), 0.0)
	_draw_hill(w, h, 0.76, Color("dbe9fb"), 0.8)

	# Snow ground.
	draw_rect(Rect2(0.0, h * 0.82, w, h * 0.18), Color("eef6ff"))
	draw_rect(Rect2(0.0, h * 0.82, w, 4.0), Color("ffffff"))

	# Falling snowflakes.
	for flake_variant: Variant in _flakes:
		var flake: Dictionary = flake_variant
		var fy := fposmod(float(flake["y"]) + time * float(flake["v"]), 1.0)
		var fx := fposmod(float(flake["x"]) + sin(time * 0.8 + float(flake["p"])) * 0.012, 1.0)
		var radius := float(flake["s"]) * w
		draw_circle(Vector2(fx * w, fy * h * 0.86), radius, Color(1.0, 1.0, 1.0, 0.85))

	# Rolling snowball that travels across the hill as loading progresses.
	var ball_r := h * 0.07
	var travel := clampf(progress, 0.0, 1.0)
	var bump := absf(sin(time * 9.0)) * h * 0.008 * (1.0 - travel * 0.6)
	var bx := w * (0.16 + 0.68 * travel)
	var by := h * 0.845 - ball_r * 0.86 - bump
	for i in 7:
		var tx := bx - ball_r * (1.55 + float(i) * 0.55)
		var tr := ball_r * (0.32 - float(i) * 0.036)
		if tr > 0.0:
			draw_circle(Vector2(tx, h * 0.848 - tr * 0.35), tr, Color(0.72, 0.84, 0.97, 0.55 - float(i) * 0.06))
	draw_circle(Vector2(bx, by), ball_r + 5.0, Color("17346b"))
	draw_circle(Vector2(bx + ball_r * 0.1, by - ball_r * 0.1), ball_r, Color("f8fbff"))
	draw_circle(Vector2(bx - ball_r * 0.3, by + ball_r * 0.28), ball_r * 0.35, Color("d7e6f7"))
	draw_circle(Vector2(bx + ball_r * 0.34, by - ball_r * 0.3), ball_r * 0.22, Color("e3effb"))

	# Progress bar.
	var bar_w := minf(w * 0.5, 640.0)
	var bar_h := h * 0.032
	var bar_x := (w - bar_w) * 0.5
	var bar_y := h * 0.895
	draw_style_box(_round_box(Color(0.05, 0.11, 0.26, 0.86), Color(0.62, 0.85, 1.0, 0.85), 3, bar_h * 0.5), Rect2(bar_x - 5.0, bar_y - 5.0, bar_w + 10.0, bar_h + 10.0))
	var fill_w := maxf(bar_h, bar_w * clampf(progress, 0.0, 1.0))
	draw_style_box(_round_box(Color("ffd166"), Color("fff3c4"), 2, bar_h * 0.5), Rect2(bar_x, bar_y, fill_w, bar_h))
	draw_circle(Vector2(bar_x + fill_w, bar_y + bar_h * 0.5), bar_h * 0.85, Color("17346b"))
	draw_circle(Vector2(bar_x + fill_w, bar_y + bar_h * 0.5), bar_h * 0.62, Color("f8fbff"))


func _draw_hill(w: float, h: float, base_y: float, color: Color, phase: float) -> void:
	var points := PackedVector2Array()
	points.append(Vector2(0.0, h))
	for i in 33:
		var u := float(i) / 32.0
		var x := u * w
		var y := h * base_y - sin(u * PI * 2.2 + phase) * h * 0.035 - cos(u * 5.1 + phase * 2.0) * h * 0.018
		points.append(Vector2(x, y))
	points.append(Vector2(w, h))
	draw_colored_polygon(points, color)


func _round_box(bg: Color, border: Color, border_w: int, radius: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(int(radius))
	return sb
