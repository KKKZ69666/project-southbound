class_name WorldBuilder
extends Node3D
## Builds the complete Stage 1 open-world town of Simpang 87 (MILESTONE 87):
## - Connected road grid + sidewalks + curbs + lane markings + crosswalks
## - Bundaran Simpang 87 central plaza & Tugu Milestone 87 landmark monument
## - 4 recognizable districts:
##     1. Simpang 87 Central (Bundaran & Tugu)
##     2. Kampung Melati (NW residential tiled-roof houses, fences, empty lot, openable safehouse door)
##     3. Pasar & Ruko Selatan (SW Warung Kopi Nusantara + SE Bengkel Motor Jaya + parked Surya 87 sedan)
##     4. Taman Kota & Kantor Timur (NE public park + mid-rise office buildings + parking area)
## - Streetlights, electric poles, traffic signs, tropical shade trees & coconut palms
## - Perimeter hills, distant volcanic landmark (Gunung Selatan), and skyline silhouettes
## - Interactive doors, inspectable landmarks, pickups, and parked vehicle

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D

func build_world() -> void:
	_setup_sky_and_lighting()
	_build_ground_and_perimeter_terrain()
	_build_road_network()
	_build_central_monument()
	_build_kampung_melati_nw()
	_build_pasar_ruko_sw()
	_build_bengkel_commercial_se()
	_build_taman_kota_offices_ne()
	_build_street_furniture_and_trees()
	_build_distant_landmarks()
	_build_pickups()
	GameSettings.graphics_preset_changed.connect(_apply_graphics_preset)
	_apply_graphics_preset(GameSettings.graphics_preset)

# ============================================================================
# LIGHTING & ATMOSPHERE
# ============================================================================
func _setup_sky_and_lighting() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.48, 0.78)
	sky_mat.sky_horizon_color = Color(0.92, 0.74, 0.56)
	sky_mat.ground_bottom_color = Color(0.22, 0.24, 0.20)
	sky_mat.ground_horizon_color = Color(0.76, 0.64, 0.50)
	sky_mat.sun_angle_max = 28.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.74, 0.62)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.35
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.90, 0.74)
	sun_light.light_energy = 1.65
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.5
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 95.0
	sun_light.rotation_degrees = Vector3(-36.0, -42.0, 0.0)
	add_child(sun_light)

func _apply_graphics_preset(preset: String) -> void:
	if not sun_light or not world_env:
		return
	match preset:
		"low":
			sun_light.directional_shadow_max_distance = 45.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			world_env.environment.fog_density = 0.0032
		"medium":
			sun_light.directional_shadow_max_distance = 85.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			world_env.environment.fog_density = 0.0022
		"high":
			sun_light.directional_shadow_max_distance = 135.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			world_env.environment.fog_density = 0.0018

# ============================================================================
# GEOMETRY HELPERS (guaranteed grounded, clean collision)
# ============================================================================
func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material,
		with_collision: bool = true, rot_y_deg: float = 0.0, col_layer: int = 1) -> Node3D:
	var root: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = col_layer
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		root = body
	else:
		root = Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	parent.add_child(root)
	return root

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, pos: Vector3,
		mat: Material, with_collision: bool = true, segs: int = 10) -> Node3D:
	var root: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(top_r, bot_r)
		shape.height = height
		col.shape = shape
		body.add_child(col)
		root = body
	else:
		root = Node3D.new()
	root.position = pos
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	root.add_child(mi)
	parent.add_child(root)
	return root

# ============================================================================
# TERRAIN & PERIMETER HILLS
# ============================================================================
func _build_ground_and_perimeter_terrain() -> void:
	var terrain_root := Node3D.new()
	terrain_root.name = "Terrain"
	add_child(terrain_root)

	# Flat playable town baseplate (240m x 240m) at Y = 0
	var grass_mat := MaterialLibrary.get_pbr("grass", Vector3(0.08, 0.08, 0.08), Color(0.88, 0.92, 0.84), 0.95)
	_add_box(terrain_root, Vector3(260.0, 2.0, 260.0), Vector3(0.0, -1.0, 0.0), grass_mat, true)

	# Gentle perimeter slopes & hills around the outer town boundary (keeps player inside naturally)
	var dirt_mat := MaterialLibrary.get_pbr("dirt", Vector3(0.06, 0.06, 0.06), Color(0.84, 0.80, 0.72), 0.96)
	var rock_mat := MaterialLibrary.get_pbr("rock", Vector3(0.05, 0.05, 0.05), Color(0.75, 0.72, 0.68), 0.92)
	var hill_specs := [
		[Vector3(-128, 4.0, -90), 34.0, 18.0, 14.0, grass_mat],
		[Vector3(-125, 3.0, 35), 28.0, 14.0, 11.0, grass_mat],
		[Vector3(128, 3.5, -60), 32.0, 16.0, 13.0, grass_mat],
		[Vector3(125, 4.5, 85), 36.0, 20.0, 15.0, dirt_mat],
		[Vector3(-45, 4.0, -128), 40.0, 22.0, 14.0, grass_mat],
		[Vector3(55, 5.0, -132), 44.0, 24.0, 16.0, rock_mat],
		[Vector3(-60, 4.0, 128), 38.0, 18.0, 13.0, grass_mat],
		[Vector3(48, 3.5, 130), 35.0, 16.0, 12.0, dirt_mat],
	]
	for h in hill_specs:
		_add_cyl(terrain_root, h[2], h[1], h[3], h[0], h[4], true, 12)

# ============================================================================
# CONNECTED ROAD NETWORK, SIDEWALKS & MARKINGS
# ============================================================================
func _build_road_network() -> void:
	var roads := Node3D.new()
	roads.name = "RoadNetwork"
	add_child(roads)

	var asphalt := MaterialLibrary.get_pbr("asphalt", Vector3(0.18, 0.18, 0.18), Color(0.62, 0.63, 0.65), 0.88)
	var sidewalk := MaterialLibrary.get_pbr("sidewalk", Vector3(0.32, 0.32, 0.32), Color(0.92, 0.90, 0.86), 0.85)
	var yellow_line := MaterialLibrary.get_flat(Color(0.95, 0.76, 0.18), 0.65)
	var white_line := MaterialLibrary.get_flat(Color(0.93, 0.93, 0.91), 0.70)

	# Main N-S Avenue (Jl. Raya Selatan): X = 0, width 12m, length 180m
	_add_box(roads, Vector3(12.0, 0.10, 180.0), Vector3(0.0, 0.01, 0.0), asphalt, true)
	# Main E-W Avenue (Jl. Merdeka): Z = 0, width 12m, length 180m
	_add_box(roads, Vector3(180.0, 0.10, 12.0), Vector3(0.0, 0.015, 0.0), asphalt, true)

	# Secondary Ring Streets at +/- 64m (width 8m, length 136m)
	_add_box(roads, Vector3(136.0, 0.10, 8.0), Vector3(0.0, 0.01, -64.0), asphalt, true)
	_add_box(roads, Vector3(136.0, 0.10, 8.0), Vector3(0.0, 0.01, 64.0), asphalt, true)
	_add_box(roads, Vector3(8.0, 0.10, 136.0), Vector3(-64.0, 0.012, 0.0), asphalt, true)
	_add_box(roads, Vector3(8.0, 0.10, 136.0), Vector3(64.0, 0.012, 0.0), asphalt, true)

	# Raised Sidewalk quadrants (4 clean city blocks: +/-10..+/-56, raised Y = 0.16m)
	# Creating full sidewalk aprons around each block guarantees zero gaps & smooth curbs!
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cx: float = float(sx) * 33.0
			var cz: float = float(sz) * 33.0
			# Outer 54x54 block sidewalk rim (height 0.16m)
			_add_box(roads, Vector3(54.0, 0.16, 54.0), Vector3(cx, 0.08, cz), sidewalk, true)

	# Dashed yellow centerlines on Main N-S and E-W avenues
	for i in range(-80, 84, 8):
		if abs(i) < 12:
			continue # Leave central Bundaran clear
		_add_box(roads, Vector3(0.18, 0.02, 3.6), Vector3(0.0, 0.068, float(i)), yellow_line, false)
		_add_box(roads, Vector3(3.6, 0.02, 0.18), Vector3(float(i), 0.070, 0.0), yellow_line, false)

	# Zebra Crosswalks at main approaches to Bundaran Simpang 87
	for side in [-11.5, 11.5]:
		for stripe in range(-4, 5, 2):
			_add_box(roads, Vector3(0.65, 0.02, 2.8), Vector3(float(stripe), 0.069, side), white_line, false)
			_add_box(roads, Vector3(2.8, 0.02, 0.65), Vector3(side, 0.071, float(stripe)), white_line, false)

# ============================================================================
# 1. SIMPANG 87 CENTRAL LANDMARK — TUGU MILESTONE 87
# ============================================================================
func _build_central_monument() -> void:
	var center := Node3D.new()
	center.name = "BundaranSimpang87"
	add_child(center)

	var plaza_mat := MaterialLibrary.get_pbr("plaza", Vector3(0.35, 0.35, 0.35), Color(0.95, 0.90, 0.82), 0.80)
	var conc_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.88, 0.86, 0.82), 0.82)
	var brick_mat := MaterialLibrary.get_pbr("brick", Vector3(0.4, 0.4, 0.4), Color(0.92, 0.72, 0.60), 0.86)
	var gold_mat := MaterialLibrary.get_flat(Color(0.96, 0.76, 0.24), 0.28, 0.75)
	var glow_mat := MaterialLibrary.get_flat(Color(1.0, 0.88, 0.55), 0.2, 0.0, Color(1.0, 0.78, 0.32), 2.2)

	# Circular roundabout plaza island (radius 7.8m)
	_add_cyl(center, 7.8, 8.0, 0.28, Vector3(0.0, 0.14, 0.0), plaza_mat, true, 24)
	# Stepped monument pedestal
	_add_box(center, Vector3(4.6, 0.55, 4.6), Vector3(0.0, 0.55, 0.0), conc_mat, true)
	_add_box(center, Vector3(3.2, 0.70, 3.2), Vector3(0.0, 1.15, 0.0), brick_mat, true)
	# Iconic tapering obelisk tower ("Tugu Milestone 87")
	_add_cyl(center, 0.65, 1.15, 9.0, Vector3(0.0, 6.0, 0.0), conc_mat, true, 8)
	# Decorative gold collar bands
	_add_cyl(center, 1.05, 1.05, 0.32, Vector3(0.0, 3.2, 0.0), gold_mat, false, 8)
	_add_cyl(center, 0.82, 0.82, 0.32, Vector3(0.0, 7.2, 0.0), gold_mat, false, 8)
	# Glowing lantern crown
	_add_cyl(center, 0.35, 0.70, 1.2, Vector3(0.0, 11.1, 0.0), glow_mat, false, 8)
	_add_cyl(center, 0.05, 0.50, 1.4, Vector3(0.0, 12.4, 0.0), gold_mat, false, 8)

	# Inspectable historical plaque at the base of Tugu Milestone 87
	var plaque := InspectInteractable.new()
	plaque.name = "TuguPlaque"
	plaque.position = Vector3(0.0, 0.28, 3.1)
	plaque.display_name = "Tugu Milestone 87 Plaque"
	plaque.inspection_text = "TUGU MILESTONE 87 — Erected at Kilometer 87 of the Southern Coastal Highway. Marking the crossroads of Kampung Melati, Pasar Selatan, and Taman Kota."
	plaque.show_marker = true
	plaque.marker_offset = Vector3(0.0, 1.6, 0.0)
	center.add_child(plaque)
	_add_box(plaque, Vector3(0.9, 1.1, 0.18), Vector3(0.0, 0.55, 0.0), gold_mat, true)

# ============================================================================
# 2. KAMPUNG MELATI (NW RESIDENTIAL DISTRICT: X in [-58, -10], Z in [-58, -10])
# ============================================================================
func _build_kampung_melati_nw() -> void:
	var nw := Node3D.new()
	nw.name = "KampungMelati_NW"
	add_child(nw)

	var grass_mat := MaterialLibrary.get_pbr("grass", Vector3(0.15, 0.15, 0.15), Color(0.84, 0.90, 0.78), 0.92)
	var gravel_mat := MaterialLibrary.get_pbr("gravel", Vector3(0.3, 0.3, 0.3), Color(0.85, 0.82, 0.78), 0.92)
	var wall_fence := MaterialLibrary.get_pbr("brick", Vector3(0.4, 0.4, 0.4), Color(0.88, 0.78, 0.70), 0.88)

	# Inner residential lawns
	_add_box(nw, Vector3(46.0, 0.04, 46.0), Vector3(-33.0, 0.17, -33.0), grass_mat, false)

	# RyuDX's Safehouse (with real openable wooden front door!)
	_build_indonesian_house(nw, Vector3(-21.0, 0.18, -21.0), Vector3(11.0, 4.2, 9.0),
		Color(0.95, 0.90, 0.80), 0.0, true, "RyuDX's House Door")

	# Neighboring Kampung houses (varied footprints, colors, orientations)
	_build_indonesian_house(nw, Vector3(-42.0, 0.18, -21.0), Vector3(10.0, 3.8, 8.5),
		Color(0.82, 0.90, 0.84), 0.0, false)
	_build_indonesian_house(nw, Vector3(-22.0, 0.18, -42.0), Vector3(12.0, 4.6, 9.5),
		Color(0.94, 0.84, 0.76), 180.0, false)

	# Empty gravel lot in NW corner (with low brick perimeter fence + Kang Tono working)
	_add_box(nw, Vector3(16.0, 0.06, 15.0), Vector3(-44.0, 0.19, -43.0), gravel_mat, false)
	_add_box(nw, Vector3(16.0, 1.3, 0.35), Vector3(-44.0, 0.83, -50.5), wall_fence, true)
	_add_box(nw, Vector3(0.35, 1.3, 15.0), Vector3(-52.0, 0.83, -43.0), wall_fence, true)

func _build_indonesian_house(parent: Node3D, pos: Vector3, size: Vector3, wall_tint: Color,
		rot_y_deg: float, with_openable_door: bool, door_label: String = "House Door") -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation_degrees.y = rot_y_deg
	parent.add_child(h)

	var plaster := MaterialLibrary.get_pbr("plaster", Vector3(0.35, 0.35, 0.35), wall_tint, 0.85)
	var roof_mat := MaterialLibrary.get_pbr("roof_tile", Vector3(0.45, 0.45, 0.45), Color(0.92, 0.62, 0.48), 0.80)
	var wood_mat := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.68, 0.50, 0.36), 0.72)
	var glass_mat := MaterialLibrary.get_flat(Color(0.18, 0.28, 0.36), 0.18, 0.35)
	var conc_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.35, 0.35, 0.35), Color(0.86, 0.84, 0.80), 0.86)

	# Raised veranda porch (teras)
	_add_box(h, Vector3(size.x + 1.2, 0.30, size.z + 2.4), Vector3(0.0, 0.15, 0.6), conc_mat, true)
	# Main house walls
	_add_box(h, size, Vector3(0.0, 0.30 + size.y * 0.5, 0.0), plaster, true)
	# Pitched Indonesian genteng roof (hip/gable approximation using stepped prism)
	var roof_mi := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(size.x + 1.8, 2.2, size.z + 2.6)
	roof_mi.mesh = prism
	roof_mi.material_override = roof_mat
	roof_mi.position = Vector3(0.0, 0.30 + size.y + 1.1, 0.3)
	h.add_child(roof_mi)

	# Veranda pillars
	for px in [-size.x * 0.44, size.x * 0.44]:
		_add_box(h, Vector3(0.28, size.y, 0.28), Vector3(px, 0.30 + size.y * 0.5, size.z * 0.5 + 1.4), conc_mat, true)

	# Front windows
	for wx in [-size.x * 0.28, size.x * 0.28]:
		_add_box(h, Vector3(1.5, 1.3, 0.12), Vector3(wx, 2.1, size.z * 0.5 + 0.06), glass_mat, false)
		_add_box(h, Vector3(1.68, 0.14, 0.22), Vector3(wx, 1.42, size.z * 0.5 + 0.10), wood_mat, false)

	# Door (either real openable hinged door or static)
	if with_openable_door:
		_add_openable_door(h, Vector3(-0.55, 0.30, size.z * 0.5 + 0.12), wood_mat, door_label)
	else:
		_add_box(h, Vector3(1.1, 2.25, 0.12), Vector3(0.0, 1.42, size.z * 0.5 + 0.06), wood_mat, false)

func _add_openable_door(parent: Node3D, hinge_pos: Vector3, mat: Material, label: String) -> void:
	var frame := Node3D.new()
	frame.position = hinge_pos
	parent.add_child(frame)

	var hinge := Node3D.new()
	hinge.name = "DoorHinge"
	frame.add_child(hinge)

	# Door panel offset +0.55m from hinge so it swings naturally around the edge
	_add_box(hinge, Vector3(1.10, 2.25, 0.10), Vector3(0.55, 1.125, 0.0), mat, true)
	var handle_mat := MaterialLibrary.get_flat(Color(0.85, 0.72, 0.28), 0.25, 0.8)
	_add_box(hinge, Vector3(0.14, 0.06, 0.16), Vector3(0.95, 1.05, 0.06), handle_mat, false)

	var inter := DoorInteractable.new()
	inter.name = "DoorInteractable"
	inter.position = Vector3(0.55, 1.0, 0.45)
	inter.show_marker = true
	inter.marker_offset = Vector3(0.0, 1.45, 0.0)
	frame.add_child(inter)
	inter.setup_door(hinge, label)

# ============================================================================
# 3. PASAR & RUKO SELATAN (SW COMMERCIAL BLOCK: X in [-58, -10], Z in [10, 58])
# ============================================================================
func _build_pasar_ruko_sw() -> void:
	var sw := Node3D.new()
	sw.name = "PasarRuko_SW"
	add_child(sw)

	# Row of 3 Indonesian 2-story Ruko shophouses along Jl. Merdeka Barat
	_build_ruko(sw, Vector3(-19.0, 0.16, 22.0), Color(0.94, 0.88, 0.74), Color(0.76, 0.22, 0.18),
		"WARUNG KOPI NUSANTARA", true)
	_build_ruko(sw, Vector3(-31.0, 0.16, 22.0), Color(0.84, 0.90, 0.92), Color(0.16, 0.45, 0.62),
		"TOKO KELONTONG 87", false)
	_build_ruko(sw, Vector3(-43.0, 0.16, 22.0), Color(0.92, 0.84, 0.78), Color(0.20, 0.52, 0.30),
		"APOTEK SELATAN", false)

	# Small covered market stall / street food cart in SW inner courtyard
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.5, 0.5, 0.5), Color(0.84, 0.86, 0.88), 0.65, 0.35)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.72, 0.54, 0.38), 0.75)
	var stall := Node3D.new()
	stall.position = Vector3(-28.0, 0.16, 42.0)
	sw.add_child(stall)
	_add_box(stall, Vector3(6.5, 0.2, 4.5), Vector3(0.0, 0.1, 0.0), MaterialLibrary.get_pbr("concrete"), true)
	_add_box(stall, Vector3(6.8, 0.16, 4.8), Vector3(0.0, 3.1, 0.0), zinc, true)
	for px in [-2.9, 2.9]:
		for pz in [-1.9, 1.9]:
			_add_box(stall, Vector3(0.18, 3.0, 0.18), Vector3(px, 1.5, pz), wood, true)
	_add_box(stall, Vector3(3.2, 1.0, 1.0), Vector3(0.0, 0.6, 0.0), wood, true)

	var cart_inspect := InspectInteractable.new()
	cart_inspect.position = Vector3(-28.0, 0.16, 40.0)
	cart_inspect.display_name = "Pasar Selatan Food Stall"
	cart_inspect.inspection_text = "A neighborhood satay & gorengan stall. Locals gather here after dusk for warm tea and street gossip."
	sw.add_child(cart_inspect)

func _build_ruko(parent: Node3D, pos: Vector3, wall_tint: Color, awning_color: Color,
		sign_text: String, with_openable_door: bool) -> void:
	var r := Node3D.new()
	r.position = pos
	parent.add_child(r)

	var plaster := MaterialLibrary.get_pbr("plaster", Vector3(0.3, 0.3, 0.3), wall_tint, 0.84)
	var tile := MaterialLibrary.get_pbr("tiles", Vector3(0.5, 0.5, 0.5), Color(0.95, 0.94, 0.90), 0.55)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.4, 0.4, 0.4), Color(0.76, 0.78, 0.82), 0.65, 0.30)
	var awning := MaterialLibrary.get_flat(awning_color, 0.72)
	var glass := MaterialLibrary.get_flat(Color(0.16, 0.26, 0.34), 0.15, 0.35)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.62, 0.44, 0.30), 0.72)

	# 2-story shophouse volume (10.5m wide x 7.6m tall x 11m deep)
	_add_box(r, Vector3(10.5, 7.6, 11.0), Vector3(0.0, 3.8, 0.0), plaster, true)
	# Flat corrugated roof parapet
	_add_box(r, Vector3(10.9, 0.45, 11.4), Vector3(0.0, 7.8, 0.0), zinc, true)
	# Ground floor tiled shopfront accent
	_add_box(r, Vector3(10.2, 3.2, 0.15), Vector3(0.0, 1.6, -5.52), tile, false)
	# Colored shop awning facing north (-Z toward Jl. Merdeka)
	_add_box(r, Vector3(10.4, 0.25, 2.6), Vector3(0.0, 3.35, -6.7), awning, true)
	# Upstairs windows
	for wx in [-3.0, 0.0, 3.0]:
		_add_box(r, Vector3(1.8, 1.6, 0.12), Vector3(wx, 5.4, -5.54), glass, false)
	# 3D signboard text
	var lbl := Label3D.new()
	lbl.text = sign_text
	lbl.font_size = 42
	lbl.pixel_size = 0.014
	lbl.modulate = Color(1.0, 0.96, 0.84)
	lbl.outline_size = 8
	lbl.position = Vector3(0.0, 3.95, -5.65)
	lbl.rotation_degrees.y = 180.0
	r.add_child(lbl)

	if with_openable_door:
		var door_holder := Node3D.new()
		door_holder.position = Vector3(0.55, 0.0, -5.62)
		door_holder.rotation_degrees.y = 180.0
		r.add_child(door_holder)
		_add_openable_door(door_holder, Vector3.ZERO, wood, "Warung Kopi Door")

# ============================================================================
# 4. BENGKEL MOTOR JAYA & PARKING AREA (SE BLOCK: X in [10, 58], Z in [10, 58])
# ============================================================================
func _build_bengkel_commercial_se() -> void:
	var se := Node3D.new()
	se.name = "BengkelCommercial_SE"
	add_child(se)

	var conc_worn := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.25, 0.25, 0.25), Color(0.76, 0.75, 0.72), 0.90)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.45, 0.45, 0.45), Color(0.72, 0.76, 0.80), 0.60, 0.38)
	var metal := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.55, 0.58, 0.62), 0.45, 0.65)
	var paint_blue := MaterialLibrary.get_flat(Color(0.14, 0.34, 0.56), 0.72)

	# Paved workshop apron & parking lot
	_add_box(se, Vector3(44.0, 0.05, 44.0), Vector3(33.0, 0.17, 33.0), conc_worn, false)

	# Bengkel Motor Jaya garage structure
	_add_box(se, Vector3(14.0, 4.6, 10.0), Vector3(28.0, 2.46, 26.0), paint_blue, true)
	_add_box(se, Vector3(15.2, 0.35, 13.0), Vector3(28.0, 4.92, 24.8), zinc, true)
	# Workshop steel pillars
	for px in [21.5, 34.5]:
		_add_box(se, Vector3(0.32, 4.6, 0.32), Vector3(px, 2.46, 18.8), metal, true)

	var lbl := Label3D.new()
	lbl.text = "BENGKEL MOTOR JAYA"
	lbl.font_size = 48
	lbl.pixel_size = 0.015
	lbl.modulate = Color(1.0, 0.86, 0.32)
	lbl.outline_size = 10
	lbl.position = Vector3(28.0, 4.35, 18.4)
	lbl.rotation_degrees.y = 180.0
	se.add_child(lbl)

	# Inspectable mechanic workbench
	var bench := InspectInteractable.new()
	bench.position = Vector3(23.0, 0.20, 19.5)
	bench.display_name = "Mechanic Toolbench"
	bench.inspection_text = "Wrenches, spark plugs, and blueprints for tuning local motorbikes and sedans. Vehicle upgrades arrive in Stage 4."
	se.add_child(bench)
	_add_box(bench, Vector3(2.2, 0.95, 0.9), Vector3(0.0, 0.475, 0.0), metal, true)

	# Parking bay stripes
	var white := MaterialLibrary.get_flat(Color(0.92, 0.92, 0.90), 0.70)
	for px in [16.0, 20.0, 24.0, 28.0]:
		_add_box(se, Vector3(0.14, 0.02, 5.2), Vector3(px, 0.20, 44.0), white, false)

	# Interactive parked compact sedan ("Surya 87") outside Bengkel Jaya
	_build_parked_sedan(se, Vector3(18.0, 0.20, 17.5), 18.0)

func _build_parked_sedan(parent: Node3D, pos: Vector3, rot_y_deg: float) -> void:
	var car := VehicleInteractable.new()
	car.name = "Surya87Sedan"
	car.display_name = "Surya 87 Sedan"
	car.position = pos
	car.rotation_degrees.y = rot_y_deg
	parent.add_child(car)

	var body_mat := MaterialLibrary.get_flat(Color(0.68, 0.18, 0.14), 0.28, 0.45)
	var cabin_mat := MaterialLibrary.get_flat(Color(0.14, 0.20, 0.26), 0.12, 0.30)
	var wheel_mat := MaterialLibrary.get_flat(Color(0.12, 0.12, 0.13), 0.85, 0.05)
	var chrome := MaterialLibrary.get_flat(Color(0.84, 0.86, 0.88), 0.22, 0.85)
	var head_glow := MaterialLibrary.get_flat(Color(1.0, 0.94, 0.72), 0.2, 0.0, Color(1.0, 0.92, 0.65), 1.4)
	var tail_glow := MaterialLibrary.get_flat(Color(0.95, 0.16, 0.12), 0.2, 0.0, Color(0.95, 0.12, 0.10), 1.2)

	# Lower chassis (collision on layer 5 = vehicle = bitmask 16)
	_add_box(car, Vector3(1.82, 0.68, 4.25), Vector3(0.0, 0.66, 0.0), body_mat, true, 0.0, 16)
	# Upper greenhouse cabin
	_add_box(car, Vector3(1.56, 0.58, 2.15), Vector3(0.0, 1.26, -0.15), cabin_mat, true, 0.0, 16)
	# Roof cap
	_add_box(car, Vector3(1.52, 0.08, 1.90), Vector3(0.0, 1.56, -0.15), body_mat, false)
	# Bumpers & lights
	_add_box(car, Vector3(1.86, 0.22, 0.20), Vector3(0.0, 0.42, 2.14), chrome, false)
	_add_box(car, Vector3(1.86, 0.22, 0.20), Vector3(0.0, 0.42, -2.14), chrome, false)
	for lx in [-0.62, 0.62]:
		_add_box(car, Vector3(0.36, 0.18, 0.08), Vector3(lx, 0.72, 2.12), head_glow, false)
		_add_box(car, Vector3(0.38, 0.16, 0.08), Vector3(lx, 0.72, -2.12), tail_glow, false)

	# 4 Wheels
	for wx in [-0.88, 0.88]:
		for wz in [-1.30, 1.30]:
			var w := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.34
			cm.bottom_radius = 0.34
			cm.height = 0.24
			cm.radial_segments = 14
			w.mesh = cm
			w.material_override = wheel_mat
			w.position = Vector3(wx, 0.34, wz)
			w.rotation_degrees.z = 90.0
			car.add_child(w)

	# Seat & exit markers
	var seat := Node3D.new()
	seat.position = Vector3(0.38, 0.52, 0.05) # Right-hand drive (Indonesian standard!)
	car.add_child(seat)
	car.seat_marker = seat

	var exit_m := Node3D.new()
	exit_m.position = Vector3(1.85, 0.05, 0.05)
	car.add_child(exit_m)
	car.exit_marker = exit_m

# ============================================================================
# 5. TAMAN KOTA & KANTOR TIMUR (NE BLOCK: X in [10, 58], Z in [-58, -10])
# ============================================================================
func _build_taman_kota_offices_ne() -> void:
	var ne := Node3D.new()
	ne.name = "TamanKotaOffices_NE"
	add_child(ne)

	var grass := MaterialLibrary.get_pbr("grass", Vector3(0.15, 0.15, 0.15), Color(0.84, 0.92, 0.78), 0.90)
	var plaza := MaterialLibrary.get_pbr("plaza", Vector3(0.35, 0.35, 0.35), Color(0.92, 0.88, 0.82), 0.82)
	var office_mat := MaterialLibrary.get_pbr("facade_office", Vector3(0.16, 0.16, 0.16), Color(0.95, 0.93, 0.90), 0.55)
	var tower_mat := MaterialLibrary.get_pbr("facade_tower", Vector3(0.14, 0.14, 0.14), Color(0.92, 0.94, 0.96), 0.45, 0.20)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.86, 0.85, 0.82), 0.84)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.68, 0.48, 0.34), 0.72)

	# Taman Kota Public Park (West half of NE block)
	_add_box(ne, Vector3(24.0, 0.05, 42.0), Vector3(24.0, 0.17, -33.0), grass, false)
	# Cross-shaped paved park walkways
	_add_box(ne, Vector3(4.0, 0.06, 42.0), Vector3(24.0, 0.18, -33.0), plaza, false)
	_add_box(ne, Vector3(24.0, 0.06, 4.0), Vector3(24.0, 0.18, -33.0), plaza, false)
	# Park gazebo in center
	_add_cyl(ne, 3.6, 3.8, 0.32, Vector3(24.0, 0.32, -33.0), plaza, true, 8)
	_add_cyl(ne, 0.2, 4.2, 1.8, Vector3(24.0, 4.3, -33.0), MaterialLibrary.get_pbr("roof_tile"), false, 8)
	for ang in [0, 60, 120, 180, 240, 300]:
		var r := deg_to_rad(float(ang))
		_add_cyl(ne, 0.12, 0.12, 3.0, Vector3(24.0 + cos(r) * 3.1, 1.98, -33.0 + sin(r) * 3.1), wood, true, 6)

	# Park benches
	for bz in [-22.0, -44.0]:
		_add_box(ne, Vector3(2.2, 0.48, 0.65), Vector3(19.5, 0.42, bz), wood, true)
		_add_box(ne, Vector3(2.2, 0.55, 0.12), Vector3(19.5, 0.82, bz - 0.28), wood, false)

	# Inspectable District Notice Board at Park Entrance
	var board := InspectInteractable.new()
	board.position = Vector3(15.0, 0.18, -14.5)
	board.display_name = "Simpang 87 District Map Board"
	board.inspection_text = "DISTRICTS OF SIMPANG 87:\n• Center: Bundaran & Tugu Milestone 87\n• NW: Kampung Melati (RyuDX's Residence)\n• SW: Pasar & Ruko Selatan (Warung Kopi Nusantara)\n• SE: Bengkel Motor Jaya & Parking Lot\n• NE: Taman Kota & Kantor Timur"
	board.show_marker = true
	board.marker_offset = Vector3(0.0, 2.1, 0.0)
	ne.add_child(board)
	_add_box(board, Vector3(1.8, 1.2, 0.14), Vector3(0.0, 1.4, 0.0), wood, true)
	_add_box(board, Vector3(0.12, 1.6, 0.12), Vector3(-0.8, 0.8, 0.0), conc, true)
	_add_box(board, Vector3(0.12, 1.6, 0.12), Vector3(0.8, 0.8, 0.0), conc, true)

	# Mid-rise Commercial Office Buildings (East half of NE block)
	_add_box(ne, Vector3(14.0, 16.0, 16.0), Vector3(47.0, 8.16, -22.0), office_mat, true)
	_add_box(ne, Vector3(14.4, 0.6, 16.4), Vector3(47.0, 16.46, -22.0), conc, false)

	_add_box(ne, Vector3(15.0, 24.0, 16.0), Vector3(47.0, 12.16, -44.0), tower_mat, true)
	_add_box(ne, Vector3(15.4, 0.8, 16.4), Vector3(47.0, 24.56, -44.0), conc, false)

# ============================================================================
# STREET FURNITURE, TREES & TROPICAL PALMS
# ============================================================================
func _build_street_furniture_and_trees() -> void:
	var props := Node3D.new()
	props.name = "StreetPropsAndVegetation"
	add_child(props)

	var pole_mat := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.45, 0.48, 0.52), 0.5, 0.7)
	var lamp_glow := MaterialLibrary.get_flat(Color(1.0, 0.90, 0.62), 0.2, 0.0, Color(1.0, 0.84, 0.48), 2.0)
	var red_sign := MaterialLibrary.get_flat(Color(0.82, 0.14, 0.14), 0.45)

	# Streetlights along main avenues (well-spaced, seated on sidewalk edge)
	for coord in [-50.0, -30.0, -14.0, 14.0, 30.0, 50.0]:
		_add_streetlight(props, Vector3(7.4, 0.16, coord), -90.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(-7.4, 0.16, coord), 90.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(coord, 0.16, 7.4), 180.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(coord, 0.16, -7.4), 0.0, pole_mat, lamp_glow)

	# Indonesian electric poles (tiang listrik) along outer ring
	for z in [-52.0, -24.0, 24.0, 52.0]:
		_add_electric_pole(props, Vector3(-58.5, 0.16, z), pole_mat)
		_add_electric_pole(props, Vector3(58.5, 0.16, z), pole_mat)

	# Traffic signs at intersections
	for sp in [Vector3(7.6, 0.16, 10.5), Vector3(-7.6, 0.16, -10.5), Vector3(10.5, 0.16, -7.6), Vector3(-10.5, 0.16, 7.6)]:
		_add_cyl(props, 0.05, 0.05, 2.6, sp + Vector3(0.0, 1.3, 0.0), pole_mat, true, 6)
		_add_cyl(props, 0.36, 0.36, 0.05, sp + Vector3(0.0, 2.5, 0.0), red_sign, false, 8)

	# Tropical Palms (classic San Andreas / Indonesian coastal silhouette)
	var palm_spots := [
		Vector3(-9.5, 0.16, -16.0), Vector3(-9.5, 0.16, -38.0),
		Vector3(9.5, 0.16, -18.0), Vector3(9.5, 0.16, -42.0),
		Vector3(-9.5, 0.16, 16.0), Vector3(-9.5, 0.16, 40.0),
		Vector3(9.5, 0.16, 18.0), Vector3(9.5, 0.16, 44.0),
		Vector3(16.0, 0.16, -9.5), Vector3(38.0, 0.16, -9.5),
		Vector3(-16.0, 0.16, 9.5), Vector3(-38.0, 0.16, 9.5),
	]
	for i in range(palm_spots.size()):
		_add_palm_tree(props, palm_spots[i], 8.5 + float(i % 3) * 1.4, float(i) * 47.0)

	# Broadleaf tropical shade trees (Kampung Melati & Taman Kota)
	var shade_spots := [
		Vector3(16.0, 0.18, -24.0), Vector3(32.0, 0.18, -24.0),
		Vector3(16.0, 0.18, -42.0), Vector3(32.0, 0.18, -42.0),
		Vector3(-32.0, 0.18, -20.0), Vector3(-14.0, 0.18, -34.0),
		Vector3(-34.0, 0.18, -46.0), Vector3(44.0, 0.18, 42.0),
		Vector3(-46.0, 0.18, 44.0), Vector3(-16.0, 0.18, 48.0),
	]
	for i in range(shade_spots.size()):
		_add_shade_tree(props, shade_spots[i], 1.0 + float(i % 3) * 0.18)

func _add_streetlight(parent: Node3D, pos: Vector3, rot_y_deg: float, pole_mat: Material, glow_mat: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = rot_y_deg
	parent.add_child(n)
	_add_cyl(n, 0.07, 0.11, 5.8, Vector3(0.0, 2.9, 0.0), pole_mat, true, 6)
	_add_box(n, Vector3(0.10, 0.10, 1.35), Vector3(0.0, 5.75, 0.62), pole_mat, false)
	_add_box(n, Vector3(0.32, 0.12, 0.55), Vector3(0.0, 5.66, 1.15), glow_mat, false)

func _add_electric_pole(parent: Node3D, pos: Vector3, pole_mat: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_add_cyl(n, 0.10, 0.15, 7.6, Vector3(0.0, 3.8, 0.0), pole_mat, true, 6)
	_add_box(n, Vector3(1.6, 0.12, 0.12), Vector3(0.0, 7.1, 0.0), pole_mat, false)
	_add_box(n, Vector3(1.2, 0.10, 0.10), Vector3(0.0, 6.5, 0.0), pole_mat, false)

func _add_palm_tree(parent: Node3D, pos: Vector3, height: float, rot_y_deg: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees.y = rot_y_deg
	parent.add_child(t)
	var bark := MaterialLibrary.get_pbr("bark", Vector3(0.6, 0.6, 0.6), Color(0.76, 0.68, 0.58), 0.90)
	var frond := MaterialLibrary.get_foliage(Color(0.24, 0.48, 0.20))
	_add_cyl(t, 0.16, 0.28, height, Vector3(0.0, height * 0.5, 0.0), bark, true, 7)
	# 6 arched palm fronds
	for i in range(6):
		var a := deg_to_rad(float(i) * 60.0)
		var f := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.08, 3.1)
		f.mesh = bm
		f.material_override = frond
		f.position = Vector3(sin(a) * 1.35, height - 0.15, cos(a) * 1.35)
		f.rotation_degrees = Vector3(24.0, float(i) * 60.0, 0.0)
		t.add_child(f)

func _add_shade_tree(parent: Node3D, pos: Vector3, scale_mul: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.scale = Vector3.ONE * scale_mul
	parent.add_child(t)
	var bark := MaterialLibrary.get_pbr("bark", Vector3(0.6, 0.6, 0.6), Color(0.66, 0.56, 0.46), 0.92)
	var leaf1 := MaterialLibrary.get_foliage(Color(0.22, 0.44, 0.18))
	var leaf2 := MaterialLibrary.get_foliage(Color(0.28, 0.50, 0.22))
	_add_cyl(t, 0.20, 0.34, 3.2, Vector3(0.0, 1.6, 0.0), bark, true, 7)
	# Multi-lobe layered canopy
	for lobe in [
		[Vector3(0.0, 4.3, 0.0), 2.2, leaf1],
		[Vector3(1.1, 3.8, 0.6), 1.6, leaf2],
		[Vector3(-1.0, 3.9, -0.7), 1.7, leaf2],
		[Vector3(0.2, 5.2, -0.3), 1.5, leaf1],
	]:
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = lobe[1]
		sm.height = lobe[1] * 1.55
		sm.radial_segments = 10
		sm.rings = 6
		s.mesh = sm
		s.material_override = lobe[2]
		s.position = lobe[0]
		t.add_child(s)

# ============================================================================
# DISTANT LANDMARKS — GUNUNG SELATAN VOLCANO & EASTERN SKYLINE
# ============================================================================
func _build_distant_landmarks() -> void:
	var dist := Node3D.new()
	dist.name = "DistantLandmarks"
	add_child(dist)

	var mtn_mat := MaterialLibrary.get_pbr("rock", Vector3(0.02, 0.02, 0.02), Color(0.56, 0.60, 0.64), 0.95)
	# Gunung Selatan volcanic peak on the southern horizon
	_add_cyl(dist, 12.0, 95.0, 98.0, Vector3(-25.0, 46.0, 225.0), mtn_mat, false, 14)
	_add_cyl(dist, 8.0, 68.0, 66.0, Vector3(72.0, 30.0, 210.0), mtn_mat, false, 12)

	# Distant eastern downtown skyline silhouettes
	var sky_mat := MaterialLibrary.get_pbr("facade_tower", Vector3(0.08, 0.08, 0.08), Color(0.72, 0.76, 0.82), 0.6)
	for b in [
		[Vector3(175, 28, -95), Vector3(18, 56, 18)],
		[Vector3(188, 38, -55), Vector3(20, 76, 20)],
		[Vector3(180, 24, -15), Vector3(16, 48, 16)],
		[Vector3(195, 34, 30), Vector3(22, 68, 22)],
	]:
		_add_box(dist, b[1], b[0], sky_mat, false)

# ============================================================================
# WORLD PICKUPS (Connected to real health/stamina/inventory events)
# ============================================================================
func _build_pickups() -> void:
	var pickups := Node3D.new()
	pickups.name = "WorldPickups"
	add_child(pickups)

	_spawn_pickup(pickups, Vector3(-17.0, 0.65, 14.5), "jamu_tonic", "Jamu Kunyit Health Tonic",
		Color(0.24, 0.82, 0.36), 35.0, 0.0)
	_spawn_pickup(pickups, Vector3(24.0, 0.65, -30.0), "kopi_energy", "Es Kopi Stamina Drink",
		Color(0.24, 0.64, 0.96), 0.0, 50.0)
	_spawn_pickup(pickups, Vector3(-16.0, 0.65, -14.0), "cassette_87", "Milestone 87 Mixtape Cassette",
		Color(0.98, 0.72, 0.20), 0.0, 25.0)
	_spawn_pickup(pickups, Vector3(15.0, 0.65, 28.0), "cash_bundle", "Street Cash Bundle",
		Color(0.32, 0.78, 0.42), 15.0, 15.0)

func _spawn_pickup(parent: Node3D, pos: Vector3, id: String, label: String,
		color: Color, heal: float, stam: float) -> void:
	var p := PickupInteractable.new()
	p.name = id
	p.position = pos
	p.item_id = id
	p.display_name = label
	p.heal_amount = heal
	p.stamina_amount = stam

	var vis := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.32, 0.32)
	mi.mesh = bm
	mi.material_override = MaterialLibrary.get_flat(color, 0.25, 0.3, color, 0.9)
	vis.add_child(mi)
	p.add_child(vis)
	p.visual_root = vis
	parent.add_child(p)
