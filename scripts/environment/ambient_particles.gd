class_name AmbientParticles
extends Node3D
## Stage 2.2 Android-Optimized Environmental GPU Particle System for MILESTONE 87.
## Anchored around the active player/camera (never simulated globally across the 1.3km map):
## - Sunlit roadside / dirt-road dust motes
## - Forest / park falling leaves
## - Ground-level rainwater splashes (during Light/Heavy Rain)
## - Coastal sea-spray mist (in Coastal region)

var dust_particles: GPUParticles3D
var leaf_particles: GPUParticles3D
var splash_particles: GPUParticles3D
var sea_spray_particles: GPUParticles3D

var _quality: String = "medium"

func _ready() -> void:
	dust_particles = _make_emitter("DustMotes", 48, 3.8, Vector3(16.0, 4.5, 16.0),
		Vector3(0.4, 0.15, 0.2), 0.3, 0.9, Vector3(0.0, 0.02, 0.0),
		Vector3(0.07, 0.07, 0.07), Color(0.92, 0.86, 0.72, 0.32))
	leaf_particles = _make_emitter("FallingLeaves", 32, 4.5, Vector3(18.0, 3.0, 18.0),
		Vector3(0.6, -0.8, 0.3), 0.6, 1.4, Vector3(0.0, -0.45, 0.0),
		Vector3(0.14, 0.02, 0.09), Color(0.36, 0.56, 0.24, 0.82))
	splash_particles = _make_emitter("RainSplashes", 80, 0.28, Vector3(14.0, 0.2, 14.0),
		Vector3(0.0, 1.0, 0.0), 1.4, 2.8, Vector3(0.0, -9.8, 0.0),
		Vector3(0.08, 0.04, 0.08), Color(0.80, 0.88, 0.94, 0.50))
	sea_spray_particles = _make_emitter("CoastalSeaSpray", 36, 2.8, Vector3(18.0, 2.2, 18.0),
		Vector3(0.2, 0.35, -0.8), 0.8, 1.8, Vector3(0.0, -0.15, 0.0),
		Vector3(0.16, 0.16, 0.16), Color(0.88, 0.94, 0.96, 0.26))

func _make_emitter(ename: String, amt: int, life: float, box_ext: Vector3,
		dir: Vector3, vmin: float, vmax: float, grav: Vector3,
		mesh_size: Vector3, col: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = ename
	p.amount = amt
	p.lifetime = life
	p.emitting = false
	p.visibility_aabb = AABB(-box_ext * 1.4, box_ext * 2.8)

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = box_ext
	proc.direction = dir.normalized()
	proc.spread = 35.0
	proc.initial_velocity_min = vmin
	proc.initial_velocity_max = vmax
	proc.gravity = grav
	p.process_material = proc

	var bm := BoxMesh.new()
	bm.size = mesh_size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	p.draw_pass_1 = bm
	add_child(p)
	return p

func set_quality(preset: String) -> void:
	_quality = preset.to_lower()
	match _quality:
		"low":
			dust_particles.amount = 16
			leaf_particles.amount = 12
			splash_particles.amount = 32
			sea_spray_particles.amount = 12
		"medium":
			dust_particles.amount = 36
			leaf_particles.amount = 24
			splash_particles.amount = 64
			sea_spray_particles.amount = 28
		"high":
			dust_particles.amount = 56
			leaf_particles.amount = 40
			splash_particles.amount = 110
			sea_spray_particles.amount = 44
		"ultra":
			dust_particles.amount = 80
			leaf_particles.amount = 64
			splash_particles.amount = 160
			sea_spray_particles.amount = 64

func update_for_context(target_pos: Vector3, region: String, rain_intensity: float, night_factor: float) -> void:
	if _quality == "low":
		dust_particles.emitting = false
		leaf_particles.emitting = false
		sea_spray_particles.emitting = false
		splash_particles.emitting = rain_intensity > 0.35
		splash_particles.global_position = Vector3(target_pos.x, TerrainSampler.get_height(target_pos.x, target_pos.z) + 0.15, target_pos.z)
		return

	var ground_y := TerrainSampler.get_height(target_pos.x, target_pos.z)
	dust_particles.global_position = target_pos + Vector3(0.0, 2.5, 0.0)
	leaf_particles.global_position = target_pos + Vector3(0.0, 7.0, 0.0)
	splash_particles.global_position = Vector3(target_pos.x, ground_y + 0.15, target_pos.z)
	sea_spray_particles.global_position = target_pos + Vector3(0.0, 1.8, 0.0)

	var is_raining := rain_intensity > 0.10
	dust_particles.emitting = (not is_raining) and (night_factor < 0.75) and (region in ["countryside", "industrial", "central_city", "residential", "forest_hills"])
	leaf_particles.emitting = (region in ["forest_hills", "residential", "countryside"])
	splash_particles.emitting = is_raining
	sea_spray_particles.emitting = (region == "coastal")
