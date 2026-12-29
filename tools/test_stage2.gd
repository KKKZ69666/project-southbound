extends Node
## Automated headless Stage 2 verification suite for MILESTONE 87.
## Run with: ~/tools/godot --headless --path ~/project-southbound res://tools/test_stage2.tscn

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 2 HEADLESS TEST SUITE ===")
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	_assert(packed != null, "Load main.tscn")
	if not packed:
		get_tree().quit(1)
		return
	var main := packed.instantiate()
	add_child(main)
	call_deferred("_run_checks", main)

func _run_checks(main: Node) -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

	var world := main.get_node_or_null("Simpang87World") as WorldBuilder
	var player := main.get_node_or_null("RyuDX") as PlayerController
	var cam := main.get_node_or_null("ThirdPersonCamera") as ThirdPersonCamera
	_assert(world != null and player != null and cam != null, "Core world, RyuDX & Camera instantiated")
	if not world or not player:
		get_tree().quit(1)
		return

	# 1. Verify all 6 geographical regions & genuine 3D height variation
	var samples := {
		"central_city": Vector2(0.0, -110.0),
		"residential": Vector2(-120.0, -40.0),
		"industrial": Vector2(120.0, 20.0),
		"countryside": Vector2(185.0, -160.0),
		"coastal": Vector2(0.0, 185.0),
		"forest_hills": Vector2(-225.0, -160.0),
	}
	var min_h := 999.0
	var max_h := -999.0
	for expected_reg in samples.keys():
		var pt: Vector2 = samples[expected_reg]
		var reg := TerrainSampler.get_region(pt.x, pt.y)
		var h := TerrainSampler.get_height(pt.x, pt.y)
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
		_assert(reg == expected_reg, "Region '%s' classified at (%.0f, %.0f), height=%.2fm" % [expected_reg, pt.x, pt.y, h])
	_assert((max_h - min_h) > 10.0, "Real 3D terrain elevation variation verified (range=%.2fm)" % (max_h - min_h))

	# 2. Verify OceanWater & SkyWeatherController
	_assert(world.ocean_water != null and world.ocean_water.water_mesh != null, "OceanWater active at SEA_LEVEL=%.1f" % TerrainSampler.SEA_LEVEL)
	_assert(world.sky_weather != null and world.sky_weather.sun_light != null, "SkyWeatherController active")

	# 3. Verify Chunk Streaming (load & unload) + Player Terrain Traversal across regions
	var streamer := world.world_streamer
	_assert(streamer != null and streamer.get_loaded_chunk_count() >= 9, "WorldStreamer loaded %d initial chunks" % (streamer.get_loaded_chunk_count() if streamer else 0))

	# Move RyuDX to Coastal Beach, verify chunk loads & player stands on sand without falling
	var beach_x := 8.0
	var beach_z := 168.0
	var beach_y := TerrainSampler.get_height(beach_x, beach_z)
	player.global_position = Vector3(beach_x, beach_y + 0.5, beach_z)
	streamer.force_update_for_position(player.global_position)
	for _i in range(25):
		await get_tree().physics_frame
	_assert(streamer.loaded_chunks.has(Vector2i(0, 2)), "Coastal chunk (0,2) streamed in")
	_assert(absf(player.global_position.y - beach_y) < 1.2, "RyuDX stands solidly on Coastal Beach (player_y=%.2f vs terrain=%.2f)" % [player.global_position.y, beach_y])

	# Move RyuDX to Forest & Hills (-210, -160), verify far southern chunks unload & player stands on hillside
	var hill_x := -210.0
	var hill_z := -160.0
	var hill_y := TerrainSampler.get_height(hill_x, hill_z)
	player.global_position = Vector3(hill_x, hill_y + 0.6, hill_z)
	streamer.force_update_for_position(player.global_position)
	for _i in range(25):
		await get_tree().physics_frame
	_assert(streamer.loaded_chunks.has(Vector2i(-2, -1)), "Forest Highlands chunk (-2,-1) streamed in")
	_assert(not streamer.loaded_chunks.has(Vector2i(2, 2)), "Far opposite chunk (2,2) unloaded cleanly")
	_assert(streamer.loaded_chunks.has(Vector2i(0, 0)), "Persistent Stage 1 core chunk (0,0) stayed loaded")
	_assert(absf(player.global_position.y - hill_y) < 1.5, "RyuDX stands solidly on Forest Hillside (player_y=%.2f vs terrain=%.2f)" % [player.global_position.y, hill_y])

	# 4. Verify MultiMesh vegetation exists in loaded chunks
	var mm_count := 0
	for ch in streamer.loaded_chunks.values():
		for child in (ch as Node).get_children():
			if child is MultiMeshInstance3D:
				mm_count += 1
	_assert(mm_count >= 5, "MultiMeshInstance3D vegetation batches present (%d batches)" % mm_count)

	# 5. Verify Day / Sunset / Night lighting & emissive activation
	var sw := world.sky_weather
	sw.set_time_preset("day")
	var day_energy := sw.sun_light.light_energy
	sw.set_time_preset("sunset")
	var sunset_phase := sw.current_phase
	sw.set_time_preset("night")
	var night_energy := sw.sun_light.light_energy
	var lamp_emit := MaterialLibrary.get_dynamic_lamp_material().emission_energy_multiplier
	_assert(day_energy > night_energy + 0.5, "Day (%.2f) brighter than Night (%.2f)" % [day_energy, night_energy])
	_assert(sunset_phase == "sunset", "Sunset lighting phase active")
	_assert(lamp_emit > 2.0, "Streetlamps glow dynamically at night (emission=%.2f)" % lamp_emit)

	# 6. Verify Weather system (Clear, Cloudy, Rain, Foggy)
	sw.set_time_preset("day")
	sw.set_weather("rain")
	_assert(sw.rain_particles.emitting, "Rain weather activates RainParticles")
	sw.set_weather("foggy")
	var fog_d := sw.world_env.environment.fog_density
	_assert(fog_d > 0.004, "Foggy weather increases fog density (%.4f)" % fog_d)
	sw.set_weather("clear")
	_assert(not sw.rain_particles.emitting, "Clear weather disables RainParticles")

	# 7. Verify all 4 Android Graphics Presets (LOW / MEDIUM / HIGH / ULTRA) genuinely change rendering
	GameSettings.apply_graphics_preset("low")
	var low_shadow := sw.sun_light.directional_shadow_max_distance
	var low_rad := streamer.load_radius
	GameSettings.apply_graphics_preset("ultra")
	var ultra_shadow := sw.sun_light.directional_shadow_max_distance
	var ultra_rad := streamer.load_radius
	GameSettings.apply_graphics_preset("high")
	_assert(ultra_shadow > low_shadow + 100.0, "Graphics presets scale shadow distance (Low=%.0fm -> Ultra=%.0fm)" % [low_shadow, ultra_shadow])
	_assert(ultra_rad > low_rad, "Graphics presets scale chunk streaming radius (Low=%d -> Ultra=%d)" % [low_rad, ultra_rad])

	print("=== STAGE 2 SUMMARY: %d failures ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
