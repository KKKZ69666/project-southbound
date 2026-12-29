class_name WorldChunk
extends Node3D
## One 120m x 120m streamable open-world chunk at grid coordinate (cx, cz)
## across the expanded 7x7 (840m x 840m) MILESTONE 87 world.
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

	# 2. Connected Roads & Crosswalks for this chunk
	_build_chunk_roads(c)

	# 3. Region-specific Buildings, Plazas, Parks, Landmarks & Props
	_build_chunk_structures(c)

	# 4. MultiMesh Vegetation & Coastal Rocks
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

	# 1. Main N-S Avenue (x = 0, z in [-345, 148])
	if c.x == 0 and c.y in [-3, -2, -1, 1]:
		var z0 := maxf(min_z, -345.0)
		var z1 := minf(max_z, 148.0)
		if z1 > z0 + 4.0:
			var urban := (c.y == -1 or c.y == -2)
			RoadNetwork.build_road_strip(self, Vector3(0.0, 0.0, z0), Vector3(0.0, 0.0, z1), 12.0, false, urban, 12)
			if urban:
				for lz in [min_z + 24.0, min_z + 64.0, min_z + 100.0]:
					RoadNetwork.add_streetlamp(self, Vector3(-7.6, TerrainSampler.get_height(-7.6, lz), lz), 90.0)
					RoadNetwork.add_streetlamp(self, Vector3(7.6, TerrainSampler.get_height(7.6, lz), lz), -90.0)
			if c.y == -1:
				RoadNetwork.add_traffic_light(self, Vector3(-7.5, TerrainSampler.get_height(-7.5, -136.0), -136.0), 90.0)
				RoadNetwork.add_traffic_light(self, Vector3(7.5, TerrainSampler.get_height(7.5, -152.0), -152.0), -90.0)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -136.5), 0.0, 10.5)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -151.5), 0.0, 10.5)
			elif c.y == -2:
				RoadNetwork.add_traffic_light(self, Vector3(-7.5, TerrainSampler.get_height(-7.5, -256.0), -256.0), 90.0)
				RoadNetwork.add_crosswalk(self, Vector3(0.0, 0.11, -256.5), 0.0, 10.5)

	# 2. Main E-W Avenue (z = 0, x in [-345, 345])
	if c.y == 0 and c.x in [-3, -2, -1, 1, 2, 3]:
		var x0 := maxf(min_x, -345.0)
		var x1 := minf(max_x, 345.0)
		if x1 > x0 + 4.0:
			var is_dirt := (c.x == 3)
			var urban := (c.x in [-2, -1, 1, 2])
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 0.0), Vector3(x1, 0.0, 0.0), 10.5 if not is_dirt else 8.0, is_dirt, urban, 12)
			if urban:
				for lx in [min_x + 28.0, min_x + 88.0]:
					RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, -7.2), -7.2), 0.0)

	# 3. Extended Coastal Boulevard (z = 144, x in [-345, 345])
	if c.y == 1 and c.x in [-3, -2, -1, 0, 1, 2, 3]:
		var x0 := maxf(min_x, -345.0)
		var x1 := minf(max_x, 345.0)
		if x1 > x0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, 144.0), Vector3(x1, 0.0, 144.0), 10.0, false, c.x in [-2, -1, 0, 1, 2], 12)
			for lx in [min_x + 28.0, min_x + 88.0]:
				RoadNetwork.add_streetlamp(self, Vector3(lx, TerrainSampler.get_height(lx, 137.0), 137.0), 0.0)

	# 4. Northern Crosstown Arterial (z = -144, x in [-345, 345])
	if c.y == -1 and c.x in [-3, -2, -1, 0, 1, 2, 3]:
		var x0 := maxf(min_x, -345.0)
		var x1 := minf(max_x, 345.0)
		if x1 > x0 + 4.0:
			var is_dirt := (c.x >= 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -144.0), Vector3(x1, 0.0, -144.0), 9.5 if not is_dirt else 7.5, is_dirt, c.x in [-2, -1, 0], 12)

	# 5. Far North Beltway / Rural Highway (z = -264, x in [-268, 268])
	if c.y == -2 and c.x in [-2, -1, 0, 1, 2]:
		var x0 := maxf(min_x, -268.0)
		var x1 := minf(max_x, 268.0)
		if x1 > x0 + 4.0:
			var is_dirt := (c.x >= 1)
			RoadNetwork.build_road_strip(self, Vector3(x0, 0.0, -264.0), Vector3(x1, 0.0, -264.0), 9.5 if not is_dirt else 7.5, is_dirt, c.x == 0, 12)

	# 6. West Residential Connector (x = -132, z in [-268, 144])
	if c.x == -1 and c.y in [-2, -1, 0, 1]:
		var z0 := maxf(min_z, -268.0)
		var z1 := minf(max_z, 144.0)
		if z1 > z0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(-132.0, 0.0, z0), Vector3(-132.0, 0.0, z1), 8.5, false, c.y in [-1, 0], 12)

	# 7. Far West Forest & Lighthouse Road (x = -264, z in [-268, 195])
	if c.x == -2 and c.y in [-2, -1, 0, 1, 2]:
		var z0 := maxf(min_z, -268.0)
		var z1 := minf(max_z, 195.0)
		if z1 > z0 + 4.0:
			RoadNetwork.build_road_strip(self, Vector3(-264.0, 0.0, z0), Vector3(-264.0, 0.0, z1), 8.5, c.y == -2, c.y == 0, 12)

	# 8. East Industrial / Countryside Arterial (x = 132, z in [-268, 144])
	if c.x == 1 and c.y in [-2, -1, 0, 1]:
		var z0 := maxf(min_z, -268.0)
		var z1 := minf(max_z, 144.0)
		if z1 > z0 + 4.0:
			var is_dirt := (c.y <= -1)
			RoadNetwork.build_road_strip(self, Vector3(132.0, 0.0, z0), Vector3(132.0, 0.0, z1), 10.0 if not is_dirt else 7.5, is_dirt, false, 12)

	# 9. Far East Industrial / Rural Beltway (x = 264, z in [-268, 144])
	if c.x == 2 and c.y in [-2, -1, 0, 1]:
		var z0 := maxf(min_z, -268.0)
		var z1 := minf(max_z, 144.0)
		if z1 > z0 + 4.0:
			var is_dirt := (c.y <= -1)
			RoadNetwork.build_road_strip(self, Vector3(264.0, 0.0, z0), Vector3(264.0, 0.0, z1), 9.0 if not is_dirt else 7.5, is_dirt, false, 12)

func _build_chunk_structures(c: Vector2i) -> void:
	# A. CENTRAL CITY DOWNTOWN & EXPANDED FINANCIAL DISTRICT (0, -1) & (0, -2)
	if c == Vector2i(0, -1):
		_add_urban_pad(-32.0, -112.0, 34.0, 62.0, false)
		_add_urban_pad(34.0, -112.0, 34.0, 62.0, false)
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
		BuildingFactory.build_gas_station(self, Vector3(-30.0, TerrainSampler.get_height(-30.0, -128.0), -128.0), 90.0)
		_reserve(-30.0, -128.0, 13.0, 11.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, TerrainSampler.get_height(32.0, -128.0), -128.0), 16.0, 11.0, 4, -90.0, Color(0.88, 0.84, 0.76))
		_reserve(32.0, -128.0, 11.0, 9.0)
		return

	if c == Vector2i(0, -2):
		# Expanded Downtown North: Financial towers, Parking Garage, Commercial Plaza!
		_add_urban_pad(-32.0, -220.0, 34.0, 62.0, false)
		_add_urban_pad(32.0, -220.0, 34.0, 62.0, false)
		BuildingFactory.build_downtown_tower(self, Vector3(-32.0, 0.0, -206.0), 20.0, 17.0, 11, 90.0, Color(0.80, 0.84, 0.88), Color(0.96, 0.52, 0.16))
		_reserve(-32.0, -206.0, 16.0, 14.0)
		BuildingFactory.build_parking_garage(self, Vector3(32.0, 0.0, -206.0), -90.0)
		_reserve(32.0, -206.0, 15.0, 12.0)
		BuildingFactory.build_commercial_plaza(self, Vector3(-30.0, 0.0, -238.0), 90.0, Color(0.86, 0.26, 0.22))
		_reserve(-30.0, -238.0, 12.0, 11.0)
		BuildingFactory.build_apartment_block(self, Vector3(32.0, 0.0, -238.0), 18.0, 12.0, 5, -90.0, Color(0.86, 0.88, 0.90))
		_reserve(32.0, -238.0, 13.0, 10.0)
		return

	# B. RESIDENTIAL DISTRICTS — BUKIT PERMAI & WEST SUBURBS (-1,0), (-1,-1), (-2,0), (-2,-1)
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
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		BuildingFactory.build_apartment_block(self, Vector3(-156.0, TerrainSampler.get_height(-156.0, 48.0), 48.0), 15.0, 10.0, 3, 90.0, Color(0.86, 0.82, 0.76))
		_reserve(-156.0, 48.0, 10.0, 8.0)
		return

	if c == Vector2i(-1, -1):
		var houses := [
			[Vector2(-96.0, -96.0), 0.0, Color(0.92, 0.86, 0.76), 2],
			[Vector2(-96.0, -122.0), 180.0, Color(0.82, 0.88, 0.84), 0],
			[Vector2(-156.0, -124.0), 90.0, Color(0.88, 0.88, 0.82), 0],
			[Vector2(-98.0, -166.0), 0.0, Color(0.86, 0.84, 0.90), 1],
		]
		for h in houses:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		# Neighborhood Park in NW Residential!
		BuildingFactory.build_neighborhood_park(self, Vector3(-158.0, TerrainSampler.get_height(-158.0, -96.0), -96.0))
		_reserve(-158.0, -96.0, 13.0, 13.0)
		return

	if c == Vector2i(-2, 0):
		# New West Suburbs residential neighborhood + local commercial plaza
		var houses := [
			[Vector2(-214.0, -26.0), 0.0, Color(0.90, 0.86, 0.78), 1],
			[Vector2(-214.0, 26.0), 180.0, Color(0.84, 0.88, 0.82), 2],
			[Vector2(-238.0, -48.0), 90.0, Color(0.92, 0.84, 0.76), 0],
			[Vector2(-238.0, 48.0), 90.0, Color(0.88, 0.86, 0.80), 1],
		]
		for h in houses:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		BuildingFactory.build_commercial_plaza(self, Vector3(-206.0, TerrainSampler.get_height(-206.0, 50.0), 50.0), 180.0, Color(0.22, 0.64, 0.42))
		_reserve(-206.0, 50.0, 12.0, 10.0)
		return

	if c == Vector2i(-2, -1):
		var houses := [
			[Vector2(-212.0, -104.0), 0.0, Color(0.92, 0.88, 0.80), 0],
			[Vector2(-212.0, -166.0), 180.0, Color(0.86, 0.84, 0.88), 2],
		]
		for h in houses:
			var p2: Vector2 = h[0]
			BuildingFactory.build_suburban_house(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), h[1], h[2], h[3])
			_reserve(p2.x, p2.y, 11.0, 10.0)
		return

	# C. INDUSTRIAL DISTRICTS — KAWASAN INDUSTRI SELATAN & TIMUR (1,0), (1,1), (2,0), (2,1)
	if c == Vector2i(1, 0):
		_add_urban_pad(102.0, 0.0, 40.0, 96.0, true)
		_add_urban_pad(160.0, 0.0, 36.0, 96.0, true)
		var ind_specs := [
			[Vector2(98.0, -28.0), 22.0, 16.0, 0.0, false],
			[Vector2(98.0, 30.0), 22.0, 16.0, 180.0, true],
			[Vector2(160.0, -28.0), 20.0, 15.0, -90.0, true],
			[Vector2(160.0, 30.0), 20.0, 15.0, -90.0, false],
		]
		for w in ind_specs:
			var p2: Vector2 = w[0]
			BuildingFactory.build_warehouse(self, Vector3(p2.x, TerrainSampler.get_height(p2.x, p2.y), p2.y), w[1], w[2], w[3], w[4])
			_reserve(p2.x, p2.y, float(w[1]) * 0.65 + 4.0, float(w[2]) * 0.65 + 4.0)
		_add_shipping_containers(Vector3(106.0, TerrainSampler.get_height(106.0, 48.0), 48.0))
		_reserve(106.0, 48.0, 9.0, 6.0)
		return

	if c == Vector2i(1, 1):
		_add_urban_pad(128.0, 104.0, 86.0, 42.0, true)
		BuildingFactory.build_warehouse(self, Vector3(98.0, TerrainSampler.get_height(98.0, 98.0), 98.0), 24.0, 16.0, 0.0, false)
		_reserve(98.0, 98.0, 16.0, 12.0)
		BuildingFactory.build_warehouse(self, Vector3(158.0, TerrainSampler.get_height(158.0, 100.0), 100.0), 20.0, 15.0, -90.0, true)
		_reserve(158.0, 100.0, 14.0, 12.0)
		_add_shipping_containers(Vector3(100.0, TerrainSampler.get_height(100.0, 124.0), 124.0))
		_reserve(100.0, 124.0, 9.0, 6.0)
		return

	if c == Vector2i(2, 0):
		# Expanded Industrial Depot & Storage Silos
		_add_urban_pad(222.0, 18.0, 48.0, 72.0, true)
		BuildingFactory.build_industrial_silos(self, Vector3(222.0, TerrainSampler.get_height(222.0, -28.0), -28.0), 0.0)
		_reserve(222.0, -28.0, 12.0, 9.0)
		BuildingFactory.build_warehouse(self, Vector3(222.0, TerrainSampler.get_height(222.0, 28.0), 28.0), 24.0, 16.0, 180.0, true)
		_reserve(222.0, 28.0, 16.0, 12.0)
		_add_shipping_containers(Vector3(236.0, TerrainSampler.get_height(236.0, 48.0), 48.0))
		_reserve(236.0, 48.0, 9.0, 6.0)
		return

	if c == Vector2i(2, 1):
		_add_urban_pad(220.0, 104.0, 48.0, 42.0, true)
		BuildingFactory.build_warehouse(self, Vector3(220.0, TerrainSampler.get_height(220.0, 102.0), 102.0), 22.0, 16.0, 0.0, false)
		_reserve(220.0, 102.0, 15.0, 12.0)
		BuildingFactory.build_gas_station(self, Vector3(244.0, TerrainSampler.get_height(244.0, 124.0), 124.0), 0.0)
		_reserve(244.0, 124.0, 12.0, 10.0)
		return

	# D. COASTAL EXPANSION — PANTAI SELATAN & TANJUNG MERCUSUAR (0,1), (0,2), (-1,1), (-2,2), (2,2)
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
		# Iconic Western Coastal Lighthouse on the rocky headland!
		var ly := TerrainSampler.get_height(-258.0, 204.0)
		BuildingFactory.build_coastal_lighthouse(self, Vector3(-258.0, ly, 204.0))
		_reserve(-258.0, 204.0, 14.0, 14.0)
		return

	if c == Vector2i(2, 2):
		# Second eastern fishing pier & coastal warung
		_build_coastal_pier(Vector3(212.0, TerrainSampler.SEA_LEVEL + 1.35, 192.0))
		_reserve(212.0, 204.0, 6.0, 20.0)
		BuildingFactory.build_coastal_shack(self, Vector3(236.0, TerrainSampler.get_height(236.0, 186.0), 186.0), -20.0)
		_reserve(236.0, 186.0, 6.0, 6.0)
		return

	# E. RURAL EXPANSION — LEMBAH HIJAU FARMS & SETTLEMENTS (1,-1), (1,-2), (2,-1), (3,0)
	if c == Vector2i(1, -1):
		BuildingFactory.build_farm_barn(self, Vector3(102.0, TerrainSampler.get_height(102.0, -108.0), -108.0), 20.0)
		_reserve(102.0, -108.0, 10.0, 11.0)
		BuildingFactory.build_suburban_house(self, Vector3(162.0, TerrainSampler.get_height(162.0, -118.0), -118.0), -110.0, Color(0.88, 0.84, 0.72), 0)
		_reserve(162.0, -118.0, 10.0, 10.0)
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
		BuildingFactory.build_farm_barn(self, Vector3(336.0, TerrainSampler.get_height(336.0, -34.0), -34.0), 45.0)
		_reserve(336.0, -34.0, 10.0, 11.0)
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
