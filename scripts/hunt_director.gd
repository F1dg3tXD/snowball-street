class_name HuntDirector
extends Node
## Solo Santa Hunt cutscenes. Letterboxed cinematic dialogue through the
## Dialogue Manager balloon (dialogues/hunt.dialogue): the intro setup, the
## first gate opening, the hideout boss reveal and the ending. Main freezes
## the kid and the tree pauses for the balloon; Start skips the whole balloon.
##
## Online co-op runs skip these cutscenes (a local pause would desync the
## host and clients); the same beats are shown there as HUD toasts.

const DIALOGUE_PATH := "res://dialogues/hunt.dialogue"

var _main: Node
var _player: Player
var _hud: GameHUD
var _dialogue: DialogueResource
var _overlay: CinematicOverlay
var _active_balloon: Node = null
var _icons: Node
var _busy := false
var _intro_done := false
var _gate_cine_done := false
var _boss_intro_done := false
var _ending_done := false


func begin(main_node: Node, player_node: Player, hud_node: GameHUD) -> void:
	_main = main_node
	_player = player_node
	_hud = hud_node
	name = "HuntDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dialogue = load(DIALOGUE_PATH) as DialogueResource
	_overlay = CinematicOverlay.new()
	add_child(_overlay)
	_icons = get_tree().root.get_node_or_null("InputIcons")
	if _icons != null and _icons.has_signal("icons_changed") and not _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.connect(_refresh_hint)
	_intro.call_deferred()


func _exit_tree() -> void:
	if _icons != null and is_instance_valid(_icons) and _icons.has_signal("icons_changed") and _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.disconnect(_refresh_hint)
	if _active_balloon != null and is_instance_valid(_active_balloon):
		_active_balloon.queue_free()
	_active_balloon = null


func _refresh_hint() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay._refresh_hint()


func showing() -> bool:
	return _overlay != null and is_instance_valid(_overlay) and _overlay.is_showing()


func cinematic_title() -> String:
	return _overlay.title_text() if _overlay != null and is_instance_valid(_overlay) else ""


func active_balloon() -> Node:
	return _active_balloon


func _say(cue: String, cinematic: bool) -> void:
	if _dialogue == null:
		return
	var balloon: Node = DialogueManager.show_dialogue_balloon(_dialogue, cue, [])
	if balloon == null:
		return
	var parent := balloon.get_parent()
	if parent != null and _main != null and is_instance_valid(_main) and parent != _main:
		balloon.reparent(_main)
	if cinematic:
		balloon.set("allow_skip", true)
	_active_balloon = balloon
	if balloon.has_signal("finished"):
		await balloon.finished
	_active_balloon = null


func _run_cinematic(cue: String, title: String) -> void:
	if _hud != null:
		_hud.visible = false
	_overlay.show_title(title)
	await get_tree().process_frame
	await _say(cue, true)
	_overlay.hide_now()
	if _hud != null:
		_hud.visible = true


func _intro() -> void:
	if _intro_done:
		return
	_intro_done = true
	_busy = true
	if _player != null and is_instance_valid(_player):
		_player.set_active(false)
	await _run_cinematic("hunt_intro", "SANTA HUNT")
	_busy = false
	if _player != null and is_instance_valid(_player) and not _player.downed and _player.hearts > 0:
		_player.set_active(true)
	if _hud != null:
		_hud.show_toast("CLEAR SOUTH GATE  •  TAKE THE GIANT KEY  •  OPEN A GATE", 3.2)


## First gate of the run: a short letterboxed beat explains branching and keys.
func on_first_gate_opened() -> void:
	if _gate_cine_done or _busy or _intro_done and not _is_intro_finished():
		return
	_gate_cine_done = true
	_busy = true
	if _player != null and is_instance_valid(_player):
		_player.set_active(false)
	await _run_cinematic("hunt_gate", "A GATE OPENS")
	_busy = false
	if _player != null and is_instance_valid(_player) and not _player.downed and _player.hearts > 0:
		_player.set_active(true)


func _is_intro_finished() -> bool:
	# The intro balloon pauses the tree, so a gate cannot be opened during it;
	# this is only a guard for direct test calls.
	return not _busy


## Boss reveal at the hideout. Calls `spawn_callback` once the cinematic ends.
func play_boss_intro(spawn_callback: Callable) -> void:
	if _boss_intro_done:
		spawn_callback.call()
		return
	_boss_intro_done = true
	_busy = true
	if _player != null and is_instance_valid(_player):
		_player.set_active(false)
	await _run_cinematic("hunt_boss", "SANTA'S HIDEOUT")
	_busy = false
	spawn_callback.call()


## Ending cinematic. Calls `finish_callback` once the balloon is skipped/read.
func play_ending(finish_callback: Callable) -> void:
	if _ending_done:
		finish_callback.call()
		return
	_ending_done = true
	_busy = true
	await _run_cinematic("hunt_ending", "SANTA CAUGHT!")
	_busy = false
	finish_callback.call()


## Mall-without-Santa trail hint.
func play_trail_hint() -> void:
	if _busy:
		return
	await _run_cinematic("hunt_trail", "COLD TRAIL")
