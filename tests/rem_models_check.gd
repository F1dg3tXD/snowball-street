extends SceneTree
## Checks for the last remaining Blender props (models/props/rem_*.glb, built
## by tools/blender_build_rem_props.py) and the mall shop decor GLB wiring.
##
##   godot --headless --path . -s tests/rem_models_check.gd
##
## Verifies both GLBs load and match their catalog size, PhysicsProp trash cans
## and boxes render the GLB models (and worn shield visuals do too) with their
## collision shapes unchanged, and a rebuilt mall uses the Blender checkout
## counter, display window frame and striped awning GLBs in its shops.

const IDS: Array[String] = ["rem_trashcan", "rem_cardboard_box"]
const SIZE_TOL := 0.08
const BASE_TOL := 0.03

var checks := 0
var fails := 0


func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("FAIL  ", name)
	else:
		print("PASS  ", name)


func _init() -> void:
	_run.call_deferred()


func _aabb_of(node: Node) -> AABB:
	var out := AABB(Vector3.ZERO, Vector3.ZERO)
	var first := true
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rel := mi.transform
		var par := mi.get_parent()
		while par != null and par != node:
			if par is Node3D:
				rel = (par as Node3D).transform * rel
			par = par.get_parent()
		var a: AABB = rel * mi.get_aabb()
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return out


func _has_child_glb(node: Node, prop_name: String) -> bool:
	var found := node.find_children(prop_name, "", true, false)
	if found.is_empty():
		return false
	return node.find_children("*", "MeshInstance3D", true, false).size() > 0


func _run() -> void:
	await process_frame

	# ---- 1. Both GLBs load, match the catalog and sit on y = 0 ---------------
	for id: String in IDS:
		check(StreetPropLibrary.has(id), "catalog has %s" % id)
		var packed := StreetPropLibrary.scene(id)
		check(packed != null, "%s loads as a PackedScene" % id)
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		check(not meshes.is_empty(), "%s has a MeshInstance3D mesh" % id)
		var box := _aabb_of(inst)
		var size := StreetPropLibrary.size_of(id)
		var size_ok := absf(box.size.x - size.x) < SIZE_TOL and absf(box.size.y - size.y) < SIZE_TOL and absf(box.size.z - size.z) < SIZE_TOL
		check(size_ok, "%s measured size matches catalog (%s vs %s)" % [id, str(box.size.snapped(Vector3(0.01, 0.01, 0.01))), str(size)])
		check(absf(box.position.y) < BASE_TOL, "%s base sits on y=0 (%.3f)" % [id, box.position.y])
		check(box.end.y > 0.4 and box.end.y < 1.1, "%s height is prop-sized (%.2f)" % [id, box.end.y])
		inst.free()

	# ---- 2. PhysicsProp trash can + box render the Blender models -----------
	var holder := Node3D.new()
	holder.name = "RemHolder"
	root.add_child(holder)
	var can := PhysicsProp.new()
	can.setup(PhysicsProp.Kind.TRASHCAN)
	holder.add_child(can)
	var box_prop := PhysicsProp.new()
	box_prop.setup(PhysicsProp.Kind.BOX)
	box_prop.position = Vector3(3.0, 0.0, 0.0)
	holder.add_child(box_prop)
	await process_frame
	await physics_frame
	check(can.find_child("Visual", true, false) != null and _has_child_glb(can, "Prop_rem_trashcan"), "a physics trash can renders the rem_trashcan Blender GLB")
	check(box_prop.find_child("Visual", true, false) != null and _has_child_glb(box_prop, "Prop_rem_cardboard_box"), "a physics box renders the rem_cardboard_box Blender GLB")
	var can_shape := can.get_node_or_null("Shape") as CollisionShape3D
	var can_cyl := can_shape.shape as CylinderShape3D if can_shape != null else null
	check(can_cyl != null and absf(can_cyl.radius - 0.42) < 0.001 and absf(can_cyl.height - PhysicsProp.TRASHCAN_TOP) < 0.001 and absf(can_shape.position.y - PhysicsProp.TRASHCAN_TOP * 0.5) < 0.001, "trash can collision shape stays 0.42 m radius x 0.95 m tall")
	check(not can.find_children("Body", "MeshInstance3D", true, false).size() > 0 or _has_child_glb(can, "Prop_rem_trashcan"), "trash can visual is the GLB, not the old cylinder fallback")
	var box_shape := box_prop.get_node_or_null("Shape") as CollisionShape3D
	var box_box := box_shape.shape as BoxShape3D if box_shape != null else null
	check(box_box != null and box_box.size.is_equal_approx(Vector3(0.82, PhysicsProp.BOX_TOP, 0.82)) and absf(box_shape.position.y - PhysicsProp.BOX_TOP * 0.5) < 0.001, "cardboard box collision shape stays 0.82 x 0.64 x 0.82 m")
	var can_model := can.find_child("Prop_rem_trashcan", true, false) as Node3D
	var box_model := box_prop.find_child("Prop_rem_cardboard_box", true, false) as Node3D
	check(can_model != null and can.top_height() == PhysicsProp.TRASHCAN_TOP and can.top_y() > 0.9, "trash can top height is unchanged (%.2f)" % can.top_y())
	check(box_model != null and box_prop.top_height() == PhysicsProp.BOX_TOP and box_prop.half_extents().is_equal_approx(PhysicsProp.BOX_HALF), "cardboard box top height and half extents are unchanged")

	# ---- 3. Worn shield visuals use the same GLBs ---------------------------
	var shield_can := Node3D.new()
	shield_can.name = "ShieldCan"
	holder.add_child(shield_can)
	PhysicsProp.add_trashcan_visual(shield_can)
	var shield_box := Node3D.new()
	shield_box.name = "ShieldBox"
	holder.add_child(shield_box)
	PhysicsProp.add_box_visual(shield_box)
	await process_frame
	check(shield_can.get_child_count() == 1 and _has_child_glb(shield_can, "Prop_rem_trashcan"), "the worn trash can shield uses the rem_trashcan GLB")
	check(shield_box.get_child_count() == 1 and _has_child_glb(shield_box, "Prop_rem_cardboard_box"), "the worn box shield uses the rem_cardboard_box GLB")

	# ---- 4. Mall combat + upgrade shops use the Blender shop decor ----------
	var mw := Node3D.new()
	mw.name = "RemMallWorld"
	root.add_child(mw)
	var mall := MallComplex.new()
	mall.name = "RemMall"
	mw.add_child(mall)
	mall.build(2707)
	await process_frame
	await process_frame
	var checkout_nodes := mall.find_children("Prop_shop_checkout_counter", "", true, false)
	var checkout_glb := 0
	for n: Node in checkout_nodes:
		if n.find_children("*", "MeshInstance3D", true, false).size() > 0:
			checkout_glb += 1
	check(checkout_nodes.size() >= 5 and checkout_glb == checkout_nodes.size(), "every combat shop and upgrade shop counter is the shop_checkout_counter GLB (%d/%d)" % [checkout_glb, checkout_nodes.size()])
	var window_nodes := mall.find_children("Prop_shop_window_frame", "", true, false)
	var window_glb := 0
	for n: Node in window_nodes:
		if n.find_children("*", "MeshInstance3D", true, false).size() > 0:
			window_glb += 1
	check(window_nodes.size() >= 4 and window_glb == window_nodes.size(), "every combat shop display window is the shop_window_frame GLB (%d/%d)" % [window_glb, window_nodes.size()])
	var awning_nodes := mall.find_children("Prop_shop_awning", "", true, false)
	var awning_glb := 0
	for n: Node in awning_nodes:
		if n.find_children("*", "MeshInstance3D", true, false).size() > 0:
			awning_glb += 1
	check(awning_nodes.size() >= 5 and awning_glb == awning_nodes.size(), "combat and upgrade shop awnings are the shop_awning GLB (%d/%d)" % [awning_glb, awning_nodes.size()])
	check(mall.find_children("DisplayWindowGlass", "", true, false).is_empty() and mall.find_children("CashRegister", "", true, false).is_empty() and mall.find_children("CheckoutCounter", "", true, false).is_empty(), "the old code-built counter, window glass and register boxes are gone from the shops")
	var shop_models := mall.find_children("Prop_shop_*", "", true, false)
	check(shop_models.size() >= 16, "the mall shops are dressed with the Blender shop GLBs (%d props)" % shop_models.size())

	mw.queue_free()
	holder.queue_free()
	await process_frame
	print("REM_MODELS_CHECK checks=%d fails=%d" % [checks, fails])
	quit(0 if fails == 0 else 1)
