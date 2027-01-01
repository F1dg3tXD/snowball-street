class_name TutorialDirector
extends Node
## Step-by-step tutorial for the solo "tutorial" mode (Training Yard map).
## Main owns one director per run and forwards the kid's actions to it. The
## director advances a short list of steps (move, jump, cover, throw, aim,
## homing shot, lob) and moves one training dummy (TrainingDummy) in front of
## the kid for the throwing lessons. The dummy takes any damage and never goes
## down, so no target is ever knocked out or freed while the tutorial runs.
##
## Coach Frost, a StoryNpc standing beside the kid, teaches every step with a
## speech bubble. His lines come from res://dialogues/tutorial.dialogue and
## show the button icons for the step ([input_dpad], [input_button_a],
## [input_button_b]) through InputIconText. The HUD keeps only the step chip
## (TUTORIAL • STEP n / 7 and the step title) so the coach's bubble is the
## lesson.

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
const TUTORIAL_DIALOGUE := "res://dialogues/tutorial.dialogue"
## Seconds the Phantom Camera holds its punch-in on Coach Frost and the kid
## when a lesson line appears, before returning to the gameplay view.
const COACH_SHOT_TIME := 1.6

## Fallback lines (also replace the dialogue file if it fails to load). The
## `cue` field matches a cue in res://dialogues/tutorial.dialogue.
const STEPS: Array[Dictionary] = [
	{
		"title": "MOVE",
		"cue": "move",
		"text": "Walk with [input_dpad]. On a phone, drag the left side of the screen.",
	},
	{
		"title": "JUMP",
		"cue": "jump",
		"text": "Tap [input_button_a] twice to jump! Low snowballs pass under your feet while you are in the air.",
	},
	{
		"title": "COVER",
		"cue": "cover",
		"text": "Run to the snowbank on the left and tap [input_button_a] to crouch. IN COVER blocks every snowball. Tap [input_button_a] again to stand.",
	},
	{
		"title": "THROW",
		"cue": "throw",
		"text": "Face the training dummy ahead and tap [input_button_b] to throw a snowball. The dummy never goes down, so throw as often as you like.",
	},
	{
		"title": "AIM",
		"cue": "aim",
		"text": "Hold [input_button_b] to aim over your shoulder. Move [input_dpad_left][input_dpad_right] to look around and [input_dpad_up][input_dpad_down] to tilt. Let go of [input_button_b] to throw.",
	},
	{
		"title": "HOMING SHOT",
		"cue": "homing",
		"text": "Double-tap [input_button_b] for a homing shot! The snowball chases the dummy, but it needs six seconds to recharge.",
	},
	{
		"title": "LOB",
		"cue": "lob",
		"text": "Hold [input_button_b], then hold [input_button_a]. Use [input_dpad_up][input_dpad_down] to set the distance, then let go of [input_button_b] to lob.",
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
## The single training dummy of the yard. Kept as an untyped value so a dummy
## that Main cleared on a restart is never cast while it is gone.
var _dummy: Variant = null
## Coach Frost, the StoryNpc that teaches the steps with speech bubbles.
var _coach: StoryNpc = null
var _dialogue: DialogueResource = null
var _coach_request := 0


## Main calls this once the kid exists. Starts on step 1.
func begin(main_node: Node, player_node: Player, hud_node: GameHUD) -> void:
	_main = main_node
	_player = player_node
	_hud = hud_node
	if ResourceLoader.exists(TUTORIAL_DIALOGUE):
		_dialogue = load(TUTORIAL_DIALOGUE) as DialogueResource
	restart()


## Called on a restart: Main clears the actors (the dummy and the coach too),
## so the director forgets them and returns to step 1.
func restart() -> void:
	_end_coach_shot()
	_dummy = null
	_coach = null
	_coach_request += 1
	complete = false
	step = -1
	_step_time = 0.0
	if _player != null:
		_spawn_pos = _player.global_position
	_ensure_coach()
	_advance()


## The coach character (null before begin() or after Main cleared actors).
func coach() -> StoryNpc:
	if is_instance_valid(_coach):
		return _coach
	return null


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


func step_count() -> int:
	return STEPS.size()


func title() -> String:
	if step < 0 or step >= STEPS.size():
		return ""
	return str(STEPS[step].get("title", ""))


func cue_for_step() -> String:
	if step < 0 or step >= STEPS.size():
		return ""
	return str(STEPS[step].get("cue", ""))


func prompt_text() -> String:
	if step < 0 or step >= STEPS.size():
		return ""
	return str(STEPS[step].get("text", ""))


## The training dummy of the current lesson (null before the THROW step or
## after a restart cleared it).
func target() -> TrainingDummy:
	if not is_instance_valid(_dummy):
		_dummy = null
	return _dummy as TrainingDummy


func _ensure_coach() -> void:
	if _main == null or _player == null or not _player.is_inside_tree():
		return
	if is_instance_valid(_coach) and _coach.is_inside_tree():
		return
	var spot := _spawn_pos + Vector3(2.2, 0.0, -1.4)
	spot.x = clampf(spot.x, -14.0, 14.0)
	spot.z = clampf(spot.z, -14.0, 14.0)
	spot.y = 0.0
	_coach = _main.call("_tutorial_spawn_coach", spot) as StoryNpc
	if _coach != null:
		_coach.face_point(_spawn_pos)


## Load the coach's line for `cue` from the dialogue file and show it in his
## speech bubble. Late replies (the player already cleared the step) are
## dropped so the bubble always matches the current step.
func _show_coach_line(cue: String, fallback: String, for_step: int) -> void:
	if not is_instance_valid(_coach):
		return
	_coach_request += 1
	var token := _coach_request
	var text := fallback
	if _dialogue != null and cue != "":
		var line: DialogueLine = await _dialogue.get_next_dialogue_line(cue, [])
		if line != null:
			text = str(line.text)
	if token != _coach_request or not is_instance_valid(_coach):
		return
	if not complete and for_step != step:
		return
	_coach.set_speech(text, 0.0)
	# Phantom Camera punch-in: hold a close two shot on the Coach and the kid
	# while the lesson line appears, then hand the view back to gameplay.
	_coach_line_shot(token)


func _advance() -> void:
	# The dummy stays where it is when a step is cleared, so a ball that is
	# already in the air still has something to hit.
	step += 1
	_step_time = 0.0
	if step >= STEPS.size():
		complete = true
		_coach_request += 1
		_end_coach_shot()
		if _hud != null:
			_hud.clear_tutorial_step()
		finished.emit()
		return
	_enter_step()


func _enter_step() -> void:
	if _hud != null:
		_hud.set_tutorial_step(step + 1, STEPS.size(), title(), "")
	_ensure_coach()
	_show_coach_line(cue_for_step(), prompt_text(), step)
	match step:
		STEP_THROW:
			_place_dummy(THROW_TARGET_DISTANCE)
		STEP_HOMING:
			_place_dummy(HOMING_TARGET_DISTANCE)


## Move the training dummy `distance` metres ahead of the kid. One dummy lasts
## the whole tutorial: a snowball can never knock it out or make it go away.
func _tutorial_camera() -> FollowCamera:
	if _main != null and is_instance_valid(_main):
		var cam: Variant = _main.get("camera")
		if cam is FollowCamera:
			return cam as FollowCamera
	return null


## Punch in on the Coach and the kid for COACH_SHOT_TIME seconds. `token` is
## the coach-line request id: if a newer line (or the end of the tutorial)
## took over, the old timer leaves the newer shot alone.
func _coach_line_shot(token: int) -> void:
	if not is_instance_valid(_coach):
		return
	var cam := _tutorial_camera()
	if cam == null or not cam.has_method("begin_dialogue_shot"):
		return
	cam.begin_dialogue_shot(_coach, _player, {"duration": 0.3})
	await get_tree().create_timer(COACH_SHOT_TIME).timeout
	if token == _coach_request and is_instance_valid(cam) and cam.has_method("end_dialogue_shot"):
		cam.end_dialogue_shot()


func _end_coach_shot() -> void:
	var cam := _tutorial_camera()
	if cam != null and cam.has_method("end_dialogue_shot"):
		cam.end_dialogue_shot()


func _exit_tree() -> void:
	_end_coach_shot()


func _place_dummy(distance: float) -> void:
	if _main == null or _player == null:
		return
	var spot := _main.call("tutorial_target_spot", distance) as Vector3
	if not is_instance_valid(_dummy):
		_dummy = _main.call("_tutorial_spawn_dummy", spot)
	var dummy := _dummy as TrainingDummy
	if dummy != null:
		dummy.place(spot, _player)
