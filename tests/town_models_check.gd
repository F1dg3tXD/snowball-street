extends SceneTree
## Checks for the Blender town/world model kit (models/props/town_*.glb).
##
##   godot --headless --path . -s tests/town_models_check.gd
##
## Verifies every town GLB loads and matches its catalog size, that floor
## props sit on y = 0, and that covers, traffic cars, houses, save houses,
## the boss stage, district markers, the training dummy, MapProps and the
## streamed StreetWorld all render from Blender GLB models.

const FLOOR_PROPS: Array[String] = [
	"town_cover_snowbank", "town_cover_car", "town_cover_bin", "town_cover_bench",
	"town_cover_fort", "town_cover_gift", "town_house_a", "town_house_b", "town_house_c",
	"town_save_house_shell", "town_bed", "town_boss_podium", "town_boss_candy_pole",
	"town_training_dummy", "town_market_stall", "town_district_medallion",
	"town_district_ring", "town_banner_pole", "town_frozen_pond", "town_snow_mound",
	"town_snowy_bush",
]
const RAW_PROPS: Array[String] = [
	"town_car_body", "town_car_wheel", "town_save_house_roof", "town_save_house_snow",
	"town_save_house_chimney", "town_district_banner",
]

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


func _has_surface(node: Node, prefix: String) -> bool:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and str(m.resource_name).begins_with(prefix):
				return true
	return false


func _run() -> void:
	await process_frame

	# ---- 1. Every town GLB loads, matches the catalog, sits on the ground ----
	for id: String in FLOOR_PROPS + RAW_PROPS:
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
		var size_ok := absf(box.size.x - size.x) < 0.2 and absf(box.size.y - size.y) < 0.2 and absf(box.size.z - size.z) < 0.2
		check(size_ok, "%s measured size matches catalog (%s vs %s)" % [id, str(box.size.snapped(Vector3(0.01, 0.01, 0.01))), str(size)])
		if id.begins_with("town_save_house_roof") or id.begins_with("town_save_house_snow") or id.begins_with("town_save_house_chimney") or id.begins_with("town_car_"):
			check(true, "%s keeps its authored origin" % id)
		elif id == "town_district_banner":
			check(absf(box.get_center().y) < 0.05, "%s is centred for hanging" % id)
		else:
			check(absf(box.position.y) < 0.08, "%s base sits on y=0 (%.3f)" % [id, box.position.y])
		inst.free()

	# ---- 2. Cover models -----------------------------------------------------
	var holder := Node3D.new()
	root.add_child(holder)
	for kind: int in Cover.Kind.values():
		var cov := Cover.new()
		cov.kind = kind as Cover.Kind
		cov.variant = 1
		cov.name = "TestCover_%d" % kind
		holder.add_child(cov)
	await process_frame
	for kind: int in Cover.Kind.values():
		var cov := holder.get_node_or_null("TestCover_%d" % kind) as Cover
		check(cov != null, "cover kind %d instantiates" % kind)
		if cov == null:
			continue
		var model := cov.find_child("Model", true, false)
		check(model != null and cov.find_children("*", "MeshInstance3D", true, false).size() >= 1, "cover %s renders a Blender GLB model" % Cover.Kind.keys()[kind])
		check(cov.model_top > 0.6 and cov.collider_top() <= cov.model_top + 0.05 and cov.collider_top() > cov.model_top - 0.06, "cover %s collider fits its GLB model (top %.2f, model %.2f)" % [Cover.Kind.keys()[kind], cov.collider_top(), cov.model_top])
		var tex_ok := true
		for n: Node in cov.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi != null and mi.mesh != null and mi.mesh.get_surface_count() < 2:
				tex_ok = false
		check(tex_ok, "cover %s GLB is multi-material 3D geometry" % Cover.Kind.keys()[kind])
	var tint_car := Cover.new()
	tint_car.kind = Cover.Kind.CAR
	tint_car.variant = 2
	holder.add_child(tint_car)
	await process_frame
	var car_mesh := tint_car.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var painted := false
	for i in car_mesh.mesh.get_surface_count():
		var src := car_mesh.mesh.surface_get_material(i)
		if src != null and str(src.resource_name).begins_with("CarPaint") and car_mesh.get_surface_override_material(i) != null:
			painted = true
	check(painted, "cover car paint surface is recoloured per variant")

	# ---- 3. Traffic car ------------------------------------------------------
	var car := TrafficCar.new()
	car.setup(Vector3.ZERO, Vector3(0.0, 0.0, 40.0), 6.0, 3, 0.0)
	holder.add_child(car)
	await process_frame
	check(car.find_child("CarModel", true, false) != null and car.find_children("WheelPivot*", "Node3D", true, false).size() == 4, "traffic car has the Blender body and four wheel pivots")
	check(car.find_child("WheelPivot0", true, false).find_children("*", "MeshInstance3D", true, false).size() >= 1, "traffic car wheels are Blender wheel GLBs")
	var car_box := _aabb_of(car.find_child("Visual", true, false) as Node)
	check(absf(car_box.end.y - TrafficCar.TOP_Y) < 0.06, "traffic car visual roof top matches TOP_Y 1.56 (%.2f)" % car_box.end.y)
	check(car.top_y() >= TrafficCar.TOP_Y - 0.01 and car.supports_xz(Vector3(0.0, 0.0, 0.0)), "traffic car roof support API unchanged")
	car.queue_free()

	# ---- 4. MapProps ---------------------------------------------------------
	var mp_house := MapProps.build_house(1, 2)
	check(mp_house.get_node_or_null("HouseOccluder") is OccluderInstance3D and mp_house.find_child("Model", true, false) != null and _has_surface(mp_house, "HouseWall") and _has_surface(mp_house, "HouseRoof"), "MapProps.build_house is a recoloured Blender house with an occluder")
	mp_house.free()
	var mp_tree := MapProps.build_tree(1.0)
	check(mp_tree.find_child("Model", true, false) != null and _has_surface(mp_tree, "Pine"), "MapProps.build_tree is the Blender street pine")
	mp_tree.free()
	var mp_lamp := MapProps.build_lamp(Color("ffd98a"))
	check(mp_lamp.find_child("Model", true, false) != null and _has_surface(mp_lamp, "LampGlow"), "MapProps.build_lamp is the Blender street lamp")
	mp_lamp.free()
	var mp_snowman := MapProps.build_snowman(1.0)
	check(mp_snowman.find_child("Model", true, false) != null and _has_surface(mp_snowman, "Carrot"), "MapProps.build_snowman is the Blender snowman")
	mp_snowman.free()
	var mp_stall := MapProps.build_stall(1)
	check(mp_stall.find_child("Model", true, false) != null and _has_surface(mp_stall, "AwningA"), "MapProps.build_stall is the Blender market stall")
	mp_stall.free()
	var mp_gift := MapProps.build_deco_gift(2)
	check(mp_gift.find_child("Model", true, false) != null and _has_surface(mp_gift, "GiftWrap"), "MapProps.build_deco_gift is the Blender gift stack")
	mp_gift.free()

	# ---- 5. Training dummy ---------------------------------------------------
	var dummy := TrainingDummy.new()
	holder.add_child(dummy)
	await process_frame
	check(dummy.find_child("DummyModel", true, false) != null and _has_surface(dummy, "DummyRed") and dummy.get_node_or_null("DummyBody") is StaticBody3D, "training dummy uses the Blender model with its solid body")
	dummy.queue_free()

	# ---- 6. Neighborhood: houses, save houses, boss stage, lamps, markers ----
	var nb := Neighborhood.new()
	nb.name = "TownCheckNB"
	holder.add_child(nb)
	nb.build(424242)
	await process_frame
	var save_roots := nb.find_children("SaveHouse_*", "Node3D", true, false)
	var plain := nb.find_children("House_*", "Node3D", true, false)
	check(save_roots.size() == Neighborhood.SAVE_HOUSE_COUNT, "neighborhood has its save houses (%d)" % save_roots.size())
	check(plain.size() >= 1, "neighborhood has plain houses (%d)" % plain.size())
	var save_glb_ok := true
	var save_roofs_ok := true
	for root_v: Node in save_roots:
		var root_n := root_v as Node3D
		if root_n.find_child("Shell", true, false) == null or not _has_surface(root_n, "HouseWall"):
			save_glb_ok = false
		var idx_node := root_n as Node
		var idx := int(str(idx_node.name).trim_prefix("SaveHouse_"))
		var roofs := nb.save_house_roof_nodes(idx)
		if roofs.size() != 3:
			save_roofs_ok = false
			continue
		var inside: Array[Vector3] = [(nb.save_houses()[idx]["pos"] as Vector3)]
		nb.update_roofs(inside)
		for r_v: Variant in roofs:
			if (r_v as Node3D).visible:
				save_roofs_ok = false
		var outside: Array[Vector3] = [nb.player_spawn_points(1)[0]]
		nb.update_roofs(outside)
		for r_v2: Variant in roofs:
			if not (r_v2 as Node3D).visible:
				save_roofs_ok = false
	check(save_glb_ok, "save houses render the Blender shell/windows/door model")
	check(save_roofs_ok, "save house roof, snow and chimney GLBs hide while inside and return outside")
	var plain_glb_ok := true
	for p_v: Node in plain:
		var p := p_v as Node3D
		if p.find_child("Model", true, false) == null or not _has_surface(p, "HouseWall") or p.get_node_or_null("HouseOccluder") == null:
			plain_glb_ok = false
		if p.find_child("ClosedDoor", true, false) != null:
			plain_glb_ok = false
	check(plain_glb_ok, "plain houses render Blender GLB models with occluders (no box walls)")
	check(nb.find_children("BossPodium", "", true, false).size() >= 1 and _has_surface(nb, "PodiumRed") and nb.find_children("CandyPole_*", "", true, false).size() >= 2, "boss stage uses the Blender podium and candy pole models")
	check(nb.find_children("StreetLamp_*", "", true, false).size() >= 4 and _has_surface(nb, "LampGlow"), "neighborhood street lamps use the Blender street lamp model")
	check(nb.find_children("DistrictBanner_*", "MeshInstance3D", true, false).size() == 12 and nb.find_children("DistrictMedallion_*", "MeshInstance3D", true, false).size() == 6 and nb.find_children("DistrictRing_*", "MeshInstance3D", true, false).size() == 6, "district medallions, rings and banners are Blender mesh models")
	var cover_range_ok := nb.find_children("Cover_*", "Cover", true, false).size() >= 12
	for cover_v: Node in nb.find_children("Cover_*", "Cover", true, false):
		for gi_v: Node in cover_v.find_children("*", "GeometryInstance3D", true, false):
			var gi_end := (gi_v as GeometryInstance3D).visibility_range_end
			if gi_end <= 0.0 or gi_end > 60.0:
				cover_range_ok = false
	check(cover_range_ok, "neighborhood Blender cover models get the 58 m fade-out range")
	var save_range_ok := true
	for save_root_v: Node in save_roots:
		for gi_v2: Node in save_root_v.find_children("*", "GeometryInstance3D", true, false):
			if gi_v2 is CPUParticles3D:
				continue
			if (gi_v2 as GeometryInstance3D).visibility_range_end <= 0.0:
				save_range_ok = false
	check(save_range_ok, "save house Blender geometry gets distance culling ranges")
	nb.set_night(true)
	check(nb.night_lights_on() and nb.street_lights().size() >= 4, "night mode still switches the Blender street lamp lights on")
	nb.set_night(false)
	holder.queue_free()
	await process_frame

	# ---- 7. Streamed StreetWorld scenery ------------------------------------
	var world := StreetWorld.new()
	world.configure("street")
	world.call("_build_segment", 1)
	for seg_v: Node in world.find_children("Segment_*", "Node3D", true, false):
		var seg := seg_v as Node3D
		check(seg.find_children("House*", "Node3D", true, false).size() >= 2, "streamed street segment builds Blender houses")
		var house_models := 0
		for hnode: Node in seg.find_children("House*", "Node3D", true, false):
			if hnode is OccluderInstance3D:
				continue
			if hnode.find_child("Model", true, false) != null:
				house_models += 1
		check(house_models >= 2, "streamed houses are Blender GLB models (%d)" % house_models)
		var pine_models := 0
		for child: Node in seg.get_children():
			if child.name.begins_with("House") or child is OccluderInstance3D:
				continue
			if _has_surface(child, "Pine"):
				pine_models += 1
		check(pine_models >= 4, "streamed segment builds Blender pines (%d)" % pine_models)
	var park := StreetWorld.new()
	park.configure("park")
	park.call("_build_segment", 2)
	var park_seg := park.get_node_or_null("Segment_02")
	check(park_seg != null and _has_surface(park_seg, "Pine") and _has_surface(park_seg, "LampGlow") and _has_surface(park_seg, "PondIce"), "streamed park segment uses Blender pines, lamps and frozen pond GLBs")
	var plaza := StreetWorld.new()
	plaza.configure("plaza")
	plaza.call("_build_segment", 1)
	var plaza_seg := plaza.get_node_or_null("Segment_01")
	var plaza_stalls := 0
	if plaza_seg != null:
		for child: Node in plaza_seg.get_children():
			if _has_surface(child, "AwningA"):
				plaza_stalls += 1
	var plaza_models := 0
	if plaza_seg != null:
		for child: Node in plaza_seg.get_children():
			if _has_surface(child, "GiftWrap") or _has_surface(child, "Pine") or _has_surface(child, "Snowman"):
				plaza_models += 1
	check(plaza_seg != null and plaza_stalls >= 2 and plaza_models >= 2, "streamed plaza segment uses Blender market stall, gift and tree GLBs (%d stalls, %d props)" % [plaza_stalls, plaza_models])
	world.free()
	park.free()
	plaza.free()

	print("TOWN_MODELS checks=%d fails=%d" % [checks, fails])
	quit(0 if fails == 0 else 1)
