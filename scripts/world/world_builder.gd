class_name WorldBuilder
extends Node3D
## Builds the refined Stage 1 open-world town of Simpang 87 (MILESTONE 87):
## - Balanced tropical golden-hour lighting, ACES color grading & atmospheric fog
## - Connected road grid + raised curbs + edge/center lane markings + crosswalks
## - Bundaran Simpang 87 central plaza, bollards & Tugu Milestone 87 landmark
## - Detailed multi-part Indonesian architecture (houses with eaves/stairs/shutters/walls,
##   ruko shophouses with colonnades/balconies/rolling shutters/water tanks, stepped offices)
## - Sculpted 3D palm trees & broadleaf shade trees (GLB props with natural variation)
## - Detailed Surya 87 compact sedan GLB with visible RHD interior & aligned seat
## - Urban furniture: bus stop shelter, benches, planters, trash bins, streetlights, signs

const PROP_PALM_TALL := "res://assets/props/palm_tall.glb"
const PROP_PALM_CURVED := "res://assets/props/palm_curved.glb"
const PROP_SHADE_A := "res://assets/props/shade_tree_a.glb"
const PROP_SHADE_B := "res://assets/props/shade_tree_b.glb"
const PROP_SEDAN := "res://assets/props/surya87_sedan.glb"

var sky_weather: SkyWeatherController
var ocean_water: OceanWater
var world_streamer: WorldStreamer
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D

func build_world() -> void:
	_setup_sky_and_lighting()
	_setup_ocean_and_streaming()
	_build_road_network()
	_build_central_monument()
	_build_kampung_melati_nw()
	_build_pasar_ruko_sw()
	_build_bengkel_commercial_se()
	_build_taman_kota_offices_ne()
	_build_street_furniture_and_trees()
	_build_distant_landmarks()
	_build_pickups()

func bind_player(p: Node3D) -> void:
	if world_streamer:
		world_streamer.player = p
		world_streamer.force_update_for_position(p.global_position)
	if sky_weather:
		sky_weather.follow_target = p

# ============================================================================
# LIGHTING, SKY, DAY/NIGHT & WEATHER (Stage 2 SkyWeatherController)
# ============================================================================
func _setup_sky_and_lighting() -> void:
	sky_weather = SkyWeatherController.new()
	sky_weather.name = "SkyWeatherController"
	add_child(sky_weather)
	world_env = sky_weather.world_env
	sun_light = sky_weather.sun_light

func _setup_ocean_and_streaming() -> void:
	ocean_water = OceanWater.new()
	ocean_water.name = "OceanWater"
	add_child(ocean_water)
	if sky_weather:
		sky_weather.ocean_water = ocean_water
		ocean_water.set_quality(GameSettings.graphics_preset)

	world_streamer = WorldStreamer.new()
	world_streamer.name = "WorldStreamer"
	add_child(world_streamer)

# ============================================================================
# GEOMETRY & PROP HELPERS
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

func _spawn_prop_glb(parent: Node3D, path: String, pos: Vector3, rot_y_deg: float,
		scale_vec: Vector3, col_radius: float = 0.0, col_height: float = 0.0) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	holder.scale = scale_vec
	parent.add_child(holder)
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_fix_alpha_scissor_recursive(inst)
			holder.add_child(inst)
	if col_radius > 0.0 and col_height > 0.0:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = col_radius
		cy.height = col_height
		cs.shape = cy
		cs.position = Vector3(0.0, col_height * 0.5, 0.0)
		sb.add_child(cs)
		holder.add_child(sb)
	return holder

func _fix_alpha_scissor_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					var fixed := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					fixed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					fixed.alpha_scissor_threshold = 0.45
					fixed.cull_mode = BaseMaterial3D.CULL_DISABLED
					fixed.roughness = 0.86
					fixed.backlight_enabled = true
					fixed.backlight = Color(0.24, 0.34, 0.14)
					mi.set_surface_override_material(s, fixed)
	for c in node.get_children():
		_fix_alpha_scissor_recursive(c)

# ============================================================================
# CONNECTED ROAD NETWORK, CURBS, SIDEWALKS & MARKINGS (Stage 1 Simpang 87 Core)
# ============================================================================
func _build_road_network() -> void:
	var roads := Node3D.new()
	roads.name = "RoadNetwork"
	add_child(roads)

	var asphalt := MaterialLibrary.get_pbr("asphalt", Vector3(0.20, 0.20, 0.20), Color(0.38, 0.37, 0.35), 0.90)
	asphalt.normal_scale = 1.25
	var sidewalk := MaterialLibrary.get_pbr("sidewalk", Vector3(0.32, 0.32, 0.32), Color(0.74, 0.71, 0.66), 0.88)
	var curb_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.42, 0.42, 0.42), Color(0.62, 0.60, 0.56), 0.86)
	var yellow_line := MaterialLibrary.get_flat(Color(0.86, 0.66, 0.16), 0.76)
	var white_line := MaterialLibrary.get_flat(Color(0.80, 0.79, 0.74), 0.78)

	# Main N-S Avenue (Jl. Raya Selatan) & Main E-W Avenue (Jl. Merdeka)
	_add_box(roads, Vector3(12.0, 0.10, 180.0), Vector3(0.0, 0.01, 0.0), asphalt, true)
	_add_box(roads, Vector3(180.0, 0.10, 12.0), Vector3(0.0, 0.015, 0.0), asphalt, true)

	# Secondary Ring Streets at +/- 64m
	_add_box(roads, Vector3(136.0, 0.10, 8.0), Vector3(0.0, 0.01, -64.0), asphalt, true)
	_add_box(roads, Vector3(136.0, 0.10, 8.0), Vector3(0.0, 0.01, 64.0), asphalt, true)
	_add_box(roads, Vector3(8.0, 0.10, 136.0), Vector3(-64.0, 0.012, 0.0), asphalt, true)
	_add_box(roads, Vector3(8.0, 0.10, 136.0), Vector3(64.0, 0.012, 0.0), asphalt, true)

	# Raised Sidewalk quadrants + distinct raised concrete curb strips around every block
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cx: float = float(sx) * 33.0
			var cz: float = float(sz) * 33.0
			_add_box(roads, Vector3(54.0, 0.16, 54.0), Vector3(cx, 0.08, cz), sidewalk, true)
			# Crisp raised curbstone borders on inner avenue sides
			_add_box(roads, Vector3(0.32, 0.19, 54.0), Vector3(cx - float(sx) * 26.84, 0.095, cz), curb_mat, false)
			_add_box(roads, Vector3(54.0, 0.19, 0.32), Vector3(cx, 0.095, cz - float(sz) * 26.84), curb_mat, false)

	# Dashed yellow centerlines & solid white shoulder edge lines
	for i in range(-80, 84, 8):
		if abs(i) < 12:
			continue
		_add_box(roads, Vector3(0.18, 0.02, 3.6), Vector3(0.0, 0.068, float(i)), yellow_line, false)
		_add_box(roads, Vector3(3.6, 0.02, 0.18), Vector3(float(i), 0.070, 0.0), yellow_line, false)
	for side in [-5.3, 5.3]:
		_add_box(roads, Vector3(0.14, 0.02, 48.0), Vector3(side, 0.068, -36.0), white_line, false)
		_add_box(roads, Vector3(0.14, 0.02, 48.0), Vector3(side, 0.068, 36.0), white_line, false)
		_add_box(roads, Vector3(48.0, 0.02, 0.14), Vector3(-36.0, 0.070, side), white_line, false)
		_add_box(roads, Vector3(48.0, 0.02, 0.14), Vector3(36.0, 0.070, side), white_line, false)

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

	var plaza_mat := MaterialLibrary.get_pbr("plaza", Vector3(0.35, 0.35, 0.35), Color(0.88, 0.84, 0.78), 0.82)
	var conc_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.82, 0.80, 0.76), 0.84)
	var brick_mat := MaterialLibrary.get_pbr("brick", Vector3(0.4, 0.4, 0.4), Color(0.86, 0.66, 0.54), 0.86)
	var gold_mat := MaterialLibrary.get_flat(Color(0.92, 0.72, 0.22), 0.26, 0.78)
	var glow_mat := MaterialLibrary.get_flat(Color(1.0, 0.86, 0.50), 0.2, 0.0, Color(1.0, 0.74, 0.28), 1.8)
	var shrub_mat := MaterialLibrary.get_foliage(Color(0.20, 0.44, 0.16))

	# Circular roundabout plaza island + perimeter stone bollards & flowerbeds
	_add_cyl(center, 7.8, 8.0, 0.28, Vector3(0.0, 0.14, 0.0), plaza_mat, true, 28)
	for i in range(12):
		var a := deg_to_rad(float(i) * 30.0)
		_add_cyl(center, 0.14, 0.17, 0.68, Vector3(cos(a) * 7.2, 0.60, sin(a) * 7.2), conc_mat, true, 8)
	for a_deg in [45.0, 135.0, 225.0, 315.0]:
		var a := deg_to_rad(a_deg)
		_add_cyl(center, 1.0, 1.1, 0.42, Vector3(cos(a) * 4.9, 0.49, sin(a) * 4.9), brick_mat, true, 10)
		_add_cyl(center, 0.9, 0.7, 0.48, Vector3(cos(a) * 4.9, 0.88, sin(a) * 4.9), shrub_mat, false, 8)

	# Stepped monument pedestal + tapering obelisk ("Tugu Milestone 87")
	_add_box(center, Vector3(4.8, 0.55, 4.8), Vector3(0.0, 0.55, 0.0), conc_mat, true)
	_add_box(center, Vector3(3.4, 0.72, 3.4), Vector3(0.0, 1.16, 0.0), brick_mat, true)
	_add_cyl(center, 0.62, 1.15, 9.0, Vector3(0.0, 6.0, 0.0), conc_mat, true, 8)
	_add_cyl(center, 1.08, 1.08, 0.32, Vector3(0.0, 3.2, 0.0), gold_mat, false, 8)
	_add_cyl(center, 0.84, 0.84, 0.32, Vector3(0.0, 7.2, 0.0), gold_mat, false, 8)
	_add_cyl(center, 0.36, 0.70, 1.2, Vector3(0.0, 11.1, 0.0), glow_mat, false, 8)
	_add_cyl(center, 0.05, 0.52, 1.4, Vector3(0.0, 12.4, 0.0), gold_mat, false, 8)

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
# 2. KAMPUNG MELATI (NW RESIDENTIAL DISTRICT)
# ============================================================================
func _build_kampung_melati_nw() -> void:
	var nw := Node3D.new()
	nw.name = "KampungMelati_NW"
	add_child(nw)

	var grass_mat := MaterialLibrary.get_pbr("grass", Vector3(0.15, 0.15, 0.15), Color(0.76, 0.84, 0.70), 0.92)
	var gravel_mat := MaterialLibrary.get_pbr("gravel", Vector3(0.3, 0.3, 0.3), Color(0.78, 0.76, 0.72), 0.92)
	var wall_fence := MaterialLibrary.get_pbr("brick", Vector3(0.4, 0.4, 0.4), Color(0.84, 0.74, 0.66), 0.88)

	_add_box(nw, Vector3(46.0, 0.04, 46.0), Vector3(-33.0, 0.17, -33.0), grass_mat, false)

	_build_indonesian_house(nw, Vector3(-21.0, 0.18, -21.0), Vector3(11.0, 4.2, 9.0),
		Color(0.92, 0.86, 0.76), 0.0, true, "RyuDX's House Door")
	_build_indonesian_house(nw, Vector3(-42.0, 0.18, -21.0), Vector3(10.0, 3.9, 8.5),
		Color(0.78, 0.86, 0.80), 0.0, false)
	_build_indonesian_house(nw, Vector3(-22.0, 0.18, -42.0), Vector3(12.0, 4.5, 9.5),
		Color(0.90, 0.80, 0.72), 180.0, false)

	# Empty gravel lot with brick perimeter wall & pillar caps
	_add_box(nw, Vector3(16.0, 0.06, 15.0), Vector3(-44.0, 0.19, -43.0), gravel_mat, false)
	_add_box(nw, Vector3(16.0, 1.3, 0.35), Vector3(-44.0, 0.83, -50.5), wall_fence, true)
	_add_box(nw, Vector3(0.35, 1.3, 15.0), Vector3(-52.0, 0.83, -43.0), wall_fence, true)

func _build_indonesian_house(parent: Node3D, pos: Vector3, size: Vector3, wall_tint: Color,
		rot_y_deg: float, with_openable_door: bool, door_label: String = "House Door") -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation_degrees.y = rot_y_deg
	parent.add_child(h)

	var plaster := MaterialLibrary.get_pbr("plaster", Vector3(0.35, 0.35, 0.35), wall_tint, 0.86)
	var trim_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.4, 0.4, 0.4), Color(0.86, 0.84, 0.80), 0.82)
	var roof_mat := MaterialLibrary.get_pbr("roof_tile", Vector3(0.45, 0.45, 0.45), Color(0.86, 0.56, 0.42), 0.80)
	var wood_mat := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.58, 0.42, 0.28), 0.72)
	var glass_mat := MaterialLibrary.get_flat(Color(0.14, 0.24, 0.34), 0.14, 0.40)
	var tile_floor := MaterialLibrary.get_pbr("tiles", Vector3(0.6, 0.6, 0.6), Color(0.88, 0.86, 0.82), 0.55)
	var ac_mat := MaterialLibrary.get_flat(Color(0.84, 0.85, 0.84), 0.55, 0.2)

	# Raised tiled veranda + front entrance steps
	_add_box(h, Vector3(size.x + 1.4, 0.32, size.z + 2.8), Vector3(0.0, 0.16, 0.7), tile_floor, true)
	_add_box(h, Vector3(2.4, 0.16, 0.8), Vector3(0.0, 0.08, size.z * 0.5 + 2.3), trim_mat, true)
	# Foundation plinth & main house volume
	_add_box(h, Vector3(size.x + 0.25, 0.45, size.z + 0.25), Vector3(0.0, 0.50, 0.0), trim_mat, false)
	_add_box(h, size, Vector3(0.0, 0.32 + size.y * 0.5, 0.0), plaster, true)
	# Overhanging roof eave soffit & wooden fascia trim
	_add_box(h, Vector3(size.x + 2.0, 0.16, size.z + 3.2), Vector3(0.0, 0.32 + size.y + 0.06, 0.45), wood_mat, false)
	var roof_mi := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(size.x + 2.1, 2.35, size.z + 3.3)
	roof_mi.mesh = prism
	roof_mi.material_override = roof_mat
	roof_mi.position = Vector3(0.0, 0.32 + size.y + 1.24, 0.45)
	h.add_child(roof_mi)

	# Veranda columns with stone bases + low porch railing wall
	for px in [-size.x * 0.45, size.x * 0.45]:
		_add_box(h, Vector3(0.30, size.y, 0.30), Vector3(px, 0.32 + size.y * 0.5, size.z * 0.5 + 1.65), trim_mat, true)
		_add_box(h, Vector3(0.42, 0.55, 0.42), Vector3(px, 0.60, size.z * 0.5 + 1.65), MaterialLibrary.get_pbr("brick"), false)

	# Framed multi-pane windows with wooden shutters & sills
	for wx in [-size.x * 0.29, size.x * 0.29]:
		_add_box(h, Vector3(1.62, 1.42, 0.16), Vector3(wx, 2.15, size.z * 0.5 + 0.06), wood_mat, false)
		_add_box(h, Vector3(1.42, 1.22, 0.18), Vector3(wx, 2.15, size.z * 0.5 + 0.07), glass_mat, false)
		_add_box(h, Vector3(0.08, 1.24, 0.20), Vector3(wx, 2.15, size.z * 0.5 + 0.08), wood_mat, false)
		_add_box(h, Vector3(1.78, 0.14, 0.28), Vector3(wx, 1.40, size.z * 0.5 + 0.12), trim_mat, false)

	# Outdoor AC unit mounted on side wall
	_add_box(h, Vector3(0.38, 0.62, 0.82), Vector3(size.x * 0.5 + 0.20, 2.6, 0.8), ac_mat, false)

	# Door frame + openable door or static framed door
	_add_box(h, Vector3(1.30, 2.42, 0.18), Vector3(0.0, 1.53, size.z * 0.5 + 0.05), wood_mat, false)
	if with_openable_door:
		_add_openable_door(h, Vector3(-0.55, 0.32, size.z * 0.5 + 0.14), wood_mat, door_label)
	else:
		_add_box(h, Vector3(1.10, 2.25, 0.12), Vector3(0.0, 1.44, size.z * 0.5 + 0.08), wood_mat, false)

func _add_openable_door(parent: Node3D, hinge_pos: Vector3, mat: Material, label: String) -> void:
	var frame := Node3D.new()
	frame.position = hinge_pos
	parent.add_child(frame)

	var hinge := Node3D.new()
	hinge.name = "DoorHinge"
	frame.add_child(hinge)

	_add_box(hinge, Vector3(1.10, 2.25, 0.10), Vector3(0.55, 1.125, 0.0), mat, true)
	var handle_mat := MaterialLibrary.get_flat(Color(0.86, 0.72, 0.26), 0.25, 0.82)
	_add_box(hinge, Vector3(0.14, 0.06, 0.18), Vector3(0.95, 1.05, 0.06), handle_mat, false)

	var inter := DoorInteractable.new()
	inter.name = "DoorInteractable"
	inter.position = Vector3(0.55, 1.0, 0.45)
	inter.show_marker = true
	inter.marker_offset = Vector3(0.0, 1.45, 0.0)
	frame.add_child(inter)
	inter.setup_door(hinge, label)

# ============================================================================
# 3. PASAR & RUKO SELATAN (SW COMMERCIAL BLOCK)
# ============================================================================
func _build_pasar_ruko_sw() -> void:
	var sw := Node3D.new()
	sw.name = "PasarRuko_SW"
	add_child(sw)

	_build_ruko(sw, Vector3(-19.0, 0.16, 22.0), Color(0.90, 0.84, 0.72), Color(0.72, 0.20, 0.16),
		"WARUNG KOPI NUSANTARA", true)
	_build_ruko(sw, Vector3(-31.0, 0.16, 22.0), Color(0.80, 0.86, 0.88), Color(0.14, 0.42, 0.58),
		"TOKO KELONTONG 87", false)
	_build_ruko(sw, Vector3(-43.0, 0.16, 22.0), Color(0.88, 0.80, 0.74), Color(0.18, 0.48, 0.28),
		"APOTEK SELATAN", false)

	# Street food stall (gerobak / warung tenda)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.5, 0.5, 0.5), Color(0.78, 0.80, 0.84), 0.62, 0.38)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.64, 0.46, 0.30), 0.75)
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

	var plaster := MaterialLibrary.get_pbr("plaster", Vector3(0.3, 0.3, 0.3), wall_tint, 0.85)
	var tile := MaterialLibrary.get_pbr("tiles", Vector3(0.5, 0.5, 0.5), Color(0.90, 0.89, 0.85), 0.55)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.4, 0.4, 0.4), Color(0.72, 0.75, 0.80), 0.62, 0.34)
	var metal := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.38, 0.42, 0.46), 0.48, 0.65)
	var awning := MaterialLibrary.get_flat(awning_color, 0.72)
	var glass := MaterialLibrary.get_flat(Color(0.14, 0.24, 0.32), 0.14, 0.38)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.58, 0.40, 0.26), 0.72)
	var tank_mat := MaterialLibrary.get_flat(Color(0.86, 0.44, 0.12), 0.45)

	# Ground-floor recessed shopfront + 2nd-story cantilevered overhang
	_add_box(r, Vector3(10.5, 3.6, 9.6), Vector3(0.0, 1.8, 0.7), plaster, true)
	_add_box(r, Vector3(10.6, 4.2, 11.2), Vector3(0.0, 5.7, 0.0), plaster, true)
	# Colonnade pillars along front emperan
	for px in [-4.9, 4.9]:
		_add_box(r, Vector3(0.45, 3.6, 0.45), Vector3(px, 1.8, -5.2), tile, true)
	# Ribbed rolling shutter / shopfront facade + tiled trim
	_add_box(r, Vector3(9.4, 3.2, 0.14), Vector3(0.0, 1.6, -4.15), zinc, false)
	# Angled colored awning
	var awn := _add_box(r, Vector3(10.4, 0.18, 2.4), Vector3(0.0, 3.45, -6.4), awning, false)
	awn.rotation_degrees.x = -12.0
	# 2nd floor balcony slab + metal railing
	_add_box(r, Vector3(10.6, 0.22, 1.3), Vector3(0.0, 3.75, -6.1), tile, false)
	_add_box(r, Vector3(10.4, 0.08, 0.08), Vector3(0.0, 4.65, -6.65), metal, false)
	for rx in [-4.8, -2.4, 0.0, 2.4, 4.8]:
		_add_box(r, Vector3(0.07, 0.90, 0.07), Vector3(rx, 4.22, -6.65), metal, false)
	# Upstairs framed windows
	for wx in [-3.1, 0.0, 3.1]:
		_add_box(r, Vector3(2.0, 1.8, 0.16), Vector3(wx, 5.7, -5.62), metal, false)
		_add_box(r, Vector3(1.8, 1.6, 0.18), Vector3(wx, 5.7, -5.64), glass, false)
	# Parapet roof + Indonesian rooftop orange water tank (toren air)
	_add_box(r, Vector3(10.9, 0.55, 11.4), Vector3(0.0, 8.05, 0.0), zinc, true)
	_add_cyl(r, 0.58, 0.62, 1.35, Vector3(3.4, 8.95, 2.8), tank_mat, false, 10)

	# 3D signboard mounted cleanly on balcony front fascia
	_add_box(r, Vector3(7.6, 0.92, 0.14), Vector3(0.0, 4.18, -6.76), awning, false)
	var lbl := Label3D.new()
	lbl.text = sign_text
	lbl.font_size = 40
	lbl.pixel_size = 0.013
	lbl.modulate = Color(1.0, 0.96, 0.86)
	lbl.outline_size = 8
	lbl.position = Vector3(0.0, 4.18, -6.88)
	lbl.rotation_degrees.y = 180.0
	r.add_child(lbl)

	if with_openable_door:
		var door_holder := Node3D.new()
		door_holder.position = Vector3(0.55, 0.0, -4.28)
		door_holder.rotation_degrees.y = 180.0
		r.add_child(door_holder)
		_add_openable_door(door_holder, Vector3.ZERO, wood, "Warung Kopi Door")

# ============================================================================
# 4. BENGKEL MOTOR JAYA & SCULPTED SURYA 87 SEDAN (SE BLOCK)
# ============================================================================
func _build_bengkel_commercial_se() -> void:
	var se := Node3D.new()
	se.name = "BengkelCommercial_SE"
	add_child(se)

	var conc_worn := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.25, 0.25, 0.25), Color(0.72, 0.71, 0.68), 0.90)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.45, 0.45, 0.45), Color(0.68, 0.72, 0.76), 0.60, 0.38)
	var metal := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.48, 0.52, 0.56), 0.45, 0.68)
	var paint_blue := MaterialLibrary.get_flat(Color(0.14, 0.32, 0.52), 0.74)

	_add_box(se, Vector3(44.0, 0.05, 44.0), Vector3(33.0, 0.17, 33.0), conc_worn, false)

	# Bengkel workshop structure with open front bay
	_add_box(se, Vector3(14.0, 4.6, 9.0), Vector3(28.0, 2.46, 26.5), paint_blue, true)
	_add_box(se, Vector3(15.4, 0.35, 13.5), Vector3(28.0, 4.92, 24.8), zinc, true)
	for px in [21.2, 28.0, 34.8]:
		_add_box(se, Vector3(0.32, 4.6, 0.32), Vector3(px, 2.46, 18.6), metal, true)

	var lbl := Label3D.new()
	lbl.text = "BENGKEL MOTOR JAYA"
	lbl.font_size = 48
	lbl.pixel_size = 0.015
	lbl.modulate = Color(1.0, 0.86, 0.32)
	lbl.outline_size = 10
	lbl.position = Vector3(28.0, 4.35, 18.3)
	lbl.rotation_degrees.y = 180.0
	se.add_child(lbl)

	var bench := InspectInteractable.new()
	bench.position = Vector3(23.0, 0.20, 19.5)
	bench.display_name = "Mechanic Toolbench"
	bench.inspection_text = "Wrenches, spark plugs, and blueprints for tuning local motorbikes and sedans. Vehicle upgrades arrive in Stage 4."
	se.add_child(bench)
	_add_box(bench, Vector3(2.2, 0.95, 0.9), Vector3(0.0, 0.475, 0.0), metal, true)

	var white := MaterialLibrary.get_flat(Color(0.88, 0.88, 0.86), 0.72)
	for px in [16.0, 20.0, 24.0, 28.0]:
		_add_box(se, Vector3(0.14, 0.02, 5.2), Vector3(px, 0.20, 44.0), white, false)

	_build_parked_sedan(se, Vector3(18.0, 0.19, 17.5), 18.0)

func _build_parked_sedan(parent: Node3D, pos: Vector3, rot_y_deg: float) -> void:
	var car := VehicleInteractable.new()
	car.name = "Surya87Sedan"
	car.display_name = "Surya 87 Sedan"
	car.position = pos
	car.rotation_degrees.y = rot_y_deg
	parent.add_child(car)

	if ResourceLoader.exists(PROP_SEDAN):
		var packed := load(PROP_SEDAN) as PackedScene
		if packed:
			var inst := packed.instantiate()
			inst.name = "SedanModel"
			_enhance_vehicle_materials(inst)
			car.add_child(inst)

	# Clean solid collision box on layer 5 (vehicle = bitmask 16)
	var body := StaticBody3D.new()
	body.collision_layer = 16
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.86, 1.38, 4.30)
	col.shape = box
	col.position = Vector3(0.0, 0.76, 0.0)
	body.add_child(col)
	car.add_child(body)

	# Indonesian Right-Hand Drive seat aligned inside cabin below 1.44m roof
	var seat := Node3D.new()
	seat.position = Vector3(-0.38, 0.04, 0.05)
	car.add_child(seat)
	car.seat_marker = seat

	var exit_m := Node3D.new()
	exit_m.position = Vector3(-1.80, 0.05, 0.05)
	car.add_child(exit_m)
	car.exit_marker = exit_m

func _enhance_vehicle_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var mname := bm.resource_name.to_lower()
					if mname.contains("paint"):
						bm.albedo_color = Color(0.46, 0.07, 0.09)
						bm.metallic = 0.52
						bm.roughness = 0.20
						bm.clearcoat_enabled = true
						bm.clearcoat = 0.92
						bm.clearcoat_roughness = 0.12
					elif mname.contains("chrome") or mname.contains("rim"):
						bm.albedo_color = Color(0.84, 0.86, 0.88)
						bm.metallic = 0.92
						bm.roughness = 0.18
					elif mname.contains("glass"):
						bm.albedo_color = Color(0.06, 0.09, 0.12, 0.68)
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						bm.metallic = 0.28
						bm.roughness = 0.06
					elif mname.contains("tire"):
						bm.albedo_color = Color(0.09, 0.09, 0.10)
						bm.metallic = 0.0
						bm.roughness = 0.92
					elif mname.contains("headlight"):
						bm.albedo_color = Color(1.0, 0.95, 0.82)
						bm.roughness = 0.14
						bm.emission_enabled = true
						bm.emission = Color(1.0, 0.90, 0.66)
						bm.emission_energy_multiplier = 1.6
					elif mname.contains("taillight"):
						bm.albedo_color = Color(0.92, 0.16, 0.06)
						bm.roughness = 0.18
						bm.emission_enabled = true
						bm.emission = Color(1.0, 0.26, 0.06)
						bm.emission_energy_multiplier = 2.0
					mi.set_surface_override_material(s, bm)
	for c in node.get_children():
		_enhance_vehicle_materials(c)

# ============================================================================
# 5. TAMAN KOTA & KANTOR TIMUR (NE BLOCK)
# ============================================================================
func _build_taman_kota_offices_ne() -> void:
	var ne := Node3D.new()
	ne.name = "TamanKotaOffices_NE"
	add_child(ne)

	var grass := MaterialLibrary.get_pbr("grass", Vector3(0.15, 0.15, 0.15), Color(0.76, 0.84, 0.70), 0.90)
	var plaza := MaterialLibrary.get_pbr("plaza", Vector3(0.35, 0.35, 0.35), Color(0.88, 0.84, 0.78), 0.82)
	var office_mat := MaterialLibrary.get_pbr("facade_office", Vector3(0.16, 0.16, 0.16), Color(0.90, 0.88, 0.84), 0.55)
	var tower_mat := MaterialLibrary.get_pbr("facade_tower", Vector3(0.14, 0.14, 0.14), Color(0.86, 0.88, 0.92), 0.45, 0.22)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.80, 0.79, 0.76), 0.84)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.5, 0.5, 0.5), Color(0.62, 0.44, 0.30), 0.72)
	var metal := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.42, 0.45, 0.48), 0.48, 0.65)

	# Taman Kota Public Park
	_add_box(ne, Vector3(24.0, 0.05, 42.0), Vector3(24.0, 0.17, -33.0), grass, false)
	_add_box(ne, Vector3(4.0, 0.06, 42.0), Vector3(24.0, 0.18, -33.0), plaza, false)
	_add_box(ne, Vector3(24.0, 0.06, 4.0), Vector3(24.0, 0.18, -33.0), plaza, false)
	# Park gazebo
	_add_cyl(ne, 3.6, 3.8, 0.32, Vector3(24.0, 0.32, -33.0), plaza, true, 8)
	_add_cyl(ne, 0.2, 4.2, 1.8, Vector3(24.0, 4.3, -33.0), MaterialLibrary.get_pbr("roof_tile"), false, 8)
	for ang in [0, 60, 120, 180, 240, 300]:
		var r := deg_to_rad(float(ang))
		_add_cyl(ne, 0.12, 0.12, 3.0, Vector3(24.0 + cos(r) * 3.1, 1.98, -33.0 + sin(r) * 3.1), wood, true, 6)

	for bz in [-22.0, -44.0]:
		_add_box(ne, Vector3(2.2, 0.48, 0.65), Vector3(19.5, 0.42, bz), wood, true)
		_add_box(ne, Vector3(2.2, 0.55, 0.12), Vector3(19.5, 0.82, bz - 0.28), wood, false)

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

	# Stepped Mid-Rise Office Building 1 (with floor ledges, entrance canopy & rooftop HVAC)
	_add_box(ne, Vector3(14.0, 16.0, 16.0), Vector3(47.0, 8.16, -22.0), office_mat, true)
	for fy in [4.2, 8.2, 12.2, 16.3]:
		_add_box(ne, Vector3(14.6, 0.38, 16.6), Vector3(47.0, fy, -22.0), conc, false)
	_add_box(ne, Vector3(3.4, 0.28, 6.2), Vector3(38.6, 3.6, -22.0), metal, false) # Entrance canopy
	_add_box(ne, Vector3(4.2, 1.6, 5.2), Vector3(47.0, 17.2, -22.0), metal, false) # Rooftop HVAC

	# Stepped Mid-Rise Office Tower 2 (podium + upper setback + floor bands)
	_add_box(ne, Vector3(15.2, 6.0, 16.4), Vector3(47.0, 3.16, -44.0), conc, true)
	_add_box(ne, Vector3(13.6, 18.0, 14.4), Vector3(47.0, 15.16, -44.0), tower_mat, true)
	for fy in [6.3, 12.2, 18.2, 24.3]:
		_add_box(ne, Vector3(14.2, 0.42, 15.0), Vector3(47.0, fy, -44.0), conc, false)
	_add_box(ne, Vector3(5.0, 2.2, 5.0), Vector3(47.0, 25.5, -44.0), metal, false)

# ============================================================================
# STREET FURNITURE, BUS STOP & SCULPTED 3D VEGETATION
# ============================================================================
func _build_street_furniture_and_trees() -> void:
	var props := Node3D.new()
	props.name = "StreetPropsAndVegetation"
	add_child(props)

	var pole_mat := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.42, 0.45, 0.48), 0.5, 0.7)
	var lamp_glow := MaterialLibrary.get_flat(Color(1.0, 0.88, 0.58), 0.2, 0.0, Color(1.0, 0.80, 0.42), 1.8)
	var red_sign := MaterialLibrary.get_flat(Color(0.80, 0.14, 0.14), 0.45)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.4, 0.4, 0.4), Color(0.80, 0.78, 0.74), 0.85)
	var shrub := MaterialLibrary.get_foliage(Color(0.20, 0.42, 0.16))

	# Streetlights along main avenues
	for coord in [-50.0, -30.0, -14.0, 14.0, 30.0, 50.0]:
		_add_streetlight(props, Vector3(7.4, 0.16, coord), -90.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(-7.4, 0.16, coord), 90.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(coord, 0.16, 7.4), 180.0, pole_mat, lamp_glow)
		_add_streetlight(props, Vector3(coord, 0.16, -7.4), 0.0, pole_mat, lamp_glow)

	# Roadside Halte (Bus Stop Shelter) on Jl. Raya Selatan East Side
	var halte := Node3D.new()
	halte.position = Vector3(8.8, 0.16, -24.0)
	props.add_child(halte)
	_add_box(halte, Vector3(1.8, 0.14, 4.4), Vector3(0.0, 2.55, 0.0), MaterialLibrary.get_flat(Color(0.14, 0.36, 0.62), 0.5), true)
	_add_box(halte, Vector3(0.12, 2.4, 4.0), Vector3(0.75, 1.25, 0.0), conc, true)
	_add_box(halte, Vector3(0.55, 0.45, 3.2), Vector3(0.35, 0.28, 0.0), MaterialLibrary.get_pbr("wood"), true)

	# Roadside concrete planter boxes & trash bins
	for bp in [Vector3(-8.4, 0.16, 18.0), Vector3(-8.4, 0.16, -18.0), Vector3(8.4, 0.16, 20.0), Vector3(8.4, 0.16, -14.0)]:
		_add_box(props, Vector3(1.1, 0.55, 1.8), bp + Vector3(0.0, 0.28, 0.0), conc, true)
		_add_box(props, Vector3(0.85, 0.42, 1.5), bp + Vector3(0.0, 0.68, 0.0), shrub, false)
		_add_cyl(props, 0.22, 0.20, 0.72, bp + Vector3(0.0, 0.36, 1.5), pole_mat, true, 8)

	# Indonesian electric poles (tiang listrik) along outer ring
	for z in [-52.0, -24.0, 24.0, 52.0]:
		_add_electric_pole(props, Vector3(-58.5, 0.16, z), pole_mat)
		_add_electric_pole(props, Vector3(58.5, 0.16, z), pole_mat)

	# Traffic signs at intersections
	for sp in [Vector3(7.6, 0.16, 10.5), Vector3(-7.6, 0.16, -10.5), Vector3(10.5, 0.16, -7.6), Vector3(-10.5, 0.16, 7.6)]:
		_add_cyl(props, 0.05, 0.05, 2.6, sp + Vector3(0.0, 1.3, 0.0), pole_mat, true, 6)
		_add_cyl(props, 0.36, 0.36, 0.05, sp + Vector3(0.0, 2.5, 0.0), red_sign, false, 8)

	# Sculpted Tropical Palms (alternating palm_tall & palm_curved with natural height/yaw variation)
	var palm_spots := [
		Vector3(-9.5, 0.16, -16.0), Vector3(-9.5, 0.16, -38.0),
		Vector3(9.5, 0.16, -18.0), Vector3(9.5, 0.16, -42.0),
		Vector3(-9.5, 0.16, 16.0), Vector3(-9.5, 0.16, 40.0),
		Vector3(9.5, 0.16, 18.0), Vector3(9.5, 0.16, 44.0),
		Vector3(16.0, 0.16, -9.5), Vector3(38.0, 0.16, -9.5),
		Vector3(-16.0, 0.16, 9.5), Vector3(-38.0, 0.16, 9.5),
	]
	for i in range(palm_spots.size()):
		var p_path := PROP_PALM_TALL if (i % 2 == 0) else PROP_PALM_CURVED
		var sc := 0.88 + float(i % 4) * 0.10
		_spawn_prop_glb(props, p_path, palm_spots[i], float(i) * 53.0, Vector3(sc, sc, sc), 0.28, 4.5)

	# Sculpted Broadleaf Tropical Shade Trees (varied species A/B & scale)
	var shade_spots := [
		Vector3(16.0, 0.18, -24.0), Vector3(32.0, 0.18, -24.0),
		Vector3(16.0, 0.18, -42.0), Vector3(32.0, 0.18, -42.0),
		Vector3(-32.0, 0.18, -20.0), Vector3(-14.0, 0.18, -34.0),
		Vector3(-34.0, 0.18, -46.0), Vector3(44.0, 0.18, 42.0),
		Vector3(-46.0, 0.18, 44.0), Vector3(-16.0, 0.18, 48.0),
	]
	for i in range(shade_spots.size()):
		var s_path := PROP_SHADE_A if (i % 2 == 0) else PROP_SHADE_B
		var sc := 0.90 + float(i % 3) * 0.14
		_spawn_prop_glb(props, s_path, shade_spots[i], float(i) * 71.0, Vector3(sc, sc, sc), 0.34, 3.2)

func _add_streetlight(parent: Node3D, pos: Vector3, rot_y_deg: float, pole_mat: Material, _glow_mat: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = rot_y_deg
	parent.add_child(n)
	_add_cyl(n, 0.07, 0.11, 5.8, Vector3(0.0, 2.9, 0.0), pole_mat, true, 6)
	_add_box(n, Vector3(0.10, 0.10, 1.35), Vector3(0.0, 5.75, 0.62), pole_mat, false)
	_add_box(n, Vector3(0.32, 0.12, 0.55), Vector3(0.0, 5.66, 1.15), MaterialLibrary.get_dynamic_lamp_material(), false)

func _add_electric_pole(parent: Node3D, pos: Vector3, pole_mat: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_add_cyl(n, 0.10, 0.15, 7.6, Vector3(0.0, 3.8, 0.0), pole_mat, true, 6)
	_add_box(n, Vector3(1.6, 0.12, 0.12), Vector3(0.0, 7.1, 0.0), pole_mat, false)
	_add_box(n, Vector3(1.2, 0.10, 0.10), Vector3(0.0, 6.5, 0.0), pole_mat, false)

# ============================================================================
# DISTANT LANDMARKS — SCULPTED NORTHERN & WESTERN MOUNTAIN RANGE SILHOUETTE
# ============================================================================
func _build_distant_landmarks() -> void:
	var dist := Node3D.new()
	dist.name = "DistantLandmarks"
	add_child(dist)

	var ridge_mat := StandardMaterial3D.new()
	ridge_mat.vertex_color_use_as_albedo = true
	ridge_mat.roughness = 0.95
	ridge_mat.metallic = 0.0
	ridge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Build continuous sculpted mountain ranges wrapping North, West & Far East behind the 1,320m world
	_build_mountain_arc(dist, ridge_mat, Vector3(0.0, -4.0, -785.0), 1780.0, 220.0, 148.0, 0.0)
	_build_mountain_arc(dist, ridge_mat, Vector3(-795.0, -4.0, -80.0), 1480.0, 200.0, 128.0, 90.0)
	_build_mountain_arc(dist, ridge_mat, Vector3(815.0, -4.0, -260.0), 1120.0, 180.0, 104.0, -90.0)

func _build_mountain_arc(parent: Node3D, mat: Material, center: Vector3, length: float,
		depth: float, max_h: float, rot_y_deg: float) -> void:
	var cols := 52
	var rows := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid: Array = []
	var col_grid: Array = []
	for r in range(rows + 1):
		var v_row: Array[Vector3] = []
		var c_row: Array[Color] = []
		var tz := float(r) / float(rows)
		var profile := sin(tz * PI)
		for c in range(cols + 1):
			var tx := float(c) / float(cols)
			var lx := (tx - 0.5) * length
			var lz := (tz - 0.5) * depth
			var end_fade := sin(tx * PI)
			var w1 := 0.55 + 0.45 * sin(tx * 13.5 + 0.7)
			var w2 := 0.50 + 0.50 * cos(tx * 27.0 - 1.2)
			var w3 := 0.50 + 0.50 * sin(tx * 53.0 + tz * 5.0)
			var h := max_h * profile * end_fade * (0.48 * w1 + 0.34 * w2 + 0.18 * w3)
			v_row.append(Vector3(lx, h, lz))
			var elev_t := clampf(h / maxf(max_h * 0.78, 1.0), 0.0, 1.0)
			# Deep tropical mountain forest base transitioning to cool blue-slate upper ridge
			var vc := Color(0.14, 0.24, 0.14).lerp(Color(0.24, 0.30, 0.36), elev_t)
			c_row.append(vc)
		grid.append(v_row)
		col_grid.append(c_row)

	for r in range(rows):
		for c in range(cols):
			var p00: Vector3 = grid[r][c]
			var p10: Vector3 = grid[r][c + 1]
			var p01: Vector3 = grid[r + 1][c]
			var p11: Vector3 = grid[r + 1][c + 1]
			var c00: Color = col_grid[r][c]
			var c10: Color = col_grid[r][c + 1]
			var c01: Color = col_grid[r + 1][c]
			var c11: Color = col_grid[r + 1][c + 1]

			# Outward-upward winding so normals catch sun direction naturally
			st.set_color(c00); st.add_vertex(p00)
			st.set_color(c10); st.add_vertex(p10)
			st.set_color(c01); st.add_vertex(p01)

			st.set_color(c10); st.add_vertex(p10)
			st.set_color(c11); st.add_vertex(p11)
			st.set_color(c01); st.add_vertex(p01)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "MountainRange"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = center
	mi.rotation_degrees.y = rot_y_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ============================================================================
# WORLD PICKUPS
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
