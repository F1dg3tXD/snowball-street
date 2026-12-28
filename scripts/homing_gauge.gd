class_name HomingGauge
extends Control
## Circular cooldown gauge for the homing snowball. The ring fills as the
## cooldown recovers and pulses gold when the shot is ready.

var cooldown := 0.0
var total := 6.0
var denied := 0.0

var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(78.0, 78.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_cooldown(value: float, total_time: float) -> void:
	cooldown = maxf(0.0, value)
	total = maxf(0.01, total_time)


func flash_denied() -> void:
	denied = 0.45


func _process(delta: float) -> void:
	_t += delta
	if denied > 0.0:
		denied = maxf(0.0, denied - delta)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 5.0
	var ready := cooldown <= 0.0

	# Back plate and thin outline ring.
	draw_circle(center, radius, Color(0.04, 0.09, 0.22, 0.94))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.62, 0.85, 1.0, 0.5), 2.0, true)

	# Cooldown ring: fraction of the cooldown that has recovered.
	var frac := 1.0 if ready else clampf(1.0 - cooldown / total, 0.0, 1.0)
	var ring_color := Color("8b6cf6") if ready else Color("5d7bb0")
	if denied > 0.0:
		ring_color = Color("ff5d73")
	elif ready:
		var pulse := 0.72 + 0.28 * sin(_t * 6.0)
		ring_color = Color(1.0, 0.72, 0.20).lerp(Color(1.0, 0.93, 0.60), pulse)
	var ring_radius := radius - 4.0
	if frac > 0.001:
		draw_arc(center, ring_radius, -PI * 0.5, -PI * 0.5 + TAU * frac, 48, ring_color, 7.0, true)

	# Snowball icon with a crosshair (target-lock look when ready).
	draw_circle(center, 19.5, Color("17346b") if ready else Color("132a55"))
	draw_circle(center, 15.5, Color("f6f0ff") if ready else Color("b9c6e0"))
	var cross_color := Color("4c1d95") if ready else Color("5a6f9e")
	if denied > 0.0:
		cross_color = Color("ff8fa3")
	draw_line(center + Vector2(-24.0, 0.0), center + Vector2(-8.0, 0.0), cross_color, 3.0, true)
	draw_line(center + Vector2(8.0, 0.0), center + Vector2(24.0, 0.0), cross_color, 3.0, true)
	draw_line(center + Vector2(0.0, -24.0), center + Vector2(0.0, -8.0), cross_color, 3.0, true)
	draw_line(center + Vector2(0.0, 8.0), center + Vector2(0.0, 24.0), cross_color, 3.0, true)
