class_name NPCManager
extends Node3D
## Spawns and manages the Simpang 87 NPC population across all 8 required roles:
## civilian, shopkeeper, mechanic, driver, mission_contact, security, worker, resident.

func spawn_simpang87_npcs() -> void:
	var roster: Array[Dictionary] = [
		# 1. Mission-related character at Tugu Milestone 87
		{
			"id": "npc_hendra",
			"name": "Bang Hendra",
			"role": "mission_contact",
			"body": "male_heavy",
			"pos": Vector3(6.2, 0.25, 6.2),
			"rot_y": -2.35,
			"behavior": NPCController.BehaviorState.WAITING,
			"dialogue": [
				"RyuDX! Good to see you back in Simpang 87. The whole district has been talking since last night.",
				"Take a walk around — stop by Ibu Sari's Warung Kopi to the southwest, and check on Mas Bima at Bengkel Jaya.",
				"Once the town's wheels start turning in Stage 2, I've got real work lined up for you."
			],
		},
		# 2. Shopkeeper at Warung Kopi Nusantara (SW block)
		{
			"id": "npc_sari",
			"name": "Ibu Sari",
			"role": "shopkeeper",
			"body": "female_avg",
			"pos": Vector3(-16.0, 0.22, 16.5),
			"rot_y": 0.0,
			"behavior": NPCController.BehaviorState.IDLE,
			"dialogue": [
				"Selamat sore, RyuDX! Fresh Kopi Tubruk and Jamu Kunyit are ready on the counter.",
				"Grab that Jamu bottle on the porch if you need a quick boost. Full shop trading opens soon!"
			],
		},
		# 3. Mechanic at Bengkel Motor Jaya (SE block)
		{
			"id": "npc_bima",
			"name": "Mas Bima",
			"role": "mechanic",
			"body": "male_avg",
			"pos": Vector3(21.0, 0.22, 17.5),
			"rot_y": -1.4,
			"behavior": NPCController.BehaviorState.WORKING,
			"dialogue": [
				"Hey RyuDX! Just tuning the carburetor on this old Surya 87 sedan.",
				"You can hop in the driver's seat to test the cabin fit — engine's getting hooked up for Stage 2!"
			],
		},
		# 4. Driver waiting near parking area (South commercial)
		{
			"id": "npc_agus",
			"name": "Pak Agus",
			"role": "driver",
			"body": "male_heavy",
			"pos": Vector3(13.5, 0.22, 24.0),
			"rot_y": -1.57,
			"behavior": NPCController.BehaviorState.WAITING,
			"dialogue": [
				"Waiting on a delivery manifest from the harbour road. Traffic on Jl. Raya Selatan gets wild at dusk.",
				"Keep your eyes peeled around Bundaran Simpang 87."
			],
		},
		# 5. Security personnel patrolling East Commercial Plaza
		{
			"id": "npc_darma",
			"name": "Satpam Darma",
			"role": "security",
			"body": "male_avg",
			"pos": Vector3(11.5, 0.22, -16.0),
			"rot_y": 0.0,
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.38,
			"waypoints": [
				Vector3(10.5, 0.22, -14.0),
				Vector3(10.5, 0.22, -48.0),
				Vector3(46.0, 0.22, -48.0),
				Vector3(46.0, 0.22, -14.0),
			],
			"dialogue": [
				"Evening, RyuDX. Everything's quiet around Taman Kota and the East offices.",
				"Stay out of trouble, alright?"
			],
		},
		# 6. Worker near the empty lot / construction wall (NW outer edge)
		{
			"id": "npc_tono",
			"name": "Kang Tono",
			"role": "worker",
			"body": "male_avg",
			"pos": Vector3(-44.0, 0.22, -44.0),
			"rot_y": 0.8,
			"behavior": NPCController.BehaviorState.WORKING,
			"dialogue": [
				"We're clearing this empty lot in Kampung Melati for a new community hall.",
				"Watch your step near the gravel pile, boss."
			],
		},
		# 7. Neighborhood resident on Kampung Melati sidewalk
		{
			"id": "npc_rina",
			"name": "Mbak Rina",
			"role": "resident",
			"body": "female_avg",
			"pos": Vector3(-16.5, 0.22, -19.0),
			"rot_y": 1.5,
			"behavior": NPCController.BehaviorState.IDLE,
			"dialogue": [
				"Your house door is just across the lane, RyuDX. Nice breeze coming off Gunung Selatan today!"
			],
		},
		# 8-12. Civilian pedestrians walking distinct, non-overlapping sidewalk loops
		{
			"id": "npc_ped_1",
			"name": "Dian",
			"role": "civilian",
			"body": "female_avg",
			"pos": Vector3(-8.2, 0.22, -26.0),
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.35,
			"waypoints": [
				Vector3(-8.2, 0.22, -12.0),
				Vector3(-8.2, 0.22, -55.0),
				Vector3(-55.0, 0.22, -55.0),
				Vector3(-55.0, 0.22, -12.0),
			],
			"dialogue": ["Just heading back from Pasar Selatan. Try the iced coffee at Ibu Sari's!"],
		},
		{
			"id": "npc_ped_2",
			"name": "Fajar",
			"role": "civilian",
			"body": "male_avg",
			"pos": Vector3(8.2, 0.22, 22.0),
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.48,
			"waypoints": [
				Vector3(8.2, 0.22, 12.0),
				Vector3(8.2, 0.22, 55.0),
				Vector3(55.0, 0.22, 55.0),
				Vector3(55.0, 0.22, 12.0),
			],
			"dialogue": ["Nice jacket, man. You heading toward the park or down to the ruko strip?"],
		},
		{
			"id": "npc_ped_3",
			"name": "Nadia",
			"role": "civilian",
			"body": "female_avg",
			"pos": Vector3(-24.0, 0.22, 8.2),
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.32,
			"waypoints": [
				Vector3(-12.0, 0.22, 8.2),
				Vector3(-55.0, 0.22, 8.2),
				Vector3(-55.0, 0.22, 55.0),
				Vector3(-12.0, 0.22, 55.0),
			],
			"dialogue": ["The evening light in Simpang 87 always reminds me of home."],
		},
		{
			"id": "npc_ped_4",
			"name": "Yusuf",
			"role": "civilian",
			"body": "male_heavy",
			"pos": Vector3(26.0, 0.22, -8.2),
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.28,
			"waypoints": [
				Vector3(12.0, 0.22, -8.2),
				Vector3(55.0, 0.22, -8.2),
				Vector3(55.0, 0.22, -55.0),
				Vector3(12.0, 0.22, -55.0),
			],
			"dialogue": ["Taman Kota is the best place to cool off after work."],
		},
		{
			"id": "npc_ped_5",
			"name": "Putri",
			"role": "resident",
			"body": "female_avg",
			"pos": Vector3(-30.0, 0.22, -8.2),
			"behavior": NPCController.BehaviorState.WALKING,
			"speed": 1.40,
			"waypoints": [
				Vector3(-12.0, 0.22, -8.2),
				Vector3(-55.0, 0.22, -8.2),
				Vector3(-55.0, 0.22, -32.0),
				Vector3(-12.0, 0.22, -32.0),
			],
			"dialogue": ["Have you climbed up to look at Tugu Milestone 87 yet?"],
		},
		# 13. Sitting resident on Taman Kota park bench
		{
			"id": "npc_eko",
			"name": "Pak Eko",
			"role": "resident",
			"body": "male_heavy",
			"pos": Vector3(19.5, 0.20, -22.0),
			"rot_y": 0.0,
			"behavior": NPCController.BehaviorState.SITTING,
			"dialogue": ["Best bench in Taman Kota, RyuDX. Nice breeze under the shade trees."],
		},
	]

	for entry in roster:
		var npc := NPCController.new()
		npc.name = entry["id"]
		npc.configure(entry)
		add_child(npc)
		npc.global_position = entry["pos"]
		if entry.has("rot_y"):
			npc.model_pivot.rotation.y = float(entry["rot_y"])
