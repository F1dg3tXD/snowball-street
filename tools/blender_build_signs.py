"""Build the Snowball Street environment signs from real Blender text objects.

Run headless:
    /home/f1dg3t/.local/bin/blender --background --python tools/blender_build_signs.py

Each sign is a Blender FONT object (curve type 'FONT'), extruded, converted to
a mesh, centred on its origin, stood upright so it faces +Z in Godot (Blender
front -Y, up +Z) and exported as models/signs/<id>.glb with an emissive
Principled BSDF material. The default Blender font is used; separators are
" | " so every glyph exists in the built-in font.
"""

import os
import struct
import zlib
import math
import bpy

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "models", "signs")

# id -> (text, letter height in metres)
SIGNS = [
    ("snowball_mall", "SNOWBALL MALL", 1.4),
    ("mall_sub", "3 FLOORS  |  SHOPS  |  SLIDING DOORS  |  UPGRADE SHOP", 0.5),
    ("directory", "FLOOR 1 SHOPS  |  STEPS  |  ESCALATOR  |  ELEVATOR", 0.5),
    ("upgrade_shop", "UPGRADE SHOP", 0.5),
    ("santas_grotto", "SANTA'S GROTTO", 0.5),
    ("stairs", "STAIRS", 0.5),
    ("escalator", "ESCALATOR", 0.5),
    ("shop_toy", "TOY SHOP", 0.5),
    ("shop_bakery", "BAKERY", 0.5),
    ("shop_books", "BOOK SHOP", 0.5),
    ("shop_gifts", "GIFT SHOP", 0.5),
    ("shop_sports", "SPORTS", 0.5),
    ("shop_sweets", "SWEET SHOP", 0.5),
    ("shop_coffee", "COFFEE", 0.5),
    ("shop_food_court", "FOOD COURT", 0.5),
    ("store_generic", "SHOP", 0.5),
    ("bay_toys", "TOYS", 0.5),
    ("bay_books", "BOOKS", 0.5),
    ("bay_coffee", "COFFEE", 0.5),
    ("bay_games", "GAMES", 0.5),
    ("bay_bakery", "BAKERY", 0.5),
    ("bay_fashion", "FASHION", 0.5),
    ("bay_sports", "SPORTS", 0.5),
    ("bay_electronics", "ELECTRONICS", 0.5),
    ("bay_cards", "CARDS", 0.5),
    ("bay_candles", "CANDLES", 0.5),
    ("bay_shoes", "SHOES", 0.5),
    ("bay_hats", "HATS", 0.5),
    ("bay_jewelry", "JEWELRY", 0.5),
    ("bay_candy", "CANDY", 0.5),
    ("bay_music", "MUSIC", 0.5),
    ("bay_pizza", "PIZZA", 0.5),
    ("bay_photos", "PHOTOS", 0.5),
    ("bay_tea", "TEA", 0.5),
    ("bay_ski", "SKI SHOP", 0.5),
    ("bay_snowglobes", "SNOW GLOBES", 0.5),
    ("bay_stationery", "STATIONERY", 0.5),
    ("bay_scarves", "SCARVES", 0.5),
    ("bay_pets", "PETS", 0.5),
    ("bay_flowers", "FLOWERS", 0.5),
    ("shop_arcade", "GAME ARCADE", 0.5),
    ("shop_winter", "WINTER WEAR", 0.5),
    ("arena_hill", "HILL", 0.5),
    ("arena_red", "RED BASE", 0.5),
    ("arena_blue", "BLUE BASE", 0.5),
    ("arena_ffa", "SPAWN", 0.5),
    ("floor_1", "FLOOR 1  |  LOBBY SHOPS", 0.5),
    ("floor_2", "FLOOR 2  |  UPGRADE SHOP & SHOPS", 0.5),
    ("floor_3", "FLOOR 3  |  SANTA'S GROTTO", 0.5),
    ("elevator", "ELEVATOR", 0.5),
    ("arena_flag_red", "RED FLAG", 0.5),
    ("arena_flag_blue", "BLUE FLAG", 0.5),
    ("arena_red_spawn", "RED SPAWN", 0.5),
    ("arena_blue_spawn", "BLUE SPAWN", 0.5),
]


def write_white_png(path, size=32):
    """Write a small opaque white PNG (used as the sign emission map)."""
    raw = b"".join(b"\x00" + b"\xff" * (size * 3) for _ in range(size))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def make_material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (1.0, 0.82, 0.4, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.35
        bsdf.inputs["Metallic"].default_value = 0.0
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (1.0, 0.82, 0.4, 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 2.5
    return mat


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def build_sign(sign_id, text, letter_height):
    clear_scene()
    font_curve = bpy.data.curves.new(name="SignText_" + sign_id, type="FONT")
    font_curve.body = text
    font_curve.size = letter_height
    font_curve.align_x = "CENTER"
    font_curve.align_y = "CENTER"
    font_curve.extrude = max(0.012, letter_height * 0.035)
    font_curve.bevel_depth = max(0.003, letter_height * 0.006)
    font_curve.bevel_resolution = 0
    font_curve.resolution_u = 3
    font_curve.space_character = 1.05
    obj = bpy.data.objects.new("Sign_" + sign_id, font_curve)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Stand the text upright: default text is in local XY facing +Z; rotating
    # +90 degrees about X makes it face -Y (Blender front) with +Z up, which
    # glTF exports to Godot as facing +Z with +Y up.
    obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Simple UVs so the emission map works in Godot.
    try:
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
        bpy.ops.object.mode_set(mode="OBJECT")
    except Exception as exc:  # pragma: no cover - UVs are optional
        print("UV warning", sign_id, exc)
        try:
            bpy.ops.object.mode_set(mode="OBJECT")
        except Exception:
            pass
    # Centre the mesh on its bounding box in all three axes.
    mesh = obj.data
    if len(mesh.vertices) > 0:
        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        zs = [v.co.z for v in mesh.vertices]
        cx = (min(xs) + max(xs)) * 0.5
        cy = (min(ys) + max(ys)) * 0.5
        cz = (min(zs) + max(zs)) * 0.5
        for v in mesh.vertices:
            v.co.x -= cx
            v.co.y -= cy
            v.co.z -= cz
    mat = make_material("SignMat_" + sign_id)
    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.use_smooth = False
    size = obj.dimensions
    tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
    out_path = os.path.join(OUT_DIR, sign_id + ".glb")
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
    )
    print("BUILT %-16s verts=%d tris=%d size=(%.2f, %.2f, %.2f) bytes=%d" % (
        sign_id, len(mesh.vertices), tris, size.x, size.y, size.z, os.path.getsize(out_path)))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write_white_png(os.path.join(OUT_DIR, "sign_emission.png"), 32)
    for sign_id, text, letter_height in SIGNS:
        build_sign(sign_id, text, letter_height)
    print("SIGNS_DONE", len(SIGNS))


if __name__ == "__main__":
    main()
