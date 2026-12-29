class_name VegetationScatter
extends RefCounted
## MultiMeshInstance3D vegetation & coastal rock scatterer for Stage 2 chunks.
## Extracts and caches meshes from our sculpted Blender GLBs so each species renders
## in 1-2 batched draw calls per chunk, with strict road/building exclusion and
## distance visibility ranges for Android performance.

const PROP_PATHS := {
	"palm_tall": "res://assets/props/palm_tall.glb",
	"palm_curved": "res://assets/props/palm_curved.glb",
	"shade_a": "res://assets/props/shade_tree_a.glb",
	"shade_b": "res://assets/props/shade_tree_b.glb",
	"pine": "res://assets/props/pine_tree.glb",
	"bush_tree": "res://assets/props/bush_tree.glb",
	"dry_tree": "res://assets/props/dry_tree.glb",
	"shrub": "res://assets/props/shrub_cluster.glb",
	"rock": "res://assets/props/coastal_rock.glb",
}

# Cache: prop_key -> Array of { "mesh": Mesh, "local_xform": Transform3D }
static var _mesh_cache: Dictionary = {}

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
			out_parts.append({ "mesh": mi.mesh, "xform": xf })
	for child in node.get_children():
		_collect_meshes(child, xf, out_parts)

static func scatter_for_chunk(parent: Node3D, coord: Vector2i, exclusion_rects: Array[Rect2],
		density_mul: float = 1.0, max_vis_dist: float = 210.0) -> void:
	var size := TerrainSampler.CHUNK_SIZE
	var ox := float(coord.x) * size - size * 0.5
	var oz := float(coord.y) * size - size * 0.5

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, 8702))

	# Bucket transforms per prop key
	var buckets: Dictionary = {}
	for k in PROP_PATHS.keys():
		buckets[k] = []

	var base_attempts := int(round(88.0 * clampf(density_mul, 0.35, 1.5)))
	for _i in range(base_attempts):
		var wx := ox + rng.randf_range(4.0, size - 4.0)
		var wz := oz + rng.randf_range(4.0, size - 4.0)

		# Keep clear of Stage 1 Simpang 87 Core (already hand-dressed!)
		if absf(wx) < 70.0 and absf(wz) < 70.0:
			continue
		# Keep clear of roads
		if TerrainSampler.is_near_road(wx, wz, 10.5):
			continue
		# Keep clear of buildings/pads
		var blocked := false
		for r in exclusion_rects:
			if r.has_point(Vector2(wx, wz)):
				blocked = true
				break
		if blocked:
			continue

		var h := TerrainSampler.get_height(wx, wz)
		if h < TerrainSampler.SEA_LEVEL + 0.15 or TerrainSampler.is_in_river_or_lake(wx, wz, 4.0):
			continue

		var region := TerrainSampler.get_region(wx, wz)
		var prop_key := ""
		var scale_val := 1.0

		match region:
			"coastal":
				if h < 1.8:
					if rng.randf() < 0.52:
						prop_key = "palm_curved" if rng.randf() < 0.55 else "palm_tall"
						scale_val = rng.randf_range(0.85, 1.22)
					elif rng.randf() < 0.78:
						prop_key = "rock"
						scale_val = rng.randf_range(0.75, 1.85)
					else:
						prop_key = "shrub"
						scale_val = rng.randf_range(0.7, 1.2)
				else:
					prop_key = "palm_tall" if rng.randf() < 0.6 else "shrub"
					scale_val = rng.randf_range(0.85, 1.15)
			"forest_hills":
				var r := rng.randf()
				if r < 0.42:
					prop_key = "pine"
					scale_val = rng.randf_range(0.82, 1.32)
				elif r < 0.65:
					prop_key = "shade_a" if rng.randf() < 0.5 else "shade_b"
					scale_val = rng.randf_range(0.88, 1.25)
				elif r < 0.80:
					prop_key = "bush_tree"
					scale_val = rng.randf_range(0.85, 1.2)
				elif r < 0.93:
					prop_key = "shrub"
					scale_val = rng.randf_range(0.8, 1.4)
				else:
					prop_key = "rock"
					scale_val = rng.randf_range(0.9, 1.9)
			"countryside":
				var r := rng.randf()
				if r < 0.28:
					prop_key = "bush_tree"
					scale_val = rng.randf_range(0.85, 1.22)
				elif r < 0.52:
					prop_key = "shade_a" if rng.randf() < 0.5 else "shade_b"
					scale_val = rng.randf_range(0.82, 1.18)
				elif r < 0.66:
					prop_key = "dry_tree"
					scale_val = rng.randf_range(0.85, 1.15)
				elif r < 0.90:
					prop_key = "shrub"
					scale_val = rng.randf_range(0.7, 1.3)
				else:
					prop_key = "rock"
					scale_val = rng.randf_range(0.65, 1.35)
			"residential":
				if rng.randf() < 0.42:
					prop_key = "shade_a" if rng.randf() < 0.55 else "palm_tall"
					scale_val = rng.randf_range(0.80, 1.05)
				elif rng.randf() < 0.65:
					prop_key = "shrub"
					scale_val = rng.randf_range(0.65, 1.05)
			"central_city":
				if rng.randf() < 0.24:
					prop_key = "palm_tall" if rng.randf() < 0.65 else "shade_b"
					scale_val = rng.randf_range(0.80, 1.0)
			"industrial":
				if rng.randf() < 0.16:
					prop_key = "dry_tree" if rng.randf() < 0.5 else "shrub"
					scale_val = rng.randf_range(0.75, 1.05)

		if prop_key == "":
			continue

		var yaw := rng.randf_range(0.0, TAU)
		var tilt_x := rng.randf_range(-0.04, 0.04)
		var tilt_z := rng.randf_range(-0.04, 0.04)
		var basis := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z)).scaled(Vector3.ONE * scale_val)
		# Sink base slightly (-0.12m) so trees/rocks never float on slopes
		var xf := Transform3D(basis, Vector3(wx, h - 0.12, wz))
		(buckets[prop_key] as Array).append(xf)

	# Emit batched MultiMeshInstance3D per species
	for k in buckets.keys():
		var key_str: String = str(k)
		var list: Array = buckets[key_str]
		if list.is_empty():
			continue
		var parts := _get_prop_parts(key_str)
		if parts.is_empty():
			continue
		var is_small: bool = (key_str == "shrub" or key_str == "rock")
		var vis_end := max_vis_dist * (0.65 if is_small else 1.0)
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
			mmi.name = "MM_%s_%d" % [k, p_idx]
			mmi.multimesh = mm
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_end_margin = 18.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(mmi)
