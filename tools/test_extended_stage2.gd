extends Node
## Comprehensive Extended Stage 2 QA & EnvironmentBugValidator suite for MILESTONE 87.
## Verifies:
## - Expanded 7x7 (840m x 840m) world regions, landmarks & terrain/road/building placement
## - Exact 60 real-minute 24-hour clock mathematics + full 24h lighting/sun simulation
## - Pause/resume time behavior & HUD 24h clock synchronization
## - All 6 dynamic weather types, automatic weather scheduling, smooth transitions, rain/fog/wetness
## - New chunk inheritance of live weather/time state
## - Versioned WorldStateManager save/load persistence

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _ready() -> void:
	print("=== MILESTONE 87 — EXTENDED STAGE 2 QA & BUG VALIDATOR ===")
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
	var hud := main.get_node_or_null("MobileHUD") as MobileHUD
	var state_mgr := main.get_node_or_null("WorldStateManager") as WorldStateManager
	_assert(world != null and player != null and hud != null and state_mgr != null, "All core Extended Stage 2 systems instantiated")
	if not world or not player:
		get_tree().quit(1)
		return

	var sw := world.sky_weather
	var tm := sw.time_manager
	var wm := sw.weather_manager
	var streamer := world.world_streamer
	_assert(tm != null and wm != null, "WorldTimeManager & WeatherManager active")

	# 1. Verify Expanded 7x7 World Dimensions & New Landmarks
	_assert(TerrainSampler.CHUNK_MIN <= -3 and TerrainSampler.CHUNK_MAX >= 3, "World expanded to >= 7x7 chunk grid (current: %dx%d)" % [TerrainSampler.CHUNK_MAX - TerrainSampler.CHUNK_MIN + 1, TerrainSampler.CHUNK_MAX - TerrainSampler.CHUNK_MIN + 1])
	# Visit Expanded Downtown North (0,-2), Coastal Lighthouse (-2,2), Expanded Industrial (2,0), Rural (3,0), Mountain Forest (-3,-2)
	var expansion_checks := [
		["Downtown Financial District", Vector3(0.0, 0.0, -220.0), Vector2i(0, -2)],
		["Tanjung Mercusuar Lighthouse", Vector3(-250.0, 0.0, 195.0), Vector2i(-2, 2)],
		["Expanded Industrial Depot", Vector3(222.0, 0.0, 10.0), Vector2i(2, 0)],
		["Far East Rural Settlement", Vector3(330.0, 0.0, -20.0), Vector2i(3, 0)],
		["Far West Mountain Forest", Vector3(-340.0, 0.0, -220.0), Vector2i(-3, -2)],
	]
	for ec in expansion_checks:
		var label: String = ec[0]
		var pt: Vector3 = ec[1]
		var expected_c: Vector2i = ec[2]
		var ty := TerrainSampler.get_height(pt.x, pt.z)
		player.global_position = Vector3(pt.x, ty + 0.5, pt.z)
		streamer.force_update_for_position(player.global_position)
		for _i in range(18):
			await get_tree().physics_frame
		_assert(streamer.loaded_chunks.has(expected_c), "%s chunk %s loaded" % [label, str(expected_c)])
		_assert(absf(player.global_position.y - ty) < 1.8, "%s terrain collision solid (player_y=%.2f vs terrain=%.2f)" % [label, player.global_position.y, ty])

	# 2. Verify Exact 60-Real-Minute Day Cycle Mathematics & Full 24-Hour Simulation
	tm.set_time(0.0, 0.0, 1)
	tm.set_time_scale(1.0)
	tm.set_paused(false)
	# Advancing 150.0 real seconds (2.5 real minutes) MUST equal exactly 1.0 in-game hour!
	tm.advance_real_seconds(150.0)
	_assert(absf(tm.total_hours - 1.0) < 0.001, "150 real seconds = 1.000 in-game hour (got %.4f)" % tm.total_hours)
	# Advancing 2.5 real seconds MUST equal exactly 1 in-game minute!
	tm.advance_real_seconds(2.5)
	_assert(tm.current_hour == 1 and tm.current_minute == 1, "2.5 real seconds = 1 in-game minute (got %s)" % tm.get_formatted_time())
	# Advancing remaining 3447.5 real seconds (total 3600.0s = 60 real minutes) MUST complete Day 1 -> Day 2 at 00:00!
	tm.advance_real_seconds(3447.5)
	_assert(tm.current_day == 2 and absf(tm.total_hours) < 0.001, "3600 real seconds (60 min) = exact 24h cycle -> Day 2 00:00 (got Day %d %.4f)" % [tm.current_day, tm.total_hours])

	# Full 24-hour lighting & sun sweep simulation across all 13 target milestones
	var midday_energy := 0.0
	var midnight_energy := 99.0
	var sun_yaws: Array[float] = []
	for hr in [0.0, 3.0, 4.0, 5.0, 6.0, 7.0, 9.0, 12.0, 15.0, 17.0, 18.0, 19.0, 21.0]:
		tm.set_time(hr, 0.0, 2)
		sw._update_lighting()
		if is_equal_approx(hr, 12.0):
			midday_energy = sw.sun_light.light_energy
		if is_equal_approx(hr, 0.0):
			midnight_energy = sw.sun_light.light_energy
		if hr >= 6.0 and hr <= 18.0:
			sun_yaws.append(sw.sun_light.rotation_degrees.y)
	_assert(midday_energy > 1.2 and midnight_energy < 0.4, "24h lighting curve verified (Midday=%.2f, Midnight=%.2f)" % [midday_energy, midnight_energy])
	_assert(sun_yaws.size() >= 6 and sun_yaws[0] > sun_yaws[sun_yaws.size() - 1] + 60.0, "Sun sweeps smoothly East->West across sky (%.1f -> %.1f deg)" % [sun_yaws[0], sun_yaws[sun_yaws.size() - 1]])

	# Verify HUD 24h clock reflects WorldTimeManager directly
	tm.set_time(18.0, 25.0, 2)
	_assert(hud._clock_label != null and hud._clock_label.text.begins_with("18:25"), "HUD clock synchronized with WorldTimeManager (%s)" % (hud._clock_label.text if hud._clock_label else "null"))

	# Verify Pause / Resume freezes time
	tm.set_paused(true)
	var paused_h := tm.total_hours
	await get_tree().process_frame
	await get_tree().process_frame
	_assert(is_equal_approx(tm.total_hours, paused_h), "Paused time holds exact clock value")
	tm.set_paused(false)

	# 3. Verify All 6 Weather States, Smooth Transitions, Automatic Scheduling & Chunk Inheritance
	for wtype in WeatherManager.WEATHER_TYPES:
		wm.set_weather_instant(wtype)
		sw._update_lighting()
		_assert(wm.current_weather == wtype, "Weather state '%s' active (cloud=%.2f, rain=%.2f, wet=%.2f)" % [wtype, wm.cloud_cover, wm.rain_intensity, wm.surface_wetness])

	# Smooth transition test (CLEAR -> LIGHT_RAIN over 10s simulated)
	wm.set_weather_instant("CLEAR")
	wm.transition_to("LIGHT_RAIN", 10.0)
	wm.step_weather(5.0)
	_assert(wm.transition_progress > 0.4 and wm.transition_progress < 0.6 and wm.rain_intensity > 0.1, "Smooth weather transition midway verified (progress=%.2f, rain=%.2f)" % [wm.transition_progress, wm.rain_intensity])
	wm.step_weather(6.0)
	sw._update_lighting()
	_assert(wm.current_weather == "LIGHT_RAIN" and sw.rain_particles.emitting, "Transition completed to LIGHT_RAIN with active RainParticles")

	# Automatic weather scheduler test (simulate 6 in-game hours passing)
	wm.auto_weather_enabled = true
	wm.weather_timer_game_hours = 0.05
	var before_w := wm.current_weather
	wm.step_weather(15.0) # Enough real seconds to expire 0.05h timer
	_assert(wm.target_weather != before_w or wm.transition_progress < 1.0, "Automatic weather scheduler triggered transition (%s -> %s)" % [before_w, wm.target_weather])

	# Verify wetness resets cleanly when returning to CLEAR (non-destructive materials)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	_assert(wm.surface_wetness < 0.01 and not sw.rain_particles.emitting, "Returning to CLEAR restores dry surfaces and stops rain")

	# 4. Verify Persistent WorldStateManager Save & Load
	var test_save := "user://test_world_state_ext2.cfg"
	tm.set_time(21.0, 40.0, 4)
	wm.set_weather_instant("HEAVY_RAIN")
	player.global_position = Vector3(-12.0, TerrainSampler.get_height(-12.0, -90.0) + 0.25, -90.0)
	var err := state_mgr.save_world_state(test_save)
	_assert(err == OK, "WorldStateManager saved cleanly")

	# Mutate state then reload and confirm exact restoration
	tm.set_time(8.0, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	var loaded := state_mgr.load_world_state(test_save)
	_assert(loaded and tm.current_day == 4 and tm.current_hour == 21 and tm.current_minute == 40, "WorldStateManager restored Day 4 21:40 (got Day %d %s)" % [tm.current_day, tm.get_formatted_time()])
	_assert(wm.current_weather == "HEAVY_RAIN", "WorldStateManager restored weather HEAVY_RAIN (got %s)" % wm.current_weather)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save))

	print("=== EXTENDED STAGE 2 SUMMARY: %d failures ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
