#!/usr/bin/env python3
"""Build Stage 2 sculpted, mobile-optimized 3D vegetation & natural props for MILESTONE 87:
  - assets/props/pine_tree.glb
  - assets/props/bush_tree.glb
  - assets/props/dry_tree.glb
  - assets/props/shrub_cluster.glb
  - assets/props/coastal_rock.glb

Usage:
  ~/tools/blender-4.5.9-linux-x64/blender -b -P tools/world_pipeline/build_stage2_props.py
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
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, color, roughness=0.85, metallic=0.0, tex_rel=None):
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
            mix.inputs["Factor"].default_value = 0.80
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


def build_pine_tree(filename: str, seed_val: int = 101):
    """Tiered highland conifer / pine tree with organic branch droop."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_mat("PineBark", (0.36, 0.25, 0.18), roughness=0.92, tex_rel="bark/albedo.jpg")
    needle_mat = make_mat("PineNeedles", (0.16, 0.34, 0.18), roughness=0.86, tex_rel="grass/albedo.jpg")

    # Trunk
    bm_t = bmesh.new()
    segs = 8
    rings = 7
    h_total = 11.0
    for r in range(rings):
        t = r / (rings - 1)
        z = t * h_total
        rad = 0.34 * (1.0 - 0.78 * t)
        cx = math.sin(t * 2.2) * 0.12
        cy = math.cos(t * 1.8) * 0.08
        for s in range(segs):
            ang = (s / segs) * math.tau
            v = bm_t.verts.new((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad, z))
    bm_t.verts.ensure_lookup_table()
    for r in range(rings - 1):
        for s in range(segs):
            sn = (s + 1) % segs
            bm_t.faces.new((
                bm_t.verts[r * segs + s],
                bm_t.verts[r * segs + sn],
                bm_t.verts[(r + 1) * segs + sn],
                bm_t.verts[(r + 1) * segs + s],
            ))
    mesh_t = bpy.data.meshes.new("PineTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("PineTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # 5 tiered scalloped foliage cones
    bm_f = bmesh.new()
    tiers = [
        (2.8, 3.0, 2.7),
        (4.6, 2.55, 2.5),
        (6.4, 2.1, 2.3),
        (8.1, 1.55, 2.1),
        (9.6, 0.98, 2.0),
    ]
    for idx, (z_base, radius, height) in enumerate(tiers):
        spokes = 10
        apex = bm_f.verts.new((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), z_base + height))
        ring_verts = []
        for s in range(spokes):
            ang = (s / spokes) * math.tau + idx * 0.35
            scallop = 1.0 + (0.16 if s % 2 == 0 else -0.14) + rng.uniform(-0.06, 0.06)
            r_cur = radius * scallop
            droop = -0.32 if s % 2 == 0 else 0.08
            ring_verts.append(bm_f.verts.new((
                math.cos(ang) * r_cur,
                math.sin(ang) * r_cur,
                z_base + droop + rng.uniform(-0.1, 0.1)
            )))
        center_bot = bm_f.verts.new((0.0, 0.0, z_base + 0.15))
        for s in range(spokes):
            sn = (s + 1) % spokes
            bm_f.faces.new((ring_verts[s], ring_verts[sn], apex))
            bm_f.faces.new((ring_verts[sn], ring_verts[s], center_bot))

    mesh_f = bpy.data.meshes.new("PineFoliage")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("PineFoliage", mesh_f)
    obj_f.data.materials.append(needle_mat)
    bpy.context.scene.collection.objects.link(obj_f)

    for o in (obj_t, obj_f):
        for p in o.data.polygons:
            p.use_smooth = True
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_bush_tree(filename: str, seed_val: int = 202):
    """Low, wide-canopy tropical bushy tree for countryside and hillsides."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_mat("BushBark", (0.44, 0.33, 0.24), roughness=0.92, tex_rel="bark/albedo.jpg")
    leaf_mat = make_mat("BushLeaf", (0.28, 0.48, 0.20), roughness=0.84, tex_rel="grass/albedo.jpg")

    # Multi-forked short trunk
    bm_t = bmesh.new()
    bmesh.ops.create_cone(
        bm_t, cap_ends=True, cap_tris=False, segments=8,
        radius1=0.30, radius2=0.18, depth=2.6,
        matrix=Matrix.Translation((0.0, 0.0, 1.3))
    )
    for ang_deg, tilt in [(25, 0.42), (145, 0.48), (260, 0.40)]:
        a = math.radians(ang_deg)
        rot = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        mat = Matrix.Translation((0.0, 0.0, 2.2)) @ rot @ Matrix.Translation((0.0, 0.0, 1.0))
        bmesh.ops.create_cone(
            bm_t, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.15, radius2=0.07, depth=2.0, matrix=mat
        )
    mesh_t = bpy.data.meshes.new("BushTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("BushTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    # Organic clustered foliage lobes
    bm_f = bmesh.new()
    clusters = [
        (0.0, 0.0, 4.1, 2.1, 1.35),
        (1.4, 0.8, 3.6, 1.5, 1.1),
        (-1.3, 0.9, 3.5, 1.55, 1.05),
        (0.3, -1.5, 3.4, 1.45, 1.0),
        (-0.8, -1.1, 3.8, 1.3, 0.95),
        (0.9, -0.7, 4.4, 1.25, 0.95),
    ]
    for cx, cy, cz, rx, rz in clusters:
        res = bmesh.ops.create_icosphere(bm_f, subdivisions=2, radius=1.0)
        for v in res["verts"]:
            n = 1.0 + rng.uniform(-0.18, 0.18)
            v.co.x = cx + v.co.x * rx * n
            v.co.y = cy + v.co.y * rx * n
            v.co.z = cz + v.co.z * rz * n
    mesh_f = bpy.data.meshes.new("BushCanopy")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("BushCanopy", mesh_f)
    obj_f.data.materials.append(leaf_mat)
    bpy.context.scene.collection.objects.link(obj_f)

    for o in (obj_t, obj_f):
        for p in o.data.polygons:
            p.use_smooth = True
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_dry_tree(filename: str, seed_val: int = 303):
    """Sparse weathered dry-season tree for countryside & rocky ridges."""
    clear_scene()
    rng = random.Random(seed_val)
    bark_mat = make_mat("DryBark", (0.48, 0.40, 0.32), roughness=0.95, tex_rel="bark/albedo.jpg")
    leaf_mat = make_mat("DryLeaf", (0.52, 0.46, 0.24), roughness=0.88, tex_rel="dry_grass/albedo.jpg")

    bm_t = bmesh.new()
    bmesh.ops.create_cone(
        bm_t, cap_ends=True, cap_tris=False, segments=7,
        radius1=0.28, radius2=0.14, depth=3.8,
        matrix=Matrix.Translation((0.0, 0.0, 1.9)) @ Matrix.Rotation(0.09, 4, "Y")
    )
    branches = [(20, 0.55, 2.3), (130, 0.62, 2.0), (245, 0.52, 2.1), (315, 0.45, 1.7)]
    tips = []
    for ang_deg, tilt, length in branches:
        a = math.radians(ang_deg)
        rot = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        base = Matrix.Translation((0.15, 0.0, 3.3))
        mat = base @ rot @ Matrix.Translation((0.0, 0.0, length * 0.5))
        bmesh.ops.create_cone(
            bm_t, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.12, radius2=0.04, depth=length, matrix=mat
        )
        tip = (base @ rot @ Vector((0.0, 0.0, length)))
        tips.append(tip)

    mesh_t = bpy.data.meshes.new("DryTrunk")
    bm_t.to_mesh(mesh_t)
    bm_t.free()
    obj_t = bpy.data.objects.new("DryTrunk", mesh_t)
    obj_t.data.materials.append(bark_mat)
    bpy.context.scene.collection.objects.link(obj_t)

    bm_f = bmesh.new()
    for tip in tips:
        res = bmesh.ops.create_icosphere(bm_f, subdivisions=1, radius=1.0)
        for v in res["verts"]:
            n = 1.0 + rng.uniform(-0.2, 0.2)
            v.co.x = tip.x + v.co.x * 1.05 * n
            v.co.y = tip.y + v.co.y * 1.05 * n
            v.co.z = tip.z + v.co.z * 0.45 * n
    mesh_f = bpy.data.meshes.new("DryTufts")
    bm_f.to_mesh(mesh_f)
    bm_f.free()
    obj_f = bpy.data.objects.new("DryTufts", mesh_f)
    obj_f.data.materials.append(leaf_mat)
    bpy.context.scene.collection.objects.link(obj_f)

    for o in (obj_t, obj_f):
        for p in o.data.polygons:
            p.use_smooth = True
    export_glb([obj_t, obj_f], os.path.join(OUT_DIR, filename))


def build_shrub_cluster(filename: str, seed_val: int = 404):
    """Low ground shrub / undergrowth cluster."""
    clear_scene()
    rng = random.Random(seed_val)
    shrub_mat = make_mat("ShrubLeaf", (0.24, 0.44, 0.18), roughness=0.86, tex_rel="grass/albedo.jpg")
    bm = bmesh.new()
    blobs = [
        (0.0, 0.0, 0.45, 0.85, 0.55),
        (0.55, 0.32, 0.35, 0.62, 0.42),
        (-0.52, 0.28, 0.38, 0.58, 0.44),
        (0.15, -0.50, 0.32, 0.55, 0.38),
    ]
    for cx, cy, cz, rx, rz in blobs:
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        for v in res["verts"]:
            n = 1.0 + rng.uniform(-0.22, 0.22)
            v.co.x = cx + v.co.x * rx * n
            v.co.y = cy + v.co.y * rx * n
            v.co.z = max(0.0, cz + v.co.z * rz * n)
    mesh = bpy.data.meshes.new("ShrubCluster")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("ShrubCluster", mesh)
    obj.data.materials.append(shrub_mat)
    bpy.context.scene.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    export_glb([obj], os.path.join(OUT_DIR, filename))


def build_coastal_rock(filename: str, seed_val: int = 505):
    """Angular faceted coastal / hillside boulder."""
    clear_scene()
    rng = random.Random(seed_val)
    rock_mat = make_mat("CoastalRock", (0.56, 0.54, 0.50), roughness=0.92, tex_rel="rock/albedo.jpg")
    bm = bmesh.new()
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in res["verts"]:
        vx, vy, vz = v.co.x, v.co.y, v.co.z
        # Deterministic organic rock planes
        ridge = 0.82 + 0.25 * math.sin(vx * 3.1 + vy * 2.4) + rng.uniform(-0.12, 0.12)
        v.co.x = vx * 1.45 * ridge
        v.co.y = vy * 1.15 * ridge
        v.co.z = (vz * 0.82 + 0.48) * ridge
        if v.co.z < -0.15:
            v.co.z = -0.15
    mesh = bpy.data.meshes.new("CoastalRock")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("CoastalRock", mesh)
    obj.data.materials.append(rock_mat)
    bpy.context.scene.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = False  # crisp rock facets
    export_glb([obj], os.path.join(OUT_DIR, filename))


if __name__ == "__main__":
    build_pine_tree("pine_tree.glb", 101)
    build_bush_tree("bush_tree.glb", 202)
    build_dry_tree("dry_tree.glb", 303)
    build_shrub_cluster("shrub_cluster.glb", 404)
    build_coastal_rock("coastal_rock.glb", 505)
    print("Stage 2 prop generation complete.")
