extends SceneTree
## Headless check for the Blender mall architecture / storefront kit models
## built by tools/blender_build_mall_kit.py and registered in MallPropLibrary.
##
## Run:  godot --headless --path . -s tests/mall_models_check.gd
##       godot --headless --path . res://tests/mall_models_check.tscn
##
## Checks per model: GLB loads as PackedScene, has MeshInstance3D geometry,
## measured AABB matches the catalog size, pivot is at the base centre
## (min y ~ 0, max y ~ size.y), and every facade has a completely empty
## doorway box (local x 0.8..2.5, y 0..2.9, z -0.5..0.5). Facade colour
## variants must have different material sets.

const NEW_IDS: Array[String] = [
	"mall_facade_a", "mall_facade_b", "mall_facade_c", "mall_facade_d",
	"mall_facade_kiosk", "mall_facade_wing",
	"mall_welcome_mat", "mall_directory_board", "mall_lobby_bench",
	"shop_checkout_counter", "shop_clerk", "shop_window_frame", "shop_awning",
	"boss_candy_pillar", "boss_candy_cane",
]
const FACADE_IDS: Array[String] = ["mall_facade_a", "mall_facade_b", "mall_facade_c", "mall_facade_d"]
const DOOR_MIN := Vector3(0.8, 0.0, -0.5)
const DOOR_MAX := Vector3(2.5, 2.9, 0.5)
const SIZE_TOL := 0.08
const BASE_TOL := 0.03


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var checks := 0
	var fails := 0
	var facade_mats: Dictionary = {}
	for id: String in NEW_IDS:
		var packed := MallPropLibrary.scene(id) as PackedScene
		if packed == null:
			print("FAIL %s: no PackedScene (missing GLB or catalog entry)" % id)
			checks += 1
			fails += 1
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			print("FAIL %s: scene did not instantiate as Node3D" % id)
			checks += 1
			fails += 1
			continue
		root.add_child(inst)
		await process_frame
		var tris: Array = _collect_triangles(inst, inst)
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		var mats: Array[String] = []
		for n: Node in meshes:
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for si in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(si)
				if m != null and not mats.has(str(m.resource_name)):
					mats.append(str(m.resource_name))
		mats.sort()
		if id.begins_with("mall_facade_"):
			facade_mats[id] = mats
		var ok_mesh := not tris.is_empty() and not meshes.is_empty()
		checks += 1
		if not ok_mesh:
			fails += 1
			print("FAIL %s: no mesh geometry" % id)
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := Vector3(-1e9, -1e9, -1e9)
		for tri_v: Variant in tris:
			var tri: Array = tri_v as Array
			for pv: Variant in tri:
				var p := pv as Vector3
				lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
				hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
		var size := hi - lo
		var want := MallPropLibrary.size_of(id)
		var size_ok := absf(size.x - want.x) <= SIZE_TOL and absf(size.y - want.y) <= SIZE_TOL and absf(size.z - want.z) <= SIZE_TOL
		checks += 1
		if not size_ok:
			fails += 1
			print("FAIL %s: measured size %.3f,%.3f,%.3f != catalog %.3f,%.3f,%.3f" % [id, size.x, size.y, size.z, want.x, want.y, want.z])
		var base_ok := absf(lo.y) <= BASE_TOL and absf(hi.y - want.y) <= SIZE_TOL
		checks += 1
		if not base_ok:
			fails += 1
			print("FAIL %s: pivot not at base (y %.3f..%.3f, catalog height %.3f)" % [id, lo.y, hi.y, want.y])
		print("MODEL %-22s tris=%4d size=(%.2f, %.2f, %.2f) y=[%.3f, %.3f] mats=%d" % [id, tris.size(), size.x, size.y, size.z, lo.y, hi.y, mats.size()])
		if FACADE_IDS.has(id):
			var blocking := 0
			var first_block := ""
			for tri_v2: Variant in tris:
				var tri2: Array = tri_v2 as Array
				var ta_lo := Vector3(1e9, 1e9, 1e9)
				var ta_hi := Vector3(-1e9, -1e9, -1e9)
				for pv2: Variant in tri2:
					var p2 := pv2 as Vector3
					ta_lo = Vector3(minf(ta_lo.x, p2.x), minf(ta_lo.y, p2.y), minf(ta_lo.z, p2.z))
					ta_hi = Vector3(maxf(ta_hi.x, p2.x), maxf(ta_hi.y, p2.y), maxf(ta_hi.z, p2.z))
				if ta_lo.x < DOOR_MAX.x and ta_hi.x > DOOR_MIN.x and ta_lo.y < DOOR_MAX.y and ta_hi.y > DOOR_MIN.y and ta_lo.z < DOOR_MAX.z and ta_hi.z > DOOR_MIN.z:
					blocking += 1
					if first_block == "":
						first_block = "tri x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]" % [ta_lo.x, ta_hi.x, ta_lo.y, ta_hi.y, ta_lo.z, ta_hi.z]
			checks += 1
			if blocking > 0:
				fails += 1
				print("FAIL %s: %d triangles block the doorway box (first %s)" % [id, blocking, first_block])
			else:
				print("  doorway clear for %s (x 0.80..2.50, y 0..2.90, z -0.50..0.50)" % id)
		inst.queue_free()
	await process_frame
	# Facade colour variants must be visually different models.
	var variant_keys: Dictionary = {}
	for fid: String in FACADE_IDS:
		if facade_mats.has(fid):
			variant_keys[str(facade_mats[fid])] = true
	checks += 1
	if variant_keys.size() != FACADE_IDS.size():
		fails += 1
		print("FAIL facades: expected %d distinct material sets, got %d" % [FACADE_IDS.size(), variant_keys.size()])
	else:
		print("facade variants have %d distinct material sets" % variant_keys.size())
	print("MALL_MODELS_CHECK checks=%d fails=%d" % [checks, fails])
	quit(0 if fails == 0 else 1)


## All triangles of all MeshInstance3D nodes under `node`, transformed into
## `space` local coordinates.
func _collect_triangles(node: Node, space: Node3D) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var xf := _relative_xf(mi, space)
			var mesh := mi.mesh
			for si in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(si)
				if arrays.is_empty():
					continue
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				if indices.is_empty():
					for i in range(0, verts.size(), 3):
						if i + 2 < verts.size():
							out.append([xf * verts[i], xf * verts[i + 1], xf * verts[i + 2]])
				else:
					for i in range(0, indices.size(), 3):
						if i + 2 < indices.size():
							out.append([xf * verts[indices[i]], xf * verts[indices[i + 1]], xf * verts[indices[i + 2]]])
	for child in node.get_children():
		out.append_array(_collect_triangles(child, space))
	return out


func _relative_xf(node: Node3D, space: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != space:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
