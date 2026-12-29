class_name OceanWater
extends Node3D
## Large mobile-compatible coastal ocean plane, inland river (Sungai Selatan),
## and Highland Lake (Danau Lembah) covering MILESTONE 87 (Stage 2.1).

var water_mesh: MeshInstance3D
var river_mesh: MeshInstance3D
var lake_mesh: MeshInstance3D
var water_mat: ShaderMaterial
var inland_mat: StandardMaterial3D

func _ready() -> void:
	_build_ocean()
	_build_inland_waters()

func _build_ocean() -> void:
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "OceanSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3000.0, 1200.0)
	plane.subdivide_width = 72
	plane.subdivide_depth = 40
	water_mesh.mesh = plane
	water_mesh.position = Vector3(0.0, TerrainSampler.SEA_LEVEL, 760.0)
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://scripts/environment/ocean_water.gdshader")
	water_mesh.material_override = water_mat
	add_child(water_mesh)

	# Invisible seabed floor below deep water so player/objects never fall into the void
	var floor_body := StaticBody3D.new()
	floor_body.name = "SeabedCollision"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	floor_body.position = Vector3(0.0, -6.5, 760.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000.0, 1.0, 1200.0)
	cs.shape = box
	floor_body.add_child(cs)
	add_child(floor_body)

func _build_inland_waters() -> void:
	inland_mat = StandardMaterial3D.new()
	inland_mat.albedo_color = Color(0.08, 0.36, 0.46, 0.86)
	inland_mat.roughness = 0.16
	inland_mat.metallic = 0.10
	inland_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inland_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 1. Highland Lake (Danau Lembah) at (312, -330)
	lake_mesh = MeshInstance3D.new()
	lake_mesh.name = "DanauLembahLake"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 56.0
	cyl.bottom_radius = 56.0
	cyl.height = 0.12
	cyl.radial_segments = 28
	lake_mesh.mesh = cyl
	lake_mesh.material_override = inland_mat
	lake_mesh.position = Vector3(312.0, TerrainSampler.RIVER_LEVEL, -330.0)
	lake_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake_mesh)

	# 2. Meandering Inland River (Sungai Selatan) from Lake (-330) to Ocean (+215)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 44
	var half_w := 14.0
	var z_start := -325.0
	var z_end := 215.0
	var y_riv := TerrainSampler.RIVER_LEVEL
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z0 := lerpf(z_start, z_end, t0)
		var z1 := lerpf(z_start, z_end, t1)
		var x0 := TerrainSampler.get_river_center_x(z0)
		var x1 := TerrainSampler.get_river_center_x(z1)
		var y0 := lerpf(y_riv, TerrainSampler.SEA_LEVEL + 0.04, clampf((z0 - 130.0) / 85.0, 0.0, 1.0))
		var y1 := lerpf(y_riv, TerrainSampler.SEA_LEVEL + 0.04, clampf((z1 - 130.0) / 85.0, 0.0, 1.0))
		var a := Vector3(x0 - half_w, y0, z0)
		var b := Vector3(x0 + half_w, y0, z0)
		var c := Vector3(x1 - half_w, y1, z1)
		var d := Vector3(x1 + half_w, y1, z1)
		st.set_normal(Vector3.UP)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)

	river_mesh = MeshInstance3D.new()
	river_mesh.name = "SungaiSelatanRiver"
	river_mesh.mesh = st.commit()
	river_mesh.material_override = inland_mat
	river_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river_mesh)

func set_sky_tint(col: Color) -> void:
	if water_mat:
		water_mat.set_shader_parameter("sky_tint", Vector3(col.r, col.g, col.b))
	if inland_mat:
		inland_mat.albedo_color = Color(0.08, 0.32, 0.40, 0.85).lerp(Color(col.r, col.g, col.b, 0.85), 0.22)

func set_quality(preset: String) -> void:
	if not water_mesh:
		return
	var plane := water_mesh.mesh as PlaneMesh
	if not plane:
		return
	match preset:
		"low":
			plane.subdivide_width = 28
			plane.subdivide_depth = 16
		"medium":
			plane.subdivide_width = 48
			plane.subdivide_depth = 26
		"high":
			plane.subdivide_width = 72
			plane.subdivide_depth = 40
		"ultra":
			plane.subdivide_width = 96
			plane.subdivide_depth = 52
