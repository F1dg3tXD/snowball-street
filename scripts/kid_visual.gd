class_name KidVisual
extends RefCounted
## Builds a stylized kid from primitives: coat capsule body, round head, winter
## hat with pom-pom, scarf, mittens, eyes and a throw arm. The same builder is
## used for the red player and every differently coloured enemy.

const SKIN_TONES := [
	Color("f6c8a8"),
	Color("e8b48f"),
	Color("cf9b77"),
	Color("f2c6a0"),
]


static func build(parent: Node3D, coat: Color, hat: Color, scarf: Color, skin: Color = Color("f6c8a8"), trim: Color = Color("fff4e6")) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	var shadow := GameVisuals.flat_shadow(parent, 0.48)

	var visual := Node3D.new()
	visual.name = "Visual"
	parent.add_child(visual)

	# Boots (dark, small) poke out under the coat.
	_track(meshes, GameVisuals.sphere(visual, 0.16, Vector3(-0.17, 0.11, -0.04), Color("2b3a55"), Vector3(0.95, 0.62, 1.35), "BootL"))
	_track(meshes, GameVisuals.sphere(visual, 0.16, Vector3(0.17, 0.11, -0.04), Color("2b3a55"), Vector3(0.95, 0.62, 1.35), "BootR"))

	# Coat body.
	_track(meshes, GameVisuals.capsule(visual, 0.37, 1.0, Vector3(0.0, 0.66, 0.0), coat, Vector3.ZERO, "Body"))
	var zip_color := trim.lerp(coat, 0.25)
	_track(meshes, GameVisuals.box(visual, Vector3(0.07, 0.44, 0.035), Vector3(0.0, 0.67, -0.352), zip_color, Vector3.ZERO, "Zipper"))
	_track(meshes, GameVisuals.sphere(visual, 0.036, Vector3(0.0, 0.82, -0.374), trim, Vector3.ONE, "ButtonTop"))
	_track(meshes, GameVisuals.sphere(visual, 0.036, Vector3(0.0, 0.62, -0.372), trim, Vector3.ONE, "ButtonBottom"))

	# Head and face (the face looks toward local -Z, the game's forward).
	_track(meshes, GameVisuals.sphere(visual, 0.275, Vector3(0.0, 1.30, 0.0), skin, Vector3.ONE, "Head"))
	_track(meshes, GameVisuals.sphere(visual, 0.034, Vector3(-0.095, 1.32, -0.248), Color("1f2937"), Vector3(1.0, 1.2, 0.6), "EyeL"))
	_track(meshes, GameVisuals.sphere(visual, 0.034, Vector3(0.095, 1.32, -0.248), Color("1f2937"), Vector3(1.0, 1.2, 0.6), "EyeR"))
	_track(meshes, GameVisuals.sphere(visual, 0.045, Vector3(0.0, 1.25, -0.272), Color("e8927c"), Vector3.ONE, "Nose"))
	_track(meshes, GameVisuals.sphere(visual, 0.05, Vector3(-0.17, 1.23, -0.205), Color("f09a8a"), Vector3(1.0, 0.55, 0.35), "CheekL"))
	_track(meshes, GameVisuals.sphere(visual, 0.05, Vector3(0.17, 1.23, -0.205), Color("f09a8a"), Vector3(1.0, 0.55, 0.35), "CheekR"))

	# Winter hat: tapered cap, cream brim and pom-pom.
	_track(meshes, GameVisuals.cylinder(visual, 0.25, 0.30, 0.26, Vector3(0.0, 1.56, 0.0), hat, Vector3.ZERO, "Hat"))
	_track(meshes, GameVisuals.cylinder(visual, 0.325, 0.325, 0.085, Vector3(0.0, 1.45, 0.0), trim, Vector3.ZERO, "HatBrim"))
	_track(meshes, GameVisuals.sphere(visual, 0.095, Vector3(0.0, 1.73, 0.0), trim, Vector3.ONE, "HatPom"))

	# Scarf wrap and a hanging tail.
	_track(meshes, GameVisuals.cylinder(visual, 0.245, 0.275, 0.12, Vector3(0.0, 1.075, 0.0), scarf, Vector3.ZERO, "Scarf"))
	_track(meshes, GameVisuals.box(visual, Vector3(0.13, 0.34, 0.10), Vector3(0.20, 0.91, 0.22), scarf, Vector3(8.0, 0.0, -12.0), "ScarfTail"))

	# Left arm (static, slightly out).
	var left_arm := Node3D.new()
	left_arm.name = "LeftArm"
	left_arm.position = Vector3(-0.40, 0.98, 0.0)
	left_arm.rotation.z = -0.16
	visual.add_child(left_arm)
	_track(meshes, GameVisuals.capsule(left_arm, 0.10, 0.50, Vector3(0.0, -0.22, 0.0), coat, Vector3.ZERO, "LeftSleeve"))
	_track(meshes, GameVisuals.sphere(left_arm, 0.105, Vector3(0.0, -0.49, 0.0), trim, Vector3.ONE, "LeftMitten"))

	# Right arm is the animated throw arm. It starts at a slight outward angle;
	# gameplay code changes its rotation.x to wind up and swing forward.
	var throw_arm := Node3D.new()
	throw_arm.name = "ThrowArm"
	throw_arm.position = Vector3(0.40, 0.98, 0.0)
	throw_arm.rotation.z = 0.16
	visual.add_child(throw_arm)
	_track(meshes, GameVisuals.capsule(throw_arm, 0.10, 0.50, Vector3(0.0, -0.22, 0.0), coat, Vector3.ZERO, "RightSleeve"))
	_track(meshes, GameVisuals.sphere(throw_arm, 0.105, Vector3(0.0, -0.49, 0.0), trim, Vector3.ONE, "RightMitten"))

	# Snowball held in the throw hand, shown only while aiming / throwing.
	var held := GameVisuals.sphere(throw_arm, 0.125, Vector3(0.0, -0.60, 0.0), Color("f7fbff"), Vector3.ONE, "HeldSnowball")
	held.visible = false

	return {
		"visual": visual,
		"shadow": shadow,
		"throw_arm": throw_arm,
		"held_snowball": held,
		"meshes": meshes,
	}


static func _track(list: Array[MeshInstance3D], mi: MeshInstance3D) -> void:
	list.append(mi)
