extends Node
## Focused headless checks for multiplayer physics-object sync: prop snapshot
## and remote transform/removal, cover damage/destroy without sync loops,
## hidden mall pickup sync keys, and RemotePlayer worn shield rendering.
##
## Run with:
##   godot --headless --path . res://tests/physics_sync_check.tscn
## Exit code 0 = all checks passed.

var _checks := 0
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS  ", msg)
	else:
		_fails += 1
		printerr("FAIL  ", msg)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	await get_tree().process_frame
	var temp_config := OS.get_temp_dir().path_join("snowball_street_physics_sync_config.cfg")
	PlayerConfig.use_config_path(temp_config)
	var replay_dir := OS.get_temp_dir().path_join("snowball_street_physics_sync_replays_%d" % OS.get_process_id())
	ReplayStore.dir_override = replay_dir
	ReplayStore.highlights_dir_override = replay_dir.path_join("highlights")
	DirAccess.make_dir_recursive_absolute(replay_dir)
	Game.mode = Game.Mode.SOLO
	Game.map_id = "street"
	Game.game_mode = GameModes.COOP
	Game.map_seed = 12345

	var packed := load("res://main.tscn") as PackedScene
	var main := packed.instantiate()
	add_child(main)
	await _frames(6)
	check(main.get("neighborhood") != null and main.get("player") != null, "solo Santa Hunt Main builds the neighborhood and player")
	var player := main.get("player") as Player
	check(player != null and player.has_signal("prop_pushed"), "Player exposes the prop_pushed signal for co-op push relay")
	var rec: Dictionary = main.call("_new_mp_record", "Peer", null)
	check(rec.has("shield") and str(rec.get("shield", "x")) == "", "multiplayer player records carry a default empty shield")

	# ---- PhysicsProp snapshot + remote state/removal -------------------------
	var props := get_tree().get_nodes_in_group(PhysicsProp.GROUP)
	check(props.size() >= 1, "the generated neighborhood has physics props (%d)" % props.size())
	if props.size() >= 1:
		var prop := props[0] as PhysicsProp
		var key := str(main.call("_physics_key", prop))
		check(key != "", "prop resolves to a stable network key (%s)" % key)
		var snap: Array = main.call("_coop_props_snapshot")
		var entry_ok := false
		for e_v: Variant in snap:
			if e_v is Dictionary:
				var ed := e_v as Dictionary
				if str(ed.get("key", "")) == key and ed.get("pos", null) is Vector3 and ed.get("rot", null) is Quaternion and ed.get("vel", null) is Vector3 and int(ed.get("hp", 0)) > 0:
					entry_ok = true
					break
		check(entry_ok, "co-op snapshot includes prop key, position, rotation, velocity and hp")
		var old_hp := prop.hp
		var target_pos := prop.global_position + Vector3(2.0, 0.0, 0.0)
		prop.apply_remote_state(target_pos, Quaternion.IDENTITY, Vector3.ZERO, old_hp - 1)
		check(prop.global_position.distance_to(target_pos) < 0.05 and prop.hp == maxi(1, old_hp - 1), "remote prop state snaps transform and applies host hp")
		main.call("_on_mp_physics_data", 2, "prop_removed", {"key": key, "reason": "held"})
		check(not prop.is_alive() and prop.is_queued_for_deletion(), "remote prop_removed reason held removes the local prop")
		check(bool((main.get("_coop_props_removed") as Dictionary).has(key)), "removed prop key is recorded for the co-op snapshot")
	if props.size() >= 2:
		var prop2 := props[1] as PhysicsProp
		var pkey2 := str(main.call("_physics_key", prop2))
		var snap_pos := prop2.global_position + Vector3(1.5, 0.0, -1.0)
		main.call("_apply_coop_physics", {"props": [{"key": pkey2, "pos": snap_pos, "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "hp": 1}], "props_removed": {}, "covers_damaged": [], "covers_removed": [], "shop_pickups_taken": []})
		check(prop2.global_position.distance_to(snap_pos) < 0.05 and prop2.hp == 1, "client snapshot apply moves a prop and applies host hp")
		var predicted_pos := prop2.global_position + Vector3(2.5, 0.0, 0.0)
		var pending_pushes: Dictionary = main.get("_pending_prop_push") as Dictionary
		pending_pushes[pkey2] = {"impulse": Vector3(5.0, 0.0, 0.0)}
		main.call("_apply_coop_physics", {"props": [{"key": pkey2, "pos": predicted_pos, "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "hp": 1}], "props_removed": {}, "covers_damaged": [], "covers_removed": [], "shop_pickups_taken": []})
		check(prop2.global_position.distance_to(predicted_pos) > 0.5, "client snapshot does not snap back a locally pushed prop while its push is pending")
		pending_pushes.erase(pkey2)
		var synced_pos := prop2.global_position + Vector3(1.2, 0.0, 0.0)
		main.call("_apply_coop_physics", {"props": [{"key": pkey2, "pos": synced_pos, "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "hp": 1}], "props_removed": {}, "covers_damaged": [], "covers_removed": [], "shop_pickups_taken": []})
		check(prop2.global_position.distance_to(synced_pos) < 0.05, "client snapshot applies again once the pending push is cleared")
	var street_prop: PhysicsProp = null
	var street_key := ""
	for node: Node in props:
		var p := node as PhysicsProp
		if p == null or p == props[0]:
			continue
		var k := str(main.call("_physics_key", p))
		if k != "" and not k.contains("Mall"):
			street_prop = p
			street_key = k
			break
	if street_prop == null:
		for node2: Node in props:
			var p2 := node2 as PhysicsProp
			if p2 != null and p2 != props[0]:
				street_prop = p2
				street_key = str(main.call("_physics_key", p2))
				break
	if street_prop != null:
		check(main.call("_find_prop_by_key", street_key) == street_prop, "prop key lookup finds the matching prop")
		# Solo Santa Hunt opens on a story pause; physics runs in the multiplayer
		# match, so unpause around the step check.
		var was_paused := get_tree().paused
		get_tree().paused = false
		main.call("_on_mp_physics_data", 2, "prop_push", {"key": street_key, "impulse": Vector3(6.0, 0.0, 0.0)})
		var immediate_vx := street_prop.linear_velocity.x
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(immediate_vx > 0.4 or street_prop.linear_velocity.x > 0.4, "host applies a client prop push impulse (vx %.2f -> %.2f)" % [immediate_vx, street_prop.linear_velocity.x])
		get_tree().paused = was_paused

	# ---- Destructible cover remote damage/destroy without signal loops ------
	var covers: Array[Cover] = []
	for node: Node in get_tree().get_nodes_in_group("cover"):
		var c := node as Cover
		if c != null and c.is_alive() and c.is_destructible():
			covers.append(c)
	check(covers.size() >= 1, "the generated neighborhood has destructible cover (%d)" % covers.size())
	if covers.size() >= 1:
		var cover := covers[0]
		var ckey := str(main.call("_physics_key", cover))
		var hit_events := [0]
		cover.destroyed.connect(func(_c: Cover, _p: Vector3) -> void: hit_events[0] += 1)
		var old_cover_hp := cover.hp
		cover.apply_remote_hp(maxi(1, old_cover_hp - 1))
		check(cover.hp == maxi(1, old_cover_hp - 1) and cover.is_alive() and hit_events[0] == 0, "remote cover damage lowers hp without emitting destroyed")
		if covers.size() >= 2:
			var cover2 := covers[1]
			cover2.apply_remote_hp(cover2.hp - 1)
			var dmg_snap: Array = main.call("_coop_covers_damaged_snapshot")
			var dmg_ok := false
			for dv: Variant in dmg_snap:
				if dv is Dictionary and str((dv as Dictionary).get("key", "")) == str(main.call("_physics_key", cover2)):
					dmg_ok = true
					break
			check(dmg_ok, "co-op snapshot lists damaged covers with hp")
			var cover2_key := str(main.call("_physics_key", cover2))
			main.call("_on_mp_physics_data", 2, "cover_removed", {"key": cover2_key})
			check(not cover2.is_alive(), "remote cover_removed destroys the local cover")
			check(bool((main.get("_coop_covers_removed") as Dictionary).has(cover2_key)), "removed cover key is recorded for the co-op snapshot")
		cover.apply_remote_destroy()
		check(not cover.is_alive() and hit_events[0] == 0, "remote cover destroy plays out without emitting the local destroyed signal")

	# ---- Hidden mall pickup sync key/removal --------------------------------
	var mall := main.call("_mall_complex") as MallComplex
	check(mall != null, "the neighborhood builds its mall complex")
	if mall != null:
		var picks: Array = mall.hidden_pickups()
		check(picks.size() >= 1, "the mall hides collectibles (%d)" % picks.size())
		if picks.size() >= 1:
			var target := picks[0] as Dictionary
			var ppos := target.get("position", Vector3.ZERO) as Vector3
			var pkey := str(main.call("_pickup_key", ppos))
			var before_count := mall.hidden_pickup_count()
			main.call("_on_shop_pickup_taken", str(target.get("kind", "")), str(target.get("card_id", "")), ppos)
			check((main.get("_coop_shop_pickups_taken") as Dictionary).has(pkey), "hidden pickup take records a rounded key for the snapshot")
			if mall.has_method("remove_shop_pickup_near"):
				check(mall.hidden_pickup_count() == maxi(0, before_count - 1), "pickup take removes the matching pickup on this peer")

	# ---- Hidden pickup feedback banner ---------------------------------------
	var hud := main.get("hud") as GameHUD
	var chosen_card := ""
	for cid: String in Upgrades.UPGRADE_IDS:
		if not player.cards.has(cid):
			chosen_card = cid
			break
	if player != null and hud != null and chosen_card != "":
		player.set_active(true)
		var got_card := bool(main.call("_try_collect_mall_pickup", "card", chosen_card))
		check(got_card and player.cards.has(chosen_card), "hidden shop card pickup grants the card and returns true")
		if hud.has_method("show_pickup_card"):
			var pickup_panel := hud.get("_pickup_panel") as Control
			var pickup_title := hud.get("_pickup_title") as Label
			check(pickup_panel != null and pickup_panel.visible and pickup_title != null and pickup_title.text == Upgrades.card_name(chosen_card), "collecting a hidden card shows a banner naming the card picked up")

	# ---- RemotePlayer worn shield visuals ------------------------------------
	var remote := RemotePlayer.new()
	remote.setup(2, "Buddy", 1)
	add_child(remote)
	await _frames(2)
	remote.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": "trashcan"})
	var shield_node := remote.get("_shield_visual") as Node3D
	var trash_node := remote.get("_shield_trash") as Node3D
	var box_node := remote.get("_shield_box") as Node3D
	check(remote.shield == "trashcan" and shield_node != null and shield_node.visible and trash_node != null and trash_node.visible and box_node != null and not box_node.visible, "remote player state shows a worn trashcan shield")
	remote.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": "box"})
	check(remote.shield == "box" and shield_node.visible and box_node.visible and not trash_node.visible, "remote player state swaps to a worn box shield")
	remote.apply_state({"pos": Vector3(1.0, 0.0, 2.0), "yaw": 0.0, "shield": ""})
	check(remote.shield == "" and shield_node != null and not shield_node.visible, "remote player state hides the shield when it breaks or drops")
	remote.queue_free()
	await _frames(1)

	main.queue_free()
	await _frames(2)
	PlayerConfig.use_config_path("")
	ReplayStore.dir_override = ""
	ReplayStore.highlights_dir_override = ""
	if FileAccess.file_exists(temp_config):
		DirAccess.remove_absolute(temp_config)
	print("PHYSICS_SYNC_CHECK checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
