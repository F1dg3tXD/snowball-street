class_name ReplayCameraRig
extends Node3D
## Phantom Camera rig used by the replay viewer, Play of the Game and the
## victory cinematic. It owns one PhantomCameraHost (a child of the camera it
## drives) and a set of PhantomCamera3D nodes, each following a rig anchor with
## FollowMode.GLUED and looking at a look anchor with LookAtMode.SIMPLE.
##
## Manual replay modes (ReplayPlayback.CamMode):
##   FOLLOW - high top-down snowball cam on the focused player
##   PLAYER - over-the-shoulder chest cam on the focused player
##   FLY    - free camera driven by ReplayPlayback.fly_pos / fly_yaw / fly_pitch
##
## Cinematic mode (Play of the Game, highlight clips, highlight renders) cycles
## four directed PhantomCamera3D shots by replay time ("orbit", "close",
## "action", "dolly") and tweens between them with their PhantomCameraTween.
##
## Every rig uses its own Phantom Camera host layer so several replay viewports
## (Play of the Game, victory cinematic, death replay, game camera) never fight
## over the same PhantomCamera3D nodes.
##
## The rig only positions anchors; the PhantomCameraHost moves the real
## Camera3D from the highest-priority active PhantomCamera3D every frame.

const SHOT_LENGTH := 3.2
const SHOT_NAMES: Array[StringName] = [&"orbit", &"close", &"action", &"dolly"]
const MODE_NAMES: Array[StringName] = [&"follow", &"player", &"fly"]
const FIRST_LAYER := 6
const LAYER_COUNT := 14
const PRIORITY_STEP := 10
const ACTION_RANGE := 22.0
const DEFAULT_FOV := 62.0
const DEFAULT_FAR := 500.0

## Manual mode camera constants (kept identical to the old replay camera).
const FOLLOW_OFFSET := Vector3(0.0, 16.5, 11.0)
const FOLLOW_LOOK_OFFSET := Vector3(0.0, 0.4, -3.5)
const PLAYER_BACK := 3.6
const PLAYER_SHOULDER := 0.9
const PLAYER_HEIGHT := 1.95
const PLAYER_LOOK_AHEAD := 6.0
const CAMERA_SMOOTHING := 7.0

static var _rig_serial := 0

var focus_actor: Node3D = null
var focus_pos := Vector3.ZERO
var focus_yaw := 0.0
var fly_pos := Vector3.ZERO
var fly_yaw := 0.0
var fly_pitch := 0.0
var action_points: Array[Vector3] = []

var _camera: Camera3D = null
var _host: PhantomCameraHost = null
var _layer := 1
var _pcams: Dictionary = {}
var _tweens: Dictionary = {}
var _durations: Dictionary = {}
var _anchors: Dictionary = {}
var _active_name: StringName = &""
var _desired_name: StringName = &""
var _mode_key: StringName = &"player"
var _priority := 100
var _frames := 0
var _cinematic := false
var _shot_index := -1
var _shot_name: StringName = &""
var _has_pose := false
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO


## Allocate a host layer bit (6..19) no other live rig uses right now.
static func allocate_host_layer() -> int:
	var bit := FIRST_LAYER + (_rig_serial % LAYER_COUNT)
	_rig_serial += 1
	return 1 << bit


## Create the PhantomCameraHost under `camera` and all PhantomCamera3D nodes.
func setup(camera: Camera3D) -> void:
	if _camera != null and is_instance_valid(_camera):
		return
	_camera = camera
	_layer = allocate_host_layer()
	_host = PhantomCameraHost.new()
	_host.name = "PhantomCameraHost"
	_host.host_layers = _layer
	_camera.add_child(_host)
	for anchor_name: StringName in [
		&"follow_cam", &"follow_look", &"player_cam", &"player_look",
		&"fly_cam", &"fly_look",
	]:
		_make_anchor(anchor_name)
	for shot: StringName in SHOT_NAMES:
		_make_anchor(StringName(str(shot) + "_cam"))
		_make_anchor(StringName(str(shot) + "_look"))
	_make_pcam(&"follow", &"follow_cam", &"follow_look", 0.35, PhantomCameraTween.TransitionType.CUBIC, 60.0)
	_make_pcam(&"player", &"player_cam", &"player_look", 0.28, PhantomCameraTween.TransitionType.CUBIC, 62.0)
	_make_pcam(&"fly", &"fly_cam", &"fly_look", 0.2, PhantomCameraTween.TransitionType.SINE, 64.0)
	_make_pcam(&"cinematic_orbit", &"orbit_cam", &"orbit_look", 0.65, PhantomCameraTween.TransitionType.SINE, 56.0)
	_make_pcam(&"cinematic_close", &"close_cam", &"close_look", 0.55, PhantomCameraTween.TransitionType.CUBIC, 44.0)
	_make_pcam(&"cinematic_action", &"action_cam", &"action_look", 0.65, PhantomCameraTween.TransitionType.SINE, 54.0)
	_make_pcam(&"cinematic_dolly", &"dolly_cam", &"dolly_look", 0.6, PhantomCameraTween.TransitionType.CUBIC, 50.0)


func _make_anchor(anchor_name: StringName) -> void:
	var node := Node3D.new()
	node.name = "Anchor_" + str(anchor_name)
	node.top_level = true
	add_child(node)
	_anchors[anchor_name] = node


func _make_pcam(key: StringName, cam_anchor: StringName, look_anchor: StringName, tween_duration: float, transition: int, fov: float) -> void:
	var pcam := PhantomCamera3D.new()
	pcam.name = "PCam_" + str(key)
	pcam.top_level = true
	pcam.host_layers = _layer
	pcam.follow_mode = PhantomCamera3D.FollowMode.GLUED
	pcam.follow_target = _anchors[cam_anchor] as Node3D
	# Set the mode before the target: the target setter ignores assignments
	# while look_at_mode is still NONE.
	pcam.look_at_mode = PhantomCamera3D.LookAtMode.SIMPLE
	pcam.look_at_target = _anchors[look_anchor] as Node3D
	pcam.tween_on_load = false
	pcam.inactive_update_mode = PhantomCamera3D.InactiveUpdateMode.ALWAYS
	var tw := PhantomCameraTween.new()
	tw.duration = tween_duration
	tw.transition = transition as PhantomCameraTween.TransitionType
	tw.ease = PhantomCameraTween.EaseType.EASE_IN_OUT
	pcam.tween_resource = tw
	var res := Camera3DResource.new()
	res.fov = fov
	res.near = 0.05
	res.far = DEFAULT_FAR
	res.cull_mask = 1048575
	pcam.camera_3d_resource = res
	add_child(pcam)
	_pcams[key] = pcam
	_tweens[key] = tw
	_durations[key] = tween_duration


func _process(_delta: float) -> void:
	_frames += 1
	if _host == null or not is_instance_valid(_host) or _desired_name == &"":
		return
	if _frames < 3:
		return
	if not (_pcams.get(_desired_name) is PhantomCamera3D):
		return
	# Self-heal: if the host missed our priority signal (for example it was
	# still awaiting its first frame when the camera was set up), ask it to
	# re-scan. The desired camera always holds the highest priority of this
	# rig's host layer, so the re-scan activates it.
	var active: Variant = _host.get_active_pcam()
	if active != _pcams.get(_desired_name) and _host.get("_phantom_camera_manager") != null:
		_host.refresh_pcam_list_priority()


## Name of the PhantomCamera3D the host is driving (for tests and overlays).
func active_pcam() -> PhantomCamera3D:
	if _host == null or not is_instance_valid(_host):
		return null
	var pcam := _host.get_active_pcam() as PhantomCamera3D
	return pcam


func host() -> PhantomCameraHost:
	return _host


func pcam_count() -> int:
	return _pcams.size()


func host_layer() -> int:
	return _layer


func is_cinematic() -> bool:
	return _cinematic


## Name of the current cinematic shot ("orbit", "close", "action", "dolly"),
## or "" while manual replay camera modes are in use.
func current_shot_name() -> String:
	return str(_shot_name) if _cinematic else ""


## Forget the current cinematic shot so the next cinematic update picks the
## shot for the current playback time.
func reset_cinematic() -> void:
	_shot_index = -1
	_shot_name = &""


## Forget smoothing and shot state when a new replay loads.
func reset_for_new_replay() -> void:
	_has_pose = false
	_shot_index = -1
	_shot_name = &""
	action_points.clear()
	focus_actor = null
	focus_pos = Vector3.ZERO
	focus_yaw = 0.0
	_cam_pos = Vector3.ZERO
	_cam_look = Vector3.ZERO


## Activate one PhantomCamera3D. `snap` switches instantly (zero-length tween);
## otherwise the new camera's PhantomCameraTween eases the camera over.
func _activate(key: StringName, snap: bool) -> void:
	if not _pcams.has(key):
		return
	var pcam := _pcams[key] as PhantomCamera3D
	if pcam == null:
		return
	if _active_name == key and pcam.priority > 0:
		_desired_name = key
		return
	var tw := _tweens[key] as PhantomCameraTween
	var want_duration := float(_durations.get(key, 0.3))
	if tw != null:
		tw.duration = 0.0 if snap else want_duration
	_priority += PRIORITY_STEP
	pcam.priority = _priority
	_active_name = key
	_desired_name = key
	if tw != null:
		tw.duration = want_duration


## Manual replay camera mode (0 = FOLLOW, 1 = PLAYER, 2 = FLY). Positions the
## mode anchors and makes that mode's PhantomCamera3D active.
func apply_manual(mode: int, delta: float, snap: bool) -> void:
	_cinematic = false
	_shot_name = &""
	var key: StringName = MODE_NAMES[clampi(mode, 0, MODE_NAMES.size() - 1)]
	_mode_key = key
	_activate(key, snap)
	_update_manual_anchors(mode, delta, snap)


func _update_manual_anchors(mode: int, delta: float, snap: bool) -> void:
	var focus := focus_pos
	var yaw := focus_yaw
	if mode == 2:
		_anchors[&"fly_cam"].global_position = fly_pos
		var fwd := Vector3(-sin(fly_yaw) * cos(fly_pitch), sin(fly_pitch), -cos(fly_yaw) * cos(fly_pitch))
		_anchors[&"fly_look"].global_position = fly_pos + fwd
		return
	var desired_pos := Vector3.ZERO
	var desired_look := Vector3.ZERO
	if mode == 1:
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := fwd.cross(Vector3.UP).normalized()
		var pivot := focus + Vector3(0.0, 1.5, 0.0)
		desired_pos = pivot - fwd * PLAYER_BACK + right * PLAYER_SHOULDER + Vector3(0.0, PLAYER_HEIGHT - 1.5, 0.0)
		desired_look = pivot + fwd * PLAYER_LOOK_AHEAD + right * 0.3 + Vector3(0.0, -0.15, 0.0)
	else:
		desired_pos = focus + FOLLOW_OFFSET
		desired_look = focus + FOLLOW_LOOK_OFFSET
	if snap or not _has_pose:
		_cam_pos = desired_pos
		_cam_look = desired_look
		_has_pose = true
	else:
		var blend := 1.0 - exp(-CAMERA_SMOOTHING * maxf(delta, 0.0))
		_cam_pos = _cam_pos.lerp(desired_pos, blend)
		_cam_look = _cam_look.lerp(desired_look, blend)
	var cam_key: StringName = &"follow_cam" if mode != 1 else &"player_cam"
	var look_key: StringName = &"follow_look" if mode != 1 else &"player_look"
	_anchors[cam_key].global_position = _cam_pos
	_anchors[look_key].global_position = _cam_look


## Directed cinematic mode. The shot is picked from replay time so real-time
## playback, fixed-step highlight renders and scrubbing all show the same shot.
func apply_cinematic(time: float, snap: bool) -> void:
	_cinematic = true
	var t := maxf(0.0, time)
	var idx := int(floor(t / SHOT_LENGTH)) % SHOT_NAMES.size()
	var progress := fposmod(t, SHOT_LENGTH) / SHOT_LENGTH
	var shot_key := StringName("cinematic_" + str(SHOT_NAMES[idx]))
	if idx != _shot_index or _active_name != shot_key:
		_shot_index = idx
		_shot_name = SHOT_NAMES[idx]
		_activate(shot_key, snap)
	_update_cinematic_anchors(_shot_name, progress)


func _nearest_action_point() -> Vector3:
	var star := focus_pos
	var fwd := Vector3(-sin(focus_yaw), 0.0, -cos(focus_yaw))
	var best := star + fwd * 4.0
	var best_dist := 1.0e9
	var range_sq := ACTION_RANGE * ACTION_RANGE
	for p: Vector3 in action_points:
		var flat := Vector2(p.x - star.x, p.z - star.z)
		if flat.length_squared() < 0.04 or flat.length_squared() > range_sq:
			continue
		var d := flat.length_squared()
		if d < best_dist:
			best_dist = d
			best = p
	return best


func _update_cinematic_anchors(shot: StringName, progress: float) -> void:
	var star := focus_pos
	var yaw := focus_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var other := _nearest_action_point()
	var center := (star + other) * 0.5
	var cam := Vector3.ZERO
	var look := Vector3.ZERO
	match shot:
		&"close":
			# Tight 3/4 close-up of the star for the highlight's reason.
			cam = star + fwd * (3.5 - 0.55 * progress) + right * 1.15 + Vector3(0.0, 1.75, 0.0)
			look = star + Vector3(0.0, 1.22, 0.0) + fwd * 0.5
		&"action":
			# Side two-shot framing the star and the nearest action.
			var to_other := Vector3(other.x - star.x, 0.0, other.z - star.z)
			if to_other.length() < 0.5:
				to_other = fwd
			var dir := to_other.normalized()
			var side := Vector3(dir.z, 0.0, -dir.x)
			if side.dot(right) < 0.0:
				side = -side
			cam = center + side * (6.4 - 0.9 * progress) - dir * 1.2 + Vector3(0.0, 3.4, 0.0)
			look = center + Vector3(0.0, 0.9, 0.0)
		&"dolly":
			# Front crane pull-back on the star's facing line.
			cam = star + fwd * (6.4 - 1.8 * progress) + right * (2.2 - 0.4 * progress) + Vector3(0.0, 2.4, 0.0)
			look = star + fwd * 1.5 + Vector3(0.0, 1.15, 0.0)
		_:
			# Wide orbit over the star and the action around it.
			var angle := yaw + 0.7 + progress * 0.8
			var radius := 10.5 - progress * 1.0
			var orbit_center := center if center.distance_to(star) > 0.5 else star
			cam = orbit_center + Vector3(sin(angle) * radius, 7.5 - progress * 0.8, cos(angle) * radius)
			look = orbit_center + Vector3(0.0, 0.9, 0.0)
	cam.y = maxf(cam.y, 0.8)
	var cam_key := StringName(str(shot) + "_cam")
	var look_key := StringName(str(shot) + "_look")
	if _anchors.has(cam_key):
		(_anchors[cam_key] as Node3D).global_position = cam
	if _anchors.has(look_key):
		(_anchors[look_key] as Node3D).global_position = look
