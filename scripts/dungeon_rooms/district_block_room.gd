extends DungeonRoom3D
## SimpleDungeons prefab room for one hunt district block (3x1x3 voxels).
## Builds the district's perimeter walls with a gate-sized opening on every
## face, one door per face. Neighborhood adds gates, houses, cover and signs.
##
## The paved floor spans the whole cell (it runs under the walls) at the same
## height as the street paving, so gate openings and cell edges join the
## surrounding corridor tiles with no snow trench or seam.

@export var district_id := "a0"

const GATE_GAP := 8.4
const BLOCK_WALL_HEIGHT := 4.0
const FLOOR_THICKNESS := 0.05
const BLOCK_COLORS := {
	"a0": Color("e63946"), "a1": Color("2a9d8f"), "a2": Color("3a86ff"),
	"a3": Color("ff9f1c"), "a4": Color("9b5de5"), "a5": Color("2ec4b6"),
}

var _built := false


func _ready() -> void:
	super._ready()
	_build()


func get_doors() -> Array:
	if not _doors_cache.is_empty():
		return _doors_cache
	var size := Vector3i(size_in_voxels)
	var doors: Array = []
	var cx := size.x / 2
	var cz := size.z / 2
	doors.append(DungeonRoom3D.Door.new(Vector3(cx, 0, 0), DungeonUtils.Direction.BACK, false, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(cx, 0, size.z - 1), DungeonUtils.Direction.FRONT, false, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, cz), DungeonUtils.Direction.LEFT, false, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(size.x - 1, 0, cz), DungeonUtils.Direction.RIGHT, false, self, null))
	_doors_cache = doors
	return doors


func _build() -> void:
	if _built:
		return
	_built = true
	var vs := voxel_scale
	var size := Vector3(size_in_voxels) * vs
	var base_y := -size.y * 0.5
	var accent: Color = BLOCK_COLORS.get(district_id, Color("3a86ff")) as Color
	var wall_color := accent.lerp(Color("c9d6e3"), 0.72)
	var openings := RoomGeometry.door_openings(self, GATE_GAP, RoomGeometry.DOOR_H)
	RoomGeometry.build_walls_with_openings(self, size, base_y, BLOCK_WALL_HEIGHT, wall_color, openings)
	# Paved district floor spans the full cell under the walls (same top height
	# as the street corridor tiles), so every gate opening has continuous
	# paving instead of a snow trench next to the road strip.
	var inner_w := size.x - RoomGeometry.WALL_T * 2.0
	GameVisuals.box(self, Vector3(size.x, FLOOR_THICKNESS, size.z), Vector3(0.0, base_y + FLOOR_THICKNESS * 0.5, 0.0), Color("e8eef5"), Vector3.ZERO, "DistrictFloor")
	GameVisuals.box(self, Vector3(12.0, 0.04, 12.0), Vector3(0.0, base_y + FLOOR_THICKNESS + 0.02, 0.0), Color("d9c7b8"), Vector3.ZERO, "DistrictPlaza")
	GameVisuals.box(self, Vector3(inner_w, 0.18, 0.5), Vector3(0.0, base_y + 4.05, -size.z * 0.5 + 0.9), accent.lerp(Color("fff7ed"), 0.35), Vector3.ZERO, "DistrictTrim")
