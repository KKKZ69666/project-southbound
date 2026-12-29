class_name VehicleBase
extends CharacterBody3D
## Complete drivable & AI-traffic vehicle controller for MILESTONE 87 (Stage 3.1 Extended).
## Supports:
## - 5 Cars (4-wheel suspension pitch/roll, reverse, headlights, brake lights, mass/collision)
## - 3 Motorcycles (agile acceleration, dynamic counter-lean banking up to ±32°, balance assist)
## - 3 Runtime Modes: MODE_PARKED, MODE_PLAYER, MODE_NPC_TRAFFIC
## - Visible NPC driver mesh when occupied by AI (prevents player entering occupied NPC vehicles)
## - Safe wall-checked exit placement + Android distance-based update throttling

enum ControlMode {
	MODE_PARKED,
	MODE_PLAYER,
	MODE_NPC_TRAFFIC,
}

var vehicle_id: String = "sedan"
var spec: Dictionary = {}
var category: String = "car" # "car" or "motorcycle"
var display_name: String = "Surya 87 Sedan"
var paint_color: Color = Color(0.46, 0.08, 0.10)
var control_mode: ControlMode = ControlMode.MODE_PARKED

# Live physics & state
var current_speed: float = 0.0 # Signed m/s (+forward, -reverse)
var steer_angle: float = 0.0   # Current visual steer radians
var lean_angle: float = 0.0    # Motorcycle banking lean radians
var body_pitch: float = 0.0    # Suspension squat/dive radians
var body_roll: float = 0.0     # Car body roll radians
var health: float = 100.0
var is_braking: bool = false
var headlights_on: bool = false

# AI Traffic state
var has_npc_driver: bool = false
var ai_road_axis: String = "z"   # "x" or "z"
var ai_road_coord: float = 0.0   # Fixed X (if axis=="z") or fixed Z (if axis=="x")
var ai_dir: float = 1.0          # +1 or -1 along axis
var ai_lane_offset: float = 3.1  # Right/left lane offset from centerline
var ai_target_speed: float = 11.0
var ai_next_intersection: float = 0.0
var _ai_stop_timer: float = 0.0
var _ai_tick_accum: float = 0.0

# Scene child nodes
var visual_pivot: Node3D
var model_root: Node3D
var seat_marker: Node3D
var exit_marker: Node3D
var interactable: VehicleInteractable
var audio: VehicleAudio
var _col_shape: CollisionShape3D
var _npc_driver_mesh: Node3D
var _wheels_front: Array[Node3D] = []
var _wheels_rear: Array[Node3D] = []
var _headlight_mats: Array[BaseMaterial3D] = []
var _taillight_mats: Array[BaseMaterial3D] = []
var _driver_player: Node3D = null
var _wheel_spin: float = 0.0

func configure(p_vehicle_id: String, p_paint: Color, p_mode: ControlMode = ControlMode.MODE_PARKED) -> void:
	vehicle_id = p_vehicle_id
	spec = VehicleCatalog.get_spec(vehicle_id)
	category = str(spec["category"])
	display_name = str(spec["display_name"])
	paint_color = p_paint
	control_mode = p_mode
	has_npc_driver = (p_mode == ControlMode.MODE_NPC_TRAFFIC)

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 16 # Layer 5: Vehicles
	collision_mask = 1 | 2 | 4 | 16
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.35

	if spec.is_empty():
		configure(vehicle_id, paint_color, control_mode)

	_build_collision()
	_build_visuals()
	_build_markers_and_interactable()
	_build_audio()

	if has_npc_driver:
		_set_npc_driver_visible(true)

func _build_collision() -> void:
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "VehicleCollider"
	var box := BoxShape3D.new()
	var sz: Vector3 = spec["col_size"]
	box.size = sz
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, sz.y * 0.5 + 0.05, 0.0)
	add_child(_col_shape)

func _build_visuals() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	add_child(visual_pivot)

	var glb_path: String = str(spec["glb"])
	if ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed:
			model_root = packed.instantiate()
			model_root.name = "VehicleModel"
			visual_pivot.add_child(model_root)
			_process_model_nodes(model_root)

	# Lightweight seated NPC driver silhouette inside AI traffic vehicles
	_npc_driver_mesh = _create_npc_driver_visual()
	_npc_driver_mesh.position = spec["seat_offset"]
	_npc_driver_mesh.visible = false
	visual_pivot.add_child(_npc_driver_mesh)

func _process_model_nodes(node: Node) -> void:
	var nlow := node.name.to_lower()
	if node is Node3D:
		if nlow.contains("wheel_fl") or nlow.contains("wheel_fr") or nlow.contains("wheel_front"):
			_wheels_front.append(node as Node3D)
		elif nlow.contains("wheel_rl") or nlow.contains("wheel_rr") or nlow.contains("wheel_rear"):
			_wheels_rear.append(node as Node3D)

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 220.0
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var mname := bm.resource_name.to_lower()
					if mname.contains("paint"):
						bm.albedo_color = paint_color
						bm.metallic = 0.50
						bm.roughness = 0.22
						bm.clearcoat_enabled = true
						bm.clearcoat = 0.88
						bm.clearcoat_roughness = 0.14
					elif mname.contains("chrome") or mname.contains("rim"):
						bm.metallic = 0.90
						bm.roughness = 0.20
					elif mname.contains("glass"):
						bm.albedo_color = Color(0.06, 0.10, 0.14, 0.68)
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						bm.roughness = 0.06
						bm.metallic = 0.26
					elif mname.contains("tire"):
						bm.roughness = 0.92
						bm.metallic = 0.0
					elif mname.contains("headlight"):
						bm.emission_enabled = true
						bm.emission = Color(1.0, 0.92, 0.72)
						bm.emission_energy_multiplier = 0.35
						_headlight_mats.append(bm)
					elif mname.contains("taillight"):
						bm.emission_enabled = true
						bm.emission = Color(1.0, 0.16, 0.05)
						bm.emission_energy_multiplier = 0.45
						_taillight_mats.append(bm)
					mi.set_surface_override_material(s, bm)

	for c in node.get_children():
		_process_model_nodes(c)

func _create_npc_driver_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "NPCDriverVisual"
	var torso := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.36, 0.46, 0.22)
	torso.mesh = tb
	torso.position = Vector3(0.0, 0.48, 0.0)
	torso.material_override = MaterialLibrary.get_flat(Color(0.24, 0.28, 0.34), 0.85)
	root.add_child(torso)

	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.13
	hs.height = 0.26
	head.mesh = hs
	head.position = Vector3(0.0, 0.86, 0.0)
	# Motorcycle NPC drivers wear a safety helmet!
	var h_col := Color(0.14, 0.16, 0.20) if category == "motorcycle" else Color(0.68, 0.50, 0.38)
	head.material_override = MaterialLibrary.get_flat(h_col, 0.35 if category == "motorcycle" else 0.72)
	root.add_child(head)
	return root

func _set_npc_driver_visible(vis: bool) -> void:
	has_npc_driver = vis
	if _npc_driver_mesh:
		_npc_driver_mesh.visible = vis
	if interactable:
		interactable.is_enabled = not vis
		interactable.set_marker_visible(not vis and control_mode == ControlMode.MODE_PARKED)

func _build_markers_and_interactable() -> void:
	seat_marker = Node3D.new()
	seat_marker.name = "SeatMarker"
	seat_marker.position = spec["seat_offset"]
	visual_pivot.add_child(seat_marker)

	exit_marker = Node3D.new()
	exit_marker.name = "ExitMarker"
	exit_marker.position = spec["exit_offset"]
	add_child(exit_marker)

	interactable = VehicleInteractable.new()
	interactable.name = "VehicleInteractable"
	interactable.display_name = display_name
	interactable.action_verb = "Ride" if category == "motorcycle" else "Drive"
	interactable.interaction_radius = 3.2 if category == "car" else 2.6
	interactable.seat_marker = seat_marker
	interactable.exit_marker = exit_marker
	interactable.vehicle_body = self
	interactable.is_enabled = (control_mode == ControlMode.MODE_PARKED)
	interactable.show_marker = (control_mode == ControlMode.MODE_PARKED)
	interactable.marker_offset = Vector3(0.0, 2.0 if category == "car" else 1.5, 0.0)
	add_child(interactable)

func _build_audio() -> void:
	audio = VehicleAudio.new()
	audio.name = "VehicleAudio"
	audio.is_motorcycle = (category == "motorcycle")
	add_child(audio)

func set_headlights(on: bool) -> void:
	headlights_on = on
	var hl_eng := 2.4 if on else 0.35
	for m in _headlight_mats:
		m.emission_energy_multiplier = hl_eng
	_update_taillights()

func _update_taillights() -> void:
	var tl_eng := 2.8 if is_braking else (1.1 if headlights_on else 0.40)
	for m in _taillight_mats:
		m.emission_energy_multiplier = tl_eng

func start_player_drive(player: Node3D) -> void:
	_driver_player = player
	control_mode = ControlMode.MODE_PLAYER
	_set_npc_driver_visible(false)
	if interactable:
		interactable.is_enabled = false
		interactable.set_marker_visible(false)
	if audio:
		audio.set_engine_active(true)
	GameEvents.vehicle_entered.emit(self, category, display_name)

func stop_player_drive() -> Vector3:
	var safe_exit := compute_safe_exit_position()
	_driver_player = null
	control_mode = ControlMode.MODE_PARKED
	current_speed = 0.0
	velocity = Vector3.ZERO
	is_braking = false
	lean_angle = 0.0
	body_pitch = 0.0
	body_roll = 0.0
	if visual_pivot:
		visual_pivot.rotation = Vector3.ZERO
	if audio:
		audio.set_engine_active(false)
	if interactable:
		interactable.is_enabled = true
		interactable.set_marker_visible(true)
	_update_taillights()
	GameEvents.vehicle_exited.emit(self)
	return safe_exit

func compute_safe_exit_position() -> Vector3:
	# Test driver-side, passenger-side, then rear for obstruction-free exit so RyuDX never clips into walls/cars!
	var ex_off: Vector3 = spec["exit_offset"]
	var candidates := [
		global_transform * ex_off,
		global_transform * Vector3(-ex_off.x, ex_off.y, ex_off.z),
		global_transform * Vector3(0.0, ex_off.y, -float((spec["col_size"] as Vector3).z) * 0.65),
	]
	var space := get_world_3d().direct_space_state
	for cand in candidates:
		var q := PhysicsRayQueryParameters3D.create(
			global_position + Vector3(0.0, 0.9, 0.0),
			cand + Vector3(0.0, 0.9, 0.0),
			1 | 16
		)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			var ground_y := TerrainSampler.get_height(cand.x, cand.z)
			return Vector3(cand.x, maxf(ground_y + 0.12, global_position.y + 0.08), cand.z)
	return Vector3(candidates[0].x, maxf(TerrainSampler.get_height(candidates[0].x, candidates[0].z) + 0.15, global_position.y + 0.1), candidates[0].z)

func get_speed_kmh() -> float:
	return absf(current_speed) * 3.6

func _physics_process(delta: float) -> void:
	match control_mode:
		ControlMode.MODE_PARKED:
			# Zero per-frame physics cost for parked vehicles!
			return
		ControlMode.MODE_PLAYER:
			_step_player_driving(delta)
		ControlMode.MODE_NPC_TRAFFIC:
			_step_npc_traffic(delta)

func _step_player_driving(delta: float) -> void:
	var throttle := PlayerInput.get_vehicle_throttle() # +1 gas, -1 brake/reverse
	var steer_in := PlayerInput.get_vehicle_steer()    # -1 left, +1 right
	var max_spd: float = float(spec["max_speed"])
	var rev_spd: float = float(spec["reverse_speed"])
	var accel_rate: float = float(spec["accel"])
	var brake_rate: float = float(spec["brake"])
	var steer_rate: float = float(spec["steer_rate"])

	if PlayerInput.consume_horn_pressed() and audio:
		audio.trigger_horn(0.38)

	is_braking = false
	var prev_speed := current_speed

	if throttle > 0.05:
		if current_speed < -0.5:
			current_speed = move_toward(current_speed, 0.0, brake_rate * delta)
			is_braking = true
		else:
			current_speed = move_toward(current_speed, max_spd * throttle, accel_rate * delta)
	elif throttle < -0.05:
		if current_speed > 0.5:
			current_speed = move_toward(current_speed, 0.0, brake_rate * delta)
			is_braking = true
		else:
			current_speed = move_toward(current_speed, -rev_spd * absf(throttle), accel_rate * 0.72 * delta)
			is_braking = true
	else:
		# Natural rolling friction + drag
		var drag := 4.2 + absf(current_speed) * 0.14
		current_speed = move_toward(current_speed, 0.0, drag * delta)

	# Speed-sensitive steering (responsive at city speeds, stable at high speeds)
	var speed_abs := absf(current_speed)
	var turn_authority := clampf(speed_abs / 2.2, 0.0, 1.0) * lerpf(1.0, 0.52, clampf(speed_abs / max_spd, 0.0, 1.0))
	var dir_sign := 1.0 if current_speed >= -0.05 else -1.0
	var yaw_delta := -steer_in * steer_rate * turn_authority * dir_sign * delta
	rotation.y += yaw_delta

	# Visual front wheel steer & wheel rolling spin
	steer_angle = lerpf(steer_angle, -steer_in * 0.46, 1.0 - exp(-10.0 * delta))
	_update_wheels(delta)

	# Horizontal + Gravity movement
	var fwd := global_transform.basis.z
	var horiz := Vector3(fwd.x, 0.0, fwd.z).normalized() * current_speed
	velocity.x = horiz.x
	velocity.z = horiz.z
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.5

	move_and_slide()

	# Keep above terrain cleanly and detect hard collisions
	var ground_h := TerrainSampler.get_height(global_position.x, global_position.z)
	if global_position.y < ground_h:
		global_position.y = ground_h

	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var nrm := col.get_normal()
			if absf(nrm.y) < 0.45 and speed_abs > 4.5:
				var impact := clampf(speed_abs / max_spd, 0.25, 1.0)
				current_speed *= -0.18
				health = maxf(10.0, health - impact * 12.0)
				if audio:
					audio.trigger_collision(impact)
				break

	# Suspension pitch/roll (Cars) vs Counter-Lean Banking (Motorcycles)
	var accel_actual := (current_speed - prev_speed) / maxf(0.001, delta)
	var pitch_target := clampf(-accel_actual * 0.0035 * float(spec["pitch_factor"]), -0.075, 0.085)
	body_pitch = lerpf(body_pitch, pitch_target, 1.0 - exp(-8.0 * delta))

	if category == "motorcycle":
		var max_lean := deg_to_rad(float(spec["max_lean_deg"]))
		var lean_target := steer_in * max_lean * clampf(speed_abs / 9.0, 0.0, 1.0) * dir_sign
		lean_angle = lerpf(lean_angle, lean_target, 1.0 - exp(-9.5 * delta))
		visual_pivot.rotation = Vector3(body_pitch, 0.0, -lean_angle)
	else:
		var roll_target := -steer_in * deg_to_rad(float(spec["roll_factor"])) * clampf(speed_abs / 14.0, 0.0, 1.0) * dir_sign
		body_roll = lerpf(body_roll, roll_target, 1.0 - exp(-7.5 * delta))
		visual_pivot.rotation = Vector3(body_pitch, 0.0, body_roll)

	# Keep RyuDX locked smoothly to driver seat (and leaning with motorcycle!)
	if _driver_player and is_instance_valid(_driver_player):
		_driver_player.global_transform = seat_marker.global_transform

	_update_taillights()
	if audio:
		audio.update_state(speed_abs / max_spd, throttle, is_braking)

var _ai_ray_timer: float = 0.0
var _ai_blocked_cached: bool = false

func _step_npc_traffic(delta: float) -> void:
	# Android optimization: throttle updates for distant traffic (>115m)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var dist := global_position.distance_to(cam.global_position)
		if dist > 115.0:
			_ai_tick_accum += delta
			if _ai_tick_accum < 0.08:
				return
			delta = _ai_tick_accum
			_ai_tick_accum = 0.0

	_ai_ray_timer -= delta
	if _ai_ray_timer <= 0.0:
		_ai_ray_timer = 0.12
		_ai_blocked_cached = _check_ai_obstacle_ahead()
	var blocked := _ai_blocked_cached
	var desired_spd := 0.0 if blocked else ai_target_speed
	is_braking = blocked or (current_speed > desired_spd + 1.5)
	var rate := float(spec["brake"]) * 0.85 if blocked else float(spec["accel"]) * 0.55
	current_speed = move_toward(current_speed, desired_spd, rate * delta)

	# Advance along road centerline + lane offset
	var target_yaw := 0.0
	if ai_road_axis == "z":
		target_yaw = 0.0 if ai_dir > 0.0 else PI
		var lane_x := ai_road_coord + (ai_lane_offset if ai_dir > 0.0 else -ai_lane_offset)
		global_position.x = lerpf(global_position.x, lane_x, clampf(4.5 * delta, 0.0, 1.0))
		global_position.z += ai_dir * current_speed * delta
	else:
		target_yaw = PI * 0.5 if ai_dir > 0.0 else -PI * 0.5
		var lane_z := ai_road_coord + (-ai_lane_offset if ai_dir > 0.0 else ai_lane_offset)
		global_position.z = lerpf(global_position.z, lane_z, clampf(4.5 * delta, 0.0, 1.0))
		global_position.x += ai_dir * current_speed * delta

	var prev_yaw := rotation.y
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(6.5 * delta, 0.0, 1.0))
	var yaw_diff := wrapf(rotation.y - prev_yaw, -PI, PI)

	# Conform smoothly to terrain / bridge height
	var h := TerrainSampler.get_height(global_position.x, global_position.z)
	global_position.y = lerpf(global_position.y, h + 0.14, clampf(12.0 * delta, 0.0, 1.0))

	# Motorcycle gentle lean on AI turns
	if category == "motorcycle":
		lean_angle = lerpf(lean_angle, clampf(-yaw_diff * 18.0, -0.35, 0.35), clampf(8.0 * delta, 0.0, 1.0))
		visual_pivot.rotation.z = -lean_angle
	_update_wheels(delta)
	_update_taillights()

func _check_ai_obstacle_ahead() -> bool:
	var fwd := global_transform.basis.z
	var look_dist := clampf(6.5 + current_speed * 0.65, 6.5, 16.0)
	var origin := global_position + Vector3(0.0, 0.9, 0.0) + fwd * (float((spec["col_size"] as Vector3).z) * 0.52)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * look_dist, 2 | 16) # Player (2) + Vehicles (16)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return not hit.is_empty()

func _update_wheels(delta: float) -> void:
	var r := maxf(0.18, float(spec.get("wheel_radius", 0.34)))
	_wheel_spin = fmod(_wheel_spin + (current_speed * delta) / r, TAU)
	for w in _wheels_front:
		w.rotation = Vector3(_wheel_spin, steer_angle, 0.0)
	for w in _wheels_rear:
		w.rotation = Vector3(_wheel_spin, 0.0, 0.0)
