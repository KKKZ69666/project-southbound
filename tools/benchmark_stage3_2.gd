extends Node
## Reproducible Performance Benchmark Harness for MILESTONE 87 — Stage 3.2.
## Measures exact scene complexity, node/mesh/body counts, CPU frame time (ms),
## chunk streaming latency (ms), static memory (MB), and draw calls across all 8 scenarios:
## A. Central City | B. Residential | C. Industrial | D. Countryside
## E. Coastal      | F. Forest/Mtn  | G. Driving    | H. Extended Session

var _main: Node

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 3.2 PERFORMANCE BENCHMARK ===")
	var t0 := Time.get_ticks_usec()
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("INITIAL_LOAD_MS=%.2f" % load_ms)
	call_deferred("_run_benchmark")

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _count_tree(node: Node, stats: Dictionary) -> void:
	stats["nodes"] += 1
	if node is MeshInstance3D:
		stats["meshes"] += 1
	elif node is MultiMeshInstance3D:
		stats["multimeshes"] += 1
	elif node is StaticBody3D:
		stats["static_bodies"] += 1
	elif node is CharacterBody3D:
		stats["char_bodies"] += 1
	for c in node.get_children():
		_count_tree(c, stats)

func _measure_scenario(label: String, pos: Vector3, frames: int = 30) -> void:
	var world := _main.get_node("Simpang87World") as WorldBuilder
	var player := _main.get_node("RyuDX") as PlayerController
	var streamer := world.world_streamer

	var ts0 := Time.get_ticks_usec()
	var y := TerrainSampler.get_height(pos.x, pos.z) + 0.35
	player.global_position = Vector3(pos.x, y, pos.z)
	streamer.force_update_for_position(player.global_position)
	var stream_ms := float(Time.get_ticks_usec() - ts0) / 1000.0

	await _wait_frames(4)
	var ft_sum := 0.0
	var ft_max := 0.0
	for _i in range(frames):
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var dt := float(Time.get_ticks_usec() - f0) / 1000.0
		ft_sum += dt
		ft_max = maxf(ft_max, dt)

	var stats := { "nodes": 0, "meshes": 0, "multimeshes": 0, "static_bodies": 0, "char_bodies": 0 }
	_count_tree(_main, stats)
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objects_in_frame := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var avg_ms := ft_sum / float(frames)
	var est_fps := 1000.0 / maxf(avg_ms, 0.01)

	print("SCENARIO [%s] | stream=%.1fms | avg=%.2fms (%.1f FPS) | peak=%.2fms | nodes=%d | meshes=%d | mm=%d | bodies=%d | dc=%d | objs=%d | mem=%.1fMB" % [
		label, stream_ms, avg_ms, est_fps, ft_max,
		stats["nodes"], stats["meshes"], stats["multimeshes"], stats["static_bodies"],
		draw_calls, objects_in_frame, mem_mb
	])

func _run_benchmark() -> void:
	await _wait_frames(6)
	var hud := _main.get_node("MobileHUD") as MobileHUD
	var player := _main.get_node("RyuDX") as PlayerController
	var tm := _main.get_node("TrafficManager") as TrafficManager
	if hud._title_panel:
		hud._title_panel.visible = false
	if hud._gameplay_root:
		hud._gameplay_root.visible = true
	PlayerInput.input_locked = false
	GameSettings.apply_graphics_preset("high")

	await _measure_scenario("A_CentralCity", Vector3(2.8, 0.0, -80.0))
	await _measure_scenario("B_Residential", Vector3(-132.0, 0.0, -32.0))
	await _measure_scenario("C_Industrial",  Vector3(132.0, 0.0, 20.0))
	await _measure_scenario("D_Countryside", Vector3(260.0, 0.0, -144.0))
	await _measure_scenario("E_Coastal",     Vector3(0.0, 0.0, 152.0))
	await _measure_scenario("F_ForestMtn",   Vector3(-300.0, 0.0, -264.0))

	# G. Driving through populated Central City
	var car: VehicleBase = tm.parked_vehicles[3]
	car.global_position = Vector3(3.1, 0.25, -75.0)
	car.rotation.y = PI
	car.interactable.execute(player)
	PlayerInput.touch_gas_held = true
	await _measure_scenario("G_Driving", Vector3(3.1, 0.0, -90.0), 35)
	PlayerInput.touch_gas_held = false
	PlayerInput.trigger_touch_exit_vehicle()
	await _wait_frames(4)

	# H. Extended session memory stability check (cycle back to core + 60 frames)
	await _measure_scenario("H_ExtendedMem", Vector3(2.8, 0.0, 11.0), 60)
	print("=== BENCHMARK COMPLETE ===")
	get_tree().quit(0)
