class_name OceanWater
extends Node3D
## Large mobile-compatible coastal ocean plane & invisible underwater floor
## covering the entire Southern shoreline of MILESTONE 87 (Pantai Selatan) out to the horizon.

var water_mesh: MeshInstance3D
var water_mat: ShaderMaterial

func _ready() -> void:
	_build_ocean()

func _build_ocean() -> void:
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "OceanSurface"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000.0, 760.0)
	plane.subdivide_width = 64
	plane.subdivide_depth = 36
	water_mesh.mesh = plane
	water_mesh.position = Vector3(0.0, TerrainSampler.SEA_LEVEL, 540.0)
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
	floor_body.position = Vector3(0.0, -6.2, 540.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 1.0, 760.0)
	cs.shape = box
	floor_body.add_child(cs)
	add_child(floor_body)

func set_sky_tint(col: Color) -> void:
	if water_mat:
		water_mat.set_shader_parameter("sky_tint", Vector3(col.r, col.g, col.b))

func set_quality(preset: String) -> void:
	if not water_mesh:
		return
	var plane := water_mesh.mesh as PlaneMesh
	if not plane:
		return
	match preset:
		"low":
			plane.subdivide_width = 24
			plane.subdivide_depth = 14
		"medium":
			plane.subdivide_width = 40
			plane.subdivide_depth = 24
		"high":
			plane.subdivide_width = 56
			plane.subdivide_depth = 32
		"ultra":
			plane.subdivide_width = 72
			plane.subdivide_depth = 44
