class_name TerrainSampler
extends RefCounted
## Deterministic analytical 3D terrain heightmap, biome/region classifier,
## and road/pad flattening mask for MILESTONE 87 (Stage 2 Open World).
##
## World coordinate system (metric, 1 unit = 1 meter):
## - Playable landmass: X in [-300, +300], Z in [-300, +300] (5x5 chunks of 120m)
## - Ocean water level: Y = SEA_LEVEL (-1.6m)
## - Central Core (Simpang 87 Stage 1): |X| <= 74, |Z| <= 74 -> flat Y = 0.0m
## - Central City Downtown Expansion: X in [-60, 60], Z in [-180, -60] -> flat Y = 0.0m
## - Residential District (Bukit Permai): X in [-180, -60], Z in [-180, 60] -> gentle rolling 0..5m
## - Industrial District (Kawasan Industri): X in [60, 180], Z in [-60, 155] -> flat terraces 0..1.5m
## - Countryside (Lembah Hijau): X in [60, 300], Z in [-300, -60] & X in [180, 300], Z in [-60, 140] -> rolling hills 2..18m
## - Coastal Region (Pantai Selatan): Z > 140 -> slopes down to sandy beach (0..-1.6m) & seabed (-5.5m)
## - Forest & Hills (Hutan Bukit Selatan): X < -165 or (X < -60 and Z < -165) -> hills 4..30m

const WORLD_HALF_SIZE := 300.0
const CHUNK_SIZE := 120.0
const CHUNK_MIN := -2
const CHUNK_MAX := 2
const SEA_LEVEL := -1.6

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if x < edge0 else 1.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _fbm(x: float, z: float) -> float:
	# Smooth deterministic multi-octave waves (fast on Android & identical everywhere)
	var n1 := sin(x * 0.017 + 0.4) * cos(z * 0.015 - 0.7)
	var n2 := sin(x * 0.036 - z * 0.028 + 1.3) * 0.48
	var n3 := cos(x * 0.072 + z * 0.061 - 0.5) * 0.22
	var n4 := sin(x * 0.13 - z * 0.11 + 2.1) * 0.09
	return (n1 + n2 + n3 + n4) / 1.79

static func get_raw_height(x: float, z: float) -> float:
	var n := _fbm(x, z)
	var h := 0.0

	# 1. Coastal slope to the South (Z > 152 slopes into sandy beach & seabed)
	if z > 148.0:
		var coast_curve := sin(x * 0.018) * 14.0 + cos(x * 0.041) * 6.0
		var z_eff := z + coast_curve
		if z_eff > 154.0:
			var t_beach := _smoothstep(154.0, 222.0, z_eff)
			var t_deep := _smoothstep(210.0, 295.0, z_eff)
			# Small rocky headlands on far West & East coasts
			var headland := 0.0
			if absf(x) > 195.0 and z_eff < 245.0:
				headland = _smoothstep(195.0, 255.0, absf(x)) * (1.0 - _smoothstep(205.0, 250.0, z_eff)) * (4.5 + n * 2.5)
			return lerpf(0.2, -2.6, t_beach) - t_deep * 3.8 + headland + n * 0.35

	# 2. Flat urban basins: Central City Core + Downtown North + Industrial SE
	var in_core := maxf(absf(x) - 74.0, absf(z) - 74.0)
	var core_mask := _smoothstep(0.0, 22.0, in_core)

	# Downtown North basin: X in [-66, 66], Z in [-186, -60]
	var in_downtown := maxf(absf(x) - 66.0, maxf(-186.0 - z, z + 60.0))
	var downtown_mask := _smoothstep(0.0, 22.0, in_downtown)

	# Industrial SE basin: X in [62, 184], Z in [-64, 146]
	var in_ind := maxf(maxf(62.0 - x, x - 184.0), maxf(-64.0 - z, z - 146.0))
	var ind_mask := _smoothstep(0.0, 22.0, in_ind)

	var urban_flat_factor := minf(core_mask, minf(downtown_mask, ind_mask))

	# 3. Gentle Residential terrace in NW/W (X in [-180, -64], Z in [-165, 65])
	var res_hill := (n * 0.5 + 0.5) * 4.2

	# 4. Countryside rolling hills in NE & East (X > 65 & Z < -65, or X > 180)
	var country_w := _smoothstep(62.0, 115.0, x) * _smoothstep(-58.0, -108.0, z)
	country_w = maxf(country_w, _smoothstep(182.0, 225.0, x) * (1.0 - _smoothstep(125.0, 165.0, z)))
	var country_h := (n * 0.5 + 0.5) * 14.0 + maxf(0.0, sin(x * 0.025) * cos(z * 0.022)) * 5.0

	# 5. Forest & Highlands in West & North-West (X < -165 or Z < -185)
	var forest_w := _smoothstep(-162.0, -210.0, x) * (1.0 - _smoothstep(115.0, 165.0, z))
	var north_ridge_w := _smoothstep(-188.0, -245.0, z)
	var highland_w := maxf(forest_w, north_ridge_w)
	var highland_h := (n * 0.5 + 0.5) * 24.0 + 6.0 * _smoothstep(-215.0, -285.0, minf(x, z))

	# Combine natural heights
	h = res_hill * (1.0 - maxf(country_w, highland_w))
	h += country_h * country_w
	h += highland_h * highland_w
	h *= urban_flat_factor

	# Smoothly blend down toward coastal boulevard at Z in [120, 152]
	if z > 118.0:
		var coast_blend := _smoothstep(118.0, 148.0, z)
		h = lerpf(h, 0.2, coast_blend)

	return h

static func get_height(x: float, z: float) -> float:
	var h := get_raw_height(x, z)
	# Smoothly grade major road corridors so roads never sink or float abruptly
	var road_d := _distance_to_primary_road(x, z)
	if road_d < 14.0:
		var t := _smoothstep(5.5, 14.0, road_d)
		var target_h := _get_road_target_height(x, z)
		h = lerpf(target_h, h, t)
	return h

static func _get_road_target_height(x: float, z: float) -> float:
	# Central, Downtown, Industrial, Coastal Boulevard stay smoothly graded
	if absf(x) <= 74.0 and z >= -184.0 and z <= 148.0:
		return 0.0
	if z >= 132.0 and z <= 156.0:
		return 0.2
	if x >= 60.0 and x <= 184.0 and z >= -64.0 and z <= 148.0:
		return 0.0
	# Outer rural/residential/forest roads follow smoothed raw height
	return (get_raw_height(x, z) + get_raw_height(x + 8.0, z) + get_raw_height(x - 8.0, z) + get_raw_height(x, z + 8.0) + get_raw_height(x, z - 8.0)) * 0.2

static func _distance_to_primary_road(x: float, z: float) -> float:
	var d := 999.0
	# Main N-S Avenue (x = 0, z in [-235, 145])
	if z >= -235.0 and z <= 148.0:
		d = minf(d, absf(x))
	# Main E-W Avenue (z = 0, x in [-235, 235])
	if x >= -235.0 and x <= 235.0:
		d = minf(d, absf(z))
	# Inner Stage 1 ring at +/- 64m (x,z in [-68, 68])
	if absf(x) <= 70.0:
		d = minf(d, absf(z + 64.0))
		d = minf(d, absf(z - 64.0))
	if absf(z) <= 70.0:
		d = minf(d, absf(x + 64.0))
		d = minf(d, absf(x - 64.0))
	# Coastal Boulevard (z = 144, x in [-220, 220])
	if x >= -220.0 and x <= 220.0:
		d = minf(d, absf(z - 144.0))
	# Northern Downtown / Residential / Countryside Crosstown (z = -144, x in [-210, 220])
	if x >= -210.0 and x <= 220.0:
		d = minf(d, absf(z + 144.0))
	# West Residential & Forest Connector (x = -132, z in [-180, 144])
	if z >= -180.0 and z <= 144.0:
		d = minf(d, absf(x + 132.0))
	# East Industrial & Countryside Arterial (x = 132, z in [-190, 144])
	if z >= -190.0 and z <= 144.0:
		d = minf(d, absf(x - 132.0))
	return d

static func is_near_road(x: float, z: float, margin: float = 9.0) -> bool:
	return _distance_to_primary_road(x, z) < margin

static func get_normal(x: float, z: float) -> Vector3:
	var eps := 1.0
	var hL := get_height(x - eps, z)
	var hR := get_height(x + eps, z)
	var hD := get_height(x, z - eps)
	var hU := get_height(x, z + eps)
	return Vector3(hL - hR, 2.0 * eps, hD - hU).normalized()

static func get_region(x: float, z: float) -> String:
	if z > 132.0:
		return "coastal"
	if absf(x) <= 68.0 and z >= -184.0 and z <= 68.0:
		return "central_city"
	if x > 68.0 and z >= -64.0 and z <= 132.0 and x <= 192.0:
		return "industrial"
	if x < -68.0 and x >= -184.0 and z >= -172.0 and z <= 68.0:
		return "residential"
	if x < -172.0 or (x < -68.0 and z < -172.0):
		return "forest_hills"
	return "countryside"

static func get_district_name(x: float, z: float) -> String:
	# Preserve exact Stage 1 Simpang 87 Core district names!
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
			return "Pusat Kota — Downtown 87"
		"residential":
			return "Bukit Permai — Residential"
		"industrial":
			return "Kawasan Industri Selatan"
		"coastal":
			return "Pantai Selatan — Coastal"
		"forest_hills":
			return "Hutan & Bukit Selatan"
		_:
			return "Lembah Hijau — Countryside"

static func get_splat_weights(x: float, z: float, h: float, normal: Vector3) -> Color:
	# Returns vertex color weights: R=Grass, G=Dirt/DryGrass, B=Sand, A=Rock
	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var rock_w := _smoothstep(0.14, 0.36, slope)

	# Beach sand in coastal zone or near/below sea level
	var sand_w := 0.0
	if z > 144.0 or h < 0.6:
		sand_w = maxf(_smoothstep(148.0, 174.0, z), 1.0 - _smoothstep(-0.6, 0.8, h))
		if z < 130.0:
			sand_w = 0.0

	# Dirt / dry grass in industrial edges, countryside patches & near dirt roads
	var n := _fbm(x * 1.4, z * 1.4)
	var dirt_w := _smoothstep(0.18, 0.65, n) * 0.55
	var region := get_region(x, z)
	if region == "industrial":
		dirt_w = maxf(dirt_w, 0.65)
	elif region == "countryside":
		dirt_w = maxf(dirt_w, _smoothstep(0.05, 0.5, n) * 0.72)

	var grass_w := maxf(0.05, 1.0 - clampf(sand_w + rock_w * 0.8 + dirt_w * 0.7, 0.0, 0.95))
	var total := grass_w + dirt_w + sand_w + rock_w
	if total <= 0.001:
		return Color(1.0, 0.0, 0.0, 0.0)
	return Color(grass_w / total, dirt_w / total, sand_w / total, rock_w / total)
