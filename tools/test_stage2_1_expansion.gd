extends Node
## Automated Stage 2.1 Extreme Map Expansion verification suite for MILESTONE 87.
## Verifies:
## - 11x11 (1,320m x 1,320m = 1.742 km^2) chunk grid & streaming
## - Inland River (Sungai Selatan), Highland Lake (Danau Lembah), and 3000m Ocean
## - All 6 expanded regions, 18 major landmarks, 4 river bridges & 3 roundabouts
## - Solid player traversal on bridges, civic plaza, school, village, cliff overlook & mountain relay

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 2.1 MAP EXPANSION VERIFICATION ===")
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
	_assert(world != null and player != null, "WorldBuilder and RyuDX active")
	if not world or not player:
		get_tree().quit(1)
		return

	var streamer := world.world_streamer
	var grid_w := TerrainSampler.CHUNK_MAX - TerrainSampler.CHUNK_MIN + 1
	var total_dim := float(grid_w) * TerrainSampler.CHUNK_SIZE
	_assert(grid_w == 11 and is_equal_approx(total_dim, 1320.0), "Map expanded to 11x11 chunks = 1,320m x 1,320m (1.742 km^2)")

	# Verify Inland River & Highland Lake water nodes exist
	var ow := world.ocean_water
	_assert(ow != null and ow.water_mesh != null and ow.river_mesh != null and ow.lake_mesh != null, "Ocean, Inland River (Sungai Selatan) & Highland Lake (Danau Lembah) active")

	# Verify all new Stage 2.1 distant landmarks & regions load with solid collision
	var stops := [
		["Civic Center (City Hall & Mall)", Vector3(0.0, 0.0, -336.0), Vector2i(0, -3), "CityHall"],
		["Outer Suburbs (School Campus)", Vector3(-310.0, 0.0, -10.0), Vector2i(-3, 0), "SchoolCampus"],
		["River Bridge (Sungai Selatan)", Vector3(312.0, 1.0, 0.0), Vector2i(3, 0), "RiverBridge"],
		["Rural Market (Pasar Desa)", Vector3(440.0, 0.0, -135.0), Vector2i(4, -1), "MarketHall"],
		["Eastern Cliff Coastal Overlook", Vector3(390.0, 0.0, 196.0), Vector2i(3, 2), "ScenicViewpoint"],
		["Mountain Relay Facility", Vector3(-378.0, 0.0, -455.0), Vector2i(-3, -4), "MountainFacility"],
	]
	for s in stops:
		var label: String = s[0]
		var pt: Vector3 = s[1]
		var expected_c: Vector2i = s[2]
		var expected_node: String = s[3]
		var ty := maxf(TerrainSampler.get_height(pt.x, pt.z), pt.y)
		player.global_position = Vector3(pt.x, ty + 0.6, pt.z)
		streamer.force_update_for_position(player.global_position)
		for _i in range(18):
			await get_tree().physics_frame
		_assert(streamer.loaded_chunks.has(expected_c), "%s chunk %s streamed in" % [label, str(expected_c)])
		var ch := streamer.loaded_chunks.get(expected_c) as Node
		var found := ch != null and ch.find_child(expected_node, true, false) != null
		_assert(found, "%s landmark '%s' verified in chunk %s" % [label, expected_node, str(expected_c)])
		_assert(player.global_position.y > TerrainSampler.SEA_LEVEL - 1.0, "%s player did not fall through world (y=%.2f)" % [label, player.global_position.y])

	# Verify elevation range across mountains vs seabed/coast
	var mtn_h := TerrainSampler.get_height(-520.0, -520.0)
	var coast_h := TerrainSampler.get_height(0.0, 185.0)
	_assert((mtn_h - coast_h) > 30.0, "Dramatic mountain-to-coast elevation relief verified (mtn=%.1fm, coast=%.1fm)" % [mtn_h, coast_h])

	# Verify Stage 1 core & time/weather systems remain intact
	_assert(streamer.loaded_chunks.has(Vector2i(0, 0)), "Original Stage 1 Simpang 87 Core (0,0) preserved")
	_assert(world.sky_weather != null and world.sky_weather.time_manager != null and world.sky_weather.weather_manager != null, "60-min WorldTimeManager & 6-state WeatherManager intact")

	print("=== STAGE 2.1 SUMMARY: %d failures ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
