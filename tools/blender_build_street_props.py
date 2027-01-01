"""Build the Snowball Street neighborhood (street) prop kit as GLB models.

Run headless:
    /home/f1dg3t/.local/bin/blender --background --factory-startup --python tools/blender_build_street_props.py

Every prop is a stylized low-poly, solid-color (untextured) model exported to
models/props/street_<name>.glb and loaded at runtime by
scripts/street_prop_library.gd. Shared conventions:

* 1 unit = 1 metre, up = +Z in Blender (+Y in Godot).
* The pivot is at the base centre: origin on the ground at the footprint
  centre, lowest vertex at z = 0.
* The front of every prop faces Blender +Y (Godot -Z), width is along X.
* Each GLB holds ONE joined mesh object named exactly like the file with
  several solid-color Principled BSDF materials (no image textures, no UV
  needs, no lettering, no scripts, no collision, no lights or cameras).
* 200-3000 triangles per prop.

The script is deterministic and re-runnable; it rebuilds every prop from
scratch (fixed geometry, no randomness).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "models", "props")
PARTS = []
TRI_BUDGET = {"street_pine_a": 3600, "street_pine_b": 3600}


# -- Materials ------------------------------------------------------------------

def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_lin(hex_color):
    h = hex_color.lstrip("#")
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))


# name -> (hex sRGB, roughness, metallic, emission hex or None, emission strength)
PALETTE = {
    "Snow": ("#f3f7fb", 0.88, 0.0, None, 0.0),
    "SnowShade": ("#dde8f3", 0.92, 0.0, None, 0.0),
    "Ice": ("#8fd3f4", 0.08, 0.15, None, 0.0),
    "IceWhite": ("#e8f8ff", 0.12, 0.05, None, 0.0),
    "IceDeep": ("#5fb3e0", 0.10, 0.10, None, 0.0),
    "Iron": ("#1f2937", 0.45, 0.60, None, 0.0),
    "IronDark": ("#111827", 0.55, 0.40, None, 0.0),
    "LampGlow": ("#ffd9a0", 0.30, 0.00, "#ffd08a", 2.6),
    "Wood": ("#8a5a34", 0.75, 0.0, None, 0.0),
    "WoodDark": ("#5a3a22", 0.78, 0.0, None, 0.0),
    "WoodLight": ("#b07a48", 0.72, 0.0, None, 0.0),
    "Pine": ("#1f6b45", 0.85, 0.0, None, 0.0),
    "PineDark": ("#145233", 0.85, 0.0, None, 0.0),
    "Red": ("#c62828", 0.55, 0.0, None, 0.0),
    "RedDark": ("#8e1b1b", 0.60, 0.0, None, 0.0),
    "ScarfRed": ("#b91c1c", 0.85, 0.0, None, 0.0),
    "Blue": ("#2563eb", 0.50, 0.0, None, 0.0),
    "BlueDark": ("#1e3a8a", 0.55, 0.0, None, 0.0),
    "Green": ("#2e7d32", 0.55, 0.0, None, 0.0),
    "Purple": ("#7c3aed", 0.50, 0.0, None, 0.0),
    "Gold": ("#f2b134", 0.30, 0.90, None, 0.0),
    "Slate": ("#475569", 0.50, 0.50, None, 0.0),
    "Stone": ("#9aa5b1", 0.85, 0.0, None, 0.0),
    "StoneLight": ("#b7c1cc", 0.85, 0.0, None, 0.0),
    "Soil": ("#4a3525", 0.95, 0.0, None, 0.0),
    "Carrot": ("#f97316", 0.60, 0.0, None, 0.0),
    "Coal": ("#15171c", 0.60, 0.0, None, 0.0),
    "Brown": ("#6d4c41", 0.80, 0.0, None, 0.0),
    "Rope": ("#c9a26b", 0.90, 0.0, None, 0.0),
}


def M(name):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    hex_color, rough, metal, emit_hex, emit_strength = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    lin = hex_lin(hex_color)
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit_hex is not None:
        elin = hex_lin(emit_hex)
        bsdf.inputs["Emission Color"].default_value = (elin[0], elin[1], elin[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


# -- Low-level mesh helpers -----------------------------------------------------

def _obj_from_bm(name, bm, material, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0), smooth=False, smooth_test=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth_test is not None:
        for p in me.polygons:
            p.use_smooth = bool(smooth_test(p))
    elif smooth:
        for p in me.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    me.materials.append(material)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, "XYZ")
    PARTS.append(obj)
    return obj


def _side_smooth(normal_z_limit=0.92):
    return lambda p: abs(p.normal.z) < normal_z_limit


def box(name, size, loc, mat, rot=(0.0, 0.0, 0.0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0.0:
        b = min(bevel, min(size) * 0.42)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return _obj_from_bm(name, bm, M(mat), loc, rot)


def cyl(name, r1, r2, depth, loc, mat, rot=(0.0, 0.0, 0.0), segs=12, smooth=True, cap=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if smooth and cap:
        test = _side_smooth()
    elif smooth:
        test = lambda p: True
    else:
        test = lambda p: False
    return _obj_from_bm(name, bm, M(mat), loc, rot, smooth_test=test)


def cyl_between(name, p1, p2, r, mat, segs=8, r2=None):
    p1 = Vector(p1)
    p2 = Vector(p2)
    d = p2 - p1
    length = d.length
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=(r if r2 is None else r2), depth=length)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    obj = _obj_from_bm(name, bm, M(mat), (p1 + p2) * 0.5, smooth_test=_side_smooth())
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
    return obj


def sphere(name, radius, loc, mat, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0), u=12, v=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    for vert in bm.verts:
        vert.co.x *= scale[0]
        vert.co.y *= scale[1]
        vert.co.z *= scale[2]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return _obj_from_bm(name, bm, M(mat), loc, rot, smooth=True)


def ico(name, radius, loc, mat, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0), subdiv=1, smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    for vert in bm.verts:
        vert.co.x *= scale[0]
        vert.co.y *= scale[1]
        vert.co.z *= scale[2]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return _obj_from_bm(name, bm, M(mat), loc, rot, smooth_test=(None if smooth else (lambda p: False)))


def torus(name, major, minor, loc, mat, rot=(0.0, 0.0, 0.0), major_segs=16, minor_segs=6):
    bm = bmesh.new()
    rings = []
    for i in range(major_segs):
        a = 2.0 * math.pi * i / major_segs
        ring = []
        for j in range(minor_segs):
            b = 2.0 * math.pi * j / minor_segs
            rr = major + minor * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), minor * math.sin(b))))
        rings.append(ring)
    for i in range(major_segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % major_segs]
        for j in range(minor_segs):
            bm.faces.new((r0[j], r1[j], r1[(j + 1) % minor_segs], r0[(j + 1) % minor_segs]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return _obj_from_bm(name, bm, M(mat), loc, rot, smooth=True)


def poly_xz(name, pts, thickness, loc, mat, rot=(0.0, 0.0, 0.0)):
    """Extrude a flat polygon given as (x, z) points along Y (centred on y = 0)."""
    bm = bmesh.new()
    half = thickness * 0.5
    front = [bm.verts.new((x, -half, z)) for x, z in pts]
    back = [bm.verts.new((x, half, z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return _obj_from_bm(name, bm, M(mat), loc, rot)


def sphere_front_y(cx, cy, cz, r, px, pz, offset=0.0):
    """Point on the +Y hemisphere of a sphere for the given x and z."""
    d2 = r * r - (px - cx) ** 2 - (pz - cz) ** 2
    return Vector((px, cy + math.sqrt(max(d2, 0.02 * r * r)) + offset, pz))


# -- Prop builders ---------------------------------------------------------------

def street_lamp():
    cyl("LampPlinth", 0.24, 0.20, 0.18, (0, 0, 0.09), "Iron", segs=12)
    cyl("LampCollar", 0.145, 0.11, 0.24, (0, 0, 0.30), "Iron", segs=12)
    torus("LampRingA", 0.105, 0.028, (0, 0, 0.43), "Gold", major_segs=12, minor_segs=6)
    cyl("LampPost", 0.075, 0.052, 3.05, (0, 0, 0.42 + 1.525), "Iron", segs=10)
    torus("LampRingB", 0.074, 0.03, (0, 0, 3.30), "Gold", major_segs=12, minor_segs=6)
    cyl("LampBracket", 0.07, 0.21, 0.16, (0, 0, 3.47 + 0.08), "Iron", segs=8)
    # square lantern: tapered glass core in a dark iron cage
    cyl("LampGlass", 0.27, 0.27, 0.42, (0, 0, 3.63 + 0.21), "LampGlow", rot=(0, 0, math.radians(45)), segs=4, smooth=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("LampFrame", (0.04, 0.04, 0.47), (sx * 0.188, sy * 0.188, 3.845), "Iron")
    box("LampFrameBase", (0.46, 0.46, 0.04), (0, 0, 3.645), "Iron")
    box("LampFrameTop", (0.46, 0.46, 0.04), (0, 0, 4.055), "Iron")
    cyl("LampRoof", 0.36, 0.03, 0.26, (0, 0, 4.075 + 0.13), "Iron", rot=(0, 0, math.radians(45)), segs=4, smooth=False)
    ico("LampFinial", 0.05, (0, 0, 4.36), "Gold", subdiv=1)
    sphere("LampSnow", 0.17, (0.04, -0.03, 4.275), "Snow", scale=(1.0, 0.95, 0.52), u=10, v=6)


def street_bench():
    for y in (-0.20, -0.065, 0.07, 0.205):
        box("BenchSeatSlat", (2.0, 0.115, 0.045), (0, y, 0.455), "Wood", bevel=0.012)
    for z in (0.62, 0.78, 0.94):
        box("BenchBackSlat", (2.0, 0.045, 0.12), (0, 0.345, z), "Wood", bevel=0.012)
    for sx in (-1, 1):
        x = sx * 0.86
        box("BenchLegFront", (0.07, 0.07, 0.44), (x, -0.21, 0.22), "Iron")
        box("BenchLegBack", (0.07, 0.07, 0.44), (x, 0.27, 0.22), "Iron")
        box("BenchSeatRail", (0.07, 0.62, 0.06), (x, 0.03, 0.41), "Iron")
        box("BenchBackPost", (0.07, 0.06, 0.60), (x, 0.33, 0.71), "Iron")
        box("BenchArmRest", (0.09, 0.56, 0.05), (x, 0.02, 0.70), "Iron")
        box("BenchArmPost", (0.05, 0.05, 0.22), (x, -0.23, 0.57), "Iron")
        sphere("BenchArmSnow", 0.09, (x, 0.0, 0.745), "Snow", scale=(1.1, 2.6, 0.38), u=10, v=6)
    box("BenchSeatSnow", (1.86, 0.50, 0.05), (0, 0.005, 0.505), "Snow", bevel=0.022)
    for sx in (-0.62, 0.0, 0.62):
        sphere("BenchSeatSnowLump", 0.16, (sx, 0.0, 0.525), "Snow", scale=(1.5, 1.45, 0.45), u=10, v=6)
    box("BenchBackSnow", (1.92, 0.10, 0.055), (0, 0.355, 1.015), "Snow", bevel=0.024)


def street_hydrant():
    cyl("HydrantFlange", 0.17, 0.15, 0.06, (0, 0, 0.03), "RedDark", segs=12)
    cyl("HydrantBody", 0.105, 0.10, 0.46, (0, 0, 0.06 + 0.23), "Red", segs=12)
    cyl("HydrantFlangeMid", 0.13, 0.13, 0.045, (0, 0, 0.37), "RedDark", segs=12)
    cyl("HydrantCollar", 0.135, 0.115, 0.05, (0, 0, 0.535), "Red", segs=12)
    sphere("HydrantDome", 0.105, (0, 0, 0.555), "Red", scale=(1.0, 1.0, 0.9), u=12, v=8)
    cyl("HydrantNut", 0.04, 0.035, 0.075, (0, 0, 0.675), "Gold", segs=6, smooth=False)
    for sx in (-1, 1):
        cyl("HydrantSideNeck", 0.058, 0.058, 0.10, (sx * 0.13, 0, 0.40), "Red", rot=(0, math.radians(90), 0), segs=10)
        cyl("HydrantSideCap", 0.07, 0.07, 0.035, (sx * 0.195, 0, 0.40), "Gold", rot=(0, math.radians(90), 0), segs=6, smooth=False)
    cyl("HydrantFrontNeck", 0.072, 0.072, 0.09, (0, 0.125, 0.28), "Red", rot=(math.radians(90), 0, 0), segs=10)
    cyl("HydrantFrontCap", 0.088, 0.088, 0.035, (0, 0.185, 0.28), "Gold", rot=(math.radians(90), 0, 0), segs=6, smooth=False)
    sphere("HydrantSnowTop", 0.12, (0, 0, 0.655), "Snow", scale=(1.1, 1.1, 0.62), u=12, v=6)
    sphere("HydrantSnowSides", 0.075, (0, -0.02, 0.435), "Snow", scale=(2.9, 1.0, 0.5), u=10, v=6)


def street_mailbox():
    box("MailBase", (0.28, 0.28, 0.05), (0, 0, 0.025), "Slate", bevel=0.015)
    box("MailPost", (0.10, 0.10, 0.59), (0, 0, 0.05 + 0.295), "WoodDark", bevel=0.012)
    # body bottom at z = 0.64, arch top at z = 1.24
    box("MailBody", (0.52, 0.62, 0.34), (0, 0, 0.81), "Blue", bevel=0.03)
    cyl("MailArch", 0.26, 0.26, 0.60, (0, 0, 0.98), "Blue", rot=(math.radians(90), 0, 0), segs=14)
    box("MailDoorPanel", (0.40, 0.035, 0.24), (0, 0.305, 0.815), "BlueDark", bevel=0.012)
    box("MailSlotRim", (0.34, 0.045, 0.075), (0, 0.325, 0.885), "Gold", bevel=0.012)
    box("MailSlot", (0.27, 0.05, 0.03), (0, 0.332, 0.885), "IronDark")
    box("MailFlagArm", (0.035, 0.035, 0.22), (0.285, 0.05, 0.94), "Red")
    box("MailFlag", (0.035, 0.15, 0.085), (0.285, 0.10, 1.02), "Red", bevel=0.012)
    ico("MailFlagBolt", 0.03, (0.285, 0.05, 0.86), "Gold")
    sphere("MailSnow", 0.26, (0.0, 0.0, 1.215), "Snow", scale=(1.06, 1.18, 0.36), u=12, v=6)
    sphere("MailSnowPuff", 0.10, (0.08, -0.12, 1.295), "Snow", scale=(1.0, 1.1, 0.65), u=10, v=6)


def street_snowman():
    sphere("SnowmanBase", 0.50, (0, 0, 0.13), "SnowShade", scale=(1.1, 1.1, 0.26), u=14, v=8)
    body_c = Vector((0, 0, 0.62))
    body_r = 0.42
    torso_c = Vector((0, 0, 1.02))
    torso_r = 0.32
    head_c = Vector((0, 0, 1.44))
    head_r = 0.235
    sphere("SnowmanBody", body_r, body_c, "Snow", u=16, v=10)
    sphere("SnowmanTorso", torso_r, torso_c, "Snow", u=16, v=10)
    sphere("SnowmanHead", head_r, head_c, "Snow", u=14, v=9)
    for sx in (-1, 1):
        ico("SnowmanEye", 0.038, sphere_front_y(0, 0, head_c.z, head_r, sx * 0.082, 1.505, -0.006), "Coal")
    cyl("SnowmanNose", 0.048, 0.004, 0.24, (0, 0.30, 1.44), "Carrot", rot=(math.radians(-90), 0, 0), segs=8)
    for i, x in enumerate((-0.115, -0.062, 0.0, 0.062, 0.115)):
        z = 1.368 + 0.055 * (abs(x) / 0.115)
        ico("SnowmanMouth", 0.024, sphere_front_y(0, 0, head_c.z, head_r, x, z, 0.002), "Coal")
    for z in (0.86, 1.0, 1.14):
        ico("SnowmanButton", 0.04, sphere_front_y(0, 0, torso_c.z, torso_r, 0.0, z, -0.008), "Coal")
    torus("SnowmanScarf", 0.20, 0.062, (0, 0, 1.255), "ScarfRed", rot=(0.10, 0, 0), major_segs=16, minor_segs=6)
    box("SnowmanScarfTail", (0.11, 0.055, 0.36), (0.15, 0.33, 1.05), "ScarfRed", rot=(-0.08, 0.12, 0.08), bevel=0.02)
    box("SnowmanScarfEnd", (0.135, 0.06, 0.07), (0.17, 0.35, 0.885), "ScarfRed", rot=(-0.08, 0.12, 0.08), bevel=0.02)
    # twig arms with one branch each
    cyl_between("SnowmanArmL", (-0.27, 0.02, 1.14), (-0.86, 0.06, 1.47), 0.024, "WoodDark", segs=7, r2=0.014)
    cyl_between("SnowmanTwigL", (-0.56, 0.04, 1.32), (-0.69, 0.05, 1.60), 0.016, "WoodDark", segs=6, r2=0.008)
    cyl_between("SnowmanArmR", (0.27, 0.02, 1.14), (0.88, 0.08, 1.40), 0.024, "WoodDark", segs=7, r2=0.014)
    cyl_between("SnowmanTwigR", (0.58, 0.05, 1.28), (0.73, 0.06, 1.56), 0.016, "WoodDark", segs=6, r2=0.008)
    # top hat
    cyl("SnowmanHatBrim", 0.27, 0.27, 0.04, (0, 0, 1.655), "Coal", segs=16)
    cyl("SnowmanHatCrown", 0.17, 0.165, 0.25, (0, 0, 1.80), "Coal", segs=14)
    cyl("SnowmanHatBand", 0.176, 0.172, 0.055, (0, 0, 1.715), "ScarfRed", segs=14)
    sphere("SnowmanHatTop", 0.165, (0, 0, 1.925), "Coal", scale=(1.0, 1.0, 0.14), u=14, v=5)
    sphere("SnowmanHatSnow", 0.08, (0.14, 0.10, 1.675), "Snow", scale=(1.4, 1.0, 0.42), u=8, v=5)
    sphere("SnowmanShoulderSnow", 0.07, (-0.24, 0.0, 1.305), "Snow", scale=(1.2, 1.1, 0.5), u=8, v=5)


def _conifer(prefix, z0, trunk_h, trunk_r, tiers, snow_blobs=True):
    """Stacked cone tiers with snow caps. `tiers` are (base_z, radius, height) relative to z0."""
    cyl(prefix + "Trunk", trunk_r, trunk_r * 0.72, trunk_h, (0, 0, z0 + trunk_h * 0.5), "Brown", segs=10)
    for i, (base_rel, radius, height) in enumerate(tiers):
        base_z = z0 + base_rel
        apex = base_z + height
        color = "Pine" if i % 2 == 0 else "PineDark"
        cyl("%sTier%d" % (prefix, i), radius, 0.02, height, (0, 0, base_z + height * 0.5), color, segs=12)
        snow_h = height * 0.58
        snow_base_z = apex - snow_h * 0.94
        snow_r = radius * (1.0 - (snow_base_z - base_z) / height) * 1.16 + 0.025
        cyl("%sSnow%d" % (prefix, i), snow_r, 0.015, snow_h, (0, 0, snow_base_z + snow_h * 0.5), "Snow", segs=12)
        if snow_blobs:
            for k, ang in enumerate((0.4 + i * 0.6, 2.5 + i * 0.6, 4.6 + i * 0.6)):
                if k == 2 and i % 2 == 1:
                    continue
                rr = radius * 0.86
                sphere("%sSnowDrip" % prefix, 0.10 * radius + 0.05, (math.cos(ang) * rr, math.sin(ang) * rr, base_z + 0.10 * height), "Snow", scale=(1.0, 1.0, 0.55), u=8, v=5)


def street_pine_a():
    sphere("PineSnowBase", 0.56, (0, 0, 0.055), "SnowShade", scale=(1.0, 1.0, 0.10), u=12, v=5)
    tiers = [(0.60, 1.20, 1.45), (1.60, 0.94, 1.32), (2.45, 0.70, 1.22), (3.20, 0.46, 1.12), (3.86, 0.25, 0.60)]
    _conifer("Pine", 0.0, 0.62, 0.17, tiers)


def street_pine_b():
    sphere("SpruceSnowBase", 0.46, (0, 0, 0.045), "SnowShade", scale=(1.0, 1.0, 0.10), u=12, v=5)
    tiers = [(0.36, 0.92, 0.92), (0.86, 0.84, 0.88), (1.30, 0.72, 0.82), (1.74, 0.58, 0.76), (2.14, 0.42, 0.70), (2.50, 0.24, 0.50)]
    _conifer("Spruce", 0.0, 0.42, 0.12, tiers)


def street_bin():
    cyl("BinFoot", 0.315, 0.30, 0.05, (0, 0, 0.025), "IronDark", segs=14)
    cyl("BinBody", 0.275, 0.30, 0.66, (0, 0, 0.05 + 0.33), "Slate", segs=14)
    cyl("BinBand", 0.30, 0.305, 0.06, (0, 0, 0.52), "Gold", segs=14)
    for k in range(6):
        a = 2.0 * math.pi * k / 6.0
        box("BinRib", (0.04, 0.055, 0.46), (math.cos(a) * 0.29, math.sin(a) * 0.29, 0.31), "Slate", rot=(0, 0, a), bevel=0.008)
    torus("BinRim", 0.295, 0.04, (0, 0, 0.735), "Iron", major_segs=16, minor_segs=6)
    cyl("BinLid", 0.30, 0.24, 0.08, (0, 0, 0.775), "Slate", segs=14)
    sphere("BinSnow", 0.29, (0.0, 0.0, 0.80), "Snow", scale=(1.02, 1.02, 0.38), u=14, v=6)
    sphere("BinSnowPuff", 0.11, (0.10, -0.06, 0.875), "Snow", scale=(1.1, 1.0, 0.6), u=10, v=5)


def street_planter():
    box("PlanterBox", (1.10, 1.10, 0.56), (0, 0, 0.28), "Stone", bevel=0.04)
    box("PlanterRim", (1.24, 1.24, 0.10), (0, 0, 0.57), "StoneLight", bevel=0.03)
    box("PlanterSoil", (0.96, 0.96, 0.05), (0, 0, 0.62), "Soil")
    sphere("PlanterSnowMound", 0.47, (0, 0, 0.655), "Snow", scale=(1.0, 1.0, 0.16), u=12, v=5)
    sphere("PlanterTrunkBase", 0.10, (0, 0, 0.66), "Brown", scale=(1.0, 1.0, 0.5), u=8, v=5)
    tiers = [(0.10, 0.42, 0.36), (0.32, 0.33, 0.31), (0.49, 0.23, 0.28)]
    _conifer("Planter", 0.64, 0.12, 0.055, tiers, snow_blobs=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            sphere("PlanterRimSnow", 0.10, (sx * 0.52, sy * 0.52, 0.645), "Snow", scale=(1.25, 1.25, 0.42), u=8, v=5)


def street_fence():
    for sx in (-1, 1):
        box("FencePost", (0.11, 0.11, 1.00), (sx * 0.945, 0, 0.50), "WoodDark", bevel=0.012)
        cyl("FencePostCap", 0.095, 0.008, 0.09, (sx * 0.945, 0, 1.045), "WoodDark", rot=(0, 0, math.radians(45)), segs=4, smooth=False)
        sphere("FencePostSnow", 0.085, (sx * 0.945, 0, 1.065), "Snow", scale=(1.15, 1.15, 0.55), u=8, v=5)
    for z in (0.30, 0.70):
        box("FenceRail", (1.88, 0.05, 0.08), (0, -0.045, z), "Wood", bevel=0.01)
    for i, x in enumerate((-0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75)):
        box("FencePicket", (0.11, 0.035, 0.80), (x, 0, 0.44), "WoodLight", bevel=0.01)
        cyl("FencePicketTip", 0.078, 0.008, 0.12, (x, 0, 0.90), "WoodLight", rot=(0, 0, math.radians(45)), segs=4, smooth=False)
        if i % 2 == 0:
            sphere("FencePicketSnow", 0.075, (x, 0.0, 0.955), "Snow", scale=(1.15, 0.8, 0.55), u=8, v=5)
    box("FenceSnowRail", (1.84, 0.085, 0.045), (0, -0.045, 0.762), "Snow", bevel=0.02)


def street_sled():
    for sx in (-1, 1):
        x = sx * 0.20
        box("SledRunner", (0.05, 1.18, 0.05), (x, 0.0, 0.06), "WoodDark", bevel=0.012)
        box("SledRunnerCurl", (0.05, 0.24, 0.05), (x, 0.667, 0.152), "WoodDark", rot=(math.radians(50), 0, 0), bevel=0.012)
        box("SledRunnerTip", (0.05, 0.14, 0.05), (x, 0.75, 0.31), "WoodDark", rot=(math.radians(85), 0, 0), bevel=0.012)
        for sy in (-1, 1):
            box("SledPost", (0.045, 0.045, 0.20), (x, sy * 0.36, 0.18), "Wood")
        box("SledSideRail", (0.05, 1.12, 0.05), (x, 0.0, 0.295), "Wood", bevel=0.012)
    for y in (-0.42, 0.0, 0.42):
        box("SledSlat", (0.46, 0.11, 0.035), (0, y, 0.335), "WoodLight", bevel=0.01)
    for sy in (-1, 1):
        box("SledCrossBar", (0.45, 0.045, 0.05), (0, sy * 0.52, 0.295), "Wood", bevel=0.01)
    torus("SledRope", 0.085, 0.016, (0, 0.80, 0.33), "Rope", rot=(math.radians(90), 0, 0), major_segs=12, minor_segs=5)
    cyl_between("SledRopeLead", Vector((0, 0.75, 0.34)), Vector((0, 0.79, 0.37)), 0.014, "Rope", segs=6)
    sphere("SledSnow", 0.16, (0.02, -0.18, 0.355), "Snow", scale=(1.25, 1.5, 0.32), u=10, v=5)


def _bow(tag, x, y, z, yaw, mat, spread=0.075, size=0.062):
    c, s = math.cos(yaw), math.sin(yaw)
    for side in (-1, 1):
        lx, ly = side * spread, 0.0
        bx = x + lx * c - ly * s
        by = y + lx * s + ly * c
        sphere(tag + "Bow", size, (bx, by, z + 0.045), mat, scale=(1.25, 0.8, 0.6), rot=(0, 0, yaw), u=8, v=5)
    ico(tag + "Knot", 0.042, (x, y, z + 0.055), mat, subdiv=1)


def _gift(tag, x, y, z_base, sx, sy, sz, yaw, box_mat, rib_mat, bow=True):
    zc = z_base + sz * 0.5
    box(tag + "Box", (sx, sy, sz), (x, y, zc), box_mat, rot=(0, 0, yaw), bevel=min(0.03, min(sx, sy, sz) * 0.12))
    box(tag + "RibX", (sx + 0.014, sy * 0.16, sz + 0.014), (x, y, zc), rib_mat, rot=(0, 0, yaw))
    box(tag + "RibY", (sx * 0.16, sy + 0.014, sz + 0.014), (x, y, zc), rib_mat, rot=(0, 0, yaw))
    if bow:
        _bow(tag, x, y, z_base + sz, yaw, rib_mat, 0.075, 0.062)


def street_sleigh():
    # gold runners with curled front and raised tail (length ~2.4 m)
    for sx in (-1, 1):
        x = sx * 0.42
        box("SleighRunner", (0.07, 1.85, 0.07), (x, -0.05, 0.11), "Gold", bevel=0.015)
        box("SleighCurlFront", (0.07, 0.40, 0.07), (x, 1.024, 0.244), "Gold", rot=(math.radians(42), 0, 0), bevel=0.015)
        box("SleighCurlTip", (0.07, 0.22, 0.07), (x, 1.191, 0.486), "Gold", rot=(math.radians(80), 0, 0), bevel=0.015)
        box("SleighCurlRear", (0.07, 0.28, 0.07), (x, -1.079, 0.204), "Gold", rot=(math.radians(138), 0, 0), bevel=0.015)
        for y in (-0.72, 0.62):
            box("SleighRunnerPost", (0.06, 0.09, 0.42), (x, y, 0.31), "Gold", bevel=0.012)
        box("SleighSide", (0.07, 1.70, 0.46), (sx * 0.46, -0.05, 0.82), "Red", bevel=0.02)
        box("SleighSideRail", (0.11, 1.74, 0.06), (sx * 0.46, -0.05, 1.06), "Gold", bevel=0.015)
        box("SleighSideStripe", (0.025, 1.50, 0.09), (sx * 0.50, -0.05, 0.70), "Gold")
        box("SleighSideSnow", (0.11, 1.36, 0.045), (sx * 0.46, 0.0, 1.105), "Snow", bevel=0.02)
    box("SleighFloor", (0.96, 1.70, 0.08), (0, -0.05, 0.55), "Red")
    box("SleighFront", (0.92, 0.08, 0.46), (0, 0.80, 0.82), "Red", bevel=0.02)
    box("SleighFrontRail", (0.99, 0.10, 0.06), (0, 0.80, 1.06), "Gold", bevel=0.015)
    cyl("SleighScroll", 0.20, 0.20, 0.07, (0, 0.86, 1.18), "Red", rot=(0, math.radians(90), 0), segs=12)
    cyl("SleighScrollHub", 0.08, 0.08, 0.10, (0, 0.86, 1.18), "Gold", rot=(0, math.radians(90), 0), segs=10)
    box("SleighBack", (0.92, 0.08, 0.62), (0, -0.90, 0.90), "Red", bevel=0.02)
    box("SleighBackRail", (1.00, 0.10, 0.06), (0, -0.90, 1.23), "Gold", bevel=0.015)
    box("SleighFrontSnowL", (0.28, 0.10, 0.04), (-0.30, 0.80, 1.105), "Snow", bevel=0.018)
    box("SleighFrontSnowR", (0.28, 0.10, 0.04), (0.30, 0.80, 1.105), "Snow", bevel=0.018)
    box("SleighBackSnow", (0.84, 0.11, 0.045), (0, -0.90, 1.275), "Snow", bevel=0.02)
    # sacks and gifts riding in the sleigh
    sphere("SleighSackA", 0.34, (-0.10, -0.42, 0.97), "Red", scale=(1.0, 1.05, 1.05), u=12, v=8)
    cyl("SleighSackANeck", 0.09, 0.13, 0.12, (-0.10, -0.42, 1.37), "Red", segs=10)
    torus("SleighSackATie", 0.09, 0.022, (-0.10, -0.42, 1.33), "Gold", major_segs=12, minor_segs=5)
    sphere("SleighSackATop", 0.12, (-0.10, -0.42, 1.44), "Red", scale=(1.0, 1.0, 0.6), u=10, v=5)
    sphere("SleighSackB", 0.27, (0.24, -0.40, 0.90), "Green", scale=(1.0, 1.0, 1.05), u=12, v=8)
    cyl("SleighSackBNeck", 0.075, 0.11, 0.10, (0.24, -0.40, 1.21), "Green", segs=10)
    torus("SleighSackBTie", 0.075, 0.02, (0.24, -0.40, 1.17), "Gold", major_segs=12, minor_segs=5)
    sphere("SleighSackBTop", 0.10, (0.24, -0.40, 1.27), "Green", scale=(1.0, 1.0, 0.6), u=10, v=5)
    _gift("SleighGiftA", 0.02, 0.22, 0.59, 0.36, 0.36, 0.28, 0.20, "Blue", "Gold")
    _gift("SleighGiftB", -0.24, 0.36, 0.59, 0.26, 0.26, 0.20, -0.30, "Gold", "Red")
    _gift("SleighGiftC", 0.26, 0.48, 0.59, 0.22, 0.22, 0.18, 0.40, "Purple", "Gold", bow=False)


def street_signpost():
    box("SignBase", (0.30, 0.30, 0.09), (0, 0, 0.045), "Stone", bevel=0.02)
    box("SignPost", (0.12, 0.12, 2.40), (0, 0, 0.09 + 1.20), "WoodDark", bevel=0.015)
    cyl("SignCap", 0.10, 0.015, 0.12, (0, 0, 2.545), "WoodDark", segs=8)
    sphere("SignSnowCap", 0.095, (0, 0, 2.62), "Snow", scale=(1.1, 1.1, 0.55), u=8, v=5)
    arrow = [(-0.56, -0.14), (0.34, -0.14), (0.60, 0.0), (0.34, 0.14), (-0.56, 0.14)]
    # board A: front side, pointing right
    poly_xz("SignBoardA", arrow, 0.055, (0.10, 0.088, 2.16), "WoodLight")
    box("SignSnowA", (0.84, 0.075, 0.04), (-0.01, 0.088, 2.315), "Snow", bevel=0.018)
    ico("SignNailA1", 0.026, (0.0, 0.125, 2.16), "Iron", subdiv=1)
    ico("SignNailA2", 0.022, (0.2, 0.125, 2.16), "Iron", subdiv=1)
    # board B: back side, pointing left (rotated 180 degrees about Z)
    poly_xz("SignBoardB", arrow, 0.055, (0.10, -0.088, 1.80), "Green", rot=(0, 0, math.radians(180)))
    box("SignSnowB", (0.84, 0.075, 0.04), (0.21, -0.088, 1.955), "Snow", rot=(0, 0, math.radians(180)), bevel=0.018)
    ico("SignNailB1", 0.026, (0.0, -0.125, 1.80), "Iron", subdiv=1)
    # board C: front side, pointing right and tilted slightly up
    tilt = math.radians(-12)
    poly_xz("SignBoardC", arrow, 0.055, (0.10, 0.088, 1.42), "RedDark", rot=(0, tilt, 0))
    box("SignSnowC", (0.84, 0.075, 0.04), (-0.04, 0.088, 1.549), "Snow", rot=(0, tilt, 0), bevel=0.018)
    ico("SignNailC1", 0.026, (0.04, 0.125, 1.45), "Iron", subdiv=1)
    sphere("SignBaseSnow", 0.22, (0.0, -0.10, 0.085), "Snow", scale=(1.15, 1.0, 0.36), u=10, v=5)


def street_ice_sculpture():
    # frozen pedestal and swan on a snow mound
    sphere("IceSnowMound", 0.64, (0, 0, 0.085), "SnowShade", scale=(1.0, 1.0, 0.17), u=14, v=6)
    cyl("IcePlinth", 0.56, 0.46, 0.34, (0, 0, 0.25), "Ice", segs=10)
    cyl("IcePlinthCap", 0.50, 0.50, 0.07, (0, 0, 0.455), "IceWhite", segs=10)
    cyl("IceColumn", 0.20, 0.15, 0.26, (0, 0, 0.62), "Ice", segs=10)
    # swan body, tail, wings
    sphere("IceBody", 0.34, (0, -0.06, 0.90), "Ice", scale=(1.0, 1.25, 0.82), u=14, v=9)
    cyl("IceTail", 0.22, 0.02, 0.62, (0, -0.45, 1.02), "Ice", rot=(math.radians(40), 0, 0), segs=10)
    for sx in (-1, 1):
        sphere("IceWing", 0.28, (sx * 0.27, -0.10, 0.98), "Ice", scale=(0.32, 1.05, 0.72), rot=(-0.25, 0, 0), u=10, v=7)
    # curved neck, head, beak
    cyl("IceNeckLow", 0.115, 0.08, 0.56, (0, 0.20, 1.16), "Ice", rot=(math.radians(-17), 0, 0), segs=10)
    cyl("IceNeckHigh", 0.08, 0.07, 0.36, (0, 0.34, 1.50), "Ice", rot=(math.radians(-12), 0, 0), segs=10)
    sphere("IceHead", 0.115, (0, 0.41, 1.70), "Ice", scale=(0.9, 1.3, 0.95), u=12, v=8)
    cyl("IceBeak", 0.055, 0.008, 0.20, (0, 0.63, 1.675), "IceDeep", rot=(math.radians(-107), 0, 0), segs=8)
    for sx in (-1, 1):
        ico("IceEye", 0.028, (sx * 0.075, 0.505, 1.74), "IceDeep", subdiv=1)
    # frozen splash shards around the pedestal top
    cyl("IceShardA", 0.09, 0.005, 0.36, (0.44, 0.30, 0.655), "Ice", rot=(0.10, 0.22, 0), segs=6)
    cyl("IceShardB", 0.075, 0.005, 0.28, (-0.43, 0.33, 0.615), "IceWhite", rot=(-0.12, -0.20, 0), segs=6)
    cyl("IceShardC", 0.08, 0.005, 0.30, (0.06, -0.55, 0.625), "Ice", rot=(0.18, 0.2, 0.2), segs=6)
    # snow dusting on the swan's back and pedestal rim
    sphere("IceBackSnow", 0.20, (0.0, -0.16, 1.15), "Snow", scale=(0.95, 1.2, 0.25), u=10, v=5)
    for ang in (0.6, 2.6, 4.4):
        sphere("IceRimSnow", 0.10, (math.cos(ang) * 0.44, math.sin(ang) * 0.44, 0.50), "Snow", scale=(1.3, 1.0, 0.4), rot=(0, 0, ang), u=8, v=5)


def street_gift_stack():
    _gift("GiftA", -0.06, 0.00, 0.0, 0.66, 0.56, 0.42, 0.12, "Red", "Gold")
    _gift("GiftB", 0.46, 0.10, 0.0, 0.46, 0.42, 0.34, -0.35, "Green", "Gold")
    _gift("GiftC", -0.02, 0.02, 0.42, 0.48, 0.42, 0.32, -0.10, "Blue", "Gold")
    _gift("GiftD", -0.10, -0.04, 0.74, 0.30, 0.28, 0.24, 0.40, "Gold", "Red")
    _gift("GiftE", 0.46, 0.10, 0.34, 0.32, 0.30, 0.24, 0.28, "Purple", "Gold")
    _gift("GiftF", 0.40, 0.40, 0.0, 0.26, 0.24, 0.20, 0.55, "Red", "Gold")
    sphere("GiftSnow", 0.15, (-0.11, -0.05, 1.005), "Snow", scale=(1.1, 1.0, 0.4), u=10, v=5)


PROPS = [
    ("street_lamp", street_lamp),
    ("street_bench", street_bench),
    ("street_hydrant", street_hydrant),
    ("street_mailbox", street_mailbox),
    ("street_snowman", street_snowman),
    ("street_pine_a", street_pine_a),
    ("street_pine_b", street_pine_b),
    ("street_bin", street_bin),
    ("street_planter", street_planter),
    ("street_fence", street_fence),
    ("street_sled", street_sled),
    ("street_sleigh", street_sleigh),
    ("street_signpost", street_signpost),
    ("street_ice_sculpture", street_ice_sculpture),
    ("street_gift_stack", street_gift_stack),
]


# -- Build / export --------------------------------------------------------------

def reset_scene():
    global PARTS
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    PARTS = []


def finalize(prop_id):
    """Join all parts into one mesh named `prop_id`, pivot at base centre, export."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in PARTS:
        part.select_set(True)
    base = PARTS[0]
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = prop_id
    obj.data.name = prop_id
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx = (min(xs) + max(xs)) * 0.5
    cy = (min(ys) + max(ys)) * 0.5
    z0 = min(zs)
    for v in me.vertices:
        v.co.x -= cx
        v.co.y -= cy
        v.co.z -= z0
    me.update()
    me.validate()
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    sx, sy, sz = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    out_path = os.path.join(OUT_DIR, prop_id + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        check_existing=False,
    )
    budget = TRI_BUDGET.get(prop_id, 3000)
    flag = "" if 200 <= tris <= budget else "  <-- OUT OF BUDGET"
    print("BUILT %-22s verts=%d tris=%d size=(%.2f, %.2f, %.2f) bytes=%d%s" % (
        prop_id, len(me.vertices), tris, sx, sz, sy, os.path.getsize(out_path), flag))
    return tris


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    built = 0
    for prop_id, builder in PROPS:
        reset_scene()
        builder()
        finalize(prop_id)
        built += 1
    print("STREET_PROPS_DONE", built)


if __name__ == "__main__":
    main()
