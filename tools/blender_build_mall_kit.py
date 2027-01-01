"""Build the Snowball Mall architecture / storefront kit as solid-colour GLBs.

Run headless (factory startup keeps the noisy user add-ons out of the log):
    /home/f1dg3t/.local/bin/blender --factory-startup --background \
        --python tools/blender_build_mall_kit.py

Conventions are shared with tools/blender_build_mall_props.py (whose Kit and
palette are reused):
  * 1 unit = 1 m, up = +Z in Blender (+Y in Godot).
  * Footprint centre at the origin, lowest vertex z = 0.
  * Front faces Blender +Y, which glTF exports to Godot -Z.
  * One joined mesh object per GLB, named exactly like the file.
  * Solid-colour Principled BSDF materials only (no image textures).
  * Deterministic: fixed geometry, no unseeded randomness.

New models:
  mall_facade_a/b/c/d  5.6 x 4.2 m storefront bay shells (front -Z / Blender +Y)
                       with a real clear doorway at local x = +1.65 (clear
                       opening x = 0.795..2.505, y = 0..3.0), display window,
                       striped awning, blank sign fascia (z 3.20..3.92) and
                       cornice. The wall plane is Godot z = 0 / Blender y = 0.
  mall_welcome_mat     5.0 x 0.035 x 2.6 entrance mat.
  shop_checkout_counter, shop_clerk, shop_window_frame, shop_awning,
  boss_candy_pillar, boss_candy_cane, mall_directory_board,
  mall_lobby_bench
"""
import math
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import blender_build_mall_props as base  # noqa: E402

Kit = base.Kit
R = base.R
OUT_DIR = base.OUT_DIR

# Exact clear doorway of every mall_facade_* model (Godot local space:
# x = width, y = height, z = depth; the wall plane is z = 0 and the facade
# extends toward -Z). Colliders must leave this box open.
FACADE_DOOR_X0 = 0.795
FACADE_DOOR_X1 = 2.505
FACADE_DOOR_TOP = 3.005
FACADE_SIGN_Z0 = 3.20
FACADE_SIGN_Z1 = 3.92


# -- Storefront facade kit ----------------------------------------------------

FACADE_VARIANTS = {
    "a": {"wall": "red", "wall_dark": "red_dark", "trim": "cream", "accent": "gold",
          "stripe": "red", "stripe2": "cream", "sign": "red_dark", "goods": ("gold", "teal", "cream")},
    "b": {"wall": "teal", "wall_dark": "slate", "trim": "cream", "accent": "gold",
          "stripe": "teal", "stripe2": "cream", "sign": "slate", "goods": ("red", "gold", "white")},
    "c": {"wall": "blue", "wall_dark": "navy", "trim": "white", "accent": "gold",
          "stripe": "blue", "stripe2": "white", "sign": "navy", "goods": ("gold", "pink", "white")},
    "d": {"wall": "purple", "wall_dark": "purple_dark", "trim": "pink", "accent": "gold",
          "stripe": "purple", "stripe2": "pink", "sign": "purple_dark", "goods": ("pink", "gold", "teal")},
}


def build_facade(k, v):
    wall = k.mat(v["wall"])
    wall_dark = k.mat(v["wall_dark"])
    trim = k.mat(v["trim"])
    accent = k.mat(v["accent"])
    stripe = k.mat(v["stripe"])
    stripe2 = k.mat(v["stripe2"])
    sign_bg = k.mat(v["sign"])
    charcoal = k.mat("charcoal")
    glass = k.mat("glass")
    steel = k.mat("steel")
    white = k.mat("white")

    wall_t = 0.30
    # ---- Main wall panels (leaving the doorway x 0.795..2.505, y 0..3.005
    #      and the display-window recess x -2.46..0.36, z 0.74..2.46 open). ----
    # Left side of the bay, below the window.
    k.box(wall, (3.595, wall_t, 0.74), (-1.0025, wall_t * 0.5, 0.37))
    # Left side, above the window.
    k.box(wall, (3.595, wall_t, 1.74), (-1.0025, wall_t * 0.5, 3.33))
    # Left of the window.
    k.box(wall, (0.34, wall_t, 1.72), (-2.63, wall_t * 0.5, 1.60))
    # Pillar between the window and the door jamb.
    k.box(wall, (0.435, wall_t, 1.72), (0.5775, wall_t * 0.5, 1.60))
    # Wall above the door header (below the fascia).
    k.box(wall, (1.71, wall_t, 1.02), (1.65, wall_t * 0.5, 3.69))
    # Right of the doorway (x >= 2.505).
    k.box(wall, (0.295, wall_t, 4.20), (2.6525, wall_t * 0.5, 2.10))

    # ---- Plinth / base trim -------------------------------------------------
    k.box(wall_dark, (3.42, 0.10, 0.34), (-1.09, wall_t + 0.05, 0.17))
    k.box(wall_dark, (0.14, 0.10, 0.34), (2.73, wall_t + 0.05, 0.17))
    k.box(trim, (3.46, 0.06, 0.045), (-1.09, wall_t + 0.06, 0.36))
    # Corner pilasters.
    for x in (-2.73, 2.73):
        k.box(trim, (0.14, 0.08, 3.60), (x, wall_t + 0.04, 2.14))
        k.box(accent, (0.16, 0.10, 0.10), (x, wall_t + 0.05, 3.88))
        k.box(accent, (0.16, 0.10, 0.08), (x, wall_t + 0.05, 0.42))

    # ---- Display window (left of the door) ---------------------------------
    wx0, wx1 = -2.46, 0.36
    wz0, wz1 = 0.74, 2.46
    # Dark recessed back and side cheeks.
    k.box(charcoal, (wx1 - wx0, 0.05, wz1 - wz0), ((wx0 + wx1) * 0.5, 0.025, (wz0 + wz1) * 0.5))
    # Display sill / shelf (open display strip at the bottom of the window).
    k.box(trim, (wx1 - wx0, 0.24, 0.07), ((wx0 + wx1) * 0.5, 0.15, wz0 + 0.035))
    # Glass pane above the open display strip.
    k.box(glass, (wx1 - wx0, 0.035, 1.42), ((wx0 + wx1) * 0.5, 0.235, 1.75))
    # Window outer frame (trim) around the whole opening.
    k.box(trim, (0.10, 0.12, 1.84), (wx0 - 0.05, wall_t + 0.02, 1.60))
    k.box(trim, (0.10, 0.12, 1.84), (wx1 + 0.05, wall_t + 0.02, 1.60))
    k.box(trim, (wx1 - wx0 + 0.24, 0.16, 0.10), ((wx0 + wx1) * 0.5, wall_t + 0.04, wz0 - 0.04))
    k.box(trim, (wx1 - wx0 + 0.20, 0.12, 0.10), ((wx0 + wx1) * 0.5, wall_t + 0.02, wz1 + 0.05))
    # Mullions over the glass (front of the pane) and the display rail.
    k.box(accent, (wx1 - wx0, 0.055, 0.07), ((wx0 + wx1) * 0.5, 0.275, 1.04))
    k.box(accent, (wx1 - wx0, 0.055, 0.055), ((wx0 + wx1) * 0.5, 0.275, 2.40))
    for mx in (-1.42, -0.60):
        k.box(accent, (0.055, 0.055, 1.36), (mx, 0.275, 1.72))
    k.box(accent, (wx1 - wx0, 0.05, 0.05), ((wx0 + wx1) * 0.5, 0.275, 1.88))
    # Goods on the open display strip (kept behind the glass plane, y <= 0.26).
    g0, g1, g2 = (k.mat(g) for g in v["goods"])
    k.box(trim, (0.42, 0.16, 0.06), (-1.86, 0.15, wz0 + 0.10))
    k.box(g0, (0.24, 0.15, 0.16), (-1.86, 0.15, wz0 + 0.21))
    k.box(g1, (0.26, 0.16, 0.035), (-1.86, 0.15, wz0 + 0.185))
    k.box(g1, (0.05, 0.17, 0.18), (-1.86, 0.15, wz0 + 0.21))
    k.sphere(g0, 0.095, (-1.20, 0.15, wz0 + 0.16), scale=(1.0, 0.8, 1.0), segs=10, rings=5)
    k.cyl(g2, 0.065, 0.085, 0.22, (-0.62, 0.15, wz0 + 0.115), segs=10)
    k.cyl(accent, 0.07, 0.07, 0.035, (-0.62, 0.15, wz0 + 0.235), segs=10)
    k.box(wall_dark, (0.30, 0.18, 0.14), (-0.08, 0.14, wz0 + 0.145))
    k.box(g1, (0.20, 0.02, 0.14), (0.08, 0.16, wz0 + 0.145), rot=(0, 0, R(14)))

    # ---- Striped scalloped awning over the window ---------------------------
    n_stripes = 6
    sw = 3.06 / n_stripes
    for i in range(n_stripes):
        cx = -2.60 + (i + 0.5) * sw
        m = stripe if i % 2 == 0 else stripe2
        # Sloped panel: wall mount (y 0.32, z 2.96) down to front (y 0.64, z 2.64).
        k.box(m, (sw - 0.012, 0.46, 0.055), (cx, 0.48, 2.80), rot=(R(-45), 0, 0))
        # Scalloped valance hanging from the front edge.
        k.sphere(m, 0.125, (cx, 0.665, 2.605), scale=(1.0, 0.38, 0.86), segs=10, rings=5)
    # Awning arms and front rail.
    k.box(steel, (3.12, 0.045, 0.045), (-1.07, 0.665, 2.68))
    for ax in (-2.56, 0.42):
        k.box(steel, (0.045, 0.045, 0.62), (ax, 0.36, 2.60), rot=(R(-18), 0, 0))
    # Small snow cap along the wall side of the awning.
    k.box(white, (3.02, 0.07, 0.05), (-1.07, 0.345, 2.945))

    # ---- Blank sign fascia band (game adds the Label3D store name here) -----
    k.box(sign_bg, (5.40, 0.12, 0.72), (0.0, 0.36, 3.56))
    k.box(accent, (5.48, 0.15, 0.065), (0.0, 0.375, 3.168))
    k.box(accent, (5.48, 0.15, 0.065), (0.0, 0.375, 3.952))
    k.box(accent, (0.07, 0.15, 0.70), (-2.72, 0.375, 3.56))
    k.box(accent, (0.07, 0.15, 0.70), (2.72, 0.375, 3.56))
    # Decorative corner studs on the fascia.
    for sx in (-2.52, 2.52):
        k.sphere(accent, 0.045, (sx, 0.43, 3.56), segs=8, rings=4)

    # ---- Cornice + snow cap ---------------------------------------------------
    k.box(trim, (5.60, 0.50, 0.16), (0.0, 0.25, 4.06))
    k.box(accent, (5.66, 0.54, 0.045), (0.0, 0.27, 3.985))
    k.box(white, (5.50, 0.40, 0.06), (0.0, 0.22, 4.17))

    # ---- Door frame: clear opening x 0.795..2.505, z 0..3.005 ---------------
    k.box(trim, (0.175, 0.44, 3.005), (0.7075, 0.22, 1.5025))
    k.box(trim, (0.175, 0.44, 3.005), (2.5925, 0.22, 1.5025))
    k.box(trim, (1.90, 0.44, 0.175), (1.65, 0.22, 3.0925))
    # Dark inner reveal strips hugging the jambs (still outside the opening).
    k.box(wall_dark, (0.035, 0.36, 2.90), (0.777, 0.18, 1.45))
    k.box(wall_dark, (0.035, 0.36, 2.90), (2.523, 0.18, 1.45))
    # Kick plates and gold pull handles on the front of the jambs.
    for hx in (0.69, 2.61):
        k.box(accent, (0.12, 0.045, 0.30), (hx, 0.455, 0.22))
    k.box(accent, (0.045, 0.05, 0.52), (2.60, 0.47, 1.12))
    k.box(accent, (0.10, 0.05, 0.05), (2.575, 0.47, 1.34))
    k.box(accent, (0.10, 0.05, 0.05), (2.575, 0.47, 0.90))
    k.box(accent, (0.045, 0.05, 0.46), (0.70, 0.47, 1.12))
    # Small lit door lamp above the header (below the sign band).
    k.box(charcoal, (0.34, 0.08, 0.10), (1.65, 0.455, 3.13))
    k.box(k.mat("gold_lit"), (0.26, 0.04, 0.055), (1.65, 0.49, 3.13))


def build_mall_facade_a(k):
    build_facade(k, FACADE_VARIANTS["a"])


def build_mall_facade_b(k):
    build_facade(k, FACADE_VARIANTS["b"])


def build_mall_facade_c(k):
    build_facade(k, FACADE_VARIANTS["c"])


def build_mall_facade_d(k):
    build_facade(k, FACADE_VARIANTS["d"])


def build_mall_facade_kiosk(k):
    # 2.8 x 4.2 m walk-in kiosk storefront with a real clear doorway
    # (local x -1.005..1.005, z 0..2.605) and a blank sign fascia at
    # z 3.20..3.92 (the game adds its Label3D store name there).
    v = FACADE_VARIANTS["a"]
    wall = k.mat(v["wall"])
    wall_dark = k.mat(v["wall_dark"])
    trim = k.mat(v["trim"])
    accent = k.mat(v["accent"])
    sign_bg = k.mat(v["sign"])
    charcoal = k.mat("charcoal")
    white = k.mat("white")
    wall_t = 0.30
    # Piers left/right of the doorway and the header above it.
    for sx in (-1.0, 1.0):
        k.box(wall, (0.395, wall_t, 4.20), (sx * 1.2025, wall_t * 0.5, 2.10))
    k.box(wall, (2.80, wall_t, 1.595), (0.0, wall_t * 0.5, 3.4025))
    # Plinth, trim and pilasters under the piers only (doorway stays clear).
    for sx in (-1.0, 1.0):
        k.box(wall_dark, (0.395, 0.10, 0.34), (sx * 1.2025, wall_t + 0.05, 0.17))
        k.box(trim, (0.40, 0.06, 0.045), (sx * 1.2025, wall_t + 0.06, 0.36))
        k.box(trim, (0.12, 0.08, 3.60), (sx * 1.34, wall_t + 0.04, 2.14))
        k.box(accent, (0.14, 0.10, 0.10), (sx * 1.33, wall_t + 0.05, 3.88))
        k.box(accent, (0.14, 0.10, 0.08), (sx * 1.33, wall_t + 0.05, 0.42))
    # Blank sign fascia band (kept inside the exact 2.80 m store width so
    # neighbouring kiosks never overlap).
    k.box(sign_bg, (2.54, 0.12, 0.72), (0.0, 0.36, 3.56))
    k.box(accent, (2.60, 0.15, 0.065), (0.0, 0.375, 3.168))
    k.box(accent, (2.60, 0.15, 0.065), (0.0, 0.375, 3.952))
    k.box(accent, (0.07, 0.15, 0.70), (-1.265, 0.375, 3.56))
    k.box(accent, (0.07, 0.15, 0.70), (1.265, 0.375, 3.56))
    for sx in (-1.05, 1.05):
        k.sphere(accent, 0.045, (sx, 0.43, 3.56), segs=8, rings=4)
    # Cornice + snow cap (max width 2.80).
    k.box(trim, (2.72, 0.50, 0.16), (0.0, 0.25, 4.06))
    k.box(accent, (2.80, 0.54, 0.045), (0.0, 0.27, 3.985))
    k.box(white, (2.62, 0.40, 0.06), (0.0, 0.22, 4.17))
    # Door frame: clear opening x -1.005..1.005, z 0..2.605.
    for sx in (-1.0, 1.0):
        k.box(trim, (0.175, 0.44, 2.605), (sx * 1.0925, 0.22, 1.3025))
        k.box(wall_dark, (0.035, 0.36, 2.50), (sx * 1.0225, 0.18, 1.25))
        k.box(accent, (0.045, 0.05, 0.46), (sx * 1.10, 0.47, 1.12))
        k.box(accent, (0.10, 0.05, 0.05), (sx * 1.075, 0.47, 1.34))
        k.box(accent, (0.10, 0.05, 0.05), (sx * 1.075, 0.47, 0.90))
        k.box(accent, (0.10, 0.045, 0.30), (sx * 1.09, 0.455, 0.22))
    k.box(trim, (2.36, 0.44, 0.175), (0.0, 0.22, 2.6925))
    # Small lit door lamp above the header (below the sign band).
    k.box(charcoal, (0.34, 0.08, 0.10), (0.0, 0.455, 2.92))
    k.box(k.mat("gold_lit"), (0.26, 0.04, 0.055), (0.0, 0.49, 2.92))


def build_mall_facade_wing(k):
    # 1.4 x 4.2 m side wing that closes an 8.4 m store around a 5.6 m kit.
    wall = k.mat("cream")
    wall_dark = k.mat("slate")
    accent = k.mat("gold")
    white = k.mat("white")
    wall_t = 0.30
    k.box(wall, (1.30, wall_t, 4.14), (0.0, wall_t * 0.5, 2.07))
    k.box(wall_dark, (1.36, 0.10, 0.34), (0.0, wall_t + 0.05, 0.17))
    k.box(accent, (1.40, 0.06, 0.05), (0.0, wall_t + 0.06, 0.36))
    k.box(accent, (1.36, 0.08, 0.10), (0.0, wall_t + 0.04, 2.38))
    for sx in (-1.0, 1.0):
        k.box(accent, (0.08, 0.08, 3.60), (sx * 0.64, wall_t + 0.04, 2.14))
        k.box(wall_dark, (0.08, 0.06, 0.08), (sx * 0.64, wall_t + 0.05, 0.42))
    k.box(wall, (1.32, 0.50, 0.16), (0.0, 0.25, 4.06))
    k.box(accent, (1.40, 0.54, 0.045), (0.0, 0.27, 3.985))
    k.box(white, (1.26, 0.40, 0.06), (0.0, 0.22, 4.17))


# -- Entrance mat -------------------------------------------------------------

def build_mall_welcome_mat(k):
    mat = k.mat("red_dark")
    red = k.mat("red")
    gold = k.mat("gold")
    cream = k.mat("cream")
    # 5.0 x 0.035 x 2.6: dark red body, gold inner border, cream fringe ends.
    k.box(mat, (4.86, 2.46, 0.028), (0.0, 0.0, 0.014))
    k.box(mat, (4.86, 2.46, 0.007), (0.0, 0.0, 0.0315))
    # Gold border frame on top.
    for sy in (-1.0, 1.0):
        k.box(gold, (4.62, 0.075, 0.008), (0.0, sy * 1.14, 0.033))
    for sx in (-1.0, 1.0):
        k.box(gold, (0.075, 2.20, 0.008), (sx * 2.27, 0.0, 0.033))
    # Inner red field with a gold diamond and side chevrons.
    k.box(red, (4.30, 1.94, 0.006), (0.0, 0.0, 0.031))
    k.box(gold, (0.42, 0.42, 0.007), (0.0, 0.0, 0.0345), rot=(0, 0, R(45)))
    k.box(mat, (0.26, 0.26, 0.008), (0.0, 0.0, 0.0345), rot=(0, 0, R(45)))
    for sx in (-1.0, 1.0):
        for i in range(3):
            k.box(gold, (0.10, 0.50 - i * 0.10, 0.006), (sx * (1.15 + i * 0.34), 0.0, 0.0335))
    # Cream fringe strips at the two short ends (still inside 5.0 x 2.6).
    k.box(cream, (0.07, 2.50, 0.02), (-2.465, 0.0, 0.012))
    k.box(cream, (0.07, 2.50, 0.02), (2.465, 0.0, 0.012))
    for i in range(11):
        fy = -1.20 + i * 0.24
        k.box(cream, (0.05, 0.05, 0.035), (-2.475, fy, 0.0175))
        k.box(cream, (0.05, 0.05, 0.035), (2.475, fy, 0.0175))


# -- Shop fittings ------------------------------------------------------------

def build_shop_checkout_counter(k):
    walnut = k.mat("walnut")
    oak = k.mat("oak")
    cream = k.mat("cream")
    gold = k.mat("gold")
    charcoal = k.mat("charcoal")
    steel = k.mat("steel")
    screen = k.mat("screen_blue")
    red = k.mat("red")
    teal = k.mat("teal")
    white = k.mat("white")
    # Counter body 3.2 x 0.95 x 1.0: plinth, wood panels, trim rails.
    k.box(charcoal, (3.24, 1.02, 0.10), (0.0, 0.0, 0.05))
    k.box(walnut, (3.12, 0.94, 0.82), (0.0, 0.0, 0.51))
    for sx in (-1.0, 1.0):
        k.box(oak, (0.10, 0.98, 0.88), (sx * 1.55, 0.0, 0.52))
        k.box(gold, (0.11, 0.99, 0.05), (sx * 1.55, 0.0, 0.95))
    # Inset front panels (facing +Y) with gold knobs.
    for px in (-0.92, 0.0, 0.92):
        k.box(oak, (0.84, 0.05, 0.56), (px, 0.475, 0.54))
        k.box(walnut, (0.68, 0.035, 0.42), (px, 0.50, 0.54))
        k.sphere(gold, 0.04, (px + 0.22, 0.525, 0.54), segs=8, rings=4)
    # Back panels (facing -Y) so it reads from both sides.
    for px in (-0.95, 0.0, 0.95):
        k.box(oak, (0.86, 0.04, 0.60), (px, -0.475, 0.54))
    # Gold/marble counter top.
    k.box(gold, (3.26, 1.08, 0.06), (0.0, 0.0, 0.975))
    k.box(cream, (3.26, 1.08, 0.04), (0.0, 0.0, 1.025))
    top = 1.045
    # Cash register on the left.
    k.box(charcoal, (0.52, 0.44, 0.10), (-1.05, -0.12, top + 0.05))
    k.box(charcoal, (0.12, 0.12, 0.10), (-1.05, -0.18, top + 0.14))
    k.box(charcoal, (0.50, 0.06, 0.32), (-1.05, -0.15, top + 0.36), rot=(R(-14), 0, 0))
    k.box(screen, (0.40, 0.025, 0.24), (-1.05, -0.115, top + 0.365), rot=(R(-14), 0, 0))
    k.box(steel, (0.40, 0.24, 0.035), (-1.05, 0.06, top + 0.03), rot=(R(8), 0, 0))
    for i in range(4):
        for j in range(2):
            k.box(white, (0.07, 0.05, 0.02), (-1.20 + i * 0.10, 0.02 + j * 0.07, top + 0.058), rot=(R(8), 0, 0))
    # Small gold service bell.
    k.box(walnut, (0.20, 0.18, 0.035), (-0.45, 0.26, top + 0.018))
    k.sphere(gold, 0.075, (-0.45, 0.26, top + 0.075), scale=(1.0, 1.0, 0.8), segs=12, rings=5)
    k.sphere(gold, 0.022, (-0.45, 0.26, top + 0.15), segs=8, rings=4)
    k.box(charcoal, (0.05, 0.05, 0.05), (-0.45, 0.26, top + 0.13))
    # Wrapped gift display and card rack on the right half.
    k.box(red, (0.36, 0.28, 0.24), (0.10, 0.10, top + 0.12))
    k.box(gold, (0.38, 0.06, 0.26), (0.10, 0.10, top + 0.12))
    k.box(gold, (0.06, 0.30, 0.26), (0.10, 0.10, top + 0.12))
    k.sphere(red, 0.06, (0.16, 0.10, top + 0.27), scale=(1.3, 0.7, 0.6), segs=6, rings=4)
    k.sphere(red, 0.06, (0.04, 0.10, top + 0.27), scale=(1.3, 0.7, 0.6), segs=6, rings=4)
    k.box(teal, (0.28, 0.22, 0.20), (0.62, 0.12, top + 0.10))
    k.box(cream, (0.30, 0.24, 0.04), (0.62, 0.12, top + 0.21))
    # Card stand at the right end.
    k.box(charcoal, (0.34, 0.16, 0.30), (1.12, 0.18, top + 0.15))
    for i in range(3):
        m = (red, teal, gold)[i]
        k.box(m, (0.24, 0.03, 0.20), (1.12, 0.27, top + 0.19), rot=(R(-8), 0, 0))
    k.box(steel, (0.04, 0.04, 0.34), (1.12, 0.27, top + 0.20), rot=(R(-8), 0, 0))


def build_shop_clerk(k):
    # Friendly stylised shop clerk ~1.8 m tall; front faces Blender +Y (-Z in Godot).
    skin = k.mat("orange")
    cream = k.mat("cream")
    leaf = k.mat("leaf")
    leaf_dark = k.mat("leaf_dark")
    charcoal = k.mat("charcoal")
    iron = k.mat("iron")
    walnut = k.mat("walnut")
    gold = k.mat("gold")
    white = k.mat("white")
    red = k.mat("red")
    # Shoes and legs.
    for sx in (-1.0, 1.0):
        k.box(iron, (0.16, 0.30, 0.11), (sx * 0.115, 0.045, 0.055))
        k.box(white, (0.165, 0.31, 0.025), (sx * 0.115, 0.045, 0.015))
        k.cyl(charcoal, 0.075, 0.085, 0.66, (sx * 0.115, 0.0, 0.44), segs=10)
    # Torso: cream shirt with a green apron / vest.
    k.cyl(cream, 0.215, 0.235, 0.58, (0.0, 0.0, 1.07), scale=(1.0, 0.82, 1.0), segs=14)
    k.box(leaf, (0.34, 0.10, 0.56), (0.0, 0.165, 1.06))
    k.box(leaf_dark, (0.30, 0.035, 0.14), (0.0, 0.22, 0.90))
    k.box(leaf, (0.10, 0.045, 0.22), (0.0, 0.17, 1.36))
    for bz in (1.14, 1.24, 1.34):
        k.sphere(gold, 0.024, (0.0, 0.225, bz), segs=8, rings=4)
    k.box(white, (0.13, 0.02, 0.07), (-0.10, 0.222, 1.26))
    k.box(gold, (0.105, 0.02, 0.012), (-0.10, 0.23, 1.265))
    # Shoulders and arms (slightly out from the body, mitts in front).
    k.cyl(cream, 0.24, 0.21, 0.16, (0.0, 0.0, 1.37), scale=(1.0, 0.82, 1.0), segs=14)
    for sx in (-1.0, 1.0):
        k.sphere(cream, 0.095, (sx * 0.255, 0.0, 1.35), scale=(1.0, 0.9, 1.0), segs=10, rings=5)
        k.cyl(cream, 0.075, 0.07, 0.34, (sx * 0.29, 0.05, 1.16), rot=(R(-12), R(sx * -8), 0), segs=10)
        k.cyl(white, 0.078, 0.078, 0.055, (sx * 0.305, 0.085, 0.99), rot=(R(-12), 0, 0), segs=10)
        k.sphere(skin, 0.078, (sx * 0.315, 0.105, 0.925), scale=(1.0, 0.9, 0.9), segs=10, rings=5)
        k.sphere(skin, 0.032, (sx * 0.265, 0.145, 0.945), segs=8, rings=4)
    # Neck and head.
    k.cyl(skin, 0.075, 0.08, 0.10, (0.0, 0.0, 1.46), segs=10)
    k.sphere(skin, 0.155, (0.0, 0.01, 1.60), scale=(1.0, 0.94, 1.0), segs=14, rings=8)
    # Ears and nose.
    for sx in (-1.0, 1.0):
        k.sphere(skin, 0.035, (sx * 0.155, 0.0, 1.60), scale=(0.6, 0.9, 1.0), segs=8, rings=4)
    k.sphere(skin, 0.03, (0.0, 0.155, 1.585), scale=(0.8, 1.0, 0.9), segs=8, rings=4)
    # Eyes, brows and a friendly smile on the front (+Y).
    for sx in (-1.0, 1.0):
        k.sphere(white, 0.036, (sx * 0.058, 0.140, 1.635), scale=(1.0, 0.55, 1.05), segs=8, rings=4)
        k.sphere(charcoal, 0.019, (sx * 0.058, 0.158, 1.635), segs=8, rings=4)
        k.box(walnut, (0.07, 0.02, 0.018), (sx * 0.058, 0.145, 1.695), rot=(0, R(sx * -8), 0))
        k.sphere(k.mat("pink"), 0.026, (sx * 0.10, 0.135, 1.575), scale=(1.0, 0.45, 0.7), segs=8, rings=4)
    k.box(walnut, (0.085, 0.02, 0.022), (0.0, 0.150, 1.535))
    for i in range(3):
        k.box(walnut, (0.03, 0.018, 0.014), (-0.032 + i * 0.032, 0.148, 1.545 + (0.006 if i != 1 else 0.0)), rot=(0, R(-10 + i * 10), 0))
    # Hair cap, beanie and pom-pom (top of the head is at 1.80).
    k.sphere(walnut, 0.150, (0.0, -0.02, 1.70), scale=(1.02, 0.95, 0.62), segs=12, rings=6)
    k.cyl(red, 0.162, 0.158, 0.09, (0.0, 0.0, 1.735), segs=14)
    k.sphere(red, 0.135, (0.0, 0.0, 1.755), scale=(1.0, 1.0, 0.46), segs=14, rings=6)
    k.cyl(white, 0.165, 0.165, 0.045, (0.0, 0.0, 1.70), segs=14)
    k.sphere(white, 0.05, (0.0, 0.0, 1.825), scale=(1.0, 1.0, 0.9), segs=10, rings=5)
    # Belt and side pouch.
    k.cyl(charcoal, 0.238, 0.238, 0.055, (0.0, 0.0, 0.99), scale=(1.0, 0.82, 1.0), segs=14)
    k.box(gold, (0.085, 0.03, 0.07), (0.0, 0.195, 0.99))
    k.box(walnut, (0.14, 0.09, 0.16), (0.235, 0.05, 0.90))
    k.box(gold, (0.04, 0.02, 0.04), (0.235, 0.10, 0.93))


def build_shop_window_frame(k):
    # 5.6 x 2.3 x 0.2 storefront display-window unit; origin base centre on the
    # wall plane, front faces Blender +Y (-Z in Godot).
    charcoal = k.mat("charcoal")
    trim = k.mat("cream")
    accent = k.mat("gold")
    glass = k.mat("screen_ice")
    white = k.mat("white")
    w = 5.6
    h = 2.3
    # Outer frame.
    k.box(charcoal, (w, 0.16, 0.16), (0.0, 0.08, 0.08))
    k.box(charcoal, (w, 0.16, 0.16), (0.0, 0.08, h - 0.08))
    k.box(charcoal, (0.16, 0.16, h), (-w * 0.5 + 0.08, 0.08, h * 0.5))
    k.box(charcoal, (0.16, 0.16, h), (w * 0.5 - 0.08, 0.08, h * 0.5))
    # Glowing glass panes.
    k.box(glass, (w - 0.32, 0.04, h - 0.32), (0.0, 0.07, h * 0.5))
    # Inner trim bars and mullions.
    for mx in (-1.86, 0.0, 1.86):
        k.box(trim, (0.10, 0.10, h - 0.30), (mx, 0.12, h * 0.5))
    k.box(trim, (w - 0.30, 0.10, 0.09), (0.0, 0.12, 0.62))
    k.box(accent, (w - 0.12, 0.06, 0.055), (0.0, 0.17, 0.03))
    # Sill and header.
    k.box(trim, (w + 0.12, 0.24, 0.10), (0.0, 0.12, 0.05))
    k.box(charcoal, (w, 0.10, 0.34), (0.0, 0.05, h - 0.17))
    k.box(accent, (w - 0.4, 0.035, 0.055), (0.0, 0.105, h - 0.17))
    # Little snow drift on the top edge.
    for sx in (-1.6, -0.55, 0.65, 1.7):
        k.sphere(white, 0.16, (sx, 0.06, h - 0.02), scale=(1.3, 0.5, 0.35), segs=10, rings=5)


def build_shop_awning(k):
    # 5.4 m wide striped shop awning; wall plane at Blender y = 0, front toward
    # +Y (Godot -Z). Pivot at base centre (lowest valance z = 0), top wall
    # mount at z = 0.95.
    teal = k.mat("teal")
    cream = k.mat("cream")
    steel = k.mat("steel")
    white = k.mat("white")
    n = 9
    sw = 5.4 / n
    # Sloped striped panels from high wall side (y 0.06, z 0.95) to front (y 0.80, z 0.44).
    for i in range(n):
        cx = -2.7 + (i + 0.5) * sw
        m = teal if i % 2 == 0 else cream
        k.box(m, (sw - 0.012, 0.95, 0.055), (cx, 0.44, 0.69), rot=(R(-29), 0, 0))
        # Scalloped valance: bottom at z = 0.
        k.sphere(m, 0.16, (cx, 0.86, 0.145), scale=(1.0, 0.38, 0.9), segs=10, rings=5)
    # Front rail, wall bar and support arms.
    k.box(steel, (5.44, 0.05, 0.05), (0.0, 0.85, 0.50))
    k.box(steel, (5.44, 0.06, 0.06), (0.0, 0.05, 0.93))
    for ax in (-2.55, 0.0, 2.55):
        k.box(steel, (0.045, 0.045, 0.80), (ax, 0.46, 0.42), rot=(R(-22), 0, 0))
    # Snow strip along the wall mount.
    k.box(white, (5.36, 0.10, 0.05), (0.0, 0.08, 0.975))


# -- Boss grotto props --------------------------------------------------------

def _candy_stripes(k, radius, z_start, z_end, count, stripe_w, twist_turns, mat, lean_axis=None, x0=0.0, y0=0.0):
    """Red candy spiral pads around a vertical white column."""
    for i in range(count):
        t = (i + 0.5) / count
        z = z_start + t * (z_end - z_start)
        ang = twist_turns * TAU_PI * t
        x = x0 + math.cos(ang) * radius
        y = y0 + math.sin(ang) * radius
        k.box(mat, (stripe_w, radius * 0.55, (z_end - z_start) / count * 1.15), (x, y, z),
              rot=(0, 0, ang))


TAU_PI = math.pi


def build_boss_candy_pillar(k):
    white = k.mat("white")
    red = k.mat("red")
    gold = k.mat("gold")
    cream = k.mat("cream")
    snow = k.mat("screen_white")
    # Base plinth and gold rings.
    k.cyl(gold, 0.42, 0.46, 0.12, (0.0, 0.0, 0.06), segs=16)
    k.cyl(white, 0.36, 0.40, 0.14, (0.0, 0.0, 0.19), segs=16)
    k.cyl(gold, 0.33, 0.33, 0.05, (0.0, 0.0, 0.285), segs=16)
    # White column (z 0.30 .. 3.85) with a red spiral wrap.
    k.cyl(white, 0.20, 0.25, 3.55, (0.0, 0.0, 2.075), segs=16)
    _candy_stripes(k, 0.235, 0.55, 3.55, 16, 0.20, 1.6, red)
    # Decorative gold mid rings.
    k.cyl(gold, 0.265, 0.265, 0.06, (0.0, 0.0, 1.30), segs=16)
    k.cyl(gold, 0.245, 0.245, 0.06, (0.0, 0.0, 2.65), segs=16)
    # Cap: gold collar, snow ball and finial.
    k.cyl(gold, 0.31, 0.24, 0.12, (0.0, 0.0, 3.88), segs=16)
    k.cyl(cream, 0.28, 0.31, 0.10, (0.0, 0.0, 3.98), segs=16)
    k.sphere(red, 0.18, (0.0, 0.0, 4.14), scale=(1.0, 1.0, 0.9), segs=12, rings=6)
    k.sphere(white, 0.13, (0.0, 0.0, 4.27), scale=(1.0, 1.0, 0.85), segs=12, rings=6)
    k.sphere(snow, 0.05, (0.0, 0.0, 4.36), segs=8, rings=4)
    # Snow drift around the base.
    for ang_deg in (0, 72, 144, 216, 288):
        a = R(ang_deg)
        k.sphere(cream, 0.14, (math.cos(a) * 0.36, math.sin(a) * 0.36, 0.07),
                 scale=(1.2, 1.0, 0.5), segs=8, rings=4)


def build_boss_candy_cane(k):
    white = k.mat("screen_white")
    red = k.mat("red")
    cream = k.mat("cream")
    gold = k.mat("gold")
    # Small snow mound base.
    k.cyl(gold, 0.22, 0.26, 0.08, (0.0, 0.0, 0.04), segs=12)
    k.sphere(cream, 0.20, (0.0, 0.0, 0.10), scale=(1.3, 1.1, 0.45), segs=10, rings=5)
    # Straight shaft.
    z_shaft0 = 0.10
    z_shaft1 = 3.24
    k.cyl(white, 0.115, 0.115, z_shaft1 - z_shaft0, (0.0, 0.0, (z_shaft0 + z_shaft1) * 0.5), segs=12)
    n_st = 10
    for i in range(n_st):
        t = (i + 0.5) / n_st
        z = z_shaft0 + 0.15 + t * (z_shaft1 - z_shaft0 - 0.30)
        ang = (i * 2.4) % (TAU_PI * 2.0)
        k.box(red, (0.135, 0.06, 0.22), (math.cos(ang) * 0.115, math.sin(ang) * 0.115, z), rot=(0, 0, ang))
    # Build the hook as a semicircular arc in the Y-Z plane (classic cane shape):
    # continues the shaft up, curves forward (+Y) and down.
    arc_c = (0.0, 0.40, 3.24)
    segs = 9
    for i in range(segs + 1):
        t = i / segs
        ang = math.pi * t
        py = arc_c[1] - math.cos(ang) * 0.40
        pz = arc_c[2] + math.sin(ang) * 0.40
        k.sphere(white, 0.12, (arc_c[0], py, pz), segs=10, rings=5)
        if 0 < i < segs:
            k.sphere(red, 0.122, (arc_c[0], py, pz), scale=(0.55, 0.55, 0.55), segs=8, rings=4)
    # Hook tip (red/white candy tip).
    k.sphere(white, 0.125, (arc_c[0], arc_c[1] - 0.40, arc_c[2] - 0.12), segs=10, rings=5)
    k.sphere(red, 0.128, (arc_c[0], arc_c[1] - 0.40, arc_c[2] - 0.26), scale=(1.0, 1.0, 0.8), segs=10, rings=5)
    # Gold collar where the hook meets the shaft.
    k.cyl(gold, 0.14, 0.14, 0.07, (0.0, 0.0, z_shaft1 - 0.02), segs=12)


# -- Lobby furniture ----------------------------------------------------------

def build_mall_directory_board(k):
    # 2.4 x 1.9 x 0.16 wall-style directory board with a snow topper.
    charcoal = k.mat("charcoal")
    iron = k.mat("iron")
    gold = k.mat("gold")
    cream = k.mat("cream")
    white = k.mat("white")
    navy = k.mat("navy")
    screen_blue = k.mat("screen_blue")
    screen_warm = k.mat("screen_warm")
    screen_green = k.mat("screen_green")
    pink = k.mat("pink")
    # Feet and frame.
    for sx in (-1.0, 1.0):
        k.box(iron, (0.18, 0.16, 0.08), (sx * 0.92, 0.08, 0.04))
    k.box(charcoal, (2.4, 0.16, 1.9), (0.0, 0.08, 0.95))
    k.box(gold, (2.44, 0.18, 0.07), (0.0, 0.09, 1.86))
    k.box(gold, (2.44, 0.18, 0.07), (0.0, 0.09, 0.10))
    for sx in (-1.0, 1.0):
        k.box(gold, (0.07, 0.18, 1.76), (sx * 1.17, 0.09, 0.98))
    # Header and screen area.
    k.box(navy, (2.08, 0.035, 1.42), (0.0, 0.165, 1.02))
    k.box(cream, (2.08, 0.025, 0.24), (0.0, 0.185, 1.60))
    k.box(gold, (1.30, 0.02, 0.07), (0.0, 0.195, 1.60))
    # Coloured directory rows with tiny map blocks.
    rows = (screen_blue, screen_warm, pink, screen_green, screen_blue, screen_warm)
    for i in range(6):
        rz = 1.34 - i * 0.175
        k.box(rows[i], (0.95, 0.018, 0.085), (-0.48, 0.19, rz))
        k.box(cream, (0.55, 0.018, 0.035), (0.62, 0.19, rz + 0.02))
        k.box(gold, (0.055, 0.018, 0.07), (-1.02, 0.19, rz))
    # Little lit "you are here" dot.
    k.sphere(k.mat("red"), 0.045, (0.92, 0.20, 0.36), scale=(1.0, 0.5, 1.0), segs=8, rings=4)
    # Snow topper along the top edge.
    for sx in (-0.9, -0.3, 0.35, 0.95):
        k.sphere(white, 0.17, (sx, 0.09, 1.93), scale=(1.5, 0.75, 0.42), segs=10, rings=5)
    k.box(white, (2.2, 0.13, 0.05), (0.0, 0.09, 1.915))


def build_mall_lobby_bench(k):
    # 2.2 x 0.85 x 0.65 wooden slatted bench with iron legs and gold trim.
    oak = k.mat("oak")
    walnut = k.mat("walnut")
    iron = k.mat("iron")
    gold = k.mat("gold")
    white = k.mat("white")
    # Slatted seat.
    for i in range(5):
        sy = -0.25 + i * 0.115
        k.box(oak, (2.04, 0.095, 0.055), (0.0, sy, 0.47))
    # Backrest slats (tilted slightly back, toward -Y).
    for i in range(3):
        bz = 0.64 + i * 0.095
        k.box(oak, (2.04, 0.055, 0.085), (0.0, -0.295 - i * 0.028, bz))
    # Iron frame: legs, armrests, back supports.
    for sx in (-1.0, 1.0):
        x = sx * 0.92
        k.box(iron, (0.075, 0.56, 0.075), (x, 0.0, 0.42))
        k.box(iron, (0.075, 0.075, 0.42), (x, 0.25, 0.21))
        k.box(iron, (0.075, 0.075, 0.78), (x, -0.295, 0.39))
        k.box(iron, (0.095, 0.62, 0.06), (x, -0.03, 0.60))
        k.box(iron, (0.065, 0.065, 0.34), (x, 0.24, 0.68), rot=(R(-12), 0, 0))
        k.sphere(gold, 0.045, (x, 0.265, 0.83), segs=8, rings=4)
        k.box(iron, (0.085, 0.09, 0.10), (x, 0.25, 0.05))
        k.box(iron, (0.085, 0.09, 0.10), (x, -0.30, 0.05))
    # Cross brace and gold front trim.
    k.box(iron, (1.76, 0.06, 0.055), (0.0, 0.22, 0.16))
    k.box(gold, (1.86, 0.03, 0.035), (0.0, 0.30, 0.43))
    # Small cushion in the corner and snow dusting on the back rail.
    k.box(k.mat("red"), (0.42, 0.34, 0.10), (0.52, -0.02, 0.555))
    k.sphere(k.mat("cream"), 0.07, (0.0, -0.34, 0.90), scale=(4.6, 0.9, 0.5), segs=10, rings=5)


PROPS = [
    ("mall_facade_a", build_mall_facade_a),
    ("mall_facade_b", build_mall_facade_b),
    ("mall_facade_c", build_mall_facade_c),
    ("mall_facade_d", build_mall_facade_d),
    ("mall_facade_kiosk", build_mall_facade_kiosk),
    ("mall_facade_wing", build_mall_facade_wing),
    ("mall_welcome_mat", build_mall_welcome_mat),
    ("shop_checkout_counter", build_shop_checkout_counter),
    ("shop_clerk", build_shop_clerk),
    ("shop_window_frame", build_shop_window_frame),
    ("shop_awning", build_shop_awning),
    ("boss_candy_pillar", build_boss_candy_pillar),
    ("boss_candy_cane", build_boss_candy_cane),
    ("mall_directory_board", build_mall_directory_board),
    ("mall_lobby_bench", build_mall_lobby_bench),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for name, builder in PROPS:
        kit = Kit(name)
        builder(kit)
        kit.finish(ceiling=False)
    print("MALL_KIT_DONE %d" % len(PROPS))
    print("FACADE_DOOR clear x=[%.3f, %.3f] height=%.3f sign_band=[%.2f, %.2f]" % (
        FACADE_DOOR_X0, FACADE_DOOR_X1, FACADE_DOOR_TOP, FACADE_SIGN_Z0, FACADE_SIGN_Z1))


if __name__ == "__main__":
    main()
