extends DungeonRoom3D
## SimpleDungeons prefab room for the Snowball Mall forecourt lot (3x1x3).
## One door faces the neighborhood streets (+Z local) and the mall entrance
## opening faces the opposite side (-Z local), so the mall building is always
## attached on the outer edge of the generated area.
##
## The forecourt paving spans the whole lot cell (under the walls), matches
## the street corridor tile height, and uses the procedural parking lot
## material (asphalt, parking bays, drive aisle, zebra crossings, snowy rim),
## so the gate and mall entrance thresholds join the streets with no gap.

@export var district_id := "mall"

const GATE_GAP := 8.4
const ENTRANCE_GAP := 5.6
const LOT_WALL_HEIGHT := 4.0
const FLOOR_THICKNESS := 0.05

var _built := false


func _ready() -> void:
	super._ready()
	_build()


func get_doors() -> Array:
	if not _doors_cache.is_empty():
		return _doors_cache
	var doors: Array = [DungeonRoom3D.Door.new(Vector3(size_in_voxels.x / 2, 0, size_in_voxels.z - 1), DungeonUtils.Direction.FRONT, false, self, null)]
	_doors_cache = doors
	return doors


## Room-local point (on the floor) where the sliding mall doors sit.
func mall_entrance_local() -> Vector3:
	var half := Vector3(size_in_voxels) * voxel_scale * 0.5
	return Vector3(0.0, -half.y, -half.z)


func _build() -> void:
	if _built:
		return
	_built = true
	var vs := voxel_scale
	var size := Vector3(size_in_voxels) * vs
	var base_y := -size.y * 0.5
	var openings := RoomGeometry.door_openings(self, GATE_GAP, RoomGeometry.DOOR_H)
	# The mall doors fill the opposite opening; wall above them stays solid.
	openings.append({"face": "back", "offset": 0.0, "width": ENTRANCE_GAP, "y0": 0.0, "y1": 3.8})
	RoomGeometry.build_walls_with_openings(self, size, base_y, LOT_WALL_HEIGHT, Color("d7e3f0"), openings)
	var plaza := GameVisuals.box(self, Vector3(size.x, FLOOR_THICKNESS, size.z), Vector3(0.0, base_y + FLOOR_THICKNESS * 0.5, 0.0), Color("d9c7b8"), Vector3.ZERO, "MallPlaza")
	var lot_material := GameVisuals.parking_lot_mat()
	if lot_material != null:
		plaza.material_override = lot_material
	# The parking-lot shader already paints the snowy promenade from the gate
	# to the mall doors with the parking bays along both sides. The raised
	# walkway is one solid slab on that promenade: its bottom is embedded 2 mm
	# into the plaza (no floating gap, no coplanar bottom face) and its top
	# stands 52 mm above the plaza (global 0.102). The doorstep sits on the
	# plaza too and stops 0.10 m short of the walkway along the entrance axis,
	# with its own higher top (72 mm above the plaza, global 0.122).
	var embed := 0.002
	var plaza_top := base_y + FLOOR_THICKNESS
	var walk_top := plaza_top + 0.052
	var walk_bottom := plaza_top - embed
	var walk_z0 := -size.z * 0.5 + 1.55
	var walk_z1 := size.z * 0.5 - 2.4
	GameVisuals.box(self, Vector3(ENTRANCE_GAP, walk_top - walk_bottom, walk_z1 - walk_z0), Vector3(0.0, (walk_top + walk_bottom) * 0.5, (walk_z0 + walk_z1) * 0.5), Color("c9b8a8"), Vector3.ZERO, "MallPlazaWalk")
	# Doorstep in front of the sliding doors: 50 mm inside the 5.6 m jamb
	# opening (so it never pokes through the walls) and 0.05 m clear of the
	# mall front plane.
	var step_top := plaza_top + 0.072
	var step_bottom := plaza_top - embed
	GameVisuals.box(self, Vector3(ENTRANCE_GAP - 0.1, step_top - step_bottom, 1.4), Vector3(0.0, (step_top + step_bottom) * 0.5, -size.z * 0.5 + 0.75), Color("c7b299"), Vector3.ZERO, "MallStep")
