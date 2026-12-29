class_name TerrainSampler
extends RefCounted
## Deterministic analytical 3D terrain heightmap, biome/region classifier,
## and road/pad flattening mask for MILESTONE 87 (Extended Stage 2 — 7x7 Chunks).
##
## World coordinate system (metric, 1 unit = 1 meter):
## - Playable landmass: X in [-420, +420], Z in [-420, +420] (7x7 chunks of 120m = 840m x 840m)
## - Ocean water level: Y = SEA_LEVEL (-1.6m)
## - Central Core (Simpang 87 Stage 1): |X| <= 74, |Z| <= 74 -> flat Y = 0.0m
## - Expanded Downtown: X in [-68, 68], Z in [-290, -60] -> flat Y = 0.0m
## - Residential Districts (Bukit Permai & West Suburbs): X in [-265, -68], Z in [-240, 80] -> gentle rolling 0..6m
## - Industrial Districts (Kawasan Industri Selatan & Timur): X in [68, 265], Z in [-64, 146] -> flat terraces 0..1.5m
## - Countryside (Lembah Hijau & Eastern Valleys): X > 68 & Z < -64, or X > 265 -> rolling hills 2..20m
## - Coastal Region (Pantai Selatan & Tanjung Mercusuar): Z > 136 -> beach & rocky headlands into seabed (-6.2m)
## - Forest & Mountains (Pegunungan Barat & Utara): X < -235 or Z < -275 -> highlands 6..40m

const WORLD_HALF_SIZE := 420.0
const CHUNK_SIZE := 120.0
const CHUNK_MIN := -3
const CHUNK_MAX := 3
const SEA_LEVEL := -1.6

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

static func get_raw_height(x: float, z: float) -> float:
	var n := _fbm(x, z)
	var h := 0.0

	# 1. Extended Southern Coastline (Z > 148 slopes to sandy beach, rocky headlands & seabed)
	if z > 148.0:
		var coast_curve := sin(x * 0.014) * 16.0 + cos(x * 0.036) * 7.0
		var z_eff := z + coast_curve
		if z_eff > 154.0:
			var t_beach := _smoothstep(154.0, 224.0, z_eff)
			var t_deep := _smoothstep(212.0, 315.0, z_eff)
			# Western Lighthouse rocky headland around (-260, 205) & Eastern rocky cape (+285, 200)
			var headland := 0.0
			var d_west_cape := Vector2(x + 260.0, z - 205.0).length()
			if d_west_cape < 68.0:
				headland = maxf(headland, (1.0 - _smoothstep(22.0, 68.0, d_west_cape)) * (6.8 + n * 1.4))
			var d_east_cape := Vector2(x - 295.0, z - 198.0).length()
			if d_east_cape < 60.0:
				headland = maxf(headland, (1.0 - _smoothstep(18.0, 60.0, d_east_cape)) * (5.2 + n * 1.2))
			return lerpf(0.2, -2.6, t_beach) - t_deep * 4.0 + headland + n * 0.35

	# 2. Flat urban basins: Stage 1 Core + Expanded Downtown North + Expanded Industrial SE/East
	var in_core := maxf(absf(x) - 74.0, absf(z) - 74.0)
	var core_mask := _smoothstep(0.0, 22.0, in_core)

	var in_downtown := maxf(absf(x) - 70.0, maxf(-288.0 - z, z + 60.0))
	var downtown_mask := _smoothstep(0.0, 24.0, in_downtown)

	var in_ind := maxf(maxf(62.0 - x, x - 268.0), maxf(-64.0 - z, z - 146.0))
	var ind_mask := _smoothstep(0.0, 24.0, in_ind)

	var urban_flat_factor := minf(core_mask, minf(downtown_mask, ind_mask))

	# 3. Gentle Residential rolling terraces in West/NW
	var res_hill := (n * 0.5 + 0.5) * 4.8

	# 4. Countryside rolling hills in NE & Far East
	var country_w := _smoothstep(64.0, 118.0, x) * _smoothstep(-58.0, -110.0, z)
	country_w = maxf(country_w, _smoothstep(260.0, 315.0, x) * (1.0 - _smoothstep(125.0, 165.0, z)))
	var country_h := (n * 0.5 + 0.5) * 16.5 + maxf(0.0, sin(x * 0.022) * cos(z * 0.020)) * 5.5

	# 5. Forest & Mountain Highlands in Far West & Far North
	var forest_w := _smoothstep(-232.0, -285.0, x) * (1.0 - _smoothstep(115.0, 165.0, z))
	var north_ridge_w := _smoothstep(-278.0, -345.0, z)
	var highland_w := maxf(forest_w, north_ridge_w)
	var highland_h := (n * 0.5 + 0.5) * 29.0 + 10.0 * _smoothstep(-310.0, -405.0, minf(x, z))

	h = res_hill * (1.0 - maxf(country_w, highland_w))
	h += country_h * country_w
	h += highland_h * highland_w
	h *= urban_flat_factor

	# Smoothly blend down toward coastal boulevard at Z in [118, 148]
	if z > 118.0:
		var coast_blend := _smoothstep(118.0, 148.0, z)
		h = lerpf(h, 0.2, coast_blend)

	return h

static func get_height(x: float, z: float) -> float:
	var h := get_raw_height(x, z)
	var road_d := _distance_to_primary_road(x, z)
	if road_d < 14.0:
		var t := _smoothstep(5.5, 14.0, road_d)
		var target_h := _get_road_target_height(x, z)
		h = lerpf(target_h, h, t)
	return h

static func _get_road_target_height(x: float, z: float) -> float:
	if absf(x) <= 74.0 and z >= -285.0 and z <= 148.0:
		return 0.0
	if z >= 132.0 and z <= 156.0:
		return 0.2
	if x >= 60.0 and x <= 268.0 and z >= -64.0 and z <= 148.0:
		return 0.0
	return (get_raw_height(x, z) + get_raw_height(x + 8.0, z) + get_raw_height(x - 8.0, z) + get_raw_height(x, z + 8.0) + get_raw_height(x, z - 8.0)) * 0.2

static func _distance_to_primary_road(x: float, z: float) -> float:
	var d := 999.0
	# Main N-S Avenue (x = 0, z in [-345, 148])
	if z >= -345.0 and z <= 148.0:
		d = minf(d, absf(x))
	# Main E-W Avenue (z = 0, x in [-345, 345])
	if x >= -345.0 and x <= 345.0:
		d = minf(d, absf(z))
	# Inner Stage 1 ring at +/- 64m
	if absf(x) <= 70.0:
		d = minf(d, absf(z + 64.0))
		d = minf(d, absf(z - 64.0))
	if absf(z) <= 70.0:
		d = minf(d, absf(x + 64.0))
		d = minf(d, absf(x - 64.0))
	# Extended Coastal Boulevard (z = 144, x in [-345, 345])
	if x >= -345.0 and x <= 345.0:
		d = minf(d, absf(z - 144.0))
	# Northern Crosstown Arterial (z = -144, x in [-345, 345])
	if x >= -345.0 and x <= 345.0:
		d = minf(d, absf(z + 144.0))
	# Far North Highway / Rural Beltway (z = -264, x in [-268, 268])
	if x >= -268.0 and x <= 268.0:
		d = minf(d, absf(z + 264.0))
	# West Residential Connector (x = -132, z in [-268, 144])
	if z >= -268.0 and z <= 144.0:
		d = minf(d, absf(x + 132.0))
	# Far West Forest & Lighthouse Road (x = -264, z in [-268, 195])
	if z >= -268.0 and z <= 195.0:
		d = minf(d, absf(x + 264.0))
	# East Industrial & Countryside Arterial (x = 132, z in [-268, 144])
	if z >= -268.0 and z <= 144.0:
		d = minf(d, absf(x - 132.0))
	# Far East Industrial / Rural Beltway (x = 264, z in [-268, 144])
	if z >= -268.0 and z <= 144.0:
		d = minf(d, absf(x - 264.0))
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
	if absf(x) <= 70.0 and z >= -288.0 and z <= 70.0:
		return "central_city"
	if x > 70.0 and x <= 272.0 and z >= -64.0 and z <= 134.0:
		return "industrial"
	if x < -70.0 and x >= -248.0 and z >= -180.0 and z <= 70.0 and not (x < -215.0 and z < -130.0):
		return "residential"
	if x < -215.0 or (x < -70.0 and z < -180.0) or z < -290.0:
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
			return "Downtown Utara — Financial District" if z < -180.0 else "Pusat Kota — Downtown 87"
		"residential":
			return "Perumahan Barat — West Suburbs" if x < -175.0 else "Bukit Permai — Residential"
		"industrial":
			return "Pelabuhan & Depot Timur" if x > 180.0 else "Kawasan Industri Selatan"
		"coastal":
			return "Tanjung Mercusuar — Lighthouse Point" if x < -185.0 else "Pantai Selatan — Coastal"
		"forest_hills":
			return "Pegunungan & Hutan Barat"
		_:
			return "Lembah Hijau — Countryside"

static func get_splat_weights(x: float, z: float, h: float, normal: Vector3) -> Color:
	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var rock_w := _smoothstep(0.14, 0.36, slope)

	var sand_w := 0.0
	if z > 144.0 or h < 0.6:
		sand_w = maxf(_smoothstep(148.0, 174.0, z), 1.0 - _smoothstep(-0.6, 0.8, h))
		if z < 130.0:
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
