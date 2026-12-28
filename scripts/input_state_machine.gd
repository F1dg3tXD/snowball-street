class_name ButtonDetector
extends RefCounted
## Tap / double-tap / hold detector for one NES-style button.
##
## Rules (timings in seconds, measured with the update() clock):
##   TAP            = press and release within TAP_MAX (0.25 s).
##   DOUBLE-TAP     = a second press within DOUBLE_TAP_WINDOW (0.32 s) of the
##                    first completed tap. It fires immediately on the second
##                    press. The first tap has already fired on its release, so
##                    "first tap acts now, second press does the special move"
##                    works for both A (crouch then jump) and B (throw then fast
##                    or curved throw).
##   HOLD           = the button is still down after HOLD_THRESHOLD (0.28 s).
##                    hold_started fires once while held; hold_ended on release.
##                    A hold never also fires a tap (holding A to run cannot
##                    crouch), and the release after a double-tap press is
##                    swallowed so it cannot start an aim (B) or run (A).
##
## Example: quick B tap => tapped (throw). Second quick B press => double_tapped
## (fast or curved throw), and its release is ignored. Holding B => hold_started
## (enter aim), release => hold_ended (throw aimed ball).

const TAP_MAX := 0.25
const DOUBLE_TAP_WINDOW := 0.32
const HOLD_THRESHOLD := 0.28

signal tapped
signal double_tapped
signal hold_started
signal hold_ended

var _time := 0.0
var _was_down := false
var _down := false
var _press_time := 0.0
var _last_tap_time := -100.0
var _hold_fired := false
var _consume_press := false


## Clear all state (used when gameplay stops or restarts).
func reset() -> void:
	_was_down = false
	_down = false
	_press_time = 0.0
	_last_tap_time = -100.0
	_hold_fired = false
	_consume_press = false


func is_down() -> bool:
	return _down


## Feed the current physical button state once per frame.
func update(down: bool, delta: float) -> void:
	_time += delta
	if down and not _was_down:
		# Rising edge.
		_down = true
		if (_time - _last_tap_time) <= DOUBLE_TAP_WINDOW:
			# Second press close after a tap: double-tap fires right now.
			# Swallow the rest of this press so it cannot become a tap or hold.
			double_tapped.emit()
			_consume_press = true
			_last_tap_time = -100.0
			_hold_fired = false
		else:
			_press_time = _time
			_hold_fired = false
			_consume_press = false
	elif down and _was_down:
		# Still held: promote a long press to a hold once the threshold passes.
		if not _consume_press and not _hold_fired and (_time - _press_time) >= HOLD_THRESHOLD:
			_hold_fired = true
			hold_started.emit()
	elif not down and _was_down:
		# Release edge.
		if _consume_press:
			_consume_press = false
		elif _hold_fired:
			hold_ended.emit()
		elif (_time - _press_time) <= TAP_MAX:
			_last_tap_time = _time
			tapped.emit()
	_was_down = down
	_down = down
