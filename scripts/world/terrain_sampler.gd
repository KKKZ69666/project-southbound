class_name TerrainSampler
extends RefCounted
## Deterministic analytical 3D terrain heightmap, river/lake carver, biome/region classifier,
## and connected highway/arterial road grader for MILESTONE 87 (Stage 2.1 — 11x11 Chunks).
##
## World coordinate system (metric, 1 unit = 1 meter):
## - Playable landmass: X in [-660, +660], Z in [-660, +660] (11x11 chunks of 120m = 1,320m x 1,320m = 1.742 km^2)
## - Ocean water level: Y = SEA_LEVEL (-1.6m)
## - Inland River (Sungai Selatan) & Lake (Danau Lembah): water surface at RIVER_LEVEL (-0.8m)
## - Central City: Core (0,0) + Downtown (0,-1) + Financial (0,-2) + Civic/Shopping Center (0,-3)
## - Residential: Bukit Permai (-1,0/-1), West Suburbs (-2,0/-1), Outer Suburbs (-3,0/-1)
## - Industrial: Kawasan Industri Selatan & Timur (1..2, 0..1)
## - Countryside: Lembah Hijau, Eastern Villages, Agricultural Fields, Highland Lake (X > 70, Z < -64 & X > 330)
## - Coastal: 1,320m Pantai Selatan shoreline, Lighthouse Headland (-260, 205), Eastern Cliff Overlook (+390, 205)
## - Forest & Mountains: Dense pine/broadleaf highlands (X < -235 or Z < -390), elevations up to +58m

const WORLD_HALF_SIZE := 660.0
const CHUNK_SIZE := 120.0
const CHUNK_MIN := -5
const CHUNK_MAX := 5
const SEA_LEVEL := -1.6
const RIVER_LEVEL := -0.85

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if x < edge0 else 1.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _fbm(x: float, z: float) -> float:
	var n1 := sin(x * 0.015 + 0.4) * cos(z * 0.014 - 0.7)
	var n2 := sin(x * 0.034 - z * 0.026 + 1.3) * 0.48
	var n3 := cos(x * 0.068 + z * 0.058 - 0.5) * 0.22
	var n4 := sin(x * 0.12 - z * 0.10 + 2.1) * 0.09
	return (n1 + n2 + n3 + n4) / 1.79

static func get_river_center_x(z: float) -> float:
	return 312.0 + sin(z * 0.014) * 16.0

static func is_in_river_or_lake(x: float, z: float, extra_margin: float = 0.0) -> bool:
	# Highland Lake (Danau Lembah) centered at (312, -330), radius 52m
	if Vector2(x - 312.0, z + 330.0).length() < (52.0 + extra_margin):
		return true
	# Inland River (Sungai Selatan) from lake south into the ocean (z in [-330, 220])
	if z >= -330.0 and z <= 220.0:
		if absf(x - get_river_center_x(z)) < (11.5 + extra_margin):
			return true
	return false

static func get_raw_height(x: float, z: float) -> float:
	var n := _fbm(x, z)
	var h := 0.0

	# 1. Extended 1,320m Southern Coastline (Z > 148 slopes into sandy beach, cliffs & ocean seabed)
	if z > 148.0:
		var coast_curve := sin(x * 0.012) * 18.0 + cos(x * 0.032) * 7.0
		var z_eff := z + coast_curve
		if z_eff > 154.0:
			var t_beach := _smoothstep(154.0, 226.0, z_eff)
			var t_deep := _smoothstep(214.0, 330.0, z_eff)
			var headland := 0.0
			# Western Lighthouse rocky headland (-260, 205)
			var d_west_cape := Vector2(x + 260.0, z - 205.0).length()
			if d_west_cape < 68.0:
				headland = maxf(headland, (1.0 - _smoothstep(22.0, 68.0, d_west_cape)) * (6.8 + n * 1.4))
			# Eastern Cliff Overlook (+390, 205) for Coastal Observation Point
			var d_east_cliff := Vector2(x - 390.0, z - 205.0).length()
			if d_east_cliff < 78.0:
				headland = maxf(headland, (1.0 - _smoothstep(24.0, 78.0, d_east_cliff)) * (10.5 + n * 1.6))
			# Far West Coastal Bluff (-490, 210)
			var d_far_west := Vector2(x + 490.0, z - 210.0).length()
			if d_far_west < 85.0:
				headland = maxf(headland, (1.0 - _smoothstep(26.0, 85.0, d_far_west)) * (8.5 + n * 1.5))
			return lerpf(0.2, -2.6, t_beach) - t_deep * 4.5 + headland + n * 0.35

	# 2. Flat urban basins: Stage 1 Core + Expanded Downtown/Civic Center + Industrial District
	var in_core := maxf(absf(x) - 74.0, absf(z) - 74.0)
	var core_mask := _smoothstep(0.0, 22.0, in_core)

	var in_downtown := maxf(absf(x) - 74.0, maxf(-412.0 - z, z + 60.0))
	var downtown_mask := _smoothstep(0.0, 26.0, in_downtown)

	var in_ind := maxf(maxf(62.0 - x, x - 274.0), maxf(-64.0 - z, z - 146.0))
	var ind_mask := _smoothstep(0.0, 24.0, in_ind)

	var urban_flat_factor := minf(core_mask, minf(downtown_mask, ind_mask))

	# 3. Gentle Residential rolling terraces
	var res_hill := (n * 0.5 + 0.5) * 5.2

	# 4. Countryside rolling hills & agricultural valleys (NE & East)
	var country_w := _smoothstep(64.0, 120.0, x) * _smoothstep(-58.0, -112.0, z)
	country_w = maxf(country_w, _smoothstep(275.0, 340.0, x) * (1.0 - _smoothstep(125.0, 165.0, z)))
	var country_h := (n * 0.5 + 0.5) * 18.0 + maxf(0.0, sin(x * 0.019) * cos(z * 0.018)) * 6.5

	# 5. Forest & Mountain Highlands (Far West & Far North, up to +58m)
	var forest_w := _smoothstep(-255.0, -335.0, x) * (1.0 - _smoothstep(115.0, 165.0, z))
	var north_ridge_w := _smoothstep(-415.0, -495.0, z)
	var highland_w := maxf(forest_w, north_ridge_w)
	var mtn_boost := _smoothstep(-350.0, -610.0, minf(x, z)) * 26.0
	var highland_h := (n * 0.5 + 0.5) * 32.0 + mtn_boost

	h = res_hill * (1.0 - maxf(country_w, highland_w))
	h += country_h * country_w
	h += highland_h * highland_w
	h *= urban_flat_factor

	# Smoothly blend down toward coastal boulevard at Z in [118, 148]
	if z > 118.0:
		var coast_blend := _smoothstep(118.0, 148.0, z)
		h = lerpf(h, 0.2, coast_blend)

	# 6. Carve Highland Lake (Danau Lembah) & Inland River Channel (Sungai Selatan)
	var d_lake := Vector2(x - 312.0, z + 330.0).length()
	if d_lake < 68.0:
		var lake_t := 1.0 - _smoothstep(44.0, 68.0, d_lake)
		h = lerpf(h, -3.4, lake_t)
	elif z >= -330.0 and z <= 220.0:
		var rx := get_river_center_x(z)
		var d_riv := absf(x - rx)
		if d_riv < 22.0:
			var riv_t := 1.0 - _smoothstep(9.0, 22.0, d_riv)
			h = lerpf(h, -2.8, riv_t)

	return h

static func get_height(x: float, z: float) -> float:
	var h := get_raw_height(x, z)
	# Do not fill river channel where bridges span over the water!
	if is_in_river_or_lake(x, z, 2.0):
		return h
	var road_d := _distance_to_primary_road(x, z)
	if road_d < 14.0:
		var t := _smoothstep(5.5, 14.0, road_d)
		var target_h := _get_road_target_height(x, z)
		h = lerpf(target_h, h, t)
	return h

static func _get_road_target_height(x: float, z: float) -> float:
	if absf(x) <= 74.0 and z >= -412.0 and z <= 148.0:
		return 0.0
	if z >= 132.0 and z <= 156.0:
		return 0.2
	if x >= 60.0 and x <= 274.0 and z >= -64.0 and z <= 148.0:
		return 0.0
	return (get_raw_height(x, z) + get_raw_height(x + 8.0, z) + get_raw_height(x - 8.0, z) + get_raw_height(x, z + 8.0) + get_raw_height(x, z - 8.0)) * 0.2

static func _distance_to_primary_road(x: float, z: float) -> float:
	var d := 999.0
	# Main N-S Avenue (x = 0, z in [-520, 148])
	if z >= -520.0 and z <= 148.0:
		d = minf(d, absf(x))
	# Main E-W Avenue (z = 0, x in [-520, 520])
	if x >= -520.0 and x <= 520.0:
		d = minf(d, absf(z))
	# Inner Stage 1 ring at +/- 64m
	if absf(x) <= 70.0:
		d = minf(d, absf(z + 64.0))
		d = minf(d, absf(z - 64.0))
	if absf(z) <= 70.0:
		d = minf(d, absf(x + 64.0))
		d = minf(d, absf(x - 64.0))
	# Full-Length Coastal Highway (z = 144, x in [-560, 560])
	if x >= -560.0 and x <= 560.0:
		d = minf(d, absf(z - 144.0))
	# Mid-North Crosstown Arterial (z = -144, x in [-520, 520])
	if x >= -520.0 and x <= 520.0:
		d = minf(d, absf(z + 144.0))
	# Outer North Beltway (z = -264, x in [-400, 480])
	if x >= -400.0 and x <= 480.0:
		d = minf(d, absf(z + 264.0))
	# Far North Mountain & Countryside Highway (z = -396, x in [-410, 480])
	if x >= -410.0 and x <= 480.0:
		d = minf(d, absf(z + 396.0))
	# West Residential Arterial (x = -132, z in [-396, 144])
	if z >= -396.0 and z <= 144.0:
		d = minf(d, absf(x + 132.0))
	# West Suburbs & Lighthouse Road (x = -264, z in [-396, 195])
	if z >= -396.0 and z <= 195.0:
		d = minf(d, absf(x + 264.0))
	# Far West Mountain Highway (x = -396, z in [-485, 144])
	if z >= -485.0 and z <= 144.0:
		d = minf(d, absf(x + 396.0))
	# East Industrial & Countryside Arterial (x = 132, z in [-396, 144])
	if z >= -396.0 and z <= 144.0:
		d = minf(d, absf(x - 132.0))
	# Outer East Industrial / Rural Beltway (x = 264, z in [-396, 144])
	if z >= -396.0 and z <= 144.0:
		d = minf(d, absf(x - 264.0))
	# Far East Countryside Village & Cliff Overlook Road (x = 396, z in [-396, 198])
	if z >= -396.0 and z <= 198.0:
		d = minf(d, absf(x - 396.0))
	return d

static func is_near_road(x: float, z: float, margin: float = 9.5) -> bool:
	return _distance_to_primary_road(x, z) < margin

static func get_normal(x: float, z: float) -> Vector3:
	var eps := 1.0
	var hL := get_height(x - eps, z)
	var hR := get_height(x + eps, z)
	var hD := get_height(x, z - eps)
	var hU := get_height(x, z + eps)
	return Vector3(hL - hR, 2.0 * eps, hD - hU).normalized()

static func get_region(x: float, z: float) -> String:
	if z > 134.0:
		return "coastal"
	if absf(x) <= 74.0 and z >= -412.0 and z <= 70.0:
		return "central_city"
	if x > 70.0 and x <= 284.0 and z >= -64.0 and z <= 134.0:
		return "industrial"
	if x < -70.0 and x >= -355.0 and z >= -180.0 and z <= 70.0 and not (x < -215.0 and z < -130.0):
		return "residential"
	if x < -215.0 or (x < -70.0 and z < -180.0) or z < -415.0:
		return "forest_hills"
	return "countryside"

static func get_district_name(x: float, z: float) -> String:
	if Vector2(x, z).length() < 15.0:
		return "Bundaran Simpang 87"
	if absf(x) <= 68.0 and absf(z) <= 68.0:
		if x < 0.0 and z < 0.0:
			return "Kampung Melati"
		if x < 0.0 and z >= 0.0:
			return "Pasar & Ruko Selatan"
		if x >= 0.0 and z >= 0.0:
			return "Bengkel Jaya & Selatan"
		return "Taman Kota & Kantor Timur"
	match get_region(x, z):
		"central_city":
			if z < -300.0:
				return "Balai Kota & Mall Selatan 87"
			return "Downtown Utara — Financial District" if z < -180.0 else "Pusat Kota — Downtown 87"
		"residential":
			if x < -260.0:
				return "Perumahan Harapan — Outer Suburbs"
			return "Perumahan Barat — West Suburbs" if x < -175.0 else "Bukit Permai — Residential"
		"industrial":
			return "Pelabuhan & Depot Timur" if x > 180.0 else "Kawasan Industri Selatan"
		"coastal":
			if x > 310.0:
				return "Tebing Timur — Coastal Overlook"
			return "Tanjung Mercusuar — Lighthouse Point" if x < -185.0 else "Pantai Selatan — Coastal"
		"forest_hills":
			if z < -390.0:
				return "Puncak Gunung & Stasiun Relay"
			return "Pegunungan & Hutan Barat"
		_:
			if x > 325.0:
				return "Desa Lembah & Danau Timur"
			return "Lembah Hijau — Countryside"

static func get_splat_weights(x: float, z: float, h: float, normal: Vector3) -> Color:
	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var rock_w := _smoothstep(0.14, 0.36, slope)

	var sand_w := 0.0
	if z > 144.0 or h < 0.6:
		sand_w = maxf(_smoothstep(148.0, 174.0, z), 1.0 - _smoothstep(-0.6, 0.8, h))
		if z < 130.0 and not is_in_river_or_lake(x, z, 8.0):
			sand_w = 0.0

	var n := _fbm(x * 1.4, z * 1.4)
	var dirt_w := _smoothstep(0.18, 0.65, n) * 0.55
	var region := get_region(x, z)
	if region == "industrial":
		dirt_w = maxf(dirt_w, 0.72)
		rock_w = maxf(rock_w, 0.22)
	elif region == "central_city" and z < -68.0:
		rock_w = maxf(rock_w, 0.42)
		dirt_w = maxf(dirt_w, 0.25)
	elif region == "countryside":
		dirt_w = maxf(dirt_w, _smoothstep(0.05, 0.5, n) * 0.72)

	var grass_w := maxf(0.05, 1.0 - clampf(sand_w + rock_w * 0.8 + dirt_w * 0.7, 0.0, 0.95))
	var total := grass_w + dirt_w + sand_w + rock_w
	if total <= 0.001:
		return Color(1.0, 0.0, 0.0, 0.0)
	return Color(grass_w / total, dirt_w / total, sand_w / total, rock_w / total)
