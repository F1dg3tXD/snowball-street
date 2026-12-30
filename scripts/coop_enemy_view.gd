class_name CoopEnemyView
extends Node3D
## Client-side puppet for a co-op rival kid. The host simulates the rival
## kids; every snapshot (id, position, facing, knocked out) updates this view.
## It joins "coop_enemy_views" so homing snowballs chase it, but damage is only
## applied on the host.

var enemy_id := 0
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var down := false
var gone := false
var hostile := true
var hp := 1
var move_speed := 0.0

var _pawn: PlayerPawn
var _model: KidModel
var _name_label: Label3D
var _signal_light: OmniLight3D = null
var _is_cop := false
var _visual_root: Node3D = null
var _time := 0.0
var _down_t := 0.0
var _spawn_scale := 0.05
var _last_pos := Vector3.ZERO
var _last_state_msec := 0


## Call before adding to the tree. kind is "rival" or "cop" (mall cop).
func setup(p_id: int, palette_index: int, p_name: String = "Rival", kind: String = "rival") -> void:
	enemy_id = p_id
	name = "CoopEnemyView_%d" % p_id
	set_meta("palette_index", palette_index)
	set_meta("display_name", p_name)
	set_meta("kind", kind)
	_is_cop = kind == "cop"


func _ready() -> void:
	add_to_group("coop_enemy_views")
	_last_pos = target_pos
	_last_state_msec = Time.get_ticks_msec()
	var palette_index := int(get_meta("palette_index", 2))
	if _is_cop:
		_visual_root = Node3D.new()
		_visual_root.name = "Visual"
		add_child(_visual_root)
		var cop_model := MallCopModel.new()
		cop_model.name = "MallCopModel"
		_visual_root.add_child(cop_model)
		cop_model.ensure_built()
		cop_model.apply_cop_colors()
		_model = cop_model
	else:
		_pawn = PlayerPawn.new()
		_pawn.name = "Pawn"
		add_child(_pawn)
		_pawn.apply_palette(palette_index)
		_pawn.ensure_built()
		_model = _pawn.model
	_signal_light = OmniLight3D.new()
	_signal_light.name = "RivalLight"
	_signal_light.light_color = Enemy.SIGNAL_LIGHT_COLOR
	_signal_light.light_energy = Enemy.SIGNAL_LIGHT_ENERGY
	_signal_light.omni_range = Enemy.SIGNAL_LIGHT_RANGE
	_signal_light.position = Vector3(0.0, 1.15, 0.0)
	add_child(_signal_light)
	_name_label = Label3D.new()
	_name_label.name = "Tag"
	_name_label.text = str(get_meta("display_name", "Rival"))
	_name_label.font_size = 38
	_name_label.pixel_size = 0.0050
	_name_label.outline_size = 12
	_name_label.modulate = Color("9fd8ff")
	_name_label.outline_modulate = Color("0b1730")
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.position = Vector3(0.0, 2.2, 0.0)
	add_child(_name_label)
	global_position = target_pos
	scale = Vector3.ONE * _spawn_scale


## Also accepts the host snapshot fields (pos, yaw, down, hp).
func apply_snapshot(snap: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var new_pos: Vector3 = snap.get("pos", target_pos) as Vector3
	var elapsed := float(now - _last_state_msec) / 1000.0
	if elapsed > 0.004:
		move_speed = lerpf(move_speed, Vector2(new_pos.x - _last_pos.x, new_pos.z - _last_pos.z).length() / elapsed, 0.5)
	target_pos = new_pos
	_last_pos = new_pos
	_last_state_msec = now
	target_yaw = float(snap.get("yaw", target_yaw))
	hp = int(snap.get("hp", hp))
	var now_down := bool(snap.get("down", down))
	if now_down and not down:
		_down_t = 0.0
		if _model != null:
			_model.play_hit()
	down = now_down
	if down:
		move_speed = 0.0


func signal_light() -> OmniLight3D:
	return _signal_light


func is_cop_view() -> bool:
	return _is_cop


func is_knocked_out() -> bool:
	return down or gone


## Visual only: the host owns rival hit points.
func take_hit(_damage: int, _dir: Vector3 = Vector3.ZERO) -> bool:
	return false


func despawn() -> void:
	gone = true
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	if gone:
		return
	if _pawn == null:
		return
	var blend := 1.0 - exp(-12.0 * delta)
	global_position = global_position.lerp(target_pos, blend)
	if float(Time.get_ticks_msec() - _last_state_msec) > 300.0:
		move_speed = lerpf(move_speed, 0.0, 1.0 - exp(-8.0 * delta))
	var visual: Node3D = _visual_root if _is_cop else _pawn.visual
	if _spawn_scale < 1.0:
		_spawn_scale = minf(1.0, _spawn_scale + delta * 3.2)
		scale = Vector3.ONE * _spawn_scale
	if down:
		_down_t += delta
		_model.drive_anim(0.0, 0.0, 0.0)
		_model.set_knockout(clampf(_down_t / 0.4, 0.0, 1.0))
		scale = Vector3.ONE * clampf(1.0 - (_down_t - 1.35) / 0.5, 0.0, 1.0)
		if _down_t >= 1.85:
			despawn()
		return
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, blend)
	var move_amount := clampf(move_speed / Player.RUN_SPEED, 0.0, 1.0) * 1.15 if move_speed > 0.6 else 0.0
	_model.drive_anim_smooth(clampf(move_amount, 0.0, 1.0), 0.0, 0.0, delta)
	_model.set_knockout(0.0)

