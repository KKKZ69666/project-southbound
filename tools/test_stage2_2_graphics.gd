extends Node
## Automated Stage 2.2 Complete Graphics & Visual Overhaul verification suite for MILESTONE 87.
## Verifies all 10 graphical systems, shader bindings, 4-tier preset differences,
## ambient GPU particles, motion blur at rest, ReflectionProbe, night OmniLights, and metrics.

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 2.2 GRAPHICS OVERHAUL QA SUITE ===")
	var t0 := Time.get_ticks_usec()
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	_assert(packed != null, "Load main.tscn")
	if not packed:
		get_tree().quit(1)
		return
	var main := packed.instantiate()
	add_child(main)
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("METRIC: Scene instantiate time = %.1f ms" % load_ms)
	call_deferred("_run_checks", main)

func _run_checks(main: Node) -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

	var world := main.get_node_or_null("Simpang87World") as WorldBuilder
	var player := main.get_node_or_null("RyuDX") as PlayerController
	_assert(world != null and player != null, "WorldBuilder and RyuDX active")
	if not world or not player:
		get_tree().quit(1)
		return

	var sw := world.sky_weather
	var ow := world.ocean_water
	var env := sw.world_env.environment

	# 1. Verify all 5 custom Stage 2.2 shaders loaded & bound
	var t_mat := MaterialLibrary.get_terrain_splat_material()
	_assert(t_mat != null and t_mat.shader != null, "Terrain PBR splat shader bound")
	_assert(t_mat.get_shader_parameter("grass_normal") != null and t_mat.get_shader_parameter("rock_normal") != null, "Terrain PBR normal maps bound")
	_assert(sw.sky_mat != null and sw.sky_mat.shader != null, "Atmospheric scattering sky shader bound")
	_assert(ow.water_mat != null and ow.water_mat.shader != null, "Advanced ocean water shader bound")
	_assert(ow.inland_mat != null and ow.inland_mat.shader != null, "Flowing inland river/lake shader bound")
	_assert(sw.post_fx != null and sw.post_fx.blur_mat != null and sw.post_fx.blur_mat.shader != null, "Velocity motion blur shader bound")

	# 2. Verify PostFX Motion Blur has ZERO permanent blur at rest
	await get_tree().process_frame
	await get_tree().process_frame
	var rest_blur: float = float(sw.post_fx.blur_mat.get_shader_parameter("blur_strength"))
	_assert(rest_blur < 0.001, "Motion blur is 0.000 at rest (no permanent screen blur, got %.4f)" % rest_blur)

	# 3. Verify GPU AmbientParticles context switching (Dust, Leaves, Rain Splashes, Coastal Sea-Spray)
	var ap := sw.ambient_particles
	_assert(ap != null and ap.dust_particles != null and ap.leaf_particles != null and ap.splash_particles != null and ap.sea_spray_particles != null, "All 4 GPU AmbientParticle emitters instantiated")
	GameSettings.apply_graphics_preset("high")
	ap.update_for_context(Vector3(0.0, 0.2, 170.0), "coastal", 0.0, 0.0)
	_assert(ap.sea_spray_particles.emitting and not ap.splash_particles.emitting, "Coastal region activates sea-spray particles")
	ap.update_for_context(Vector3(-350.0, 18.0, -250.0), "forest_hills", 0.0, 0.0)
	_assert(ap.leaf_particles.emitting and ap.dust_particles.emitting, "Forest/Hills activates falling leaves & sunlit dust")
	ap.update_for_context(Vector3(0.0, 0.2, 0.0), "central_city", 0.85, 0.0)
	_assert(ap.splash_particles.emitting and not ap.dust_particles.emitting, "Rain activates ground splash particles & suppresses dust")

	# 4. Verify ReflectionProbe & Dynamic Night Streetlamp OmniLights
	_assert(sw.reflection_probe != null and sw.reflection_probe.visible, "Global ReflectionProbe active on HIGH")
	sw.set_time_preset("night")
	var lit_lamps := 0
	for l in sw._night_street_lights:
		if l.visible and l.light_energy > 1.0:
			lit_lamps += 1
	_assert(lit_lamps == 6, "All 6 dynamic Night Streetlamp OmniLights illuminated at night (%d)" % lit_lamps)

	# 5. Compare all 4 Android Graphics Presets (LOW / MEDIUM / HIGH / ULTRA)
	for preset in ["low", "medium", "high", "ultra"]:
		GameSettings.apply_graphics_preset(preset)
		var q_water: int = int(ow.water_mat.get_shader_parameter("water_quality"))
		print("METRIC [%s]: shadow=%.0fm blur=%.1f glow=%s probe=%s water_q=%d rain_max=%d chunks=%d" % [
			preset.to_upper(), sw.sun_light.directional_shadow_max_distance, sw.sun_light.shadow_blur,
			str(env.glow_enabled), str(sw.reflection_probe.visible), q_water, sw._max_rain_amount,
			world.world_streamer.get_loaded_chunk_count()
		])

	GameSettings.apply_graphics_preset("low")
	_assert(not env.glow_enabled and not sw.reflection_probe.visible and not sw.post_fx.blur_rect.visible, "LOW disables bloom, ReflectionProbe & motion blur")
	GameSettings.apply_graphics_preset("ultra")
	_assert(env.glow_enabled and env.glow_bloom > 0.15 and sw.reflection_probe.visible and int(ow.water_mat.get_shader_parameter("water_quality")) == 3, "ULTRA enables enhanced bloom, ReflectionProbe & Water Quality 3")
	GameSettings.apply_graphics_preset("high")

	# 6. Verify 60-minute TimeManager & 6-state WeatherManager preserved
	_assert(is_equal_approx(WorldTimeManager.REAL_SECONDS_PER_GAME_DAY, 3600.0), "60-minute real-world day cycle preserved")
	_assert(WeatherManager.WEATHER_TYPES.size() == 6, "All 6 dynamic weather types preserved")

	print("=== STAGE 2.2 SUMMARY: %d failures ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
