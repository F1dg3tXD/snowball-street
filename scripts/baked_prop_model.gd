class_name BakedPropModel
extends Node3D
## Instantiates one of the Blender-built rigged prop GLBs (gate, mall doors or
## the giant key) and drives its baked AnimationPlayer clips.

var scene_root: Node3D = null
var anim_player: AnimationPlayer = null
var meshes: Array[MeshInstance3D] = []
var loaded := false
var scene_path := ""


## Load the GLB and add it under this node. Safe before or after add_child().
func setup(p_scene_path: String, model_scale: float = 1.0) -> void:
	scene_path = p_scene_path
	var packed := load(p_scene_path) as PackedScene
	if packed == null:
		return
	scene_root = packed.instantiate() as Node3D
	scene_root.name = "Model"
	scene_root.scale = Vector3.ONE * model_scale
	add_child(scene_root)
	anim_player = scene_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for node: Node in scene_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			meshes.append(mi)
	loaded = scene_root != null


func clips() -> Array[String]:
	var out: Array[String] = []
	if anim_player == null:
		return out
	for clip: StringName in anim_player.get_animation_list():
		out.append(String(clip))
	return out


## Resolve a clip name, accepting the Blender "_loop" suffix or Godot's
## stripped loop name ("Spin_loop" -> "Spin").
func _resolve_clip(clip: String) -> String:
	if anim_player == null:
		return ""
	if anim_player.has_animation(clip):
		return clip
	if clip.ends_with("_loop"):
		var stripped := clip.trim_suffix("_loop")
		if anim_player.has_animation(stripped):
			return stripped
	elif anim_player.has_animation(clip + "_loop"):
		return clip + "_loop"
	return ""


func has_clip(clip: String) -> bool:
	return _resolve_clip(clip) != ""


func clip_length(clip: String) -> float:
	var resolved := _resolve_clip(clip)
	if resolved == "":
		return 0.0
	return anim_player.get_animation(resolved).length


func play_clip(clip: String, speed: float = 1.0, loop: bool = false) -> bool:
	var resolved := _resolve_clip(clip)
	if resolved == "":
		return false
	if anim_player.is_playing() and anim_player.current_animation == resolved:
		anim_player.stop()
	var anim := anim_player.get_animation(resolved)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	anim_player.speed_scale = speed
	anim_player.play(resolved)
	return true


## Put a clip on its last frame at once (used when a late joiner syncs an
## already-opened gate or mall door).
func finish_clip_instant(clip: String) -> bool:
	var resolved := _resolve_clip(clip)
	if resolved == "":
		return false
	var anim := anim_player.get_animation(resolved)
	if anim != null:
		anim.loop_mode = Animation.LOOP_NONE
	anim_player.speed_scale = 1.0
	anim_player.play(resolved)
	anim_player.seek(anim.length if anim != null else 0.0, true)
	anim_player.pause()
	return true
