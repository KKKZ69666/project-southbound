#!/usr/bin/env python3
"""Build rigged, textured, animated GLB characters for MILESTONE 87 using Blender 4.5 + MPFB2.

Usage:
  ~/tools/blender-4.5.9-linux-x64/blender -b -P tools/character_pipeline/build_characters.py
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from anim_library import ANIM_CATALOG, generate_all_actions

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.objectservice import ObjectService

MPFB_DATA = LocationService.get_user_data()
OUT_ROOT = os.path.join(PROJECT_ROOT, "assets", "characters")
PREVIEW_DIR = os.path.join(SCRIPT_DIR, "previews")
os.makedirs(os.path.join(OUT_ROOT, "ryudx"), exist_ok=True)
os.makedirs(os.path.join(OUT_ROOT, "npc"), exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def find_asset(category: str, folder: str, ext: str) -> str:
    base = os.path.join(MPFB_DATA, category, folder)
    if not os.path.isdir(base):
        raise FileNotFoundError(f"Asset dir not found: {base}")
    for fn in sorted(os.listdir(base)):
        if fn.endswith(ext):
            return os.path.join(base, fn)
    raise FileNotFoundError(f"No {ext} in {base}")


def simplify_materials_for_gltf(objs, max_tex_size: int = 512, skin_tint=None):
    """Ensure every mesh has clean Principled BSDF materials compatible with glTF + Android."""
    resized = set()
    for obj in objs:
        if obj.type != "MESH":
            continue
        for slot in obj.material_slots:
            mat = slot.material
            if not mat or not mat.use_nodes:
                continue
            nt = mat.node_tree
            # Find first image texture that looks like diffuse/albedo
            albedo_img = None
            normal_img = None
            for n in nt.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    iname = n.image.name.lower()
                    if "norm" in iname or "bump" in iname:
                        if normal_img is None:
                            normal_img = n.image
                    else:
                        if albedo_img is None:
                            albedo_img = n.image

            # Resize large images for Android VRAM budget
            for img in (albedo_img, normal_img):
                if img and img.name not in resized:
                    w, h = img.size[0], img.size[1]
                    if w > max_tex_size or h > max_tex_size:
                        scale = max_tex_size / float(max(w, h))
                        img.scale(max(64, int(w * scale)), max(64, int(h * scale)))
                    try:
                        img.pack()
                    except Exception:
                        pass
                    resized.add(img.name)

            # Rebuild a clean Principled BSDF graph so MPFB custom shader groups export cleanly to glTF
            nt.nodes.clear()
            out_n = nt.nodes.new("ShaderNodeOutputMaterial")
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])

            is_hair = "hair" in obj.name.lower() or "eyebrow" in obj.name.lower()
            is_body = obj.name == "body"
            is_eyes = "eye" in obj.name.lower() and not is_hair

            bsdf.inputs["Roughness"].default_value = 0.25 if is_eyes else (0.58 if is_body else 0.78)
            bsdf.inputs["Metallic"].default_value = 0.0

            if albedo_img:
                tex = nt.nodes.new("ShaderNodeTexImage")
                tex.image = albedo_img
                if is_body and skin_tint is not None:
                    mix = nt.nodes.new("ShaderNodeMix")
                    mix.data_type = "RGBA"
                    mix.blend_type = "MULTIPLY"
                    mix.inputs["Factor"].default_value = 1.0
                    mix.inputs["B"].default_value = (*skin_tint, 1.0)
                    nt.links.new(tex.outputs["Color"], mix.inputs["A"])
                    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
                else:
                    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
                if is_hair:
                    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
                    mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else "HASHED"
            else:
                bsdf.inputs["Base Color"].default_value = (0.65, 0.50, 0.40, 1.0) if is_body else (0.35, 0.38, 0.42, 1.0)

            if normal_img:
                ntex = nt.nodes.new("ShaderNodeTexImage")
                ntex.image = normal_img
                try:
                    ntex.image.colorspace_settings.name = "Non-Color"
                except Exception:
                    pass
                nmap = nt.nodes.new("ShaderNodeNormalMap")
                nmap.inputs["Strength"].default_value = 0.7
                nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
                nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])


def align_character_to_ground(rig, meshes):
    """Shift armature so the lowest vertex across body & shoes rests at Z = 0.0."""
    bpy.context.view_layer.update()
    min_z = 999.0
    max_z = -999.0
    for obj in meshes:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            wz = (mw @ v.co).z
            if wz < min_z:
                min_z = wz
            if wz > max_z:
                max_z = wz
    if min_z < 900.0:
        rig.location.z -= min_z
        bpy.context.view_layer.update()
    return round(max_z - min_z, 3)


def count_tris(meshes) -> int:
    total = 0
    for obj in meshes:
        if obj.type == "MESH":
            for p in obj.data.polygons:
                total += max(1, len(p.vertices) - 2)
    return total


def equip_asset(basemesh, category: str, folder: str, asset_type: str, target_name: str,
                subdiv_levels: int = 0):
    ext = ".mhclo"
    path = find_asset(category, folder, ext)
    obj = HumanService.add_mhclo_asset(
        path,
        basemesh,
        asset_type=asset_type,
        subdiv_levels=subdiv_levels,
        material_type="MAKESKIN",
        set_up_rigging=True,
        interpolate_weights=True,
        import_subrig=False,
        import_weights=True,
    )
    obj.name = target_name
    return obj


def build_character(spec: dict):
    clear_scene()
    print(f"\n=== Building {spec['id']} ===")

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=False,
        extra_vertex_groups=False,
        feet_on_ground=False,
        scale=0.1,
        macro_detail_dict=spec["macro"],
    )
    basemesh.name = "body"

    # Skin
    skin_mhmat = find_asset("skins", spec["skin"], ".mhmat")
    HumanService.set_character_skin(skin_mhmat, basemesh, skin_type="MAKESKIN", material_instances=False)

    # Game-engine humanoid rig (aligned in exact same coordinate space as basemesh)
    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = "Armature"

    meshes = [basemesh]

    # Eyes & Eyebrows
    eyes = equip_asset(basemesh, "eyes", "low-poly", "Eyes", "eyes", subdiv_levels=0)
    brows = equip_asset(basemesh, "eyebrows", spec.get("eyebrows", "eyebrow002"), "Eyebrows", "eyebrows", subdiv_levels=0)
    meshes.extend([eyes, brows])

    # Hair, outfits, shoes
    variant_slots = {"hair": [], "outfit": [], "shoes": []}
    for slot_key, items in spec["variants"].items():
        cat = "hair" if slot_key == "hair" else "clothes"
        atype = "Hair" if slot_key == "hair" else "Clothes"
        for mesh_name, folder in items:
            mobj = equip_asset(basemesh, cat, folder, atype, mesh_name, subdiv_levels=0)
            meshes.append(mobj)
            variant_slots[slot_key].append(mesh_name)

    # Clean modifiers: ALWAYS keep & apply 'Hide helpers' so helper geometry is deleted;
    # keep Delete.* clothing masks only on single-outfit hero (RyuDX).
    for obj in meshes:
        for mod in list(obj.modifiers):
            if mod.type == "SUBSURF":
                obj.modifiers.remove(mod)
            elif mod.type == "MASK":
                if mod.name == "Hide helpers" or spec.get("keep_body_mask", False):
                    bpy.context.view_layer.objects.active = obj
                    try:
                        bpy.ops.object.modifier_apply(modifier=mod.name)
                    except Exception:
                        pass
                else:
                    obj.modifiers.remove(mod)

    # Simplify materials and resize textures for Android
    simplify_materials_for_gltf(
        meshes,
        max_tex_size=spec.get("max_tex_size", 512),
        skin_tint=spec.get("skin_tint"),
    )

    # Align feet to Z = 0
    height = align_character_to_ground(rig, meshes)
    tris = count_tris(meshes)

    # Generate all 28 animations on the rig
    foot_diag = generate_all_actions(rig)

    # Export GLB
    out_glb = os.path.join(OUT_ROOT, spec["out_rel"])
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = rig

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG" if spec.get("jpeg_tex", False) else "AUTO",
        export_skins=True,
        export_all_influences=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_frame_step=1,
        export_optimize_animation_size=True,
        export_yup=True,
    )
    size_kb = round(os.path.getsize(out_glb) / 1024.0, 1)
    print(f"Exported {out_glb} ({size_kb} KB, height={height}m, total_tris={tris})")

    # Visual QA previews (mute NLA tracks so we inspect single clean actions; hide extra NPC variants)
    if spec.get("render_preview", False):
        for tr in rig.animation_data.nla_tracks:
            tr.mute = True
        # Show only first variant of each slot for clean multi-outfit NPC previews
        for slot_key, names in variant_slots.items():
            for idx, mname in enumerate(names):
                obj = bpy.data.objects.get(mname)
                if obj:
                    obj.hide_render = (idx > 0)
        if "idle" in bpy.data.actions:
            rig.animation_data.action = bpy.data.actions["idle"]
            bpy.context.scene.frame_set(0)
            bpy.context.view_layer.update()
        render_turntable(rig, meshes, os.path.join(PREVIEW_DIR, f"{spec['id']}_front.png"), angle_deg=0)
        render_turntable(rig, meshes, os.path.join(PREVIEW_DIR, f"{spec['id']}_side.png"), angle_deg=70)
        render_turntable(rig, meshes, os.path.join(PREVIEW_DIR, f"{spec['id']}_back.png"), angle_deg=180)
        if "walk" in bpy.data.actions:
            rig.animation_data.action = bpy.data.actions["walk"]
            bpy.context.scene.frame_set(8)
            bpy.context.view_layer.update()
            render_turntable(rig, meshes, os.path.join(PREVIEW_DIR, f"{spec['id']}_walk_pose.png"), angle_deg=55)
            rig.animation_data.action = None

    return {
        "id": spec["id"],
        "file": f"res://assets/characters/{spec['out_rel']}",
        "height_m": height,
        "total_tris": tris,
        "size_kb": size_kb,
        "skeleton": "Skeleton3D",
        "bones": {
            "root": "Root",
            "hips": "pelvis",
            "spine": "spine_02",
            "head": "head",
            "hand_l": "hand_l",
            "hand_r": "hand_r",
            "foot_l": "foot_l",
            "foot_r": "foot_r",
        },
        "variants": variant_slots,
        "foot_diagnostics": foot_diag,
    }


def render_turntable(rig, meshes, out_path: str, angle_deg: float = 0.0):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 640
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out_path

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 55.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    rad = math.radians(angle_deg)
    dist = 3.1
    cam_obj.location = Vector((dist * math.sin(rad), -dist * math.cos(rad), 1.05))
    direction = Vector((0.0, 0.0, 0.92)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam_obj, do_unlink=True)
    bpy.data.cameras.remove(cam_data)


CHARACTER_SPECS = [
    {
        "id": "ryudx",
        "out_rel": "ryudx/ryudx.glb",
        "macro": {
            "gender": 1.0,
            "age": 0.42,
            "muscle": 0.58,
            "weight": 0.46,
            "height": 0.56,
            "proportions": 0.52,
            "race": {"asian": 0.80, "african": 0.15, "caucasian": 0.05},
        },
        "skin": "young_asian_male",
        "skin_tint": (0.86, 0.76, 0.66),  # Warm Indonesian medium-brown complexion
        "eyebrows": "eyebrow002",
        "max_tex_size": 1024,
        "keep_body_mask": True,
        "render_preview": True,
        "variants": {
            "hair": [("hair_short04", "short04")],
            "outfit": [("outfit_streetwear", "male_casualsuit05")],
            "shoes": [("shoes_sneakers", "shoes05")],
        },
    },
    {
        "id": "npc_male_avg",
        "out_rel": "npc/npc_male_avg.glb",
        "macro": {
            "gender": 1.0,
            "age": 0.50,
            "muscle": 0.50,
            "weight": 0.50,
            "height": 0.52,
            "proportions": 0.50,
            "race": {"asian": 0.82, "african": 0.12, "caucasian": 0.06},
        },
        "skin": "young_asian_male",
        "skin_tint": (0.84, 0.74, 0.64),
        "eyebrows": "eyebrow001",
        "max_tex_size": 512,
        "keep_body_mask": False,
        "render_preview": True,
        "variants": {
            "hair": [
                ("hair_short01", "short01"),
                ("hair_short03", "short03"),
                ("hair_short04", "short04"),
            ],
            "outfit": [
                ("outfit_casual01", "male_casualsuit01"),
                ("outfit_casual03", "male_casualsuit03"),
                ("outfit_casual06", "male_casualsuit06"),
                ("outfit_work", "male_worksuit01"),
                ("outfit_elegant", "male_elegantsuit01"),
            ],
            "shoes": [
                ("shoes_loafers", "shoes01"),
                ("shoes_dress", "shoes04"),
                ("shoes_sneakers", "shoes06"),
            ],
        },
    },
    {
        "id": "npc_male_heavy",
        "out_rel": "npc/npc_male_heavy.glb",
        "macro": {
            "gender": 1.0,
            "age": 0.68,
            "muscle": 0.52,
            "weight": 0.76,
            "height": 0.54,
            "proportions": 0.50,
            "race": {"asian": 0.85, "african": 0.10, "caucasian": 0.05},
        },
        "skin": "middleage_asian_male",
        "skin_tint": (0.82, 0.72, 0.62),
        "eyebrows": "eyebrow003",
        "max_tex_size": 512,
        "keep_body_mask": False,
        "render_preview": False,
        "variants": {
            "hair": [
                ("hair_short01", "short01"),
                ("hair_short02", "short02"),
            ],
            "outfit": [
                ("outfit_casual01", "male_casualsuit01"),
                ("outfit_casual03", "male_casualsuit03"),
                ("outfit_work", "male_worksuit01"),
            ],
            "shoes": [
                ("shoes_loafers", "shoes01"),
                ("shoes_dress", "shoes04"),
            ],
        },
    },
    {
        "id": "npc_female_avg",
        "out_rel": "npc/npc_female_avg.glb",
        "macro": {
            "gender": 0.0,
            "age": 0.45,
            "muscle": 0.42,
            "weight": 0.48,
            "height": 0.44,
            "proportions": 0.50,
            "race": {"asian": 0.85, "african": 0.10, "caucasian": 0.05},
        },
        "skin": "young_asian_female",
        "skin_tint": (0.88, 0.79, 0.70),
        "eyebrows": "eyebrow004",
        "max_tex_size": 512,
        "keep_body_mask": False,
        "render_preview": True,
        "variants": {
            "hair": [
                ("hair_bob01", "bob01"),
                ("hair_ponytail01", "ponytail01"),
                ("hair_long01", "long01"),
            ],
            "outfit": [
                ("outfit_casual01", "female_casualsuit01"),
                ("outfit_casual02", "female_casualsuit02"),
                ("outfit_elegant01", "female_elegantsuit01"),
                ("outfit_sport01", "female_sportsuit01"),
            ],
            "shoes": [
                ("shoes_boots", "shoes03"),
                ("shoes_sneakers", "shoes05"),
            ],
        },
    },
]


def main():
    manifest = {
        "engine": "Godot 4.7.2-stable",
        "source_pipeline": "Blender 4.5.9 LTS + MPFB 2.0.18 + MakeHuman CC0 System Assets",
        "license": "CC0 1.0",
        "animations": [
            {
                "name": name,
                "duration_sec": dur,
                "loop": loop,
                "authored_speed_mps": speed,
            }
            for name, dur, loop, speed in ANIM_CATALOG
        ],
        "characters": {},
    }
    for spec in CHARACTER_SPECS:
        info = build_character(spec)
        manifest["characters"][spec["id"]] = info

    manifest_path = os.path.join(OUT_ROOT, "manifest.json")
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2)
    print(f"\nWrote manifest: {manifest_path}")


if __name__ == "__main__":
    main()
