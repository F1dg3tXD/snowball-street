"""Build the Snowball Street modular city building kit as GLB models.

Run headless:
    /home/f1dg3t/.local/bin/blender --factory-startup --background \
        --python tools/blender_build_city_kit.py

The kit fills the empty block slots of the generated neighborhood with
rowhouses, shops and apartment blocks. Every piece snaps to a 4 m wide,
3 m tall wall module grid (roofs match a 4 m x 4 m footprint and roofs with a
single scale) so a whole building is assembled from a handful of glue pieces
in scripts/city_blocks.gd.

Conventions match tools/blender_build_street_props.py:
  * 1 unit = 1 m, up = +Z in Blender (+Y in Godot).
  * Front faces Blender +Y (Godot -Z).
  * Wall / wall-mounted pieces keep their base centre at the wall line.
  * Solid-colour BSDF materials; CityWall, CityTrim, CityAwning, CitySign and
    CityGlass are recoloured at runtime by surface overrides.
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

EXTRA_PALETTE = {
    "CityWall": ("#d8c7b6", 0.88, 0.0, None, 0.0),
    "CityTrim": ("#fff7ed", 0.82, 0.0, None, 0.0),
    "CityBrick": ("#a86551", 0.90, 0.0, None, 0.0),
    "CityGlass": ("#25344d", 0.16, 0.15, None, 0.0),
    "CityDoor": ("#6b4226", 0.72, 0.0, None, 0.0),
    "CityRoof": ("#4d5666", 0.82, 0.0, None, 0.0),
    "CityAwning": ("#c1121f", 0.65, 0.0, None, 0.0),
    "CitySign": ("#ffd166", 0.42, 0.0, "#ffd166", 0.9),
    "CityMetal": ("#334155", 0.45, 0.65, None, 0.0),
}
S.PALETTE.update(EXTRA_PALETTE)
S.TRI_BUDGET.update({
    "city_wall": 1800,
    "city_wall_plain": 900,
    "city_shopfront": 4000,
    "city_door": 3500,
    "city_roof_flat": 1400,
    "city_roof_gable": 2400,
    "city_chimney": 1200,
    "city_balcony": 2600,
})

W = 4.0
H = 3.0
D = 0.42   # wall thickness (Godot Z after export)
FRONT = 0.21


def _floor():
    """Floor-level and top cornice bands common to every wall module."""
    S.box("WallLowerBand", (W, 0.48, 0.34), (0, 0, 0.17), "CityTrim", bevel=0.02)
    S.box("WallTopBand", (W + 0.06, 0.50, 0.16), (0, 0, H - 0.08), "CityTrim", bevel=0.025)


def _window(cx=0.0, width=1.32, height=1.36, wz=1.68, bars=True, shutters=False):
    """Recessed sash window on the +Y face (Godot front)."""
    y = FRONT
    S.box("WinFrame", (width + 0.24, 0.09, height + 0.24), (cx, y + 0.01, wz), "CityTrim", bevel=0.02)
    S.box("WinGlass", (width, 0.07, height), (cx, y + 0.045, wz), "CityGlass")
    if bars:
        S.box("WinBarV", (0.07, 0.08, height), (cx, y + 0.08, wz), "CityTrim")
        S.box("WinBarH", (width, 0.08, 0.07), (cx, y + 0.08, wz), "CityTrim")
    S.box("WinSill", (width + 0.38, 0.28, 0.10), (cx, y + 0.13, wz - height * 0.5 - 0.12), "CityTrim", bevel=0.015)
    S.box("WinSillSnow", (width + 0.24, 0.22, 0.07), (cx, y + 0.16, wz - height * 0.5 - 0.05), "Snow", bevel=0.02)
    S.box("WinLintel", (width + 0.34, 0.24, 0.11), (cx, y + 0.10, wz + height * 0.5 + 0.14), "CityTrim", bevel=0.015)
    if shutters:
        for s in (-1.0, 1.0):
            S.box("Shutter", (0.26, 0.07, height), (cx + s * (width * 0.5 + 0.27), y + 0.05, wz), "CityAwning", bevel=0.015)


def city_wall():
    S.box("Wall", (W - 0.02, D - 0.06, H - 0.06), (0, 0, (H - 0.06) * 0.5 + 0.02), "CityWall", bevel=0.02)
    _floor()
    _window(0.0, 1.32, 1.36, 1.68)
    # Brick corner quoins give the blocky wall modules a readable seam.
    for sx in (-1.0, 1.0):
        for z in (0.78, 1.62, 2.46):
            S.box("Quoin", (0.22, D + 0.02, 0.34), (sx * (W * 0.5 - 0.11), 0.02, z), "CityBrick", bevel=0.015)


def city_wall_plain():
    S.box("Wall", (W - 0.02, D - 0.06, H - 0.06), (0, 0, (H - 0.06) * 0.5 + 0.02), "CityWall", bevel=0.02)
    _floor()
    for z in (0.86, 1.22):
        S.box("VentSlat", (0.9, 0.08, 0.07), (0.0, FRONT - 0.01, z), "CityMetal", bevel=0.01)
    for sx in (-1.0, 1.0):
        for z in (0.78, 1.62, 2.46):
            S.box("Quoin", (0.22, D + 0.02, 0.34), (sx * (W * 0.5 - 0.11), 0.02, z), "CityBrick", bevel=0.015)


def city_shopfront():
    """Ground-floor retail module: display window, door, striped awning, sign band."""
    S.box("Wall", (W - 0.02, D - 0.06, H - 0.06), (0, 0, (H - 0.06) * 0.5 + 0.02), "CityWall", bevel=0.02)
    _floor()
    y = FRONT
    # Display window (right two thirds) and a recessed shop door (left third).
    wx = 0.62
    ww = 2.42
    wh = 1.62
    wz = 1.24
    S.box("ShopWinFrame", (ww + 0.22, 0.10, wh + 0.22), (wx, y + 0.02, wz), "CityTrim", bevel=0.02)
    S.box("ShopWinGlass", (ww, 0.08, wh), (wx, y + 0.06, wz), "CityGlass")
    for ox in (-ww * 0.33, 0.0, ww * 0.33):
        S.box("ShopWinBarV", (0.075, 0.09, wh), (wx + ox, y + 0.10, wz), "CityTrim")
    S.box("ShopWinBarH", (ww, 0.09, 0.07), (wx, y + 0.10, wz + 0.15), "CityTrim")
    S.box("ShopWinTop", (ww + 0.3, 0.22, 0.12), (wx, y + 0.10, wz + wh * 0.5 + 0.13), "CityTrim", bevel=0.015)
    S.box("ShopWinSill", (ww + 0.3, 0.30, 0.16), (wx, y + 0.14, wz - wh * 0.5 - 0.10), "CityTrim", bevel=0.02)
    # Shop door on the left.
    dx = -1.42
    S.box("ShopDoorFrame", (1.06, 0.12, 2.28), (dx, y + 0.02, 1.14), "CityTrim", bevel=0.02)
    S.box("ShopDoor", (0.88, 0.10, 2.12), (dx, y + 0.07, 1.08), "CityDoor", bevel=0.02)
    S.box("ShopDoorGlass", (0.58, 0.07, 1.25), (dx, y + 0.11, 1.50), "CityGlass")
    S.box("ShopDoorHandle", (0.06, 0.10, 0.30), (dx + 0.34, y + 0.14, 1.06), "CityMetal")
    S.box("ShopStep", (1.34, 0.62, 0.12), (dx, 0.34, 0.06), "CityTrim", bevel=0.02)
    S.box("ShopStepSnow", (1.24, 0.44, 0.05), (dx, 0.44, 0.135), "Snow", bevel=0.015)
    # Striped awning sloping out over the display window.
    aw_x = wx
    aw_w = ww + 0.38
    stripes = 6
    sw = aw_w / float(stripes)
    for i in range(stripes):
        mat = "CityAwning" if i % 2 == 0 else "CityTrim"
        S.box("AwningStripe", (sw - 0.015, 0.86, 0.09), (aw_x - aw_w * 0.5 + sw * (i + 0.5), 0.60, 2.12), mat, rot=(RAD(-24), 0, 0), bevel=0.01)
    S.box("AwningSnow", (aw_w - 0.16, 0.52, 0.06), (aw_x - 0.08, 0.64, 2.235), "Snow", rot=(RAD(-24), 0, 0), bevel=0.02)
    for i in range(stripes):
        mat = "CityAwning" if i % 2 == 0 else "CityTrim"
        S.box("AwningValance", (sw - 0.02, 0.07, 0.26), (aw_x - aw_w * 0.5 + sw * (i + 0.5), 0.99, 1.96), mat, bevel=0.01)
    # Glowing sign band above the awning.
    S.box("SignBoard", (2.86, 0.12, 0.44), (aw_x, y + 0.05, 2.66), "CityMetal", bevel=0.02)
    S.box("SignFace", (2.66, 0.07, 0.32), (aw_x, y + 0.12, 2.66), "CitySign", bevel=0.015)
    # Small wall lantern beside the door.
    S.box("LanternBracket", (0.10, 0.26, 0.08), (dx + 0.78, y + 0.16, 2.16), "CityMetal")
    S.box("LanternGlass", (0.20, 0.22, 0.24), (dx + 0.78, y + 0.34, 2.05), "CitySign", bevel=0.02)
    S.box("LanternCap", (0.26, 0.28, 0.06), (dx + 0.78, y + 0.34, 2.20), "CityMetal")


def city_door():
    """Residential entrance module: stoop, panelled door, canopy and transom."""
    S.box("Wall", (W - 0.02, D - 0.06, H - 0.06), (0, 0, (H - 0.06) * 0.5 + 0.02), "CityWall", bevel=0.02)
    _floor()
    y = FRONT
    # Entry door with frame and transom window.
    S.box("DoorFrame", (1.42, 0.13, 2.32), (0.0, y + 0.02, 1.16), "CityTrim", bevel=0.025)
    S.box("DoorPanel", (1.14, 0.10, 2.06), (0.0, y + 0.07, 1.03), "CityDoor", bevel=0.02)
    S.box("DoorInset", (0.84, 0.06, 0.78), (0.0, y + 0.12, 1.46), "CityDoor", bevel=0.03)
    S.box("DoorInsetLow", (0.84, 0.06, 0.62), (0.0, y + 0.12, 0.46), "CityDoor", bevel=0.03)
    S.box("DoorGlass", (0.84, 0.07, 0.34), (0.0, y + 0.12, 2.12), "CityGlass")
    S.box("DoorTrim", (0.06, 0.09, 0.34), (0.0, y + 0.14, 2.12), "CityTrim")
    S.box("DoorKnob", (0.09, 0.10, 0.09), (0.36, y + 0.14, 1.06), "CityMetal", bevel=0.02)
    S.box("DoorStepTop", (1.78, 0.78, 0.14), (0.0, 0.42, 0.07), "CityTrim", bevel=0.02)
    S.box("DoorStepLow", (2.06, 1.14, 0.12), (0.0, 0.60, 0.06), "CityTrim", bevel=0.02)
    S.box("DoorStepSnow", (1.60, 0.42, 0.05), (0.0, 0.54, 0.155), "Snow", bevel=0.02)
    # Canopy over the door.
    S.box("DoorCanopy", (2.10, 0.90, 0.11), (0.0, 0.46, 2.60), "CityTrim", rot=(RAD(-10), 0, 0), bevel=0.02)
    S.box("DoorCanopySnow", (1.96, 0.66, 0.07), (0.0, 0.46, 2.695), "Snow", rot=(RAD(-10), 0, 0), bevel=0.025)
    for sx in (-1.0, 1.0):
        S.box("CanopyBracket", (0.09, 0.62, 0.09), (sx * 0.92, 0.30, 2.45), "CityMetal")
        _window(sx * 1.34, 0.66, 1.26, 1.72, bars=True, shutters=False)
    # Small door lamp.
    S.box("DoorLampArm", (0.08, 0.24, 0.07), (0.94, y + 0.14, 2.25), "CityMetal")
    S.box("DoorLampGlass", (0.20, 0.20, 0.22), (0.94, y + 0.30, 2.14), "CitySign", bevel=0.02)


def city_roof_flat():
    """Flat roof cap on a 4 m x 4 m footprint; scaled in X/Z per building."""
    S.box("FlatDeck", (W, 4.0, 0.12), (0, 0, 0.06), "CityRoof")
    # Parapet rim around the outside.
    for sy in (-1.0, 1.0):
        S.box("ParapetFrontBack", (W, 0.20, 0.46), (0, sy * 1.90, 0.23), "CityTrim", bevel=0.02)
    for sx in (-1.0, 1.0):
        S.box("ParapetSide", (0.20, 3.62, 0.46), (sx * 1.90, 0, 0.23), "CityTrim", bevel=0.02)
    # Snow blanket inside the parapet.
    S.box("RoofSnow", (3.64, 3.64, 0.18), (0, 0, 0.29), "Snow", bevel=0.06)
    for i, (tx, ty) in enumerate(((-1.0, -1.05), (0.78, 0.92), (-0.35, 1.12), (1.05, -0.72))):
        S.sphere("RoofSnowDrift", 0.42, (tx, ty, 0.42), "Snow", scale=(1.5, 1.2, 0.25), u=10, v=5)
    # Roof hatch.
    S.box("RoofHatch", (0.86, 0.86, 0.24), (0.9, -0.9, 0.47), "CityMetal", bevel=0.03)
    S.box("RoofHatchSnow", (0.80, 0.80, 0.08), (0.9, -0.9, 0.62), "Snow", bevel=0.04)


def city_roof_gable():
    """Pitched roof on a 4 m wide, 8 m deep footprint; ridge runs along X."""
    angle = math.atan2(1.9, 4.0)
    slope_len = math.sqrt(16.0 + 1.9 * 1.9)
    for side in (1.0, -1.0):
        rot = RAD(-1) * side * angle if False else (-angle if side > 0.0 else angle)
        cy = side * 2.0
        cz = 0.95
        S.box("GableSlope", (W + 0.06, slope_len + 0.10, 0.16), (0, cy, cz), "CityRoof", rot=(rot, 0, 0), bevel=0.02)
        # Snow blanket resting on the slope.
        ny = math.sin(angle) * side
        nz = math.cos(angle)
        S.box("GableSnow", (W - 0.04, slope_len - 0.18, 0.11), (0, cy + ny * 0.12, cz + nz * 0.12), "Snow", rot=(rot, 0, 0), bevel=0.04)
    # Ridge cap and snow.
    S.box("GableRidge", (W + 0.10, 0.30, 0.16), (0, 0, 1.92), "CityTrim", bevel=0.02)
    S.box("GableRidgeSnow", (W - 0.06, 0.38, 0.10), (0, 0, 2.03), "Snow", bevel=0.04)
    # Triangular gable ends closing the side walls.
    pts = [(-4.0, 0.08), (4.0, 0.08), (0.0, 1.86)]
    for sx in (-1.0, 1.0):
        S.poly_xz("GableEnd", pts, 0.18, (sx * 1.90, 0.0, 0.0), "CityWall", rot=(0, 0, RAD(90)))


def city_chimney():
    S.box("ChimneyBody", (0.72, 0.72, 1.56), (0, 0, 0.78), "CityBrick", bevel=0.025)
    S.box("ChimneyBand", (0.86, 0.86, 0.14), (0, 0, 1.32), "CityBrick", bevel=0.02)
    S.box("ChimneyCap", (0.96, 0.96, 0.14), (0, 0, 1.62), "CityTrim", bevel=0.025)
    S.cyl("ChimneyPot", 0.21, 0.18, 0.26, (0, 0, 1.81), "CityMetal", segs=12)
    S.sphere("ChimneySnow", 0.42, (0.02, 0.0, 1.70), "Snow", scale=(1.05, 1.05, 0.30), u=12, v=5)


def city_balcony():
    """Balcony mounted on a wall face; extends toward Blender +Y (Godot -Z)."""
    for sx in (-1.24, 1.24):
        S.box("BalconyBracket", (0.16, 0.92, 0.14), (sx, 0.50, 0.24), "CityMetal", bevel=0.02)
    S.box("BalconySlab", (2.74, 0.94, 0.15), (0, 0.51, 0.42), "CityTrim", bevel=0.025)
    S.box("BalconySnow", (2.56, 0.80, 0.07), (0, 0.50, 0.52), "Snow", bevel=0.03)
    # Railings: front rail, two side rails and vertical posts.
    S.box("RailTopFront", (2.74, 0.09, 0.09), (0, 0.94, 1.02), "CityMetal", bevel=0.015)
    S.box("RailSnowFront", (2.60, 0.11, 0.07), (0, 0.94, 1.09), "Snow", bevel=0.025)
    S.box("RailMidFront", (2.64, 0.05, 0.05), (0, 0.94, 0.70), "CityMetal")
    for sx in (-1.0, 1.0):
        S.box("RailTopSide", (0.09, 0.86, 0.09), (sx * 1.32, 0.50, 1.02), "CityMetal", bevel=0.015)
        S.box("RailSnowSide", (0.11, 0.80, 0.07), (sx * 1.32, 0.50, 1.09), "Snow", bevel=0.025)
        S.box("RailMidSide", (0.05, 0.84, 0.05), (sx * 1.32, 0.50, 0.70), "CityMetal")
        S.box("RailPostWide", (0.075, 0.075, 0.92), (sx * 1.32, 0.06, 0.52), "CityMetal")
    for px in (-0.86, -0.43, 0.0, 0.43, 0.86):
        S.box("RailPost", (0.065, 0.065, 0.92), (px, 0.94, 0.52), "CityMetal")
    # A potted pine on the balcony.
    S.cyl("BalconyPot", 0.19, 0.15, 0.34, (-0.82, 0.52, 0.68), "CityBrick", segs=10)
    S.sphere("BalconyPotSnow", 0.20, (-0.82, 0.52, 0.86), "Snow", scale=(1.1, 1.1, 0.3), u=8, v=4)
    S.cyl("BalconyPotTree", 0.05, 0.02, 0.36, (-0.82, 0.52, 1.0), "Pine", segs=6)


PROPS = [
    ("city_wall", city_wall),
    ("city_wall_plain", city_wall_plain),
    ("city_shopfront", city_shopfront),
    ("city_door", city_door),
    ("city_roof_flat", city_roof_flat),
    ("city_roof_gable", city_roof_gable),
    ("city_chimney", city_chimney),
    ("city_balcony", city_balcony),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    built = 0
    for prop_id, builder in PROPS:
        S.reset_scene()
        builder()
        S.finalize(prop_id)
        built += 1
    print("CITY_KIT_DONE", built)


if __name__ == "__main__":
    main()
