extends Node
## Automated headless verification suite for MILESTONE 87 — Stage 3.1 Extended:
## Living World Vehicle Ecosystem (8 vehicle types, NPC traffic, parked vehicles,
## car & motorcycle driving physics, motorcycle leaning, Android HUD switch & camera).

var _failures: int = 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1

func _wait_phys(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 3.1 VEHICLE ECOSYSTEM TEST SUITE ===")
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	_check(packed != null, "Load main.tscn")
	var main := packed.instantiate()
	add_child(main)
	call_deferred("_run_tests", main)

func _run_tests(main: Node) -> void:
	await _wait_phys(10)
	var player := main.get_node("RyuDX") as PlayerController
	var hud := main.get_node("MobileHUD") as MobileHUD
	var cam := main.get_node("ThirdPersonCamera") as ThirdPersonCamera
	var tm := main.get_node("TrafficManager") as TrafficManager
	var world := main.get_node("Simpang87World") as WorldBuilder
	if hud._title_panel:
		hud._title_panel.visible = false
	if hud._gameplay_root:
		hud._gameplay_root.visible = true
	PlayerInput.input_locked = false

	# 1. All 8 original vehicle types registered & GLBs present
	var ids := VehicleCatalog.get_all_ids()
	_check(ids.size() == 8, "VehicleCatalog registers all 8 original vehicle types (%d)" % ids.size())
	var all_glbs_ok := true
	for id_val in ids:
		var spec := VehicleCatalog.get_spec(str(id_val))
		if not ResourceLoader.exists(str(spec["glb"])):
			all_glbs_ok = false
	_check(all_glbs_ok, "All 8 vehicle GLBs exist and are imported")

	# 2. TrafficManager & parked vehicles active
	_check(tm != null, "TrafficManager active in MainGame")
	_check(tm.parked_vehicles.size() >= 18, "18+ curated parked drivable vehicles spawned across 6 regions (%d)" % tm.parked_vehicles.size())
	_check(tm.traffic_vehicles.size() >= 4, "NPC traffic vehicles spawned on roads (%d)" % tm.traffic_vehicles.size())

	# 3. Verify NPC traffic moves along roads & rejects player entry while occupied
	var tv := tm.traffic_vehicles[0]
	var tv_start := tv.global_position
	tv.interactable.execute(player)
	_check(not player.is_in_vehicle, "Occupied NPC traffic vehicle blocks player entry")
	await _wait_phys(25)
	var tv_moved := tv.global_position.distance_to(tv_start)
	_check(tv_moved > 0.5, "NPC traffic vehicle drives smoothly along road (moved %.2fm)" % tv_moved)

	# 4. Car entry, driving, steering, HUD switch, camera chase & safe exit
	var parked_car: VehicleBase = null
	var parked_moto: VehicleBase = null
	for pv in tm.parked_vehicles:
		if pv.category == "car" and parked_car == null:
			parked_car = pv
		elif pv.category == "motorcycle" and parked_moto == null:
			parked_moto = pv

	_check(parked_car != null and parked_moto != null, "Both parked Car and parked Motorcycle available for player")
	parked_car.interactable.execute(player)
	await _wait_phys(4)
	_check(player.is_in_vehicle and parked_car.control_mode == VehicleBase.ControlMode.MODE_PLAYER, "Player entered Car (%s)" % parked_car.display_name)
	_check(hud._vehicle_controls.visible and not hud._foot_controls.visible, "Android HUD auto-switched to Vehicle Driving Controls")
	_check(cam.vehicle_target == parked_car, "ThirdPersonCamera switched to Vehicle Chase Mode")

	var car_start := parked_car.global_position
	var car_yaw0 := parked_car.rotation.y
	PlayerInput.touch_gas_held = true
	PlayerInput.touch_steer_right_held = true
	PlayerInput.trigger_touch_horn()
	await _wait_phys(48)
	PlayerInput.touch_gas_held = false
	PlayerInput.touch_steer_right_held = false
	var car_dist := parked_car.global_position.distance_to(car_start)
	var car_turn := absf(wrapf(parked_car.rotation.y - car_yaw0, -PI, PI))
	_check(car_dist > 2.0 and car_turn > 0.15, "Car accelerated & steered responsively (dist=%.2fm, turn=%.2frad)" % [car_dist, car_turn])

	# Exit car
	PlayerInput.trigger_touch_exit_vehicle()
	await _wait_phys(4)
	_check(not player.is_in_vehicle and parked_car.control_mode == VehicleBase.ControlMode.MODE_PARKED, "Player exited Car cleanly")
	_check(hud._foot_controls.visible and not hud._vehicle_controls.visible, "Android HUD auto-restored to On-Foot Controls")
	_check(cam.vehicle_target == null, "ThirdPersonCamera restored to On-Foot Follow Mode")

	# 5. Motorcycle entry, acceleration, dynamic lean banking & safe exit
	parked_moto.interactable.execute(player)
	await _wait_phys(4)
	_check(player.is_in_vehicle and parked_moto.category == "motorcycle", "Player mounted Motorcycle (%s)" % parked_moto.display_name)
	var moto_start := parked_moto.global_position
	PlayerInput.touch_gas_held = true
	PlayerInput.touch_steer_left_held = true
	await _wait_phys(48)
	var moto_lean := absf(parked_moto.lean_angle)
	var moto_dist := parked_moto.global_position.distance_to(moto_start)
	PlayerInput.touch_gas_held = false
	PlayerInput.touch_steer_left_held = false
	_check(moto_dist > 2.5, "Motorcycle accelerated cleanly (dist=%.2fm)" % moto_dist)
	_check(moto_lean > 0.08, "Motorcycle counter-lean banking active while turning (lean=%.2f deg)" % rad_to_deg(moto_lean))
	PlayerInput.trigger_touch_exit_vehicle()
	await _wait_phys(4)
	_check(not player.is_in_vehicle, "Player dismounted Motorcycle cleanly")

	# 6. Nighttime automatic headlights + Graphics preset traffic cap scaling
	world.sky_weather.time_manager.set_time(22.0, 0.0, 1)
	world.sky_weather._update_lighting()
	await _wait_phys(20)
	_check(tm.traffic_vehicles[0].headlights_on, "Nighttime automatically activates headlights on NPC traffic")

	GameSettings.apply_graphics_preset("low")
	var low_cap := tm._max_traffic
	GameSettings.apply_graphics_preset("ultra")
	var ultra_cap := tm._max_traffic
	GameSettings.apply_graphics_preset("high")
	_check(low_cap == 8 and ultra_cap == 26, "Graphics presets scale traffic pool cap (Low=%d -> Ultra=%d)" % [low_cap, ultra_cap])

	print("=== STAGE 3.1 VEHICLES SUMMARY: %d failures ===" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)
