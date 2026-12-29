class_name TrafficManager
extends Node3D
## Road-aware NPC Vehicle Traffic & Parked Vehicle Ecosystem Manager for MILESTONE 87 (Stage 3.1 Extended).
## Features:
## - Follows exact TerrainSampler arterial/highway grid with proper lane offsets & intersection turning
## - Regional vehicle pools & traffic density + 24h WorldTimeManager rush-hour / night scaling
## - Automatic night headlights across all AI traffic vehicles
## - Android-optimized vehicle pooling & preset caps (LOW=8, MEDIUM=14, HIGH=20, ULTRA=26)
## - 18 curated parked drivable cars & motorcycles across all 6 regions (never blocking roads/buildings)

const ROAD_X: Array[float] = [-396.0, -264.0, -132.0, 0.0, 132.0, 264.0, 396.0]
const ROAD_Z: Array[float] = [-396.0, -264.0, -144.0, 0.0, 144.0]
const ROAD_MIN_X := -396.0
const ROAD_MAX_X := 396.0
const ROAD_MIN_Z := -396.0
const ROAD_MAX_Z := 144.0

var player: Node3D
var sky_weather: SkyWeatherController
var parked_vehicles: Array[VehicleBase] = []
var traffic_vehicles: Array[VehicleBase] = []

var _rng := RandomNumberGenerator.new()
var _max_traffic: int = 14
var _manage_timer: float = 0.0
var _last_headlights_on: bool = false

# Curated parked drivable vehicle spots across all 6 regions (clear of roads & buildings)
# Format: [vehicle_id, x, z, yaw_deg]
const PARKED_SPOTS := [
	# Central City / Simpang 87 Core (right next to player spawn & plazas for immediate exploration!)
	["moto_scooter",   -11.5,   14.5,  180.0], # Near Pasar / Warung Kopi Selatan
	["moto_sport",      12.5,  -15.5,   25.0], # Near Taman Kota entrance
	["hatchback",      -16.5,  -88.0,    0.0], # Downtown avenue pull-off
	["sedan",           18.0, -172.0,  180.0], # Downtown Financial parking
	["suv",            -16.0, -315.0,   90.0], # Civic Center / City Hall plaza
	# Residential (Bukit Permai & West Suburbs)
	["hatchback",      -96.0,  -18.0,   90.0],
	["moto_standard", -114.0,  -42.0,  180.0],
	["sedan",         -242.0,  -22.0,    0.0],
	["moto_scooter",  -316.0,  -18.0,  270.0], # Near School Campus
	# Industrial District (Utility Vans & Pickups)
	["utility_van",    108.0,   24.0,   90.0],
	["pickup",         152.0,   20.0,  270.0],
	["utility_van",    244.0,   18.0,    0.0], # Industrial Depot Timur
	# Countryside (Villages, Market & Farms)
	["pickup",         168.0, -124.0,   45.0],
	["moto_standard",  365.0, -122.0,  180.0], # Near Pasar Desa
	# Coastal Region (Beach Parking & Lighthouse)
	["suv",            -22.0,  160.0,   90.0], # Pantai Selatan boardwalk
	["sedan",         -240.0,  176.0,  140.0], # Lighthouse access parking
	["moto_scooter",   165.0,  158.0,  270.0], # Eastern beach pull-off
	# Forest & Mountains
	["pickup",        -374.0, -240.0,    0.0], # Mountain highway pull-off
]

func _ready() -> void:
	_rng.seed = 8731
	GameSettings.graphics_preset_changed.connect(_on_preset_changed)
	_on_preset_changed(GameSettings.graphics_preset)

func initialize(p_player: Node3D, p_sky: SkyWeatherController) -> void:
	player = p_player
	sky_weather = p_sky
	_spawn_parked_vehicles()
	_spawn_initial_traffic()

func _on_preset_changed(preset: String) -> void:
	match preset.to_lower():
		"low":    _max_traffic = 8
		"medium": _max_traffic = 14
		"high":   _max_traffic = 20
		"ultra":  _max_traffic = 26
		_:        _max_traffic = 14

func _spawn_parked_vehicles() -> void:
	var holder := Node3D.new()
	holder.name = "ParkedVehicles"
	add_child(holder)

	for i in range(PARKED_SPOTS.size()):
		var entry: Array = PARKED_SPOTS[i]
		var vid: String = str(entry[0])
		var wx: float = float(entry[1])
		var wz: float = float(entry[2])
		var yaw_deg: float = float(entry[3])
		var wy := TerrainSampler.get_height(wx, wz) + 0.12

		var veh := VehicleBase.new()
		veh.name = "Parked_%s_%d" % [vid, i]
		veh.configure(vid, VehicleCatalog.pick_paint(vid, _rng), VehicleBase.ControlMode.MODE_PARKED)
		holder.add_child(veh)
		veh.global_position = Vector3(wx, wy, wz)
		veh.rotation_degrees.y = yaw_deg
		parked_vehicles.append(veh)

func _spawn_initial_traffic() -> void:
	var holder := Node3D.new()
	holder.name = "NPCTraffic"
	add_child(holder)

	var target_count := _compute_desired_traffic_count()
	for i in range(target_count):
		var veh := _create_traffic_vehicle(holder, i)
		_place_vehicle_on_road(veh, true)
		traffic_vehicles.append(veh)

func _create_traffic_vehicle(parent: Node3D, idx: int) -> VehicleBase:
	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var region := TerrainSampler.get_region(p_pos.x, p_pos.z)
	var vid := VehicleCatalog.pick_for_region(region, _rng)
	var veh := VehicleBase.new()
	veh.name = "Traffic_%s_%d" % [vid, idx]
	veh.configure(vid, VehicleCatalog.pick_paint(vid, _rng), VehicleBase.ControlMode.MODE_NPC_TRAFFIC)
	parent.add_child(veh)
	return veh

func _place_vehicle_on_road(veh: VehicleBase, initial: bool) -> void:
	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var best_axis := "z"
	var best_coord := 0.0
	var best_pos := 0.0
	var best_dir := 1.0

	# Try up to 12 candidate road positions within 42m..175m of the player
	for _try in range(12):
		var axis := "z" if _rng.randf() < 0.5 else "x"
		var coord := ROAD_X[_rng.randi() % ROAD_X.size()] if axis == "z" else ROAD_Z[_rng.randi() % ROAD_Z.size()]
		var dir := 1.0 if _rng.randf() < 0.5 else -1.0
		var along := _rng.randf_range(ROAD_MIN_Z + 18.0, ROAD_MAX_Z - 18.0) if axis == "z" else _rng.randf_range(ROAD_MIN_X + 18.0, ROAD_MAX_X - 18.0)
		var wx := coord + (3.1 if dir > 0.0 else -3.1) if axis == "z" else along
		var wz := along if axis == "z" else coord + (-3.1 if dir > 0.0 else 3.1)
		var dist := Vector2(wx - p_pos.x, wz - p_pos.z).length()
		var min_d := 28.0 if initial else 68.0
		if dist >= min_d and dist <= 185.0 and not _is_too_close_to_other_traffic(wx, wz, veh):
			best_axis = axis
			best_coord = coord
			best_pos = along
			best_dir = dir
			break

	veh.ai_road_axis = best_axis
	veh.ai_road_coord = best_coord
	veh.ai_dir = best_dir
	veh.ai_lane_offset = 3.1
	var max_s: float = float(veh.spec.get("max_speed", 22.0))
	veh.ai_target_speed = clampf(_rng.randf_range(9.0, 14.5), 7.5, max_s * 0.65)

	var wx_f := best_coord + (3.1 if best_dir > 0.0 else -3.1) if best_axis == "z" else best_pos
	var wz_f := best_pos if best_axis == "z" else best_coord + (-3.1 if best_dir > 0.0 else 3.1)
	var wy_f := TerrainSampler.get_height(wx_f, wz_f) + 0.14
	veh.global_position = Vector3(wx_f, wy_f, wz_f)
	if best_axis == "z":
		veh.rotation.y = 0.0 if best_dir > 0.0 else PI
	else:
		veh.rotation.y = PI * 0.5 if best_dir > 0.0 else -PI * 0.5
	veh.current_speed = veh.ai_target_speed * 0.65
	veh.ai_next_intersection = _find_next_intersection(best_axis, best_pos, best_dir)
	veh.set_headlights(_last_headlights_on)

func _is_too_close_to_other_traffic(wx: float, wz: float, ignore: VehicleBase) -> bool:
	for v in traffic_vehicles:
		if v == ignore or not is_instance_valid(v):
			continue
		if Vector2(v.global_position.x - wx, v.global_position.z - wz).length() < 16.0:
			return true
	return false

func _find_next_intersection(axis: String, along: float, dir: float) -> float:
	var list: Array[float] = ROAD_Z if axis == "z" else ROAD_X
	if dir > 0.0:
		for c in list:
			if c > along + 6.0:
				return c
		return list[list.size() - 1]
	else:
		for i in range(list.size() - 1, -1, -1):
			if list[i] < along - 6.0:
				return list[i]
		return list[0]

func _compute_desired_traffic_count() -> int:
	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var region := TerrainSampler.get_region(p_pos.x, p_pos.z)
	var reg_mul := 1.0
	match region:
		"central_city": reg_mul = 1.00
		"coastal":      reg_mul = 0.78
		"residential":  reg_mul = 0.68
		"industrial":   reg_mul = 0.65
		"countryside":  reg_mul = 0.50
		"forest_hills": reg_mul = 0.42

	var time_mul := 1.0
	if sky_weather and sky_weather.time_manager:
		var h := sky_weather.time_manager.total_hours
		if (h >= 7.0 and h <= 9.5) or (h >= 16.5 and h <= 19.0):
			time_mul = 1.15
		elif h >= 23.0 or h < 5.0:
			time_mul = 0.50

	return clampi(int(round(float(_max_traffic) * reg_mul * time_mul)), 4, _max_traffic)

func _physics_process(delta: float) -> void:
	_manage_timer += delta
	if _manage_timer < 0.25:
		return
	_manage_timer = 0.0

	# Sync night headlights across all traffic vehicles
	var night_hl := false
	if sky_weather and sky_weather.time_manager:
		var h := sky_weather.time_manager.total_hours
		night_hl = (h >= 17.5 or h < 6.0)
	if night_hl != _last_headlights_on:
		_last_headlights_on = night_hl
		for v in traffic_vehicles:
			if is_instance_valid(v):
				v.set_headlights(night_hl)

	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var desired := _compute_desired_traffic_count()

	for i in range(traffic_vehicles.size()):
		var v := traffic_vehicles[i]
		if not is_instance_valid(v) or v.control_mode != VehicleBase.ControlMode.MODE_NPC_TRAFFIC:
			continue

		# Pool visibility toggle when traffic target drops (e.g. late night or LOW preset)
		var should_be_active := i < desired
		v.visible = should_be_active
		v.set_physics_process(should_be_active)
		if not should_be_active:
			continue

		# Recycle vehicles that wandered far from player (>240m) or outside road bounds
		var dist := Vector2(v.global_position.x - p_pos.x, v.global_position.z - p_pos.z).length()
		var out_of_bounds := (
			v.global_position.x < ROAD_MIN_X - 8.0 or v.global_position.x > ROAD_MAX_X + 8.0 or
			v.global_position.z < ROAD_MIN_Z - 8.0 or v.global_position.z > ROAD_MAX_Z + 8.0
		)
		if dist > 240.0 or out_of_bounds:
			_place_vehicle_on_road(v, false)
			continue

		# Intersection turning logic
		var along := v.global_position.z if v.ai_road_axis == "z" else v.global_position.x
		if absf(along - v.ai_next_intersection) < 4.8:
			_handle_intersection_turn(v)

func _handle_intersection_turn(v: VehicleBase) -> void:
	var ix := v.ai_road_coord if v.ai_road_axis == "z" else v.ai_next_intersection
	var iz := v.ai_next_intersection if v.ai_road_axis == "z" else v.ai_road_coord

	# Build valid exit options [axis, coord, dir] that stay inside road bounds
	var options: Array = []
	if iz + 20.0 <= ROAD_MAX_Z and not (v.ai_road_axis == "z" and v.ai_dir < 0.0):
		options.append(["z", ix, 1.0])
	if iz - 20.0 >= ROAD_MIN_Z and not (v.ai_road_axis == "z" and v.ai_dir > 0.0):
		options.append(["z", ix, -1.0])
	if ix + 20.0 <= ROAD_MAX_X and not (v.ai_road_axis == "x" and v.ai_dir < 0.0):
		options.append(["x", iz, 1.0])
	if ix - 20.0 >= ROAD_MIN_X and not (v.ai_road_axis == "x" and v.ai_dir > 0.0):
		options.append(["x", iz, -1.0])

	if options.is_empty():
		v.ai_dir = -v.ai_dir
	else:
		# Prefer going straight 55% of the time, turning left/right 45%
		var choice: Array = options[_rng.randi() % options.size()]
		for opt in options:
			if str(opt[0]) == v.ai_road_axis and float(opt[2]) == v.ai_dir and _rng.randf() < 0.55:
				choice = opt
				break
		v.ai_road_axis = str(choice[0])
		v.ai_road_coord = float(choice[1])
		v.ai_dir = float(choice[2])

	var new_along := iz if v.ai_road_axis == "z" else ix
	v.ai_next_intersection = _find_next_intersection(v.ai_road_axis, new_along, v.ai_dir)
