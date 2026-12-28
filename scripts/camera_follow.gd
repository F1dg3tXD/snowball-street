class_name FollowCamera
extends Camera3D
## Top-down chase camera with an over-the-shoulder aim view.
##
## Normally the camera sits above and behind the player. While the solo player
## holds B to aim, it blends into a third-person shoulder view. In that view the
## D-pad acts as a look stick with a speed ramp: left/right turns the yaw and
## up/down tilts the aim pitch (so shots can arc over cover). Holding A as well
## (strafe mode) locks the yaw and the pitch: left/right strafe the kid and
## up/down changes the throw's arc distance instead (handled by Player). A
## fresh hold turns slowly and reaches LOOK_MAX_SPEED after LOOK_RAMP_TIME
## (0.8 s) of holding.
##
## The same shoulder view is used in solo and in multiplayer.

const LOOK_RAMP_TIME := 0.8
const LOOK_MIN_SPEED := 0.9   # rad/s at the start of a hold
const LOOK_MAX_SPEED := 3.6   # rad/s once the ramp is full
const AIM_BLEND_TIME := 0.26
const TOPDOWN_FOV := 48.0
const AIM_FOV := 60.0
const AIM_DISTANCE := 3.5
const AIM_SHOULDER := 0.86
const AIM_HEIGHT := 1.92
const AIM_LOOK_AHEAD := 6.0
const AIM_PITCH_MIN := -0.45   # radians, about -26 degrees (aim down)
const AIM_PITCH_MAX := 1.05    # radians, about 60 degrees (aim up)
const PITCH_SPEED_SCALE := 0.65

var target: Node3D = null
var offset := Vector3(0.0, 16.5, 11.0)
var look_offset := Vector3(0.0, 0.4, -3.5)

var _cam_pos := Vector3.ZERO
var _has_cam_pos := false
var _trauma := 0.0
var _aim_requested := false
var _aim_blend := 0.0
var _aim_yaw := 0.0
var _look_hold := 0.0
var _look_dir := 0.0
var _aim_pitch := 0.0
var _pitch_hold := 0.0
var _pitch_dir := 0.0
var _strafe_active := false


func _ready() -> void:
	current = true
	fov = TOPDOWN_FOV
	near = 0.3
	far = 220.0


## Enable or disable the over-the-shoulder aim view. facing is the direction the
## kid is looking when aiming starts; the shoulder camera swings behind it.
func set_aiming(enabled: bool, facing: Vector3) -> void:
	if enabled == _aim_requested:
		return
	_aim_requested = enabled
	_look_hold = 0.0
	_look_dir = 0.0
	_pitch_hold = 0.0
	_pitch_dir = 0.0
	_aim_pitch = 0.0
	_strafe_active = false
	if enabled:
		var flat := Vector3(facing.x, 0.0, facing.z)
		if flat.length() < 0.01:
			flat = Vector3(0.0, 0.0, -1.0)
		flat = flat.normalized()
		_aim_yaw = atan2(-flat.x, -flat.z)


func is_aiming_view() -> bool:
	return _aim_requested


func get_aim_blend() -> float:
	return _aim_blend


func get_aim_yaw() -> float:
	return _aim_yaw


## Called by Player while B is held: true when A is held too (strafe mode), so
## the D-pad left/right stops turning the camera and moves the kid instead.
func set_strafe_active(active: bool) -> void:
	_strafe_active = active


## Horizontal forward direction of the shoulder camera (yaw only).
func get_aim_forward_flat() -> Vector3:
	return Vector3(-sin(_aim_yaw), 0.0, -cos(_aim_yaw))


## Forward direction of the shoulder camera including the up/down aim pitch.
func get_aim_forward() -> Vector3:
	var flat := get_aim_forward_flat()
	return (flat * cos(_aim_pitch) + Vector3.UP * sin(_aim_pitch)).normalized()


## Aim pitch in radians: positive is up, negative is down.
func get_aim_pitch() -> float:
	return _aim_pitch


## Turn speed for a full up/down stick hold, in rad/s (slower than the yaw).
func get_pitch_look_speed() -> float:
	return lerpf(LOOK_MIN_SPEED, LOOK_MAX_SPEED, clampf(_pitch_hold / LOOK_RAMP_TIME, 0.0, 1.0)) * PITCH_SPEED_SCALE


## Current turn speed for a full-strength stick/D-pad hold, in rad/s.
func get_look_speed() -> float:
	return lerpf(LOOK_MIN_SPEED, LOOK_MAX_SPEED, get_look_ramp())


## 0 at the start of a look hold, 1 once the ramp reaches max turn speed.
func get_look_ramp() -> float:
	return clampf(_look_hold / LOOK_RAMP_TIME, 0.0, 1.0)


func snap_to(focus: Vector3) -> void:
	_cam_pos = focus + offset
	_has_cam_pos = true
	global_position = _cam_pos
	look_at(focus + look_offset, Vector3.UP)


func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _update_aim_look(delta: float) -> void:
	var look := Input.get_action_strength("dpad_right") - Input.get_action_strength("dpad_left")
	if _strafe_active:
		# Left/right strafes the kid while A is held, so only up/down aims.
		look = 0.0
	if absf(look) > 0.25:
		var direction_sign := signf(look)
		if direction_sign != _look_dir:
			# New hold or reversed direction: the speed ramp starts again.
			_look_dir = direction_sign
			_look_hold = 0.0
		_look_hold = minf(_look_hold + delta * absf(look), LOOK_RAMP_TIME)
		_aim_yaw -= look * get_look_speed() * delta
	else:
		_look_dir = 0.0
		_look_hold = maxf(0.0, _look_hold - delta * 2.5)
	# Keep the yaw bounded so the value cannot grow forever in a long session.
	if _aim_yaw > TAU or _aim_yaw < -TAU:
		_aim_yaw = wrapf(_aim_yaw, -PI, PI)
	# Up/down: D-pad up raises the aim (and the shot arc), D-pad down lowers it.
	# In strafe mode (A held too) up/down changes the throw distance instead, so
	# the camera pitch stays put.
	var look_y := 0.0
	if not _strafe_active:
		look_y = Input.get_action_strength("dpad_up") - Input.get_action_strength("dpad_down")
	if absf(look_y) > 0.25:
		var pitch_sign := signf(look_y)
		if pitch_sign != _pitch_dir:
			_pitch_dir = pitch_sign
			_pitch_hold = 0.0
		_pitch_hold = minf(_pitch_hold + delta * absf(look_y), LOOK_RAMP_TIME)
		_aim_pitch = clampf(_aim_pitch + look_y * get_pitch_look_speed() * delta, AIM_PITCH_MIN, AIM_PITCH_MAX)
	else:
		_pitch_dir = 0.0
		_pitch_hold = maxf(0.0, _pitch_hold - delta * 2.5)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var focus := target.global_position
	var desired := focus + offset
	if not _has_cam_pos:
		_cam_pos = desired
		_has_cam_pos = true
	else:
		_cam_pos = _cam_pos.lerp(desired, 1.0 - exp(-6.0 * delta))

	if _aim_requested:
		_update_aim_look(delta)
	_aim_blend = move_toward(_aim_blend, 1.0 if _aim_requested else 0.0, delta / AIM_BLEND_TIME)
	var blend := _aim_blend * _aim_blend * (3.0 - 2.0 * _aim_blend)

	var shake_offset := Vector3.ZERO
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - delta * 1.9)
		var amount := _trauma * _trauma
		shake_offset = Vector3(
			randf_range(-1.0, 1.0) * 0.55,
			randf_range(-1.0, 1.0) * 0.2,
			randf_range(-1.0, 1.0) * 0.55
		) * amount

	var cam_pos := _cam_pos
	var look_target := focus + look_offset
	if blend > 0.0001:
		var flat_forward := get_aim_forward_flat()
		var right := flat_forward.cross(Vector3.UP)
		var pivot := focus + Vector3(0.0, 1.45, 0.0)
		var shoulder_pos := pivot - flat_forward * AIM_DISTANCE + right * AIM_SHOULDER + Vector3(0.0, AIM_HEIGHT - 1.45, 0.0)
		shoulder_pos.y = maxf(shoulder_pos.y, 0.75)
		# The look target follows the tilted aim direction, so aiming up lifts
		# the view and aiming down drops it.
		var aim_forward := get_aim_forward()
		var shoulder_look := pivot + aim_forward * AIM_LOOK_AHEAD + right * 0.32 + Vector3(0.0, -0.32, 0.0)
		cam_pos = cam_pos.lerp(shoulder_pos, blend)
		look_target = look_target.lerp(shoulder_look, blend)

	global_position = cam_pos + shake_offset
	if (look_target - global_position).length_squared() > 0.0001:
		look_at(look_target, Vector3.UP)
	fov = lerpf(TOPDOWN_FOV, AIM_FOV, blend)
