class_name RoomGeometry
extends RefCounted
## Shared wall/opening helpers for the SimpleDungeons room prefabs (mall rooms
## and neighborhood blocks). Rooms are built from code in `_ready()` so the
## addon scenes stay tiny while still providing real collision and visuals.

const WALL_T := 0.45
const DOOR_H := 3.6


## Static wall box with mesh and collider, centred on `center`.
static func wall_box(parent: Node3D, size: Vector3, center: Vector3, color: Color, label: String = "Wall") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	body.add_child(cs)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box := BoxMesh.new()
	box.size = size
	box.material = GameVisuals.mat(color)
	mesh.mesh = box
	body.add_child(mesh)
	parent.add_child(body)
	return body


## Build the four walls of a room (size in world units) starting at `base_y`
## up to `base_y + height`. Each opening is a dictionary with:
##   face: "back" (-Z), "front" (+Z), "left" (-X), "right" (+X)
##   offset: centre of the gap along the face (room-local coordinate)
##   width, y0, y1: gap width and vertical span relative to base_y
## Faces can be skipped with `skip_faces`.
static func build_walls_with_openings(parent: Node3D, size: Vector3, base_y: float, height: float, color: Color, openings: Array, skip_faces: Array = []) -> void:
	var w := size.x
	var d := size.z
	var faces := {
		"back": Vector3(w, 0.0, 0.0),
		"front": Vector3(w, 0.0, 0.0),
		"left": Vector3(0.0, 0.0, d),
		"right": Vector3(0.0, 0.0, d),
	}
	for face: String in faces.keys():
		if skip_faces.has(face):
			continue
		var face_openings: Array = []
		for op_v: Variant in openings:
			var op := op_v as Dictionary
			if str(op.get("face", "")) == face:
				face_openings.append(op)
		var span_len := w if (face == "back" or face == "front") else d
		var span_lo := -span_len * 0.5
		var span_hi := span_len * 0.5
		var fixed := 0.0
		if face == "back":
			fixed = -d * 0.5 + WALL_T * 0.5
		elif face == "front":
			fixed = d * 0.5 - WALL_T * 0.5
		elif face == "left":
			fixed = -w * 0.5 + WALL_T * 0.5
		else:
			fixed = w * 0.5 - WALL_T * 0.5
		# Split the face span at every opening edge, then fill each piece
		# below/above the opening (or full height where there is no opening).
		var cuts: Array[float] = [span_lo, span_hi]
		for op_v2: Variant in face_openings:
			var op2 := op_v2 as Dictionary
			var off := float(op2.get("offset", 0.0))
			var half_w := float(op2.get("width", 5.0)) * 0.5
			cuts.append(clampf(off - half_w, span_lo, span_hi))
			cuts.append(clampf(off + half_w, span_lo, span_hi))
		cuts.sort()
		var pieces: Array = []
		for i in range(cuts.size() - 1):
			var a := cuts[i]
			var b := cuts[i + 1]
			if b - a < 0.05:
				continue
			pieces.append([a, b])
		for piece_v: Variant in pieces:
			var piece := piece_v as Array
			var a2 := float(piece[0])
			var b2 := float(piece[1])
			var mid := (a2 + b2) * 0.5
			var plen := b2 - a2
			var covering: Array = []
			for op_v3: Variant in face_openings:
				var op3 := op_v3 as Dictionary
				var off2 := float(op3.get("offset", 0.0))
				var half_w2 := float(op3.get("width", 5.0)) * 0.5
				if mid > off2 - half_w2 - 0.001 and mid < off2 + half_w2 + 0.001:
					covering.append(op3)
			if covering.is_empty():
				_place_wall_piece(parent, face, fixed, mid, plen, base_y, height, color)
			else:
				var bottom_clear := 0.0
				var top_clear := height
				for cov_v: Variant in covering:
					var cov := cov_v as Dictionary
					bottom_clear = maxf(bottom_clear, float(cov.get("y0", 0.0)))
					top_clear = minf(top_clear, float(cov.get("y1", DOOR_H)))
				if bottom_clear > 0.05:
					_place_wall_piece(parent, face, fixed, mid, plen, base_y, bottom_clear, color)
				if top_clear < height - 0.05:
					_place_wall_piece(parent, face, fixed, mid, plen, base_y + top_clear, height - top_clear, color)


static func _place_wall_piece(parent: Node3D, face: String, fixed: float, mid: float, length: float, y_start: float, y_height: float, color: Color) -> void:
	var cy := y_start + y_height * 0.5
	if face == "back" or face == "front":
		wall_box(parent, Vector3(length, y_height, WALL_T), Vector3(mid, cy, fixed), color, "RoomWall")
	else:
		wall_box(parent, Vector3(WALL_T, y_height, length), Vector3(fixed, cy, mid), color, "RoomWall")


## Openings for every door cached on a DungeonRoom3D. `gap_width` is the gap
## cut into the wall; `door_height` the gap height above that door's floor.
static func door_openings(room: DungeonRoom3D, gap_width: float, door_height: float = DOOR_H) -> Array:
	var openings: Array = []
	var vs := room.voxel_scale
	var half := Vector3(room.size_in_voxels) * vs * 0.5
	for door in room.get_doors():
		var dirv: Vector3 = DungeonUtils.DIRECTION_VECTORS[door.dir]
		var face := "back"
		if dirv.x < -0.5:
			face = "left"
		elif dirv.x > 0.5:
			face = "right"
		elif dirv.z > 0.5:
			face = "front"
		var offset := 0.0
		if face == "back" or face == "front":
			offset = (float(door.local_pos.x) + 0.5) * vs.x - half.x
		else:
			offset = (float(door.local_pos.z) + 0.5) * vs.z - half.z
		openings.append({
			"face": face, "offset": offset, "width": gap_width,
			"y0": float(door.local_pos.y) * vs.y,
			"y1": float(door.local_pos.y) * vs.y + door_height,
		})
	return openings


## Local face-centre point of a door (on the room boundary) and its outward
## direction in room-local space. y is the door floor height.
static func door_face_point(room: DungeonRoom3D, door: DungeonRoom3D.Door) -> Dictionary:
	var vs := room.voxel_scale
	var half := Vector3(room.size_in_voxels) * vs * 0.5
	var dirv: Vector3 = DungeonUtils.DIRECTION_VECTORS[door.dir]
	var base_y := -half.y + float(door.local_pos.y) * vs.y
	if dirv.x < -0.5:
		return {"pos": Vector3(-half.x, base_y, (float(door.local_pos.z) + 0.5) * vs.z - half.z), "dir": dirv}
	if dirv.x > 0.5:
		return {"pos": Vector3(half.x, base_y, (float(door.local_pos.z) + 0.5) * vs.z - half.z), "dir": dirv}
	if dirv.z > 0.5:
		return {"pos": Vector3((float(door.local_pos.x) + 0.5) * vs.x - half.x, base_y, half.z), "dir": dirv}
	return {"pos": Vector3((float(door.local_pos.x) + 0.5) * vs.x - half.x, base_y, -half.z), "dir": dirv}
