class_name MallCopModel
extends KidModel
## The mall cop model (models/mall_cop.glb + models/mall_cop_textures/).
## Built in Blender with the same quad kit, baked atlas, 25-bone rig, clips and
## palette material classes as the kid and Santa; only the asset paths and the
## default navy + high-vis police colours differ.

const COP_COAT := Color("1d3557")
const COP_HAT := Color("14213d")
const COP_SCARF := Color("d9f02a")
const COP_SKIN := Color("f6c8a8")
const COP_TRIM := Color("ffd166")


func _model_prefix() -> String:
	return "mall_cop"


func _model_scene_path() -> String:
	return "res://models/mall_cop.glb"


func _texture_dir() -> String:
	return "res://models/mall_cop_textures/"


func apply_cop_colors() -> void:
	apply_colors(COP_COAT, COP_HAT, COP_SCARF, COP_SKIN, COP_TRIM)
