#!/usr/bin/env python3
"""
Builds 8 original, distinct, Android-optimized 3D vehicle GLBs for MILESTONE 87 Stage 3.1 Extended:
CARS (5):
  1. sedan_surya.glb          - Classic 4-door Indonesian sedan
  2. hatchback_kancil.glb     - Compact city hatchback
  3. suv_merapi.glb           - Tall 4x4 SUV with roof rack & rear spare tire
  4. pickup_bima.glb          - Commercial pickup truck with open cargo bed & rollbar
  5. utility_van_nusantara.glb - Boxy industrial/delivery utility van
MOTORCYCLES (3):
  6. moto_standard_satria.glb - Standard naked commuter motorcycle
  7. moto_sport_kilat.glb     - Aerodynamic full-fairing sport motorcycle
  8. moto_scooter_vespa87.glb - Step-through urban scooter

All models face +Z in Godot (which is -Y in Blender with export_yup=True; we orient cleanly along +Y in Blender
so export_yup=True maps +Y -> -Z, or -Y -> +Z; specifically in Blender with export_yup=True:
  Blender (X, Y, Z) -> Godot (X, Z, -Y)
So building the vehicle facing -Y in Blender makes it face +Z in Godot (matching PlayerController/VehicleBase forward!).
Named wheel sub-objects (Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR or Wheel_Front, Wheel_Rear) have their origins
at each wheel center so Godot can spin & steer them smoothly in real time!
"""

import math
import os
import bmesh
import bpy
from mathutils import Matrix, Vector

OUT_DIR = "/home/antigravity/project-southbound/assets/vehicles"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, color, roughness=0.4, metallic=0.0, alpha=1.0, emission=None, em_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    if emission is not None and em_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_strength
    return mat


def make_shared_mats(paint_rgb):
    return {
        "paint":     make_mat("PaintBody", paint_rgb, roughness=0.22, metallic=0.48),
        "trim":      make_mat("TrimDark", (0.12, 0.13, 0.15), roughness=0.68, metallic=0.15),
        "chrome":    make_mat("ChromeTrim", (0.82, 0.84, 0.88), roughness=0.18, metallic=0.92),
        "glass":     make_mat("TintedGlass", (0.08, 0.12, 0.16), roughness=0.06, metallic=0.25, alpha=0.66),
        "tire":      make_mat("TireRubber", (0.09, 0.09, 0.10), roughness=0.92, metallic=0.0),
        "rim":       make_mat("AlloyRim", (0.76, 0.78, 0.82), roughness=0.24, metallic=0.86),
        "headlight": make_mat("Headlight", (0.98, 0.95, 0.84), roughness=0.14, emission=(1.0, 0.92, 0.70), em_strength=1.2),
        "taillight": make_mat("Taillight", (0.86, 0.12, 0.06), roughness=0.18, emission=(1.0, 0.18, 0.06), em_strength=1.4),
        "interior":  make_mat("InteriorDark", (0.14, 0.14, 0.16), roughness=0.84),
        "seat":      make_mat("SeatFabric", (0.22, 0.19, 0.17), roughness=0.88),
        "cargo":     make_mat("CargoBed", (0.16, 0.17, 0.18), roughness=0.86, metallic=0.25),
    }


def add_box(bm, mat_idx: int, center, size, rot_x=0.0, rot_y=0.0, rot_z=0.0, taper_top=1.0):
    """Add a beveled-feeling or tapered box to bmesh."""
    sx, sy, sz = size
    m = Matrix.Translation(center)
    if rot_x != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_x), 4, "X")
    if rot_y != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_y), 4, "Y")
    if rot_z != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_z), 4, "Z")

    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    tx, ty = hx * taper_top, hy * taper_top
    pts = [
        Vector((-hx, -hy, -hz)), Vector((hx, -hy, -hz)),
        Vector((hx,  hy, -hz)),  Vector((-hx, hy, -hz)),
        Vector((-tx, -ty,  hz)), Vector((tx, -ty,  hz)),
        Vector((tx,  ty,  hz)),  Vector((-tx, ty,  hz)),
    ]
    verts = [bm.verts.new(m @ p) for p in pts]
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7),
        (0, 1, 5, 4), (2, 3, 7, 6),
        (1, 2, 6, 5), (3, 0, 4, 7),
    ]
    for fidx in faces:
        f = bm.faces.new([verts[i] for i in fidx])
        f.material_index = mat_idx


def add_cyl(bm, mat_idx: int, center, r1, r2, depth, segs=12, rot_x=0.0, rot_y=0.0, rot_z=0.0):
    m = Matrix.Translation(center)
    if rot_x != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_x), 4, "X")
    if rot_y != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_y), 4, "Y")
    if rot_z != 0.0:
        m = m @ Matrix.Rotation(math.radians(rot_z), 4, "Z")
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2, depth=depth, matrix=m
    )
    for v in res["verts"]:
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = True


def build_wheel_obj(name: str, pos, radius: float, width: float, tire_mat, rim_mat):
    bm = bmesh.new()
    # Tire cylinder aligned along X axis (axle)
    add_cyl(bm, 0, (0, 0, 0), radius, radius, width, segs=16, rot_y=90.0)
    # Inner alloy rim
    add_cyl(bm, 1, (0, 0, 0), radius * 0.62, radius * 0.62, width * 1.04, segs=12, rot_y=90.0)
    # Center hub cap
    add_cyl(bm, 1, (0, 0, 0), radius * 0.22, radius * 0.22, width * 1.08, segs=8, rot_y=90.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(pos)
    obj.data.materials.append(tire_mat)
    obj.data.materials.append(rim_mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export_glb(objs, filename: str):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,  # Preserve Wheel_* object pivots for runtime rotation/steering!
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"Exported {filename} ({os.path.getsize(out_path)/1024:.1f} KB)")


def build_car(filename: str, style: str, paint_rgb):
    """Build 5 distinct car archetypes facing -Y in Blender (+Z in Godot)."""
    clear_scene()
    mats = make_shared_mats(paint_rgb)
    mat_list = [
        mats["paint"], mats["trim"], mats["chrome"], mats["glass"],
        mats["headlight"], mats["taillight"], mats["interior"], mats["seat"], mats["cargo"]
    ]
    # Indices: 0=paint, 1=trim, 2=chrome, 3=glass, 4=headlight, 5=taillight, 6=interior, 7=seat, 8=cargo

    bm = bmesh.new()

    if style == "sedan":
        w, l, h_body, wh_r, wh_w, wb_f, wb_r = 1.82, 4.45, 0.56, 0.34, 0.24, -1.36, 1.34
        z_floor = 0.36
        # Lower chassis + hood + trunk
        add_box(bm, 0, (0, 0.0, z_floor + h_body * 0.5), (w, l, h_body), taper_top=0.96)
        # Tapered greenhouse cabin
        add_box(bm, 0, (0, 0.14, z_floor + h_body + 0.30), (w * 0.84, 2.08, 0.60), taper_top=0.84)
        # Front & rear windshields + side windows
        add_box(bm, 3, (0, -0.90, z_floor + h_body + 0.28), (w * 0.78, 0.14, 0.52), rot_x=-26.0)
        add_box(bm, 3, (0,  1.16, z_floor + h_body + 0.28), (w * 0.76, 0.14, 0.50), rot_x=26.0)
        add_box(bm, 3, (0,  0.14, z_floor + h_body + 0.28), (w * 0.855, 1.72, 0.44), taper_top=0.90)
        # Interior dashboard & seats
        add_box(bm, 6, (0, -0.58, z_floor + 0.52), (w * 0.72, 0.45, 0.35))
        add_box(bm, 7, (-0.38, 0.08, z_floor + 0.46), (0.48, 0.52, 0.55))
        add_box(bm, 7, ( 0.38, 0.08, z_floor + 0.46), (0.48, 0.52, 0.55))

    elif style == "hatchback":
        w, l, h_body, wh_r, wh_w, wb_f, wb_r = 1.72, 3.75, 0.54, 0.32, 0.22, -1.16, 1.14
        z_floor = 0.34
        add_box(bm, 0, (0, 0.0, z_floor + h_body * 0.5), (w, l, h_body), taper_top=0.96)
        # Extended hatchback roofline going back over rear axle
        add_box(bm, 0, (0, 0.32, z_floor + h_body + 0.32), (w * 0.86, 2.15, 0.64), taper_top=0.86)
        add_box(bm, 3, (0, -0.76, z_floor + h_body + 0.30), (w * 0.78, 0.12, 0.54), rot_x=-24.0)
        add_box(bm, 3, (0,  1.38, z_floor + h_body + 0.30), (w * 0.76, 0.12, 0.52), rot_x=18.0)
        add_box(bm, 3, (0,  0.30, z_floor + h_body + 0.30), (w * 0.875, 1.82, 0.46), taper_top=0.92)
        # Rear roof spoiler
        add_box(bm, 1, (0,  1.42, z_floor + h_body + 0.62), (w * 0.74, 0.22, 0.07))
        add_box(bm, 7, (-0.36, 0.05, z_floor + 0.44), (0.46, 0.48, 0.52))

    elif style == "suv":
        w, l, h_body, wh_r, wh_w, wb_f, wb_r = 1.98, 4.65, 0.68, 0.42, 0.28, -1.42, 1.40
        z_floor = 0.46
        add_box(bm, 0, (0, 0.0, z_floor + h_body * 0.5), (w, l, h_body), taper_top=0.97)
        # Tall boxy SUV cabin
        add_box(bm, 0, (0, 0.36, z_floor + h_body + 0.38), (w * 0.88, 2.75, 0.76), taper_top=0.90)
        add_box(bm, 3, (0, -1.02, z_floor + h_body + 0.36), (w * 0.82, 0.12, 0.62), rot_x=-18.0)
        add_box(bm, 3, (0,  1.72, z_floor + h_body + 0.36), (w * 0.80, 0.12, 0.58), rot_x=8.0)
        add_box(bm, 3, (0,  0.36, z_floor + h_body + 0.36), (w * 0.895, 2.38, 0.54), taper_top=0.94)
        # Roof rack rails & front bullbar
        add_box(bm, 1, (-0.72, 0.38, z_floor + h_body + 0.81), (0.08, 2.25, 0.08))
        add_box(bm, 1, ( 0.72, 0.38, z_floor + h_body + 0.81), (0.08, 2.25, 0.08))
        add_box(bm, 2, ( 0.0, -l * 0.5 - 0.12, z_floor + 0.30), (w * 0.66, 0.10, 0.42))
        # Spare wheel mounted on tailgate
        add_cyl(bm, 1, (0, l * 0.5 + 0.14, z_floor + 0.62), 0.36, 0.36, 0.22, segs=12, rot_x=90.0)

    elif style == "pickup":
        w, l, h_body, wh_r, wh_w, wb_f, wb_r = 1.94, 4.90, 0.62, 0.40, 0.27, -1.48, 1.46
        z_floor = 0.44
        # Front hood + cab base + cargo bed walls
        add_box(bm, 0, (0, -0.95, z_floor + h_body * 0.5), (w, 2.95, h_body), taper_top=0.97)
        # Open cargo bed floor & walls (rear)
        add_box(bm, 8, (0,  1.45, z_floor + 0.18), (w * 0.96, 2.00, 0.24))
        add_box(bm, 0, (-w * 0.46, 1.45, z_floor + 0.42), (0.14, 2.00, 0.48))
        add_box(bm, 0, ( w * 0.46, 1.45, z_floor + 0.42), (0.14, 2.00, 0.48))
        add_box(bm, 0, (0.0, l * 0.5 - 0.07, z_floor + 0.42), (w * 0.96, 0.14, 0.48))
        # Single/extended cab
        add_box(bm, 0, (0, -0.35, z_floor + h_body + 0.36), (w * 0.86, 1.55, 0.72), taper_top=0.88)
        add_box(bm, 3, (0, -1.12, z_floor + h_body + 0.34), (w * 0.80, 0.12, 0.58), rot_x=-20.0)
        add_box(bm, 3, (0,  0.42, z_floor + h_body + 0.34), (w * 0.78, 0.10, 0.50))
        add_box(bm, 3, (0, -0.35, z_floor + h_body + 0.34), (w * 0.875, 1.25, 0.50), taper_top=0.92)
        # Steel rollbar behind cab
        add_box(bm, 2, (-0.74, 0.58, z_floor + h_body + 0.34), (0.08, 0.08, 0.72))
        add_box(bm, 2, ( 0.74, 0.58, z_floor + h_body + 0.34), (0.08, 0.08, 0.72))
        add_box(bm, 2, ( 0.0,  0.58, z_floor + h_body + 0.68), (1.56, 0.08, 0.08))

    else:  # utility_van
        w, l, h_body, wh_r, wh_w, wb_f, wb_r = 1.92, 4.75, 0.64, 0.36, 0.25, -1.42, 1.40
        z_floor = 0.38
        # Full-height boxy commercial van body
        add_box(bm, 0, (0, 0.0, z_floor + h_body * 0.5), (w, l, h_body), taper_top=0.98)
        add_box(bm, 0, (0, 0.12, z_floor + h_body + 0.48), (w * 0.94, l * 0.92, 0.96), taper_top=0.95)
        # Forward panoramic van windshield + front cab side windows
        add_box(bm, 3, (0, -l * 0.45, z_floor + h_body + 0.42), (w * 0.86, 0.12, 0.68), rot_x=-14.0)
        add_box(bm, 3, (0, -1.25, z_floor + h_body + 0.42), (w * 0.955, 1.35, 0.58))
        # Industrial side rub strips
        add_box(bm, 1, (-w * 0.49, 0.2, z_floor + 0.38), (0.06, l * 0.86, 0.12))
        add_box(bm, 1, ( w * 0.49, 0.2, z_floor + 0.38), (0.06, l * 0.86, 0.12))

    # Shared bumpers, grille, headlights (-Y front), taillights (+Y rear), side mirrors & license plates
    add_box(bm, 2, (0, -l * 0.5 - 0.04, z_floor + 0.12), (w * 0.98, 0.18, 0.20))
    add_box(bm, 2, (0,  l * 0.5 + 0.04, z_floor + 0.12), (w * 0.98, 0.18, 0.20))
    add_box(bm, 1, (0, -l * 0.5 - 0.01, z_floor + 0.34), (w * 0.52, 0.08, 0.22))
    # Headlights (front -Y)
    add_box(bm, 4, (-w * 0.36, -l * 0.5 - 0.01, z_floor + 0.36), (0.34, 0.08, 0.18))
    add_box(bm, 4, ( w * 0.36, -l * 0.5 - 0.01, z_floor + 0.36), (0.34, 0.08, 0.18))
    # Taillights (rear +Y)
    add_box(bm, 5, (-w * 0.36,  l * 0.5 + 0.01, z_floor + 0.38), (0.36, 0.08, 0.16))
    add_box(bm, 5, ( w * 0.36,  l * 0.5 + 0.01, z_floor + 0.38), (0.36, 0.08, 0.16))
    # Side mirrors
    add_box(bm, 1, (-w * 0.50, -0.62, z_floor + h_body + 0.10), (0.16, 0.12, 0.10))
    add_box(bm, 1, ( w * 0.50, -0.62, z_floor + h_body + 0.10), (0.16, 0.12, 0.10))

    mesh_body = bpy.data.meshes.new("Chassis")
    bm.to_mesh(mesh_body)
    bm.free()
    obj_body = bpy.data.objects.new("Chassis", mesh_body)
    for m in mat_list:
        obj_body.data.materials.append(m)
    bpy.context.scene.collection.objects.link(obj_body)

    # 4 named wheel objects with pivot at wheel center
    track = w * 0.46
    w_fl = build_wheel_obj("Wheel_FL", (-track, wb_f, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])
    w_fr = build_wheel_obj("Wheel_FR", ( track, wb_f, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])
    w_rl = build_wheel_obj("Wheel_RL", (-track, wb_r, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])
    w_rr = build_wheel_obj("Wheel_RR", ( track, wb_r, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])

    export_glb([obj_body, w_fl, w_fr, w_rl, w_rr], filename)


def build_motorcycle(filename: str, style: str, paint_rgb):
    """Build 3 distinct motorcycle archetypes facing -Y in Blender (+Z in Godot)."""
    clear_scene()
    mats = make_shared_mats(paint_rgb)
    mat_list = [
        mats["paint"], mats["trim"], mats["chrome"], mats["glass"],
        mats["headlight"], mats["taillight"], mats["seat"]
    ]
    # 0=paint, 1=trim, 2=chrome, 3=glass, 4=headlight, 5=taillight, 6=seat

    bm = bmesh.new()

    if style == "standard":
        wh_r, wh_w, wb_f, wb_r = 0.31, 0.12, -0.70, 0.68
        # Engine block + frame + exhaust pipe
        add_box(bm, 1, (0, 0.02, 0.42), (0.34, 0.56, 0.38))
        add_cyl(bm, 2, (0.20, 0.38, 0.30), 0.045, 0.055, 0.82, segs=8, rot_x=86.0)
        # Teardrop fuel tank + bench seat + rear fender
        add_box(bm, 0, (0, -0.22, 0.78), (0.32, 0.54, 0.24), taper_top=0.82)
        add_box(bm, 6, (0,  0.28, 0.74), (0.28, 0.68, 0.14))
        add_box(bm, 0, (0,  0.70, 0.66), (0.22, 0.36, 0.08), rot_x=-14.0)
        # Front forks + handlebars + round headlight
        add_cyl(bm, 2, (-0.11, -0.56, 0.64), 0.025, 0.025, 0.72, segs=8, rot_x=24.0)
        add_cyl(bm, 2, ( 0.11, -0.56, 0.64), 0.025, 0.025, 0.72, segs=8, rot_x=24.0)
        add_cyl(bm, 1, ( 0.0,  -0.44, 0.96), 0.02,  0.02,  0.74, segs=8, rot_y=90.0)
        add_cyl(bm, 4, ( 0.0,  -0.66, 0.86), 0.095, 0.085, 0.12, segs=12, rot_x=90.0)
        add_box(bm, 5, ( 0.0,   0.86, 0.68), (0.14, 0.06, 0.08))

    elif style == "sport":
        wh_r, wh_w, wb_f, wb_r = 0.31, 0.15, -0.74, 0.70
        # Full aerodynamic side fairings & sharp nose cowl
        add_box(bm, 0, (0, -0.18, 0.56), (0.44, 0.96, 0.44), taper_top=0.84)
        add_box(bm, 0, (0, -0.62, 0.76), (0.38, 0.42, 0.30), rot_x=22.0, taper_top=0.72)
        # Tinted aero windscreen
        add_box(bm, 3, (0, -0.56, 0.98), (0.32, 0.32, 0.22), rot_x=42.0)
        # Sculpted sport tank + sharp upswept tail
        add_box(bm, 0, (0, -0.16, 0.84), (0.36, 0.52, 0.22), taper_top=0.78)
        add_box(bm, 6, (0,  0.24, 0.78), (0.28, 0.44, 0.10))
        add_box(bm, 0, (0,  0.64, 0.86), (0.24, 0.56, 0.16), rot_x=-18.0, taper_top=0.76)
        # Twin forks + clip-on bars + angled exhaust
        add_cyl(bm, 2, (-0.12, -0.60, 0.60), 0.028, 0.028, 0.66, segs=8, rot_x=26.0)
        add_cyl(bm, 2, ( 0.12, -0.60, 0.60), 0.028, 0.028, 0.66, segs=8, rot_x=26.0)
        add_cyl(bm, 1, ( 0.0,  -0.44, 0.86), 0.02,  0.02,  0.66, segs=8, rot_y=90.0)
        add_cyl(bm, 2, ( 0.22,  0.42, 0.44), 0.045, 0.055, 0.78, segs=8, rot_x=72.0)
        # Dual aggressive sport headlights & LED taillight
        add_box(bm, 4, (-0.10, -0.82, 0.74), (0.12, 0.06, 0.08))
        add_box(bm, 4, ( 0.10, -0.82, 0.74), (0.12, 0.06, 0.08))
        add_box(bm, 5, ( 0.0,   0.92, 0.90), (0.16, 0.06, 0.06))

    else:  # scooter
        wh_r, wh_w, wb_f, wb_r = 0.24, 0.11, -0.60, 0.58
        # Step-through flat floorboard + front leg shield
        add_box(bm, 1, (0,  0.02, 0.26), (0.42, 0.74, 0.08))
        add_box(bm, 0, (0, -0.44, 0.60), (0.46, 0.22, 0.66), rot_x=-12.0, taper_top=0.86)
        # Rounded rear scooter cowl + wide commuter seat
        add_box(bm, 0, (0,  0.40, 0.52), (0.46, 0.76, 0.40), taper_top=0.88)
        add_box(bm, 6, (0,  0.34, 0.76), (0.36, 0.66, 0.14))
        # Handlebar nacelle + chrome rear rack
        add_box(bm, 0, (0, -0.44, 0.98), (0.34, 0.20, 0.16))
        add_cyl(bm, 1, (0, -0.44, 0.98), 0.02, 0.02, 0.68, segs=8, rot_y=90.0)
        add_box(bm, 2, (0,  0.84, 0.76), (0.28, 0.22, 0.05))
        # Classic scooter headlight & taillight
        add_cyl(bm, 4, (0, -0.55, 0.98), 0.085, 0.08, 0.08, segs=12, rot_x=90.0)
        add_box(bm, 5, (0,  0.79, 0.56), (0.14, 0.06, 0.10))

    mesh_body = bpy.data.meshes.new("Chassis")
    bm.to_mesh(mesh_body)
    bm.free()
    obj_body = bpy.data.objects.new("Chassis", mesh_body)
    for m in mat_list:
        obj_body.data.materials.append(m)
    bpy.context.scene.collection.objects.link(obj_body)

    w_f = build_wheel_obj("Wheel_Front", (0.0, wb_f, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])
    w_r = build_wheel_obj("Wheel_Rear",  (0.0, wb_r, wh_r), wh_r, wh_w, mats["tire"], mats["rim"])
    export_glb([obj_body, w_f, w_r], filename)


if __name__ == "__main__":
    # 5 Distinct Cars
    build_car("sedan_surya.glb",           "sedan",     (0.46, 0.08, 0.10))
    build_car("hatchback_kancil.glb",      "hatchback", (0.16, 0.42, 0.64))
    build_car("suv_merapi.glb",            "suv",       (0.18, 0.28, 0.22))
    build_car("pickup_bima.glb",           "pickup",    (0.68, 0.44, 0.14))
    build_car("utility_van_nusantara.glb", "van",       (0.76, 0.75, 0.72))

    # 3 Distinct Motorcycles
    build_motorcycle("moto_standard_satria.glb", "standard", (0.16, 0.22, 0.30))
    build_motorcycle("moto_sport_kilat.glb",     "sport",    (0.78, 0.14, 0.12))
    build_motorcycle("moto_scooter_vespa87.glb", "scooter",  (0.24, 0.56, 0.54))
    print("All 8 original MILESTONE 87 vehicles exported successfully.")
