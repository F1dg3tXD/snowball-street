class_name TutorialDirector
extends Node
## Step-by-step tutorial for the solo "tutorial" mode (Training Yard map).
## Main owns one director per run and forwards the kid's actions to it. The
## director advances a short list of steps (move, jump, cover, throw, aim,
## homing shot, lob), shows each step on the HUD and asks Main to spawn passive
## practice targets that stand still, never throw and go down in one hit.

signal finished

const STEP_MOVE := 0
const STEP_JUMP := 1
const STEP_COVER := 2
const STEP_THROW := 3
const STEP_AIM := 4
const STEP_HOMING := 5
const STEP_LOB := 6

## Metres the kid must walk away from the start spot to clear the move step.
const MOVE_DISTANCE := 2.5
const THROW_TARGET_DISTANCE := 5.0
const HOMING_TARGET_DISTANCE := 8.0

const STEPS: Array[Dictionary] = [
	{
		"title": "MOVE",
		"text": "Walk forward with the D-pad / stick or WASD. On a phone, drag the left side of the screen.",
	},
	{
		"title": "JUMP",
		"text": "Double-tap A (X / K on a keyboard) to jump. A jump lets low snowballs pass under your feet.",
	},
	{
		"title": "COVER",
		"text": "Walk to the snowbank on the left and tap A (X / K) to crouch behind it. IN COVER blocks every snowball.",
	},
	{
		"title": "THROW",
		"text": "Face the rival kid ahead and tap B (Z / J) to throw a snowball. One hit knocks a rival kid out.",
	},
	{
		"title": "AIM",
		"text": "Hold B to aim over the shoulder. Left / right looks around, up / down tilts the throw. Release B to throw.",
	},
	{
		"title": "HOMING SHOT",
		"text": "Double-tap B: the snowball chases the nearest rival kid. It needs 6 seconds to recharge.",
	},
	{
		"title": "LOB",
		"text": "Hold B, then hold A (or slide your thumb from B to A). Up / down changes how far the lob lands. Release B to throw.",
	},
]

## Current step (0-based, -1 before begin()).
var step := -1
var complete := false
var _main: Node = null
var _player: Player = null
var _hud: GameHUD = null
var _spawn_pos := Vector3.ZERO
var _step_time := 0.0
var _target: Enemy = null
## Every practice target spawned this run (still standing or still fading).
var _targets: Array[Enemy] = []


## Main calls this once the kid exists. Starts on step 1.
func begin(main_node: Node, player_node: Player, hud_node: GameHUD) -> void:
	_main = main_node
	_player = player_node
	_hud = hud_node
	restart()


## Called on a restart: clears leftover targets and returns to step 1.
func restart() -> void:
	_remove_targets()
	complete = false
	step = -1
	_step_time = 0.0
	if _player != null:
		_spawn_pos = _player.global_position
	_advance()


## Remove the practice targets Main created for this tutorial.
func cleanup() -> void:
	_remove_targets()


## Forwarded by Main every frame while the tutorial is running.
func update(delta: float) -> void:
	if complete or step < 0 or _player == null:
		return
	_step_time += delta
	match step:
		STEP_MOVE:
			var moved := Vector2(_player.global_position.x - _spawn_pos.x, _player.global_position.z - _spawn_pos.z).length()
			if moved >= MOVE_DISTANCE:
				_advance()
		STEP_COVER:
			if _player.is_protected():
				_advance()


## Main forwards each solo throw. `mode_name` matches Player._throw(): normal,
## aimed or homing. `strafe` is true when A was held with B (lob).
func notify_throw(mode_name: String, strafe: bool) -> void:
	if complete or step < 0:
		return
	match step:
		STEP_THROW:
			if mode_name == "normal":
				_advance()
		STEP_AIM:
			if mode_name == "aimed" and not strafe:
				_advance()
		STEP_HOMING:
			if mode_name == "homing":
				_advance()
		STEP_LOB:
			if mode_name == "aimed" and strafe:
				_advance()


## Main forwards Player.jumped.
func notify_jump() -> void:
	if not complete and step == STEP_JUMP:
		_advance()


## Main forwards Enemy.defeated for a tutorial practice target.
func notify_target_down(enemy: Enemy) -> void:
	if enemy == _target:
		_target = null


func step_count() -> int:
	return STEPS.size()


func title() -> String:
	if step < 0 or step >= STEPS.size():
		return ""
	return str(STEPS[step].get("title", ""))


func prompt_text() -> String:
	if step < 0 or step >= STEPS.size():
		return ""
	return str(STEPS[step].get("text", ""))


## The passive practice target of the current step (null when there is none).
func target() -> Enemy:
	return _target


func _advance() -> void:
	# Practice targets stay standing when a step is cleared, so a ball that is
	# already in the air can still knock its target out.
	step += 1
	_step_time = 0.0
	if step >= STEPS.size():
		_remove_targets()
		complete = true
		if _hud != null:
			_hud.clear_tutorial_step()
		finished.emit()
		return
	_enter_step()


func _enter_step() -> void:
	if _hud != null:
		_hud.set_tutorial_step(step + 1, STEPS.size(), title(), prompt_text())
	match step:
		STEP_THROW:
			_spawn_target(THROW_TARGET_DISTANCE)
		STEP_HOMING:
			_spawn_target(HOMING_TARGET_DISTANCE)


func _spawn_target(distance: float) -> void:
	if _main == null or _player == null:
		return
	# A target left standing from an earlier step goes away when a new one is
	# needed, so the yard never fills up.
	_remove_targets()
	var spot := _main.call("tutorial_target_spot", distance) as Vector3
	_target = _main.call("_tutorial_spawn_target", spot) as Enemy
	if _target != null:
		_targets.append(_target)


func _remove_targets() -> void:
	for enemy_variant: Variant in _targets:
		var enemy := enemy_variant as Enemy
		if enemy != null and is_instance_valid(enemy) and not enemy.is_knocked_out():
			enemy.despawn()
	_targets.clear()
	_target = null
