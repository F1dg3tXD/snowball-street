extends SceneTree
## Mini-map verification harness for Snowball Street (neighborhood grid +
## mall floor mode + HUD wrappers).
##
## Run either way:
##   godot --headless --path . -s tests/minimap_check.gd
##   godot --headless --path . res://tests/minimap_check.tscn
##
## Prints `MINIMAP_CHECK checks=<N> fails=<M>` as the last line. Exit code 0 =
## all checks passed, 1 = at least one failed.

static func make_runner(tree: SceneTree) -> Variant:
	return MinimapHarness.new(tree)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Variant = make_runner(self)
	await runner.run_all()
	quit(int(runner.exit_code))


class MinimapHarness:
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

	func _mock_mall_layout(floor_i: int = 1, cleared: bool = false) -> Dictionary:
		return {
			"floor": floor_i,
			"floor_count": 3,
			"bounds": Rect2(-48.0, -60.0, 96.0, 120.0),
			"rects": [
				{"kind": "walk", "x0": -44.0, "z0": -56.0, "x1": 44.0, "z1": 56.0, "label": "", "cleared": false},
				{"kind": "hole", "x0": 0.0, "z0": -6.0, "x1": 12.0, "z1": 6.0, "label": "", "cleared": false},
				{"kind": "lobby", "x0": -12.0, "z0": 36.0, "x1": 12.0, "z1": 60.0, "label": "LOBBY", "cleared": false},
				{"kind": "shop", "x0": -36.0, "z0": -48.0, "x1": -24.0, "z1": -42.0, "label": "", "cleared": false},
				{"kind": "store", "x0": -36.0, "z0": -50.0, "x1": -24.0, "z1": -48.0, "label": "", "cleared": false},
				{"kind": "combat", "x0": 12.0, "z0": -36.0, "x1": 36.0, "z1": -12.0, "label": "MERRY ARCADE", "cleared": cleared},
				{"kind": "combat", "x0": -36.0, "z0": -12.0, "x1": -12.0, "z1": 12.0, "label": "COZY TRAINS", "cleared": false},
				{"kind": "upgrade", "x0": 12.0, "z0": 12.0, "x1": 36.0, "z1": 36.0, "label": "UPGRADE", "cleared": false},
				{"kind": "boss", "x0": -36.0, "z0": -56.0, "x1": 12.0, "z1": -36.0, "label": "SANTA", "cleared": false},
				{"kind": "stair", "x0": -12.0, "z0": -24.0, "x1": 0.0, "z1": -12.0, "label": "STAIRS", "cleared": false},
				{"kind": "escalator", "x0": 0.0, "z0": -24.0, "x1": 12.0, "z1": -12.0, "label": "ESC", "cleared": false},
				{"kind": "elevator", "x0": 36.0, "z0": 0.0, "x1": 44.0, "z1": 12.0, "label": "LIFT", "cleared": false},
			],
			"entrances": [
				{"x": -30.0, "z": -46.0, "dx": 0.0, "dz": -1.0, "kind": "store", "label": "TOY TOWER"},
				{"x": -30.0, "z": -48.0, "dx": -1.0, "dz": 0.0, "kind": "store", "label": "COZY TRAINS"},
				{"x": 0.0, "z": 56.0, "dx": 0.0, "dz": -1.0, "kind": "entrance", "label": "MAIN ENTRANCE"},
			],
		}

	func _run_all() -> void:
		var mm := Minimap.new()
		mm.name = "CheckMinimap"
		mm.size = Vector2(190.0, 188.0)
		tree.root.add_child(mm)
		await _frames(2)

		# ---- Neighborhood mode still works --------------------------------
		var revealed := {Vector2i(1, 1): true}
		var completed := {Vector2i(2, 2): true}
		var danger := {Vector2i(3, 3): true}
		mm.set_state(revealed, completed, danger, Vector2i(1, 1), 0.25, {Vector2i(1, 1): "GATE"})
		_check("neighborhood: undiscovered/revealed states", mm.cell_state(Vector2i(0, 0)) == "undiscovered" and mm.cell_state(Vector2i(1, 1)) == "revealed")
		_check("neighborhood: completed/danger states", mm.cell_state(Vector2i(2, 2)) == "completed" and mm.cell_state(Vector2i(3, 3)) == "danger")
		_check("neighborhood: colours unchanged", Minimap.cell_color("completed") == Minimap.COLOR_COMPLETED and Minimap.cell_color("danger") == Minimap.COLOR_DANGER and Minimap.cell_color("revealed") == Minimap.COLOR_VISITED and Minimap.cell_color("undiscovered") == Minimap.COLOR_UNDISCOVERED)
		_check("neighborhood: not in mall mode", not mm.is_mall_mode())
		_check("neighborhood: reveal animation starts", mm.is_animating())

		# ---- Mall mode basics ---------------------------------------------
		var layout := _mock_mall_layout(1, false)
		mm.set_mall_state(layout, Vector2(4.0, 8.0), 0.5)
		_check("mall: enters mall mode", mm.is_mall_mode())
		_check("mall: floor stored", mm.mall_floor() == 1)
		_check("mall: layout rect count", mm.mall_layout().get("rects", []).size() == 12)
		_check("mall: bounds preserved", (mm.mall_layout().get("bounds", null) as Rect2) == Rect2(-48.0, -60.0, 96.0, 120.0))
		_check("mall: player local stored", mm.mall_player_local().is_equal_approx(Vector2(4.0, 8.0)))
		_check("mall: player yaw stored", is_equal_approx(mm.mall_player_yaw_local(), 0.5))
		_check("mall: entrances preserved and normalized", (mm.mall_layout().get("entrances", []) as Array).size() == 3 and (mm.mall_entrances() as Array).size() == 3 and is_equal_approx(float(((mm.mall_entrances() as Array)[0] as Dictionary).get("dz", 0.0)), -1.0))
		_check("mall: reveal animation cleared on enter", not mm.is_animating())
		_check("mall: cleared combat colour is green", Minimap.mall_kind_color("combat", true) == Minimap.COLOR_MALL_COMBAT_CLEARED and Minimap.mall_kind_color("combat", false) == Minimap.COLOR_MALL_COMBAT)
		_check("mall: kind colours distinct", Minimap.mall_kind_color("walk") != Minimap.mall_kind_color("shop") and Minimap.mall_kind_color("shop") != Minimap.mall_kind_color("combat") and Minimap.mall_kind_color("boss") == Minimap.MALL_KIND_COLORS["boss"] and Minimap.mall_kind_color("unknown_kind") == Minimap.mall_kind_color("walk"))
		await _frames(2)

		# Player update + cleared change triggers redraw state update.
		mm.set_mall_state(_mock_mall_layout(1, true), Vector2(-6.0, 14.0), -1.2)
		_check("mall: player update stored", mm.mall_player_local().is_equal_approx(Vector2(-6.0, 14.0)) and is_equal_approx(mm.mall_player_yaw_local(), -1.2))
		_check("mall: cleared flag updated", bool((mm.mall_layout().get("rects", []) as Array)[5].get("cleared", false)))
		await _frames(2)

		# Entrance arrows: direction normalization and layout-change detection.
		var moved := _mock_mall_layout(1, false)
		(moved["entrances"] as Array)[0] = {"x": -28.0, "z": -46.0, "dx": 6.0, "dz": -8.0, "kind": "store", "label": "TOY TOWER"}
		mm.set_mall_state(moved, Vector2(4.0, 8.0), 0.5)
		var moved_e: Dictionary = (mm.mall_entrances() as Array)[0]
		_check("mall: entrance change updates layout and normalizes arrow direction", is_equal_approx(float(moved_e.get("x", 0.0)), -28.0) and absf(Vector2(float(moved_e.get("dx", 0.0)), float(moved_e.get("dz", 0.0))).length() - 1.0) < 0.001 and float(moved_e.get("dx", 0.0)) > 0.59 and float(moved_e.get("dz", 0.0)) < -0.79)
		var zero_layout := _mock_mall_layout(1, false)
		(zero_layout["entrances"] as Array)[0] = {"x": 1.0, "z": 2.0, "dx": 0.0, "dz": 0.0, "kind": "store", "label": ""}
		mm.set_mall_state(zero_layout, Vector2(4.0, 8.0), 0.5)
		var zero_e: Dictionary = (mm.mall_entrances() as Array)[0]
		_check("mall: zero-direction entrance defaults to pointing up (-Z)", absf(float(zero_e.get("dx", 1.0))) < 0.001 and is_equal_approx(float(zero_e.get("dz", 0.0)), -1.0))
		# Arrow polygon points along the mapped direction (+x right, +z down).
		var arrow_origin := Vector2(50.0, 50.0)
		var arrow_up := Minimap.mall_arrow_points(arrow_origin, Vector2(0.0, -1.0), 6.0)
		var arrow_down := Minimap.mall_arrow_points(arrow_origin, Vector2(0.0, 1.0), 6.0)
		var arrow_right := Minimap.mall_arrow_points(arrow_origin, Vector2(1.0, 0.0), 6.0)
		_check("mall: entrance arrow points up for -Z and down for +Z", arrow_up.size() == 4 and arrow_up[0].y < arrow_origin.y and arrow_up[2].y > arrow_origin.y and arrow_down[0].y > arrow_origin.y and arrow_down[2].y < arrow_origin.y)
		_check("mall: entrance arrow points right for +X with symmetric wings", arrow_right[0].x > arrow_origin.x and arrow_up[1].x > arrow_origin.x and arrow_up[3].x < arrow_origin.x and absf(arrow_up[3].x - arrow_origin.x) - absf(arrow_up[1].x - arrow_origin.x) < 0.001)
		var arrow_zero := Minimap.mall_arrow_points(arrow_origin, Vector2.ZERO, 6.0)
		_check("mall: zero-direction arrow falls back to up", arrow_zero[0].y < arrow_origin.y)
		await _frames(2)

		# Defensive: odd layouts must not crash drawing.
		mm.set_mall_state({"floor": 0, "bounds": Rect2(0, 0, 0, 0), "rects": [{"kind": "walk"}, "bad", {"kind": "combat", "x0": 5, "z0": 5, "x1": 1, "z1": 1}], "entrances": ["bad", {"x": NAN, "z": 2.0, "dx": 0.0, "dz": 1.0}, {"x": 2.0, "z": 3.0, "dx": 0.0, "dz": 1.0, "kind": "store"}]}, Vector2.ZERO, 0.0)
		await _frames(2)
		_check("mall: malformed rects and entrances are tolerated", mm.is_mall_mode() and mm.mall_layout().get("rects", []).size() == 2 and (mm.mall_entrances() as Array).size() == 1 and (mm.mall_entrances() as Array)[0] is Dictionary)
		mm.set_mall_state(layout, Vector2(4.0, 8.0), 0.5)
		await _frames(2)

		# ---- Switching back to the neighborhood ---------------------------
		# Same grid state as before: set_state must still leave mall mode.
		mm.set_state(revealed, completed, danger, Vector2i(1, 1), 0.25, {Vector2i(1, 1): "GATE"})
		_check("switch: set_state leaves mall mode even with unchanged grid", not mm.is_mall_mode() and mm.cell_state(Vector2i(1, 1)) == "revealed" and mm.cell_state(Vector2i(2, 2)) == "completed")
		await _frames(2)

		# ---- Mall clear keeps neighborhood, clear() resets both -----------
		mm.set_mall_state(layout, Vector2(1.0, 2.0), 0.0)
		mm.clear_mall_state()
		_check("clear_mall_state: leaves mall mode and keeps grid state", not mm.is_mall_mode() and mm.cell_state(Vector2i(2, 2)) == "completed")
		mm.set_mall_state(layout, Vector2(1.0, 2.0), 0.0)
		mm.clear()
		_check("clear(): resets mall mode and grid state", not mm.is_mall_mode() and mm.mall_layout().is_empty() and mm.mall_player_local() == Vector2.ZERO and mm.cell_state(Vector2i(2, 2)) == "undiscovered" and mm.cell_state(Vector2i(1, 1)) == "undiscovered")

		# ---- Reveal animation still works after mall mode -----------------
		mm.set_state({Vector2i(4, 4): true}, {}, {}, Vector2i(4, 4), 0.0, {})
		_check("animation: starts after mall mode", mm.is_animating())
		await tree.create_timer(Minimap.REVEAL_TIME + 0.15).timeout
		_check("animation: finishes after REVEAL_TIME", not mm.is_animating())

		# ---- Repeated switching does not crash ----------------------------
		for i in 6:
			mm.set_mall_state(_mock_mall_layout(i % 3, i % 2 == 0), Vector2(float(i), float(-i)), float(i) * 0.3)
			await _frames(1)
			mm.set_state(revealed, completed, danger, Vector2i(1, 1), float(i) * 0.2, {})
			await _frames(1)
		_check("repeat: final state is neighborhood mode", not mm.is_mall_mode())
		mm.set_mall_state(layout, Vector2(0.0, 0.0), 0.0)
		_check("repeat: mall mode re-enters cleanly", mm.is_mall_mode() and mm.mall_floor() == 1)
		await _frames(2)
		mm.queue_free()
		await _frames(1)

		# ---- HUD wrappers --------------------------------------------------
		# GameHUD depends on the Game autoload, which only exists when the project
		# runs as a scene (res://tests/minimap_check.tscn), not with `-s`.
		if not tree.root.has_node("Game"):
			print("  info HUD wrapper checks skipped (autoloads absent; run res://tests/minimap_check.tscn)")
		else:
			var hud_script := load("res://scripts/hud.gd") as Script
			var hud: Variant = hud_script.new()
			hud.set("name", "CheckMinimapHUD")
			tree.root.add_child(hud as Node)
			await _frames(2)
			var hm: Variant = hud.call("minimap_node")
			_check("hud: minimap starts hidden", hm != null and not bool(hm.get("visible")))
			hud.call("update_mall_minimap", layout, Vector2(3.0, 4.0), 0.7)
			_check("hud: hidden update is kept pending", bool(hud.call("has_pending_mall_minimap")) and not bool(hm.call("is_mall_mode")))
			hud.call("set_minimap_visible", true)
			_check("hud: showing applies pending mall state", bool(hm.get("visible")) and bool(hm.call("is_mall_mode")) and (hm.call("mall_player_local") as Vector2).is_equal_approx(Vector2(3.0, 4.0)) and is_equal_approx(float(hm.call("mall_player_yaw_local")), 0.7) and not bool(hud.call("has_pending_mall_minimap")))
			await _frames(2)
			hud.call("update_minimap", revealed, completed, danger, Vector2i(1, 1), 0.1, {})
			_check("hud: update_minimap leaves mall mode", not bool(hm.call("is_mall_mode")) and str(hm.call("cell_state", Vector2i(2, 2))) == "completed")
			hud.call("update_mall_minimap", _mock_mall_layout(2, true), Vector2(-2.0, 6.0), 1.1)
			_check("hud: update_mall_minimap enters mall mode", bool(hm.call("is_mall_mode")) and int(hm.call("mall_floor")) == 2 and (hm.call("mall_player_local") as Vector2).is_equal_approx(Vector2(-2.0, 6.0)))
			await _frames(2)
			hud.call("clear_mall_minimap")
			_check("hud: clear_mall_minimap leaves mall mode but keeps widget visible", not bool(hm.call("is_mall_mode")) and bool(hm.get("visible")))
			hud.call("set_minimap_visible", false)
			_check("hud: hiding clears the minimap", not bool(hm.get("visible")) and not bool(hm.call("is_mall_mode")))
			hud.call("update_mall_minimap", layout, Vector2(5.0, 5.0), 0.0)
			_check("hud: pending set again while hidden", bool(hud.call("has_pending_mall_minimap")))
			hud.call("set_minimap_visible", true)
			_check("hud: pending mall state applied on show", bool(hm.call("is_mall_mode")) and (hm.call("mall_player_local") as Vector2).is_equal_approx(Vector2(5.0, 5.0)))
			await _frames(2)
			(hud as Node).queue_free()
			await _frames(1)

		# ---- Source wiring checks -----------------------------------------
		var mm_src := FileAccess.get_file_as_string("res://scripts/minimap.gd")
		var hud_src := FileAccess.get_file_as_string("res://scripts/hud.gd")
		_check("source: minimap has mall floor mode API and drawing", mm_src.contains("func set_mall_state") and mm_src.contains("func clear_mall_state") and mm_src.contains("func is_mall_mode") and mm_src.contains("func mall_layout") and mm_src.contains("func mall_player_local") and mm_src.contains("func _draw_mall") and mm_src.contains("MALL FLOOR %d") and mm_src.contains("func mall_kind_color"))
		_check("source: minimap draws mall entrance arrows", mm_src.contains("func mall_entrances") and mm_src.contains("func mall_arrow_points") and mm_src.contains("COLOR_MALL_ENTRANCE") and mm_src.contains("\"entrances\""))
		var mall_src := FileAccess.get_file_as_string("res://scripts/mall_complex.gd")
		_check("source: mall minimap data marks only big rooms and stairs, not small facade stores", mall_src.contains("func _append_room_entrances") and mall_src.contains("\"entrances\": entrances") and mall_src.contains("\"kind\": \"entrance\"") and not mall_src.contains("_store_entrance") and not mall_src.contains("\"kind\": \"store\", \"label\": str(spec"))
		_check("source: hud has mall minimap wrappers", hud_src.contains("func update_mall_minimap") and hud_src.contains("func clear_mall_minimap") and hud_src.contains("func has_pending_mall_minimap") and hud_src.contains("_mall_minimap_pending"))

	func run_all() -> void:
		await _run_all()
		for line: String in _fail_lines:
			print("  FAIL %s" % line)
		print("MINIMAP_CHECK checks=%d fails=%d" % [checks, fails])
		exit_code = 0 if fails == 0 else 1
