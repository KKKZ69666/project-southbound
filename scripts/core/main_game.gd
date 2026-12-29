class_name MainGame
extends Node3D
## Root bootstrapper for MILESTONE 87 — Stage 1.
## Initializes Simpang 87 world, RyuDX protagonist, ThirdPersonCamera, NPCManager,
## DistrictTracker, and MobileHUD.

var world_builder: WorldBuilder
var player: PlayerController
var camera_rig: ThirdPersonCamera
var npc_manager: NPCManager
var traffic_manager: TrafficManager
var district_tracker: DistrictTracker
var world_state_manager: WorldStateManager
var hud: MobileHUD

func _ready() -> void:
	world_builder = WorldBuilder.new()
	world_builder.name = "Simpang87World"
	add_child(world_builder)
	world_builder.build_world()

	player = PlayerController.new()
	player.name = "RyuDX"
	add_child(player)
	# Spawn RyuDX on the southern sidewalk facing Bundaran Simpang 87 & Tugu Milestone 87
	player.global_position = Vector3(2.8, 0.25, 11.0)
	player.model_pivot.rotation.y = PI
	world_builder.bind_player(player)

	camera_rig = ThirdPersonCamera.new()
	camera_rig.name = "ThirdPersonCamera"
	add_child(camera_rig)
	camera_rig.set_target(player)
	player.camera_rig = camera_rig

	npc_manager = NPCManager.new()
	npc_manager.name = "NPCManager"
	add_child(npc_manager)
	npc_manager.spawn_simpang87_npcs()

	traffic_manager = TrafficManager.new()
	traffic_manager.name = "TrafficManager"
	add_child(traffic_manager)
	traffic_manager.initialize(player, world_builder.sky_weather)

	district_tracker = DistrictTracker.new()
	district_tracker.name = "DistrictTracker"
	district_tracker.player = player
	add_child(district_tracker)

	world_state_manager = WorldStateManager.new()
	world_state_manager.name = "WorldStateManager"
	add_child(world_state_manager)
	world_state_manager.bind(player, world_builder.sky_weather)

	hud = MobileHUD.new()
	hud.name = "MobileHUD"
	add_child(hud)
	hud.bind_world(player, camera_rig)
	if world_builder.sky_weather:
		hud.bind_environment(world_builder.sky_weather)

func _exit_tree() -> void:
	MaterialLibrary.clear_cache()
	VegetationScatter.clear_cache()
	BuildingFactory.clear_cache()
