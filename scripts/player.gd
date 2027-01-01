class_name Player
extends CharacterBody3D
## The red-coat kid. The whole control scheme runs through two ButtonDetector
## state machines (A and B) plus the D-pad and the Start/Select keys handled by
## main.gd. See input_state_machine.gd for the tap / double-tap / hold rules.
##
## B: tap = normal throw, double-tap = homing throw (with cooldown), hold = aim
## and release = aimed throw. While aiming, D-pad left/right looks and D-pad
## up/down tilts the aim pitch so the aimed throw flies in an arc over cover
## (solo and multiplayer both use the over-the-shoulder camera). Holding A
## while aiming switches to strafe mode: D-pad left/right sidesteps the kid and
## D-pad up/down changes the arc travel distance (where the lob lands), so the
## throw becomes a lob to that spot. The kid does not run, crouch or jump while
## B is held.
##
## Every snowball leaves from the kid's actual hand (the held-snowball node),
## never from a fixed point above the feet, so cover in front of the kid stops
## the throw unless the aim arc is high enough to clear it.

signal throw_requested(direction: Vector3, mode: String, origin: Vector3)
signal aiming_changed(aiming: bool)
signal homing_denied
signal jumped
signal dashed
signal crouched_changed(crouched: bool)
signal hit_taken(hearts_left: int)
signal cover_changed(in_cover: bool)
signal shield_changed(kind: String, hp: int, max_hp: int, wetness: float)
signal shield_broken(kind: String)
## Walking into a physics prop applied an impulse (Main relays it in co-op).
signal prop_pushed(prop: PhysicsProp, impulse: Vector3)

const WALK_SPEED := 6.2
const RUN_SPEED := 9.5
const CROUCH_SPEED := 3.3
const JUMP_DURATION := 0.72
const JUMP_HEIGHT := 2.25
## Height of the capsule collider centre above the kid's feet (standing).
const BODY_CENTER_Y := 0.66
const COVER_RANGE := 1.15
const MAX_HEARTS := 5
const START_POS := Vector3(0.0, 0.0, 4.0)
const AIM_DOT_COUNT := 14
const HOMING_COOLDOWN := 6.0
const AIMED_THROW_SPEED := 18.0
const AIM_GRAVITY := 9.8
const AIM_STRAFE_SPEED := 4.2
const AIM_DISTANCE_MIN := 4.0
const AIM_DISTANCE_MAX := 30.0
const AIM_DISTANCE_DEFAULT := 14.0
## Metres per second the A + B arc distance grows or shrinks while held.
const AIM_DISTANCE_RATE := 11.0
const RESPAWN_INVULN := 2.6
## Car run-over: the kid ragdolls for this long, loses one heart, then gets
## back up; invulnerability covers the tumble plus a short grace period.
const KNOCKDOWN_TIME := 1.4
const KNOCKDOWN_INVULN := 2.2
const DASH_SPEED := 23.0
const DASH_DURATION := 0.24
const DASH_COOLDOWN := 0.65
## "Do U Lift" worn shield durability. Trash cans soak more hits than boxes;
## boxes also get wet from the snow and fall apart once soaked.
const SHIELD_TRASHCAN_HP := 6
const SHIELD_BOX_HP := 4
const SHIELD_BOX_HIT_WETNESS := 0.30
const SHIELD_BOX_WET_RATE := 0.055
## Physics layers the standing kid scans: world and props (1), rival kids (4)
## and ragdoll bodies (16, `KidRagdoll.LAYER`), so the kid can walk into a
## downed body while it is still on screen.
const BODY_MASK := 1 | 4 | KidRagdoll.LAYER
const PAWN_SCENE := preload("res://scenes/player_pawn.tscn")

var active := false
var hearts := MAX_HEARTS
var crouched := false
var running := false
var aiming := false
var downed := false
var facing := Vector3(0.0, 0.0, -1.0)
var aim_dir := Vector3(0.0, 0.0, -1.0)
## Up/down aim pitch in radians (positive aims up).
var aim_pitch := 0.0
## A + B strafe mode: how many metres ahead the lobbed snowball lands. D-pad
## up/down changes this while A and B are both held.
var aim_distance := AIM_DISTANCE_DEFAULT
## True when A is held while aiming (sidestep left/right and arc distance).
var strafe_holding := false
## Solo: a hit grants 1.7 s of invulnerability. Multiplayer turns this off so
## only a respawn (spawn protection) is invulnerable.
var hit_grants_invuln := true
## Roguelike upgrades (Upgrades.compute): cards picked after waves (solo and
## co-op) and modifier cards picked between versus rounds (losers only).
var cards: Array[String] = []
var max_hearts := MAX_HEARTS
var snowball_damage := 1
var hit_resistance := 0
var dash_enabled := false
var all_homing := false
var homing_big := false
var homing_life_bonus := 0.0
var homing_turn_scale := 1.0
var homing_cooldown_scale := 1.0
var throw_cooldown_scale := 1.0
var move_speed_scale := 1.0
var snowball_radius_scale := 1.0
var dash_cooldown_scale := 1.0
var dash_duration_scale := 1.0
## Dash (the upgrade that swaps double-tap A jump for a quick dodge dash).
var dashing := false
var dash_t := 0.0
var dash_cooldown := 0.0
var dash_dir := Vector3.ZERO
## "Do U Lift" upgrade and the currently worn shield (empty = none).
var lift_enabled := false
var shield_kind := ""
var shield_hp := 0
var shield_max_hp := 0
var shield_wetness := 0.0
## Optional provider(pos, current_y) -> floor height (Neighborhood/Mall).
## Street and arena runs leave it uncalled and stand on y = 0.
var surface_provider: Callable = Callable()
## Cover or physics prop the kid is standing on top of after a jump.
var standing_cover: Node = null
## Traffic car the kid is riding on the roof after a jump.
var standing_car: TrafficCar = null
## True while a car run-over ragdoll tumbles before the kid gets back up.
var knocked_down := false
## Palette index picked from the sorted peer index (0-7).
var color_index := 0
## True in the streamed infinite lane: the kid stays inside the street bounds.
## Arena maps use their own walls, so the clamp is off there.
var lane_bounds := true
var in_cover := false
var invuln_time := 0.0
var jumping := false
var jump_t := 0.0
var throw_cooldown := 0.0
var homing_cooldown := 0.0
var last_throw_mode := ""
var current_velocity := Vector3.ZERO
## The camera that drives the over-the-shoulder look while B is held (solo
## and multiplayer). Main wires it to the match camera.
var aim_camera: FollowCamera = null

var _pawn: PlayerPawn
var _body_shape: CollisionShape3D
var _visual: Node3D
var _shadow: MeshInstance3D
var _held_ball: MeshInstance3D
var _ally_light: OmniLight3D = null
var _aim_dots: Array[MeshInstance3D] = []

var _det_a := ButtonDetector.new()
var _det_b := ButtonDetector.new()
## True after B ends the aim while A is still held (A was used for strafing or
## the lob distance): the rest of that A press is ignored, so letting go of A
## does not count as an A tap that toggles crouch.
var _a_swallow := false
var _time := 0.0
var _last_move_dir := Vector3.ZERO
var _throw_anim := 0.0
var _land_squash := 0.0
var _knockdown_time := 0.0
## Set when a jump ends so the next physics frame can push the kid out of a
## solid collider if the landing spot is inside low cover.
var _landing_resolve_pending := false
var _jump_start_pos := Vector3.ZERO
## Prompt text shown in the HUD while a liftable prop is in reach.
var _lift_prompt := ""
var _near_lift_prop: PhysicsProp = null
var _shield_visual: Node3D
var _shield_trash: Node3D
var _shield_box: Node3D
var _shield_emit_timer := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = BODY_MASK
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.25
	var cs := CollisionShape3D.new()
	cs.name = "BodyShape"
	cs.shape = shape
	cs.position = Vector3(0.0, BODY_CENTER_Y, 0.0)
	add_child(cs)
	_body_shape = cs

	# The kid model is the reusable PlayerPawn scene (same pawn as remotes).
	_pawn = PAWN_SCENE.instantiate() as PlayerPawn
	_pawn.name = "Pawn"
	add_child(_pawn)
	_visual = _pawn.visual
	_shadow = _pawn.shadow
	_held_ball = _pawn.held_ball
	# Leg IK: the feet follow the ground under them (mall stairs/ramps, cover
	# tops) while the walk/run clips keep their own swing and stride.
	_pawn.set_leg_ground(Callable(self, "leg_ground_at"))

	# Worn shield visuals follow the kid model (hidden until "Do U Lift").
	_shield_visual = Node3D.new()
	_shield_visual.name = "WornShield"
	_shield_visual.position = Vector3(0.0, 0.92, 0.0)
	_shield_visual.visible = false
	_visual.add_child(_shield_visual)
	_shield_trash = Node3D.new()
	_shield_trash.name = "WornTrashcan"
	_shield_trash.scale = Vector3(0.82, 0.62, 0.82)
	_shield_trash.position = Vector3(0.0, -0.34, 0.0)
	_shield_visual.add_child(_shield_trash)
	PhysicsProp.add_trashcan_visual(_shield_trash)
	_shield_box = Node3D.new()
	_shield_box.name = "WornBox"
	_shield_box.scale = Vector3(0.88, 0.82, 0.88)
	_shield_box.position = Vector3(0.0, -0.54, 0.0)
	_shield_visual.add_child(_shield_box)
	PhysicsProp.add_box_visual(_shield_box)

	# Friendly glow: the player is an ally, so green light under the kid.
	_ally_light = OmniLight3D.new()
	_ally_light.name = "AllyLight"
	_ally_light.light_color = StoryNpc.ALLY_LIGHT_COLOR
	_ally_light.light_energy = 1.0
	_ally_light.omni_range = 4.0
	_ally_light.position = Vector3(0.0, 1.2, 0.0)
	add_child(_ally_light)

	# Dotted aim trajectory: bright yellow dots floating just above the street.
	var dot_mat := GameVisuals.mat(Color("ffb703"), 0.35, 1.1)
	for i in AIM_DOT_COUNT:
		var dot := GameVisuals.sphere(self, 0.10, Vector3.ZERO, Color("ffb703"), Vector3.ONE, "AimDot%02d" % i)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.material_override = dot_mat
		dot.visible = false
		_aim_dots.append(dot)

	# A button: tap = crouch toggle, double-tap = jump, hold = run.
	_det_a.tapped.connect(_on_a_tapped)
	_det_a.double_tapped.connect(_on_a_double_tapped)
	_det_a.hold_started.connect(_on_a_hold_started)
	_det_a.hold_ended.connect(_on_a_hold_ended)
	# B button: tap = throw, double-tap = homing throw, hold = aim.
	_det_b.tapped.connect(_on_b_tapped)
	_det_b.double_tapped.connect(_on_b_double_tapped)
	_det_b.hold_started.connect(_on_b_hold_started)
	_det_b.hold_ended.connect(_on_b_hold_ended)

	reset_state()


func ally_light() -> OmniLight3D:
	return _ally_light


func reset_state() -> void:
	hearts = max_hearts
	crouched = false
	running = false
	downed = false
	if aiming:
		aiming = false
		aiming_changed.emit(false)
	facing = Vector3(0.0, 0.0, -1.0)
	aim_dir = facing
	aim_pitch = 0.0
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	_a_swallow = false
	in_cover = false
	invuln_time = 0.0
	jumping = false
	jump_t = 0.0
	dashing = false
	dash_t = 0.0
	dash_cooldown = 0.0
	dash_dir = Vector3.ZERO
	_last_move_dir = Vector3.ZERO
	throw_cooldown = 0.0
	homing_cooldown = 0.0
	last_throw_mode = ""
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_throw_anim = 0.0
	_land_squash = 0.0
	_landing_resolve_pending = false
	standing_cover = null
	standing_car = null
	knocked_down = false
	_knockdown_time = 0.0
	_clear_shield_silent()
	_lift_prompt = ""
	_det_a.reset()
	_det_b.reset()
	position = START_POS
	collision_layer = 2
	collision_mask = BODY_MASK
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	_visual.scale = Vector3.ONE
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE
	_pawn.stop_ragdoll()
	_pawn.reset_anim()
	_held_ball.visible = false
	for dot in _aim_dots:
		dot.visible = false


func set_active(value: bool) -> void:
	active = value
	if not value:
		running = false
		dashing = false
		dash_t = 0.0
		if aiming:
			aiming = false
			aiming_changed.emit(false)
		crouched = false
		in_cover = false
		aim_pitch = 0.0
		aim_distance = AIM_DISTANCE_DEFAULT
		strafe_holding = false
		_a_swallow = false
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO
		_det_a.reset()
		_det_b.reset()
		if aim_camera != null and is_instance_valid(aim_camera):
			aim_camera.set_strafe_active(false)
		_held_ball.visible = false
		_lift_prompt = ""
		for dot in _aim_dots:
			dot.visible = false


## Clear held-button state when the pause menu opens, so a release while the
## menu is up cannot fire a stale tap or aim-throw after resume.
func on_game_paused() -> void:
	_det_a.reset()
	_det_b.reset()
	running = false
	if aiming:
		aiming = false
		aiming_changed.emit(false)
	aim_pitch = 0.0
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	if aim_camera != null and is_instance_valid(aim_camera):
		aim_camera.set_strafe_active(false)
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_held_ball.visible = false
	for dot in _aim_dots:
		dot.visible = false


## Put the kid at a spawn point and face a direction (arena maps, restarts).
func set_spawn(pos: Vector3, look_dir: Vector3) -> void:
	if knocked_down:
		_pawn.stop_ragdoll()
		collision_layer = 2
		collision_mask = BODY_MASK
	position = pos
	standing_cover = null
	standing_car = null
	knocked_down = false
	_knockdown_time = 0.0
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	# A spawn/seed teleport ends any jump in progress, so the visual and its
	# collider start on the feet at the new spot instead of finishing the old
	# jump arc there.
	jumping = false
	jump_t = 0.0
	_land_squash = 0.0
	_landing_resolve_pending = false
	var flat := Vector3(look_dir.x, 0.0, look_dir.z)
	facing = flat.normalized() if flat.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
	aim_dir = facing
	if _visual != null:
		_visual.position.y = 0.0
		_visual.rotation.y = atan2(-facing.x, -facing.z)
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y


## Turn the kid on the spot toward a world position (story dialogue and
## cutscenes). Unlike movement steering this also works while the kid is
## inactive, so actors face each other during a talk.
func face_towards(pos: Vector3) -> void:
	var flat := Vector3(pos.x - global_position.x, 0.0, pos.z - global_position.z)
	if flat.length() <= 0.05:
		return
	facing = flat.normalized()
	aim_dir = facing
	if _visual != null:
		_visual.rotation.y = atan2(-facing.x, -facing.z)


## Flat unit vector the kid is facing (used by the dialogue/cutscene camera).
func forward_direction() -> Vector3:
	var flat := Vector3(facing.x, 0.0, facing.z)
	return flat.normalized() if flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)


## Where a thrown snowball leaves the kid: the snowball in the throw hand.
func hand_position() -> Vector3:
	if _held_ball != null and is_instance_valid(_held_ball):
		return _held_ball.global_position
	return global_position + Vector3(0.0, 0.95, 0.0) + facing * 0.35


## Repaint the kid in one of the eight player palettes (sorted peer index).
func apply_player_color(index: int) -> void:
	color_index = index
	if _pawn != null:
		_pawn.apply_palette(index)


## Repaint the coat for a team mode (0 = red, 1 = blue). The hat and scarf keep
## the player's own palette colour so teammates still look different.
func apply_team_color(team: int) -> void:
	if _pawn == null or team < 0:
		return
	_pawn.apply_team(team)


## Launch direction for a lobbed throw from `from_height` metres that lands
## `distance` metres ahead along flat_dir, at the aimed-throw speed under the
## aim gravity. Returns the low arc direction.
static func arc_direction(flat_dir: Vector3, distance: float, from_height: float) -> Vector3:
	var flat := Vector3(flat_dir.x, 0.0, flat_dir.z)
	if flat.length() < 0.01:
		flat = Vector3(0.0, 0.0, -1.0)
	flat = flat.normalized()
	var d := clampf(distance, 0.5, 60.0)
	var v2 := AIMED_THROW_SPEED * AIMED_THROW_SPEED
	var h := maxf(0.0, from_height)
	var disc := v2 * v2 - AIM_GRAVITY * (AIM_GRAVITY * d * d - 2.0 * h * v2)
	var tan_theta := (v2 - sqrt(maxf(0.0, disc))) / (AIM_GRAVITY * d)
	var theta := atan(tan_theta)
	return (flat * cos(theta) + Vector3.UP * sin(theta)).normalized()


## Restore hearts from a health pickup. Returns the number of hearts gained.
func heal(amount: int) -> int:
	var before := hearts
	hearts = mini(max_hearts, hearts + amount)
	return hearts - before


## Clear every upgrade / modifier card and return to the base stats.
func reset_upgrades() -> void:
	cards.clear()
	_refresh_upgrade_stats()
	hearts = max_hearts


## Add a card (Upgrades id) and recompute all upgrade stats.
func apply_upgrade(id: String) -> void:
	if not Upgrades.has_card(id):
		return
	cards.append(id)
	_refresh_upgrade_stats()
	# +1 heart heals one heart right away (and the new maximum allows it).
	if id == "heart":
		hearts = mini(max_hearts, hearts + 1)
		hit_taken.emit(hearts)


## Restore the upgrade cards from a save (rebuilds stats from the card list).
func restore_cards(saved: Array) -> void:
	cards.clear()
	for id_variant: Variant in saved:
		var id := str(id_variant)
		if Upgrades.has_card(id):
			cards.append(id)
	_refresh_upgrade_stats()


func has_upgrade(id: String) -> bool:
	return cards.has(id)


func _refresh_upgrade_stats() -> void:
	var s := Upgrades.compute(cards)
	max_hearts = int(s["max_hearts"])
	snowball_damage = int(s["snowball_damage"])
	hit_resistance = int(s["hit_resistance"])
	dash_enabled = bool(s["dash_enabled"])
	all_homing = bool(s["all_homing"])
	homing_big = bool(s["homing_big"])
	homing_life_bonus = float(s["homing_life_bonus"])
	homing_turn_scale = float(s["homing_turn_scale"])
	homing_cooldown_scale = float(s["homing_cooldown_scale"])
	throw_cooldown_scale = float(s["throw_cooldown_scale"])
	move_speed_scale = float(s["move_speed_scale"])
	snowball_radius_scale = float(s["snowball_radius_scale"])
	dash_cooldown_scale = float(s["dash_cooldown_scale"])
	dash_duration_scale = float(s["dash_duration_scale"])
	lift_enabled = bool(s.get("lift_enabled", false))
	if not lift_enabled and shield_kind != "":
		_break_shield()
	hearts = mini(hearts, max_hearts)


## Cooldown total for the homing shot gauge (HUD).
func homing_cooldown_total() -> float:
	return HOMING_COOLDOWN * homing_cooldown_scale


## Modifiers for this player's snowballs (same shape as Upgrades.snowball_mods).
func snowball_mods() -> Dictionary:
	return Upgrades.snowball_mods(cards)


func is_dashing() -> bool:
	return dashing


func is_airborne() -> bool:
	return jumping


## True while a car run-over ragdoll is tumbling before the kid gets back up.
func is_knocked_down() -> bool:
	return knocked_down


func is_protected() -> bool:
	return active and crouched and in_cover


## Drop a crouch (used when the shop modal opens on an A tap).
func cancel_crouch() -> void:
	if crouched:
		crouched = false
		crouched_changed.emit(false)


## Ignore the current A press until the button is released. Main calls this
## when A skipped the respawn countdown, so the same press cannot crouch or
## start another A action on the first frame back.
func swallow_a_press() -> void:
	_a_swallow = true


## Bring a downed multiplayer player back with full hearts.
func revive() -> void:
	hearts = max_hearts
	downed = false
	jumping = false
	jump_t = 0.0
	dashing = false
	dash_t = 0.0
	dash_dir = Vector3.ZERO
	invuln_time = RESPAWN_INVULN
	active = true
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_landing_resolve_pending = false
	standing_cover = null
	standing_car = null
	knocked_down = false
	_knockdown_time = 0.0
	_clear_shield_silent()
	_det_a.reset()
	_det_b.reset()
	# Rise from the ragdoll: stop the physics and put the kid back together.
	# Keep the facing yaw (set_spawn() sets it before revive() in multiplayer).
	_pawn.stop_ragdoll()
	collision_layer = 2
	collision_mask = BODY_MASK
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	_visual.scale = Vector3.ONE
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE


func _physics_process(delta: float) -> void:
	_time += delta
	if throw_cooldown > 0.0:
		throw_cooldown = maxf(0.0, throw_cooldown - delta)
	if homing_cooldown > 0.0:
		homing_cooldown = maxf(0.0, homing_cooldown - delta)
	if invuln_time > 0.0:
		invuln_time = maxf(0.0, invuln_time - delta)
	if _throw_anim > 0.0:
		_throw_anim = maxf(0.0, _throw_anim - delta / 0.28)
	if dash_cooldown > 0.0:
		dash_cooldown = maxf(0.0, dash_cooldown - delta)
	if _landing_resolve_pending:
		_landing_resolve_pending = false
		_resolve_landing_overlap()
	if knocked_down:
		_knockdown_time = maxf(0.0, _knockdown_time - delta)
		if _knockdown_time <= 0.0:
			_recover_from_knockdown()

	# Feed both button state machines every frame, even when inactive, so a
	# button held across a pause/restart cannot fire a stale tap or hold.
	# While B-aiming, A is the strafe switch, so A's tap/hold actions pause.
	var can_control := active and not downed and not knocked_down
	var a_phys := can_control and Input.is_action_pressed("button_a")
	if _a_swallow and not a_phys:
		_a_swallow = false
	var a_down := a_phys and not aiming and not _a_swallow
	var b_down := can_control and Input.is_action_pressed("button_b")
	_det_a.update(a_down, delta)
	_det_b.update(b_down, delta)

	var raw_input := Vector2.ZERO
	if can_control:
		raw_input.x = Input.get_action_strength("dpad_right") - Input.get_action_strength("dpad_left")
		raw_input.y = Input.get_action_strength("dpad_down") - Input.get_action_strength("dpad_up")
	var move_vec := Vector3(raw_input.x, 0.0, raw_input.y)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()

	# Aiming. Hold B alone: look only (left/right turns, up/down tilts the aim).
	# Hold B + A: left/right sidesteps and up/down changes the arc distance.
	if can_control and aiming:
		strafe_holding = Input.is_action_pressed("button_a")
		if not strafe_holding:
			# Back to plain B aiming: the next A + B mode starts at the default distance.
			aim_distance = AIM_DISTANCE_DEFAULT
		if aim_camera != null and is_instance_valid(aim_camera):
			# Over-the-shoulder aim (solo and multiplayer): the camera look sets
			# the aim direction. In strafe mode left/right is locked by the
			# camera and up/down changes the lob distance instead of the pitch.
			aim_camera.set_strafe_active(strafe_holding)
			aim_pitch = aim_camera.get_aim_pitch()
			if strafe_holding:
				if absf(raw_input.y) > 0.2:
					aim_distance = clampf(aim_distance + (-raw_input.y) * AIM_DISTANCE_RATE * delta, AIM_DISTANCE_MIN, AIM_DISTANCE_MAX)
				var cam_flat := aim_camera.get_aim_forward_flat()
				if cam_flat.length() > 0.01:
					facing = cam_flat.normalized()
				aim_dir = arc_direction(facing, aim_distance, hand_position().y)
			else:
				aim_dir = aim_camera.get_aim_forward()
				var flat := Vector3(aim_dir.x, 0.0, aim_dir.z)
				facing = flat.normalized() if flat.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
		if strafe_holding:
			var right := facing.cross(Vector3.UP)
			move_vec = right * raw_input.x
			if move_vec.length() > 1.0:
				move_vec = move_vec.normalized()
		else:
			move_vec = Vector3.ZERO
	elif not aiming:
		strafe_holding = false
		if aim_camera != null and is_instance_valid(aim_camera):
			aim_camera.set_strafe_active(false)

	if move_vec.length() > 0.1 and not aiming:
		_last_move_dir = Vector3(move_vec.x, 0.0, move_vec.z).normalized()

	# Dash upgrade: a quick burst along the movement direction (or the facing
	# direction when standing still). It replaces the double-tap A jump.
	if dashing:
		dash_t += delta / (DASH_DURATION * dash_duration_scale)
		if dash_t >= 1.0:
			dashing = false
			dash_t = 0.0
			dash_dir = Vector3.ZERO

	# Jump arc timer: the kid model and its collider rise together while the
	# body root stays on the ground plane, so the shadow stays on the street.
	var jump_prev_feet := global_position.y + (_jump_curve() if jumping else 0.0)
	if jumping:
		jump_t += delta / JUMP_DURATION
		if jump_t >= 1.0:
			jump_t = 1.0
			jumping = false
			_land_squash = 1.0
			_landing_resolve_pending = true

	var speed := WALK_SPEED * move_speed_scale
	if aiming:
		speed = AIM_STRAFE_SPEED
	elif crouched and not jumping:
		speed = CROUCH_SPEED * move_speed_scale
	elif running and not crouched:
		speed = RUN_SPEED * move_speed_scale
	elif jumping and running:
		speed = RUN_SPEED * move_speed_scale

	if can_control:
		var intended_velocity := Vector3(move_vec.x * speed, 0.0, move_vec.z * speed)
		if dashing:
			var dash_falloff := 1.0 - 0.45 * dash_t
			intended_velocity = dash_dir * DASH_SPEED * dash_falloff * move_speed_scale
		velocity = intended_velocity
		move_and_slide()
		# Stepping onto a low ragdoll limb can slide the capsule upward. Keep the
		# kid on the floor provider's height (mall floors / ramps), on top of a
		# car or cover after a jump, or on the street at y = 0.
		if jumping:
			_check_cover_landing(jump_prev_feet)
		if jumping:
			_check_car_landing(jump_prev_feet)
		if not jumping:
			_apply_ground_support()
		# move_and_slide() zeroes velocity along a contact normal (a head-on
		# hit into a body stops the slide), so pass the intended walk vector.
		_push_ragdolls(delta, intended_velocity)
		if lane_bounds:
			global_position.x = clampf(global_position.x, -6.45, 6.45)
			global_position.z = minf(global_position.z, 12.0)
		if dashing:
			facing = dash_dir
			aim_dir = facing
		elif move_vec.length() > 0.01:
			if not aiming:
				facing = Vector3(move_vec.x, 0.0, move_vec.z).normalized()
				aim_dir = facing
			current_velocity = Vector3(velocity.x, 0.0, velocity.z)
		else:
			current_velocity = Vector3.ZERO
	else:
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO

	_update_shield(delta)
	_update_lift_status()
	_update_cover_status()
	_animate(delta)


## Walking into a downed ragdoll nudges it: a gentle push along the walk
## direction (at the body centre, so nothing whips) moves the body ahead of
## the kid instead of it acting like a rock. Capped well below walk speed.
func _push_ragdolls(delta: float, walk_velocity: Vector3) -> void:
	var flat := Vector3(walk_velocity.x, 0.0, walk_velocity.z)
	if flat.length() < 0.2:
		return
	var dir := flat.normalized()
	var want := flat.length() * 0.3
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var body := col.get_collider() as RigidBody3D
		if body == null:
			continue
		var is_prop := body.is_in_group(PhysicsProp.GROUP)
		if (body.collision_layer & KidRagdoll.LAYER) == 0 and not is_prop:
			continue
		var target_want := want * (1.8 if is_prop else 1.0)
		var along := body.linear_velocity.dot(dir)
		if along >= target_want:
			continue
		var dv := minf(target_want - along, 6.0 * delta)
		var impulse := dir * body.mass * dv
		body.apply_impulse(impulse)
		if is_prop and body is PhysicsProp:
			prop_pushed.emit(body as PhysicsProp, impulse)


func _update_cover_status() -> void:
	var now_in_cover := false
	if active and crouched and not jumping and not downed and not knocked_down:
		for node: Node in get_tree().get_nodes_in_group("cover"):
			if not _cover_alive(node):
				continue
			var node_3d := node as Node3D
			if node_3d == null or absf(node_3d.global_position.y - global_position.y) > 2.2:
				continue
			if float(node.call("distance_xz", global_position)) <= COVER_RANGE:
				now_in_cover = true
				break
	if now_in_cover != in_cover:
		in_cover = now_in_cover
		cover_changed.emit(in_cover)


# -- A button handlers --------------------------------------------------------

func _on_a_tapped() -> void:
	if not active or jumping or downed:
		return
	if lift_enabled and not has_shield() and _near_lift_prop != null and is_instance_valid(_near_lift_prop) and _near_lift_prop.is_liftable():
		_wear_shield(_near_lift_prop)
		return
	crouched = not crouched
	crouched_changed.emit(crouched)


func _on_a_double_tapped() -> void:
	if not active or downed:
		return
	if crouched:
		crouched = false
		crouched_changed.emit(false)
	if dash_enabled:
		_start_dash()
	else:
		_start_jump()


## Card upgrade: double-tap A becomes a dash instead of a jump.
func _start_dash() -> void:
	if dashing or dash_cooldown > 0.0 or aiming:
		return
	if jumping:
		_landing_resolve_pending = true
	dashing = true
	dash_t = 0.0
	dash_cooldown = DASH_COOLDOWN * dash_cooldown_scale
	jumping = false
	jump_t = 0.0
	dash_dir = _last_move_dir if _last_move_dir.length() > 0.1 else facing
	dash_dir = Vector3(dash_dir.x, 0.0, dash_dir.z).normalized()
	facing = dash_dir
	dashed.emit()


func _on_a_hold_started() -> void:
	if not active or downed:
		return
	running = true
	if crouched:
		crouched = false
		crouched_changed.emit(false)


func _on_a_hold_ended() -> void:
	running = false


func _start_jump() -> void:
	if jumping:
		return
	standing_car = null
	jumping = true
	jump_t = 0.0
	_jump_start_pos = global_position
	_pawn.play_jump()
	jumped.emit()


## Keep the grounded capsule out of solid world geometry after a jump. The
## raised capsule can clear low cover (snowbanks, cars, gift stacks, bins)
## while the kid is in the air; if the landing spot is inside that cover, move
## the kid to the nearest free spot (or back to where the jump started).
func _resolve_landing_overlap() -> void:
	if _body_shape == null or _body_shape.shape == null or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	if _can_stand_at(space, global_position):
		return
	var dirs: Array[Vector3] = []
	for i in 16:
		var angle := float(i) * TAU / 16.0
		dirs.append(Vector3(cos(angle), 0.0, sin(angle)))
	for step in 16:
		var radius := 0.2 * float(step + 1)
		for dir: Vector3 in dirs:
			var candidate := global_position + dir * radius
			if lane_bounds:
				candidate.x = clampf(candidate.x, -6.45, 6.45)
				candidate.z = minf(candidate.z, 12.0)
			candidate.y = global_position.y
			if _can_stand_at(space, candidate):
				global_position = candidate
				return
	global_position = _jump_start_pos


## True when the standing capsule at pos touches no solid world geometry
## (layer 1; rivals and ragdolls do not count).
func _can_stand_at(space: PhysicsDirectSpaceState3D, pos: Vector3) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _body_shape.shape
	params.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, pos.y + BODY_CENTER_Y, pos.z))
	params.collision_mask = 1
	params.exclude = [get_rid()]
	return space.intersect_shape(params, 1).is_empty()


# -- B button handlers --------------------------------------------------------

func _on_b_tapped() -> void:
	if not active or aiming or downed:
		return
	_throw("normal")


func _on_b_double_tapped() -> void:
	if not active or aiming or downed:
		return
	_throw("homing")


func _on_b_hold_started() -> void:
	if not active or jumping or downed:
		return
	aiming = true
	aim_pitch = 0.0
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	aim_dir = facing
	aiming_changed.emit(true)


func _on_b_hold_ended() -> void:
	if not aiming:
		return
	aiming = false
	# A may still be held from strafing or lobbing: swallow that press until
	# the button is let go so it cannot toggle crouch.
	if Input.is_action_pressed("button_a"):
		_a_swallow = true
		aim_distance = AIM_DISTANCE_DEFAULT
	aiming_changed.emit(false)
	# The hold itself is the pacing (>= 0.28 s), so a completed aim release must
	# always throw, even if another throw cooldown is still running.
	throw_cooldown = 0.0
	_throw("aimed")
	aim_pitch = 0.0
	aim_distance = AIM_DISTANCE_DEFAULT
	strafe_holding = false
	if aim_camera != null and is_instance_valid(aim_camera):
		aim_camera.set_strafe_active(false)


func _throw(mode: String) -> void:
	if not active or downed:
		return
	var special := mode == "homing"
	if special and homing_cooldown > 0.0:
		homing_denied.emit()
		return
	if throw_cooldown > 0.0:
		# A double-tap homing shot may follow its own first normal tap at once;
		# otherwise the short cooldown (0.30 tap / 0.35 aim / 0.55 homing) gates.
		if not (special and last_throw_mode == "normal"):
			if special:
				homing_denied.emit()
			return

	var dir: Vector3
	if mode == "aimed":
		# Aimed throws fly in an arc. B alone uses the looked pitch; B + A
		# lobs the ball to the selected arc distance along the facing line.
		if strafe_holding:
			dir = arc_direction(facing, aim_distance, hand_position().y)
		else:
			dir = aim_dir
		if dir.length() < 0.1:
			dir = Vector3(0.0, 0.0, -1.0)
		dir = dir.normalized()
	else:
		dir = Vector3(facing.x, 0.0, facing.z)
		if dir.length() < 0.1:
			dir = Vector3(0.0, 0.0, -1.0)
		dir = dir.normalized()

	if mode == "homing":
		homing_cooldown = HOMING_COOLDOWN * homing_cooldown_scale
	match mode:
		"normal":
			throw_cooldown = 0.30 * throw_cooldown_scale
		"aimed":
			throw_cooldown = 0.35 * throw_cooldown_scale
		_:
			throw_cooldown = 0.55 * throw_cooldown_scale
	last_throw_mode = mode
	_throw_anim = 1.0
	_pawn.play_throw()
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length() > 0.01:
		facing = flat_dir.normalized()
	aim_dir = dir
	# Throws leave the kid's actual hand (the held snowball), not a fixed point
	# above the feet, so cover in front of the kid blocks the ball.
	throw_requested.emit(dir, mode, hand_position())


# -- Damage -------------------------------------------------------------------

## Returns true when damage was applied. False means the player was protected
## by cover, was invulnerable (after a hit in solo, or spawn protection after a
## multiplayer respawn), was airborne, or is inactive.
func take_hit(amount: int = 1, from_dir: Vector3 = Vector3.ZERO, knockdown: bool = false) -> bool:
	if not active or downed or knocked_down:
		return false
	if has_shield():
		_absorb_shield_hit(amount)
		return false
	if invuln_time > 0.0 or is_protected() or is_airborne() or dashing:
		return false
	var dealt := maxi(1, amount - hit_resistance)
	hearts = maxi(0, hearts - dealt)
	_pawn.play_hit()
	# Solo keeps the short hit invulnerability. In multiplayer only a respawn
	# grants invulnerability (spawn protection), so a hit here adds none.
	if hit_grants_invuln:
		invuln_time = 1.7
	hit_taken.emit(hearts)
	if hearts <= 0:
		downed = true
		active = false
		running = false
		if aiming:
			aiming = false
			aiming_changed.emit(false)
		crouched = false
		aim_pitch = 0.0
		strafe_holding = false
		velocity = Vector3.ZERO
		current_velocity = Vector3.ZERO
		for dot in _aim_dots:
			dot.visible = false
		standing_cover = null
		standing_car = null
		knocked_down = false
		_knockdown_time = 0.0
		# Go limp: the kid ragdolls away from the snowball (no direction: falls
		# backward). Normalise the visual first so the skeleton is at unit scale
		# and upright when the ragdoll captures its bone world poses. The dead
		# body leaves the standing collision layers and mask so neither rivals nor
		# the kid's own ragdoll hit the empty standing capsule; the ragdoll bodies
		# are the physical body now.
		_visual.scale = Vector3.ONE
		_visual.position = Vector3.ZERO
		_visual.rotation.x = 0.0
		_visual.rotation.z = 0.0
		_landing_resolve_pending = false
		if _body_shape != null:
			_body_shape.position.y = BODY_CENTER_Y
		collision_layer = 0
		collision_mask = 0
		var launch := KidRagdoll.knock_launch(from_dir, -facing, KidRagdoll.KNOCK_SPEED, KidRagdoll.KNOCK_LIFT)
		_pawn.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)
	elif knockdown:
		_start_knockdown(from_dir)
	return true


## Car run-over knockdown: lose the heart already taken by take_hit(), go
## limp into a short ragdoll and get back up after KNOCKDOWN_TIME.
func _start_knockdown(from_dir: Vector3) -> void:
	knocked_down = true
	_knockdown_time = KNOCKDOWN_TIME
	invuln_time = maxf(invuln_time, KNOCKDOWN_INVULN)
	if crouched:
		crouched = false
		crouched_changed.emit(false)
	running = false
	if aiming:
		aiming = false
		aiming_changed.emit(false)
	aim_pitch = 0.0
	strafe_holding = false
	dashing = false
	dash_t = 0.0
	dash_dir = Vector3.ZERO
	jumping = false
	jump_t = 0.0
	_landing_resolve_pending = false
	standing_cover = null
	standing_car = null
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	for dot: MeshInstance3D in _aim_dots:
		dot.visible = false
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y
	collision_layer = 0
	collision_mask = 0
	var launch := KidRagdoll.knock_launch(from_dir, -facing, KidRagdoll.KNOCK_SPEED, KidRagdoll.KNOCK_LIFT)
	_pawn.start_ragdoll(launch[0] as Vector3, launch[1] as Vector3)


## Shoved by a mall shopper: ragdoll and get up, with NO heart loss and no
## hit feedback. Returns true when the shove started.
func apply_push(from_dir: Vector3) -> bool:
	if not active or downed or knocked_down:
		return false
	if invuln_time > 0.0 or is_protected() or is_airborne() or dashing:
		return false
	var dir := from_dir
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = -facing
	_start_knockdown(dir.normalized())
	return true


## Stand back up where the ragdoll came to rest (after a car run-over).
func _recover_from_knockdown() -> void:
	var hip := global_position
	if _pawn.is_ragdolled():
		hip = _pawn.ragdoll_hip_position()
	var support := 0.0
	if surface_provider.is_valid():
		var raw: Variant = surface_provider.call(Vector3(hip.x, global_position.y, hip.z), global_position.y)
		if raw is float or raw is int:
			support = maxf(0.0, float(raw))
	global_position = Vector3(hip.x, support, hip.z)
	if lane_bounds:
		global_position.x = clampf(global_position.x, -6.45, 6.45)
		global_position.z = minf(global_position.z, 12.0)
	knocked_down = false
	_knockdown_time = 0.0
	standing_car = null
	standing_cover = null
	jumping = false
	jump_t = 0.0
	velocity = Vector3.ZERO
	current_velocity = Vector3.ZERO
	_pawn.stop_ragdoll()
	collision_layer = 2
	collision_mask = BODY_MASK
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	_visual.scale = Vector3.ONE
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE
	invuln_time = maxf(invuln_time, 1.0)
	_land_squash = 1.0
	_det_a.reset()
	_det_b.reset()
	_pawn.reset_anim()


# -- Presentation -------------------------------------------------------------

func _animate(delta: float) -> void:
	# Leg IK only while standing on the ground: the Jump clip and the ragdoll
	# stay untouched.
	_pawn.set_leg_ik_enabled(active and not downed and not knocked_down and not jumping)
	if downed or knocked_down:
		# Knocked out or knocked down by a car: the ragdoll drives the skeleton.
		# Keep the ground shadow under the tumbling body and hide the throw hand
		# and aim helpers.
		_visual.visible = true
		if _body_shape != null:
			_body_shape.position.y = BODY_CENTER_Y
		_held_ball.visible = false
		for dot: MeshInstance3D in _aim_dots:
			dot.visible = false
		if is_instance_valid(_shadow):
			var hip := _pawn.ragdoll_hip_position()
			_shadow.global_position = Vector3(hip.x, _shadow.global_position.y, hip.z)
			_shadow.scale = Vector3.ONE
		return

	var speed_now := current_velocity.length()
	var moving := active and speed_now > 0.5
	var stride := clampf(speed_now / WALK_SPEED, 0.0, 1.4)

	# Blend tree: Idle <-> Run by speed, plus the Crouch and Aim loops. The
	# clips carry the bob, crouch squash and landing squash now.
	var move_amount := clampf(speed_now / RUN_SPEED, 0.0, 1.0) * 1.15 if moving else 0.0
	if dashing:
		move_amount = 1.0
	_pawn.drive_anim_smooth(clampf(move_amount, 0.0, 1.0), 1.0 if crouched else 0.0, 1.0 if aiming else 0.0, delta)
	_pawn.set_knockout(0.0)

	# A small extra landing pop on top of the Jump clip.
	var target_scale := Vector3.ONE
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - delta * 5.0)
		var sq := sin(_land_squash * PI) * 0.05
		target_scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
	_visual.scale = _visual.scale.lerp(target_scale, 1.0 - exp(-14.0 * delta))

	# Turn the model toward the facing direction.
	var target_yaw := atan2(-facing.x, -facing.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
	# A small speed lean adds to the lean already baked in the Run clip.
	var target_lean := -0.04 * clampf(stride, 0.0, 1.0) if moving else 0.0
	if dashing:
		target_lean = -0.38
	elif aiming:
		target_lean = -0.02
	_visual.rotation.x = lerp_angle(_visual.rotation.x, target_lean, 1.0 - exp(-10.0 * delta))
	_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))

	# Jump arc: the kid model and its capsule collider rise together while the
	# Jump clip tucks and lands; the ground shadow stays on the street and
	# shrinks as the kid gets higher.
	var jump_h := 0.0
	if jumping:
		jump_h = JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)
	_visual.position.y = jump_h
	if _body_shape != null:
		_body_shape.position.y = BODY_CENTER_Y + jump_h
	var jump_ratio := jump_h / JUMP_HEIGHT
	_shadow.position = Vector3(0.0, 0.03, 0.0)
	_shadow.scale = Vector3.ONE * (1.0 - 0.30 * jump_ratio)

	# The held snowball marks the throw hand.
	_held_ball.visible = active and (aiming or _throw_anim > 0.45)

	# Hit invulnerability blink.
	if invuln_time > 0.0 and active:
		_visual.visible = fmod(_time, 0.14) < 0.085
	else:
		_visual.visible = true

	# Dotted aim arc: dots follow the real aimed-throw flight (18 m/s, gravity
	# 9.8 m/s^2) starting at the hand. B alone: tilting up shows a higher, longer
	# arc. B + A: the dots trace the lob that lands at aim_distance.
	var arc_start := to_local(hand_position())
	var arc_v := aim_dir * AIMED_THROW_SPEED
	var arc_step := 0.055
	var arc_first := 0.09
	if aiming and strafe_holding:
		var vy := aim_v_y()
		var flight := (vy + sqrt(maxf(0.0, vy * vy + 2.0 * AIM_GRAVITY * maxf(0.0, arc_start.y)))) / AIM_GRAVITY
		flight = maxf(flight, 0.25)
		arc_step = flight / float(_aim_dots.size() + 1)
		arc_first = arc_step
	for i in _aim_dots.size():
		var dot := _aim_dots[i]
		var t := arc_first + float(i) * arc_step
		var arc_pos := arc_start + arc_v * t + Vector3(0.0, -0.5 * AIM_GRAVITY * t * t, 0.0)
		if active and aiming and arc_pos.y > 0.08:
			dot.visible = true
			dot.position = arc_pos
			var s := (1.0 - float(i) * 0.032) * (1.0 + 0.12 * sin(_time * 9.0 - float(i) * 0.55))
			dot.scale = Vector3.ONE * s
		else:
			dot.visible = false


## Height of the current jump arc above the takeoff floor.
func _jump_curve() -> float:
	if not jumping:
		return 0.0
	return JUMP_HEIGHT * 4.0 * jump_t * (1.0 - jump_t)


func has_shield() -> bool:
	return shield_kind != "" and shield_hp > 0


## Wear a nearby physics prop (trash can or box) as a shield. The prop is
## consumed; the shield lasts until its HP runs out (boxes also soak up snow).
func _wear_shield(prop: PhysicsProp) -> void:
	if prop == null or not is_instance_valid(prop) or not prop.is_liftable():
		return
	shield_kind = "trashcan" if prop.kind == PhysicsProp.Kind.TRASHCAN else "box"
	shield_max_hp = SHIELD_TRASHCAN_HP if shield_kind == "trashcan" else SHIELD_BOX_HP
	shield_hp = shield_max_hp
	shield_wetness = 0.0
	prop.take_for_shield()
	_near_lift_prop = null
	_lift_prompt = ""
	_refresh_shield_visual()
	shield_changed.emit(shield_kind, shield_hp, shield_max_hp, shield_wetness)


func _refresh_shield_visual() -> void:
	if _shield_visual == null:
		return
	_shield_visual.visible = has_shield()
	_shield_visual.rotation = Vector3.ZERO
	if _shield_trash != null:
		_shield_trash.visible = shield_kind == "trashcan"
	if _shield_box != null:
		_shield_box.visible = shield_kind == "box"


func _absorb_shield_hit(amount: int) -> void:
	if not has_shield():
		return
	shield_hp = maxi(0, shield_hp - maxi(1, amount))
	if shield_kind == "box":
		shield_wetness = minf(1.0, shield_wetness + SHIELD_BOX_HIT_WETNESS)
	shield_changed.emit(shield_kind, shield_hp, shield_max_hp, shield_wetness)
	if shield_hp <= 0 or (shield_kind == "box" and shield_wetness >= 1.0):
		_break_shield()
	else:
		_land_squash = 0.6
		_pawn.play_hit()


func _break_shield() -> void:
	var lost := shield_kind
	shield_kind = ""
	shield_hp = 0
	shield_max_hp = 0
	shield_wetness = 0.0
	_refresh_shield_visual()
	shield_changed.emit("", 0, 0, 0.0)
	shield_broken.emit(lost)


func _clear_shield_silent() -> void:
	shield_kind = ""
	shield_hp = 0
	shield_max_hp = 0
	shield_wetness = 0.0
	_near_lift_prop = null
	_lift_prompt = ""
	_refresh_shield_visual()


func _update_shield(delta: float) -> void:
	if not has_shield():
		return
	if shield_kind == "box":
		shield_wetness = minf(1.0, shield_wetness + SHIELD_BOX_WET_RATE * delta)
		_shield_emit_timer += delta
		if _shield_emit_timer >= 0.2:
			_shield_emit_timer = 0.0
			shield_changed.emit(shield_kind, shield_hp, shield_max_hp, shield_wetness)
		if shield_wetness >= 1.0:
			_break_shield()
	if _shield_visual != null and _shield_visual.visible:
		# Slight wet sag on a box shield.
		_shield_visual.rotation.z = sin(_time * 18.0) * 0.02 if shield_kind == "box" and shield_wetness > 0.5 else 0.0


func _update_lift_status() -> void:
	_near_lift_prop = null
	if not active or downed or not lift_enabled or has_shield():
		_lift_prompt = ""
		return
	var best := 2.0
	for node: Node in get_tree().get_nodes_in_group(PhysicsProp.GROUP):
		var prop := node as PhysicsProp
		if prop == null or not prop.is_liftable():
			continue
		if absf(prop.global_position.y - global_position.y) > 1.8:
			continue
		var flat := Vector2(prop.global_position.x - global_position.x, prop.global_position.z - global_position.z).length()
		if flat <= best and flat <= prop.half_extents().length() + 1.35:
			best = flat
			_near_lift_prop = prop
	if _near_lift_prop != null:
		_lift_prompt = "A: LIFT TRASHCAN" if _near_lift_prop.kind == PhysicsProp.Kind.TRASHCAN else "A: LIFT BOX"
	else:
		_lift_prompt = ""


## Prompt text for the HUD world prompt ("A: LIFT TRASHCAN" / "A: LIFT BOX").
func lift_prompt_text() -> String:
	return _lift_prompt if active and not downed and not has_shield() else ""


func lift_prompt_visible() -> bool:
	return lift_prompt_text() != ""


func _cover_alive(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.has_method("is_alive"):
		return false
	return bool(node.call("is_alive"))


func _cover_top(node: Node) -> float:
	if node is Cover:
		return (node as Cover).global_position.y + (node as Cover).collider_top()
	if node is PhysicsProp:
		return (node as PhysicsProp).top_y()
	return 0.0


func _cover_supports_xz(node: Node, point: Vector3, margin: float = 0.0) -> bool:
	if node is Cover:
		var cover := node as Cover
		var he := cover.half_extents()
		return absf(point.x - cover.global_position.x) <= he.x + margin and absf(point.z - cover.global_position.z) <= he.z + margin
	if node is PhysicsProp:
		return (node as PhysicsProp).supports_xz(point, margin)
	return false


## Jumping onto low cover: once the descending feet cross the top of a cover
## footprint the kid lands on top instead of being pushed out at ground level.
func _check_cover_landing(prev_feet: float) -> void:
	if not jumping or jump_t < 0.42:
		return
	var new_feet := global_position.y + _jump_curve()
	var best_node: Node = null
	var best_top := -1.0e9
	for node: Node in get_tree().get_nodes_in_group("cover"):
		if not _cover_alive(node) or not _cover_supports_xz(node, global_position, 0.12):
			continue
		var top := _cover_top(node)
		if top <= global_position.y + 0.06:
			continue
		if prev_feet >= top - 0.04 and new_feet <= top + 0.06 and top > best_top:
			best_top = top
			best_node = node
	if best_node == null:
		return
	jumping = false
	jump_t = 0.0
	standing_cover = best_node
	global_position.y = best_top
	_land_squash = 1.0
	_landing_resolve_pending = false
	current_velocity = Vector3(velocity.x, 0.0, velocity.z)


## Jumping onto a traffic car: once the descending feet cross the roof top
## while the kid is over the car, the kid lands on the roof and rides it.
func _check_car_landing(prev_feet: float) -> void:
	if not jumping or jump_t < 0.42:
		return
	var new_feet := global_position.y + _jump_curve()
	var best_car: TrafficCar = null
	var best_top := -1.0e9
	for node: Node in get_tree().get_nodes_in_group("traffic_cars"):
		var car := node as TrafficCar
		if car == null or not is_instance_valid(car) or not car.supports_xz(global_position, 0.12):
			continue
		var top := car.top_y()
		if top < global_position.y - 0.25:
			continue
		if prev_feet >= top - 0.04 and new_feet <= top + 0.06 and top > best_top:
			best_top = top
			best_car = car
	if best_car == null:
		return
	jumping = false
	jump_t = 0.0
	standing_car = best_car
	global_position.y = best_top
	_land_squash = 1.0
	_landing_resolve_pending = false
	current_velocity = Vector3(velocity.x, 0.0, velocity.z)


## Ground height (world Y) under one foot for the leg IK: the car roof or cover
## top the kid stands on when the foot is over it, else the floor provider
## (mall floors, stairs, escalator, elevator), else the kid's feet level.
func leg_ground_at(foot_world: Vector3) -> float:
	if standing_car != null and is_instance_valid(standing_car) and standing_car.supports_xz(foot_world, 0.16):
		return standing_car.top_y()
	if standing_cover != null and _cover_alive(standing_cover) and _cover_supports_xz(standing_cover, foot_world, 0.16):
		return _cover_top(standing_cover)
	if surface_provider.is_valid():
		var raw: Variant = surface_provider.call(Vector3(foot_world.x, global_position.y, foot_world.z), global_position.y)
		if raw is float or raw is int:
			return maxf(0.0, float(raw))
	return global_position.y


## Feet height while grounded: the moving car roof being ridden (if still over
## its footprint, carried by the car's step), the cover top being stood on (if
## still over its footprint) or the floor provider's walkable height.
func _apply_ground_support() -> void:
	if standing_car != null:
		if downed or knocked_down or not is_instance_valid(standing_car) or not standing_car.supports_xz(global_position, 0.08):
			standing_car = null
		else:
			var car_step := standing_car.last_move_delta()
			global_position.x += car_step.x
			global_position.z += car_step.z
			global_position.y = standing_car.top_y()
			return
	if standing_cover != null:
		if not _cover_alive(standing_cover) or not _cover_supports_xz(standing_cover, global_position, 0.08):
			standing_cover = null
		else:
			global_position.y = _cover_top(standing_cover)
			return
	var support := 0.0
	if surface_provider.is_valid():
		var raw: Variant = surface_provider.call(Vector3(global_position.x, global_position.y, global_position.z), global_position.y)
		if raw is float or raw is int:
			support = maxf(0.0, float(raw))
	global_position.y = support


func aim_v_y() -> float:
	return aim_dir.y * AIMED_THROW_SPEED
