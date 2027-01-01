"""Build the mall / shop prop kit as solid-colour stylized low-poly GLBs.

Run headless (factory startup keeps the noisy user add-ons out of the log):
    /home/f1dg3t/.local/bin/blender --factory-startup --background \
        --python tools/blender_build_mall_props.py

Conventions (shared with the street prop kit):
  * 1 unit = 1 m, up = +Z in Blender (+Y in Godot).
  * Footprint centre at the origin, lowest vertex z = 0 (floor props).
    mall_light_panel is ceiling anchored: origin at the top, geometry hangs
    down to z = -0.12.
  * Front faces Blender +Y, which glTF exports to Godot -Z.
  * One joined mesh object per GLB, named exactly like the file.
  * Solid-colour Principled BSDF materials only (no image textures); the
    mall replaces opaque materials with its cutout shader, which keeps
    albedo, roughness, metallic and emission. Emission is used only for lit
    parts (screens, lamps, fridge interior).
  * Deterministic: every random choice uses a fixed per-prop seed.
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "models", "props")
R = math.radians

# Palette: key -> (sRGB hex, roughness, metallic, emission hex or None, strength)
PALETTE = {
    "oak": ("#a97142", 0.65, 0.0, None, 0.0),
    "walnut": ("#6b4226", 0.65, 0.0, None, 0.0),
    "cream": ("#f3e9d2", 0.7, 0.0, None, 0.0),
    "white": ("#eef2f6", 0.6, 0.0, None, 0.0),
    "marble": ("#e9e2d8", 0.35, 0.0, None, 0.0),
    "stone": ("#b8c0c8", 0.85, 0.0, None, 0.0),
    "stone_dark": ("#8e98a3", 0.85, 0.0, None, 0.0),
    "soil": ("#4a3423", 0.95, 0.0, None, 0.0),
    "leaf": ("#2f8f5b", 0.8, 0.0, None, 0.0),
    "leaf_dark": ("#226e48", 0.8, 0.0, None, 0.0),
    "iron": ("#2f3542", 0.45, 0.7, None, 0.0),
    "steel": ("#94a3b8", 0.3, 0.85, None, 0.0),
    "charcoal": ("#1f2937", 0.6, 0.0, None, 0.0),
    "slate": ("#475569", 0.55, 0.0, None, 0.0),
    "gold": ("#d9a62e", 0.35, 0.6, None, 0.0),
    "gold_lit": ("#ffd166", 0.4, 0.0, "#ffd166", 1.8),
    "red": ("#d63b3b", 0.55, 0.0, None, 0.0),
    "red_dark": ("#a51d2d", 0.55, 0.0, None, 0.0),
    "teal": ("#2ec4b6", 0.5, 0.0, None, 0.0),
    "blue": ("#3a86ff", 0.5, 0.0, None, 0.0),
    "navy": ("#1e3a8a", 0.6, 0.0, None, 0.0),
    "sky": ("#7dd3fc", 0.35, 0.0, None, 0.0),
    "purple": ("#7c5cff", 0.5, 0.0, None, 0.0),
    "purple_dark": ("#4c1d95", 0.55, 0.0, None, 0.0),
    "pink": ("#ff8fab", 0.6, 0.0, None, 0.0),
    "orange": ("#f4a261", 0.6, 0.0, None, 0.0),
    "yellow": ("#ffd166", 0.5, 0.0, None, 0.0),
    "glass": ("#9fd8ff", 0.08, 0.1, None, 0.0),
    "water": ("#3fa9dd", 0.12, 0.15, None, 0.0),
    "screen_blue": ("#8be3ff", 0.25, 0.0, "#7dd3fc", 2.0),
    "screen_warm": ("#fff3c4", 0.3, 0.0, "#fff3c4", 2.4),
    "screen_white": ("#e8f7ff", 0.3, 0.0, "#e0f2fe", 1.8),
    "screen_green": ("#86efac", 0.3, 0.0, "#86efac", 1.4),
    "screen_ice": ("#dff3ff", 0.3, 0.0, "#dff3ff", 1.5),
}

_MATS = {}


def srgb_to_linear(hex_color):
    h = hex_color.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def material(key):
    if key in _MATS:
        return _MATS[key]
    hx, rough, metal, emit, strength = PALETTE[key]
    name = "MP_" + key
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        r, g, b = srgb_to_linear(hx)
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if emit:
            er, eg, eb = srgb_to_linear(emit)
            for slot in ("Emission Color", "Emission"):
                if slot in bsdf.inputs:
                    bsdf.inputs[slot].default_value = (er, eg, eb, 1.0)
                    break
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = strength
        mat.diffuse_color = (r, g, b, 1.0)
        mat.roughness = rough
        mat.metallic = metal
    _MATS[key] = mat
    return mat


class Kit:
    """One prop: a single bmesh plus its material slot list."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mat_keys = []
        self.index = {}

    def mat(self, key):
        if key not in PALETTE:
            raise KeyError("unknown palette material: " + key)
        if key not in self.index:
            self.index[key] = len(self.mat_keys)
            self.mat_keys.append(key)
        return self.index[key]

    @staticmethod
    def _matrix(loc, rot=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
        return (Matrix.Translation(Vector(loc))
                @ Euler(rot, "XYZ").to_matrix().to_4x4()
                @ Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1.0))))

    def _apply(self, verts, mi, shape):
        faces = set()
        for v in verts:
            for f in v.link_faces:
                faces.add(f)
        for f in faces:
            f.material_index = mi
            if shape == "smooth":
                f.smooth = True
            elif shape == "quads":
                f.smooth = len(f.verts) == 4
            else:
                f.smooth = False

    def box(self, mi, size, loc, rot=(0.0, 0.0, 0.0)):
        verts = bmesh.ops.create_cube(self.bm, size=1.0)["verts"]
        m = self._matrix(loc, rot, size)
        for v in verts:
            v.co = m @ v.co
        self._apply(verts, mi, "flat")

    def cyl(self, mi, r1, r2, depth, loc, rot=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0), segs=12, cap=True):
        res = bmesh.ops.create_cone(self.bm, cap_ends=cap, cap_tris=False, segments=segs,
                                    radius1=r1, radius2=r2, depth=depth)
        verts = res["verts"]
        m = self._matrix(loc, rot, scale)
        for v in verts:
            v.co = m @ v.co
        self._apply(verts, mi, "quads")

    def sphere(self, mi, radius, loc, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0), segs=10, rings=6):
        verts = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=radius)["verts"]
        m = self._matrix(loc, rot, scale)
        for v in verts:
            v.co = m @ v.co
        self._apply(verts, mi, "smooth")

    def ico(self, mi, radius, loc, scale=(1.0, 1.0, 1.0), subdiv=1):
        verts = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius)["verts"]
        m = self._matrix(loc, (0.0, 0.0, 0.0), scale)
        for v in verts:
            v.co = m @ v.co
        self._apply(verts, mi, "smooth")

    def finish(self, ceiling=False):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        tris = sum(len(f.verts) - 2 for f in bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        bm.free()
        for key in self.mat_keys:
            mesh.materials.append(material(key))
        mesh.validate()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)

        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        zs = [v.co.z for v in mesh.vertices]
        lo = (min(xs), min(ys), min(zs))
        hi = (max(xs), max(ys), max(zs))
        sx, sy, sz = hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]
        if not ceiling and abs(lo[2]) > 0.002:
            raise RuntimeError("%s: floor prop lowest z is %.4f (must be 0)" % (self.name, lo[2]))
        if ceiling and abs(hi[2]) > 0.002:
            raise RuntimeError("%s: ceiling prop highest z is %.4f (must be 0)" % (self.name, hi[2]))

        out = os.path.join(OUT_DIR, self.name + ".glb")
        bpy.context.view_layer.update()
        for o in list(bpy.context.scene.objects):
            o.select_set(False)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        vals = dict(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
                    export_yup=True, export_animations=False, export_cameras=False,
                    export_lights=False, export_materials="EXPORT", check_existing=False)
        allowed = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
        vals = {k: v for k, v in vals.items() if k in allowed or k == "check_existing"}
        bpy.ops.export_scene.gltf(**vals)
        if not os.path.exists(out) or os.path.getsize(out) < 1024:
            raise RuntimeError("%s: export missing or tiny" % self.name)
        # Godot size: x = Blender x, y = Blender z (up), z = Blender y (depth).
        print("PROP %-20s verts=%4d tris=%4d size=(%.2f, %.2f, %.2f) z=[%.3f, %.3f] mats=%d bytes=%d" % (
            self.name, len(mesh.vertices), tris, sx, sz, sy, lo[2], hi[2], len(self.mat_keys), os.path.getsize(out)))
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)


def gift(k, x, y, z0, w, h, d, body_key, ribbon_key, rz=0.0, bow=True):
    """Wrapped present: box body, cross ribbon and a two-loop bow on top."""
    body = k.mat(body_key)
    rib = k.mat(ribbon_key)
    k.box(body, (w, d, h), (x, y, z0 + h * 0.5), rot=(0, 0, rz))
    t = min(0.05, w * 0.16)
    k.box(rib, (t, d + 0.014, h + 0.004), (x, y, z0 + h * 0.5 + 0.002), rot=(0, 0, rz))
    k.box(rib, (w + 0.004, d + 0.014, t), (x, y, z0 + h * 0.5), rot=(0, 0, rz))
    if bow:
        c, s = math.cos(rz), math.sin(rz)
        for sgn in (-1.0, 1.0):
            k.sphere(rib, 0.055, (x + sgn * 0.07 * c, y + sgn * 0.07 * s, z0 + h + 0.035),
                     scale=(1.2, 0.75, 0.6), rot=(0, 0, rz + sgn * 0.5), segs=6, rings=4)
        k.sphere(rib, 0.04, (x, y, z0 + h + 0.03), segs=6, rings=4)


# -- Mall furniture -----------------------------------------------------------

def build_mall_bench(k):
    wood = k.mat("oak")
    iron = k.mat("iron")
    gold = k.mat("gold")
    for i in range(5):
        k.box(wood, (1.8, 0.095, 0.05), (0.0, -0.24 + i * 0.12, 0.46))
    for i, z in enumerate((0.66, 0.80, 0.94)):
        k.box(wood, (1.8, 0.05, 0.115), (0.0, -0.285 - i * 0.012, z))
    for sx in (-1.0, 1.0):
        x = sx * 0.82
        k.box(iron, (0.07, 0.52, 0.06), (x, 0.0, 0.405))
        k.box(iron, (0.07, 0.07, 0.45), (x, 0.22, 0.225))
        k.box(iron, (0.07, 0.07, 1.0), (x, -0.285, 0.5))
        k.box(iron, (0.08, 0.54, 0.05), (x, -0.02, 0.72))
        k.box(iron, (0.06, 0.06, 0.27), (x, 0.21, 0.585))
        k.sphere(gold, 0.035, (x, 0.24, 0.755), segs=6, rings=4)
    k.box(gold, (1.66, 0.02, 0.025), (0.0, 0.285, 0.405))


def build_mall_planter(k):
    stone = k.mat("stone")
    stone_dark = k.mat("stone_dark")
    soil = k.mat("soil")
    walnut = k.mat("walnut")
    leaf = k.mat("leaf")
    leaf_dark = k.mat("leaf_dark")
    k.box(stone_dark, (1.1, 1.1, 0.14), (0, 0, 0.07))
    k.box(stone, (1.04, 1.04, 0.5), (0, 0, 0.39))
    k.box(stone_dark, (1.2, 1.2, 0.1), (0, 0, 0.69))
    k.box(soil, (0.98, 0.98, 0.05), (0, 0, 0.725))
    k.cyl(walnut, 0.07, 0.055, 0.38, (0, 0, 0.9), segs=8)
    for dx, dy, dz, rad, m in ((-0.2, 0.1, 1.08, 0.3, leaf), (0.22, -0.08, 1.12, 0.32, leaf_dark),
                               (0.0, 0.12, 1.28, 0.34, leaf), (0.05, -0.22, 1.02, 0.26, leaf_dark),
                               (-0.12, -0.12, 1.24, 0.25, leaf)):
        k.ico(m, rad, (dx, dy, dz))


def build_mall_kiosk(k):
    walnut = k.mat("walnut")
    oak = k.mat("oak")
    cream = k.mat("cream")
    red = k.mat("red")
    teal = k.mat("teal")
    gold = k.mat("gold")
    steel = k.mat("steel")
    iron = k.mat("iron")
    screen = k.mat("screen_blue")
    k.box(walnut, (2.0, 0.72, 0.9), (0, 0, 0.5))
    k.box(oak, (2.1, 0.82, 0.07), (0, 0, 0.985))
    k.box(red, (1.84, 0.04, 0.62), (0, 0.36, 0.5))
    k.box(gold, (1.9, 0.03, 0.05), (0, 0.372, 0.85))
    k.box(gold, (1.9, 0.03, 0.05), (0, 0.372, 0.15))
    k.box(gold, (0.98, 0.025, 0.5), (0, 0.375, 0.5))
    k.box(cream, (0.9, 0.03, 0.42), (0, 0.39, 0.5))
    for i, m in enumerate((red, teal, gold)):
        k.box(m, (0.62, 0.02, 0.06), (-0.04, 0.41, 0.62 - i * 0.12))
    for sx in (-1.0, 1.0):
        k.box(walnut, (0.08, 0.08, 2.12), (sx * 0.95, -0.3, 1.06))
        k.cyl(gold, 0.05, 0.05, 0.02, (sx * 0.95, -0.3, 2.125), segs=8)
    for i in range(5):
        x = -0.88 + i * 0.44
        m = red if i % 2 == 0 else cream
        k.box(m, (0.44, 0.98, 0.12), (x, 0.0, 2.17))
        k.box(m, (0.44, 0.05, 0.18), (x, 0.49, 2.06))
    k.box(gold, (2.24, 0.06, 0.07), (0, 0.49, 2.17))
    # register screen on the counter
    k.box(iron, (0.5, 0.1, 0.04), (-0.55, -0.1, 1.04))
    k.box(iron, (0.06, 0.06, 0.16), (-0.55, -0.1, 1.14))
    k.box(iron, (0.62, 0.06, 0.44), (-0.55, -0.1, 1.42), rot=(R(-14), 0, 0))
    k.box(screen, (0.54, 0.025, 0.36), (-0.55, -0.062, 1.425), rot=(R(-14), 0, 0))
    # brochure stack
    for i, (m, rz) in enumerate(((teal, 0.08), (gold, -0.1), (cream, 0.04))):
        k.box(m, (0.34, 0.26, 0.05), (0.45, 0.02 + i * 0.01, 1.045 + i * 0.052), rot=(0, 0, rz))
    k.box(steel, (0.1, 0.1, 0.07), (0.86, 0.16, 1.055))


def build_mall_directory(k):
    walnut = k.mat("walnut")
    oak = k.mat("oak")
    gold = k.mat("gold")
    iron = k.mat("iron")
    white = k.mat("white")
    gold_lit = k.mat("gold_lit")
    for sx in (-1.0, 1.0):
        k.box(walnut, (0.1, 0.12, 2.1), (sx * 0.5, 0, 1.05))
        k.box(iron, (0.26, 0.56, 0.07), (sx * 0.5, 0, 0.035))
    k.box(oak, (1.2, 0.1, 1.3), (0, 0, 1.5))
    k.box(gold, (1.24, 0.12, 0.06), (0, 0, 2.17))
    k.box(gold, (1.24, 0.12, 0.06), (0, 0, 0.83))
    k.box(oak, (1.34, 0.18, 0.1), (0, 0, 2.25))
    k.box(gold, (1.04, 0.03, 0.16), (0, 0.055, 2.02))
    cols = ("sky", "leaf", "red", "purple", "orange", "teal")
    for r in range(3):
        for c in range(2):
            m = k.mat(cols[r * 2 + c])
            px = -0.256 + c * 0.512
            pz = 1.76 - r * 0.29
            k.box(m, (0.48, 0.03, 0.24), (px, 0.058, pz))
            k.box(white, (0.3, 0.02, 0.035), (px - 0.05, 0.078, pz + 0.055))
            k.box(white, (0.2, 0.02, 0.025), (px - 0.1, 0.078, pz + 0.005))
            k.box(white, (0.14, 0.02, 0.025), (px - 0.13, 0.078, pz - 0.045))
    k.sphere(gold_lit, 0.055, (0, 0.085, 0.97), segs=8, rings=4)


def build_mall_fountain(k):
    stone = k.mat("stone")
    stone_dark = k.mat("stone_dark")
    water = k.mat("water")
    gold = k.mat("gold")
    k.cyl(stone_dark, 1.32, 1.32, 0.16, (0, 0, 0.08), segs=14)
    k.cyl(stone, 1.28, 1.32, 0.34, (0, 0, 0.32), segs=14)
    k.cyl(stone_dark, 1.33, 1.33, 0.07, (0, 0, 0.5), segs=14)
    k.cyl(water, 1.18, 1.18, 0.04, (0, 0, 0.445), segs=14)
    k.cyl(stone, 0.3, 0.22, 0.82, (0, 0, 0.9), segs=10)
    k.cyl(stone, 0.36, 0.7, 0.2, (0, 0, 1.4), segs=12)
    k.cyl(stone_dark, 0.74, 0.74, 0.07, (0, 0, 1.5), segs=12)
    k.cyl(water, 0.66, 0.66, 0.03, (0, 0, 1.512), segs=12)
    k.cyl(stone, 0.13, 0.1, 0.5, (0, 0, 1.75), segs=8)
    k.sphere(gold, 0.15, (0, 0, 2.05), segs=10, rings=6)
    for i in range(4):
        a = R(45.0 + i * 90.0)
        k.cyl(water, 0.022, 0.03, 0.96, (math.cos(a) * 0.77, math.sin(a) * 0.77, 0.99), segs=6)


def build_mall_tree(k):
    rng = random.Random(1101)
    walnut = k.mat("walnut")
    leaf = k.mat("leaf")
    leaf_dark = k.mat("leaf_dark")
    gold_lit = k.mat("gold_lit")
    white = k.mat("white")
    sky = k.mat("sky")
    red = k.mat("red")
    k.cyl(walnut, 0.17, 0.14, 0.55, (0, 0, 0.275), segs=8)
    # (base z, height, base radius, material)
    tiers = ((0.45, 1.1, 1.05, leaf_dark), (1.25, 1.0, 0.86, leaf),
             (1.95, 0.9, 0.66, leaf_dark), (2.55, 0.75, 0.46, leaf))
    for z0, h, rad, mi in tiers:
        k.cyl(mi, rad, 0.02, h, (0, 0, z0 + h * 0.5), segs=14)
    # star: two 4-sided pyramids base to base
    k.cyl(gold_lit, 0.16, 0.0, 0.14, (0, 0, 3.38), rot=(0, 0, R(45)), segs=4)
    k.cyl(gold_lit, 0.0, 0.16, 0.14, (0, 0, 3.25), rot=(0, 0, R(45)), segs=4)
    # ornaments on each tier
    ball_mats = (k.mat("red"), gold_lit, white, sky)
    for ti, (z0, h, rad, _mi) in enumerate(tiers):
        fracs = (0.3, 0.52, 0.74) if ti < 3 else (0.35, 0.65)
        for fi, frac in enumerate(fracs):
            a = rng.uniform(0.0, math.tau)
            z = z0 + frac * h
            r = rad * (1.0 - frac) + 0.03
            k.sphere(ball_mats[(ti + fi) % len(ball_mats)], rng.uniform(0.075, 0.095),
                     (math.cos(a) * r, math.sin(a) * r, z), segs=8, rings=5)
    # fairy lights
    for _ in range(14):
        ti = rng.randrange(len(tiers))
        z0, h, rad, _mi = tiers[ti]
        frac = rng.uniform(0.15, 0.8)
        a = rng.uniform(0.0, math.tau)
        z = z0 + frac * h
        r = rad * (1.0 - frac) + 0.025
        k.sphere(gold_lit, 0.036, (math.cos(a) * r, math.sin(a) * r, z), segs=6, rings=4)
    # presents around the trunk
    gift(k, 0.62, 0.2, 0.0, 0.36, 0.3, 0.34, "red", "gold", 0.3)
    gift(k, -0.55, 0.35, 0.0, 0.32, 0.26, 0.3, "blue", "white", -0.25)
    gift(k, -0.35, -0.55, 0.0, 0.38, 0.34, 0.34, "gold", "red", 0.1)
    gift(k, 0.5, -0.45, 0.0, 0.3, 0.24, 0.3, "teal", "white", -0.4)


def build_mall_gift_stack(k):
    gift(k, -0.24, -0.08, 0.0, 0.54, 0.44, 0.5, "red", "gold", 0.06)
    gift(k, 0.3, -0.18, 0.0, 0.42, 0.36, 0.4, "leaf", "white", -0.2)
    gift(k, 0.05, 0.34, 0.0, 0.38, 0.3, 0.34, "blue", "gold", 0.35)
    gift(k, -0.12, -0.06, 0.44, 0.34, 0.28, 0.32, "gold", "red", -0.15)
    gift(k, 0.28, -0.16, 0.36, 0.26, 0.22, 0.26, "white", "red", 0.25)
    gift(k, 0.08, 0.33, 0.3, 0.24, 0.2, 0.22, "purple", "gold", -0.3)


def build_mall_bin(k):
    slate = k.mat("slate")
    iron = k.mat("iron")
    gold = k.mat("gold")
    cream = k.mat("cream")
    k.box(iron, (0.54, 0.54, 0.09), (0, 0, 0.045))
    k.box(slate, (0.46, 0.46, 0.78), (0, 0, 0.48))
    k.box(gold, (0.52, 0.52, 0.07), (0, 0, 0.9))
    k.box(iron, (0.42, 0.42, 0.04), (0, 0, 0.95))
    k.box(gold, (0.2, 0.025, 0.2), (0, 0.238, 0.5))
    k.box(cream, (0.1, 0.03, 0.1), (0, 0.243, 0.5))


def build_mall_food_table(k):
    marble = k.mat("marble")
    iron = k.mat("iron")
    gold = k.mat("gold")
    k.cyl(iron, 0.34, 0.3, 0.05, (0, 0, 0.025), segs=12)
    k.cyl(iron, 0.065, 0.05, 0.7, (0, 0, 0.38), segs=10)
    k.cyl(gold, 0.56, 0.56, 0.035, (0, 0, 0.715), segs=18)
    k.cyl(marble, 0.55, 0.55, 0.05, (0, 0, 0.757), segs=18)
    k.box(iron, (0.24, 0.16, 0.05), (0.16, 0.06, 0.807))
    for dx, mk, h in ((-0.06, "red", 0.16), (0.0, "yellow", 0.15), (0.06, "white", 0.14)):
        k.cyl(k.mat(mk), 0.026, 0.022, h, (0.16 + dx, 0.06, 0.83 + h * 0.5), segs=6)
        k.cyl(iron, 0.022, 0.022, 0.025, (0.16 + dx, 0.06, 0.842 + h), segs=6)


def build_mall_stool(k):
    fabric = k.mat("red")
    iron = k.mat("iron")
    gold = k.mat("gold")
    k.cyl(iron, 0.18, 0.16, 0.04, (0, 0, 0.02), segs=12)
    k.cyl(iron, 0.035, 0.035, 0.35, (0, 0, 0.205), segs=8)
    k.cyl(gold, 0.036, 0.036, 0.03, (0, 0, 0.385), segs=8)
    k.cyl(gold, 0.205, 0.205, 0.015, (0, 0, 0.388), segs=14)
    k.cyl(fabric, 0.2, 0.21, 0.06, (0, 0, 0.425), segs=14)


def build_mall_vending(k):
    teal = k.mat("teal")
    charcoal = k.mat("charcoal")
    iron = k.mat("iron")
    screen = k.mat("screen_white")
    gold = k.mat("gold")
    red = k.mat("red")
    cream = k.mat("cream")
    k.box(iron, (1.0, 0.8, 0.1), (0, 0, 0.05))
    k.box(teal, (1.0, 0.78, 1.9), (0, 0, 1.05))
    k.box(red, (1.02, 0.8, 0.14), (0, 0, 1.93))
    k.box(cream, (0.62, 0.02, 0.09), (0, 0.402, 1.93))
    for sx in (-1.0, 1.0):
        k.box(cream, (0.02, 0.5, 0.1), (sx * 0.505, -0.05, 1.2))
    # delivery flap
    k.box(charcoal, (0.7, 0.05, 0.22), (0, 0.4, 0.32))
    k.box(gold, (0.5, 0.03, 0.035), (0, 0.42, 0.38))
    # lit product window
    k.box(charcoal, (0.6, 0.04, 1.28), (-0.12, 0.4, 1.22))
    k.box(screen, (0.54, 0.02, 1.2), (-0.12, 0.418, 1.22))
    goods = ("red", "yellow", "leaf", "orange", "white")
    for r in range(4):
        zs = 0.64 + r * 0.28
        k.box(charcoal, (0.56, 0.05, 0.03), (-0.12, 0.43, zs))
        for i in range(4):
            m = k.mat(goods[(r * 3 + i) % len(goods)])
            k.box(m, (0.1, 0.06, 0.19), (-0.33 + i * 0.14, 0.445, zs + 0.015 + 0.095))
    # coin column
    k.box(charcoal, (0.22, 0.05, 0.36), (0.33, 0.405, 0.62))
    k.box(gold, (0.1, 0.03, 0.035), (0.33, 0.43, 0.72))
    k.box(screen, (0.12, 0.02, 0.05), (0.33, 0.432, 0.6))
    k.cyl(gold, 0.03, 0.03, 0.03, (0.33, 0.43, 0.5), rot=(R(90), 0, 0), segs=8)


def build_mall_arcade(k):
    purple_dark = k.mat("purple_dark")
    purple = k.mat("purple")
    charcoal = k.mat("charcoal")
    screen = k.mat("screen_blue")
    gold_lit = k.mat("gold_lit")
    red = k.mat("red")
    gold = k.mat("gold")
    teal = k.mat("teal")
    pink = k.mat("pink")
    steel = k.mat("steel")
    k.box(charcoal, (0.82, 0.76, 0.08), (0, 0, 0.04))
    k.box(purple, (0.78, 0.7, 1.0), (0, 0, 0.58))
    k.box(red, (0.3, 0.03, 0.3), (0, 0.355, 0.55))
    k.box(gold, (0.12, 0.02, 0.03), (0, 0.372, 0.6))
    k.box(purple_dark, (0.78, 0.3, 0.1), (0, 0.42, 1.11))
    k.box(purple_dark, (0.78, 0.44, 0.86), (0, -0.13, 1.57))
    k.box(charcoal, (0.74, 0.05, 0.5), (0, 0.085, 1.6))
    k.box(screen, (0.62, 0.03, 0.38), (0, 0.112, 1.6))
    k.box(gold_lit, (0.66, 0.04, 0.14), (0, 0.1, 1.9))
    for sx in (-1.0, 1.0):
        k.box(teal, (0.02, 0.6, 0.12), (sx * 0.395, 0.05, 0.8))
        k.box(gold, (0.02, 0.5, 0.06), (sx * 0.395, 0.05, 1.42))
    k.cyl(steel, 0.018, 0.018, 0.12, (-0.2, 0.44, 1.22), segs=6)
    k.sphere(red, 0.05, (-0.2, 0.44, 1.29), segs=8, rings=5)
    for i, mk in enumerate(("red", "gold", "teal", "pink")):
        k.cyl(k.mat(mk), 0.036, 0.036, 0.035, (0.0 + i * 0.1, 0.44, 1.175), segs=8)


def build_mall_light_panel(k):
    iron = k.mat("iron")
    screen = k.mat("screen_warm")
    steel = k.mat("steel")
    k.box(iron, (2.0, 0.8, 0.08), (0, 0, -0.04))
    k.box(screen, (1.86, 0.66, 0.03), (0, 0, -0.095))
    for x in (-0.45, 0.45):
        k.box(steel, (0.04, 0.8, 0.015), (x, 0, -0.112))
    for y in (-0.39, 0.39):
        k.box(steel, (2.0, 0.03, 0.04), (0, y, -0.07))


def build_mall_railing(k):
    steel = k.mat("steel")
    gold = k.mat("gold")
    glass = k.mat("glass")
    for sx in (-1.0, 1.0):
        x = sx * 0.955
        k.box(steel, (0.16, 0.16, 0.03), (x, 0, 0.015))
        k.box(steel, (0.09, 0.09, 1.02), (x, 0, 0.54))
        k.sphere(gold, 0.065, (x, 0, 1.09), segs=8, rings=4)
    k.box(gold, (2.0, 0.1, 0.06), (0, 0, 1.03))
    k.box(steel, (1.82, 0.06, 0.05), (0, 0, 0.12))
    k.box(glass, (1.82, 0.03, 0.84), (0, 0, 0.55))


# -- Shop fixtures ------------------------------------------------------------

def build_shop_shelf(k):
    rng = random.Random(2202)
    white = k.mat("white")
    walnut = k.mat("walnut")
    oak = k.mat("oak")
    steel = k.mat("steel")
    k.box(walnut, (1.6, 0.5, 0.12), (0, 0, 0.06))
    k.box(white, (1.6, 0.05, 2.0), (0, -0.225, 1.0))
    for sx in (-1.0, 1.0):
        k.box(white, (0.06, 0.5, 2.0), (sx * 0.77, 0, 1.0))
    k.box(oak, (1.66, 0.54, 0.06), (0, 0, 2.03))
    goods = ("red", "gold", "teal", "purple", "pink", "orange")
    for si, z in enumerate((0.42, 0.84, 1.26, 1.68)):
        k.box(oak, (1.5, 0.46, 0.045), (0, 0.0, z))
        top = z + 0.0225
        x = -0.7
        gi = 0
        while True:
            w = rng.choice((0.17, 0.2, 0.24))
            if x + w > 0.72:
                break
            h = rng.choice((0.16, 0.2, 0.26))
            d = rng.uniform(0.24, 0.32)
            m = k.mat(goods[rng.randrange(len(goods))])
            cx = x + w * 0.5
            if si == 2 and gi % 2 == 0:
                rad = w * 0.42
                k.cyl(m, rad, rad, h * 0.8, (cx, 0.04, top + h * 0.4), segs=8)
                k.cyl(steel, rad * 0.9, rad * 0.9, 0.025, (cx, 0.04, top + h * 0.8 + 0.012), segs=8)
            else:
                k.box(m, (w - 0.02, d, h), (cx, rng.uniform(-0.02, 0.08), top + h * 0.5))
            x += w + 0.012
            gi += 1


def build_shop_rack(k):
    steel = k.mat("steel")
    oak = k.mat("oak")
    gold = k.mat("gold")
    white = k.mat("white")
    for sx in (-1.0, 1.0):
        x = sx * 0.6
        k.box(steel, (0.05, 0.55, 0.05), (x, 0, 0.025))
        k.box(steel, (0.05, 0.05, 1.58), (x, 0, 0.83))
    k.box(steel, (1.25, 0.045, 0.045), (0, 0, 1.6))
    k.box(oak, (1.15, 0.42, 0.035), (0, 0, 0.2))
    coats = (("red", -0.45, 0.0), ("cream", -0.15, 0.03), ("teal", 0.15, -0.02), ("navy", 0.45, 0.02))
    for ck, cx, dy in coats:
        m = k.mat(ck)
        cuff = white if ck in ("teal", "navy") else k.mat("cream")
        k.box(steel, (0.025, 0.025, 0.09), (cx, dy, 1.555))
        k.box(m, (0.26, 0.09, 0.1), (cx, dy, 1.47))
        k.box(m, (0.2, 0.08, 0.8), (cx, dy, 1.04))
        for sx in (-1.0, 1.0):
            k.box(m, (0.06, 0.085, 0.5), (cx + sx * 0.115, dy, 1.16))
            k.box(cuff, (0.062, 0.09, 0.05), (cx + sx * 0.115, dy, 0.895))
    k.box(gold, (0.2, 0.095, 0.07), (-0.15, 0.03, 1.44))
    k.box(gold, (0.07, 0.03, 0.46), (-0.09, 0.06, 1.2), rot=(0, R(-6), 0))
    k.box(white, (0.24, 0.16, 0.1), (-0.3, 0, 0.27))
    k.box(k.mat("red"), (0.24, 0.16, 0.1), (0.26, 0, 0.27))


def build_shop_mannequin(k):
    cream = k.mat("cream")
    steel = k.mat("steel")
    iron = k.mat("iron")
    red = k.mat("red")
    white = k.mat("white")
    gold_lit = k.mat("gold_lit")
    k.cyl(iron, 0.24, 0.22, 0.04, (0, 0, 0.02), segs=14)
    k.cyl(steel, 0.028, 0.028, 0.98, (0, -0.16, 0.53), segs=8)
    for sx in (-1.0, 1.0):
        k.box(cream, (0.1, 0.24, 0.05), (sx * 0.105, 0.06, 0.075))
        k.cyl(cream, 0.055, 0.095, 0.82, (sx * 0.105, 0, 0.47), segs=10)
    k.sphere(cream, 0.185, (0, 0, 0.93), scale=(1.0, 0.72, 0.62))
    k.cyl(cream, 0.145, 0.205, 0.48, (0, 0, 1.25), scale=(1.25, 0.72, 1.0), segs=12)
    for sx in (-1.0, 1.0):
        k.sphere(cream, 0.095, (sx * 0.225, 0, 1.44))
        k.cyl(cream, 0.048, 0.062, 0.64, (sx * 0.275, 0, 1.11), rot=(0, sx * 0.07, 0), segs=10)
    k.cyl(cream, 0.05, 0.05, 0.14, (0, 0, 1.54), segs=8)
    k.sphere(cream, 0.115, (0, 0, 1.67), scale=(0.85, 0.95, 1.18))
    # scarf and hanging tail
    k.cyl(red, 0.12, 0.12, 0.11, (0, 0, 1.555), segs=10)
    k.box(red, (0.11, 0.05, 0.42), (0.07, 0.115, 1.36), rot=(R(4), 0, 0))
    k.box(white, (0.115, 0.055, 0.045), (0.07, 0.125, 1.14))
    # beanie with cuff and pom-pom
    k.sphere(red, 0.126, (0, 0, 1.74), scale=(1.0, 1.0, 0.72))
    k.cyl(white, 0.136, 0.136, 0.07, (0, 0, 1.7), segs=12)
    k.sphere(gold_lit, 0.055, (0, 0, 1.86), segs=8, rings=5)


def build_shop_counter(k):
    oak = k.mat("oak")
    walnut = k.mat("walnut")
    marble = k.mat("marble")
    gold = k.mat("gold")
    charcoal = k.mat("charcoal")
    screen = k.mat("screen_green")
    cream = k.mat("cream")
    k.box(walnut, (1.8, 0.66, 0.9), (0, 0, 0.49))
    k.box(oak, (1.82, 0.7, 0.06), (0, 0, 0.03))
    for i in range(3):
        k.box(oak, (0.5, 0.04, 0.62), (-0.58 + i * 0.58, 0.34, 0.5))
    k.box(gold, (1.84, 0.03, 0.035), (0, 0.355, 0.14))
    k.box(marble, (1.9, 0.78, 0.07), (0, 0, 0.975))
    k.box(gold, (1.9, 0.035, 0.045), (0, 0.385, 0.94))
    # cash register
    k.box(charcoal, (0.4, 0.34, 0.07), (-0.45, -0.04, 1.045))
    k.box(charcoal, (0.06, 0.06, 0.14), (-0.45, -0.12, 1.14))
    k.box(charcoal, (0.36, 0.06, 0.28), (-0.45, -0.1, 1.3), rot=(R(-12), 0, 0))
    k.box(screen, (0.28, 0.025, 0.2), (-0.45, -0.062, 1.305), rot=(R(-12), 0, 0))
    k.box(gold, (0.3, 0.2, 0.025), (-0.45, 0.07, 1.087), rot=(R(8), 0, 0))
    # display tray and goods
    k.box(walnut, (0.56, 0.34, 0.06), (0.42, 0.02, 1.04))
    k.box(cream, (0.5, 0.28, 0.03), (0.42, 0.02, 1.085))
    for mk, dx in (("red", -0.15), ("gold", 0.0), ("teal", 0.15)):
        k.sphere(k.mat(mk), 0.062, (0.42 + dx, 0.02, 1.155), segs=8, rings=5)
    k.box(walnut, (0.03, 0.03, 0.18), (0.7, -0.1, 1.19))
    k.box(cream, (0.26, 0.03, 0.18), (0.7, -0.1, 1.34))
    k.box(gold, (0.28, 0.02, 0.04), (0.7, -0.112, 1.41))


def build_shop_display_table(k):
    white = k.mat("white")
    oak = k.mat("oak")
    red = k.mat("red")
    gold = k.mat("gold")
    teal = k.mat("teal")
    purple = k.mat("purple")
    sky = k.mat("sky")
    k.box(white, (1.2, 0.8, 0.06), (0, 0, 0.77))
    k.box(oak, (1.24, 0.84, 0.035), (0, 0, 0.7225))
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            k.box(oak, (0.07, 0.07, 0.71), (sx * 0.52, sy * 0.33, 0.355))
    k.box(oak, (1.08, 0.68, 0.035), (0, 0, 0.2))
    # goods on top (surface z = 0.8)
    k.box(red, (0.3, 0.24, 0.08), (-0.36, 0.12, 0.84), rot=(0, 0, 0.12))
    k.box(teal, (0.28, 0.22, 0.07), (-0.36, 0.11, 0.915), rot=(0, 0, -0.08))
    k.box(gold, (0.26, 0.2, 0.045), (-0.36, 0.12, 0.975), rot=(0, 0, 0.05))
    k.cyl(gold, 0.11, 0.13, 0.2, (0.02, 0.12, 0.9), segs=10)
    k.cyl(red, 0.115, 0.115, 0.035, (0.02, 0.12, 0.955), segs=10)
    k.box(purple, (0.22, 0.18, 0.16), (0.38, -0.14, 0.88), rot=(0, 0, -0.15))
    k.sphere(sky, 0.085, (0.3, 0.22, 0.885), segs=8, rings=5)
    k.sphere(white, 0.07, (0.14, 0.24, 0.87), segs=8, rings=5)
    # goods on the lower shelf (surface z = 0.2175)
    k.box(white, (0.4, 0.3, 0.12), (-0.28, 0, 0.2775))
    k.cyl(gold, 0.09, 0.09, 0.18, (0.25, 0, 0.3075), segs=8)


def build_shop_fridge(k):
    charcoal = k.mat("charcoal")
    red_dark = k.mat("red_dark")
    cream = k.mat("cream")
    steel = k.mat("steel")
    ice = k.mat("screen_ice")
    white = k.mat("white")
    gold = k.mat("gold")
    k.box(charcoal, (0.9, 0.7, 0.25), (0, 0, 0.125))
    k.box(red_dark, (0.9, 0.7, 0.2), (0, 0, 1.9))
    k.box(charcoal, (0.84, 0.05, 1.55), (0, -0.325, 1.025))
    k.box(ice, (0.78, 0.03, 1.5), (0, -0.29, 1.025))
    for sx in (-1.0, 1.0):
        k.box(charcoal, (0.06, 0.7, 1.55), (sx * 0.42, 0, 1.025))
        k.box(cream, (0.05, 0.05, 1.47), (sx * 0.395, 0.335, 1.025))
    k.box(cream, (0.84, 0.05, 0.06), (0, 0.335, 1.77))
    k.box(cream, (0.84, 0.05, 0.06), (0, 0.335, 0.28))
    k.box(steel, (0.04, 0.06, 0.52), (0.3, 0.37, 1.1))
    k.box(gold, (0.9, 0.03, 0.05), (0, 0.36, 1.83))
    k.box(cream, (0.66, 0.03, 0.07), (0, 0.352, 1.93))
    goods = ("red", "orange", "leaf", "gold", "sky", "white")
    for si, z in enumerate((0.5, 0.82, 1.14, 1.46)):
        k.box(white, (0.78, 0.36, 0.03), (0, 0.1, z))
        top = z + 0.015
        for i in range(5):
            x = -0.28 + i * 0.14
            mk = k.mat(goods[(si * 3 + i) % len(goods)])
            if si % 2 == 0:
                k.cyl(mk, 0.042, 0.042, 0.2, (x, 0.13, top + 0.1), segs=8)
                k.cyl(white, 0.024, 0.024, 0.035, (x, 0.13, top + 0.2175), segs=6)
            else:
                k.box(mk, (0.1, 0.1, 0.2), (x, 0.13, top + 0.1))
                k.box(white, (0.104, 0.104, 0.035), (x, 0.13, top + 0.17))


# name, builder, ceiling-anchored
PROPS = [
    ("mall_bench", build_mall_bench, False),
    ("mall_planter", build_mall_planter, False),
    ("mall_kiosk", build_mall_kiosk, False),
    ("mall_directory", build_mall_directory, False),
    ("mall_fountain", build_mall_fountain, False),
    ("mall_tree", build_mall_tree, False),
    ("mall_gift_stack", build_mall_gift_stack, False),
    ("mall_bin", build_mall_bin, False),
    ("mall_food_table", build_mall_food_table, False),
    ("mall_stool", build_mall_stool, False),
    ("mall_vending", build_mall_vending, False),
    ("mall_arcade", build_mall_arcade, False),
    ("mall_light_panel", build_mall_light_panel, True),
    ("mall_railing", build_mall_railing, False),
    ("shop_shelf", build_shop_shelf, False),
    ("shop_rack", build_shop_rack, False),
    ("shop_mannequin", build_shop_mannequin, False),
    ("shop_counter", build_shop_counter, False),
    ("shop_display_table", build_shop_display_table, False),
    ("shop_fridge", build_shop_fridge, False),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for name, builder, ceiling in PROPS:
        kit = Kit(name)
        builder(kit)
        kit.finish(ceiling=ceiling)
    print("MALL_PROPS_DONE %d" % len(PROPS))


if __name__ == "__main__":
    main()
