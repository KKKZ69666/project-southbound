extends Node
## Automated headless Stage 1 verification suite for MILESTONE 87.
## Run with: ~/tools/godot --headless --path ~/project-southbound res://tools/test_stage1.tscn

const REQUIRED_ANIMS := [
	"idle", "idle_alt", "idle_look_watch",
	"walk", "jog", "run", "sprint",
	"crouch_idle", "crouch_walk", "crouch_down", "stand_up",
	"turn_left_90", "turn_right_90", "walk_start", "walk_stop",
	"jump_start", "fall", "land",
	"interact", "talk", "pickup", "door_open", "door_close", "sit_bench",
	"combat_guard", "punch", "hit_react", "stagger",
	"car_enter", "car_exit", "sit_drive", "steer_left", "steer_right",
	"work", "wait_lean", "react_flee_look",
]

var failures: Array[String] = []

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("FAIL: " + msg)
		printerr("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _ready() -> void:
	print("=== MILESTONE 87 — STAGE 1 HEADLESS TEST SUITE ===")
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

	# 1. Verify RyuDX & Skeleton + all 28 animations
	var player := main.get_node_or_null("RyuDX") as PlayerController
	_assert(player != null, "RyuDX PlayerController exists")
	var anim_player: AnimationPlayer = player.animator.anim_player if (player and player.animator) else null
	_assert(anim_player != null, "RyuDX AnimationPlayer bound")
	if anim_player:
		var missing: Array[String] = []
		for a in REQUIRED_ANIMS:
			if not anim_player.has_animation(a):
				missing.append(a)
		_assert(missing.is_empty(), "RyuDX has all %d animations (missing: %s)" % [REQUIRED_ANIMS.size(), str(missing)])
		_assert(anim_player.get_animation("walk").loop_mode == Animation.LOOP_LINEAR, "walk clip loops")
		_assert(anim_player.get_animation("jump_start").loop_mode == Animation.LOOP_NONE, "jump_start clip is one-shot")

	# 2. Verify Camera & simultaneous multi-touch input
	var cam := main.get_node_or_null("ThirdPersonCamera") as ThirdPersonCamera
	_assert(cam != null and cam.camera != null, "ThirdPersonCamera active")
	PlayerInput.input_locked = false
	var start_pos := player.global_position
	var start_yaw := cam.get_yaw()
	PlayerInput.touch_move_vector = Vector2(0.0, -1.0)
	PlayerInput.touch_sprint_held = true
	PlayerInput.add_touch_camera_delta(Vector2(45.0, -10.0))
	for _i in range(20):
		await get_tree().physics_frame
	PlayerInput.touch_move_vector = Vector2.ZERO
	PlayerInput.touch_sprint_held = false
	_assert(player.global_position.distance_to(start_pos) > 0.4, "RyuDX moved via virtual joystick (dist=%.2fm)" % player.global_position.distance_to(start_pos))
	_assert(absf(cam.get_yaw() - start_yaw) > 0.05, "Camera rotated simultaneously via touch delta")
	_assert(player.stamina < player.max_stamina, "Sprinting consumed stamina (%.1f)" % player.stamina)

	# 3. Verify Jump & Crouch
	PlayerInput.trigger_touch_jump()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_assert(player.velocity.y > 0.5 or not player.is_on_floor(), "Jump velocity applied")
	for _i in range(40):
		await get_tree().physics_frame
	PlayerInput.trigger_touch_crouch()
	await get_tree().physics_frame
	_assert(player.is_crouching, "Crouch toggled on")
	PlayerInput.trigger_touch_crouch()
	await get_tree().physics_frame
	_assert(not player.is_crouching, "Crouch toggled off")

	# 4. Verify NPCs across all 8 roles
	var npcs := get_tree().get_nodes_in_group("npcs")
	_assert(npcs.size() >= 10, "Spawned %d NPCs" % npcs.size())
	var roles := {}
	for n in npcs:
		var npc := n as NPCController
		roles[npc.npc_role] = true
		_assert(npc.animator != null and npc.animator.anim_player != null, "NPC %s (%s) has AnimationPlayer" % [npc.npc_name, npc.npc_role])
	for req_role in ["civilian", "shopkeeper", "mechanic", "driver", "mission_contact", "security", "worker", "resident"]:
		_assert(roles.has(req_role), "NPC role present: %s" % req_role)

	# 5. Verify World Interactables (Doors, Pickups, Inspectables, Vehicle)
	var inters := get_tree().get_nodes_in_group("interactables")
	var doors := 0
	var pickups := 0
	var vehicles := 0
	var inspects := 0
	var test_door: DoorInteractable = null
	var test_pickup: PickupInteractable = null
	var test_vehicle: VehicleInteractable = null
	for node in inters:
		if node is DoorInteractable:
			doors += 1
			test_door = node
		elif node is PickupInteractable:
			pickups += 1
			test_pickup = node
		elif node is VehicleInteractable:
			vehicles += 1
			if node.is_enabled and test_vehicle == null:
				test_vehicle = node
		elif node is InspectInteractable:
			inspects += 1
	_assert(doors >= 2 and pickups >= 4 and vehicles >= 1 and inspects >= 3,
		"Interactables present (doors=%d, pickups=%d, vehicles=%d, inspects=%d)" % [doors, pickups, vehicles, inspects])

	if test_door:
		test_door.execute(player)
		_assert(test_door.is_open, "Door opened via interaction")
	if test_pickup:
		test_pickup.execute(player)
		_assert(not test_pickup.is_enabled, "Pickup consumed via interaction")
	if test_vehicle:
		test_vehicle.execute(player)
		_assert(player.is_in_vehicle, "RyuDX entered vehicle")
		test_vehicle.execute(player)
		_assert(not player.is_in_vehicle, "RyuDX exited vehicle")

	# 6. Verify MobileHUD controls
	var hud := main.get_node_or_null("MobileHUD") as MobileHUD
	_assert(hud != null, "MobileHUD instantiated")

	print("=== SUMMARY: %d failures ===" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
