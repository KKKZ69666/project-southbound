#!/usr/bin/env python3
"""Build sculpted, mobile-optimized 3D vegetation & vehicle GLB assets for MILESTONE 87:
  - assets/props/palm_tall.glb
  - assets/props/palm_curved.glb
  - assets/props/shade_tree_a.glb
  - assets/props/shade_tree_b.glb
  - assets/props/surya87_sedan.glb

Usage:
  ~/tools/blender-4.5.9-linux-x64/blender -b -P tools/world_pipeline/build_props.py
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "props")
TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "textures")
PREV_DIR = os.path.join(SCRIPT_DIR, "previews")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(PREV_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, color, roughness=0.7, metallic=0.0, emission=None,
             emission_strength=0.0, alpha=1.0, tex_rel=None):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if tex_rel:
        img_path = os.path.join(TEX_DIR, tex_rel)
        if os.path.exists(img_path):
            img = bpy.data.images.load(img_path, check_existing=True)
            if img.size[0] > 512:
                img.scale(512, 512)
            try:
                img.pack()
            except Exception:
                pass
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.85
            mix.inputs["B"].default_value = (*color, 1.0)
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


def export_glb(objs, out_path: str):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"Exported {out_path} ({os.path.getsize(out_path)/1024:.1f} KB)")


def render_preview(out_path: str, cam_loc, target_loc):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 480
    scene.render.filepath = out_path
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 42.0
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = Vector(cam_loc)
    cam.rotation_euler = (Vector(target_loc) - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.cameras.remove(cam_data)


# ============================================================================
# 1. SCULPTED TROPICAL PALM TREES (Tall & Curved variations)
# ============================================================================
def build_palm_tree(filename: str, height: float, lean_x: float, lean_y: float,
                    frond_count: int, seed_val: int):
    clear_scene()
    rng = random.Random(seed_val)

    bark_mat = make_mat("PalmBark", (0.58, 0.48, 0.38), roughness=0.92, tex_rel="bark/albedo.jpg")
    crown_mat = make_mat("PalmCrown", (0.24, 0.42, 0.16), roughness=0.78)
    coconut_mat = make_mat("Coconut", (0.34, 0.24, 0.12), roughness=0.72)
    frond_dark = make_mat("FrondDark", (0.18, 0.40, 0.14), roughness=0.70)
    frond_light = make_mat("FrondLight", (0.28, 0.52, 0.18), roughness=0.68)

    # --- Segmented curved trunk with subtle palm-ring ridges ---
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    segs = 16
    sides = 8
    rings = []
    top_center = Vector((0, 0, height))
    top_tangent = Vector((0, 0, 1))

    for i in range(segs + 1):
        t = i / float(segs)
        z = t * height
        # Smooth organic S/arc curve
        cx = lean_x * math.sin(t * math.pi * 0.72)
        cy = lean_y * (t ** 1.4)
        # Flared base, slender upper trunk, slight ring bulge every segment
        r = 0.34 * ((1.0 - t) ** 1.3) + 0.14
        if i > 0 and i < segs:
            r *= 1.04 if (i % 2 == 0) else 0.96
        center = Vector((cx, cy, z))
        if i == segs:
            top_center = center
        ring = []
        for s in range(sides):
            ang = 2.0 * math.pi * s / sides
            v = bm.verts.new((cx + math.cos(ang) * r, cy + math.sin(ang) * r, z))
            ring.append(v)
        rings.append(ring)

    for i in range(segs):
        for s in range(sides):
            s2 = (s + 1) % sides
            f = bm.faces.new((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]))
            f.smooth = True
            for loop in f.loops:
                u = (s if loop.vert in (rings[i][s], rings[i + 1][s]) else s + 1) / float(sides)
                v_coord = (i if loop.vert in (rings[i][s], rings[i][s2]) else i + 1) * 0.45
                loop[uv_layer].uv = (u, v_coord)

    trunk_mesh = bpy.data.meshes.new("PalmTrunk")
    bm.to_mesh(trunk_mesh)
    bm.free()
    trunk_obj = bpy.data.objects.new("PalmTrunk", trunk_mesh)
    trunk_obj.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(trunk_obj)

    objs = [trunk_obj]

    # --- Crownshaft + Coconuts ---
    bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.22,
                                         location=(top_center.x, top_center.y, top_center.z + 0.15))
    crown = bpy.context.active_object
    crown.name = "Crownshaft"
    crown.scale = (1.0, 1.0, 1.5)
    crown.data.materials.append(crown_mat)
    objs.append(crown)

    for c_i in range(4):
        ang = c_i * (math.pi * 0.5) + 0.3
        bpy.ops.mesh.primitive_uv_sphere_add(
            segments=7, ring_count=5, radius=0.13,
            location=(top_center.x + math.cos(ang) * 0.22, top_center.y + math.sin(ang) * 0.22, top_center.z - 0.10)
        )
        nut = bpy.context.active_object
        nut.name = f"Coconut_{c_i}"
        nut.data.materials.append(coconut_mat)
        objs.append(nut)

    # --- Sculpted Arched Palm Fronds with V-shaped serrated leaflets ---
    frond_bm = bmesh.new()
    for f_idx in range(frond_count):
        tier = 0 if f_idx < frond_count // 2 else 1
        base_az = (f_idx / float(frond_count)) * 2.0 * math.pi + rng.uniform(-0.18, 0.18)
        frond_len = rng.uniform(2.7, 3.4) if tier == 0 else rng.uniform(2.1, 2.7)
        start_pitch = rng.uniform(0.32, 0.52) if tier == 1 else rng.uniform(0.08, 0.24)
        droop = rng.uniform(1.15, 1.55) if tier == 0 else rng.uniform(0.75, 1.05)

        dir_xy = Vector((math.cos(base_az), math.sin(base_az), 0.0))
        side_xy = Vector((-math.sin(base_az), math.cos(base_az), 0.0))
        origin = top_center + Vector((0, 0, 0.28 if tier == 1 else 0.14))

        n_seg = 9
        spine_pts = []
        for k in range(n_seg + 1):
            u = k / float(n_seg)
            dist = u * frond_len
            z_off = dist * math.tan(start_pitch) - droop * (u ** 2.15)
            spine_pts.append(origin + dir_xy * dist + Vector((0, 0, z_off)))

        # Build angled V-trough leaflet blades along both sides of the spine
        for k in range(n_seg):
            u0 = k / float(n_seg)
            u1 = (k + 1) / float(n_seg)
            # Width tapers smoothly: narrow at stem, wide in middle, pointed at tip
            w0 = 0.58 * math.sin(math.pi * (u0 ** 0.75)) + 0.05
            w1 = 0.58 * math.sin(math.pi * (u1 ** 0.75)) + 0.02
            p0 = spine_pts[k]
            p1 = spine_pts[k + 1]
            # Drooping leaflet outer edge (-Z fold)
            l0 = p0 + side_xy * w0 - Vector((0, 0, w0 * 0.42))
            l1 = p1 + side_xy * w1 - Vector((0, 0, w1 * 0.42))
            r0 = p0 - side_xy * w0 - Vector((0, 0, w0 * 0.42))
            r1 = p1 - side_xy * w1 - Vector((0, 0, w1 * 0.42))

            v_p0 = frond_bm.verts.new(p0)
            v_p1 = frond_bm.verts.new(p1)
            v_l0 = frond_bm.verts.new(l0)
            v_l1 = frond_bm.verts.new(l1)
            v_r0 = frond_bm.verts.new(r0)
            v_r1 = frond_bm.verts.new(r1)

            fl = frond_bm.faces.new((v_p0, v_p1, v_l1, v_l0))
            fr = frond_bm.faces.new((v_p0, v_r0, v_r1, v_p1))
            fl.material_index = tier
            fr.material_index = tier
            fl.smooth = True
            fr.smooth = True

    frond_mesh = bpy.data.meshes.new("PalmFronds")
    frond_bm.to_mesh(frond_mesh)
    frond_bm.free()
    frond_obj = bpy.data.objects.new("PalmFronds", frond_mesh)
    frond_obj.data.materials.append(frond_dark)
    frond_obj.data.materials.append(frond_light)
    bpy.context.scene.collection.objects.link(frond_obj)
    objs.append(frond_obj)

    export_glb(objs, os.path.join(OUT_DIR, filename))
    render_preview(
        os.path.join(PREV_DIR, filename.replace(".glb", ".png")),
        cam_loc=(0.0, -11.5, height * 0.55),
        target_loc=(0.0, 0.0, height * 0.52),
    )


# ============================================================================
# 2. SCULPTED BROADLEAF TROPICAL SHADE TREES
# ============================================================================
def build_shade_tree(filename: str, seed_val: int, height_mul: float = 1.0):
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_mat("TreeBark", (0.48, 0.38, 0.30), roughness=0.94, tex_rel="bark/albedo.jpg")
    leaf_a = make_mat("LeafDeep", (0.16, 0.38, 0.14), roughness=0.82)
    leaf_b = make_mat("LeafSun", (0.26, 0.48, 0.18), roughness=0.80)

    objs = []
    # Main trunk + 4 forked branches
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.38, radius2=0.20, depth=3.2 * height_mul,
                                    location=(0, 0, 1.6 * height_mul))
    trunk = bpy.context.active_object
    trunk.name = "Trunk"
    trunk.data.materials.append(bark_mat)
    objs.append(trunk)

    branch_tips = []
    for i in range(4):
        az = i * (math.pi * 0.5) + rng.uniform(-0.3, 0.3)
        blen = rng.uniform(1.8, 2.4) * height_mul
        tilt = rng.uniform(0.45, 0.68)
        base = Vector((0, 0, 2.6 * height_mul))
        dir_v = Vector((math.cos(az) * math.sin(tilt), math.sin(az) * math.sin(tilt), math.cos(tilt)))
        mid = base + dir_v * (blen * 0.5)
        tip = base + dir_v * blen
        branch_tips.append(tip)

        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.14, radius2=0.06, depth=blen, location=mid)
        br = bpy.context.active_object
        br.name = f"Branch_{i}"
        br.rotation_euler = dir_v.to_track_quat("Z", "Y").to_euler()
        br.data.materials.append(bark_mat)
        objs.append(br)

    # Organic sculpted foliage clusters (displaced icospheres around branch tips + crown)
    cluster_centers = [Vector((0, 0, 4.9 * height_mul))] + [t + Vector((0, 0, 0.45)) for t in branch_tips]
    for i, ctr in enumerate(cluster_centers):
        rad = (2.0 if i == 0 else rng.uniform(1.35, 1.75)) * height_mul
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=rad, location=ctr)
        cl = bpy.context.active_object
        cl.name = f"Foliage_{i}"
        cl.scale = (rng.uniform(0.95, 1.2), rng.uniform(0.95, 1.2), rng.uniform(0.68, 0.85))
        # Organic vertex displacement so canopy looks like real sculpted leaves, not balls
        for v in cl.data.vertices:
            n = math.sin(v.co.x * 3.1 + i) * math.cos(v.co.y * 3.7) * math.sin(v.co.z * 2.9)
            v.co *= (1.0 + 0.16 * n)
        cl.data.materials.append(leaf_a if i % 2 == 0 else leaf_b)
        objs.append(cl)

    export_glb(objs, os.path.join(OUT_DIR, filename))
    render_preview(
        os.path.join(PREV_DIR, filename.replace(".glb", ".png")),
        cam_loc=(0.0, -9.5, 3.6),
        target_loc=(0.0, 0.0, 3.2),
    )


# ============================================================================
# 3. SCULPTED SURYA 87 COMPACT SEDAN (Exterior + Visible Interior + RHD)
# ============================================================================
def build_surya87_sedan(filename: str):
    clear_scene()
    paint = make_mat("CarPaintMaroon", (0.58, 0.12, 0.10), roughness=0.22, metallic=0.52)
    trim = make_mat("CarTrimDark", (0.10, 0.11, 0.12), roughness=0.65, metallic=0.15)
    chrome = make_mat("CarChrome", (0.85, 0.87, 0.90), roughness=0.16, metallic=0.92)
    glass = make_mat("CarGlass", (0.14, 0.22, 0.28), roughness=0.08, metallic=0.2, alpha=0.45)
    interior = make_mat("CarInterior", (0.16, 0.15, 0.14), roughness=0.85)
    seat_mat = make_mat("CarSeat", (0.28, 0.24, 0.20), roughness=0.82)
    tire_mat = make_mat("TireRubber", (0.09, 0.09, 0.10), roughness=0.88)
    rim_mat = make_mat("AlloyRim", (0.76, 0.78, 0.82), roughness=0.24, metallic=0.85)
    headlight = make_mat("Headlight", (1.0, 0.96, 0.82), roughness=0.1, emission=(1.0, 0.94, 0.75), emission_strength=1.2)
    taillight = make_mat("Taillight", (0.88, 0.10, 0.08), roughness=0.15, emission=(0.95, 0.12, 0.08), emission_strength=1.0)
    plate_mat = make_mat("LicensePlate", (0.08, 0.08, 0.09), roughness=0.5)

    objs = []

    def add_part(name, size, loc, mat, rot_deg=(0, 0, 0), bevel=0.0):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        o = bpy.context.active_object
        o.name = name
        o.scale = size
        o.rotation_euler = tuple(math.radians(a) for a in rot_deg)
        bpy.ops.object.transform_apply(scale=True)
        if bevel > 0.0:
            mod = o.modifiers.new("Bevel", "BEVEL")
            mod.width = bevel
            mod.segments = 2
            bpy.ops.object.modifier_apply(modifier="Bevel")
        o.data.materials.append(mat)
        objs.append(o)
        return o

    # Forward in Blender is -Y (exports to +Z in Godot!)
    # Sculpted lower body (hood, doors/cabin sides, trunk) with smooth bevels
    add_part("Hood", (1.76, 1.32, 0.56), (0.0, -1.42, 0.64), paint, rot_deg=(-4.0, 0, 0), bevel=0.07)
    add_part("LowerBodyMid", (1.82, 1.75, 0.58), (0.0, 0.05, 0.62), paint, bevel=0.06)
    add_part("Trunk", (1.74, 1.02, 0.56), (0.0, 1.40, 0.66), paint, rot_deg=(3.0, 0, 0), bevel=0.07)
    add_part("RockerSkirt", (1.84, 3.92, 0.16), (0.0, 0.02, 0.34), trim, bevel=0.02)

    # Bumpers, grille & license plates
    add_part("FrontBumper", (1.82, 0.24, 0.24), (0.0, -2.10, 0.44), trim, bevel=0.04)
    add_part("RearBumper", (1.80, 0.24, 0.26), (0.0, 1.96, 0.46), trim, bevel=0.04)
    add_part("FrontGrille", (0.86, 0.08, 0.22), (0.0, -2.08, 0.72), trim, bevel=0.01)
    add_part("GrilleTrim", (0.90, 0.06, 0.04), (0.0, -2.11, 0.72), chrome)
    add_part("PlateFront", (0.44, 0.03, 0.14), (0.0, -2.22, 0.44), plate_mat)
    add_part("PlateRear", (0.44, 0.03, 0.14), (0.0, 2.08, 0.50), plate_mat)

    # Headlights & Taillights
    for sx in (-0.64, 0.64):
        add_part(f"Headlight_{sx}", (0.36, 0.10, 0.18), (sx, -2.06, 0.74), headlight, bevel=0.02)
        add_part(f"Taillight_{sx}", (0.42, 0.10, 0.18), (sx, 1.92, 0.76), taillight, bevel=0.02)
        add_part(f"SideMirror_{sx}", (0.18, 0.12, 0.10), (sx * 1.52, -0.62, 1.02), paint, bevel=0.02)

    # Roof & A/B/C pillars (sloped cleanly inward to meet roof!)
    add_part("Roof", (1.46, 1.56, 0.08), (0.0, 0.14, 1.44), paint, bevel=0.03)
    for sx in (-0.69, 0.69):
        add_part(f"PillarA_{sx}", (0.07, 0.08, 0.66), (sx, -0.74, 1.17), paint, rot_deg=(-28.0, 0, 0))
        add_part(f"PillarB_{sx}", (0.07, 0.09, 0.54), (sx, 0.10, 1.17), trim)
        add_part(f"PillarC_{sx}", (0.08, 0.12, 0.62), (sx, 0.96, 1.17), paint, rot_deg=(24.0, 0, 0))

    # Tinted windows (sloped windshield, rear glass, side glass)
    add_part("Windshield", (1.36, 0.03, 0.64), (0.0, -0.75, 1.17), glass, rot_deg=(-28.0, 0, 0))
    add_part("RearWindow", (1.36, 0.03, 0.60), (0.0, 0.97, 1.17), glass, rot_deg=(24.0, 0, 0))
    for sx in (-0.70, 0.70):
        add_part(f"SideGlass_{sx}", (0.03, 1.42, 0.46), (sx, 0.12, 1.16), glass)

    # Interior cabin: dashboard, right-hand-drive steering wheel, front seats & rear bench
    add_part("Dashboard", (1.52, 0.42, 0.34), (0.0, -0.68, 0.86), interior, bevel=0.03)
    # Indonesian Right-Hand Drive (driver on -X in Blender = +X? Wait: character faces -Y, left=+X, right=-X!)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.022, location=(-0.38, -0.44, 0.96))
    wheel = bpy.context.active_object
    wheel.name = "SteeringWheel"
    wheel.rotation_euler = (math.radians(70.0), 0.0, 0.0)
    wheel.data.materials.append(trim)
    objs.append(wheel)

    for sx in (-0.38, 0.38):
        add_part(f"SeatBase_{sx}", (0.48, 0.48, 0.14), (sx, -0.05, 0.52), seat_mat, bevel=0.03)
        add_part(f"SeatBack_{sx}", (0.46, 0.14, 0.58), (sx, 0.18, 0.82), seat_mat, rot_deg=(-12.0, 0, 0), bevel=0.03)
    add_part("RearBench", (1.42, 0.48, 0.18), (0.0, 0.68, 0.54), seat_mat, bevel=0.03)
    add_part("RearBack", (1.42, 0.16, 0.54), (0.0, 0.92, 0.84), seat_mat, rot_deg=(-14.0, 0, 0), bevel=0.03)

    # 4 Detailed Wheels (tire + recessed alloy rim) seated cleanly on Z = 0.0
    for wx in (-0.86, 0.86):
        for wy in (-1.30, 1.24):
            bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.33, depth=0.22, location=(wx, wy, 0.33))
            tire = bpy.context.active_object
            tire.name = f"Tire_{wx}_{wy}"
            tire.rotation_euler = (0.0, math.radians(90.0), 0.0)
            tire.data.materials.append(tire_mat)
            objs.append(tire)

            rim_x = wx + (0.02 if wx > 0 else -0.02)
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.21, depth=0.21, location=(rim_x, wy, 0.33))
            rim = bpy.context.active_object
            rim.name = f"Rim_{wx}_{wy}"
            rim.rotation_euler = (0.0, math.radians(90.0), 0.0)
            rim.data.materials.append(rim_mat)
            objs.append(rim)

    export_glb(objs, os.path.join(OUT_DIR, filename))
    render_preview(
        os.path.join(PREV_DIR, filename.replace(".glb", ".png")),
        cam_loc=(3.4, -4.4, 2.0),
        target_loc=(0.0, 0.0, 0.72),
    )


def main():
    build_palm_tree("palm_tall.glb", height=9.4, lean_x=0.55, lean_y=0.25, frond_count=14, seed_val=101)
    build_palm_tree("palm_curved.glb", height=7.8, lean_x=-1.10, lean_y=0.45, frond_count=12, seed_val=202)
    build_shade_tree("shade_tree_a.glb", seed_val=303, height_mul=1.05)
    build_shade_tree("shade_tree_b.glb", seed_val=404, height_mul=0.92)
    build_surya87_sedan("surya87_sedan.glb")


if __name__ == "__main__":
    main()
