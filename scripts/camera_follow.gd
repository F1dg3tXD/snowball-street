class_name FollowCamera
extends Camera3D
## Top-down chase camera with an over-the-shoulder aim view and cinematic
## dialogue/cutscene punch-ins, driven by the Phantom Camera plugin by Marcus
## Skov (Cinemachine-style PhantomCamera3D nodes under a PhantomCameraHost).
##
## Phantom Camera rig (children of this camera, built at runtime):
##   - "ChasePhantomCamera" (priority CHASE_PRIORITY): top-down follow camera
##     that tracks the player with offset/look_offset and smooth damping.
##   - "AimPhantomCamera" (priority AIM_PRIORITY while B is held): the
##     over-the-shoulder view. In that view the D-pad acts as a look stick with
##     a speed ramp: left/right turns the yaw and up/down tilts the aim pitch.
##     Holding A as well (strafe mode) locks the yaw and the pitch: left/right
##     strafe the kid and up/down changes the throw's arc distance instead
##     (handled by Player). A fresh hold turns slowly and reaches
##     LOOK_MAX_SPEED after LOOK_RAMP_TIME (0.8 s) of holding.
##   - "ShotPhantomCamera" (priority SHOT_PRIORITY while a shot is active): a
##     close-up/two-shot camera that punches in on the characters during
##     dialogue balloons and letterboxed cutscenes. It tweens from the gameplay
##     camera and tweens back when the shot ends.
##
## The same shoulder view is used in solo and in multiplayer.
##
## The PhantomCameraHost drives this Camera3D's transform and FOV. If the
## Phantom Camera autoload is missing (for example in a bare SceneTree
## script), the camera falls back to computing the same gameplay views
## directly, so all public fields and methods keep working either way.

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

## Phantom Camera priorities. The highest visible priority becomes active.
const CHASE_PRIORITY := 10
const AIM_PRIORITY := 20
const SHOT_PRIORITY := 50
## Smoothing time for the chase PhantomCamera3D (seconds).
const CHASE_DAMPING := 0.22
## Dialogue/cutscene punch-in defaults.
const SHOT_TWEEN_TIME := 0.35
const SHOT_FOV := 44.0
const SHOT_WIDE_FOV := 52.0
const SHOT_HEIGHT := 1.2
const SHOT_DISTANCE := 3.5
const SHOT_CLOSE_DISTANCE := 2.6
const SHOT_WIDE_DISTANCE := 5.2
const SHOT_LOOK_HEIGHT := 1.2

var target: Node3D = null:
	set(value):
		target = value
		_bind_target()

var offset := Vector3(0.0, 16.5, 11.0):
	set(value):
		offset = value
		if _pcam_chase != null:
			_pcam_chase.follow_offset = value

var look_offset := Vector3(0.0, 0.4, -3.5):
	set(value):
		look_offset = value
		if _pcam_chase != null:
			_pcam_chase.look_at_offset = value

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

## Phantom Camera nodes (null until the rig is built or without the addon).
var _phantom_checked := false
var _rig: Node3D = null
var _host: PhantomCameraHost = null
var _pcam_chase: PhantomCamera3D = null
var _pcam_aim: PhantomCamera3D = null
var _pcam_shot: PhantomCamera3D = null
var _shake_post: Node = null
var _shake_offset := Vector3.ZERO

## Active cinematic/dialogue shot ("" = gameplay camera).
var _shot_kind := ""
var _shot_focus: Node3D = null
var _shot_second: Node3D = null
var _shot_style := "two_shot"
var _shot_base_fov := SHOT_FOV
var _shot_options: Dictionary = {}


func _ready() -> void:
	current = true
	fov = TOPDOWN_FOV
	near = 0.3
	far = 220.0
	_ensure_rig()
	_bind_target()


func _exit_tree() -> void:
	_pcam_chase = null
	_pcam_aim = null
	_pcam_shot = null
	_host = null
	_rig = null
	_shake_post = null


# -- Phantom Camera rig ---------------------------------------------------------

## True when the Phantom Camera manager autoload is present in the tree.
func _phantom_available() -> bool:
	if not is_inside_tree():
		return false
	if not Engine.has_singleton("PhantomCameraManager"):
		return false
	return get_tree().root.get_node_or_null("PhantomCameraManager") != null


static func _make_tween(duration: float) -> PhantomCameraTween:
	var tw := PhantomCameraTween.new()
	tw.duration = maxf(0.0, duration)
	tw.transition = PhantomCameraTween.TransitionType.SINE
	tw.ease = PhantomCameraTween.EaseType.EASE_IN_OUT
	return tw


## Build the PhantomCameraHost, the three PhantomCamera3D nodes and the
## post-camera shake applier once. Returns true when the rig is available.
func _ensure_rig() -> bool:
	if _rig != null and is_instance_valid(_rig):
		return true
	if not is_inside_tree():
		return false
	if _phantom_checked:
		return false
	_phantom_checked = true
	if not _phantom_available():
		return false
	# The Phantom camera nodes live under a top-level rig so the host moving
	# this camera never moves the cameras themselves.
	_rig = Node3D.new()
	_rig.name = "PhantomCameraRig"
	_rig.top_level = true
	_rig.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_rig)
	# The host must be a child of the Camera3D it drives.
	_host = PhantomCameraHost.new()
	_host.name = "PhantomCameraHost"
	_host.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_host)

	# 1) Top-down chase camera: follows the player target and looks at it.
	_pcam_chase = PhantomCamera3D.new()
	_pcam_chase.name = "ChasePhantomCamera"
	_pcam_chase.priority = CHASE_PRIORITY
	_pcam_chase.host_layers = 1
	_pcam_chase.follow_mode = PhantomCamera3D.FollowMode.SIMPLE
	_pcam_chase.look_at_mode = PhantomCamera3D.LookAtMode.SIMPLE
	_pcam_chase.follow_offset = offset
	_pcam_chase.look_at_offset = look_offset
	_pcam_chase.follow_damping = true
	_pcam_chase.follow_damping_value = Vector3(CHASE_DAMPING, CHASE_DAMPING, CHASE_DAMPING)
	_pcam_chase.look_at_damping = false
	_pcam_chase.tween_on_load = false
	_pcam_chase.tween_resource = _make_tween(AIM_BLEND_TIME)
	_pcam_chase.fov = TOPDOWN_FOV
	_pcam_chase.near = 0.3
	_pcam_chase.far = 220.0
	_rig.add_child(_pcam_chase)

	# 2) Over-the-shoulder aim camera: posed by _aim_pose() each frame, only
	# active while B is held (priority raised in set_aiming()).
	_pcam_aim = PhantomCamera3D.new()
	_pcam_aim.name = "AimPhantomCamera"
	_pcam_aim.host_layers = 1
	_pcam_aim.follow_mode = PhantomCamera3D.FollowMode.NONE
	_pcam_aim.look_at_mode = PhantomCamera3D.LookAtMode.NONE
	_pcam_aim.tween_on_load = false
	_pcam_aim.tween_resource = _make_tween(AIM_BLEND_TIME)
	_pcam_aim.fov = AIM_FOV
	_pcam_aim.near = 0.3
	_pcam_aim.far = 220.0
	_rig.add_child(_pcam_aim)

	# 3) Dialogue / cutscene shot camera: posed by _apply_shot_pose().
	_pcam_shot = PhantomCamera3D.new()
	_pcam_shot.name = "ShotPhantomCamera"
	_pcam_shot.host_layers = 1
	_pcam_shot.follow_mode = PhantomCamera3D.FollowMode.NONE
	_pcam_shot.look_at_mode = PhantomCamera3D.LookAtMode.NONE
	_pcam_shot.tween_on_load = false
	_pcam_shot.tween_resource = _make_tween(SHOT_TWEEN_TIME)
	_pcam_shot.fov = SHOT_FOV
	_pcam_shot.near = 0.3
	_pcam_shot.far = 220.0
	_rig.add_child(_pcam_shot)

	# 4) Shake applier: runs after PhantomCameraHost (process_priority 300) so
	# camera shake offsets are not overwritten by the host each frame.
	var post := _ShakePost.new()
	post.name = "CameraShakePost"
	post.camera = self
	post.process_priority = 400
	add_child(post)
	_shake_post = post

	# 5) Shot pose updater: story cutscenes pause the tree for the Dialogue
	# Manager balloon while this camera is pausable, so the shot camera must
	# keep tracking its actors (Santa, his ragdoll, the kid) from an always-on
	# node that runs before PhantomCameraHost.
	var updater := _ShotUpdater.new()
	updater.name = "CameraShotUpdater"
	updater.camera = self
	updater.process_mode = Node.PROCESS_MODE_ALWAYS
	updater.process_priority = -20
	add_child(updater)

	_bind_target()
	if _has_aim_target():
		_apply_aim_pose()
	if _shot_kind != "":
		_apply_shot_pose()
	if _aim_requested and _pcam_aim != null:
		_pcam_aim.priority = AIM_PRIORITY
	return true


func _bind_target() -> void:
	if _pcam_chase == null:
		return
	var t: Node3D = target if is_instance_valid(target) else null
	if _pcam_chase.follow_target != t:
		_pcam_chase.follow_target = t
	if _pcam_chase.look_at_target != t:
		_pcam_chase.look_at_target = t


## True once the PhantomCameraHost is registered and has an active PCam.
func _phantom_rig_active() -> bool:
	if _host == null or not is_instance_valid(_host):
		return false
	return _host.get_active_pcam() != null


func is_phantom_driven() -> bool:
	return _phantom_rig_active()


func host_node() -> PhantomCameraHost:
	return _host


func chase_pcam() -> PhantomCamera3D:
	return _pcam_chase


func aim_pcam() -> PhantomCamera3D:
	return _pcam_aim


func shot_pcam() -> PhantomCamera3D:
	return _pcam_shot


func active_pcam() -> PhantomCamera3D:
	if _host == null or not is_instance_valid(_host):
		return null
	return _host.get_active_pcam() as PhantomCamera3D


func _has_aim_target() -> bool:
	return target != null and is_instance_valid(target)


## Called by the CameraShakePost child after PhantomCameraHost has driven the
## camera this frame. Adds the shake offset on top of the Phantom camera pose.
func apply_post_shake(_delta: float) -> void:
	if not _phantom_rig_active():
		return
	if _shake_offset != Vector3.ZERO:
		global_position += _shake_offset


# -- Public gameplay API (unchanged) -------------------------------------------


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
	_ensure_rig()
	if _pcam_aim != null and is_instance_valid(_pcam_aim):
		var want := AIM_PRIORITY if enabled else 0
		if _pcam_aim.priority != want:
			_pcam_aim.priority = want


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


## Jump the camera straight onto `focus` (snaps the chase PhantomCamera too).
func snap_to(focus: Vector3) -> void:
	_cam_pos = focus + offset
	_has_cam_pos = true
	if not _ensure_rig() or _pcam_chase == null or not is_instance_valid(_pcam_chase) or target == null or not is_instance_valid(target):
		global_position = _cam_pos
		if (focus + look_offset - global_position).length_squared() > 0.0001:
			look_at(focus + look_offset, Vector3.UP)
		return
	# Let the chase PhantomCamera evaluate its follow/look-at targets once
	# without damping so it lands exactly on the snapped pose, then restore
	# normal damping for the following frames.
	var keep_damping := _pcam_chase.follow_damping
	_pcam_chase.follow_damping = false
	# Clear the stored damping velocity and lookahead first: without this the
	# chase camera keeps its old speed after a teleport and drifts away from
	# the snapped pose over the next frames.
	_pcam_chase.teleport_position()
	_pcam_chase.process_logic(0.0)
	_pcam_chase.follow_damping = keep_damping
	var out := _pcam_chase.get_transform_output()
	var active := active_pcam()
	if active == null or active == _pcam_chase:
		global_transform = out
		if active == _pcam_chase and Engine.has_singleton("PhantomCameraManager"):
			Engine.get_singleton("PhantomCameraManager").emit_signal("pcam_teleport", _pcam_chase)


func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## Remaining shake trauma (0..1).
func shake_amount() -> float:
	return _trauma


# -- Dialogue / cutscene punch-in API ------------------------------------------


## Punch in on the speaker (and an optional listener) for a dialogue balloon.
## Returns true when the shot camera was activated.
func begin_dialogue_shot(speaker: Node3D, listener: Node3D = null, options: Dictionary = {}) -> bool:
	return _begin_shot("dialogue", speaker, listener, options)


## Leave the dialogue punch-in and tween back to the gameplay camera.
func end_dialogue_shot() -> void:
	if _shot_kind == "dialogue":
		_end_shot()


## Punch in for a letterboxed cinematic. `style` is "two_shot", "close_up" or
## "wide". `second` is the other character in a two shot (optional).
func begin_cinematic_shot(focus: Node3D, second: Node3D = null, style: String = "two_shot", options: Dictionary = {}) -> bool:
	var opts := options.duplicate()
	if not opts.has("style"):
		opts["style"] = style
	return _begin_shot("cinematic", focus, second, opts)


## Leave the cinematic shot and tween back to the gameplay camera.
func end_cinematic_shot() -> void:
	if _shot_kind == "cinematic":
		_end_shot()


## Quick alias: punch in on `actor` (with optional `target` as the other
## character) over `duration` seconds. Ends with end_dialogue_shot() or
## end_shot().
func punch_in(actor: Node3D, target_node: Node3D = null, duration: float = SHOT_TWEEN_TIME) -> bool:
	return _begin_shot("dialogue", actor, target_node, {"duration": duration})


## End whichever shot is active.
func end_shot() -> void:
	_end_shot()


func is_dialogue_shot_active() -> bool:
	return _shot_kind == "dialogue"


func is_cinematic_shot_active() -> bool:
	return _shot_kind == "cinematic"


func is_shot_active() -> bool:
	return _shot_kind != ""


func shot_focus() -> Node3D:
	return _shot_focus


func shot_second() -> Node3D:
	return _shot_second


func shot_style() -> String:
	return _shot_style


## World position and look-at point of the shot camera for the current shot
## (empty when no shot is active). Used by tests and debug tools.
func shot_pose() -> Dictionary:
	return _shot_pose()


## Recompute the active shot camera pose from the live actor positions. Runs
## every frame from CameraShotUpdater (PROCESS_MODE_ALWAYS), so a paused
## story cutscene still tracks Santa and the kid.
func apply_shot_update() -> void:
	if _shot_kind == "" or _shot_focus == null or not is_instance_valid(_shot_focus):
		return
	if _pcam_shot == null or not is_instance_valid(_pcam_shot):
		_ensure_rig()
	_apply_shot_pose()


func _begin_shot(kind: String, focus: Node3D, second: Node3D, options: Dictionary) -> bool:
	if focus == null or not is_instance_valid(focus):
		return false
	_shot_kind = kind
	_shot_focus = focus
	_shot_second = second if second != null and is_instance_valid(second) else null
	_shot_options = options.duplicate()
	_shot_style = str(options.get("style", "two_shot"))
	if _shot_second == null and _shot_style == "two_shot":
		_shot_style = "close_up"
	_ensure_rig()
	if _pcam_shot == null or not is_instance_valid(_pcam_shot):
		return false
	var dur := maxf(0.0, float(options.get("duration", SHOT_TWEEN_TIME)))
	var tw := _pcam_shot.tween_resource
	if tw != null:
		tw.duration = dur
	_shot_base_fov = clampf(float(options.get("fov", _shot_fov_for(_shot_style))), 20.0, 100.0)
	_pcam_shot.fov = _shot_base_fov
	_pcam_shot.near = 0.3
	_pcam_shot.far = 220.0
	_apply_shot_pose()
	if _pcam_shot.priority != SHOT_PRIORITY:
		_pcam_shot.priority = SHOT_PRIORITY
	return true


func _end_shot() -> void:
	_shot_kind = ""
	_shot_focus = null
	_shot_second = null
	_shot_options = {}
	_shot_base_fov = SHOT_FOV
	if _pcam_shot != null and is_instance_valid(_pcam_shot) and _pcam_shot.priority != 0:
		_pcam_shot.priority = 0


func _shot_fov_for(style: String) -> float:
	match style:
		"wide":
			return SHOT_WIDE_FOV
		"two_shot":
			return SHOT_FOV
	return SHOT_FOV


func _actor_anchor(actor: Node3D) -> Vector3:
	if actor == null or not is_instance_valid(actor):
		return Vector3.ZERO
	# Actors can give their own chest/floor framing point (Santa stands taller
	# than a kid and follows his ragdoll hip once knocked out).
	if actor.has_method("camera_focus_position"):
		var focus_value: Variant = actor.call("camera_focus_position")
		if focus_value is Vector3:
			return focus_value as Vector3
	return actor.global_position + Vector3(0.0, SHOT_HEIGHT, 0.0)


## Flat unit facing of an actor that exposes forward_direction(). Empty for
## plain nodes (tests, markers), which keep the old camera-side framing.
func _actor_forward(actor: Node3D) -> Vector3:
	if actor == null or not is_instance_valid(actor) or not actor.has_method("forward_direction"):
		return Vector3.ZERO
	var value: Variant = actor.call("forward_direction")
	if not (value is Vector3):
		return Vector3.ZERO
	var flat := value as Vector3
	flat.y = 0.0
	return flat.normalized() if flat.length() > 0.05 else Vector3.ZERO


## Compute camera placement for the active shot: a close-up on a single actor
## or a two shot from the side that keeps the current screen direction.
func _shot_pose() -> Dictionary:
	if _shot_focus == null or not is_instance_valid(_shot_focus):
		return {}
	var style := _shot_style
	var a_focus := _actor_anchor(_shot_focus)
	var floor_y := _shot_focus.global_position.y
	var has_b := _shot_second != null and is_instance_valid(_shot_second)
	if style == "close_up" or not has_b:
		var away := global_position - a_focus
		away.y = 0.0
		var facing := _actor_forward(_shot_focus)
		var dir := Vector3.ZERO
		if facing.length() > 0.05:
			# Stand in front of the character so the shot shows the face, not
			# the back of the head.
			dir = facing
		elif away.length() >= 0.05:
			dir = away.normalized()
		else:
			dir = Vector3(0.0, 0.0, 1.0)
		var side_from := away if away.length() >= 0.05 else -dir
		var side := side_from.normalized().cross(Vector3.UP).normalized()
		var dist := float(_shot_options.get("distance", SHOT_CLOSE_DISTANCE if style == "close_up" else SHOT_DISTANCE))
		var height := float(_shot_options.get("height", 1.45 if style == "close_up" else 1.7))
		var pos := a_focus + dir * dist + side * 0.85
		pos.y = floor_y + height
		return {"pos": pos, "look": a_focus}
	var b_focus := _actor_anchor(_shot_second)
	var mid := (a_focus + b_focus) * 0.5
	var axis := b_focus - a_focus
	axis.y = 0.0
	var sep := axis.length()
	if sep < 0.2:
		axis = Vector3(0.0, 0.0, 1.0)
		sep = 0.2
	axis = axis.normalized()
	var side2 := axis.cross(Vector3.UP).normalized()
	var cam_side := global_position - mid
	cam_side.y = 0.0
	if side2.dot(cam_side) < 0.0:
		side2 = -side2
	var wide := style == "wide"
	var base_dist2 := float(_shot_options.get("distance", SHOT_WIDE_DISTANCE if wide else SHOT_DISTANCE))
	# Pull back a little when the actors stand far apart (the kid triggers the
	# hideout confrontation up to 14 m from Santa) but stay close to the
	# midpoint so the camera never backs through a room wall; the rest of the
	# framing comes from widening the FOV below.
	var dist2 := maxf(base_dist2, sep * 0.5 + 1.5)
	var height2 := float(_shot_options.get("height", 2.4 if wide else 1.75))
	var pos2 := mid + side2 * dist2
	# If the focus character faces the other one, slide the camera a little
	# toward that facing side: a front-quarter two-shot instead of a flat
	# profile. The slide stays inside the gap between them, so both actors
	# still face the camera side.
	var focus_fwd := _actor_forward(_shot_focus)
	var bias := 0.0
	if focus_fwd.length() > 0.05:
		var along := focus_fwd.dot(axis)
		if absf(along) > 0.3:
			bias = minf(dist2 * 0.25, sep * 0.2)
			pos2 += axis * (signf(along) * bias)
	pos2.y = floor_y + height2
	var look2 := mid + Vector3(0.0, SHOT_LOOK_HEIGHT - SHOT_HEIGHT, 0.0)
	# Widen the vertical FOV just enough to keep both actors (plus some body
	# margin) inside the horizontal field of view for the current aspect ratio.
	var aspect := 16.0 / 9.0
	if is_inside_tree():
		var vp_size := get_viewport().get_visible_rect().size
		if vp_size.y > 1.0:
			aspect = clampf(vp_size.x / vp_size.y, 0.75, 3.5)
	var lateral := sep * 0.5 + bias + 1.0
	var half_h := atan(lateral / maxf(dist2, 0.1))
	var need_v := rad_to_deg(2.0 * atan(tan(half_h) / aspect))
	var fov2 := clampf(maxf(_shot_base_fov, need_v), 20.0, 95.0)
	return {"pos": pos2, "look": look2, "fov": fov2}


func _apply_shot_pose() -> void:
	if _pcam_shot == null or not is_instance_valid(_pcam_shot):
		return
	var pose := _shot_pose()
	if pose.is_empty():
		return
	var pos: Vector3 = pose["pos"] as Vector3
	var look: Vector3 = pose["look"] as Vector3
	_pcam_shot.global_transform = _look_transform(pos, look)
	_pcam_shot.fov = float(pose["fov"]) if pose.has("fov") else _shot_base_fov


class _ShakePost extends Node:
	var camera: FollowCamera = null

	func _process(delta: float) -> void:
		if camera != null and is_instance_valid(camera):
			camera.apply_post_shake(delta)


class _ShotUpdater extends Node:
	var camera: FollowCamera = null

	func _process(_delta: float) -> void:
		if camera != null and is_instance_valid(camera):
			camera.apply_shot_update()


func _apply_aim_pose() -> void:
	if _pcam_aim == null or not is_instance_valid(_pcam_aim) or not _has_aim_target():
		return
	var pose := _aim_pose(target.global_position)
	_pcam_aim.global_transform = _look_transform(pose["pos"] as Vector3, pose["look"] as Vector3)


static func _look_transform(pos: Vector3, look: Vector3) -> Transform3D:
	var dir := look - pos
	if dir.length_squared() < 0.000001:
		return Transform3D(Basis.IDENTITY, pos)
	return Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), pos)


# -- Aim pose (shared by the Phantom aim PCam and the fallback path) -----------


func _aim_pose(focus: Vector3) -> Dictionary:
	var flat_forward := get_aim_forward_flat()
	var right := flat_forward.cross(Vector3.UP)
	var pivot := focus + Vector3(0.0, 1.45, 0.0)
	var shoulder_pos := pivot - flat_forward * AIM_DISTANCE + right * AIM_SHOULDER + Vector3(0.0, AIM_HEIGHT - 1.45, 0.0)
	shoulder_pos.y = maxf(shoulder_pos.y, 0.75)
	# The look target follows the tilted aim direction, so aiming up lifts
	# the view and aiming down drops it.
	var aim_forward := get_aim_forward()
	var shoulder_look := pivot + aim_forward * AIM_LOOK_AHEAD + right * 0.32 + Vector3(0.0, -0.32, 0.0)
	return {"pos": shoulder_pos, "look": shoulder_look}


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


# -- Per-frame update -----------------------------------------------------------


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_ensure_rig()
	# Look-stick ramp and aim state always run so the aim API stays live even
	# while another camera (a dialogue shot) owns the view.
	if _aim_requested:
		_update_aim_look(delta)
	_aim_blend = move_toward(_aim_blend, 1.0 if _aim_requested else 0.0, delta / AIM_BLEND_TIME)

	# Shake offset for this frame (applied by CameraShakePost after the
	# PhantomCameraHost, or directly in the fallback path below).
	_shake_offset = Vector3.ZERO
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - delta * 1.9)
		var amount := _trauma * _trauma
		_shake_offset = Vector3(
			randf_range(-1.0, 1.0) * 0.55,
			randf_range(-1.0, 1.0) * 0.2,
			randf_range(-1.0, 1.0) * 0.55
		) * amount

	if _phantom_rig_active():
		# Phantom Camera drives the transform and FOV this frame. Keep the
		# cinematic and aim PhantomCameras framed on their actors.
		if _pcam_chase != null and _pcam_chase.follow_target != target:
			_bind_target()
		if _has_aim_target():
			_apply_aim_pose()
		return
	# Fallback: no Phantom host yet (or addon autoload missing). Compute the
	# exact same gameplay views directly on this Camera3D.
	_legacy_process(delta)


func _legacy_process(delta: float) -> void:
	var focus := target.global_position
	var desired := focus + offset
	if not _has_cam_pos:
		_cam_pos = desired
		_has_cam_pos = true
	else:
		_cam_pos = _cam_pos.lerp(desired, 1.0 - exp(-6.0 * delta))
	var blend := _aim_blend * _aim_blend * (3.0 - 2.0 * _aim_blend)
	var cam_pos := _cam_pos
	var look_target := focus + look_offset
	if blend > 0.0001:
		var pose := _aim_pose(focus)
		cam_pos = cam_pos.lerp(pose["pos"] as Vector3, blend)
		look_target = look_target.lerp(pose["look"] as Vector3, blend)
	global_position = cam_pos + _shake_offset
	if (look_target - global_position).length_squared() > 0.0001:
		look_at(look_target, Vector3.UP)
	fov = lerpf(TOPDOWN_FOV, AIM_FOV, blend)
