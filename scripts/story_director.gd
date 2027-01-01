class_name StoryDirector
extends Node
## Story Mode: "The Stolen Charity Fund". Runs on the gated Snowball Street
## neighborhood (the same builder as the Santa Hunt run), with the hideout
## locked to Snowball Mall for the story.
##
## Beats:
##   intro     - letterboxed cinematic: the Mall Santa took the charity jar
##               and went into hiding like the wanted felon he is.
##   explore   - three witnesses stand in different districts: Milo in South
##               Gate (a0), Rosa in Maple Row Center (a2) and Sam in Station
##               Square (a5). Talk to them with A; their speech bubble keeps
##               the clue. Clues are OPTIONAL: the kid can fight Mall Santa
##               with zero, one, two or all three clues.
##   clues_done- all three clues found (flavour only).
##   search    - track Santa to his hideout. Wait for the hideout district's
##               wave to be cleared (and the sliding mall doors opened for the
##               mall) and walk up to the stage. Santa stays hidden until the
##               kid actually finds him.
##   confront  - Santa is cornered behind his Mall Cops: letterboxed
##               confrontation with Santa and the Mall Cops.
##   boss      - snowball fight against the Mall Santa and his Mall Cops
##               (cops halve the damage Santa takes while any of them stands).
##   ending    - letterboxed confession, the jar is returned, story_finished.
##   done      - Main shows the result screen.
##
## Dialogue lives in res://dialogues/story.dialogue and plays through
## DialogueManager.show_dialogue_balloon() (device input icons included).

signal story_finished

const STORY_PATH := "res://dialogues/story.dialogue"
const TALK_RANGE := 3.2
const HIDEOUT_TRIGGER_RANGE := 14.0
const SANTA_HP := 44
const NPC_DEFS: Array[Dictionary] = [
	{"name": "Milo", "palette": 2, "cue": "npc_kid", "clue": "He ran north with a red sack, dragging his boots like a guilty man!", "district": "a0"},
	{"name": "Rosa", "palette": 4, "cue": "npc_shop", "clue": "He paid with charity coins and asked which gate leads to the mall.", "district": "a2"},
	{"name": "Sam", "palette": 3, "cue": "npc_skater", "clue": "He slipped behind the mall doors... or doubled back to Cedar Lane. Check the mall first!", "district": "a5"},
]

var stage := "intro"
var clues := 0
var cinematic_active := false

var _main: Node
var _player: Player
var _hud: GameHUD
var _camera: FollowCamera
var _actors_root: Node3D
var _neighborhood: Neighborhood
var _dialogue: DialogueResource
var _npcs: Array[StoryNpc] = []
var _santa: SantaBoss = null
var _active_balloon: Node = null
var _busy := false
var _santa_hits := 0
var _finished_emitted := false
var _overlay: CinematicOverlay
var _credits: CreditsRoll = null
var _icons: Node


func begin(main_node: Node, player_node: Player, hud_node: GameHUD, camera_node: FollowCamera, actors_root: Node3D, neighborhood_node: Neighborhood) -> void:
	_main = main_node
	_player = player_node
	_hud = hud_node
	_camera = camera_node
	_actors_root = actors_root
	_neighborhood = neighborhood_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dialogue = load(STORY_PATH) as DialogueResource
	_icons = get_tree().root.get_node_or_null("InputIcons")
	_overlay = CinematicOverlay.new()
	add_child(_overlay)
	_spawn_npcs()
	if _icons != null and _icons.has_signal("icons_changed") and not _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.connect(_refresh_hint)
	_intro.call_deferred()


func _exit_tree() -> void:
	if _icons != null and is_instance_valid(_icons) and _icons.has_signal("icons_changed") and _icons.icons_changed.is_connected(_refresh_hint):
		_icons.icons_changed.disconnect(_refresh_hint)
	if _active_balloon != null and is_instance_valid(_active_balloon):
		_active_balloon.queue_free()
	_active_balloon = null
	if _camera != null and is_instance_valid(_camera) and _camera.has_method("end_shot"):
		_camera.end_shot()


func _refresh_hint() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay._refresh_hint()


func npcs() -> Array[StoryNpc]:
	return _npcs.duplicate()


func santa() -> SantaBoss:
	return _santa


## True while a talk balloon, confrontation or ending cinematic owns the kid.
func is_busy() -> bool:
	return _busy or cinematic_active or _active_balloon != null




func objective_text() -> String:
	match stage:
		"explore":
			var hideout_ready := false
			if _main != null and is_instance_valid(_main) and _main.has_method("hunt_hideout_ready"):
				hideout_ready = bool(_main.call("hunt_hideout_ready"))
			if hideout_ready:
				return "FIND SANTA'S HIDEOUT  •  CLUES OPTIONAL  %d / 3" % clues
			return "CLUES  %d / 3  •  FIND THE WITNESSES IN THE DISTRICTS" % clues
		"clues_done":
			return "CLUES  3 / 3"
		"search":
			var keys := 0
			if _main != null and is_instance_valid(_main):
				keys = int(_main.get("_keys"))
			return "FIND SANTA'S HIDEOUT  •  KEYS %d  •  CLUES OPTIONAL %d / 3" % [keys, clues]
		"confront":
			return "CAUGHT UP WITH THE MALL SANTA"
		"boss":
			var hp := 0
			var max_hp := SANTA_HP
			var cops := 0
			if _santa != null and is_instance_valid(_santa):
				hp = _santa.hp
				max_hp = _santa.max_hp
			if _main != null and is_instance_valid(_main) and _main.has_method("_cops_alive_count"):
				cops = int(_main.call("_cops_alive_count"))
			if cops > 0:
				return "DEFEAT THE MALL SANTA  •  %d / %d HP  •  COPS %d GUARDING" % [hp, max_hp, cops]
			return "DEFEAT THE MALL SANTA  •  %d / %d HP  •  GUARD DOWN" % [hp, max_hp]
		"ending":
			return "THE CHARITY FUND IS SAFE"
	return "THE STOLEN CHARITY FUND"


## Main forwards every frame while the story is running (and the kid is active).
## allow_talk is false while the A press that skipped the solo respawn countdown
## is held, so that press cannot also start a witness talk on the first frame
## back.
func update(_delta: float, allow_talk: bool = true) -> void:
	if _finished_emitted or _busy or cinematic_active or get_tree().paused:
		return
	if _active_balloon != null or not _playing() or _player == null:
		return
	if stage == "explore" or stage == "search":
		_update_explore(allow_talk)
		# Clues are optional: once the hideout district is cleared the kid can
		# walk up to Santa even without talking to every witness.
		if not _busy and _player.active:
			_update_search()


func _playing() -> bool:
	if _main == null or not is_instance_valid(_main):
		return false
	if int(_main.get("state")) != 0:
		return false
	if bool(_main.get("match_over")):
		return false
	return true


# -- Intro ---------------------------------------------------------------------

func _intro() -> void:
	stage = "intro"
	_busy = true
	if _player != null:
		_player.set_active(false)
	await _run_cinematic(["intro"], "THE STOLEN CHARITY FUND")
	if _finished_emitted:
		return
	stage = "explore"
	_busy = false
	if _playing() and _player != null and not _player.downed and _player.hearts > 0:
		_player.set_active(true)
	if _hud != null:
		_hud.show_toast("Clear each district, take its giant key, open gates, and talk to the three witnesses (A)", 3.6)


# -- Explore: witness clues ----------------------------------------------------

func _update_explore(allow_talk: bool = true) -> void:
	var nearest: StoryNpc = null
	var best := TALK_RANGE
	for npc: StoryNpc in _npcs:
		if not is_instance_valid(npc) or npc.talked:
			if is_instance_valid(npc):
				npc.set_prompt_shown(false)
			continue
		var d := Vector2(npc.global_position.x - _player.global_position.x, npc.global_position.z - _player.global_position.z).length()
		if d <= best:
			best = d
			nearest = npc
	for npc: StoryNpc in _npcs:
		if is_instance_valid(npc):
			npc.set_prompt_shown(npc == nearest)
	if nearest != null and allow_talk and _player.active and not _player.aiming and Input.is_action_just_pressed("button_a") and not Input.is_action_pressed("button_b"):
		_talk_to(nearest)


func _talk_to(npc: StoryNpc) -> void:
	if _busy or (stage != "explore" and stage != "search") or npc == null or not is_instance_valid(npc) or npc.talked:
		return
	_busy = true
	npc.set_prompt_shown(false)
	if _player != null:
		_player.set_active(false)
	# Turn both toward each other before the camera punches in, so the talk
	# frames faces instead of backs.
	_face_towards(npc, _player)
	_face_towards(_player, npc)
	# Phantom Camera punch-in: frame the witness and the kid while they talk.
	_begin_dialogue_shot(npc, _player)
	await _say(npc.cue, false)
	_end_dialogue_shot()
	if _finished_emitted or not is_instance_valid(npc):
		_busy = false
		return
	npc.talked = true
	npc.set_speech(npc.clue_text, 0.0)
	clues += 1
	if _hud != null:
		_hud.show_toast("CLUE FOUND  %d / 3" % clues, 2.0)
	if _main != null and _main.has_method("_story_sound"):
		_main.call("_story_sound", "heart", 1.1)
	if clues >= _npcs.size():
		stage = "clues_done"
		var narrator: Node3D = _player if _player != null and is_instance_valid(_player) else npc
		_begin_dialogue_shot(narrator, npc)
		await _say("clues_done", false)
		_end_dialogue_shot()
		if _finished_emitted:
			_busy = false
			return
		stage = "search"
		_busy = false
		if _playing() and _player != null and not _player.downed:
			_player.set_active(true)
		if _hud != null:
			_hud.show_toast("Search the neighborhood for Santa's hideout. The mall is his likeliest spot!", 3.4)
		return
	_busy = false
	if _playing() and _player != null and not _player.downed:
		_player.set_active(true)


func _spawn_npcs() -> void:
	if _actors_root == null:
		return
	for i in NPC_DEFS.size():
		var def: Dictionary = NPC_DEFS[i]
		var npc := StoryNpc.new()
		npc.name = "Witness_%s" % str(def["cue"])
		npc.setup(str(def["name"]), int(def["palette"]), str(def["cue"]), str(def["clue"]), _camera)
		npc.position = _npc_spot(str(def["district"]), i)
		_actors_root.add_child(npc)
		if _player != null:
			npc.face_point(_player.global_position)
		_npcs.append(npc)


# -- Search for the hidden Santa -----------------------------------------------

func _update_search() -> void:
	if _main == null or not is_instance_valid(_main) or _neighborhood == null:
		return
	if not bool(_main.call("hunt_hideout_ready")):
		return
	var target := _neighborhood.hideout_center()
	var d := Vector2(target.x - _player.global_position.x, target.z - _player.global_position.z).length()
	var reach := d <= HIDEOUT_TRIGGER_RANGE
	if reach and _neighborhood.hideout_district() == "mall":
		# The mall hideout is the final boss room on the top floor: Santa only
		# comes out once the kid has cleared every mall shop and reached it.
		var target_y := target.y
		var mall := _neighborhood.mall_complex()
		reach = mall != null and mall.is_inside_mall(_player.global_position) and absf(_player.global_position.y - target_y) <= 3.5
	if reach and _player.active and not _player.downed:
		_begin_confrontation()


func _npc_spot(district_id: String, index: int) -> Vector3:
	if _neighborhood == null:
		return Vector3(3.0, 0.0, 34.0 - float(index) * 14.0)
	var gates: Array[Gate] = _neighborhood.gates()
	var center := _neighborhood.district_center(district_id)
	var options: Array[Vector3] = []
	var slots: Array[Vector3] = _neighborhood.wave_slots(district_id)
	if slots.size() > 6:
		options.append(slots[slots.size() - 1])
	options.append(center + Vector3(3.0, 0.0, 5.5))
	options.append(center + Vector3(-5.0, 0.0, 4.0))
	options.append(center + Vector3(5.0, 0.0, -4.0))
	for pos: Vector3 in options:
		var clear_of_gates := true
		for gate: Gate in gates:
			if gate == null or not is_instance_valid(gate):
				continue
			if Vector2(pos.x - gate.position.x, pos.z - gate.position.z).length() < 8.0:
				clear_of_gates = false
				break
		if clear_of_gates:
			return pos
	return center + Vector3(3.0, 0.0, 5.5)


# -- Confrontation and boss ----------------------------------------------------

func _begin_confrontation() -> void:
	if _busy or (stage != "search" and stage != "explore"):
		return
	_busy = true
	stage = "confront"
	for npc: StoryNpc in _npcs:
		if is_instance_valid(npc):
			npc.set_prompt_shown(false)
	if _player != null:
		_player.set_active(false)
	if _main != null and _main.has_method("_story_spawn_boss"):
		_main.call("_story_spawn_boss", _neighborhood.hideout_district() if _neighborhood != null else "mall")
	if _main != null:
		_santa = _main.get("santa") as SantaBoss
	if _hud != null:
		_hud.show_toast("YOU FOUND SANTA'S HIDEOUT!", 2.2)
	if _main != null and _main.has_method("_story_sound"):
		_main.call("_story_sound", "wave", 0.9)
	await _run_cinematic(["santa_confront", "cops_intro"], "SANTA'S HIDEOUT")
	if _finished_emitted:
		return
	if _main != null and _main.has_method("_story_set_boss_active"):
		_main.call("_story_set_boss_active", true)
	if _santa != null and is_instance_valid(_santa):
		_santa.target = _player
		_santa.target_provider = Callable(self, "_santa_target")
	stage = "boss"
	_busy = false
	if _playing() and _player != null and not _player.downed:
		_player.set_active(true)


func _santa_target(_from: Vector3) -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	return null


func _on_santa_throw(origin: Vector3, target_pos: Vector3, speed: float) -> void:
	if stage != "boss" or _santa == null or not is_instance_valid(_santa):
		return
	if not _playing() or _player == null or not _player.active:
		return
	if _main != null:
		_main.call("_spawn_boss_lob", origin, target_pos, speed, 2, 1.35)


func _on_santa_hit(_attacker_peer: int, _damage: int, _hp_left: int) -> void:
	_santa_hits += 1


## Main forwards hits on the story Santa here after it spawned him.
func bind_santa(boss: SantaBoss) -> void:
	_santa = boss


func _on_santa_defeated(pos: Vector3) -> void:
	if stage != "boss":
		return
	stage = "ending"
	_busy = true
	if _player != null:
		_player.set_active(false)
	if _hud != null:
		_hud.show_toast("THE MALL SANTA IS CAUGHT!", 2.2)
	if _main != null and _main.has_method("_story_puff"):
		_main.call("_story_puff", pos + Vector3(0.0, 1.2, 0.0))
	if _main != null and _main.has_method("_story_sound"):
		_main.call("_story_sound", "win", 1.0)
	await get_tree().create_timer(0.45).timeout
	if _finished_emitted:
		return
	await _run_cinematic(["santa_defeat"], "THE CHARITY FUND IS SAFE")
	if _finished_emitted:
		return
	# The final cutscene is over: dim the boss room, roll the complete credits
	# over the screen, and only then show the game end screen.
	await _run_credits_roll()
	if _finished_emitted:
		return
	stage = "done"
	_busy = false
	_finished_emitted = true
	story_finished.emit()


# -- Dialogue Manager balloons -------------------------------------------------

## Show a cue from story.dialogue with the game's balloon. With cinematic on,
## Start skips the whole balloon at once (letterboxed scenes).
## Show one cue. Returns true when the player skipped it with Start.
func _say(cue: String, cinematic: bool) -> bool:
	if _dialogue == null:
		return false
	var balloon: Node = DialogueManager.show_dialogue_balloon(_dialogue, cue, [])
	if balloon == null:
		return false
	var parent := balloon.get_parent()
	if parent != null and _main != null and is_instance_valid(_main) and parent != _main:
		balloon.reparent(_main)
	if cinematic:
		balloon.set("allow_skip", true)
	_active_balloon = balloon
	var skipped := false
	if balloon.has_signal("finished"):
		skipped = bool(await balloon.finished)
	_active_balloon = null
	return skipped


## Phantom Camera punch-in helpers: frame the speakers while a dialogue
## balloon or a letterboxed story cinematic is on screen, then hand the view
## back to the gameplay camera.
## Turn `actor` toward `target` for a dialogue or cutscene shot. Players expose
## face_towards(), witnesses and Santa expose face_point().
func _face_towards(actor: Node3D, target: Node3D) -> void:
	if actor == null or not is_instance_valid(actor) or target == null or not is_instance_valid(target):
		return
	# Aim at the target's camera/focus point when it has one (a knocked-out
	# Santa's ragdoll hip instead of his old standing spot).
	var target_pos := target.global_position
	if target.has_method("camera_focus_position"):
		var focus_value: Variant = target.call("camera_focus_position")
		if focus_value is Vector3:
			target_pos = focus_value as Vector3
	if actor.has_method("face_towards"):
		actor.call("face_towards", target_pos)
	elif actor.has_method("face_point"):
		actor.call("face_point", target_pos)


func _begin_dialogue_shot(speaker: Node3D, listener: Node3D = null) -> void:
	_face_towards(speaker, listener)
	_face_towards(listener, speaker)
	if _camera != null and is_instance_valid(_camera) and _camera.has_method("begin_dialogue_shot"):
		_camera.begin_dialogue_shot(speaker, listener)


func _end_dialogue_shot() -> void:
	if _camera != null and is_instance_valid(_camera) and _camera.has_method("end_dialogue_shot"):
		_camera.end_dialogue_shot()


func _begin_cinematic_shot_for(_cue: String) -> void:
	if _camera == null or not is_instance_valid(_camera) or not _camera.has_method("begin_cinematic_shot"):
		return
	var player_ok := _player != null and is_instance_valid(_player)
	var santa_ok := _santa != null and is_instance_valid(_santa)
	# Stage the talk: the kid turns to Santa and Santa turns to the kid (once he
	# is knocked out his ragdoll lies where it fell). The camera shots then
	# stand in front of the faces instead of behind the actors. Santa waits
	# inactive/frozen during the confrontation cinematic, so check is_defeated()
	# (the real knock-out) instead of is_knocked_out(), which also reports
	# inactive bosses.
	var santa_fallen := santa_ok and _santa.is_defeated()
	if player_ok and santa_ok:
		_face_towards(_player, _santa)
		if not santa_fallen:
			_face_towards(_santa, _player)
	if santa_ok and not santa_fallen:
		_camera.begin_cinematic_shot(_santa, _player if player_ok else null, "two_shot" if player_ok else "close_up")
	elif player_ok and santa_ok:
		_camera.begin_cinematic_shot(_player, _santa, "two_shot")
	elif player_ok:
		_camera.begin_cinematic_shot(_player, null, "close_up")


func _end_cinematic_shot() -> void:
	if _camera != null and is_instance_valid(_camera) and _camera.has_method("end_cinematic_shot"):
		_camera.end_cinematic_shot()


func _run_cinematic(cues: Variant, title: String) -> void:
	cinematic_active = true
	if _hud != null:
		_hud.visible = false
	_overlay.show_title(title)
	await get_tree().process_frame
	var list: Array = cues as Array if cues is Array else [cues]
	for cue_variant: Variant in list:
		var cue := str(cue_variant)
		# Phantom Camera punches in on the characters for this cue. Start
		# skips the whole letterboxed scene, including follow-up cues such as
		# the Mall Cops briefing after the Santa confrontation.
		_begin_cinematic_shot_for(cue)
		var skipped := await _say(cue, true)
		_end_cinematic_shot()
		if skipped:
			break
	_end_cinematic_shot()
	_overlay.hide_now()
	cinematic_active = false
	if _hud != null:
		_hud.visible = true


## Dim the frozen boss room and roll the full credits. The HUD stays hidden
## until the roll ends; StoryDirector keeps the kid inactive for the whole roll.
func _run_credits_roll() -> void:
	if _hud != null:
		_hud.visible = false
	_credits = CreditsRoll.new()
	_credits.name = "CreditsRoll"
	add_child(_credits)
	_credits.start()
	await _credits.finished
	if _credits != null and is_instance_valid(_credits):
		_credits.queue_free()
	_credits = null
	if _hud != null:
		_hud.visible = true


## True while the end credits overlay is rolling.
func credits_rolling() -> bool:
	return _credits != null and is_instance_valid(_credits) and _credits.is_rolling()


## The active end credits overlay (null when not rolling).
func credits_overlay() -> CreditsRoll:
	return _credits if _credits != null and is_instance_valid(_credits) else null


## True while the letterbox bars and cinematic title are on screen.
func cinematic_showing() -> bool:
	return _overlay != null and is_instance_valid(_overlay) and _overlay.is_showing()


func cinematic_title() -> String:
	return _overlay.title_text() if _overlay != null and is_instance_valid(_overlay) else ""
