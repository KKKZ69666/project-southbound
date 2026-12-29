class_name TerrainChunk
extends Node3D
## Generates a seamless 120m x 120m subdivided 3D terrain mesh + matching
## ConcavePolygonShape3D collision for chunk (cx, cz) using TerrainSampler.
## Adjacent chunks share identical border vertices so zero terrain seams appear.

const GRID_RES := 24 # 24x24 quads = 5m vertex spacing per 120m chunk

var chunk_coord: Vector2i = Vector2i.ZERO
var mesh_instance: MeshInstance3D
var static_body: StaticBody3D

func build(coord: Vector2i) -> void:
	chunk_coord = coord
	var size := TerrainSampler.CHUNK_SIZE
	var origin_x := float(coord.x) * size - size * 0.5
	var origin_z := float(coord.y) * size - size * 0.5
	var step := size / float(GRID_RES)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var row_len := GRID_RES + 1
	verts.resize(row_len * row_len)
	normals.resize(row_len * row_len)
	colors.resize(row_len * row_len)
	uvs.resize(row_len * row_len)

	for gz in range(row_len):
		var wz := origin_z + float(gz) * step
		for gx in range(row_len):
			var wx := origin_x + float(gx) * step
			var idx := gz * row_len + gx
			var h := TerrainSampler.get_height(wx, wz)
			var n := TerrainSampler.get_normal(wx, wz)
			verts[idx] = Vector3(wx, h, wz)
			normals[idx] = n
			colors[idx] = TerrainSampler.get_splat_weights(wx, wz, h, n)
			uvs[idx] = Vector2(wx * 0.08, wz * 0.08)

	indices.resize(GRID_RES * GRID_RES * 6)
	var p := 0
	for gz in range(GRID_RES):
		for gx in range(GRID_RES):
			var i00 := gz * row_len + gx
			var i10 := i00 + 1
			var i01 := i00 + row_len
			var i11 := i01 + 1
			indices[p] = i00
			indices[p + 1] = i10
			indices[p + 2] = i01
			indices[p + 3] = i10
			indices[p + 4] = i11
			indices[p + 5] = i01
			p += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh_%d_%d" % [coord.x, coord.y]
	mesh_instance.mesh = arr_mesh
	mesh_instance.material_override = MaterialLibrary.get_terrain_splat_material()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)

	# Exact matching terrain collision
	static_body = StaticBody3D.new()
	static_body.name = "TerrainCol_%d_%d" % [coord.x, coord.y]
	static_body.collision_layer = 1
	static_body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for k in range(indices.size()):
		faces[k] = verts[indices[k]]
	shape.set_faces(faces)
	col.shape = shape
	static_body.add_child(col)
	add_child(static_body)
