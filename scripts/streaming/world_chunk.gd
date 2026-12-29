class_name WorldChunk
extends Node3D
## One 120m x 120m streamable open-world chunk at grid coordinate (cx, cz).
## Builds real 3D terrain, connected roads, region-appropriate buildings/props,
## and MultiMesh vegetation with strict exclusion zones.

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

	# 2. Connected Roads for this chunk
	_build_chunk_roads(c, center_x, center_z)

	# 3. Region-specific Buildings, Landmarks & Urban/Rural Props
	_build_chunk_structures(c, center_x, center_z)

	# 4. MultiMesh Vegetation & Coastal Rocks
	VegetationScatter.scatter_for_chunk(self, c, exclusion_rects, veg_density, veg_vis_dist)

func _reserve(cx: float, cz: float, hw: float, hd: float) -> void:
	exclusion_rects.append(Rect2(cx - hw, cz - hd, hw * 2.0, hd * 2.0))

func _build_chunk_roads(c: Vector2i, _cx: float, _cz: float) -> void:
	var half := TerrainSampler.CHUNK_SIZE * 0.5 # 60m
	var min_x := float(c.x) * TerrainSampler.CHUNK_SIZE - half
	var max_x := min_x + TerrainSampler.CHUNK_SIZE
	var min_z := float(c.y) * TerrainSampler.CHUNK_SIZE - half
	var max_z := min_z + TerrainSampler.CHUNK_SIZE

	# Main N-S Avenue (x = 0) through Downtown (0,-1), North Countryside (0,-2), South Coast (0,1)
	if c.x == 0 and c.y in [-2, -1, 1]:
		var z0 := maxf(min_z, -235.0)
		var z1 := minf(max_z, 148.0)
		if z1 > z0 + 4.0:
			var urban := (c.y == -1)
			RoadNetwork.build_road_strip(self, Vector3(0.0, 0.0, z0), Vector3(0.0, 0.0, z1), 12.0, false, urban, 12)
			if urban:
				for lz in [-165.0, -125.0, -85.0]:
					RoadNetwork.add_streetlamp(self, Vector3(-7.6, TerrainSampler.get_height(-7.6, lz), lz), 90.0)
					RoadNetwork.add_streetlamp(self, Vector3(7.6, TerrainSampler.get_height(7.6, lz), lz), -90.0)
				RoadNetwork.add_traffic_light(self, Vector3(-7.5, TerrainSampler.get_height(-7.5, -136.0), -136.0), 90.0)
				RoadNetwork.add_traffic_light(self, Vector3(7.5, TerrainSampler.get_height(7.5, -152.0), -152.0), -90.0)

	# Main E-W Avenue (z = 0) extending West (Residential/Forest) & East (Industrial/Countryside)
	if c.y == 0 and c.x in [-2, -1, 1, 2]:
		var x0 := maxf(min_x, -235.0)
		var x1 := minf(max_x, 235.0)
		if x1 > x0 + 4.0:
			var is_dirt := (c.x == 2)
			var urban := (c.x == -1 or c.x == 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 0.0), Vector3(x1, 0.0, 0.0), 10.5 if not is_dirt else 8.0, is_dirt, urban, 12)
			if urban:
				for lx in [min_x + 24.0, min_x + 64.0, min_x + 100.0]:
					RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, -7.2), -7.2), 0.0)

	# Coastal Boulevard (z = 144) connecting all Southern coastal chunks
	if c.y == 1 and c.x in [-2, -1, 0, 1, 2]:
		var x0 := maxf(min_x, -220.0)
		var x1 := minf(max_x, 220.0)
		if x1 > x0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 144.0), Vector3(x1, 0.0, 144.0), 10.0, false, c.x in [-1, 0, 1], 12)
			for lx in [min_x + 28.0, min_x + 88.0]:
				RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, 137.0), 137.0), 0.0)

	# Northern Crosstown Arterial (z = -144) connecting Forest -> Residential -> Downtown -> Countryside
	if c.y == -1 and c.x in [-2, -1, 0, 1, 2]:
		var x0 := maxf(min_x, -210.0)
		var x1 := minf(max_x, 220.0)
		if x1 > x0 + 4.0:
			var is_dirt := (c.x >= 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -144.0), Vector3(x1, 0.0, -144.0), 9.5 if not is_dirt else 7.5, is_dirt, c.x in [-1, 0], 12)

	# West Residential / Forest Connector (x = -132)
	if c.x == -1 and c.y in [-1, 0, 1]:
		var z0 := maxf(min_z, -180.0)
		var z1 := minf(max_z, 144.0)
		if z1 > z0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(-132.0, 0.0, z0), Vector3(-132.0, 0.0, z1), 8.5, false, c.y in [-1, 0], 12)

	# East Industrial / Countryside Arterial (x = 132)
	if c.x == 1 and c.y in [-1, 0, 1]:
		var z0 := maxf(min_z, -180.0)
		var z1 := minf(max_z, 144.0)
		if z1 > z0 + 4.0:
			var is_dirt := (c.y == -1)
			RoadNetwork.build_road_strip(self, Vector3(132.0, 0.0, z0), Vector3(132.0, 0.0, z1), 10.0 if not is_dirt else 7.5, is_dirt, false, 12)

func _build_chunk_structures(c: Vector2i, _cx: float, _cz: float) -> void:
	# A. CENTRAL CITY DOWNTOWN EXPANSION (0, -1)
	if c == Vector2i(0, -1):
		var tower_specs := [
			[Vector2(-32.0, -102.0), 18.0, 16.0, 8, 90.0, Color(0.84, 0.85, 0.88), Color(0.20, 0.64, 0.92)],
			[Vector2(34.0, -104.0), 20.0, 17.0, 10, -90.0, Color(0.78, 0.80, 0.84), Color(0.95, 0.68, 0.18)],
			[Vector2(-34.0, -166.0), 17.0, 15.0, 7, 0.0, Color(0.86, 0.82, 0.76), Color(0.28, 0.82, 0.56)],
			[Vector2(34.0, -166.0), 19.0, 16.0, 9, 180.0, Color(0.76, 0.82, 0.86), Color(0.92, 0.28, 0.26)],
		]
		for t in tower_specs:
			var p2: Vector2 = t[0]
			var y := TerrainSampler.get_height(p2.x, p2.y)
			BuildingFactory.build_downtown_tower(self, Vector3(p2.x, y, p2.y), t[1], t[2], t[3], t[4], t[5], t[6])
			_reserve(p2.x, p2.y, float(t[1]) * 0.65 + 4.0, float(t[2]) * 0.65 + 4.0)

		# Corner Gas Station & Urban Apartment
		var gy := TerrainSampler.get_height(-30.0, -128.0)
		BuildingFactory.build_gas_station(self, Vector3(-30.0, gy, -128.0), 90.0)
		_reserve(-30.0, -128.0, 13.0, 11.0)

		var ay := TerrainSampler.get_height(32.0, -128.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, ay, -128.0), 16.0, 11.0, 4, -90.0, Color(0.88, 0.84, 0.76))
		_reserve(32.0, -128.0, 11.0, 9.0)
		return

	# B. RESIDENTIAL DISTRICT — BUKIT PERMAI (-1, 0) & (-1, -1)
	if c == Vector2i(-1, 0):
		var houses := [
			[Vector2(-96.0, -24.0), 0.0, Color(0.92, 0.88, 0.78), 0],
			[Vector2(-96.0, 26.0), 180.0, Color(0.84, 0.90, 0.82), 1],
			[Vector2(-156.0, -24.0), 90.0, Color(0.92, 0.82, 0.76), 2],
			[Vector2(-156.0, 26.0), 90.0, Color(0.86, 0.88, 0.92), 0],
			[Vector2(-100.0, -48.0), 180.0, Color(0.90, 0.86, 0.74), 1],
		]
		for h in houses:
			var p2: Vector2 = h[0]
			var y := TerrainSampler.get_height(p2.x, p2.y)
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, y, p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		var ay := TerrainSampler.get_height(-156.0, 48.0)
		BuildingFactory.build_apartment_block(self, Vector3(-156.0, ay, 48.0), 15.0, 10.0, 3, 90.0, Color(0.86, 0.82, 0.76))
		_reserve(-156.0, 48.0, 10.0, 8.0)
		return

	if c == Vector2i(-1, -1):
		var houses := [
			[Vector2(-96.0, -96.0), 0.0, Color(0.92, 0.86, 0.76), 2],
			[Vector2(-96.0, -122.0), 180.0, Color(0.82, 0.88, 0.84), 0],
			[Vector2(-156.0, -96.0), 90.0, Color(0.90, 0.82, 0.78), 1],
			[Vector2(-156.0, -124.0), 90.0, Color(0.88, 0.88, 0.82), 0],
			[Vector2(-98.0, -166.0), 0.0, Color(0.86, 0.84, 0.90), 1],
		]
		for h in houses:
			var p2: Vector2 = h[0]
			var y := TerrainSampler.get_height(p2.x, p2.y)
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, y, p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		return

	# C. INDUSTRIAL DISTRICT — KAWASAN INDUSTRI SELATAN (1, 0) & (1, 1)
	if c == Vector2i(1, 0):
		var ind_specs := [
			[Vector2(98.0, -28.0), 22.0, 16.0, 0.0, false],
			[Vector2(98.0, 30.0), 22.0, 16.0, 180.0, true],
			[Vector2(160.0, -28.0), 20.0, 15.0, -90.0, true],
			[Vector2(160.0, 30.0), 20.0, 15.0, -90.0, false],
		]
		for w in ind_specs:
			var p2: Vector2 = w[0]
			var y := TerrainSampler.get_height(p2.x, p2.y)
			BuildingFactory.build_warehouse(self, Vector3(p2.x, y, p2.y), w[1], w[2], w[3], w[4])
			_reserve(p2.x, p2.y, float(w[1]) * 0.65 + 4.0, float(w[2]) * 0.65 + 4.0)
		_add_shipping_containers(Vector3(106.0, TerrainSampler.get_height(106.0, 48.0), 48.0))
		_reserve(106.0, 48.0, 9.0, 6.0)
		return

	if c == Vector2i(1, 1):
		var y1 := TerrainSampler.get_height(98.0, 98.0)
		BuildingFactory.build_warehouse(self, Vector3(98.0, y1, 98.0), 24.0, 16.0, 0.0, false)
		_reserve(98.0, 98.0, 16.0, 12.0)
		var y2 := TerrainSampler.get_height(158.0, 100.0)
		BuildingFactory.build_warehouse(self, Vector3(158.0, y2, 100.0), 20.0, 15.0, -90.0, true)
		_reserve(158.0, 100.0, 14.0, 12.0)
		_add_shipping_containers(Vector3(100.0, TerrainSampler.get_height(100.0, 124.0), 124.0))
		_reserve(100.0, 124.0, 9.0, 6.0)
		return

	# D. COASTAL REGION — PANTAI SELATAN (0, 1) & (-1, 1) & (0, 2)
	if c == Vector2i(0, 1):
		for sx in [-34.0, 28.0]:
			var sy := TerrainSampler.get_height(float(sx), 166.0)
			BuildingFactory.build_coastal_shack(self, Vector3(float(sx), sy, 166.0), 0.0)
			_reserve(float(sx), 166.0, 6.0, 6.0)
		# Seaside apartments overlooking Pantai Selatan
		var ay := TerrainSampler.get_height(-32.0, 108.0)
		BuildingFactory.build_apartment_block(self, Vector3(-32.0, ay, 108.0), 16.0, 11.0, 3, 0.0, Color(0.94, 0.90, 0.82))
		_reserve(-32.0, 108.0, 11.0, 8.0)
		var ay2 := TerrainSampler.get_height(32.0, 108.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, ay2, 108.0), 16.0, 11.0, 4, 0.0, Color(0.84, 0.90, 0.92))
		_reserve(32.0, 108.0, 11.0, 8.0)
		return

	if c == Vector2i(0, 2):
		# Wooden coastal pier extending from sandy beach out over the ocean!
		_build_coastal_pier(Vector3(-12.0, TerrainSampler.SEA_LEVEL + 1.35, 194.0))
		_reserve(-12.0, 206.0, 6.0, 20.0)
		return

	if c == Vector2i(-1, 1):
		var sy := TerrainSampler.get_height(-104.0, 166.0)
		BuildingFactory.build_coastal_shack(self, Vector3(-104.0, sy, 166.0), 15.0)
		_reserve(-104.0, 166.0, 6.0, 6.0)
		return

	# E. COUNTRYSIDE — LEMBAH HIJAU (1, -1), (2, 0), (0, -2)
	if c == Vector2i(1, -1):
		var by := TerrainSampler.get_height(102.0, -108.0)
		BuildingFactory.build_farm_barn(self, Vector3(102.0, by, -108.0), 20.0)
		_reserve(102.0, -108.0, 10.0, 11.0)
		var hy := TerrainSampler.get_height(162.0, -118.0)
		BuildingFactory.build_suburban_house(self, Vector3(162.0, hy, -118.0), -110.0, Color(0.88, 0.84, 0.72), 0)
		_reserve(162.0, -118.0, 10.0, 10.0)
		return

	if c == Vector2i(2, 0):
		var by := TerrainSampler.get_height(216.0, -30.0)
		BuildingFactory.build_farm_barn(self, Vector3(216.0, by, -30.0), -35.0)
		_reserve(216.0, -30.0, 10.0, 11.0)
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
	# Main timber deck
	BuildingFactory._add_box(self, Vector3(4.6, 0.26, length), start_pos + Vector3(0.0, 0.0, length * 0.5), wood, true)
	# Support pilings + side bollards
	for z_off in range(2, 34, 6):
		for sx in [-2.0, 2.0]:
			BuildingFactory._add_cyl(self, 0.16, 0.18, 5.2, start_pos + Vector3(float(sx), -2.4, float(z_off)), post_mat, false, 8)
			BuildingFactory._add_cyl(self, 0.14, 0.14, 0.95, start_pos + Vector3(float(sx), 0.55, float(z_off)), post_mat, true, 8)
	# Pier end lamp
	RoadNetwork.add_streetlamp(self, start_pos + Vector3(1.8, 0.12, length - 1.5), -90.0)
