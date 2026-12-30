class_name KidModel
extends Node3D
## The rigged kid character from models/kid.glb: two skinned meshes (Kid_Body and
## Kid_Head, 26,858 tris together, head with Blink/Smile/Angry blend shapes),
## a 25-bone humanoid skeleton, six materials and eight actions.
## In the GLB the looping clips end with "_loop" (Idle_loop, Run_loop,
## Crouch_loop, Aim_loop) so Godot's glTF importer marks them as linear loops
## and strips the suffix (imported names: Idle, Run, Crouch, Aim).
## The baked 1024 atlas maps live in models/kid_textures/*.png and import as
## Godot 4.8 streamed textures.
##
## This script paints the kid for players, rivals and menu kids:
## - every material uses the baked diffuse atlas, tinted by its palette colour
##   (the atlas stores neutral luminance for tinted cloth, fur and skin, and
##   full colour for KidDark: trousers, boots, hair, eyes and buttons)
## - every surface also uses the baked normal and roughness maps
## and builds the AnimationTree blend tree used by gameplay:
##   Locomotion (Idle_loop <-> Run_loop) -> Ground (+ Crouch_loop) -> AimBlend
##   (+ Aim_loop) -> Throw / Jump / Hit one-shots -> KnockoutBlend (+ Knockout).
## start_ragdoll()/stop_ragdoll() hand the skeleton to the physics ragdoll
## (KidRagdoll, knocked-out kids) and back to the blend tree again.

const CULL_MARGIN := 0.6
## Victory celebration clips baked into kid.glb / santa.glb (from src/kid_anim.py).
const VICTORY_CLIPS: Array[String] = ["Victory_Wave", "Victory_Jump", "Victory_Spin", "Victory_Dance", "Victory_Flex"]

## Model assets. Subclasses (SantaModel) override _model_prefix() and
## _model_scene_path() to load a different GLB and atlas with the same rig.
var _scene_res: PackedScene
var _diffuse_tex: Texture2D
var _normal_tex: Texture2D
var _rough_tex: Texture2D
var _prefix := ""
var _victory_clip := ""

## Shared materials: the same material name and colour is reused by every kid.
static var _material_cache: Dictionary = {}

var mesh: MeshInstance3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var tree: AnimationNodeBlendTree
var hand_attach: BoneAttachment3D
var held_ball: MeshInstance3D
var meshes: Array[MeshInstance3D] = []
## Physics ragdoll (created on the first knock-out, see start_ragdoll()).
var ragdoll: KidRagdoll

var _rig_root: Node3D
var _surface_index: Dictionary = {}
var _colors: Dictionary = {}
var _built := false
## Smoothed blend targets used by drive_anim_smooth() so pose changes ease in
## and out instead of stepping between clips.
var _smooth_move := 0.0
var _smooth_crouch := 0.0
var _smooth_aim := 0.0


func _ready() -> void:
	ensure_built()


## Asset name prefix (kid_diffuse.png / santa_diffuse.png).
func _model_prefix() -> String:
	return "kid"


func _model_scene_path() -> String:
	return "res://models/kid.glb"


func _texture_dir() -> String:
	return "res://models/kid_textures/"


func _load_assets() -> void:
	if _scene_res != null:
		return
	_prefix = _model_prefix()
	_scene_res = load(_model_scene_path()) as PackedScene
	var dir := _texture_dir()
	_diffuse_tex = load(dir + _prefix + "_diffuse.png") as Texture2D
	_normal_tex = load(dir + _prefix + "_normal.png") as Texture2D
	_rough_tex = load(dir + _prefix + "_roughness.png") as Texture2D


## Build the model, animation tree and hand socket once. Safe to call before
## or after the node enters the tree.
func ensure_built() -> void:
	if _built:
		return
	_built = true
	_load_assets()
	_rig_root = _scene_res.instantiate() as Node3D
	_rig_root.name = "Model"
	add_child(_rig_root)

	mesh = _rig_root.find_child("Kid_Body", true, false) as MeshInstance3D
	var head_mesh := _rig_root.find_child("Kid_Head", true, false) as MeshInstance3D
	skeleton = _rig_root.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = _rig_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# Skinned characters move beyond their rest AABB during squash and stretch
	# jumps, so give the frustum culler a small margin instead of popping.
	for part: MeshInstance3D in [mesh, head_mesh]:
		if part == null:
			continue
		part.extra_cull_margin = CULL_MARGIN
		meshes.append(part)
		for i in part.mesh.get_surface_count():
			var m := part.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null and not m.resource_name.is_empty():
				# KidTrim and KidDark exist on both meshes, so a material name
				# maps to a list of [mesh, surface] entries.
				var key := String(m.resource_name)
				if not _surface_index.has(key):
					_surface_index[key] = []
				(_surface_index[key] as Array).append([part, i])

	# Hand socket: the held snowball (and the ball origin for throws) follows
	# the right hand bone.
	hand_attach = BoneAttachment3D.new()
	hand_attach.name = "HandSocket"
	hand_attach.bone_name = "Hand_R"
	skeleton.add_child(hand_attach)
	held_ball = MeshInstance3D.new()
	held_ball.name = "HeldSnowball"
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.125
	ball_mesh.height = 0.25
	ball_mesh.radial_segments = 14
	ball_mesh.rings = 7
	ball_mesh.material = GameVisuals.mat(Color("f7fbff"), 0.8)
	held_ball.mesh = ball_mesh
	held_ball.position = Vector3(0.0, 0.085, 0.0)
	held_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_ball.visible = false
	hand_attach.add_child(held_ball)

	_build_blend_tree()


func _build_blend_tree() -> void:
	tree = AnimationNodeBlendTree.new()
	# The GLB clips are named Idle_loop/Run_loop/Crouch_loop/Aim_loop; Godot's
	# glTF importer strips the suffix and imports them as linear loops named
	# Idle, Run, Crouch and Aim.
	_add_clip("Idle", "Idle", Animation.LOOP_LINEAR, Vector2(-620, -260))
	_add_clip("Run", "Run", Animation.LOOP_LINEAR, Vector2(-620, -80))
	_add_clip("Crouch", "Crouch", Animation.LOOP_LINEAR, Vector2(-620, 100))
	_add_clip("Aim", "Aim", Animation.LOOP_LINEAR, Vector2(-620, 280))
	_add_clip("Knockout", "Knockout", Animation.LOOP_NONE, Vector2(-620, 460))
	_add_clip("Throw", "Throw", Animation.LOOP_NONE, Vector2(120, -420))
	_add_clip("Jump", "Jump", Animation.LOOP_NONE, Vector2(350, -420))
	_add_clip("Hit", "Hit", Animation.LOOP_NONE, Vector2(580, -420))

	# Idle <-> Run (parameter "Locomotion").
	var loco := AnimationNodeBlend2.new()
	tree.add_node("Locomotion", loco, Vector2(-330, -160))
	tree.connect_node("Locomotion", 0, "Idle")
	tree.connect_node("Locomotion", 1, "Run")
	# + Crouch loop (parameter "Ground").
	var ground := AnimationNodeBlend2.new()
	tree.add_node("Ground", ground, Vector2(-120, -60))
	tree.connect_node("Ground", 0, "Locomotion")
	tree.connect_node("Ground", 1, "Crouch")
	# + Aim hold (parameter "AimBlend").
	var aim := AnimationNodeBlend2.new()
	tree.add_node("AimBlend", aim, Vector2(90, 20))
	tree.connect_node("AimBlend", 0, "Ground")
	tree.connect_node("AimBlend", 1, "Aim")
	# Throw, Jump and Hit play once over the current pose (parameters
	# "ThrowShot", "JumpShot", "HitShot" carry the one-shot request).
	var throw_shot := AnimationNodeOneShot.new()
	throw_shot.fadein_time = 0.07
	throw_shot.fadeout_time = 0.20
	tree.add_node("ThrowShot", throw_shot, Vector2(300, 20))
	tree.connect_node("ThrowShot", 0, "AimBlend")
	tree.connect_node("ThrowShot", 1, "Throw")
	var jump_shot := AnimationNodeOneShot.new()
	jump_shot.fadein_time = 0.06
	jump_shot.fadeout_time = 0.16
	tree.add_node("JumpShot", jump_shot, Vector2(510, 20))
	tree.connect_node("JumpShot", 0, "ThrowShot")
	tree.connect_node("JumpShot", 1, "Jump")
	var hit_shot := AnimationNodeOneShot.new()
	hit_shot.fadein_time = 0.05
	hit_shot.fadeout_time = 0.18
	tree.add_node("HitShot", hit_shot, Vector2(720, 20))
	tree.connect_node("HitShot", 0, "JumpShot")
	tree.connect_node("HitShot", 1, "Hit")
	# Knockout holds its last frame; parameter "KnockoutBlend" lays the kid
	# down (0 = standing, 1 = flat on the snow).
	var knock := AnimationNodeBlend2.new()
	tree.add_node("KnockoutBlend", knock, Vector2(930, 20))
	tree.connect_node("KnockoutBlend", 0, "HitShot")
	tree.connect_node("KnockoutBlend", 1, "Knockout")
	tree.connect_node("output", 0, "KnockoutBlend")

	anim_tree = AnimationTree.new()
	anim_tree.name = "KidAnimationTree"
	anim_tree.tree_root = tree
	_rig_root.add_child(anim_tree)
	anim_tree.anim_player = NodePath("../AnimationPlayer")
	anim_tree.active = true


func _add_clip(node_name: String, clip: StringName, loop: Animation.LoopMode, pos: Vector2) -> void:
	var node := AnimationNodeAnimation.new()
	node.animation = clip
	node.loop_mode = loop
	tree.add_node(node_name, node, pos)


## Paint the separate materials. Every material is the baked diffuse atlas
## tinted by its palette colour: coat, hat, scarf, skin and trim use their
## palette colour; dark details (trousers, boots, hair, eyes, buttons) keep
## the atlas colours untinted (white). All of them use the baked normal and
## roughness maps.
func apply_colors(coat: Color, hat: Color, scarf: Color, skin: Color, trim: Color = Color("fff4e6")) -> void:
	ensure_built()
	_colors = {"coat": coat, "hat": hat, "scarf": scarf, "skin": skin, "trim": trim}
	_override_surface("KidCoat", _tinted_material("KidCoat", coat))
	_override_surface("KidHat", _tinted_material("KidHat", hat))
	_override_surface("KidScarf", _tinted_material("KidScarf", scarf))
	_override_surface("KidSkin", _tinted_material("KidSkin", skin))
	_override_surface("KidTrim", _tinted_material("KidTrim", trim))
	_override_surface("KidDark", _tinted_material("KidDark", Color.WHITE))


## Colour of a palette part ("coat", "hat", "scarf", "skin").
func part_color(part: String) -> Color:
	return _colors.get(part, Color.WHITE)


## Material that is active on a named surface ("KidCoat" ... "KidDark").
func surface_material(material_name: String) -> StandardMaterial3D:
	var entries: Array = _surface_index.get(material_name, [])
	if entries.is_empty():
		return null
	var first: Array = entries[0] as Array
	var part: MeshInstance3D = first[0] as MeshInstance3D
	return part.get_surface_override_material(int(first[1])) as StandardMaterial3D


## Every surface with this material name (on the body and/or the head) gets
## the same shared material.
func _override_surface(material_name: String, material: StandardMaterial3D) -> void:
	for entry: Array in _surface_index.get(material_name, []):
		var part: MeshInstance3D = entry[0] as MeshInstance3D
		part.set_surface_override_material(int(entry[1]), material)


func _tinted_material(material_name: String, tint: Color) -> StandardMaterial3D:
	var key := "%s:tint:%s:%s" % [_prefix, material_name, tint.to_html(true)]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = material_name
	m.albedo_color = tint
	m.albedo_texture = _diffuse_tex
	m.metallic = 0.0
	m.metallic_specular = 0.35
	m.roughness = 1.0
	m.roughness_texture = _rough_tex
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = _normal_tex
	m.normal_scale = 1.0
	_material_cache[key] = m
	return m


# -- Blend tree control -------------------------------------------------------

## Set all three looping pose blends at once: move 0 = Idle, 1 = Run;
## crouch and aim 0/1 blend toward their loops.
func drive_anim(move: float, crouch: float, aim: float) -> void:
	set_locomotion(move)
	set_crouch(crouch)
	set_aim(aim)


## Smooth version of drive_anim(): each blend eases toward its target with an
## exponential curve, so Idle/Run, Crouch and Aim cross-fade over a few frames
## instead of snapping. `rate` scales the blend speed (1 = normal gameplay).
func drive_anim_smooth(move: float, crouch: float, aim: float, delta: float, rate: float = 1.0) -> void:
	var k := clampf(delta, 0.0, 0.1) * rate
	_smooth_move = lerpf(_smooth_move, clampf(move, 0.0, 1.0), 1.0 - exp(-12.0 * k))
	_smooth_crouch = lerpf(_smooth_crouch, clampf(crouch, 0.0, 1.0), 1.0 - exp(-16.0 * k))
	_smooth_aim = lerpf(_smooth_aim, clampf(aim, 0.0, 1.0), 1.0 - exp(-16.0 * k))
	_set_blend("Locomotion", _smooth_move)
	_set_blend("Ground", _smooth_crouch)
	_set_blend("AimBlend", _smooth_aim)


func set_locomotion(amount: float) -> void:
	_smooth_move = clampf(amount, 0.0, 1.0)
	_set_blend("Locomotion", amount)


func set_crouch(amount: float) -> void:
	_smooth_crouch = clampf(amount, 0.0, 1.0)
	_set_blend("Ground", amount)


func set_aim(amount: float) -> void:
	_smooth_aim = clampf(amount, 0.0, 1.0)
	_set_blend("AimBlend", amount)


## 0 = standing, 1 = knocked out (the Knockout clip holds its last frame).
func set_knockout(amount: float) -> void:
	_set_blend("KnockoutBlend", amount)


func play_throw() -> void:
	_fire("ThrowShot")


func play_jump() -> void:
	_fire("JumpShot")


func play_hit() -> void:
	_fire("HitShot")


# -- Victory clips ------------------------------------------------------------

## Play one of the baked victory clips (Victory_Wave, Victory_Jump,
## Victory_Spin, Victory_Dance, Victory_Flex) on the raw AnimationPlayer,
## bypassing the gameplay blend tree. The clip loops until
## stop_victory_anim() / reset_anim() is called. Returns false when the clip
## is missing from the model.
func play_victory_anim(clip_name: String) -> bool:
	ensure_built()
	if anim_player == null or not anim_player.has_animation(clip_name):
		return false
	if anim_tree != null:
		anim_tree.active = false
	_victory_clip = clip_name
	if not anim_player.animation_finished.is_connected(_on_victory_finished):
		anim_player.animation_finished.connect(_on_victory_finished)
	anim_player.play(clip_name)
	anim_player.seek(0.0, true)
	return true


func _on_victory_finished(_anim_name: StringName) -> void:
	if _victory_clip != "" and anim_player != null:
		anim_player.play(_victory_clip)


## Name of the victory clip currently playing ("" when none).
func victory_clip() -> String:
	return _victory_clip


## Back from a victory clip to the normal blend tree.
func stop_victory_anim() -> void:
	if _victory_clip == "":
		return
	_victory_clip = ""
	if anim_player != null:
		anim_player.stop()
	if anim_tree != null:
		anim_tree.active = true
	reset_anim()


## Back to the neutral standing pose (respawn, reset).
func reset_anim() -> void:
	if _victory_clip != "":
		_victory_clip = ""
		if anim_player != null:
			anim_player.stop()
		if anim_tree != null:
			anim_tree.active = true
	if anim_tree == null:
		return
	_smooth_move = 0.0
	_smooth_crouch = 0.0
	_smooth_aim = 0.0
	for shot in ["ThrowShot", "JumpShot", "HitShot"]:
		anim_tree.set("parameters/%s/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	for blend in ["Locomotion", "Ground", "AimBlend", "KnockoutBlend"]:
		_set_blend(blend, 0.0)


# -- Ragdoll ------------------------------------------------------------------

## Start the physics ragdoll: the kid goes limp and the skeleton follows the
## physics bodies. `velocity` is the launch velocity in m/s and `spin` the base
## angular velocity in rad/s. Returns false when the model has no skeleton.
func start_ragdoll(velocity: Vector3 = Vector3.ZERO, spin: Vector3 = Vector3.ZERO) -> bool:
	ensure_built()
	if skeleton == null:
		return false
	if ragdoll == null:
		ragdoll = KidRagdoll.new()
		ragdoll.name = "Ragdoll"
		add_child(ragdoll)
	return ragdoll.start(self, velocity, spin)


## Stop the ragdoll, give the skeleton back to the animation tree and reset the
## blend tree to the standing pose (respawn, restart).
func stop_ragdoll() -> void:
	if ragdoll != null and ragdoll.is_active():
		ragdoll.stop()
	if skeleton != null:
		skeleton.reset_bone_poses()
	if anim_tree != null:
		anim_tree.active = true
	reset_anim()


func is_ragdolled() -> bool:
	return ragdoll != null and ragdoll.is_active()


## Turn ragdoll body collision on or off (a fully faded rival body stops
## blocking the player). Does nothing when the ragdoll is not active.
func set_ragdoll_solid(enabled: bool) -> void:
	if ragdoll != null:
		ragdoll.set_solid(enabled)


## World position of the pelvis while ragdolled (the ground shadow follows it).
func ragdoll_hip_position() -> Vector3:
	if ragdoll != null and ragdoll.is_active():
		return ragdoll.hip_position()
	return global_position + Vector3(0.0, 0.6, 0.0)


func _set_blend(node_name: String, amount: float) -> void:
	if anim_tree != null:
		anim_tree.set("parameters/%s/blend_amount" % node_name, clampf(amount, 0.0, 1.0))


func _fire(node_name: String) -> void:
	if anim_tree != null:
		anim_tree.set("parameters/%s/request" % node_name, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func blend_amount(node_name: String) -> float:
	if anim_tree == null:
		return 0.0
	return float(anim_tree.get("parameters/%s/blend_amount" % node_name))
