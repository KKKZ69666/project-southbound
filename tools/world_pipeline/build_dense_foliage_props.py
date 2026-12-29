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


def make_bark_mat(name: str, tint=(0.45, 0.36, 0.28)):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.92
    img_path = os.path.join(TEX_DIR, "bark", "albedo.jpg")
    if os.path.exists(img_path):
        img = bpy.data.images.load(img_path, check_existing=True)
        if img.size[0] > 512:
            img.scale(512, 512)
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
    bsdf.inputs["Roughness"].default_value = 0.78
    bsdf.inputs["Specular IOR Level"].default_value = 0.25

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


def add_uv_card(bm, uv_layer, center: Vector, rot_mat: Matrix, width: float, height: float, bend: float = 0.18):
    """Add a slightly curved 2-quad foliage card with full 0..1 UV mapping."""
    hw = width * 0.5
    # 6 verts forming a gentle arched card (2 quads) so foliage never looks paper-flat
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
    """Tall organic highland conifer with bark trunk & 52 layered pine-needle bough cards."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_bark_mat("PineBark", (0.36, 0.25, 0.18))
    bough_mat = make_alpha_card_mat("PineBoughs", "leaf_pine_bough.png", (0.92, 0.98, 0.88))

    # Tapered organic trunk
    bm_t = bmesh.new()
    bmesh.ops.create_cone(
        bm_t, cap_ends=True, cap_tris=False, segments=8,
        radius1=0.36, radius2=0.06, depth=12.6,
        matrix=Matrix.Translation((0.0, 0.0, 6.3))
    )
    mesh_t = bpy.data.meshes.new("PineTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("PineTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # 52 radiating & drooping pine-bough cards across 8 vertical tiers
    bm_f = bmesh.new()
    uv_l = bm_f.loops.layers.uv.new("UVMap")
    tiers = [
        (2.4, 3.6, 9), (3.7, 3.3, 9), (5.0, 3.0, 9), (6.3, 2.6, 8),
        (7.6, 2.25, 8), (8.8, 1.85, 7), (9.9, 1.45, 6), (10.9, 1.10, 5), (11.7, 0.78, 4),
    ]
    for z_h, length, count in tiers:
        base_yaw = rng.uniform(0, math.tau)
        for i in range(count):
            ang = base_yaw + (i / float(count)) * math.tau + rng.uniform(-0.22, 0.22)
            droop = math.radians(rng.uniform(70.0, 92.0))
            roll = math.radians(rng.uniform(-16.0, 16.0))
            rot = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(droop, 4, "X") @ Matrix.Rotation(roll, 4, "Y")
            pos = Vector((0.0, 0.0, z_h + rng.uniform(-0.22, 0.22)))
            add_uv_card(bm_f, uv_l, pos, rot, length * 1.15, length * 1.25, bend=0.16)

    mesh_f = bpy.data.meshes.new("PineFoliage")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("PineFoliage", mesh_f)
    obj_f.data.materials.append(bough_mat)
    bpy.context.scene.collection.objects.link(obj_f)
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_leafy_canopy_tree(filename: str, png_name: str, trunk_h: float, canopy_r: float,
                            card_count: int, tint, seed_val: int):
    """Organic branching broadleaf/tropical tree with dense multi-layered leaf-cluster cards."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_bark_mat("TreeBark", (0.44, 0.34, 0.26))
    leaf_mat = make_alpha_card_mat("TreeLeaves", png_name, tint)

    bm_t = bmesh.new()
    bmesh.ops.create_cone(
        bm_t, cap_ends=True, cap_tris=False, segments=8,
        radius1=0.34, radius2=0.18, depth=trunk_h,
        matrix=Matrix.Translation((0.0, 0.0, trunk_h * 0.5))
    )
    branch_tips = [Vector((0.0, 0.0, trunk_h + canopy_r * 0.35))]
    for b_idx in range(5):
        a = (b_idx / 5.0) * math.tau + rng.uniform(-0.3, 0.3)
        tilt = rng.uniform(0.45, 0.72)
        blen = canopy_r * rng.uniform(0.75, 1.05)
        rot = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        base = Matrix.Translation((0.0, 0.0, trunk_h * 0.78))
        bmesh.ops.create_cone(
            bm_t, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.15, radius2=0.05, depth=blen,
            matrix=base @ rot @ Matrix.Translation((0.0, 0.0, blen * 0.5))
        )
        branch_tips.append(base @ rot @ Vector((0.0, 0.0, blen)))

    mesh_t = bpy.data.meshes.new("TreeTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("TreeTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # Dense overlapping alpha-cutout leaf cluster cards around all branch tips
    bm_f = bmesh.new()
    uv_l = bm_f.loops.layers.uv.new("UVMap")
    for i in range(card_count):
        tip = branch_tips[i % len(branch_tips)]
        offset = Vector((
            rng.uniform(-canopy_r * 0.55, canopy_r * 0.55),
            rng.uniform(-canopy_r * 0.55, canopy_r * 0.55),
            rng.uniform(-canopy_r * 0.32, canopy_r * 0.42),
        ))
        rot = Euler((
            rng.uniform(-0.9, 0.9),
            rng.uniform(-0.9, 0.9),
            rng.uniform(0, math.tau)
        )).to_matrix().to_4x4()
        sz = canopy_r * rng.uniform(0.62, 0.95)
        add_uv_card(bm_f, uv_l, tip + offset - Vector((0, 0, sz * 0.4)), rot, sz, sz, bend=0.20)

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


if __name__ == "__main__":
    # Upgraded dense leafy trees (replacing smooth blobs with real multi-layer alpha-cutout canopies!)
    build_pine_tree("pine_tree.glb", 101)
    build_leafy_canopy_tree("shade_tree_a.glb", "leaf_broadleaf.png", 3.6, 2.8, 48, (0.94, 1.0, 0.88), 201)
    build_leafy_canopy_tree("shade_tree_b.glb", "leaf_tropical.png", 4.1, 3.1, 52, (0.86, 0.98, 0.84), 202)
    build_leafy_canopy_tree("tropical_canopy_tree.glb", "leaf_tropical.png", 4.6, 3.8, 60, (0.88, 1.0, 0.82), 203)
    build_leafy_canopy_tree("bush_tree.glb", "leaf_broadleaf.png", 2.4, 2.5, 42, (0.98, 0.96, 0.78), 204)

    # Dense leafy bushes & shrubs
    build_bush_or_shrub("shrub_cluster.glb", "leaf_broadleaf.png", 1.15, 1.05, 16, (0.90, 0.98, 0.82), 301)
    build_bush_or_shrub("dense_bush.glb", "leaf_tropical.png", 1.75, 1.55, 22, (0.84, 0.96, 0.78), 302)

    # Dense 3D ground vegetation clumps (Lush Grass, Tall Dry Hillside Grass, Forest Ferns, Wildflowers)
    build_grass_or_fern_clump("grass_lush.glb", "grass_lush_tuft.png", 0.55, 1.35, 0.72, 10, 14.0, 401)
    build_grass_or_fern_clump("grass_dry_tall.glb", "grass_dry_tall.png", 0.65, 1.55, 1.05, 10, 16.0, 402)
    build_grass_or_fern_clump("fern_cluster.glb", "fern_frond.png", 0.35, 1.45, 1.15, 9, 32.0, 403)
    build_grass_or_fern_clump("wildflower_patch.glb", "wildflower_tuft.png", 0.55, 1.30, 0.78, 9, 14.0, 404)
    print("Stage 2.2 dense foliage, tree & 3D grass prop generation complete.")
