class_name WorldChunk
extends Node3D
## One 120m x 120m streamable open-world chunk at grid coordinate (cx, cz)
## across the Stage 2.1 expanded 11x11 (1,320m x 1,320m = 1.742 km^2) MILESTONE 87 world.
## Inherits global time-of-day & weather automatically via shared MaterialLibrary.

var coord: Vector2i = Vector2i.ZERO
var region_type: String = "countryside"
var terrain_chunk: TerrainChunk
var exclusion_rects: Array[Rect2] = []

func build_chunk(c: Vector2i, veg_density: float = 1.0, veg_vis_dist: float = 210.0) -> void:
	coord = c
	name = "Chunk_%d_%d" % [c.x, c.y]
	var center_x := float(c.x) * TerrainSampler.CHUNK_SIZE
	var center_z := float(c.y) * TerrainSampler.CHUNK_SIZE
	region_type = TerrainSampler.get_region(center_x, center_z)

	# 1. Real 3D Terrain mesh + exact collision
	terrain_chunk = TerrainChunk.new()
	terrain_chunk.build(c)
	add_child(terrain_chunk)

	# Chunk (0, 0) is the preserved Stage 1 Simpang 87 Core (built persistently by WorldBuilder)
	if c == Vector2i(0, 0):
		return

	# 2. Connected Highways, Arterials, Bridges, Roundabouts & Street Props
	_build_chunk_roads(c)

	# 3. Region-specific Buildings, 18 Major Landmarks & Environmental Storytelling
	_build_chunk_structures(c)

	# 4. MultiMesh Vegetation & Coastal/Mountain Rocks
	VegetationScatter.scatter_for_chunk(self, c, exclusion_rects, veg_density, veg_vis_dist)

func _reserve(cx: float, cz: float, hw: float, hd: float) -> void:
	exclusion_rects.append(Rect2(cx - hw, cz - hd, hw * 2.0, hd * 2.0))

func _add_urban_pad(cx: float, cz: float, w: float, d: float, is_industrial: bool = false) -> void:
	var y := TerrainSampler.get_height(cx, cz) + 0.04
	var mat := MaterialLibrary.get_pbr("concrete_worn" if is_industrial else "sidewalk", Vector3(0.24, 0.24, 0.24),
		Color(0.68, 0.67, 0.65) if is_industrial else Color(0.80, 0.78, 0.75), 0.88)
	BuildingFactory._add_box(self, Vector3(w, 0.10, d), Vector3(cx, y, cz), mat, false)

func _build_chunk_roads(c: Vector2i) -> void:
	var half := TerrainSampler.CHUNK_SIZE * 0.5
	var min_x := float(c.x) * TerrainSampler.CHUNK_SIZE - half
	var max_x := min_x + TerrainSampler.CHUNK_SIZE
	var min_z := float(c.y) * TerrainSampler.CHUNK_SIZE - half
	var max_z := min_z + TerrainSampler.CHUNK_SIZE

	# 1. Main N-S Avenue (x = 0, z in [-520, 148])
	if c.x == 0 and c.y in [-4, -3, -2, -1, 1]:
		var z0 := maxf(min_z, -520.0)
		var z1 := minf(max_z, 148.0)
		if z1 > z0 + 4.0:
			var urban := (c.y in [-3, -2, -1])
			RoadNetwork.build_road_strip(self, Vector3(0.0, 0.0, z0), Vector3(0.0, 0.0, z1), 12.0, false, urban, 12)
			if urban:
				for lz in [min_z + 24.0, min_z + 64.0, min_z + 100.0]:
					RoadNetwork.add_streetlamp(self, Vector3(-7.6, TerrainSampler.get_height(-7.6, lz), lz), 90.0)
					RoadNetwork.add_streetlamp(self, Vector3(7.6, TerrainSampler.get_height(7.6, lz), lz), -90.0)
			if c.y == -1:
				RoadNetwork.add_traffic_light(self, Vector3(-7.5, 0.0, -136.0), 90.0)
				RoadNetwork.add_traffic_light(self, Vector3(7.5, 0.0, -152.0), -90.0)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -136.5), 0.0, 10.5)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -151.5), 0.0, 10.5)
				RoadNetwork.add_bus_shelter(self, Vector3(9.8, 0.12, -108.0), -90.0)
			elif c.y == -2:
				RoadNetwork.add_roundabout(self, Vector3(0.0, 0.0, -264.0), 12.0)
				RoadNetwork.add_bus_shelter(self, Vector3(-9.8, 0.12, -214.0), 90.0)
			elif c.y == -3:
				RoadNetwork.add_traffic_light(self, Vector3(-7.5, 0.0, -388.0), 90.0)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -388.5), 0.0, 10.5)
				RoadNetwork.add_bus_shelter(self, Vector3(9.8, 0.12, -338.0), -90.0)

	# 2. Main E-W Avenue (z = 0, x in [-520, 520]) + River Bridge at Sungai Selatan (c == (3,0))
	if c.y == 0 and c.x in [-4, -3, -2, -1, 1, 2, 3, 4]:
		var x0 := maxf(min_x, -520.0)
		var x1 := minf(max_x, 520.0)
		if c.x == 3:
			# Split road cleanly around River Bridge at x = 312
			var rx := TerrainSampler.get_river_center_x(0.0)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 0.0), Vector3(rx - 19.0, 0.0, 0.0), 10.0, false, false, 6)
			RoadNetwork.build_road_strip(self, Vector3(rx + 19.0, 0.0, 0.0), Vector3(x1, 0.0, 0.0), 9.0, true, false, 6)
			RoadNetwork.build_bridge(self, Vector3(rx, 0.55, 0.0), 42.0, 11.0, 0.0)
			_reserve(rx, 0.0, 24.0, 12.0)
		elif x1 > x0 + 4.0:
			var is_dirt := (c.x == 4)
			var urban := (c.x in [-2, -1, 1, 2])
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 0.0), Vector3(x1, 0.0, 0.0), 10.5 if not is_dirt else 8.0, is_dirt, urban, 12)
			if urban:
				for lx in [min_x + 28.0, min_x + 88.0]:
					RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, -7.2), -7.2), 0.0)
			if c.x == -2:
				RoadNetwork.add_roundabout(self, Vector3(-264.0, TerrainSampler.get_height(-264.0, 0.0), 0.0), 10.5)
				RoadNetwork.add_road_sign(self, Vector3(-250.0, TerrainSampler.get_height(-250.0, -7.8), -7.8), 0.0)

	# 3. Full-Length Coastal Highway (z = 144, x in [-560, 560]) + Coastal River Bridge at (3,1)
	if c.y == 1 and c.x in [-5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5]:
		var x0 := maxf(min_x, -560.0)
		var x1 := minf(max_x, 560.0)
		if c.x == 3:
			var rx := TerrainSampler.get_river_center_x(144.0)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 144.0), Vector3(rx - 19.0, 0.0, 144.0), 10.0, false, false, 6)
			RoadNetwork.build_road_strip(self, Vector3(rx + 19.0, 0.0, 144.0), Vector3(x1, 0.0, 144.0), 10.0, false, false, 6)
			RoadNetwork.build_bridge(self, Vector3(rx, 0.55, 144.0), 42.0, 11.0, 0.0)
			_reserve(rx, 144.0, 24.0, 12.0)
		elif x1 > x0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 144.0), Vector3(x1, 0.0, 144.0), 10.0, false, c.x in [-2, -1, 0, 1, 2], 12)
			for lx in [min_x + 28.0, min_x + 88.0]:
				RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, 137.0), 137.0), 0.0)

	# 4. Mid-North Crosstown Arterial (z = -144, x in [-520, 520])
	if c.y == -1 and c.x in [-4, -3, -2, -1, 0, 1, 2, 3, 4]:
		var x0 := maxf(min_x, -520.0)
		var x1 := minf(max_x, 520.0)
		if c.x == 3:
			var rx := TerrainSampler.get_river_center_x(-144.0)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -144.0), Vector3(rx - 19.0, 0.0, -144.0), 8.5, true, false, 6)
			RoadNetwork.build_road_strip(self, Vector3(rx + 19.0, 0.0, -144.0), Vector3(x1, 0.0, -144.0), 8.5, true, false, 6)
			RoadNetwork.build_bridge(self, Vector3(rx, 0.55, -144.0), 42.0, 10.0, 0.0)
			_reserve(rx, -144.0, 24.0, 12.0)
		elif x1 > x0 + 4.0:
			var is_dirt := (c.x >= 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -144.0), Vector3(x1, 0.0, -144.0), 9.5 if not is_dirt else 8.0, is_dirt, c.x in [-2, -1, 0], 12)
			if c.x == 2:
				RoadNetwork.add_roundabout(self, Vector3(264.0, TerrainSampler.get_height(264.0, -144.0), -144.0), 10.0)

	# 5. Outer North Beltway (z = -264, x in [-400, 480])
	if c.y == -2 and c.x in [-3, -2, -1, 0, 1, 2, 3, 4]:
		var x0 := maxf(min_x, -400.0)
		var x1 := minf(max_x, 480.0)
		if c.x == 3:
			var rx := TerrainSampler.get_river_center_x(-264.0)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -264.0), Vector3(rx - 19.0, 0.0, -264.0), 8.5, true, false, 6)
			RoadNetwork.build_road_strip(self, Vector3(rx + 19.0, 0.0, -264.0), Vector3(x1, 0.0, -264.0), 8.5, true, false, 6)
			RoadNetwork.build_bridge(self, Vector3(rx, 0.55, -264.0), 42.0, 10.0, 0.0)
			_reserve(rx, -264.0, 24.0, 12.0)
		elif x1 > x0 + 4.0:
			var is_dirt := (c.x >= 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -264.0), Vector3(x1, 0.0, -264.0), 9.5 if not is_dirt else 8.0, is_dirt, c.x == 0, 12)

	# 6. Far North Mountain & Countryside Highway (z = -396, x in [-410, 480])
	if c.y == -3 and c.x in [-3, -2, -1, 0, 1, 2, 3, 4]:
		var x0 := maxf(min_x, -410.0)
		var x1 := minf(max_x, 480.0)
		if x1 > x0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -396.0), Vector3(x1, 0.0, -396.0), 9.5, c.x >= 2, c.x == 0, 12)

	# 7. N-S Arterials: West (-132), Suburbs/Lighthouse (-264), Mountain Highway (-396), East (+132), Outer East (+264), Rural/Cliff (+396)
	var ns_specs := [
		[-1, -132.0, -396.0, 144.0, 8.5, false],
		[-2, -264.0, -396.0, 195.0, 8.5, false],
		[-3, -396.0, -485.0, 144.0, 8.5, false],
		[1,   132.0, -396.0, 144.0, 10.0, false],
		[2,   264.0, -396.0, 144.0, 9.0, false],
		[3,   396.0, -396.0, 198.0, 8.5, true],
	]
	for spec in ns_specs:
		if c.x == int(spec[0]):
			var rx_road: float = float(spec[1])
			var z0 := maxf(min_z, float(spec[2]))
			var z1 := minf(max_z, float(spec[3]))
			if z1 > z0 + 4.0:
				var is_dirt: bool = bool(spec[5]) or (c.x in [1, 2] and c.y <= -1) or (c.x == -3 and c.y <= -3)
				var urban := (c.x in [-2, -1] and c.y in [-1, 0])
				RoadNetwork.build_road_strip(self, Vector3(rx_road, 0.0, z0), Vector3(rx_road, 0.0, z1), float(spec[4]), is_dirt, urban, 12)

func _build_chunk_structures(c: Vector2i) -> void:
	# ========================================================================
	# A. CENTRAL CITY — Downtown (0,-1), Financial (0,-2), Civic & Mall (0,-3)
	# ========================================================================
	if c == Vector2i(0, -1):
		_add_urban_pad(-32.0, -112.0, 34.0, 62.0, false)
		_add_urban_pad(34.0, -112.0, 34.0, 62.0, false)
		for t in [
			[Vector2(-32.0, -102.0), 18.0, 16.0, 8, 90.0, Color(0.84, 0.85, 0.88), Color(0.20, 0.64, 0.92)],
			[Vector2(34.0, -104.0), 20.0, 17.0, 10, -90.0, Color(0.78, 0.80, 0.84), Color(0.95, 0.68, 0.18)],
			[Vector2(-34.0, -166.0), 17.0, 15.0, 7, 0.0, Color(0.86, 0.82, 0.76), Color(0.28, 0.82, 0.56)],
			[Vector2(34.0, -166.0), 19.0, 16.0, 9, 180.0, Color(0.76, 0.82, 0.86), Color(0.92, 0.28, 0.26)],
		]:
			var p2: Vector2 = t[0]
			BuildingFactory.build_downtown_tower(self, Vector3(p2.x, 0.0, p2.y), t[1], t[2], t[3], t[4], t[5], t[6])
			_reserve(p2.x, p2.y, float(t[1]) * 0.65 + 4.0, float(t[2]) * 0.65 + 4.0)
		BuildingFactory.build_gas_station(self, Vector3(-30.0, 0.0, -128.0), 90.0)
		_reserve(-30.0, -128.0, 13.0, 11.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, 0.0, -128.0), 16.0, 11.0, 4, -90.0, Color(0.88, 0.84, 0.76))
		_reserve(32.0, -128.0, 11.0, 9.0)
		return

	if c == Vector2i(0, -2):
		_add_urban_pad(-32.0, -220.0, 34.0, 62.0, false)
		_add_urban_pad(32.0, -220.0, 34.0, 62.0, false)
		# Tallest Landmark Office Tower (Menara 87 — 14 floors!)
		BuildingFactory.build_downtown_tower(self, Vector3(-32.0, 0.0, -206.0), 21.0, 18.0, 14, 90.0, Color(0.78, 0.83, 0.88), Color(0.96, 0.52, 0.16))
		_reserve(-32.0, -206.0, 16.0, 14.0)
		BuildingFactory.build_parking_garage(self, Vector3(32.0, 0.0, -206.0), -90.0)
		_reserve(32.0, -206.0, 15.0, 12.0)
		BuildingFactory.build_commercial_plaza(self, Vector3(-30.0, 0.0, -238.0), 90.0, Color(0.86, 0.26, 0.22))
		_reserve(-30.0, -238.0, 12.0, 11.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, 0.0, -238.0), 18.0, 12.0, 5, -90.0, Color(0.86, 0.88, 0.90))
		_reserve(32.0, -238.0, 13.0, 10.0)
		return

	if c == Vector2i(0, -3):
		# NEW CIVIC & SHOPPING CENTER: City Hall (Balai Kota 87), Shopping Complex (Mall Selatan 87) & Public Plaza!
		_add_urban_pad(-34.0, -342.0, 44.0, 68.0, false)
		_add_urban_pad(34.0, -342.0, 44.0, 68.0, false)
		BuildingFactory.build_city_hall(self, Vector3(-34.0, 0.0, -336.0), 90.0)
		_reserve(-34.0, -336.0, 22.0, 22.0)
		BuildingFactory.build_shopping_complex(self, Vector3(34.0, 0.0, -336.0), -90.0)
		_reserve(34.0, -336.0, 22.0, 22.0)
		# Public Plaza (Alun-Alun Kota) & north office tower
		BuildingFactory.build_neighborhood_park(self, Vector3(-32.0, 0.0, -372.0))
		_reserve(-32.0, -372.0, 14.0, 14.0)
		BuildingFactory.build_downtown_tower(self, Vector3(32.0, 0.0, -372.0), 18.0, 16.0, 9, -90.0, Color(0.84, 0.82, 0.78), Color(0.22, 0.76, 0.64))
		_reserve(32.0, -372.0, 14.0, 13.0)
		return

	# ========================================================================
	# B. RESIDENTIAL DISTRICTS — Bukit Permai, West Suburbs, School & Market
	# ========================================================================
	if c == Vector2i(-1, 0):
		for h in [
			[Vector2(-96.0, -24.0), 0.0, Color(0.92, 0.88, 0.78), 0],
			[Vector2(-96.0, 26.0), 180.0, Color(0.84, 0.90, 0.82), 1],
			[Vector2(-156.0, -24.0), 90.0, Color(0.92, 0.82, 0.76), 2],
			[Vector2(-156.0, 26.0), 90.0, Color(0.86, 0.88, 0.92), 0],
			[Vector2(-100.0, -48.0), 180.0, Color(0.90, 0.86, 0.74), 1],
		]:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		BuildingFactory.build_apartment_block(self, Vector3(-156.0, TerrainSampler.get_height(-156.0, 48.0), 48.0), 15.0, 10.0, 3, 90.0, Color(0.86, 0.82, 0.76))
		_reserve(-156.0, 48.0, 10.0, 8.0)
		return

	if c == Vector2i(-1, -1):
		for h in [
			[Vector2(-96.0, -96.0), 0.0, Color(0.92, 0.86, 0.76), 2],
			[Vector2(-96.0, -122.0), 180.0, Color(0.82, 0.88, 0.84), 0],
			[Vector2(-156.0, -124.0), 90.0, Color(0.88, 0.88, 0.82), 0],
			[Vector2(-98.0, -166.0), 0.0, Color(0.86, 0.84, 0.90), 1],
		]:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		BuildingFactory.build_neighborhood_park(self, Vector3(-158.0, TerrainSampler.get_height(-158.0, -96.0), -96.0))
		_reserve(-158.0, -96.0, 13.0, 13.0)
		return

	if c == Vector2i(-2, 0):
		for h in [
			[Vector2(-214.0, -26.0), 0.0, Color(0.90, 0.86, 0.78), 1],
			[Vector2(-214.0, 26.0), 180.0, Color(0.84, 0.88, 0.82), 2],
			[Vector2(-238.0, -48.0), 90.0, Color(0.92, 0.84, 0.76), 0],
			[Vector2(-238.0, 48.0), 90.0, Color(0.88, 0.86, 0.80), 1],
		]:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		BuildingFactory.build_commercial_plaza(self, Vector3(-206.0, TerrainSampler.get_height(-206.0, 50.0), 50.0), 180.0, Color(0.22, 0.64, 0.42))
		_reserve(-206.0, 50.0, 12.0, 10.0)
		return

	if c == Vector2i(-2, -1):
		for h in [
			[Vector2(-212.0, -104.0), 0.0, Color(0.92, 0.88, 0.80), 0],
			[Vector2(-212.0, -166.0), 180.0, Color(0.86, 0.84, 0.88), 2],
		]:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		return

	if c == Vector2i(-3, 0):
		# NEW OUTER RESIDENTIAL SUBURB + SCHOOL CAMPUS (SMA Harapan 87)!
		var sy := TerrainSampler.get_height(-336.0, -28.0)
		BuildingFactory.build_school_campus(self, Vector3(-336.0, sy, -28.0), 0.0)
		_reserve(-336.0, -28.0, 20.0, 18.0)
		for h in [
			[Vector2(-334.0, 28.0), 180.0, Color(0.90, 0.85, 0.76), 2],
			[Vector2(-362.0, 28.0), 180.0, Color(0.84, 0.90, 0.84), 0],
		]:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		return

	if c == Vector2i(-3, -1):
		# LOCAL MARKET (Pasar Rakyat Barat) + Residential Apartments
		BuildingFactory.build_market_hall(self, Vector3(-332.0, TerrainSampler.get_height(-332.0, -112.0), -112.0), 0.0)
		_reserve(-332.0, -112.0, 14.0, 10.0)
		BuildingFactory.build_apartment_block(self, Vector3(-332.0, TerrainSampler.get_height(-332.0, -168.0), -168.0), 16.0, 11.0, 4, 180.0, Color(0.88, 0.84, 0.78))
		_reserve(-332.0, -168.0, 11.0, 9.0)
		return

	# ========================================================================
	# C. INDUSTRIAL DISTRICTS — Kawasan Industri Selatan & Pelabuhan Timur
	# ========================================================================
	if c == Vector2i(1, 0):
		_add_urban_pad(102.0, 0.0, 40.0, 96.0, true)
		_add_urban_pad(160.0, 0.0, 36.0, 96.0, true)
		for w in [
			[Vector2(98.0, -28.0), 22.0, 16.0, 0.0, false],
			[Vector2(98.0, 30.0), 22.0, 16.0, 180.0, true],
			[Vector2(160.0, -28.0), 20.0, 15.0, -90.0, true],
			[Vector2(160.0, 30.0), 20.0, 15.0, -90.0, false],
		]:
			var p2: Vector2 = w[0]
			BuildingFactory.build_warehouse(self, Vector3(p2.x, 0.0, p2.y), w[1], w[2], w[3], w[4])
			_reserve(p2.x, p2.y, float(w[1]) * 0.65 + 4.0, float(w[2]) * 0.65 + 4.0)
		_add_shipping_containers(Vector3(106.0, 0.0, 48.0))
		_reserve(106.0, 48.0, 9.0, 6.0)
		return

	if c == Vector2i(1, 1):
		_add_urban_pad(128.0, 104.0, 86.0, 42.0, true)
		BuildingFactory.build_warehouse(self, Vector3(98.0, 0.0, 98.0), 24.0, 16.0, 0.0, false)
		_reserve(98.0, 98.0, 16.0, 12.0)
		BuildingFactory.build_warehouse(self, Vector3(158.0, 0.0, 100.0), 20.0, 15.0, -90.0, true)
		_reserve(158.0, 100.0, 14.0, 12.0)
		_add_shipping_containers(Vector3(100.0, 0.0, 124.0))
		_reserve(100.0, 124.0, 9.0, 6.0)
		return

	if c == Vector2i(2, 0):
		_add_urban_pad(222.0, 18.0, 48.0, 72.0, true)
		BuildingFactory.build_industrial_silos(self, Vector3(222.0, 0.0, -28.0), 0.0)
		_reserve(222.0, -28.0, 12.0, 9.0)
		BuildingFactory.build_warehouse(self, Vector3(222.0, 0.0, 28.0), 24.0, 16.0, 180.0, true)
		_reserve(222.0, 28.0, 16.0, 12.0)
		_add_shipping_containers(Vector3(236.0, 0.0, 48.0))
		_reserve(236.0, 48.0, 9.0, 6.0)
		return

	if c == Vector2i(2, 1):
		_add_urban_pad(220.0, 104.0, 48.0, 42.0, true)
		BuildingFactory.build_warehouse(self, Vector3(220.0, 0.0, 102.0), 22.0, 16.0, 0.0, false)
		_reserve(220.0, 102.0, 15.0, 12.0)
		BuildingFactory.build_gas_station(self, Vector3(244.0, 0.0, 124.0), 0.0)
		_reserve(244.0, 124.0, 12.0, 10.0)
		return

	# ========================================================================
	# D. COASTAL EXPANSION — 1,320m Pantai Selatan, Lighthouse, 3 Piers & Cliff Overlook
	# ========================================================================
	if c == Vector2i(0, 1):
		for sx in [-34.0, 28.0]:
			BuildingFactory.build_coastal_shack(self, Vector3(float(sx), TerrainSampler.get_height(float(sx), 166.0), 166.0), 0.0)
			_reserve(float(sx), 166.0, 6.0, 6.0)
		BuildingFactory.build_apartment_block(self, Vector3(-32.0, TerrainSampler.get_height(-32.0, 108.0), 108.0), 16.0, 11.0, 3, 0.0, Color(0.94, 0.90, 0.82))
		_reserve(-32.0, 108.0, 11.0, 8.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, TerrainSampler.get_height(32.0, 108.0), 108.0), 16.0, 11.0, 4, 0.0, Color(0.84, 0.90, 0.92))
		_reserve(32.0, 108.0, 11.0, 8.0)
		return

	if c == Vector2i(0, 2):
		_build_coastal_pier(Vector3(-12.0, TerrainSampler.SEA_LEVEL + 1.35, 194.0))
		_reserve(-12.0, 206.0, 6.0, 20.0)
		return

	if c == Vector2i(-1, 1):
		BuildingFactory.build_coastal_shack(self, Vector3(-104.0, TerrainSampler.get_height(-104.0, 166.0), 166.0), 15.0)
		_reserve(-104.0, 166.0, 6.0, 6.0)
		return

	if c == Vector2i(-2, 2):
		BuildingFactory.build_coastal_lighthouse(self, Vector3(-258.0, TerrainSampler.get_height(-258.0, 204.0), 204.0))
		_reserve(-258.0, 204.0, 14.0, 14.0)
		return

	if c == Vector2i(-3, 2):
		# Third western fishing dock & seaside warung
		_build_coastal_pier(Vector3(-378.0, TerrainSampler.SEA_LEVEL + 1.35, 194.0))
		_reserve(-378.0, 206.0, 6.0, 20.0)
		BuildingFactory.build_coastal_shack(self, Vector3(-354.0, TerrainSampler.get_height(-354.0, 184.0), 184.0), 20.0)
		_reserve(-354.0, 184.0, 6.0, 6.0)
		return

	if c == Vector2i(2, 2):
		_build_coastal_pier(Vector3(212.0, TerrainSampler.SEA_LEVEL + 1.35, 192.0))
		_reserve(212.0, 204.0, 6.0, 20.0)
		BuildingFactory.build_coastal_shack(self, Vector3(236.0, TerrainSampler.get_height(236.0, 186.0), 186.0), -20.0)
		_reserve(236.0, 186.0, 6.0, 6.0)
		return

	if c == Vector2i(3, 2):
		# COASTAL OBSERVATION POINT (Gardu Pandang Tebing) atop the Eastern Cliff!
		var cy := TerrainSampler.get_height(390.0, 204.0)
		BuildingFactory.build_observation_viewpoint(self, Vector3(390.0, cy, 204.0), 0.0)
		_reserve(390.0, 204.0, 10.0, 10.0)
		return

	# ========================================================================
	# E. COUNTRYSIDE — Farms, Agricultural Fields, Village Center & Rural Market
	# ========================================================================
	if c == Vector2i(1, -1):
		BuildingFactory.build_farm_barn(self, Vector3(102.0, TerrainSampler.get_height(102.0, -108.0), -108.0), 20.0)
		_reserve(102.0, -108.0, 10.0, 11.0)
		BuildingFactory.build_agricultural_field(self, Vector3(156.0, TerrainSampler.get_height(156.0, -96.0), -96.0), 0.0)
		_reserve(156.0, -96.0, 15.0, 12.0)
		return

	if c == Vector2i(1, -2):
		BuildingFactory.build_farm_barn(self, Vector3(104.0, TerrainSampler.get_height(104.0, -224.0), -224.0), -15.0)
		_reserve(104.0, -224.0, 10.0, 11.0)
		BuildingFactory.build_industrial_silos(self, Vector3(156.0, TerrainSampler.get_height(156.0, -230.0), -230.0), 90.0)
		_reserve(156.0, -230.0, 10.0, 12.0)
		return

	if c == Vector2i(2, -1):
		BuildingFactory.build_farm_barn(self, Vector3(216.0, TerrainSampler.get_height(216.0, -112.0), -112.0), -35.0)
		_reserve(216.0, -112.0, 10.0, 11.0)
		BuildingFactory.build_suburban_house(self, Vector3(244.0, TerrainSampler.get_height(244.0, -166.0), -166.0), 180.0, Color(0.90, 0.86, 0.76), 1)
		_reserve(244.0, -166.0, 10.0, 10.0)
		return

	if c == Vector2i(3, 0):
		# Farm Complex + Agricultural Fields east of Sungai Selatan
		BuildingFactory.build_farm_barn(self, Vector3(368.0, TerrainSampler.get_height(368.0, -34.0), -34.0), 45.0)
		_reserve(368.0, -34.0, 10.0, 11.0)
		BuildingFactory.build_agricultural_field(self, Vector3(368.0, TerrainSampler.get_height(368.0, 32.0), 32.0), 0.0)
		_reserve(368.0, 32.0, 15.0, 12.0)
		return

	if c == Vector2i(3, -1):
		# VILLAGE CENTER (Desa Lembah) — Village houses & Community Pavilion!
		BuildingFactory.build_neighborhood_park(self, Vector3(372.0, TerrainSampler.get_height(372.0, -112.0), -112.0))
		_reserve(372.0, -112.0, 14.0, 14.0)
		BuildingFactory.build_suburban_house(self, Vector3(372.0, TerrainSampler.get_height(372.0, -168.0), -168.0), 0.0, Color(0.92, 0.88, 0.78), 0)
		_reserve(372.0, -168.0, 11.0, 10.0)
		return

	if c == Vector2i(4, -1):
		# RURAL MARKET (Pasar Desa) & Far East Rural Houses
		BuildingFactory.build_market_hall(self, Vector3(458.0, TerrainSampler.get_height(458.0, -116.0), -116.0), 0.0)
		_reserve(458.0, -116.0, 14.0, 10.0)
		BuildingFactory.build_agricultural_field(self, Vector3(482.0, TerrainSampler.get_height(482.0, -168.0), -168.0), 90.0)
		_reserve(482.0, -168.0, 12.0, 15.0)
		return

	# ========================================================================
	# F. FOREST & MOUNTAIN REGION — Mountain Viewpoint, Forest Clearing & Relay Facility
	# ========================================================================
	if c == Vector2i(-3, -3):
		# MOUNTAIN VIEWPOINT (Puncak Pandang 87) overlooking the city & coast!
		var vy := TerrainSampler.get_height(-374.0, -340.0)
		BuildingFactory.build_observation_viewpoint(self, Vector3(-374.0, vy, -340.0), 35.0)
		_reserve(-374.0, -340.0, 12.0, 12.0)
		return

	if c == Vector2i(-4, -1):
		# FOREST CLEARING (Lembah Pinus) — Timber cabin & sunlit glade surrounded by pines!
		BuildingFactory.build_coastal_shack(self, Vector3(-466.0, TerrainSampler.get_height(-466.0, -118.0), -118.0), 40.0)
		_reserve(-466.0, -118.0, 22.0, 22.0) # Keeps clearing open amidst dense forest
		return

	if c == Vector2i(-3, -4):
		# SMALL MOUNTAIN FACILITY (Stasiun Relay Gunung) — Radio tower, dish & helipad!
		var fy := TerrainSampler.get_height(-378.0, -468.0)
		BuildingFactory.build_mountain_facility(self, Vector3(-378.0, fy, -468.0), 25.0)
		_reserve(-378.0, -468.0, 18.0, 16.0)
		return

func _add_shipping_containers(pos: Vector3) -> void:
	var colors := [Color(0.76, 0.24, 0.18), Color(0.18, 0.42, 0.68), Color(0.22, 0.56, 0.34)]
	for i in range(3):
		var mat := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.4, 0.4, 0.4), colors[i], 0.62, 0.38)
		var offset := Vector3(float(i % 2) * 3.2, 1.35 if i < 2 else 3.95, 0.0)
		BuildingFactory._add_box(self, Vector3(2.5, 2.6, 6.2), pos + offset, mat, true, 0.0)

func _build_coastal_pier(start_pos: Vector3) -> void:
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.35, 0.35, 0.35), Color(0.60, 0.48, 0.34), 0.88)
	var post_mat := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.42, 0.34, 0.26), 0.92)
	var length := 34.0
	BuildingFactory._add_box(self, Vector3(4.6, 0.26, length), start_pos + Vector3(0.0, 0.0, length * 0.5), wood, true)
	for z_off in range(2, 34, 6):
		for sx in [-2.0, 2.0]:
			BuildingFactory._add_cyl(self, 0.16, 0.18, 5.2, start_pos + Vector3(float(sx), -2.4, float(z_off)), post_mat, false, 8)
			BuildingFactory._add_cyl(self, 0.14, 0.14, 0.95, start_pos + Vector3(float(sx), 0.55, float(z_off)), post_mat, true, 8)
	RoadNetwork.add_streetlamp(self, start_pos + Vector3(1.8, 0.12, length - 1.5), -90.0)
