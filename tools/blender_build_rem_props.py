"""Build the last remaining code-built props as solid-colour GLBs.

Run headless (factory startup keeps the noisy user add-ons out of the log):
    /home/f1dg3t/.local/bin/blender --factory-startup --background \
        --python tools/blender_build_rem_props.py

Conventions are shared with tools/blender_build_mall_props.py (whose Kit and
palette are reused):
  * 1 unit = 1 m, up = +Z in Blender (+Y in Godot).
  * Footprint centre at the origin, lowest vertex z = 0.
  * Front faces Blender +Y, which glTF exports to Godot -Z.
  * One joined mesh object per GLB, named exactly like the file.
  * Solid-colour Principled BSDF materials only (no image textures).
  * Deterministic: fixed geometry, no unseeded randomness.

New models:
  rem_trashcan        knock-over metal trash can (body, ribs, lid, handle,
                      snow dusting on the lid), ~0.92 wide and 0.95 tall.
  rem_cardboard_box   knock-over cardboard box (body, tape cross, two open
                      flaps, shipping label, snow dusting), ~0.84 wide/deep
                      and 0.64 tall.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import blender_build_mall_props as base  # noqa: E402

Kit = base.Kit
R = base.R
OUT_DIR = base.OUT_DIR


def build_rem_trashcan(k):
    steel = k.mat("steel")
    stone_dark = k.mat("stone_dark")
    slate = k.mat("slate")
    charcoal = k.mat("charcoal")
    iron = k.mat("iron")
    white = k.mat("white")
    # Small rubber feet (bottom at z = 0).
    for i in range(4):
        ang = R(45.0 + float(i) * 90.0)
        k.cyl(charcoal, 0.07, 0.07, 0.06, (0.29 * base.math.cos(ang), 0.29 * base.math.sin(ang), 0.03), segs=8)
    # Tapered steel body: 0.06 .. 0.86.
    k.cyl(steel, 0.35, 0.40, 0.80, (0.0, 0.0, 0.46), segs=14)
    # Bottom and top rolled bands / ribs.
    k.cyl(stone_dark, 0.365, 0.365, 0.07, (0.0, 0.0, 0.13), segs=14)
    k.cyl(stone_dark, 0.405, 0.425, 0.07, (0.0, 0.0, 0.70), segs=14)
    k.cyl(slate, 0.425, 0.435, 0.06, (0.0, 0.0, 0.835), segs=14)
    # Vertical pressed ribs around the body.
    for i in range(8):
        ang = float(i) * (base.math.tau / 8.0)
        cx = base.math.cos(ang) * 0.385
        cy = base.math.sin(ang) * 0.385
        k.box(stone_dark, (0.055, 0.05, 0.60), (cx, cy, 0.46), rot=(0.0, 0.0, ang - base.math.pi * 0.5))
    # Lid: rim 0.84 .. 0.92 and a domed cap.
    k.cyl(stone_dark, 0.445, 0.465, 0.05, (0.0, 0.0, 0.865), segs=14)
    k.cyl(slate, 0.465, 0.40, 0.05, (0.0, 0.0, 0.915), segs=14)
    # Lid handle: two posts and a bar (top at z = 0.95).
    for sx in (-1.0, 1.0):
        k.box(iron, (0.045, 0.07, 0.045), (sx * 0.15, 0.0, 0.9275))
    k.box(iron, (0.36, 0.075, 0.05), (0.0, 0.0, 0.925))
    # Snow dusting lumps on the lid (top stays at z = 0.95).
    k.sphere(white, 0.11, (-0.18, 0.15, 0.915), scale=(1.5, 1.1, 0.32), segs=10, rings=5)
    k.sphere(white, 0.09, (0.14, -0.18, 0.915), scale=(1.4, 1.2, 0.30), segs=10, rings=5)
    k.sphere(white, 0.07, (0.20, 0.16, 0.915), scale=(1.3, 1.0, 0.28), segs=10, rings=5)


def build_rem_cardboard_box(k):
    oak = k.mat("oak")
    walnut = k.mat("walnut")
    cream = k.mat("cream")
    white = k.mat("white")
    red = k.mat("red")
    # Main cardboard body: 0.80 x 0.80 footprint, 0 .. 0.56.
    k.box(oak, (0.80, 0.80, 0.56), (0.0, 0.0, 0.28))
    # Folded top rim and slightly darker inner opening.
    k.box(cream, (0.82, 0.82, 0.035), (0.0, 0.0, 0.562))
    k.box(walnut, (0.70, 0.70, 0.02), (0.0, 0.0, 0.582))
    # Tape cross across the top (cream packing tape).
    k.box(cream, (0.82, 0.17, 0.045), (0.0, 0.0, 0.578))
    k.box(cream, (0.17, 0.82, 0.05), (0.0, 0.0, 0.575))
    # Two open flaps hinged along the left/right top edges, tilted up.
    k.box(oak, (0.22, 0.78, 0.045), (-0.40, 0.0, 0.58), rot=(0.0, R(20.0), 0.0))
    k.box(oak, (0.22, 0.78, 0.045), (0.40, 0.0, 0.58), rot=(0.0, R(-18.0), 0.0))
    # Second pair of shorter flaps at the front and back edges.
    k.box(oak, (0.76, 0.22, 0.045), (0.0, 0.37, 0.58), rot=(R(22.0), 0.0, 0.0))
    k.box(oak, (0.76, 0.22, 0.045), (0.0, -0.37, 0.58), rot=(R(-20.0), 0.0, 0.0))
    # Shipping label on the front face (+Y) and a red tape strip on the side.
    k.box(white, (0.26, 0.02, 0.17), (0.18, 0.405, 0.36))
    k.box(red, (0.16, 0.022, 0.03), (0.18, 0.406, 0.39))
    k.box(walnut, (0.14, 0.022, 0.015), (0.18, 0.406, 0.345))
    k.box(red, (0.022, 0.10, 0.56), (-0.405, 0.0, 0.28))
    # Corner wear strips.
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            k.box(walnut, (0.06, 0.06, 0.10), (sx * 0.375, sy * 0.375, 0.05))
    # Snow dusting on the top edges and corners (top stays at z = 0.64).
    k.sphere(white, 0.10, (-0.24, 0.24, 0.598), scale=(1.4, 1.2, 0.30), segs=10, rings=5)
    k.sphere(white, 0.08, (0.26, -0.22, 0.60), scale=(1.3, 1.4, 0.30), segs=10, rings=5)
    k.sphere(white, 0.06, (0.0, 0.28, 0.61), scale=(1.6, 0.9, 0.26), segs=10, rings=5)


PROPS = [
    ("rem_trashcan", build_rem_trashcan),
    ("rem_cardboard_box", build_rem_cardboard_box),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for obj in list(base.bpy.data.objects):
        base.bpy.data.objects.remove(obj, do_unlink=True)
    for name, builder in PROPS:
        kit = Kit(name)
        builder(kit)
        kit.finish(ceiling=False)
    print("REM_PROPS_DONE %d" % len(PROPS))


if __name__ == "__main__":
    main()
