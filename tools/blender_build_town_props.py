"""Build the Snowball Street town/world prop kit as GLB models.

Run headless:
    /home/f1dg3t/.local/bin/blender --factory-startup --background \
        --python tools/blender_build_town_props.py

Replaces the old code-built primitive visuals (cover objects, traffic cars,
neighborhood houses, save houses, boss stage, district markers, training
dummy, market stalls, ponds and snow mounds) with real low-poly Blender
models in models/props/town_*.glb.

Conventions match tools/blender_build_street_props.py:
  * 1 unit = 1 m, up = +Z in Blender (+Y in Godot).
  * Front faces Blender +Y (Godot -Z).
  * Floor props have the pivot at the base centre, lowest vertex z = 0.
  * Solid-colour Principled BSDF materials (no textures). Material names
    such as HouseWall / CarPaint / GiftWrap are recoloured at runtime by
    surface override materials in GDScript.
  * Deterministic and re-runnable.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy  # noqa: E402
import blender_build_street_props as S  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "models", "props")
RAD = math.radians

# Extra palette entries (shared helper palette is extended once).
EXTRA_PALETTE = {
    "CarPaint": ("#3a86ff", 0.35, 0.35, None, 0.0),
    "CarGlass": ("#9fd8ff", 0.12, 0.25, None, 0.0),
    "Tire": ("#1f2937", 0.88, 0.0, None, 0.0),
    "Chrome": ("#cbd5e1", 0.25, 0.85, None, 0.0),
    "HeadGlow": ("#fff3b0", 0.30, 0.0, "#fff3b0", 1.8),
    "TailGlow": ("#ff5d73", 0.35, 0.0, "#ff5d73", 1.4),
    "BinPaint": ("#2a9d8f", 0.55, 0.25, None, 0.0),
    "BinPaintDark": ("#1f7a6f", 0.55, 0.25, None, 0.0),
    "BenchWood": ("#b9773f", 0.72, 0.0, None, 0.0),
    "BenchWoodDark": ("#8a5326", 0.76, 0.0, None, 0.0),
    "GiftWrap": ("#ef476f", 0.60, 0.0, None, 0.0),
    "GiftWrapDark": ("#c2365a", 0.62, 0.0, None, 0.0),
    "Ribbon": ("#fff4d6", 0.60, 0.0, None, 0.0),
    "HouseWall": ("#f4a6a0", 0.85, 0.0, None, 0.0),
    "HouseGable": ("#e8958f", 0.85, 0.0, None, 0.0),
    "HouseRoof": ("#d1495b", 0.70, 0.0, None, 0.0),
    "HouseTrim": ("#fffaf0", 0.80, 0.0, None, 0.0),
    "HouseDoor": ("#6b4226", 0.75, 0.0, None, 0.0),
    "HouseDoorLight": ("#8a5a3c", 0.75, 0.0, None, 0.0),
    "HouseGlow": ("#ffe7a0", 0.40, 0.0, "#ffe7a0", 1.0),
    "HouseStone": ("#cbd5e1", 0.85, 0.0, None, 0.0),
    "ThresholdGlow": ("#ffd98a", 0.45, 0.0, "#ffd98a", 1.5),
    "RugRed": ("#a4161a", 0.85, 0.0, None, 0.0),
    "Brick": ("#b5654f", 0.90, 0.0, None, 0.0),
    "PondIce": ("#a9dcf5", 0.10, 0.10, None, 0.0),
    "PondShine": ("#d8f1fd", 0.08, 0.05, None, 0.0),
    "Bush": ("#2f9270", 0.85, 0.0, None, 0.0),
    "AwningA": ("#ef476f", 0.62, 0.0, None, 0.0),
    "AwningB": ("#fff4e6", 0.65, 0.0, None, 0.0),
    "LanternGlow": ("#ffd98a", 0.35, 0.0, "#ffd98a", 1.8),
    "DummyRed": ("#e63946", 0.60, 0.0, None, 0.0),
    "DummyNavy": ("#2b3a55", 0.60, 0.0, None, 0.0),
    "DummyCarrot": ("#ff8c1a", 0.55, 0.0, None, 0.0),
    "DummyWood": ("#a8713f", 0.75, 0.0, None, 0.0),
    "PodiumRed": ("#b5172b", 0.60, 0.0, None, 0.0),
    "PodiumGold": ("#ffd166", 0.40, 0.30, None, 0.0),
    "PoleGlow": ("#fff3b0", 0.35, 0.0, "#fff3b0", 2.0),
    "CandyRed": ("#c1121f", 0.50, 0.0, None, 0.0),
    "Medallion": ("#cfe0f5", 0.82, 0.0, None, 0.0),
    "MedallionRim": ("#8fa8c8", 0.75, 0.10, None, 0.0),
    "BannerCloth": ("#3a86ff", 0.72, 0.0, None, 0.0),
    "BannerEmblem": ("#fff4d6", 0.55, 0.0, None, 0.0),
}
S.PALETTE.update(EXTRA_PALETTE)
S.TRI_BUDGET.update({
    "town_cover_snowbank": 4200,
    "town_cover_car": 5000,
    "town_car_body": 5000,
    "town_cover_fort": 4200,
    "town_house_a": 9000,
    "town_house_b": 9000,
    "town_house_c": 9000,
    "town_save_house_shell": 9000,
    "town_save_house_roof": 3500,
    "town_save_house_snow": 3500,
    "town_save_house_chimney": 2500,
    "town_market_stall": 6000,
    "town_district_medallion": 4000,
    "town_district_ring": 4000,
    "town_frozen_pond": 4000,
})

ROOF_SLOPE = math.atan2(1.7, 3.25)
ROOF_SLOPE_STEEP = math.atan2(2.0, 3.25)
TOTAL_H = 5.39


def finalize_raw(prop_id, floor=False, center_xy=False, center_z=False, budget=9000):
    """Join S.PARTS, keep the authored origin (or floor/shift it), export GLB."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in S.PARTS:
        part.select_set(True)
    base = S.PARTS[0]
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
    cx = (min(xs) + max(xs)) * 0.5 if center_xy else 0.0
    cy = (min(ys) + max(ys)) * 0.5 if center_xy else 0.0
    if center_z:
        z0 = (min(zs) + max(zs)) * 0.5
    elif floor:
        z0 = min(zs)
    else:
        z0 = 0.0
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
    flag = "" if 40 <= tris <= budget else "  <-- CHECK BUDGET"
    print("TOWN %-26s verts=%d tris=%d size=(%.2f, %.2f, %.2f) z=[%.3f, %.3f] bytes=%d%s" % (
        prop_id, len(me.vertices), tris, sx, sz, sy, min(zs), max(zs),
        os.path.getsize(out_path), flag))
    return tris


def _reset():
    S.reset_scene()


# -- Cover models ---------------------------------------------------------------

def town_cover_snowbank():
    r = 0.55
    lumps = [
        ("LumpL", 2, (-0.56, 0.02, 0.36), (0.95, 1.12, 0.62), "SnowShade"),
        ("LumpR", 2, (0.56, -0.02, 0.36), (0.95, 1.12, 0.62), "SnowShade"),
        ("LumpML", 2, (-0.26, 0.02, 0.40), (0.95, 1.14, 0.70), "Snow"),
        ("LumpMR", 2, (0.24, 0.0, 0.38), (0.95, 1.14, 0.68), "Snow"),
        ("LumpC", 2, (0.0, 0.06, 0.42), (0.95, 1.13, 0.74), "Snow"),
        ("TopL", 1, (-0.20, 0.05, 0.70), (0.72, 0.78, 0.80), "Snow"),
        ("TopR", 1, (0.24, -0.04, 0.72), (0.72, 0.78, 0.785), "Snow"),
        ("SkirtL", 1, (-0.70, 0.34, 0.20), (0.62, 0.52, 0.42), "SnowShade"),
        ("SkirtR", 1, (0.68, -0.34, 0.20), (0.62, 0.52, 0.42), "SnowShade"),
        ("TopC", 1, (0.02, 0.02, 0.85), (0.42, 0.44, 0.38), "Snow"),
    ]
    for name, sub, loc, sc, mat in lumps:
        S.ico(name, r, loc, mat, scale=sc, subdiv=sub)


def _car_base():
    """Painted car body (no wheels), roof snow top at exactly z = 1.56."""
    S.box("Chassis", (1.70, 3.30, 0.30), (0, 0, 0.34), "IronDark", bevel=0.06)
    S.box("CarBody", (1.82, 3.38, 0.56), (0, 0, 0.66), "CarPaint", bevel=0.12)
    S.box("Cabin", (1.52, 1.72, 0.56), (0, -0.08, 1.15), "CarPaint", bevel=0.16)
    for sy, nm in ((1.0, "FrontBumper"), (-1.0, "RearBumper")):
        S.box(nm, (1.78, 0.16, 0.18), (0, sy * 1.66, 0.44), "Slate", bevel=0.05)
    S.box("Grille", (0.78, 0.06, 0.18), (0, 1.71, 0.66), "IronDark", bevel=0.02)
    S.box("Windshield", (1.34, 0.07, 0.44), (0, 0.80, 1.19), "CarGlass", rot=(RAD(24), 0, 0))
    S.box("RearWindow", (1.34, 0.07, 0.40), (0, -0.94, 1.19), "CarGlass", rot=(RAD(-20), 0, 0))
    for sx in (-1.0, 1.0):
        S.box("SideWindowF", (0.05, 0.62, 0.34), (sx * 0.765, 0.32, 1.19), "CarGlass")
        S.box("SideWindowR", (0.05, 0.58, 0.34), (sx * 0.765, -0.42, 1.19), "CarGlass")
        S.box("DoorSeam", (0.02, 0.04, 0.44), (sx * 0.915, 0.06, 0.68), "IronDark")
        S.box("Handle", (0.04, 0.16, 0.05), (sx * 0.93, 0.22, 0.82), "Chrome")
        S.sphere("Headlight", 0.12, (sx * 0.60, 1.68, 0.73), "HeadGlow", scale=(1.0, 0.5, 0.85))
        S.box("Taillight", (0.36, 0.06, 0.14), (sx * 0.56, -1.70, 0.75), "TailGlow", bevel=0.02)
        S.box("Mirror", (0.14, 0.10, 0.09), (sx * 0.93, 0.62, 1.02), "CarPaint", bevel=0.03)
    S.box("HoodSnow", (1.50, 0.66, 0.08), (0, 1.26, 0.99), "Snow", bevel=0.03)
    S.sphere("HoodSnowLump", 0.16, (0.36, 1.32, 1.0), "Snow", scale=(1.4, 1.0, 0.30), u=10, v=5)
    S.box("RoofSnow", (1.44, 1.58, 0.10), (0, -0.08, 1.51), "Snow", bevel=0.04)
    for sy2 in (-0.62, -0.1, 0.42):
        S.sphere("RoofSnowLump", 0.14, (0.0, sy2 - 0.08, 1.50), "Snow", scale=(4.6, 1.7, 0.38), u=10, v=5)


def _car_wheels():
    for i, (sx, sy) in enumerate(((1, 1), (-1, 1), (1, -1), (-1, -1))):
        wx, wy = sx * 0.92, sy * 1.12
        S.cyl("Wheel", 0.34, 0.34, 0.24, (wx, wy, 0.34), "Tire", rot=(0, RAD(90), 0), segs=16)
        S.cyl("Hub", 0.18, 0.18, 0.26, (wx, wy, 0.34), "Chrome", rot=(0, RAD(90), 0), segs=10)
        S.box("WheelArch", (0.06, 0.80, 0.24), (sx * 0.905, wy, 0.58), "IronDark", bevel=0.02)


def town_cover_car():
    _car_base()
    _car_wheels()


def town_car_wheel():
    S.cyl("Tire", 0.34, 0.34, 0.24, (0, 0, 0), "Tire", rot=(0, RAD(90), 0), segs=16)
    S.cyl("Hub", 0.19, 0.19, 0.255, (0, 0, 0), "Chrome", rot=(0, RAD(90), 0), segs=10)
    ring = S.torus("Tread", 0.335, 0.03, (0, 0, 0), "IronDark", rot=(0, RAD(90), 0), major_segs=16, minor_segs=5)
    _ = ring
    for i in range(5):
        S.box("Spoke", (0.262, 0.05, 0.13), (0, 0, 0), "Slate", rot=(RAD(72.0 * i), 0, 0), bevel=0.01)


def town_cover_bin():
    S.cyl("BinBody", 0.36, 0.40, 0.86, (0, 0, 0.45), "BinPaint", segs=16)
    S.cyl("BinBandLow", 0.415, 0.415, 0.07, (0, 0, 0.30), "BinPaintDark", segs=16)
    S.cyl("BinBandHigh", 0.425, 0.425, 0.07, (0, 0, 0.68), "BinPaintDark", segs=16)
    S.cyl("BinLid", 0.44, 0.44, 0.11, (0, 0, 0.925), "BinPaint", segs=16)
    S.box("BinHandle", (0.26, 0.10, 0.08), (0, -0.36, 1.02), "BinPaintDark", bevel=0.02)
    S.sphere("BinSnow", 0.40, (0, 0, 1.03), "Snow", scale=(1.06, 1.06, 0.34), u=14, v=6)
    S.sphere("BinSnowLump", 0.15, (0.16, -0.10, 1.10), "Snow", scale=(1.0, 1.0, 0.50), u=10, v=5)


def town_cover_bench():
    wood, woodd, iron = "BenchWood", "BenchWoodDark", "Iron"
    for lx in (-0.78, 0.78):
        S.box("BenchLeg", (0.10, 0.56, 0.44), (lx, 0.0, 0.22), iron, bevel=0.02)
        S.box("BenchPost", (0.08, 0.08, 0.62), (lx, 0.34, 0.72), iron)
        S.box("BenchArm", (0.09, 0.50, 0.05), (lx, 0.10, 0.68), iron)
    S.box("SeatFront", (1.86, 0.22, 0.07), (0, -0.10, 0.47), wood, bevel=0.02)
    S.box("SeatBack", (1.86, 0.22, 0.07), (0, 0.13, 0.47), woodd, bevel=0.02)
    S.box("BackLow", (1.86, 0.07, 0.17), (0, 0.37, 0.72), wood, bevel=0.02)
    S.box("BackHigh", (1.86, 0.07, 0.17), (0, 0.37, 0.93), woodd, bevel=0.02)
    S.sphere("SeatSnowL", 0.30, (-0.48, -0.02, 0.52), "Snow", scale=(1.7, 0.86, 0.40), u=12, v=6)
    S.sphere("SeatSnowR", 0.30, (0.30, 0.0, 0.53), "Snow", scale=(1.8, 0.88, 0.42), u=12, v=6)
    S.sphere("RailSnowL", 0.12, (-0.44, 0.37, 1.05), "Snow", scale=(3.2, 0.55, 0.52), u=12, v=5)
    S.sphere("RailSnowR", 0.12, (0.44, 0.37, 1.06), "Snow", scale=(2.9, 0.56, 0.50), u=12, v=5)


def town_cover_fort():
    for row, z in ((0, 0.18), (1, 0.54)):
        offs = (-0.62, 0.0, 0.62) if row == 0 else (-0.40, 0.12, 0.64)
        for i, bx in enumerate(offs):
            col = "Snow" if (i + row) % 2 == 0 else "SnowShade"
            S.box("FortBrick", (0.60, 0.58, 0.36), (bx, 0.0, z), col, bevel=0.06)
    for cx in (-0.66, 0.0, 0.66):
        S.box("FortCrenel", (0.40, 0.54, 0.26), (cx, 0.0, 0.85), "Snow", bevel=0.05)
    for sx in (-1.0, 1.0):
        S.cyl("FortTower", 0.22, 0.26, 0.95, (sx * 0.72, 0.0, 0.475), "SnowShade", segs=12)
        S.sphere("FortTowerCap", 0.24, (sx * 0.72, 0.0, 1.05), "Snow", scale=(1.0, 1.0, 0.72), u=12, v=6)
    S.sphere("FortSnowCap", 0.22, (0.0, 0.06, 1.0), "Snow", scale=(1.5, 1.0, 0.22), u=12, v=5)


def town_cover_gift():
    S.box("GiftBig", (0.94, 0.94, 0.74), (0, 0, 0.37), "GiftWrap", bevel=0.03)
    S.box("RibbonX", (0.20, 0.965, 0.76), (0, 0, 0.38), "Ribbon", bevel=0.01)
    S.box("RibbonZ", (0.965, 0.20, 0.76), (0, 0, 0.38), "Ribbon", bevel=0.01)
    S.box("GiftTop", (0.56, 0.56, 0.44), (0.05, -0.04, 0.96), "GiftWrapDark", bevel=0.03)
    S.box("TopRibbonX", (0.12, 0.585, 0.46), (0.05, -0.04, 0.97), "Ribbon")
    S.box("TopRibbonZ", (0.585, 0.12, 0.46), (0.05, -0.04, 0.97), "Ribbon")
    S.sphere("BowL", 0.11, (-0.05, -0.04, 1.22), "Ribbon", scale=(1.2, 0.78, 0.86), u=10, v=5)
    S.sphere("BowR", 0.11, (0.17, -0.04, 1.22), "Ribbon", scale=(1.2, 0.78, 0.86), u=10, v=5)
    S.sphere("BowKnot", 0.075, (0.06, -0.04, 1.20), "Ribbon", u=10, v=5)
    S.sphere("GiftSnow", 0.10, (-0.20, 0.08, 1.20), "Snow", scale=(1.3, 1.2, 0.5), u=10, v=5)


# -- Houses --------------------------------------------------------------------

def _front_window(wx, z=1.72, y=2.50, width=1.12, height=1.12, shutters=True):
    S.box("WindowFrame", (width, 0.12, height), (wx, y + 0.02, z), "HouseTrim", bevel=0.02)
    S.box("WindowGlass", (width - 0.22, 0.07, height - 0.22), (wx, y + 0.07, z), "HouseGlow")
    S.box("WindowBarV", (0.075, 0.07, height - 0.20), (wx, y + 0.11, z), "HouseTrim")
    S.box("WindowBarH", (width - 0.20, 0.07, 0.075), (wx, y + 0.11, z), "HouseTrim")
    if shutters:
        for s in (-1.0, 1.0):
            S.box("Shutter", (0.26, 0.09, height * 0.90), (wx + s * (width * 0.5 + 0.24), y + 0.03, z), "HouseRoof", bevel=0.02)


def _side_window(sx, wy=0.0, wz=1.72, width=1.05, height=1.05):
    x = sx * 2.80
    S.box("SideWindowFrame", (0.12, width, height), (x, wy, wz), "HouseTrim", bevel=0.02)
    S.box("SideWindowGlass", (0.07, width - 0.22, height - 0.22), (x + sx * 0.045, wy, wz), "HouseGlow")
    S.box("SideWindowBarV", (0.07, 0.075, height - 0.20), (x + sx * 0.085, wy, wz), "HouseTrim")
    S.box("SideWindowBarH", (0.07, width - 0.20, 0.075), (x + sx * 0.085, wy, wz), "HouseTrim")


def _house_door(dx=0.0, wreath=False):
    y = 2.50
    S.box("DoorFrame", (1.26, 0.14, 2.14), (dx, y + 0.03, 1.07), "HouseTrim", bevel=0.03)
    S.box("Door", (0.96, 0.14, 1.92), (dx, y + 0.07, 0.96), "HouseDoor", bevel=0.03)
    for pz in (0.55, 1.35):
        S.box("DoorPanel", (0.66, 0.04, 0.58), (dx, y + 0.145, pz), "HouseDoorLight", bevel=0.02)
    S.sphere("DoorKnob", 0.065, (dx + 0.31, y + 0.17, 1.0), "Gold", u=8, v=5)
    S.box("DoorStep", (1.55, 0.64, 0.14), (dx, y + 0.34, 0.07), "HouseStone", bevel=0.03)
    S.box("DoorAwning", (1.62, 0.74, 0.14), (dx, y + 0.32, 2.24), "HouseRoof", bevel=0.03)
    S.sphere("PorchLamp", 0.11, (dx + 0.86, y + 0.14, 2.02), "HouseGlow", u=10, v=6)
    S.box("PorchLampBracket", (0.08, 0.14, 0.22), (dx + 0.86, y + 0.06, 2.12), "HouseStone")
    S.sphere("StepSnow", 0.16, (dx - 0.25, y + 0.38, 0.16), "Snow", scale=(2.6, 1.3, 0.35), u=10, v=5)
    if wreath:
        S.torus("Wreath", 0.26, 0.065, (dx, y + 0.165, 1.42), "Pine", rot=(RAD(90), 0, 0), major_segs=14, minor_segs=5)
        S.sphere("WreathBow", 0.075, (dx, y + 0.19, 1.16), "HouseRoof", scale=(1.4, 0.5, 1.0), u=8, v=5)


def _walls_and_trim():
    S.box("Walls", (5.6, 5.0, 3.0), (0, 0, 1.5), "HouseWall", bevel=0.04)
    S.box("Plinth", (5.72, 5.12, 0.34), (0, 0, 0.17), "HouseStone", bevel=0.04)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            S.box("CornerTrim", (0.18, 0.18, 3.0), (sx * 2.74, sy * 2.44, 1.5), "HouseTrim", bevel=0.02)
        S.box("SideBand", (0.08, 5.0, 0.16), (sx * 2.80, 0.0, 2.96), "HouseTrim")


def _snow_drifts():
    for x, y, sxr, syr in ((2.42, 2.33, 1.2, 0.9), (-2.42, 2.33, 1.2, 0.9), (2.46, -2.30, 1.0, 0.8), (-2.46, -2.30, 1.0, 0.8)):
        S.sphere("SnowDrift", 0.22, (x, y, 0.10), "Snow", scale=(sxr, syr, 0.55), u=10, v=5)


def _chimney(x=1.55, y=-1.25):
    S.box("Chimney", (0.68, 0.68, 1.60), (x, y, 4.36), "Brick", bevel=0.03)
    S.box("ChimneyBand", (0.78, 0.78, 0.14), (x, y, 5.06), "HouseStone", bevel=0.02)
    S.box("ChimneySnow", (0.86, 0.86, 0.16), (x, y, 5.23), "Snow", bevel=0.04)
    S.sphere("ChimneySnowLump", 0.16, (x - 0.10, y + 0.08, 5.31), "Snow", scale=(1.4, 1.4, 0.50), u=10, v=5)


def town_house_a():
    """Classic front-gable house (ridge along depth, attic window)."""
    _walls_and_trim()
    S.box("RoofSlabR", (3.80, 6.10, 0.26), (1.62, 0.0, 3.99), "Snow", rot=(0, ROOF_SLOPE, 0), bevel=0.03)
    S.box("RoofSlabL", (3.80, 6.10, 0.26), (-1.62, 0.0, 3.99), "Snow", rot=(0, -ROOF_SLOPE, 0), bevel=0.03)
    S.box("EaveR", (0.20, 6.14, 0.20), (3.20, 0.0, 3.08), "HouseRoof", bevel=0.03)
    S.box("EaveL", (0.20, 6.14, 0.20), (-3.20, 0.0, 3.08), "HouseRoof", bevel=0.03)
    S.box("RoofRidge", (0.36, 6.14, 0.18), (0.0, 0.0, 4.84), "HouseRoof", bevel=0.03)
    pts = [(-2.80, 3.0), (2.80, 3.0), (0.0, 4.78)]
    S.poly_xz("GableFront", pts, 0.24, (0.0, 2.44, 0.0), "HouseGable")
    S.poly_xz("GableBack", pts, 0.24, (0.0, -2.44, 0.0), "HouseGable")
    S.cyl("AtticWindowFrame", 0.34, 0.34, 0.12, (0.0, 2.57, 3.74), "HouseTrim", rot=(RAD(90), 0, 0), segs=14)
    S.cyl("AtticWindowGlass", 0.24, 0.24, 0.14, (0.0, 2.60, 3.74), "HouseGlow", rot=(RAD(90), 0, 0), segs=14)
    _house_door(0.0)
    _front_window(-1.78)
    _front_window(1.78)
    _side_window(-1.0, 0.0)
    _side_window(1.0, 0.0)
    _chimney(1.55, -1.25)
    _snow_drifts()


def town_house_b():
    """Side-gable house with a small front dormer and an offset door."""
    _walls_and_trim()
    S.box("RoofSlabF", (6.10, 3.80, 0.26), (0.0, 1.62, 3.99), "Snow", rot=(-ROOF_SLOPE, 0, 0), bevel=0.03)
    S.box("RoofSlabB", (6.10, 3.80, 0.26), (0.0, -1.62, 3.99), "Snow", rot=(ROOF_SLOPE, 0, 0), bevel=0.03)
    S.box("EaveF", (6.14, 0.20, 0.20), (0.0, 3.20, 3.08), "HouseRoof", bevel=0.03)
    S.box("EaveB", (6.14, 0.20, 0.20), (0.0, -3.20, 3.08), "HouseRoof", bevel=0.03)
    S.box("RoofRidge", (6.14, 0.36, 0.18), (0.0, 0.0, 4.84), "HouseRoof", bevel=0.03)
    pts = [(-2.50, 3.0), (2.50, 3.0), (0.0, 4.78)]
    S.poly_xz("GableR", pts, 0.24, (2.68, 0.0, 0.0), "HouseGable", rot=(0, 0, RAD(90)))
    S.poly_xz("GableL", pts, 0.24, (-2.68, 0.0, 0.0), "HouseGable", rot=(0, 0, RAD(90)))
    # Dormer on the front roof slope.
    S.box("Dormer", (1.05, 1.05, 0.85), (-0.95, 1.05, 4.25), "HouseWall", bevel=0.03)
    S.box("DormerRoof", (1.30, 1.30, 0.16), (-0.95, 1.05, 4.74), "Snow", rot=(RAD(-12), 0, 0), bevel=0.03)
    S.box("DormerFrame", (0.62, 0.08, 0.56), (-0.95, 1.60, 4.25), "HouseTrim", bevel=0.02)
    S.box("DormerGlass", (0.48, 0.05, 0.42), (-0.95, 1.645, 4.25), "HouseGlow")
    _house_door(1.15)
    _front_window(-1.35, width=1.60, shutters=True)
    _side_window(-1.0, 0.0)
    _side_window(1.0, 0.0)
    _chimney(-1.45, -1.25)
    _snow_drifts()


def town_house_c():
    """Steep-gable cottage: door on the left, wreath, picture window right."""
    _walls_and_trim()
    S.box("RoofSlabR", (3.92, 6.10, 0.26), (1.66, 0.0, 4.03), "Snow", rot=(0, ROOF_SLOPE_STEEP, 0), bevel=0.03)
    S.box("RoofSlabL", (3.92, 6.10, 0.26), (-1.66, 0.0, 4.03), "Snow", rot=(0, -ROOF_SLOPE_STEEP, 0), bevel=0.03)
    S.box("EaveR", (0.20, 6.14, 0.20), (3.25, 0.0, 3.04), "HouseRoof", bevel=0.03)
    S.box("EaveL", (0.20, 6.14, 0.20), (-3.25, 0.0, 3.04), "HouseRoof", bevel=0.03)
    S.box("RoofRidge", (0.36, 6.14, 0.18), (0.0, 0.0, 5.01), "HouseRoof", bevel=0.03)
    pts = [(-2.80, 3.0), (2.80, 3.0), (0.0, 4.98)]
    S.poly_xz("GableFront", pts, 0.24, (0.0, 2.44, 0.0), "HouseGable")
    S.poly_xz("GableBack", pts, 0.24, (0.0, -2.44, 0.0), "HouseGable")
    _house_door(-1.05, wreath=True)
    _front_window(1.30, width=1.50, shutters=True)
    _side_window(-1.0, 0.0)
    _side_window(1.0, 0.0)
    _chimney(1.55, -1.25)
    _snow_drifts()


def town_save_house_shell():
    """Save house walls with a real 1.8 m doorway, interior floor, open door."""
    gap = 1.8
    seg_w = (5.6 - gap) * 0.5
    S.box("BackWall", (5.6, 0.34, 3.0), (0, -2.33, 1.5), "HouseWall", bevel=0.03)
    S.box("SideWallL", (0.34, 5.0, 3.0), (-2.63, 0, 1.5), "HouseWall", bevel=0.03)
    S.box("SideWallR", (0.34, 5.0, 3.0), (2.63, 0, 1.5), "HouseWall", bevel=0.03)
    S.box("FrontWallL", (seg_w, 0.34, 3.0), (-(gap * 0.5 + seg_w * 0.5), 2.33, 1.5), "HouseWall", bevel=0.03)
    S.box("FrontWallR", (seg_w, 0.34, 3.0), ((gap * 0.5 + seg_w * 0.5), 2.33, 1.5), "HouseWall", bevel=0.03)
    S.box("FrontLintel", (gap, 0.34, 0.50), (0, 2.33, 2.75), "HouseWall", bevel=0.03)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            S.box("CornerTrim", (0.18, 0.18, 3.0), (sx * 2.74, sy * 2.44, 1.5), "HouseTrim", bevel=0.02)
    S.box("PlinthL", (1.86, 0.16, 0.34), (-1.85, 2.56, 0.17), "HouseStone", bevel=0.03)
    S.box("PlinthR", (1.86, 0.16, 0.34), (1.85, 2.56, 0.17), "HouseStone", bevel=0.03)
    S.box("PlinthBack", (5.72, 0.16, 0.34), (0, -2.56, 0.17), "HouseStone", bevel=0.03)
    for sx in (-1.0, 1.0):
        S.box("PlinthSide", (0.16, 5.0, 0.34), (sx * 2.86, 0.0, 0.17), "HouseStone", bevel=0.03)
    S.box("Floor", (4.72, 4.12, 0.06), (0, 0, 0.03), "BenchWood", bevel=0.01)
    S.box("Rug", (2.2, 1.5, 0.045), (0.5, -0.6, 0.0775), "RugRed", bevel=0.01)
    S.box("DoorPostL", (0.16, 0.20, 2.55), (-0.98, 2.50, 1.275), "HouseDoorLight", bevel=0.02)
    S.box("DoorPostR", (0.16, 0.20, 2.55), (0.98, 2.50, 1.275), "HouseDoorLight", bevel=0.02)
    S.box("DoorLintel", (2.28, 0.20, 0.18), (0, 2.50, 2.60), "HouseDoorLight", bevel=0.02)
    S.box("WarmThreshold", (gap, 0.22, 0.07), (0, 2.52, 0.035), "ThresholdGlow")
    ang = RAD(62.0)
    hx, hy = 0.94, 2.52
    dcx = hx + 0.86 * math.cos(ang)
    dcy = hy + 0.86 * math.sin(ang)
    S.box("OpenDoor", (1.72, 0.10, 2.30), (dcx, dcy, 1.19), "HouseDoorLight", rot=(0, 0, ang), bevel=0.02)
    S.box("OpenDoorPanel", (1.30, 0.04, 0.80), (dcx, dcy, 1.19), "HouseDoor", rot=(0, 0, ang))
    kx = hx + 1.58 * math.cos(ang) + 0.07 * math.sin(ang)
    ky = hy + 1.58 * math.sin(ang) - 0.07 * math.cos(ang)
    S.sphere("OpenDoorKnob", 0.055, (kx, ky, 1.2), "Gold", u=8, v=5)
    _front_window(-1.85, y=2.50, width=1.0, height=1.05, shutters=False)
    _front_window(1.85, y=2.50, width=1.0, height=1.05, shutters=False)
    _side_window(-1.0, 0.0, width=1.1, height=1.1)
    _side_window(1.0, 0.0, width=1.1, height=1.1)
    S.box("PorchAwning", (2.3, 0.86, 0.14), (0, 2.86, 2.64), "HouseRoof", bevel=0.03)
    for sx in (-1.0, 1.0):
        S.box("PorchPost", (0.12, 0.12, 2.58), (sx * 1.08, 3.02, 1.29), "HouseTrim", bevel=0.02)
    _snow_drifts()


def town_save_house_roof():
    S.box("RoofSlabR", (3.80, 6.10, 0.24), (1.62, 0.0, 3.97), "HouseRoof", rot=(0, ROOF_SLOPE, 0), bevel=0.03)
    S.box("RoofSlabL", (3.80, 6.10, 0.24), (-1.62, 0.0, 3.97), "HouseRoof", rot=(0, -ROOF_SLOPE, 0), bevel=0.03)
    S.box("EaveR", (0.22, 6.14, 0.20), (3.20, 0.0, 3.06), "HouseRoof", bevel=0.03)
    S.box("EaveL", (0.22, 6.14, 0.20), (-3.20, 0.0, 3.06), "HouseRoof", bevel=0.03)
    S.box("RoofRidge", (0.40, 6.14, 0.18), (0.0, 0.0, 4.83), "HouseRoof", bevel=0.03)
    pts = [(-2.80, 3.0), (2.80, 3.0), (0.0, 4.78)]
    S.poly_xz("GableFront", pts, 0.24, (0.0, 2.44, 0.0), "HouseGable")
    S.poly_xz("GableBack", pts, 0.24, (0.0, -2.44, 0.0), "HouseGable")


def town_save_house_snow():
    S.box("SnowR", (3.74, 6.00, 0.16), (1.60, 0.0, 4.12), "Snow", rot=(0, ROOF_SLOPE, 0), bevel=0.04)
    S.box("SnowL", (3.74, 6.00, 0.16), (-1.60, 0.0, 4.12), "Snow", rot=(0, -ROOF_SLOPE, 0), bevel=0.04)
    S.box("SnowRidge", (0.46, 6.04, 0.14), (0.0, 0.0, 4.95), "Snow", bevel=0.04)
    for sy in (-2.2, 0.0, 2.1):
        S.sphere("SnowLump", 0.16, (0.0, sy, 4.92), "Snow", scale=(1.9, 1.5, 0.38), u=10, v=5)


def town_save_house_chimney():
    S.box("Chimney", (0.82, 0.82, 2.0), (-1.46, -1.0, 4.30), "Brick", bevel=0.03)
    S.box("ChimneyBand", (0.94, 0.94, 0.16), (-1.46, -1.0, 5.10), "HouseStone", bevel=0.02)
    S.box("ChimneySnow", (0.96, 0.96, 0.16), (-1.46, -1.0, 5.22), "Snow", bevel=0.04)
    S.sphere("ChimneySnowLump", 0.18, (-1.54, -0.92, 5.30), "Snow", scale=(1.4, 1.4, 0.50), u=10, v=5)


def town_bed():
    S.box("BedFrame", (1.9, 1.15, 0.42), (0, 0, 0.21), "BenchWoodDark", bevel=0.03)
    S.box("Headboard", (1.9, 0.12, 0.95), (0, -0.52, 0.475), "BenchWood", bevel=0.03)
    S.box("Footboard", (1.9, 0.10, 0.55), (0, 0.55, 0.275), "BenchWood", bevel=0.03)
    S.box("Mattress", (1.74, 1.0, 0.18), (0, 0.02, 0.50), "HouseTrim", bevel=0.04)
    S.box("Blanket", (1.72, 0.70, 0.10), (0, 0.18, 0.60), "RugRed", bevel=0.03)
    S.box("Pillow", (0.66, 0.40, 0.15), (-0.42, -0.30, 0.66), "HouseTrim", bevel=0.06)


# -- Boss stage, dummy, market stall, markers and scenery ----------------------

def town_boss_podium():
    S.cyl("PodiumBase", 3.5, 3.5, 0.16, (0, 0, 0.08), "HouseStone", segs=28)
    S.cyl("PodiumCarpet", 3.18, 3.18, 0.10, (0, 0, 0.21), "PodiumRed", segs=28)
    S.torus("PodiumRim", 3.34, 0.07, (0, 0, 0.17), "PodiumGold", major_segs=28, minor_segs=6)
    S.sphere("PodiumSnowA", 0.5, (2.3, 1.2, 0.25), "Snow", scale=(1.5, 1.1, 0.28), u=10, v=5)
    S.sphere("PodiumSnowB", 0.5, (-2.2, -1.3, 0.25), "Snow", scale=(1.4, 1.0, 0.26), u=10, v=5)


def town_boss_candy_pole():
    S.cyl("PoleBase", 0.34, 0.30, 0.26, (0, 0, 0.13), "PodiumGold", segs=12)
    S.cyl("PoleShaft", 0.16, 0.16, 4.60, (0, 0, 2.30), "PodiumGold", segs=10)
    for i in range(6):
        S.cyl("PoleStripe", 0.185, 0.185, 0.20, (0, 0, 0.50 + i * 0.70), "CandyRed", segs=10)
    S.cyl("PoleCollar", 0.22, 0.30, 0.22, (0, 0, 4.50), "PodiumGold", segs=10)
    S.sphere("PoleLamp", 0.38, (0, 0, 4.85), "PoleGlow", u=14, v=8)
    S.sphere("PoleSnow", 0.18, (0.05, 0.02, 5.16), "Snow", scale=(1.2, 1.2, 0.45), u=10, v=5)


def town_training_dummy():
    S.sphere("DummyBase", 0.4, (0, 0, 0.12), "SnowShade", scale=(1.45, 1.45, 0.38), u=14, v=6)
    S.cyl("DummyPost", 0.085, 0.11, 1.05, (0, 0, 0.52), "WoodDark", segs=10)
    S.cyl("DummyTorso", 0.40, 0.33, 0.90, (0, 0, 1.12), "Snow", segs=14)
    S.cyl("TargetOuter", 0.36, 0.36, 0.05, (0, 0.39, 1.15), "DummyRed", rot=(RAD(90), 0, 0), segs=18)
    S.cyl("TargetInner", 0.25, 0.25, 0.05, (0, 0.42, 1.15), "Snow", rot=(RAD(90), 0, 0), segs=18)
    S.cyl("TargetBull", 0.13, 0.13, 0.05, (0, 0.45, 1.15), "DummyRed", rot=(RAD(90), 0, 0), segs=14)
    S.box("DummyArmBar", (1.50, 0.09, 0.09), (0, 0, 1.34), "DummyWood", bevel=0.02)
    S.sphere("DummyMittL", 0.10, (-0.75, 0, 1.36), "Snow", u=10, v=6)
    S.sphere("DummyMittR", 0.10, (0.75, 0, 1.36), "Snow", u=10, v=6)
    S.sphere("DummyHead", 0.25, (0, 0, 1.80), "Snow", u=14, v=8)
    S.cyl("DummyScarf", 0.25, 0.30, 0.12, (0, 0, 1.60), "DummyRed", segs=14)
    S.sphere("DummyEyeL", 0.04, (-0.09, 0.225, 1.86), "Coal", u=8, v=5)
    S.sphere("DummyEyeR", 0.04, (0.09, 0.225, 1.86), "Coal", u=8, v=5)
    S.cyl("DummyNose", 0.07, 0.005, 0.30, (0, 0.37, 1.80), "DummyCarrot", rot=(RAD(-90), 0, 0), segs=8)
    S.cyl("DummyHat", 0.23, 0.19, 0.18, (0, 0, 1.98), "DummyNavy", segs=14)
    S.cyl("DummyHatBrim", 0.34, 0.34, 0.045, (0, 0, 1.90), "DummyNavy", segs=16)
    S.sphere("DummyPom", 0.07, (0, 0, 2.06), "Snow", scale=(1.0, 1.0, 0.35), u=8, v=5)


def town_market_stall():
    S.box("StallCounter", (3.0, 1.5, 0.90), (0, 0.0, 0.45), "Wood", bevel=0.04)
    S.box("StallTop", (3.12, 1.64, 0.10), (0, 0, 0.95), "WoodDark", bevel=0.03)
    S.box("StallBack", (3.0, 0.14, 1.50), (0, -0.68, 1.65), "WoodDark", bevel=0.02)
    for px in (-1.42, 1.42):
        for py in (-0.62, 0.62):
            S.box("StallPost", (0.12, 0.12, 2.40), (px, py, 1.2), "WoodDark", bevel=0.02)
    for i in range(6):
        mat = "AwningA" if i % 2 == 0 else "AwningB"
        S.box("AwningStripe", (0.55, 2.10, 0.10), (-1.38 + i * 0.55, 0.28, 2.42), mat, rot=(RAD(-13), 0, 0), bevel=0.02)
    S.box("AwningSnow", (3.2, 1.15, 0.09), (0, 0.20, 2.56), "Snow", rot=(RAD(-13), 0, 0), bevel=0.03)
    for i in range(6):
        mat = "AwningA" if i % 2 == 0 else "AwningB"
        S.sphere("AwningScallop", 0.16, (-1.38 + i * 0.55, 1.30, 2.14), mat, scale=(1.0, 0.75, 0.55), u=8, v=5)
    S.box("GoodsA", (0.45, 0.45, 0.34), (-0.90, 0.25, 1.17), "Red", rot=(0, 0, RAD(12)), bevel=0.03)
    S.box("GoodsB", (0.38, 0.38, 0.28), (-0.35, 0.20, 1.14), "Blue", bevel=0.03)
    S.cyl("GoodsC", 0.12, 0.14, 0.30, (0.70, 0.15, 1.15), "Green", segs=10)
    S.box("GoodsD", (0.36, 0.36, 0.26), (0.10, 0.32, 1.13), "Gold", rot=(0, 0, RAD(-10)), bevel=0.03)
    S.cyl("LanternRod", 0.025, 0.025, 0.24, (0, 1.12, 2.06), "Iron", segs=6)
    S.sphere("StallLantern", 0.16, (0, 1.12, 1.86), "LanternGlow", scale=(0.9, 0.9, 1.1), u=12, v=6)


def town_district_medallion():
    S.cyl("MedallionDisc", 3.30, 3.30, 0.04, (0, 0, 0.02), "Medallion", segs=30)
    S.torus("MedallionRim", 3.30, 0.08, (0, 0, 0.035), "MedallionRim", major_segs=30, minor_segs=6)
    ring = S.torus("MedallionInner", 1.75, 0.05, (0, 0, 0.045), "MedallionRim", major_segs=24, minor_segs=5)
    _ = ring
    for i in range(8):
        a = i * math.pi / 4.0
        S.sphere("MedallionSnow", 0.22, (2.85 * math.cos(a), 2.85 * math.sin(a), 0.05), "Snow", scale=(1.2, 1.2, 0.18), u=8, v=4)


def town_district_ring():
    ring = S.torus("DistrictRing", 3.52, 0.16, (0, 0, 0.06), "MedallionRim", major_segs=30, minor_segs=6)
    ring.scale = (1.0, 1.0, 0.38)
    for i in range(4):
        a = i * math.pi / 2.0 + math.pi / 4.0
        S.sphere("RingStud", 0.18, (3.52 * math.cos(a), 3.52 * math.sin(a), 0.12), "Snow", scale=(1.1, 1.1, 0.5), u=8, v=5)


def town_banner_pole():
    S.box("PoleShaft", (0.24, 0.24, 4.10), (0, 0, 2.05), "WoodDark", bevel=0.03)
    S.box("PoleCross", (1.60, 0.12, 0.12), (0, 0, 3.96), "WoodDark", bevel=0.02)
    S.sphere("PoleCap", 0.18, (0, 0, 4.20), "Snow", scale=(1.2, 1.2, 0.60), u=10, v=5)
    for sx in (-1.0, 1.0):
        S.sphere("PoleFinial", 0.07, (sx * 0.80, 0, 3.96), "Gold", u=8, v=5)


def town_district_banner():
    S.box("BannerCloth", (1.25, 0.06, 0.88), (0, 0, 0.0), "BannerCloth", bevel=0.03)
    S.box("BannerTrimTop", (1.31, 0.09, 0.10), (0, 0, 0.40), "BannerEmblem", bevel=0.02)
    S.box("BannerTrimBottom", (1.31, 0.09, 0.08), (0, 0, -0.40), "BannerEmblem", bevel=0.02)
    for sx in (-1.0, 1.0):
        S.box("BannerRope", (0.05, 0.05, 0.18), (sx * 0.50, 0, 0.48), "Rope")
        S.box("BannerFringe", (0.07, 0.09, 0.16), (sx * 0.58, 0, -0.46), "BannerEmblem")
    S.cyl("BannerEmblem", 0.24, 0.24, 0.08, (0, 0.0, 0.02), "BannerEmblem", rot=(RAD(90), 0, 0), segs=16)
    S.sphere("BannerSnow", 0.10, (0.0, 0.0, 0.47), "Snow", scale=(5.6, 0.5, 0.32), u=10, v=5)


def town_frozen_pond():
    S.sphere("PondRim", 1.0, (0, 0, 0.0), "Snow", scale=(4.6, 2.9, 0.07), u=20, v=6)
    S.sphere("PondIce", 1.0, (0, 0, 0.025), "PondIce", scale=(3.9, 2.35, 0.075), u=20, v=6)
    S.sphere("PondShine", 1.0, (-0.4, 0.35, 0.07), "PondShine", scale=(1.5, 0.5, 0.03), u=12, v=4)


def town_snow_mound():
    S.ico("MoundA", 0.55, (0.0, 0.0, 0.10), "Snow", scale=(1.2, 1.0, 0.60), subdiv=2)
    S.ico("MoundB", 0.38, (0.35, 0.12, 0.12), "SnowShade", scale=(1.0, 0.95, 0.55), subdiv=1)
    S.ico("MoundC", 0.30, (-0.36, -0.08, 0.10), "Snow", scale=(1.0, 0.90, 0.50), subdiv=1)


def town_snowy_bush():
    S.ico("BushA", 0.42, (0, 0, 0.36), "Bush", scale=(1.15, 1.05, 0.90), subdiv=2)
    S.ico("BushB", 0.30, (0.34, 0.10, 0.28), "Bush", scale=(1.0, 0.95, 0.85), subdiv=1)
    S.ico("BushC", 0.30, (-0.32, -0.06, 0.28), "Bush", scale=(1.0, 0.95, 0.85), subdiv=1)
    S.ico("BushSnow", 0.40, (0, 0, 0.56), "Snow", scale=(1.05, 0.98, 0.42), subdiv=2)
    S.ico("BushSnowB", 0.22, (0.30, 0.08, 0.44), "Snow", scale=(1.0, 0.95, 0.40), subdiv=1)


PROPS = [
    ("town_cover_snowbank", town_cover_snowbank, "floor"),
    ("town_cover_car", town_cover_car, "floor"),
    ("town_car_wheel", town_car_wheel, "raw"),
    ("town_cover_bin", town_cover_bin, "floor"),
    ("town_cover_bench", town_cover_bench, "floor"),
    ("town_cover_fort", town_cover_fort, "floor"),
    ("town_cover_gift", town_cover_gift, "floor"),
    ("town_car_body", _car_base, "raw"),
    ("town_house_a", town_house_a, "raw_floor"),
    ("town_house_b", town_house_b, "raw_floor"),
    ("town_house_c", town_house_c, "raw_floor"),
    ("town_save_house_shell", town_save_house_shell, "raw_floor"),
    ("town_save_house_roof", town_save_house_roof, "raw"),
    ("town_save_house_snow", town_save_house_snow, "raw"),
    ("town_save_house_chimney", town_save_house_chimney, "raw"),
    ("town_bed", town_bed, "floor"),
    ("town_boss_podium", town_boss_podium, "floor"),
    ("town_boss_candy_pole", town_boss_candy_pole, "floor"),
    ("town_training_dummy", town_training_dummy, "floor"),
    ("town_market_stall", town_market_stall, "floor"),
    ("town_district_medallion", town_district_medallion, "floor"),
    ("town_district_ring", town_district_ring, "floor"),
    ("town_banner_pole", town_banner_pole, "floor"),
    ("town_district_banner", town_district_banner, "raw_center"),
    ("town_frozen_pond", town_frozen_pond, "floor"),
    ("town_snow_mound", town_snow_mound, "floor"),
    ("town_snowy_bush", town_snowy_bush, "floor"),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    built = 0
    for prop_id, builder, mode in PROPS:
        _reset()
        builder()
        if mode == "raw":
            finalize_raw(prop_id)
        elif mode == "raw_floor":
            finalize_raw(prop_id, floor=True)
        elif mode == "raw_center":
            finalize_raw(prop_id, center_xy=True, center_z=True)
        else:
            S.finalize(prop_id)
        built += 1
    print("TOWN_PROPS_DONE", built)


if __name__ == "__main__":
    main()
