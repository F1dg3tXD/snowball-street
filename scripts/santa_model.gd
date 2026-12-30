class_name SantaModel
extends KidModel
## The mall Santa model (models/santa.glb + models/santa_textures/santa_*.png).
## Built with the same kit, rig, clips and six palette surface classes as the
## kid, so the same blend tree and animation calls drive him. Only the asset
## paths differ.


func _model_prefix() -> String:
	return "santa"


func _model_scene_path() -> String:
	return "res://models/santa.glb"


func _texture_dir() -> String:
	return "res://models/santa_textures/"
