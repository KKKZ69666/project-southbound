class_name VegetationScatter
extends RefCounted
## Stage 2.2 Dense MultiMesh Vegetation, Foliage, Bush, Fern & 3D Grass Scatterer.
## Features:
## - 14 distinct sculpted/alpha-cutout species (dense leafy trees, tropical canopies, pines,
##   palms, bushes, shrubs, forest ferns, wildflowers, lush 3D grass, tall dry hillside grass, rocks)
## - Region-specific botanical distribution + natural organic clustering + riverbank greenery
## - Strict road, building, urban-pad, and water exclusion
## - Tiered Android visibility_range_end culling (grass at 65-95m, bushes at 120m, trees at 220m+)

const PROP_PATHS := {
	"palm_tall":       "res://assets/props/palm_tall.glb",
	"palm_curved":     "res://assets/props/palm_curved.glb",
	"shade_a":         "res://assets/props/shade_tree_a.glb",
	"shade_b":         "res://assets/props/shade_tree_b.glb",
	"tropical_canopy": "res://assets/props/tropical_canopy_tree.glb",
	"pine":            "res://assets/props/pine_tree.glb",
	"bush_tree":       "res://assets/props/bush_tree.glb",
	"dry_tree":        "res://assets/props/dry_tree.glb",
	"shrub":           "res://assets/props/shrub_cluster.glb",
	"dense_bush":      "res://assets/props/dense_bush.glb",
	"fern":            "res://assets/props/fern_cluster.glb",
	"grass_lush":      "res://assets/props/grass_lush.glb",
	"grass_dry_tall":  "res://assets/props/grass_dry_tall.glb",
	"wildflower":      "res://assets/props/wildflower_patch.glb",
	"rock":            "res://assets/props/coastal_rock.glb",
}

static var _mesh_cache: Dictionary = {}

static func clear_cache() -> void:
	_mesh_cache.clear()

static func _get_prop_parts(key: String) -> Array:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var parts: Array = []
	var path: String = PROP_PATHS.get(key, "")
	if path != "" and ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_collect_meshes(inst, Transform3D.IDENTITY, parts)
			inst.free()
	_mesh_cache[key] = parts
	return parts

static func _collect_meshes(node: Node, parent_xf: Transform3D, out_parts: Array) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var target_mesh: Mesh = mi.mesh
			var needs_dup := false
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					needs_dup = true
					break
			if needs_dup:
				target_mesh = mi.mesh.duplicate() as Mesh
				for s in range(target_mesh.get_surface_count()):
					var mat := mi.get_active_material(s)
					if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						var fixed := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						fixed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						fixed.alpha_scissor_threshold = 0.45
						fixed.cull_mode = BaseMaterial3D.CULL_DISABLED
						fixed.roughness = 0.86
						fixed.backlight_enabled = true
						fixed.backlight = Color(0.24, 0.34, 0.14)
						target_mesh.surface_set_material(s, fixed)
			out_parts.append({ "mesh": target_mesh, "xform": xf })
	for child in node.get_children():
		_collect_meshes(child, xf, out_parts)

static func _is_blocked(wx: float, wz: float, exclusion_rects: Array[Rect2]) -> bool:
	if absf(wx) < 70.0 and absf(wz) < 70.0:
		return true
	if TerrainSampler.is_near_road(wx, wz, 9.8):
		return true
	for r in exclusion_rects:
		if r.has_point(Vector2(wx, wz)):
			return true
	return false

static func scatter_for_chunk(parent: Node3D, coord: Vector2i, exclusion_rects: Array[Rect2],
		density_mul: float = 1.0, max_vis_dist: float = 210.0) -> void:
	var size := TerrainSampler.CHUNK_SIZE
	var ox := float(coord.x) * size - size * 0.5
	var oz := float(coord.y) * size - size * 0.5
	var d_mul := clampf(density_mul, 0.35, 1.45)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, 8722))

	var buckets: Dictionary = {}
	for k in PROP_PATHS.keys():
		buckets[k] = []

	# ========================================================================
	# PASS 1: TREES, LARGE BUSHES, FERNS & ROCKS (Significantly denser, natural clusters)
	# ========================================================================
	var tree_attempts := int(round(165.0 * d_mul))
	for _i in range(tree_attempts):
		var wx := ox + rng.randf_range(3.0, size - 3.0)
		var wz := oz + rng.randf_range(3.0, size - 3.0)
		if _is_blocked(wx, wz, exclusion_rects):
			continue
		var h := TerrainSampler.get_height(wx, wz)
		if h < TerrainSampler.SEA_LEVEL + 0.18 or TerrainSampler.is_in_river_or_lake(wx, wz, 3.5):
			continue

		var region := TerrainSampler.get_region(wx, wz)
		var near_river := TerrainSampler.is_in_river_or_lake(wx, wz, 16.0)
		var prop_key := ""
		var scale_val := 1.0

		if near_river:
			# Lush riverbank greenery (ferns, dense bushes, tropical shade trees)
			var rr := rng.randf()
			if rr < 0.35:
				prop_key = "fern"; scale_val = rng.randf_range(0.9, 1.45)
			elif rr < 0.68:
				prop_key = "dense_bush"; scale_val = rng.randf_range(0.8, 1.25)
			else:
				prop_key = "tropical_canopy" if rng.randf() < 0.5 else "shade_b"; scale_val = rng.randf_range(0.85, 1.18)
		else:
			match region:
				"forest_hills":
					var r := rng.randf()
					if r < 0.38:
						prop_key = "pine"; scale_val = rng.randf_range(0.85, 1.38)
					elif r < 0.54:
						prop_key = "tropical_canopy"; scale_val = rng.randf_range(0.85, 1.25)
					elif r < 0.68:
						prop_key = "shade_a" if rng.randf() < 0.5 else "shade_b"; scale_val = rng.randf_range(0.88, 1.25)
					elif r < 0.80:
						prop_key = "dense_bush"; scale_val = rng.randf_range(0.85, 1.35)
					elif r < 0.93:
						prop_key = "fern"; scale_val = rng.randf_range(0.90, 1.50)
					else:
						prop_key = "rock"; scale_val = rng.randf_range(0.85, 1.85)
				"countryside":
					var r := rng.randf()
					if r < 0.24:
						prop_key = "tropical_canopy"; scale_val = rng.randf_range(0.85, 1.25)
					elif r < 0.44:
						prop_key = "bush_tree"; scale_val = rng.randf_range(0.85, 1.25)
					elif r < 0.62:
						prop_key = "shade_a" if rng.randf() < 0.5 else "shade_b"; scale_val = rng.randf_range(0.82, 1.20)
					elif r < 0.72:
						prop_key = "dry_tree"; scale_val = rng.randf_range(0.85, 1.15)
					elif r < 0.88:
						prop_key = "dense_bush" if rng.randf() < 0.5 else "shrub"; scale_val = rng.randf_range(0.80, 1.30)
					elif r < 0.95:
						prop_key = "fern"; scale_val = rng.randf_range(0.80, 1.25)
					else:
						prop_key = "rock"; scale_val = rng.randf_range(0.65, 1.35)
				"coastal":
					if h < 2.2:
						var r := rng.randf()
						if r < 0.46:
							prop_key = "palm_curved" if rng.randf() < 0.55 else "palm_tall"; scale_val = rng.randf_range(0.85, 1.25)
						elif r < 0.66:
							prop_key = "shrub"; scale_val = rng.randf_range(0.75, 1.20)
						elif r < 0.84:
							prop_key = "rock"; scale_val = rng.randf_range(0.75, 1.85)
					else:
						prop_key = "palm_tall" if rng.randf() < 0.5 else "dense_bush"; scale_val = rng.randf_range(0.85, 1.18)
				"residential":
					var r := rng.randf()
					if r < 0.28:
						prop_key = "shade_a" if rng.randf() < 0.55 else "tropical_canopy"; scale_val = rng.randf_range(0.75, 1.05)
					elif r < 0.46:
						prop_key = "palm_tall"; scale_val = rng.randf_range(0.80, 1.05)
					elif r < 0.78:
						prop_key = "shrub" if rng.randf() < 0.6 else "dense_bush"; scale_val = rng.randf_range(0.65, 1.05)
				"central_city":
					var r := rng.randf()
					if r < 0.24:
						prop_key = "palm_tall" if rng.randf() < 0.55 else "shade_b"; scale_val = rng.randf_range(0.78, 1.0)
					elif r < 0.44:
						prop_key = "shrub"; scale_val = rng.randf_range(0.65, 0.95)
				"industrial":
					if rng.randf() < 0.16:
						prop_key = "dry_tree" if rng.randf() < 0.45 else "shrub"; scale_val = rng.randf_range(0.72, 1.02)

		if prop_key == "":
			continue
		var yaw := rng.randf_range(0.0, TAU)
		var tilt_x := rng.randf_range(-0.04, 0.04)
		var tilt_z := rng.randf_range(-0.04, 0.04)
		var basis := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z)).scaled(Vector3.ONE * scale_val)
		(buckets[prop_key] as Array).append(Transform3D(basis, Vector3(wx, h - 0.12, wz)))

	# ========================================================================
	# PASS 2: DENSE 3D GRASS BLADES, TALL HILLSIDE GRASS & WILDFLOWERS
	# (Android-optimized MultiMesh culled tightly at 68-95m!)
	# ========================================================================
	var grass_attempts := int(round(680.0 * d_mul))
	for _j in range(grass_attempts):
		var wx := ox + rng.randf_range(2.0, size - 2.0)
		var wz := oz + rng.randf_range(2.0, size - 2.0)
		if _is_blocked(wx, wz, exclusion_rects):
			continue
		var h := TerrainSampler.get_height(wx, wz)
		if h < TerrainSampler.SEA_LEVEL + 0.35 or TerrainSampler.is_in_river_or_lake(wx, wz, 2.5):
			continue

		var region := TerrainSampler.get_region(wx, wz)
		var g_key := ""
		var g_scale := 1.0
		match region:
			"forest_hills":
				var r := rng.randf()
				if r < 0.42:
					g_key = "grass_lush"; g_scale = rng.randf_range(0.90, 1.45)
				elif r < 0.78:
					g_key = "grass_dry_tall"; g_scale = rng.randf_range(0.95, 1.50)
				else:
					g_key = "fern"; g_scale = rng.randf_range(0.75, 1.20)
			"countryside":
				var r := rng.randf()
				if r < 0.46:
					g_key = "grass_lush"; g_scale = rng.randf_range(0.88, 1.40)
				elif r < 0.84:
					g_key = "grass_dry_tall"; g_scale = rng.randf_range(0.95, 1.48)
				else:
					g_key = "wildflower"; g_scale = rng.randf_range(0.85, 1.28)
			"residential":
				if rng.randf() < 0.55:
					g_key = "grass_lush" if rng.randf() < 0.78 else "wildflower"
					g_scale = rng.randf_range(0.65, 1.05)
			"coastal":
				if h > 0.45 and rng.randf() < 0.42:
					g_key = "grass_dry_tall" if rng.randf() < 0.65 else "grass_lush"
					g_scale = rng.randf_range(0.75, 1.20)
			"central_city":
				if rng.randf() < 0.22:
					g_key = "grass_lush"
					g_scale = rng.randf_range(0.60, 0.90)
			"industrial":
				if rng.randf() < 0.14:
					g_key = "grass_dry_tall"
					g_scale = rng.randf_range(0.65, 1.0)

		if g_key == "":
			continue
		var cluster_n := 2 if (region in ["countryside", "forest_hills"] and g_key != "fern") else 1
		for _c in range(cluster_n):
			var cx := wx + (rng.randf_range(-1.6, 1.6) if _c > 0 else 0.0)
			var cz := wz + (rng.randf_range(-1.6, 1.6) if _c > 0 else 0.0)
			var ch := TerrainSampler.get_height(cx, cz) if _c > 0 else h
			var yaw := rng.randf_range(0.0, TAU)
			var sc := g_scale * (rng.randf_range(0.75, 1.12) if _c > 0 else 1.0)
			var basis := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3(sc, sc * rng.randf_range(0.84, 1.24), sc))
			(buckets[g_key] as Array).append(Transform3D(basis, Vector3(cx, ch - 0.05, cz)))

	# ========================================================================
	# EMIT BATCHED MULTIMESHINSTANCE3D WITH TIERED ANDROID LOD VISIBILITY RANGES
	# ========================================================================
	for k in buckets.keys():
		var key_str: String = str(k)
		var list: Array = buckets[key_str]
		if list.is_empty():
			continue
		var parts := _get_prop_parts(key_str)
		if parts.is_empty():
			continue
		var is_grass: bool = (key_str in ["grass_lush", "grass_dry_tall", "wildflower"])
		var is_small: bool = is_grass or (key_str in ["shrub", "fern", "rock"])
		var vis_end := clampf(max_vis_dist * 0.42, 58.0, 95.0) if is_grass else (max_vis_dist * 0.65 if is_small else max_vis_dist)
		for p_idx in range(parts.size()):
			var part: Dictionary = parts[p_idx]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part["mesh"]
			mm.instance_count = list.size()
			var local_xf: Transform3D = part["xform"]
			for idx in range(list.size()):
				var world_xf: Transform3D = list[idx]
				mm.set_instance_transform(idx, world_xf * local_xf)

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MM_%s_%d" % [key_str, p_idx]
			mmi.multimesh = mm
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_end_margin = 14.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(mmi)
