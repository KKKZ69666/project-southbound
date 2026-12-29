class_name MaterialLibrary
extends RefCounted
## Centralized, cached PBR material loader for MILESTONE 87.
## Reuses StandardMaterial3D instances across world geometry to minimize Android draw calls & VRAM.

static var _cache: Dictionary = {}

static func clear_cache() -> void:
	_cache.clear()

static func get_pbr(tex_name: String, uv_scale: Vector3 = Vector3.ONE,
		tint: Color = Color.WHITE, roughness_mul: float = 1.0,
		metallic: float = 0.0, triplanar: bool = true) -> StandardMaterial3D:
	var key := "%s|%.2f,%.2f|%.2f,%.2f,%.2f|%.2f|%.2f|%s" % [
		tex_name, uv_scale.x, uv_scale.y, tint.r, tint.g, tint.b,
		roughness_mul, metallic, str(triplanar)
	]
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.roughness = clampf(roughness_mul, 0.05, 1.0)
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = triplanar
	mat.uv1_scale = uv_scale

	var base_dir := "res://assets/textures/%s" % tex_name
	var albedo_path := "%s/albedo.jpg" % base_dir
	var normal_path := "%s/normal.jpg" % base_dir
	var rough_path := "%s/rough.jpg" % base_dir

	if ResourceLoader.exists(albedo_path):
		mat.albedo_texture = load(albedo_path)
	if ResourceLoader.exists(normal_path):
		mat.normal_enabled = true
		mat.normal_texture = load(normal_path)
		mat.normal_scale = 1.08
	if ResourceLoader.exists(rough_path):
		mat.roughness_texture = load(rough_path)

	_cache[key] = mat
	return mat

static func get_flat(color: Color, roughness: float = 0.7, metallic: float = 0.0,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var key := "flat|%.2f,%.2f,%.2f,%.2f|%.2f|%.2f|%.2f,%.2f,%.2f|%.2f" % [
		color.r, color.g, color.b, color.a, roughness, metallic,
		emission.r, emission.g, emission.b, emission_energy
	]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_cache[key] = mat
	return mat

static func get_foliage(tint: Color = Color(0.24, 0.38, 0.18)) -> StandardMaterial3D:
	var key := "foliage|%.2f,%.2f,%.2f" % [tint.r, tint.g, tint.b]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.82
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Subtle backlit leaf translucency (mobile-friendly subsurface approximation)
	mat.backlight_enabled = true
	mat.backlight = Color(0.24, 0.36, 0.12)
	if ResourceLoader.exists("res://assets/textures/grass/albedo.jpg"):
		mat.albedo_texture = load("res://assets/textures/grass/albedo.jpg")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.42, 0.42, 0.42)
	if ResourceLoader.exists("res://assets/textures/grass/normal.jpg"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/grass/normal.jpg")
		mat.normal_scale = 0.78
	_cache[key] = mat
	return mat

static var _terrain_mat: ShaderMaterial = null
static var _road_asphalt_mats: Dictionary = {}
static var _night_window_mat: StandardMaterial3D = null
static var _night_lamp_mat: StandardMaterial3D = null

static func get_road_asphalt_material(with_edge_lines: bool = true) -> ShaderMaterial:
	var key := "edged" if with_edge_lines else "plain"
	if _road_asphalt_mats.has(key):
		return _road_asphalt_mats[key]
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/world/road_asphalt.gdshader")
	if ResourceLoader.exists("res://assets/textures/asphalt/albedo.jpg"):
		sm.set_shader_parameter("asphalt_albedo", load("res://assets/textures/asphalt/albedo.jpg"))
	if ResourceLoader.exists("res://assets/textures/asphalt/normal.jpg"):
		sm.set_shader_parameter("asphalt_normal", load("res://assets/textures/asphalt/normal.jpg"))
	if ResourceLoader.exists("res://assets/textures/asphalt/rough.jpg"):
		sm.set_shader_parameter("asphalt_rough", load("res://assets/textures/asphalt/rough.jpg"))
	sm.set_shader_parameter("show_edge_lines", 1.0 if with_edge_lines else 0.0)
	_road_asphalt_mats[key] = sm
	return sm

static func get_terrain_splat_material() -> ShaderMaterial:
	if _terrain_mat != null:
		return _terrain_mat
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/world/terrain_splat.gdshader")
	if ResourceLoader.exists("res://assets/textures/grass/albedo.jpg"):
		sm.set_shader_parameter("grass_albedo", load("res://assets/textures/grass/albedo.jpg"))
	if ResourceLoader.exists("res://assets/textures/grass/normal.jpg"):
		sm.set_shader_parameter("grass_normal", load("res://assets/textures/grass/normal.jpg"))
	if ResourceLoader.exists("res://assets/textures/dirt/albedo.jpg"):
		sm.set_shader_parameter("dirt_albedo", load("res://assets/textures/dirt/albedo.jpg"))
	if ResourceLoader.exists("res://assets/textures/sand/albedo.jpg"):
		sm.set_shader_parameter("sand_albedo", load("res://assets/textures/sand/albedo.jpg"))
	if ResourceLoader.exists("res://assets/textures/rock/albedo.jpg"):
		sm.set_shader_parameter("rock_albedo", load("res://assets/textures/rock/albedo.jpg"))
	if ResourceLoader.exists("res://assets/textures/rock/normal.jpg"):
		sm.set_shader_parameter("rock_normal", load("res://assets/textures/rock/normal.jpg"))
	_terrain_mat = sm
	return _terrain_mat

static func get_dynamic_window_material() -> StandardMaterial3D:
	if _night_window_mat != null:
		return _night_window_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.94, 0.98)
	mat.roughness = 0.11
	mat.metallic = 0.36
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
	if ResourceLoader.exists("res://assets/textures/building_windows/albedo.png"):
		mat.albedo_texture = load("res://assets/textures/building_windows/albedo.png")
	else:
		mat.albedo_color = Color(0.16, 0.24, 0.34)
	mat.emission_enabled = true
	if ResourceLoader.exists("res://assets/textures/building_windows/emission.png"):
		mat.emission = Color(1.0, 1.0, 1.0)
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_texture = load("res://assets/textures/building_windows/emission.png")
	else:
		mat.emission = Color(0.96, 0.74, 0.38)
	mat.emission_energy_multiplier = 0.0
	_night_window_mat = mat
	return _night_window_mat

static func get_dynamic_lamp_material() -> StandardMaterial3D:
	if _night_lamp_mat != null:
		return _night_lamp_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.93, 0.80)
	mat.roughness = 0.22
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.44)
	mat.emission_energy_multiplier = 0.35
	_night_lamp_mat = mat
	return _night_lamp_mat

static func set_night_illumination(factor: float) -> void:
	var f := clampf(factor, 0.0, 1.0)
	if _night_window_mat:
		_night_window_mat.emission_energy_multiplier = f * 1.25
	if _night_lamp_mat:
		_night_lamp_mat.emission_energy_multiplier = 0.28 + f * 3.8

static func set_surface_wetness(wetness: float) -> void:
	var w := clampf(wetness, 0.0, 1.0)
	if _terrain_mat:
		_terrain_mat.set_shader_parameter("wetness", w)
	for rm in _road_asphalt_mats.values():
		var sm := rm as ShaderMaterial
		if sm:
			sm.set_shader_parameter("wetness", w)
	for k in _cache.keys():
		if str(k).begins_with("asphalt|") or str(k).begins_with("sidewalk|"):
			var mat := _cache[k] as StandardMaterial3D
			if mat:
				mat.roughness = lerpf(0.88, 0.26, w)

