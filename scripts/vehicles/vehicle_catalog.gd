class_name VehicleCatalog
extends RefCounted
## Central registry for all 8 original MILESTONE 87 vehicle types (5 cars + 3 motorcycles),
## paint palettes, handling parameters, and regional traffic weights.

const SPECS := {
	"sedan": {
		"id": "sedan",
		"display_name": "Surya 87 Sedan",
		"category": "car",
		"glb": "res://assets/vehicles/sedan_surya.glb",
		"col_size": Vector3(1.84, 1.38, 4.45),
		"mass": 1280.0,
		"max_speed": 25.0,       # ~90 km/h
		"reverse_speed": 8.5,
		"accel": 10.5,
		"brake": 18.0,
		"steer_rate": 2.25,
		"wheel_radius": 0.34,
		"max_lean_deg": 0.0,
		"roll_factor": 4.2,
		"pitch_factor": 2.6,
		"seat_offset": Vector3(-0.38, 0.38, -0.08),
		"exit_offset": Vector3(-1.75, 0.15, 0.0),
		"colors": [Color(0.48, 0.08, 0.10), Color(0.68, 0.70, 0.74), Color(0.14, 0.22, 0.38), Color(0.76, 0.70, 0.56), Color(0.16, 0.18, 0.20)],
	},
	"hatchback": {
		"id": "hatchback",
		"display_name": "Kancil City Hatchback",
		"category": "car",
		"glb": "res://assets/vehicles/hatchback_kancil.glb",
		"col_size": Vector3(1.74, 1.38, 3.78),
		"mass": 980.0,
		"max_speed": 23.0,       # ~83 km/h
		"reverse_speed": 8.0,
		"accel": 11.4,
		"brake": 19.5,
		"steer_rate": 2.55,
		"wheel_radius": 0.32,
		"max_lean_deg": 0.0,
		"roll_factor": 4.6,
		"pitch_factor": 2.8,
		"seat_offset": Vector3(-0.36, 0.36, -0.04),
		"exit_offset": Vector3(-1.68, 0.15, 0.0),
		"colors": [Color(0.16, 0.42, 0.66), Color(0.78, 0.22, 0.18), Color(0.84, 0.68, 0.18), Color(0.82, 0.84, 0.86), Color(0.20, 0.52, 0.40)],
	},
	"suv": {
		"id": "suv",
		"display_name": "Merapi 4x4 SUV",
		"category": "car",
		"glb": "res://assets/vehicles/suv_merapi.glb",
		"col_size": Vector3(2.00, 1.76, 4.68),
		"mass": 1820.0,
		"max_speed": 23.5,       # ~85 km/h
		"reverse_speed": 8.0,
		"accel": 9.4,
		"brake": 16.5,
		"steer_rate": 2.05,
		"wheel_radius": 0.42,
		"max_lean_deg": 0.0,
		"roll_factor": 5.5,
		"pitch_factor": 3.2,
		"seat_offset": Vector3(-0.42, 0.56, -0.06),
		"exit_offset": Vector3(-1.90, 0.18, 0.0),
		"colors": [Color(0.16, 0.28, 0.20), Color(0.18, 0.20, 0.24), Color(0.68, 0.66, 0.60), Color(0.42, 0.22, 0.16)],
	},
	"pickup": {
		"id": "pickup",
		"display_name": "Bima Cargo Pickup",
		"category": "car",
		"glb": "res://assets/vehicles/pickup_bima.glb",
		"col_size": Vector3(1.96, 1.66, 4.92),
		"mass": 1740.0,
		"max_speed": 22.0,       # ~79 km/h
		"reverse_speed": 7.5,
		"accel": 9.0,
		"brake": 16.0,
		"steer_rate": 2.00,
		"wheel_radius": 0.40,
		"max_lean_deg": 0.0,
		"roll_factor": 5.2,
		"pitch_factor": 3.0,
		"seat_offset": Vector3(-0.40, 0.52, 0.34),
		"exit_offset": Vector3(-1.86, 0.18, 0.35),
		"colors": [Color(0.68, 0.42, 0.14), Color(0.16, 0.30, 0.48), Color(0.66, 0.68, 0.70), Color(0.46, 0.16, 0.14)],
	},
	"utility_van": {
		"id": "utility_van",
		"display_name": "Nusantara Utility Van",
		"category": "car",
		"glb": "res://assets/vehicles/utility_van_nusantara.glb",
		"col_size": Vector3(1.94, 1.98, 4.78),
		"mass": 2050.0,
		"max_speed": 19.5,       # ~70 km/h
		"reverse_speed": 7.0,
		"accel": 7.8,
		"brake": 15.0,
		"steer_rate": 1.88,
		"wheel_radius": 0.36,
		"max_lean_deg": 0.0,
		"roll_factor": 6.0,
		"pitch_factor": 3.2,
		"seat_offset": Vector3(-0.42, 0.54, 1.12),
		"exit_offset": Vector3(-1.85, 0.18, 1.10),
		"colors": [Color(0.78, 0.77, 0.74), Color(0.24, 0.34, 0.44), Color(0.66, 0.54, 0.24)],
	},
	"moto_standard": {
		"id": "moto_standard",
		"display_name": "Satria 150 Standard",
		"category": "motorcycle",
		"glb": "res://assets/vehicles/moto_standard_satria.glb",
		"col_size": Vector3(0.76, 1.12, 1.95),
		"mass": 145.0,
		"max_speed": 28.0,       # ~101 km/h
		"reverse_speed": 3.5,
		"accel": 15.5,
		"brake": 22.0,
		"steer_rate": 2.95,
		"wheel_radius": 0.31,
		"max_lean_deg": 26.0,
		"roll_factor": 0.0,
		"pitch_factor": 3.8,
		"seat_offset": Vector3(0.0, 0.44, -0.22),
		"exit_offset": Vector3(-1.15, 0.12, 0.0),
		"colors": [Color(0.16, 0.22, 0.30), Color(0.56, 0.12, 0.12), Color(0.20, 0.22, 0.24), Color(0.16, 0.42, 0.26)],
	},
	"moto_sport": {
		"id": "moto_sport",
		"display_name": "Kilat R250 Sport",
		"category": "motorcycle",
		"glb": "res://assets/vehicles/moto_sport_kilat.glb",
		"col_size": Vector3(0.78, 1.12, 2.04),
		"mass": 168.0,
		"max_speed": 34.0,       # ~122 km/h
		"reverse_speed": 3.2,
		"accel": 19.5,
		"brake": 25.0,
		"steer_rate": 3.15,
		"wheel_radius": 0.31,
		"max_lean_deg": 32.0,
		"roll_factor": 0.0,
		"pitch_factor": 4.2,
		"seat_offset": Vector3(0.0, 0.48, -0.22),
		"exit_offset": Vector3(-1.15, 0.12, 0.0),
		"colors": [Color(0.80, 0.14, 0.12), Color(0.14, 0.32, 0.76), Color(0.14, 0.56, 0.26), Color(0.90, 0.68, 0.14)],
	},
	"moto_scooter": {
		"id": "moto_scooter",
		"display_name": "Vespa 87 Scooter",
		"category": "motorcycle",
		"glb": "res://assets/vehicles/moto_scooter_vespa87.glb",
		"col_size": Vector3(0.72, 1.08, 1.72),
		"mass": 108.0,
		"max_speed": 21.0,       # ~76 km/h
		"reverse_speed": 3.0,
		"accel": 13.0,
		"brake": 20.0,
		"steer_rate": 3.30,
		"wheel_radius": 0.24,
		"max_lean_deg": 22.0,
		"roll_factor": 0.0,
		"pitch_factor": 3.2,
		"seat_offset": Vector3(0.0, 0.44, -0.26),
		"exit_offset": Vector3(-1.05, 0.12, 0.0),
		"colors": [Color(0.24, 0.56, 0.54), Color(0.86, 0.76, 0.58), Color(0.78, 0.28, 0.24), Color(0.26, 0.42, 0.68)],
	},
}

const REGION_POOLS := {
	"central_city": ["sedan", "hatchback", "sedan", "moto_scooter", "moto_sport", "suv", "hatchback"],
	"residential":  ["hatchback", "moto_scooter", "moto_standard", "sedan", "moto_scooter"],
	"industrial":   ["utility_van", "pickup", "utility_van", "pickup", "moto_standard"],
	"countryside":  ["pickup", "moto_standard", "moto_scooter", "hatchback", "suv"],
	"coastal":      ["suv", "sedan", "moto_scooter", "hatchback", "moto_sport"],
	"forest_hills": ["suv", "pickup", "moto_standard", "suv"],
}

static func get_spec(vehicle_id: String) -> Dictionary:
	return SPECS.get(vehicle_id, SPECS["sedan"])

static func get_all_ids() -> Array:
	return SPECS.keys()

static func pick_for_region(region: String, rng: RandomNumberGenerator) -> String:
	var pool: Array = REGION_POOLS.get(region, REGION_POOLS["central_city"])
	return str(pool[rng.randi() % pool.size()])

static func pick_paint(vehicle_id: String, rng: RandomNumberGenerator) -> Color:
	var spec := get_spec(vehicle_id)
	var colors: Array = spec.get("colors", [Color(0.5, 0.1, 0.1)])
	return colors[rng.randi() % colors.size()] as Color
