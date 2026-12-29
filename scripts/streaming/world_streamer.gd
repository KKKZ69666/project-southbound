class_name WorldStreamer
extends Node3D
## Proximity-based open-world chunk streaming manager for MILESTONE 87 (Stage 2).
## Loads and unloads 120m x 120m WorldChunks across the 5x5 world grid around RyuDX
## while keeping core chunk (0,0) and immediate collision around the player active.

signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)

var player: Node3D
var loaded_chunks: Dictionary = {} # Vector2i -> WorldChunk
var current_player_chunk: Vector2i = Vector2i(999, 999)

var load_radius: int = 2
var unload_radius: int = 3
var veg_density: float = 0.85
var veg_vis_dist: float = 200.0

var _check_timer: float = 0.0
var _load_queue: Array[Vector2i] = []

func _ready() -> void:
	GameSettings.graphics_preset_changed.connect(_on_graphics_preset_changed)
	_apply_preset_values(GameSettings.graphics_preset)
	# Always pre-load around spawn (0, 0) immediately so initial world is ready frame 0
	force_update_for_position(Vector3.ZERO)

func _process(delta: float) -> void:
	# Drain at most 1 queued chunk per frame during normal traversal to eliminate streaming stutter!
	if not _load_queue.is_empty():
		var next_c: Vector2i = _load_queue.pop_front()
		if not loaded_chunks.has(next_c):
			_load_chunk(next_c)

	if not player or not is_instance_valid(player):
		return
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 0.35
	var pc := world_to_chunk(player.global_position)
	if pc != current_player_chunk:
		current_player_chunk = pc
		_sync_chunks_around(pc, false)

func world_to_chunk(pos: Vector3) -> Vector2i:
	var s := TerrainSampler.CHUNK_SIZE
	var cx := clampi(int(floor((pos.x + s * 0.5) / s)), TerrainSampler.CHUNK_MIN, TerrainSampler.CHUNK_MAX)
	var cz := clampi(int(floor((pos.z + s * 0.5) / s)), TerrainSampler.CHUNK_MIN, TerrainSampler.CHUNK_MAX)
	return Vector2i(cx, cz)

func force_update_for_position(pos: Vector3) -> void:
	current_player_chunk = world_to_chunk(pos)
	_load_queue.clear()
	_sync_chunks_around(current_player_chunk, true)

func _sync_chunks_around(center: Vector2i, immediate: bool = true) -> void:
	# 1. Load or queue chunks within load_radius (closest-first!)
	var needed: Dictionary = {}
	needed[Vector2i(0, 0)] = true # Stage 1 Simpang 87 Core stays persistently loaded
	var missing: Array[Vector2i] = []
	for dz in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var c := Vector2i(center.x + dx, center.y + dz)
			if c.x < TerrainSampler.CHUNK_MIN or c.x > TerrainSampler.CHUNK_MAX:
				continue
			if c.y < TerrainSampler.CHUNK_MIN or c.y > TerrainSampler.CHUNK_MAX:
				continue
			needed[c] = true
			if not loaded_chunks.has(c) and not _load_queue.has(c):
				missing.append(c)

	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(center) < b.distance_squared_to(center)
	)
	if immediate:
		for c in missing:
			_load_chunk(c)
	else:
		# Load immediate player chunk right away so ground collision is always ready; queue outer rings
		for c in missing:
			if c == center:
				_load_chunk(c)
			else:
				_load_queue.append(c)

	# 2. Unload chunks beyond unload_radius (never unloading core (0,0))
	var to_unload: Array[Vector2i] = []
	for c in loaded_chunks.keys():
		var coord: Vector2i = c
		if coord == Vector2i(0, 0) or needed.has(coord):
			continue
		var cheb := maxi(absi(coord.x - center.x), absi(coord.y - center.y))
		if cheb > unload_radius:
			to_unload.append(coord)

	for coord in to_unload:
		_unload_chunk(coord)

func _load_chunk(c: Vector2i) -> void:
	var chunk := WorldChunk.new()
	add_child(chunk)
	chunk.build_chunk(c, veg_density, veg_vis_dist)
	loaded_chunks[c] = chunk
	chunk_loaded.emit(c)

func _unload_chunk(c: Vector2i) -> void:
	if not loaded_chunks.has(c):
		return
	var chunk: WorldChunk = loaded_chunks[c]
	loaded_chunks.erase(c)
	if is_instance_valid(chunk):
		chunk.queue_free()
	chunk_unloaded.emit(c)

func _apply_preset_values(preset: String) -> void:
	match preset.to_lower():
		"low":
			load_radius = 1
			unload_radius = 2
			veg_density = 0.45
			veg_vis_dist = 135.0
		"medium":
			load_radius = 2
			unload_radius = 2
			veg_density = 0.78
			veg_vis_dist = 195.0
		"high":
			load_radius = 2
			unload_radius = 3
			veg_density = 1.05
			veg_vis_dist = 250.0
		"ultra":
			load_radius = 3
			unload_radius = 4
			veg_density = 1.35
			veg_vis_dist = 320.0

func _on_graphics_preset_changed(preset: String) -> void:
	_apply_preset_values(preset)
	# Rebuild outer chunks when quality changes so vegetation density & radius update visibly
	var center := current_player_chunk if current_player_chunk.x < 100 else Vector2i.ZERO
	var existing: Array[Vector2i] = []
	for k in loaded_chunks.keys():
		if k != Vector2i(0, 0):
			existing.append(k)
	for k in existing:
		_unload_chunk(k)
	_sync_chunks_around(center)

func get_loaded_chunk_count() -> int:
	return loaded_chunks.size()
