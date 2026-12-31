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
	GameVisuals.box(self, Vector3(14.0, 0.04, 6.0), Vector3(0.0, base_y + FLOOR_THICKNESS + 0.02, 0.0), Color("c9b8a8"), Vector3.ZERO, "MallPlazaWalk")
	# Doorstep in front of the sliding doors.
	GameVisuals.box(self, Vector3(ENTRANCE_GAP + 0.8, 0.06, 1.4), Vector3(0.0, base_y + FLOOR_THICKNESS + 0.03, -size.z * 0.5 + 0.9), Color("c7b299"), Vector3.ZERO, "MallStep")
