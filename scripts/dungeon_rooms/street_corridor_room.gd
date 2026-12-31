extends DungeonRoom3D
## SimpleDungeons 1x1x1 corridor tile used as a snowy neighborhood street
## between the generated district blocks. Four optional doors; floor collision
## comes from the neighborhood ground plane, this adds the street paving.
##
## The paving fills the whole voxel cell edge to edge at the same height as
## every other corridor tile and uses the shared procedural street material
## (asphalt road, lane markings, curbs, snowy sidewalks), so connected street
## cells form one continuous town street instead of plain preview squares.

var _built := false


func _ready() -> void:
	super._ready()
	_build()


func get_doors() -> Array:
	if not _doors_cache.is_empty():
		return _doors_cache
	var doors: Array = []
	doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.LEFT, true, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.RIGHT, true, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.FRONT, true, self, null))
	doors.append(DungeonRoom3D.Door.new(Vector3(0, 0, 0), DungeonUtils.Direction.BACK, true, self, null))
	_doors_cache = doors
	return doors


func _build() -> void:
	if _built:
		return
	_built = true
	var vs := voxel_scale
	var size := Vector3(size_in_voxels) * vs
	var base_y := -size.y * 0.5
	# Top at base_y + 0.05, the same as the district floors that reach their
	# wall bases, so doors open straight onto the street with no lip or gap.
	var tile := GameVisuals.box(self, Vector3(size.x, 0.05, size.z), Vector3(0.0, base_y + 0.025, 0.0), Color("b6c8dd"), Vector3.ZERO, "StreetTile")
	var street_material := GameVisuals.street_mat()
	if street_material != null:
		tile.material_override = street_material
