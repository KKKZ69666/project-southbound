#!/usr/bin/env python3
"""Build dense, multi-layered alpha-cutout 3D foliage trees, bushes, ferns & 3D grass clumps
for MILESTONE 87 Stage 2.2 (Android-optimized glTF/GLB with packed 512px RGBA textures).

Usage:
  ~/tools/blender-4.5.9-linux-x64/blender -b -P tools/world_pipeline/build_dense_foliage_props.py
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
FOL_DIR = os.path.join(TEX_DIR, "foliage")
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_bark_mat(name: str, tint=(0.48, 0.38, 0.28)):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.92
    img_path = os.path.join(TEX_DIR, "bark", "albedo.jpg")
    nrm_256 = os.path.join(TEX_DIR, "bark", "normal_256.jpg")
    nrm_path = nrm_256 if os.path.exists(nrm_256) else os.path.join(TEX_DIR, "bark", "normal.jpg")
    if os.path.exists(img_path):
        img = bpy.data.images.load(img_path, check_existing=True)
        if img.size[0] > 256:
            img.scale(256, 256)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 0.85
        mix.inputs["B"].default_value = (*tint, 1.0)
        nt.links.new(tex.outputs["Color"], mix.inputs["A"])
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*tint, 1.0)
    if os.path.exists(nrm_path):
        nimg = bpy.data.images.load(nrm_path, check_existing=True)
        if nimg.size[0] > 256:
            nimg.scale(256, 256)
        nimg.colorspace_settings.name = "Non-Color"
        nimg.pack()
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = nimg
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 1.15
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_alpha_card_mat(name: str, png_name: str, tint=(1.0, 1.0, 1.0)):
    """Alpha-cutout (CLIP) double-sided foliage material for crisp zero-overdraw Android rendering."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    if hasattr(mat, "blend_method"):
        mat.blend_method = "CLIP"
    if hasattr(mat, "alpha_threshold"):
        mat.alpha_threshold = 0.42
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.84
    bsdf.inputs["Specular IOR Level"].default_value = 0.22

    img_path = os.path.join(FOL_DIR, png_name)
    img = bpy.data.images.load(img_path, check_existing=True)
    img.pack()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["B"].default_value = (*tint, 1.0)
    nt.links.new(tex.outputs["Color"], mix.inputs["A"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    return mat


def add_organic_tube(bm, uv_l, points, radii, segs: int = 8, uv_v_scale: float = 0.72, root_flare: bool = False):
    """Build a UV-mapped curved organic trunk or branch with optional 5-lobe flared root buttresses."""
    rings = []
    v_acc = 0.0
    v_coords = [0.0]
    for i in range(1, len(points)):
        v_acc += (points[i] - points[i - 1]).length * uv_v_scale
        v_coords.append(v_acc)

    for idx, (pt, rad) in enumerate(zip(points, radii)):
        if idx == 0:
            tangent = (points[1] - points[0]).normalized()
        elif idx == len(points) - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[idx + 1] - points[idx - 1]).normalized()
        up_ref = Vector((1.0, 0.0, 0.0)) if abs(tangent.z) > 0.92 else Vector((0.0, 0.0, 1.0))
        side_a = tangent.cross(up_ref).normalized()
        side_b = tangent.cross(side_a).normalized()
        ring = []
        for s in range(segs):
            ang = (s / float(segs)) * math.tau
            r_use = rad
            if root_flare and idx <= 1:
                flare_t = 1.0 if idx == 0 else 0.42
                lobe = 1.0 + (0.28 + 0.16 * math.cos(ang * 5.0)) * flare_t
                r_use *= lobe
            pos = pt + (side_a * math.cos(ang) + side_b * math.sin(ang)) * r_use
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    for idx in range(len(rings) - 1):
        for s in range(segs):
            ns = (s + 1) % segs
            f = bm.faces.new([rings[idx][s], rings[idx][ns], rings[idx + 1][ns], rings[idx + 1][s]])
            f.smooth = True
            u0 = s / float(segs)
            u1 = (s + 1) / float(segs)
            v0 = v_coords[idx]
            v1 = v_coords[idx + 1]
            for loop, uv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
                loop[uv_l].uv = uv


def add_uv_card(bm, uv_layer, center: Vector, rot_mat: Matrix, width: float, height: float, bend: float = 0.18):
    """Add a slightly curved 2-quad foliage card with full 0..1 UV mapping."""
    hw = width * 0.5
    pts_local = [
        Vector((-hw, 0.0, 0.0)),
        Vector((hw, 0.0, 0.0)),
        Vector((-hw, bend * width, height * 0.5)),
        Vector((hw, bend * width, height * 0.5)),
        Vector((-hw * 0.9, -bend * width * 0.3, height)),
        Vector((hw * 0.9, -bend * width * 0.3, height)),
    ]
    uvs = [(0.0, 0.0), (1.0, 0.0), (0.0, 0.5), (1.0, 0.5), (0.0, 1.0), (1.0, 1.0)]
    verts = [bm.verts.new(center + (rot_mat @ p)) for p in pts_local]
    for quad_idx in [(0, 1, 3, 2), (2, 3, 5, 4)]:
        f = bm.faces.new([verts[i] for i in quad_idx])
        for loop, idx in zip(f.loops, quad_idx):
            loop[uv_layer].uv = uvs[idx]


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


def build_pine_tree(filename: str, seed_val: int = 101):
    """Tall organic highland conifer with UV-mapped bark trunk, flared roots & 76 layered pine-needle boughs."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_bark_mat("PineBark", (0.42, 0.30, 0.21))
    bough_mat = make_alpha_card_mat("PineBoughs", "leaf_pine_bough.png", (0.94, 0.98, 0.88))

    # Organic gently curved UV-mapped bark trunk with flared root buttresses
    bm_t = bmesh.new()
    uv_t = bm_t.loops.layers.uv.new("UVMap")
    trunk_pts = []
    trunk_rads = []
    height = 13.0
    for i in range(9):
        t = i / 8.0
        ox = math.sin(t * math.pi * 1.1) * 0.18
        oy = math.cos(t * math.pi * 0.9) * 0.12 - 0.12
        trunk_pts.append(Vector((ox, oy, height * t)))
        trunk_rads.append(0.38 * (1.0 - 0.84 * t))
    add_organic_tube(bm_t, uv_t, trunk_pts, trunk_rads, segs=9, uv_v_scale=0.70, root_flare=True)

    mesh_t = bpy.data.meshes.new("PineTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("PineTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # 76 radiating & drooping pine-bough cards across 10 dense vertical tiers
    bm_f = bmesh.new()
    uv_l = bm_f.loops.layers.uv.new("UVMap")
    tiers = [
        (2.1, 3.8, 10), (3.3, 3.5, 10), (4.5, 3.2, 9), (5.7, 2.85, 9), (6.9, 2.5, 8),
        (8.1, 2.1, 8), (9.2, 1.72, 7), (10.3, 1.35, 6), (11.3, 0.98, 5), (12.2, 0.68, 4),
    ]
    for z_h, length, count in tiers:
        t_h = z_h / height
        cx = math.sin(t_h * math.pi * 1.1) * 0.18
        cy = math.cos(t_h * math.pi * 0.9) * 0.12 - 0.12
        base_yaw = rng.uniform(0, math.tau)
        for i in range(count):
            ang = base_yaw + (i / float(count)) * math.tau + rng.uniform(-0.22, 0.22)
            droop = math.radians(rng.uniform(68.0, 92.0))
            roll = math.radians(rng.uniform(-16.0, 16.0))
            rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(droop, 4, "X") @ Matrix.Rotation(roll, 4, "Y")
            pos = Vector((cx, cy, z_h + rng.uniform(-0.20, 0.20)))
            add_uv_card(bm_f, uv_l, pos, rot, length * 1.20, length * 1.28, bend=0.18)

    mesh_f = bpy.data.meshes.new("PineFoliage")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("PineFoliage", mesh_f)
    obj_f.data.materials.append(bough_mat)
    bpy.context.scene.collection.objects.link(obj_f)
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_leafy_canopy_tree(filename: str, png_name: str, trunk_h: float, canopy_r: float,
                            card_count: int, tint, seed_val: int):
    """Organic branching broadleaf/tropical tree with UV-mapped bark, flared roots, forked limbs & dense layered canopy."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_bark_mat("TreeBark", (0.48, 0.38, 0.28))
    leaf_mat = make_alpha_card_mat("TreeLeaves", png_name, tint)

    bm_t = bmesh.new()
    uv_t = bm_t.loops.layers.uv.new("UVMap")

    # Curved UV-mapped main trunk with 5-lobe flared roots at ground contact
    lean_x = rng.uniform(-0.35, 0.35)
    lean_y = rng.uniform(-0.35, 0.35)
    trunk_pts = []
    trunk_rads = []
    for i in range(7):
        t = i / 6.0
        px = lean_x * (t * t) + math.sin(t * math.pi) * 0.14
        py = lean_y * (t * t) + math.cos(t * math.pi * 0.8) * 0.10 - 0.10
        trunk_pts.append(Vector((px, py, trunk_h * t)))
        trunk_rads.append(0.36 * (1.0 - 0.46 * t))
    add_organic_tube(bm_t, uv_t, trunk_pts, trunk_rads, segs=9, uv_v_scale=0.78, root_flare=True)

    crown_origin = trunk_pts[-1]
    branch_tips = [crown_origin + Vector((0.0, 0.0, canopy_r * 0.55))]

    # 6 curved primary limbs + 12 forked secondary branches so tree structure looks real from underneath
    num_limbs = 6
    for b_idx in range(num_limbs):
        a = (b_idx / float(num_limbs)) * math.tau + rng.uniform(-0.25, 0.25)
        start_idx = 4 if (b_idx % 2 == 0) else 5
        b_start = trunk_pts[start_idx]
        blen = canopy_r * rng.uniform(0.82, 1.15)
        elev = rng.uniform(0.42, 0.76)
        dir_v = Vector((math.cos(a) * math.cos(elev), math.sin(a) * math.cos(elev), math.sin(elev))).normalized()
        b_mid = b_start + dir_v * (blen * 0.52) + Vector((0.0, 0.0, 0.24))
        b_end = b_start + dir_v * blen + Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0.18))
        add_organic_tube(bm_t, uv_t, [b_start, b_mid, b_end], [0.16, 0.11, 0.055], segs=6, uv_v_scale=0.85, root_flare=False)
        branch_tips.append(b_end)

        # Forked secondary sub-branches
        for sub_side in (-1.0, 1.0):
            sa = a + sub_side * rng.uniform(0.42, 0.68)
            s_elev = rng.uniform(0.28, 0.72)
            s_dir = Vector((math.cos(sa) * math.cos(s_elev), math.sin(sa) * math.cos(s_elev), math.sin(s_elev))).normalized()
            s_len = blen * rng.uniform(0.48, 0.68)
            s_end = b_mid + s_dir * s_len
            add_organic_tube(bm_t, uv_t, [b_mid, (b_mid + s_end) * 0.5 + Vector((0, 0, 0.12)), s_end], [0.095, 0.065, 0.03], segs=5, uv_v_scale=0.95, root_flare=False)
            branch_tips.append(s_end)

    mesh_t = bpy.data.meshes.new("TreeTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("TreeTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # Dense, volumetric overlapping alpha-cutout leaf clusters hugging all primary & secondary branch tips
    bm_f = bmesh.new()
    uv_l = bm_f.loops.layers.uv.new("UVMap")
    for i in range(card_count):
        tip = branch_tips[i % len(branch_tips)]
        offset = Vector((
            rng.uniform(-canopy_r * 0.44, canopy_r * 0.44),
            rng.uniform(-canopy_r * 0.44, canopy_r * 0.44),
            rng.uniform(-canopy_r * 0.28, canopy_r * 0.40),
        ))
        rot = Euler((
            rng.uniform(-0.85, 0.85),
            rng.uniform(-0.85, 0.85),
            rng.uniform(0, math.tau)
        )).to_matrix().to_4x4()
        sz = canopy_r * rng.uniform(0.68, 1.02)
        add_uv_card(bm_f, uv_l, tip + offset - Vector((0, 0, sz * 0.36)), rot, sz, sz, bend=0.22)

    mesh_f = bpy.data.meshes.new("TreeCanopy")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("TreeCanopy", mesh_f)
    obj_f.data.materials.append(leaf_mat)
    bpy.context.scene.collection.objects.link(obj_f)
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_bush_or_shrub(filename: str, png_name: str, radius: float, height: float,
                        card_count: int, tint, seed_val: int):
    """Dense multi-card leafy bush/shrub cluster."""
    clear_scene()
    rng = random.Random(seed_val)
    mat = make_alpha_card_mat("BushLeaves", png_name, tint)
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    for i in range(card_count):
        ang = (i / float(card_count)) * math.tau + rng.uniform(-0.25, 0.25)
        r = rng.uniform(0.0, radius * 0.55)
        pos = Vector((math.cos(ang) * r, math.sin(ang) * r, rng.uniform(-0.08, height * 0.15)))
        rot = Matrix.Rotation(ang + rng.uniform(-0.4, 0.4), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.45, 0.45), 4, "X")
        w = radius * rng.uniform(0.95, 1.45)
        h = height * rng.uniform(0.85, 1.25)
        add_uv_card(bm, uv_l, pos, rot, w, h, bend=0.22)

    mesh = bpy.data.meshes.new("ShrubMesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("ShrubMesh", mesh)
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    export_glb([obj], os.path.join(OUT_DIR, filename))


def build_grass_or_fern_clump(filename: str, png_name: str, spread: float, card_w: float,
                              card_h: float, card_count: int, arch_deg: float, seed_val: int):
    """Dense 3D crossed/fanned grass blade or fern frond clump for MultiMesh ground cover."""
    clear_scene()
    rng = random.Random(seed_val)
    mat = make_alpha_card_mat("GroundVegMat", png_name, (1.0, 1.0, 1.0))
    bm = bmesh.new()
    uv_l = bm.loops.layers.uv.new("UVMap")
    for i in range(card_count):
        ang = (i / float(card_count)) * math.tau + rng.uniform(-0.25, 0.25)
        r = rng.uniform(0.0, spread)
        pos = Vector((math.cos(ang) * r, math.sin(ang) * r, -0.05))
        tilt = math.radians(rng.uniform(-arch_deg, arch_deg))
        rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        w = card_w * rng.uniform(0.82, 1.22)
        h = card_h * rng.uniform(0.78, 1.25)
        add_uv_card(bm, uv_l, pos, rot, w, h, bend=0.16)

    mesh = bpy.data.meshes.new("GrassClump")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("GrassClump", mesh)
    obj.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    export_glb([obj], os.path.join(OUT_DIR, filename))


def build_palm_tree(filename: str, height: float, lean: float, seed_val: int):
    """Tall tropical palm with curved Bark014 trunk, coconuts & 16 feathery drooping palm fronds."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_bark_mat("PalmBark", (0.48, 0.36, 0.25))
    frond_mat = make_alpha_card_mat("PalmFronds", "leaf_palm_frond.png", (0.94, 0.96, 0.86))
    coco_mat = bpy.data.materials.new("CoconutMat")
    coco_mat.use_nodes = True
    coco_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.28, 0.18, 0.10, 1.0)
    coco_mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.82

    # Segmented curved ringed palm trunk
    bm_t = bmesh.new()
    uv_t = bm_t.loops.layers.uv.new("UVMap")
    segs_v = 10
    segs_r = 8
    rings = []
    top_pos = Vector((0.0, 0.0, height))
    for v in range(segs_v + 1):
        t = v / float(segs_v)
        z = height * t
        # Graceful organic curve
        cx = lean * (t * t) * 1.15 + math.sin(t * math.pi) * lean * 0.25
        cy = lean * 0.22 * math.sin(t * math.pi)
        r = 0.30 * (1.0 - 0.56 * t) + (0.04 if v == 0 else 0.0)
        if v == segs_v:
            top_pos = Vector((cx, cy, z))
        ring = []
        for s in range(segs_r):
            a = (s / float(segs_r)) * math.tau
            ring.append(bm_t.verts.new((cx + math.cos(a) * r, cy + math.sin(a) * r, z)))
        rings.append(ring)

    for v in range(segs_v):
        for s in range(segs_r):
            ns = (s + 1) % segs_r
            f = bm_t.faces.new([rings[v][s], rings[v][ns], rings[v + 1][ns], rings[v + 1][s]])
            u0 = s / float(segs_r)
            u1 = (s + 1) / float(segs_r)
            v0 = v * 0.85
            v1 = (v + 1) * 0.85
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_t].uv = uv

    mesh_t = bpy.data.meshes.new("PalmTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("PalmTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # Small coconut cluster tucked under crown
    bm_c = bmesh.new()
    for i in range(5):
        a = (i / 5.0) * math.tau + 0.3
        cpos = top_pos + Vector((math.cos(a) * 0.22, math.sin(a) * 0.22, -0.18))
        bmesh.ops.create_icosphere(bm_c, subdivisions=1, radius=0.12, matrix=Matrix.Translation(cpos))
    mesh_c = bpy.data.meshes.new("PalmCoconuts")
    bm_c.to_mesh(mesh_c)
    bm_c.free()
    obj_c = bpy.data.objects.new("PalmCoconuts", mesh_c)
    obj_c.data.materials.append(coco_mat)
    bpy.context.scene.collection.objects.link(obj_c)

    # 16 gracefully arching pinnate alpha-cutout palm fronds (upper upright tier + lower drooping tier)
    bm_f = bmesh.new()
    uv_l = bm_f.loops.layers.uv.new("UVMap")
    for tier_idx, (count, pitch_min, pitch_max, flen, fw, z_off) in enumerate([
        (9, 76.0, 102.0, 3.35, 1.55, -0.05),  # Lower sweeping/drooping fronds
        (7, 42.0, 68.0,  2.85, 1.35,  0.12),  # Upper arching crown fronds
    ]):
        base_yaw = rng.uniform(0.0, math.tau)
        for i in range(count):
            ang = base_yaw + (i / float(count)) * math.tau + rng.uniform(-0.18, 0.18)
            pitch = math.radians(rng.uniform(pitch_min, pitch_max))
            roll = math.radians(rng.uniform(-12.0, 12.0))
            rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Rotation(roll, 4, "Y")
            # Arched 3-quad frond that curves gracefully downward at the tip
            hw = fw * 0.5
            pts = [
                Vector((-hw * 0.55, 0.0, 0.0)),
                Vector(( hw * 0.55, 0.0, 0.0)),
                Vector((-hw,        0.32, flen * 0.38)),
                Vector(( hw,        0.32, flen * 0.38)),
                Vector((-hw * 0.92, 0.14, flen * 0.72)),
                Vector(( hw * 0.92, 0.14, flen * 0.72)),
                Vector((-hw * 0.45,-0.55, flen)),
                Vector(( hw * 0.45,-0.55, flen)),
            ]
            uvs = [
                (0.0, 0.0), (1.0, 0.0),
                (0.0, 0.38), (1.0, 0.38),
                (0.0, 0.72), (1.0, 0.72),
                (0.0, 1.0), (1.0, 1.0),
            ]
            origin = top_pos + Vector((0.0, 0.0, z_off))
            verts = [bm_f.verts.new(origin + (rot @ p)) for p in pts]
            for q in [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6)]:
                f = bm_f.faces.new([verts[idx] for idx in q])
                for loop, idx in zip(f.loops, q):
                    loop[uv_l].uv = uvs[idx]

    mesh_f = bpy.data.meshes.new("PalmFronds")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("PalmFronds", mesh_f)
    obj_f.data.materials.append(frond_mat)
    bpy.context.scene.collection.objects.link(obj_f)
    export_glb([obj_t, obj_c, obj_f], os.path.join(OUT_DIR, filename))


if __name__ == "__main__":
    # Upgraded dense leafy trees (UV-mapped bark, flared roots, forked limbs & thick canopies) + feathery palms!
    build_palm_tree("palm_tall.glb", 9.6, 0.45, 501)
    build_palm_tree("palm_curved.glb", 8.4, 1.85, 502)
    build_pine_tree("pine_tree.glb", 101)
    build_leafy_canopy_tree("shade_tree_a.glb", "leaf_broadleaf.png", 3.6, 3.0, 74, (0.94, 1.0, 0.88), 201)
    build_leafy_canopy_tree("shade_tree_b.glb", "leaf_tropical.png", 4.1, 3.3, 80, (0.88, 0.98, 0.84), 202)
    build_leafy_canopy_tree("tropical_canopy_tree.glb", "leaf_tropical.png", 4.6, 4.0, 88, (0.88, 1.0, 0.82), 203)
    build_leafy_canopy_tree("bush_tree.glb", "leaf_broadleaf.png", 2.4, 2.7, 68, (0.96, 0.96, 0.78), 204)

    # Dense leafy bushes & shrubs
    build_bush_or_shrub("shrub_cluster.glb", "leaf_broadleaf.png", 1.25, 1.15, 22, (0.90, 0.98, 0.82), 301)
    build_bush_or_shrub("dense_bush.glb", "leaf_tropical.png", 1.85, 1.65, 28, (0.86, 0.96, 0.78), 302)

    # Dense 14-card 3D volumetric ground vegetation clumps (Lush Grass, Tall Dry Hillside Grass, Forest Ferns, Wildflowers)
    build_grass_or_fern_clump("grass_lush.glb", "grass_lush_tuft.png", 0.78, 1.55, 0.76, 14, 22.0, 401)
    build_grass_or_fern_clump("grass_dry_tall.glb", "grass_dry_tall.png", 0.85, 1.72, 1.08, 14, 24.0, 402)
    build_grass_or_fern_clump("fern_cluster.glb", "fern_frond.png", 0.42, 1.52, 1.18, 11, 34.0, 403)
    build_grass_or_fern_clump("wildflower_patch.glb", "wildflower_tuft.png", 0.72, 1.45, 0.82, 12, 20.0, 404)
    print("Upgraded trees, bark trunks, palms & 14-card volumetric 3D grass props complete.")
