extends SceneTree
## Mall upgrade shop checks: the shop keeper is a real animated NPC (rigged
## PlayerPawn, behind the counter, greets with a wave/speech, no static
## shop_clerk blockout) and the shop overlay has a working paid reroll option.
##
## Run as a scene (autoloads like Game/InputIcons must exist):
##   godot --headless --path . res://tests/shop_check.tscn
##
## Prints `SHOP_CHECK checks=<N> fails=<M>` as the last line. Exit code 0 =
## all checks passed, 1 = at least one failed.

static func make_runner(tree: SceneTree) -> Variant:
	return ShopHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	if runner.has_method("run_all"):
		await runner.run_all()
	quit(int(runner.exit_code))


class ShopHarness:
	extends RefCounted

	var tree: SceneTree
	var checks := 0
	var fails := 0
	var exit_code := 0
	var _fail_lines: Array[String] = []

	func _init(p_tree: SceneTree) -> void:
		tree = p_tree

	func _check(name: String, ok: bool, detail: String = "") -> void:
		checks += 1
		if ok:
			return
		fails += 1
		_fail_lines.append(name if detail == "" else "%s (%s)" % [name, detail])

	func _frames(n: int) -> void:
		for i in n:
			await tree.process_frame

	func run_all() -> void:
		await _check_shopkeeper_room()
		await _check_overlay()
		_check_upgrades()
		print("SHOP_CHECK checks=%d fails=%d" % [checks, fails])
		if fails > 0:
			for line: String in _fail_lines:
				print("FAIL  ", line)
		exit_code = 0 if fails == 0 else 1

	func _check_shopkeeper_room() -> void:
		var packed := load("res://scenes/dungeon_rooms/mall_upgrade_shop.tscn") as PackedScene
		_check("upgrade shop scene loads", packed != null)
		if packed == null:
			return
		var room := packed.instantiate()
		_check("upgrade room is a DungeonRoom3D", room is DungeonRoom3D)
		tree.root.add_child(room)
		await _frames(3)
		var clerk := room.get_node_or_null("ShopClerk")
		_check("ShopClerk node exists", clerk != null)
		_check("ShopClerk is a Shopkeeper NPC", clerk is Shopkeeper)
		if clerk is Shopkeeper:
			var keeper := clerk as Shopkeeper
			_check("room.clerk() returns the keeper", room.call("clerk") == keeper)
			var pawn: PlayerPawn = keeper.pawn()
			_check("keeper uses the rigged PlayerPawn", pawn is PlayerPawn and pawn.model is KidModel)
			if pawn is PlayerPawn and pawn.model is KidModel:
				_check("keeper wears the green shop uniform", pawn.model.part_color("coat").is_equal_approx(Shopkeeper.UNIFORM_COAT) and pawn.model.part_color("hat").is_equal_approx(Shopkeeper.UNIFORM_HAT))
				_check("keeper has a visible model mesh", pawn.model.meshes.size() > 0 and pawn.model.meshes[0] is MeshInstance3D)
				_check("keeper has a ground shadow", pawn.shadow != null and pawn.shadow.visible)
			_check("keeper stands on the staff side of the counter", keeper.position.z >= -1.445 and keeper.position.z <= 0.0, "z=%.2f" % keeper.position.z)
			_check("keeper faces the shop entrance by default", is_zero_approx(keeper.home_yaw))
			_check("keeper has a warm shop light", keeper.get("_light") is OmniLight3D)
			# No static blockout prop left in the clerk or the room.
			var static_props: Array = keeper.find_children("Prop_shop_clerk", "", true, false)
			var room_props: Array = room.find_children("Prop_shop_clerk", "", true, false)
			_check("no static shop_clerk blockout prop is spawned", static_props.is_empty() and room_props.is_empty())
			# Greeting: speech bubble content and (when the clip exists) a wave.
			keeper.greet()
			_check("greet() starts a greeting (speech + cooldown)", float(keeper.get("_greet_cd")) > 0.0 and str(keeper.get("_speech_raw")) == Shopkeeper.GREET_LINE)
			var clip := ""
			if pawn != null and pawn.model != null:
				clip = pawn.model.victory_clip()
			_check("greet() plays the Victory_Wave clip when available", clip == "Victory_Wave" or not keeper.is_waving(), "clip='%s'" % clip)
			await _frames(2)
			# After the wave finishes the keeper returns to idle without errors.
			keeper.set("_wave_left", 0.01)
			await _frames(3)
			_check("keeper returns to idle after waving", not keeper.is_waving())
			_check("prompt has the default shop label", keeper.prompt_text().find("Upgrade Shop") >= 0 or not keeper.prompt_shown())
		tree.root.remove_child(room)
		room.queue_free()
		await _frames(2)

	func _check_overlay() -> void:
		var overlay := ShopOverlay.new()
		overlay.name = "ShopCheckOverlay"
		tree.root.add_child(overlay)
		await _frames(3)
		var bought: Array[int] = [-1]
		var bought_count := [0]
		var reroll_count := [0]
		var closed_count := [0]
		overlay.buy_requested.connect(func(idx: int) -> void:
			bought[0] = idx
			bought_count[0] += 1
		)
		overlay.reroll_requested.connect(func() -> void: reroll_count[0] += 1)
		overlay.closed.connect(func() -> void: closed_count[0] += 1)

		# Old 4-argument open_shop still works (free reroll default).
		var legacy: Array[String] = ["do_u_lift", "dash", "heart"]
		var legacy_prices: Array[int] = [18, 27, 36]
		overlay.open_shop(legacy, legacy_prices, 40)
		await _frames(2)
		_check("overlay opens with three offers (legacy call)", overlay.is_open() and overlay.offers().size() == 3 and overlay.prices() == legacy_prices and overlay.money() == 40)
		_check("legacy open_shop gives a free reroll", overlay.reroll_cost() == 0 and overlay.reroll_button() != null and overlay.reroll_button().text == "REROLL  FREE" and not overlay.reroll_button().disabled)
		overlay.close()
		_check("closing emits closed once", closed_count[0] == 1 and not overlay.is_open())

		# Paid reroll.
		overlay.open_shop(legacy, legacy_prices, 40, [], 10)
		await _frames(2)
		_check("reroll button shows the cost", overlay.reroll_cost() == 10 and overlay.reroll_button() != null and overlay.reroll_button().text.contains("10") and not overlay.reroll_button().disabled)
		var ring: Array = overlay.call("_nav_ring")
		_check("reroll button is in the controller focus ring", ring.has(overlay.reroll_button()))
		var hint := overlay.get("_hint_label") as RichTextLabel
		_check("shop shows a button hint row", hint != null and hint.text.strip_edges() != "")
		var buy_btn := overlay.buy_button(0)
		_check("first buy button shows its price and is enabled", buy_btn != null and not buy_btn.disabled and buy_btn.text.contains("18"))
		if buy_btn != null:
			buy_btn.pressed.emit()
		_check("buy button requests its card index", bought[0] == 0 and bought_count[0] == 1)
		overlay.reroll_button().pressed.emit()
		_check("reroll button requests a reroll", reroll_count[0] == 1)

		# Main swaps the stock after a successful reroll.
		var fresh: Array[String] = ["heart", "rapid", "speed"]
		var fresh_prices: Array[int] = [18, 27, 36]
		overlay.refresh_shop(fresh, fresh_prices, 30, [false, true, false], 15)
		await _frames(2)
		_check("refresh_shop swaps offers and prices", overlay.offers() == fresh and overlay.prices() == fresh_prices and overlay.money() == 30)
		_check("refresh_shop keeps sold flags per new slot", not overlay.is_sold(0) and overlay.is_sold(1) and not overlay.is_sold(2))
		_check("refresh_shop updates the reroll price", overlay.reroll_cost() == 15 and overlay.reroll_button().text.contains("15") and not overlay.reroll_button().disabled)
		var sold_btn := overlay.buy_button(1)
		_check("sold slot shows SOLD and is disabled", sold_btn != null and sold_btn.disabled and sold_btn.text == "SOLD")
		var slot2 := overlay.buy_button(2)
		_check("new slot 2 buy button is enabled for $36 with $30... disabled above price, enabled after money", slot2 != null and slot2.disabled)
		# Not enough money: reroll disabled and button press does nothing.
		overlay.refresh_shop(fresh, fresh_prices, 5, [false, false, false], 15)
		await _frames(2)
		_check("reroll disables when money is below the price", overlay.reroll_button().disabled and overlay.buy_button(0).disabled)
		overlay.reroll_button().pressed.emit()
		_check("disabled reroll does not emit reroll_requested", reroll_count[0] == 1)
		# refresh(money, sold) re-enables what is affordable.
		overlay.refresh(60, [false, true, false])
		await _frames(2)
		_check("refresh(money, sold) re-enables reroll and affordable cards", not overlay.reroll_button().disabled and not overlay.buy_button(0).disabled and overlay.is_sold(1) and overlay.money() == 60)
		overlay.focus_default()
		await _frames(1)
		overlay.close()
		_check("second close emits closed", closed_count[0] == 2 and not overlay.is_open())
		tree.root.remove_child(overlay)
		overlay.queue_free()
		await _frames(2)

	func _check_upgrades() -> void:
		_check("shop reroll price starts at $10", Upgrades.shop_reroll_cost(0) == 10)
		_check("shop reroll price grows by $5 each time", Upgrades.shop_reroll_cost(1) == 15 and Upgrades.shop_reroll_cost(3) == 25)
		var stock_prices := Upgrades.shop_prices(3)
		_check("shop stock prices are 18/27/36", stock_prices.size() == 3 and stock_prices[0] == 18 and stock_prices[1] == 27 and stock_prices[2] == 36, str(stock_prices))
		var rng := RandomNumberGenerator.new()
		rng.seed = 12345
		var current: Array = ["heart", "damage", "resistance"]
		var rolled := Upgrades.roll_wave_upgrades(rng, [], 3, current)
		var overlap := 0
		for id: String in rolled:
			if current.has(id):
				overlap += 1
		_check("reroll excludes the current offers when the pool allows", rolled.size() == 3 and overlap == 0, "rolled=%s" % str(rolled))
		var dup := false
		for i in rolled.size():
			for j in range(i + 1, rolled.size()):
				if rolled[i] == rolled[j]:
					dup = true
		_check("reroll offers are distinct", not dup)
		# Even with a tiny pool left, roll_wave_upgrades still returns count cards.
		var almost_all: Array = []
		for id2: String in Upgrades.UPGRADE_IDS:
			if not ["heart", "damage"].has(id2):
				almost_all.append(id2)
		var filled := Upgrades.roll_wave_upgrades(rng, almost_all, 3, ["heart", "damage"])
		_check("reroll falls back to a full offer list when few cards remain", filled.size() == 3)
