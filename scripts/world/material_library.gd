class_name MaterialLibrary
extends RefCounted
## Centralized, cached PBR material loader for MILESTONE 87.
## Reuses StandardMaterial3D instances across world geometry to minimize Android draw calls & VRAM.

static var _cache: Dictionary = {}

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
		mat.normal_scale = 0.85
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

static func get_foliage(tint: Color = Color(0.28, 0.46, 0.22)) -> StandardMaterial3D:
	var key := "foliage|%.2f,%.2f,%.2f" % [tint.r, tint.g, tint.b]
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.82
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if ResourceLoader.exists("res://assets/textures/grass/albedo.jpg"):
		mat.albedo_texture = load("res://assets/textures/grass/albedo.jpg")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	if ResourceLoader.exists("res://assets/textures/grass/normal.jpg"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/grass/normal.jpg")
		mat.normal_scale = 0.7
	_cache[key] = mat
	return mat
