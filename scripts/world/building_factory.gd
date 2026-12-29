class_name BuildingFactory
extends RefCounted
## Modular architectural building library for MILESTONE 87 (Stage 2).
## Builds detailed, non-boxy structures with foundations, eaves, framed/glowing night windows,
## storefronts, balconies, canopies, roofs, smokestacks, fences, and solid collision.

static var _box_cache: Dictionary = {}
static var _cyl_cache: Dictionary = {}

static func clear_cache() -> void:
	_box_cache.clear()
	_cyl_cache.clear()

static func _get_box_mesh(size: Vector3) -> BoxMesh:
	var key := "%.2f_%.2f_%.2f" % [size.x, size.y, size.z]
	if _box_cache.has(key):
		return _box_cache[key]
	var bm := BoxMesh.new()
	bm.size = size
	_box_cache[key] = bm
	return bm

static func _get_cyl_mesh(top_r: float, bot_r: float, height: float, segs: int) -> CylinderMesh:
	var key := "%.2f_%.2f_%.2f_%d" % [top_r, bot_r, height, segs]
	if _cyl_cache.has(key):
		return _cyl_cache[key]
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	_cyl_cache[key] = cm
	return cm

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material,
		with_collision: bool = true, rot_y_deg: float = 0.0) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_box_mesh(size)
	mi.material_override = mat
	# Only structural/colliding building shells cast shadows; decorative trims/windows skip shadow pass!
	var is_major := with_collision or (size.x * size.y * size.z > 12.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_major else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 360.0 if is_major else 175.0
	mi.visibility_range_end_margin = 16.0

	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation_degrees.y = rot_y_deg
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		body.add_child(mi)
		parent.add_child(body)
		return body
	else:
		mi.position = pos
		mi.rotation_degrees.y = rot_y_deg
		parent.add_child(mi)
		return mi

static func _add_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, pos: Vector3,
		mat: Material, with_collision: bool = false, segs: int = 10) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_cyl_mesh(top_r, bot_r, height, segs)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if with_collision else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 320.0 if with_collision else 170.0
	mi.visibility_range_end_margin = 14.0

	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(top_r, bot_r)
		shape.height = height
		col.shape = shape
		body.add_child(col)
		body.add_child(mi)
		parent.add_child(body)
		return body
	else:
		mi.position = pos
		parent.add_child(mi)
		return mi

# ============================================================================
# 1. DOWNTOWN MEDIUM/HIGH-RISE OFFICE TOWER (Skyline landmark)
# ============================================================================
static func build_downtown_tower(parent: Node3D, pos: Vector3, width: float, depth: float,
		floors: int, rot_y_deg: float, tint: Color, sign_col: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "DowntownTower"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var total_h := float(floors) * 3.5 + 1.5
	var warm_tint := tint.lerp(Color(0.76, 0.72, 0.66), 0.34)
	var concrete_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.22, 0.22, 0.22), warm_tint, 0.84)
	var podium_mat := MaterialLibrary.get_pbr("plaster", Vector3(0.26, 0.26, 0.26), warm_tint.darkened(0.24), 0.86)
	var trim_mat := MaterialLibrary.get_flat(Color(0.20, 0.22, 0.25), 0.62, 0.22)
	var win_mat := MaterialLibrary.get_dynamic_window_material()
	var sign_mat := MaterialLibrary.get_flat(sign_col, 0.4, 0.1, sign_col, 0.75)

	# Foundation skirt (prevents floating on gentle slopes)
	_add_box(root, Vector3(width + 1.2, 2.4, depth + 1.2), Vector3(0.0, -0.8, 0.0), podium_mat, true)
	# Ground lobby podium
	_add_box(root, Vector3(width + 0.8, 4.2, depth + 0.8), Vector3(0.0, 2.1, 0.0), podium_mat, true)
	# Entrance canopy & glass doors
	_add_box(root, Vector3(width * 0.42, 0.28, 2.2), Vector3(0.0, 3.6, depth * 0.5 + 1.1), trim_mat, false)
	_add_box(root, Vector3(width * 0.36, 3.1, 0.15), Vector3(0.0, 1.55, depth * 0.5 + 0.42), win_mat, false)

	# Main tower shaft
	var shaft_h := total_h - 4.2
	_add_box(root, Vector3(width, shaft_h, depth), Vector3(0.0, 4.2 + shaft_h * 0.5, 0.0), concrete_mat, true)

	# Horizontal floor bands & glowing night window strips on front/back/sides
	for f in range(1, floors):
		var fy := 4.2 + float(f - 1) * 3.5 + 1.8
		_add_box(root, Vector3(width + 0.26, 0.30, depth + 0.26), Vector3(0.0, fy - 1.35, 0.0), trim_mat, false)
		# Front & back recessed window bands
		_add_box(root, Vector3(width * 0.86, 1.55, 0.10), Vector3(0.0, fy, depth * 0.5 + 0.03), win_mat, false)
		_add_box(root, Vector3(width * 0.86, 1.55, 0.10), Vector3(0.0, fy, -depth * 0.5 - 0.03), win_mat, false)
		# Side window bands
		_add_box(root, Vector3(0.10, 1.55, depth * 0.80), Vector3(width * 0.5 + 0.03, fy, 0.0), win_mat, false)
		_add_box(root, Vector3(0.10, 1.55, depth * 0.80), Vector3(-width * 0.5 - 0.03, fy, 0.0), win_mat, false)

	# Vertical corner pilasters for architectural depth
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(root, Vector3(0.55, shaft_h + 0.4, 0.55), Vector3(float(sx) * (width * 0.5), 4.2 + shaft_h * 0.5, float(sz) * (depth * 0.5)), trim_mat, false)

	# Rooftop parapet, penthouse mechanical box, AC units & spire
	_add_box(root, Vector3(width + 0.5, 0.9, depth + 0.5), Vector3(0.0, total_h + 0.35, 0.0), trim_mat, false)
	_add_box(root, Vector3(width * 0.44, 2.4, depth * 0.44), Vector3(-width * 0.12, total_h + 1.5, 0.0), podium_mat, false)
	_add_cyl(root, 0.05, 0.12, 4.8, Vector3(width * 0.22, total_h + 2.8, 0.0), trim_mat, false, 6)
	# Illuminated corporate roof fascia sign
	_add_box(root, Vector3(width * 0.55, 1.05, 0.24), Vector3(0.0, total_h - 0.3, depth * 0.5 + 0.26), sign_mat, false)
	return root

# ============================================================================
# 2. URBAN APARTMENT BLOCK (Balconies, railings, water tanks)
# ============================================================================
static func build_apartment_block(parent: Node3D, pos: Vector3, width: float, depth: float,
		floors: int, rot_y_deg: float, wall_tint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "ApartmentBlock"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var total_h := float(floors) * 3.1
	var wall_mat := MaterialLibrary.get_pbr("plaster", Vector3(0.3, 0.3, 0.3), wall_tint, 0.88)
	var base_mat := MaterialLibrary.get_pbr("brick", Vector3(0.35, 0.35, 0.35), Color(0.76, 0.62, 0.54), 0.90)
	var trim_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.76, 0.74, 0.70), 0.85)
	var rail_mat := MaterialLibrary.get_flat(Color(0.22, 0.24, 0.26), 0.5, 0.45)
	var win_mat := MaterialLibrary.get_dynamic_window_material()

	_add_box(root, Vector3(width + 0.6, 2.2, depth + 0.6), Vector3(0.0, -0.9, 0.0), base_mat, true)
	_add_box(root, Vector3(width, total_h, depth), Vector3(0.0, total_h * 0.5, 0.0), wall_mat, true)
	_add_box(root, Vector3(width + 0.2, 2.8, depth + 0.2), Vector3(0.0, 1.4, 0.0), base_mat, false)

	var cols := maxi(2, int(width / 4.2))
	for f in range(1, floors):
		var fy := float(f) * 3.1 + 0.1
		for c in range(cols):
			var fx := -width * 0.35 + (float(c) / float(maxi(1, cols - 1))) * width * 0.70
			# Balcony slab + metal railing
			_add_box(root, Vector3(2.8, 0.18, 1.15), Vector3(fx, fy - 0.1, depth * 0.5 + 0.55), trim_mat, false)
			_add_box(root, Vector3(2.8, 0.82, 0.08), Vector3(fx, fy + 0.36, depth * 0.5 + 1.08), rail_mat, false)
			_add_box(root, Vector3(1.6, 1.5, 0.12), Vector3(fx, fy + 1.25, depth * 0.5 + 0.04), win_mat, false)
			_add_box(root, Vector3(1.4, 1.3, 0.12), Vector3(fx, fy + 1.25, -depth * 0.5 - 0.04), win_mat, false)

	# Roof parapet + rooftop water tanks (Indonesian apartment detail)
	_add_box(root, Vector3(width + 0.45, 0.7, depth + 0.45), Vector3(0.0, total_h + 0.35, 0.0), trim_mat, false)
	var tank_mat := MaterialLibrary.get_flat(Color(0.84, 0.44, 0.16), 0.48)
	_add_cyl(root, 0.55, 0.58, 1.35, Vector3(-width * 0.24, total_h + 1.0, -depth * 0.18), tank_mat, false, 8)
	_add_cyl(root, 0.55, 0.58, 1.35, Vector3(-width * 0.08, total_h + 1.0, -depth * 0.18), tank_mat, false, 8)
	return root

# ============================================================================
# 3. SUBURBAN RESIDENTIAL HOUSE (3 roof/style variants + garage + fence + mailbox)
# ============================================================================
static func build_suburban_house(parent: Node3D, pos: Vector3, rot_y_deg: float,
		wall_tint: Color, style: int = 0) -> Node3D:
	var root := Node3D.new()
	root.name = "SuburbanHouse_%d" % style
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var w := 10.0 + float(style % 3) * 1.6
	var d := 8.6 + float((style + 1) % 2) * 1.2
	var h := 3.6 if style != 2 else 6.2
	var wall_mat := MaterialLibrary.get_pbr("plaster", Vector3(0.32, 0.32, 0.32), wall_tint, 0.88)
	var roof_mat := MaterialLibrary.get_pbr("roof_tile", Vector3(0.45, 0.45, 0.45), Color(0.86, 0.46, 0.28) if style != 1 else Color(0.42, 0.46, 0.50), 0.84)
	var wood_mat := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.68, 0.48, 0.32), 0.82)
	var concrete_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.76, 0.74, 0.70), 0.86)
	var win_mat := MaterialLibrary.get_dynamic_window_material()

	# Deep foundation plinth so house sits solidly on rolling residential hills
	_add_box(root, Vector3(w + 0.8, 2.8, d + 0.8), Vector3(0.0, -1.2, 0.0), concrete_mat, true)
	# Main house volume
	_add_box(root, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), wall_mat, true)

	# Stepped pitched roof with generous tropical eaves
	_add_box(root, Vector3(w + 1.4, 0.35, d + 1.4), Vector3(0.0, h + 0.15, 0.0), roof_mat, false)
	_add_box(root, Vector3(w * 0.76, 0.95, d * 0.76), Vector3(0.0, h + 0.75, 0.0), roof_mat, false)
	_add_box(root, Vector3(w * 0.44, 0.85, d * 0.44), Vector3(0.0, h + 1.55, 0.0), roof_mat, false)

	# Front porch awning, columns, front door & framed windows
	_add_box(root, Vector3(3.8, 0.22, 1.8), Vector3(-1.2, 2.75, d * 0.5 + 0.85), roof_mat, false)
	_add_box(root, Vector3(0.24, 2.6, 0.24), Vector3(-2.8, 1.3, d * 0.5 + 1.55), concrete_mat, true)
	_add_box(root, Vector3(0.24, 2.6, 0.24), Vector3(0.4, 1.3, d * 0.5 + 1.55), concrete_mat, true)
	_add_box(root, Vector3(1.15, 2.2, 0.14), Vector3(-1.2, 1.15, d * 0.5 + 0.04), wood_mat, false)
	_add_box(root, Vector3(1.8, 1.25, 0.12), Vector3(2.2, 1.75, d * 0.5 + 0.04), win_mat, false)
	if h > 5.0:
		_add_box(root, Vector3(2.2, 1.3, 0.12), Vector3(-1.8, 4.7, d * 0.5 + 0.04), win_mat, false)
		_add_box(root, Vector3(2.2, 1.3, 0.12), Vector3(2.0, 4.7, d * 0.5 + 0.04), win_mat, false)

	# Attached side carport/garage + driveway slab
	var gx := w * 0.5 + 1.85
	_add_box(root, Vector3(3.7, 2.9, 5.4), Vector3(gx, 1.45, -0.4), wall_mat, true)
	_add_box(root, Vector3(4.1, 0.28, 5.8), Vector3(gx, 2.98, -0.4), roof_mat, false)
	var shutter := MaterialLibrary.get_pbr("metal", Vector3(0.5, 0.5, 0.5), Color(0.68, 0.70, 0.72), 0.65, 0.4)
	_add_box(root, Vector3(2.8, 2.3, 0.12), Vector3(gx, 1.15, 2.32), shutter, false)
	_add_box(root, Vector3(3.8, 0.14, 4.8), Vector3(gx, 0.06, d * 0.5 + 2.2), concrete_mat, false)

	# Low garden fence + gate posts + mailbox
	var fence_z := d * 0.5 + 3.6
	_add_box(root, Vector3(w * 0.52, 0.95, 0.22), Vector3(-w * 0.26, 0.48, fence_z), concrete_mat, true)
	_add_box(root, Vector3(0.32, 1.35, 0.32), Vector3(0.2, 0.68, fence_z), concrete_mat, true)
	# Mailbox by driveway
	var mb_mat := MaterialLibrary.get_flat(Color(0.82, 0.24, 0.20), 0.5, 0.3)
	_add_box(root, Vector3(0.10, 1.0, 0.10), Vector3(gx - 2.1, 0.5, fence_z + 0.2), wood_mat, false)
	_add_box(root, Vector3(0.28, 0.22, 0.42), Vector3(gx - 2.1, 1.05, fence_z + 0.2), mb_mat, false)
	return root

# ============================================================================
# 4. INDUSTRIAL WAREHOUSE & FACTORY (Corrugated steel, loading dock, smokestacks)
# ============================================================================
static func build_warehouse(parent: Node3D, pos: Vector3, width: float, depth: float,
		rot_y_deg: float, is_factory: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "IndustrialFactory" if is_factory else "IndustrialWarehouse"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var h := 7.6 if is_factory else 6.4
	var wall_mat := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.22, 0.22, 0.22), Color(0.68, 0.67, 0.64), 0.90)
	var zinc_mat := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.28, 0.28, 0.28), Color(0.56, 0.60, 0.64), 0.58, 0.42)
	var door_mat := MaterialLibrary.get_pbr("metal", Vector3(0.4, 0.4, 0.4), Color(0.34, 0.42, 0.48), 0.62, 0.48)
	var stripe_mat := MaterialLibrary.get_flat(Color(0.92, 0.68, 0.12), 0.55)
	var win_mat := MaterialLibrary.get_dynamic_window_material()

	# Foundation & concrete freight loading apron
	_add_box(root, Vector3(width + 1.0, 2.2, depth + 1.0), Vector3(0.0, -0.9, 0.0), wall_mat, true)
	_add_box(root, Vector3(width, h, depth), Vector3(0.0, h * 0.5, 0.0), wall_mat, true)
	# Upper corrugated metal cladding band
	_add_box(root, Vector3(width + 0.18, h * 0.42, depth + 0.18), Vector3(0.0, h * 0.78, 0.0), zinc_mat, false)

	# Pitched or sawtooth roof
	if is_factory:
		for i in range(-1, 2):
			_add_box(root, Vector3(width + 0.6, 1.5, depth * 0.30), Vector3(0.0, h + 0.65, float(i) * depth * 0.31), zinc_mat, false)
		# Twin industrial smokestacks
		var stack_mat := MaterialLibrary.get_pbr("metal", Vector3(0.3, 0.3, 0.3), Color(0.42, 0.40, 0.38), 0.72, 0.4)
		_add_cyl(root, 0.55, 0.82, 11.5, Vector3(width * 0.34, h + 4.8, -depth * 0.28), stack_mat, false, 10)
		_add_cyl(root, 0.50, 0.74, 9.2, Vector3(width * 0.18, h + 3.8, -depth * 0.28), stack_mat, false, 10)
	else:
		_add_box(root, Vector3(width + 1.0, 0.45, depth + 1.0), Vector3(0.0, h + 0.22, 0.0), zinc_mat, false)
		_add_box(root, Vector3(width * 0.72, 1.1, depth + 0.4), Vector3(0.0, h + 0.9, 0.0), zinc_mat, false)

	# Large roll-up freight doors + loading dock + yellow hazard bumper
	for dx in [-width * 0.25, width * 0.25]:
		_add_box(root, Vector3(4.2, 4.2, 0.18), Vector3(float(dx), 2.1, depth * 0.5 + 0.06), door_mat, false)
		_add_box(root, Vector3(4.6, 0.32, 0.26), Vector3(float(dx), 4.32, depth * 0.5 + 0.14), stripe_mat, false)
	# Concrete loading dock slab
	_add_box(root, Vector3(width * 0.85, 0.45, 2.4), Vector3(0.0, 0.22, depth * 0.5 + 1.2), wall_mat, true)
	# High clerestory factory windows
	_add_box(root, Vector3(width * 0.76, 0.95, 0.10), Vector3(0.0, h - 1.0, depth * 0.5 + 0.11), win_mat, false)
	return root

# ============================================================================
# 5. GAS STATION (Canopy, fuel islands, mini-mart)
# ============================================================================
static func build_gas_station(parent: Node3D, pos: Vector3, rot_y_deg: float) -> Node3D:
	var root := Node3D.new()
	root.name = "GasStation"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.25, 0.25, 0.25), Color(0.76, 0.75, 0.72), 0.86)
	var red_trim := MaterialLibrary.get_flat(Color(0.84, 0.18, 0.16), 0.45, 0.15)
	var white_col := MaterialLibrary.get_flat(Color(0.92, 0.92, 0.90), 0.5)
	var pump_mat := MaterialLibrary.get_flat(Color(0.22, 0.28, 0.34), 0.4, 0.3)
	var win_mat := MaterialLibrary.get_dynamic_window_material()
	var lamp_mat := MaterialLibrary.get_dynamic_lamp_material()

	# Concrete forecourt pad
	_add_box(root, Vector3(18.0, 0.24, 15.0), Vector3(0.0, 0.08, 0.0), conc, true)
	# Canopy roof + red fascia + under-canopy light panels
	_add_box(root, Vector3(13.5, 0.65, 7.6), Vector3(0.0, 4.9, 1.8), white_col, false)
	_add_box(root, Vector3(13.7, 0.42, 7.8), Vector3(0.0, 5.25, 1.8), red_trim, false)
	_add_box(root, Vector3(9.0, 0.08, 2.2), Vector3(0.0, 4.54, 1.8), lamp_mat, false)
	# 4 Steel canopy pillars + 2 fuel pump islands
	for px in [-4.2, 4.2]:
		_add_box(root, Vector3(0.45, 4.7, 0.45), Vector3(float(px), 2.35, 1.8), white_col, true)
		_add_box(root, Vector3(1.1, 0.22, 3.6), Vector3(float(px), 0.22, 1.8), conc, true)
		_add_box(root, Vector3(0.65, 1.55, 0.85), Vector3(float(px), 1.0, 0.8), pump_mat, true)
		_add_box(root, Vector3(0.65, 1.55, 0.85), Vector3(float(px), 1.0, 2.8), pump_mat, true)
	# Rear convenience mini-mart
	_add_box(root, Vector3(11.0, 3.8, 5.2), Vector3(0.0, 1.9, -4.6), white_col, true)
	_add_box(root, Vector3(11.3, 0.45, 5.4), Vector3(0.0, 3.95, -4.6), red_trim, false)
	_add_box(root, Vector3(7.5, 2.2, 0.14), Vector3(0.0, 1.4, -1.95), win_mat, false)
	return root

# ============================================================================
# 6. RURAL FARM BARN & COASTAL WARUNG SHACK
# ============================================================================
static func build_farm_barn(parent: Node3D, pos: Vector3, rot_y_deg: float) -> Node3D:
	var root := Node3D.new()
	root.name = "FarmBarn"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.32, 0.32, 0.32), Color(0.68, 0.34, 0.24), 0.88)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.35, 0.35, 0.35), Color(0.58, 0.56, 0.52), 0.72, 0.32)
	var stone := MaterialLibrary.get_pbr("rock", Vector3(0.3, 0.3, 0.3), Color(0.66, 0.64, 0.60), 0.92)
	var trim := MaterialLibrary.get_flat(Color(0.88, 0.86, 0.80), 0.75)

	_add_box(root, Vector3(10.6, 2.8, 13.6), Vector3(0.0, -1.2, 0.0), stone, true)
	_add_box(root, Vector3(10.0, 4.8, 13.0), Vector3(0.0, 2.4, 0.0), wood, true)
	_add_box(root, Vector3(11.4, 0.35, 14.0), Vector3(0.0, 4.95, 0.0), zinc, false)
	_add_box(root, Vector3(7.8, 1.35, 13.4), Vector3(0.0, 5.75, 0.0), zinc, false)
	_add_box(root, Vector3(4.0, 1.15, 13.2), Vector3(0.0, 6.85, 0.0), zinc, false)
	# Barn double doors + white cross trim
	_add_box(root, Vector3(3.4, 3.2, 0.18), Vector3(0.0, 1.65, 6.54), wood, false)
	_add_box(root, Vector3(3.6, 0.16, 0.22), Vector3(0.0, 3.3, 6.56), trim, false)
	_add_box(root, Vector3(0.16, 3.2, 0.22), Vector3(-1.7, 1.65, 6.56), trim, false)
	_add_box(root, Vector3(0.16, 3.2, 0.22), Vector3(1.7, 1.65, 6.56), trim, false)
	return root

static func build_coastal_shack(parent: Node3D, pos: Vector3, rot_y_deg: float) -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalWarung"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.74, 0.58, 0.42), 0.86)
	var thatch := MaterialLibrary.get_pbr("dry_grass", Vector3(0.5, 0.5, 0.5), Color(0.78, 0.66, 0.44), 0.94)
	var deck := MaterialLibrary.get_pbr("wood", Vector3(0.35, 0.35, 0.35), Color(0.56, 0.44, 0.32), 0.88)
	var lamp := MaterialLibrary.get_dynamic_lamp_material()

	# Wooden stilt deck
	_add_box(root, Vector3(6.4, 0.24, 5.2), Vector3(0.0, 0.55, 0.0), deck, true)
	for sx in [-2.8, 2.8]:
		for sz in [-2.2, 2.2]:
			_add_box(root, Vector3(0.24, 2.2, 0.24), Vector3(float(sx), -0.4, float(sz)), deck, false)
			_add_box(root, Vector3(0.20, 2.7, 0.20), Vector3(float(sx), 1.9, float(sz)), wood, true)
	# Rear counter & open seaside pavilion
	_add_box(root, Vector3(5.8, 2.4, 0.20), Vector3(0.0, 1.8, -2.2), wood, true)
	_add_box(root, Vector3(4.6, 1.0, 0.75), Vector3(0.0, 1.15, -0.8), wood, true)
	# Sloped tropical thatch/wood roof
	_add_box(root, Vector3(7.4, 0.32, 6.2), Vector3(0.0, 3.35, 0.0), thatch, false)
	_add_box(root, Vector3(5.2, 0.75, 4.2), Vector3(0.0, 3.85, 0.0), thatch, false)
	# Warm hanging bulb
	_add_box(root, Vector3(0.24, 0.24, 0.24), Vector3(0.0, 3.05, 0.6), lamp, false)
	return root

# ============================================================================
# 7. MULTI-DECK DOWNTOWN PARKING GARAGE
# ============================================================================
static func build_parking_garage(parent: Node3D, pos: Vector3, rot_y_deg: float) -> Node3D:
	var root := Node3D.new()
	root.name = "ParkingGarage"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var conc := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.25, 0.25, 0.25), Color(0.70, 0.70, 0.68), 0.88)
	var trim := MaterialLibrary.get_flat(Color(0.22, 0.24, 0.27), 0.55, 0.3)
	var p_sign := MaterialLibrary.get_flat(Color(0.14, 0.48, 0.88), 0.4, 0.1, Color(0.18, 0.56, 1.0), 0.85)

	_add_box(root, Vector3(22.0, 1.6, 16.0), Vector3(0.0, -0.7, 0.0), conc, true)
	for deck in range(4):
		var dy := float(deck) * 3.1
		# Floor slab + low concrete perimeter barrier walls
		_add_box(root, Vector3(21.0, 0.35, 15.0), Vector3(0.0, dy + 0.18, 0.0), conc, true)
		_add_box(root, Vector3(21.0, 1.05, 0.28), Vector3(0.0, dy + 0.72, 7.36), conc, true)
		_add_box(root, Vector3(21.0, 1.05, 0.28), Vector3(0.0, dy + 0.72, -7.36), conc, true)
		_add_box(root, Vector3(0.28, 1.05, 15.0), Vector3(-10.36, dy + 0.72, 0.0), conc, true)
		_add_box(root, Vector3(0.28, 1.05, 15.0), Vector3(10.36, dy + 0.72, 0.0), conc, true)
	# Corner & center structural columns + stairwell tower
	for px in [-9.6, 0.0, 9.6]:
		for pz in [-6.8, 6.8]:
			_add_box(root, Vector3(0.65, 12.6, 0.65), Vector3(float(px), 6.3, float(pz)), trim, true)
	_add_box(root, Vector3(3.6, 13.8, 3.6), Vector3(-8.4, 6.9, -5.4), conc, true)
	# Illuminated blue "P" parking fascia sign
	_add_box(root, Vector3(4.2, 1.3, 0.24), Vector3(0.0, 10.6, 7.62), p_sign, false)
	return root

# ============================================================================
# 8. NEIGHBORHOOD PARK (Circular plaza, gazebo, benches & warm park lamps)
# ============================================================================
static func build_neighborhood_park(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "NeighborhoodPark"
	root.position = pos
	parent.add_child(root)

	var plaza := MaterialLibrary.get_pbr("plaza", Vector3(0.35, 0.35, 0.35), Color(0.84, 0.80, 0.74), 0.86)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.62, 0.44, 0.28), 0.84)
	var roof := MaterialLibrary.get_pbr("roof_tile", Vector3(0.4, 0.4, 0.4), Color(0.78, 0.38, 0.24), 0.84)
	var lamp := MaterialLibrary.get_dynamic_lamp_material()

	# Paved park cross-paths & central circular plaza
	_add_box(root, Vector3(22.0, 0.16, 2.8), Vector3(0.0, 0.08, 0.0), plaza, false)
	_add_box(root, Vector3(2.8, 0.16, 22.0), Vector3(0.0, 0.08, 0.0), plaza, false)
	_add_cyl(root, 6.4, 6.6, 0.20, Vector3(0.0, 0.10, 0.0), plaza, false, 16)
	# Central timber gazebo
	for sx in [-1.8, 1.8]:
		for sz in [-1.8, 1.8]:
			_add_box(root, Vector3(0.22, 2.8, 0.22), Vector3(float(sx), 1.5, float(sz)), wood, true)
	_add_box(root, Vector3(4.8, 0.28, 4.8), Vector3(0.0, 3.0, 0.0), roof, false)
	_add_box(root, Vector3(3.0, 0.72, 3.0), Vector3(0.0, 3.48, 0.0), roof, false)
	_add_box(root, Vector3(0.26, 0.26, 0.26), Vector3(0.0, 2.78, 0.0), lamp, false)
	# 4 Park benches facing center
	for b in [
		[Vector3(0.0, 0.42, 4.8), 0.0],
		[Vector3(0.0, 0.42, -4.8), 180.0],
		[Vector3(4.8, 0.42, 0.0), 90.0],
		[Vector3(-4.8, 0.42, 0.0), -90.0],
	]:
		_add_box(root, Vector3(2.0, 0.12, 0.55), b[0], wood, true, b[1])
		_add_box(root, Vector3(2.0, 0.45, 0.10), b[0] + Vector3(0.0, 0.25, 0.22).rotated(Vector3.UP, deg_to_rad(b[1])), wood, false, b[1])
	return root

# ============================================================================
# 9. COASTAL LIGHTHOUSE LANDMARK (Tanjung Mercusuar)
# ============================================================================
static func build_coastal_lighthouse(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalLighthouse"
	root.position = pos
	parent.add_child(root)

	var stone := MaterialLibrary.get_pbr("rock", Vector3(0.3, 0.3, 0.3), Color(0.62, 0.60, 0.56), 0.92)
	var white := MaterialLibrary.get_flat(Color(0.94, 0.93, 0.90), 0.65)
	var red := MaterialLibrary.get_flat(Color(0.84, 0.20, 0.16), 0.60)
	var dark := MaterialLibrary.get_flat(Color(0.18, 0.20, 0.24), 0.45, 0.5)
	var beacon := MaterialLibrary.get_flat(Color(1.0, 0.94, 0.68), 0.2, 0.0, Color(1.0, 0.90, 0.52), 3.2)

	# Heavy stone base plinth
	_add_cyl(root, 4.4, 5.2, 4.6, Vector3(0.0, 0.8, 0.0), stone, true, 12)
	# Striped tapered lighthouse tower (5 alternating bands, 22m tall)
	var bands := [
		[3.2, 3.6, 4.2, 4.8, white],
		[2.8, 3.2, 4.2, 9.0, red],
		[2.45, 2.8, 4.2, 13.2, white],
		[2.1, 2.45, 4.2, 17.4, red],
		[1.85, 2.1, 3.2, 21.1, white],
	]
	for b in bands:
		_add_cyl(root, b[0], b[1], b[2], Vector3(0.0, b[3], 0.0), b[4], true, 14)
	# Observation deck, lantern room & glowing beacon
	_add_cyl(root, 2.55, 2.45, 0.45, Vector3(0.0, 22.9, 0.0), dark, false, 14)
	_add_cyl(root, 1.55, 1.55, 2.3, Vector3(0.0, 24.25, 0.0), beacon, false, 12)
	_add_cyl(root, 0.15, 2.1, 1.8, Vector3(0.0, 26.3, 0.0), red, false, 12)
	# Keeper's cottage attached at base
	_add_box(root, Vector3(6.8, 3.2, 5.2), Vector3(5.6, 1.6, 0.0), white, true)
	_add_box(root, Vector3(7.4, 0.45, 5.8), Vector3(5.6, 3.4, 0.0), red, false)
	return root

# ============================================================================
# 10. INDUSTRIAL STORAGE SILOS & COMMERCIAL RUKO PLAZA
# ============================================================================
static func build_industrial_silos(parent: Node3D, pos: Vector3, rot_y_deg: float) -> Node3D:
	var root := Node3D.new()
	root.name = "IndustrialSilos"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var conc := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.25, 0.25, 0.25), Color(0.68, 0.67, 0.64), 0.90)
	var steel := MaterialLibrary.get_pbr("metal", Vector3(0.35, 0.35, 0.35), Color(0.72, 0.74, 0.76), 0.48, 0.55)
	var pipe := MaterialLibrary.get_flat(Color(0.84, 0.58, 0.14), 0.5, 0.35)

	_add_box(root, Vector3(16.0, 1.2, 9.0), Vector3(0.0, -0.4, 0.0), conc, true)
	for sx in [-4.6, 0.0, 4.6]:
		_add_cyl(root, 2.1, 2.15, 11.5, Vector3(float(sx), 5.8, 0.0), steel, true, 14)
		_add_cyl(root, 0.5, 2.15, 1.4, Vector3(float(sx), 12.2, 0.0), steel, false, 14)
	# Overhead connecting gantry & yellow pipe manifold
	_add_box(root, Vector3(11.0, 0.55, 1.4), Vector3(0.0, 11.4, 0.0), pipe, false)
	return root

static func build_commercial_plaza(parent: Node3D, pos: Vector3, rot_y_deg: float,
		accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CommercialPlaza"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wall := MaterialLibrary.get_pbr("plaster", Vector3(0.3, 0.3, 0.3), Color(0.90, 0.87, 0.80), 0.86)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.76, 0.74, 0.70), 0.86)
	var awning := MaterialLibrary.get_flat(accent, 0.58)
	var sign_mat := MaterialLibrary.get_flat(accent, 0.35, 0.1, accent, 0.75)
	var win_mat := MaterialLibrary.get_dynamic_window_material()

	_add_box(root, Vector3(18.0, 0.35, 12.5), Vector3(0.0, 0.10, 0.8), conc, true)
	_add_box(root, Vector3(16.5, 7.0, 9.8), Vector3(0.0, 3.6, -0.4), wall, true)
	# Storefront ground-floor glass bays + colored cafe awning + glowing sign
	_add_box(root, Vector3(14.0, 2.6, 0.14), Vector3(0.0, 1.6, 4.54), win_mat, false)
	_add_box(root, Vector3(15.2, 0.26, 2.1), Vector3(0.0, 3.15, 5.45), awning, false)
	_add_box(root, Vector3(13.8, 1.6, 0.14), Vector3(0.0, 5.2, 4.54), win_mat, false)
	_add_box(root, Vector3(10.5, 0.85, 0.22), Vector3(0.0, 6.75, 4.65), sign_mat, false)
	_add_box(root, Vector3(17.1, 0.6, 10.4), Vector3(0.0, 7.35, -0.4), conc, false)
	return root

# ============================================================================
# 11. CITY HALL (Balai Kota 87 — Colonnade, steps, clocktower dome & plaza)
# ============================================================================
static func build_city_hall(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CityHall"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var stone := MaterialLibrary.get_pbr("plaster", Vector3(0.24, 0.24, 0.24), Color(0.92, 0.90, 0.85), 0.82)
	var base := MaterialLibrary.get_pbr("concrete", Vector3(0.25, 0.25, 0.25), Color(0.78, 0.76, 0.72), 0.85)
	var roof := MaterialLibrary.get_pbr("roof_tile", Vector3(0.35, 0.35, 0.35), Color(0.76, 0.36, 0.22), 0.84)
	var gold := MaterialLibrary.get_flat(Color(0.92, 0.74, 0.24), 0.35, 0.65)
	var win := MaterialLibrary.get_dynamic_window_material()

	# Wide stepped civic plinth & public plaza forecourt
	_add_box(root, Vector3(36.0, 1.4, 24.0), Vector3(0.0, 0.2, 0.0), base, true)
	_add_box(root, Vector3(16.0, 0.45, 3.2), Vector3(0.0, 0.65, 12.6), base, true)
	# Central hall + symmetrical East/West wings
	_add_box(root, Vector3(30.0, 10.2, 16.0), Vector3(0.0, 5.8, -1.0), stone, true)
	_add_box(root, Vector3(31.4, 0.65, 17.2), Vector3(0.0, 11.1, -1.0), roof, false)
	# Front colonnade portico (6 grand pillars)
	for px in [-9.0, -5.4, -1.8, 1.8, 5.4, 9.0]:
		_add_cyl(root, 0.42, 0.48, 8.6, Vector3(float(px), 5.2, 8.8), stone, true, 10)
	_add_box(root, Vector3(21.5, 1.4, 4.2), Vector3(0.0, 10.1, 8.4), stone, false)
	# Front windows
	_add_box(root, Vector3(24.0, 2.2, 0.14), Vector3(0.0, 4.2, 7.05), win, false)
	_add_box(root, Vector3(24.0, 2.2, 0.14), Vector3(0.0, 8.0, 7.05), win, false)
	# Central clocktower & golden cupola dome
	_add_box(root, Vector3(6.8, 7.2, 6.8), Vector3(0.0, 14.8, -1.0), stone, true)
	_add_cyl(root, 0.6, 3.2, 3.4, Vector3(0.0, 20.1, -1.0), roof, false, 14)
	_add_cyl(root, 0.08, 0.14, 3.5, Vector3(0.0, 23.2, -1.0), gold, false, 6)
	return root

# ============================================================================
# 12. SHOPPING COMPLEX (Mall Selatan 87 — Atrium, signage, parking lot)
# ============================================================================
static func build_shopping_complex(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ShoppingComplex"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wall := MaterialLibrary.get_pbr("concrete", Vector3(0.22, 0.22, 0.22), Color(0.86, 0.84, 0.80), 0.80)
	var accent := MaterialLibrary.get_flat(Color(0.86, 0.30, 0.18), 0.48)
	var sign_m := MaterialLibrary.get_flat(Color(0.96, 0.72, 0.16), 0.35, 0.1, Color(1.0, 0.76, 0.20), 0.95)
	var win := MaterialLibrary.get_dynamic_window_material()

	_add_box(root, Vector3(34.0, 1.4, 24.0), Vector3(0.0, -0.5, 0.0), wall, true)
	_add_box(root, Vector3(32.0, 11.2, 20.0), Vector3(0.0, 5.6, 0.0), wall, true)
	# Glass atrium facade & entrance canopy
	_add_box(root, Vector3(14.0, 8.6, 1.6), Vector3(0.0, 4.6, 10.4), win, false)
	_add_box(root, Vector3(16.5, 0.45, 3.8), Vector3(0.0, 4.1, 12.2), accent, false)
	# Side retail showcase windows & illuminated mall rooftop sign
	_add_box(root, Vector3(7.5, 3.2, 0.14), Vector3(-11.2, 2.2, 10.05), win, false)
	_add_box(root, Vector3(7.5, 3.2, 0.14), Vector3(11.2, 2.2, 10.05), win, false)
	_add_box(root, Vector3(32.6, 0.8, 20.6), Vector3(0.0, 11.4, 0.0), accent, false)
	_add_box(root, Vector3(15.0, 1.8, 0.35), Vector3(0.0, 12.6, 10.2), sign_m, false)
	return root

# ============================================================================
# 13. RESIDENTIAL SCHOOL CAMPUS (SMA Harapan 87 — Courtyard, flagpole, court)
# ============================================================================
static func build_school_campus(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "SchoolCampus"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wall := MaterialLibrary.get_pbr("plaster", Vector3(0.28, 0.28, 0.28), Color(0.94, 0.91, 0.80), 0.86)
	var roof := MaterialLibrary.get_pbr("roof_tile", Vector3(0.4, 0.4, 0.4), Color(0.80, 0.36, 0.22), 0.84)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.76, 0.75, 0.72), 0.88)
	var court := MaterialLibrary.get_flat(Color(0.24, 0.46, 0.34), 0.86)
	var win := MaterialLibrary.get_dynamic_window_material()

	# Deep concrete retaining foundation plinth + courtyard + sports court
	_add_box(root, Vector3(32.0, 5.2, 28.0), Vector3(0.0, -2.4, 0.0), conc, true)
	_add_box(root, Vector3(12.0, 0.06, 8.5), Vector3(4.0, 0.23, 6.0), court, false)
	# Main 2-story classroom wing (North) + side wing (West)
	_add_box(root, Vector3(26.0, 6.8, 8.0), Vector3(0.0, 3.5, -8.5), wall, true)
	_add_box(root, Vector3(27.2, 0.45, 9.2), Vector3(0.0, 7.1, -8.5), roof, false)
	_add_box(root, Vector3(22.0, 1.3, 5.4), Vector3(0.0, 7.9, -8.5), roof, false)
	_add_box(root, Vector3(22.0, 1.4, 0.14), Vector3(0.0, 2.2, -4.44), win, false)
	_add_box(root, Vector3(22.0, 1.4, 0.14), Vector3(0.0, 5.2, -4.44), win, false)
	# West classroom wing
	_add_box(root, Vector3(7.6, 3.8, 16.0), Vector3(-9.5, 2.0, 3.0), wall, true)
	_add_box(root, Vector3(8.6, 0.45, 17.0), Vector3(-9.5, 4.1, 3.0), roof, false)
	# Courtyard flagpole
	var pole := MaterialLibrary.get_flat(Color(0.84, 0.84, 0.86), 0.4, 0.6)
	var flag_r := MaterialLibrary.get_flat(Color(0.86, 0.16, 0.16), 0.7)
	_add_cyl(root, 0.06, 0.09, 7.5, Vector3(0.0, 3.8, 0.0), pole, true, 6)
	_add_box(root, Vector3(1.4, 0.7, 0.06), Vector3(0.75, 7.1, 0.0), flag_r, false)
	return root

# ============================================================================
# 14. LOCAL / RURAL MARKET HALL & VILLAGE CENTER & AGRICULTURAL FIELD
# ============================================================================
static func build_market_hall(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "MarketHall"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var conc := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.28, 0.28, 0.28), Color(0.76, 0.74, 0.70), 0.88)
	var zinc := MaterialLibrary.get_pbr("roof_zinc", Vector3(0.32, 0.32, 0.32), Color(0.58, 0.62, 0.66), 0.64, 0.35)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.66, 0.48, 0.30), 0.85)
	var lamp := MaterialLibrary.get_dynamic_lamp_material()

	_add_box(root, Vector3(20.0, 0.35, 13.0), Vector3(0.0, 0.10, 0.0), conc, true)
	for sx in [-8.6, 0.0, 8.6]:
		for sz in [-5.2, 5.2]:
			_add_box(root, Vector3(0.32, 4.4, 0.32), Vector3(float(sx), 2.3, float(sz)), conc, true)
	_add_box(root, Vector3(21.4, 0.36, 14.2), Vector3(0.0, 4.65, 0.0), zinc, false)
	_add_box(root, Vector3(16.0, 1.1, 9.6), Vector3(0.0, 5.35, 0.0), zinc, false)
	# Interior market stalls & warm overhead lamps
	var stall_cols := [Color(0.84, 0.28, 0.20), Color(0.22, 0.56, 0.80), Color(0.26, 0.66, 0.36)]
	for i in range(3):
		var sx := -5.4 + float(i) * 5.4
		_add_box(root, Vector3(3.6, 1.0, 2.2), Vector3(sx, 0.75, 0.0), wood, true)
		_add_box(root, Vector3(3.8, 0.14, 2.6), Vector3(sx, 2.35, 0.0), MaterialLibrary.get_flat(stall_cols[i], 0.65), false)
		_add_box(root, Vector3(0.28, 0.20, 0.28), Vector3(sx, 4.35, 0.0), lamp, false)
	return root

static func build_agricultural_field(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "AgriculturalField"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var soil := MaterialLibrary.get_pbr("dirt", Vector3(0.25, 0.25, 0.25), Color(0.58, 0.46, 0.34), 0.95)
	var crop := MaterialLibrary.get_foliage(Color(0.32, 0.54, 0.22))
	var fence := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.56, 0.44, 0.30), 0.90)

	_add_box(root, Vector3(26.0, 0.20, 18.0), Vector3(0.0, 0.06, 0.0), soil, false)
	for r in range(-3, 4):
		_add_box(root, Vector3(23.5, 0.55, 1.05), Vector3(0.0, 0.40, float(r) * 2.2), crop, false)
	# Perimeter wooden farm rail fence
	_add_box(root, Vector3(26.4, 0.9, 0.16), Vector3(0.0, 0.45, -9.2), fence, true)
	_add_box(root, Vector3(26.4, 0.9, 0.16), Vector3(0.0, 0.45, 9.2), fence, true)
	return root

# ============================================================================
# 15. SCENIC OBSERVATION VIEWPOINT (Coastal Cliff & Mountain Peak)
# ============================================================================
static func build_observation_viewpoint(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ScenicViewpoint"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.35, 0.35, 0.35), Color(0.62, 0.46, 0.30), 0.86)
	var stone := MaterialLibrary.get_pbr("rock", Vector3(0.3, 0.3, 0.3), Color(0.60, 0.58, 0.54), 0.92)
	var roof := MaterialLibrary.get_pbr("roof_tile", Vector3(0.4, 0.4, 0.4), Color(0.74, 0.38, 0.24), 0.84)
	var lamp := MaterialLibrary.get_dynamic_lamp_material()

	# Stone foundation + cantilevered timber observation deck
	_add_box(root, Vector3(11.0, 3.6, 9.0), Vector3(0.0, -1.6, 0.0), stone, true)
	_add_box(root, Vector3(12.0, 0.30, 10.0), Vector3(0.0, 0.35, 0.0), wood, true)
	# Timber railings around 3 viewing sides
	_add_box(root, Vector3(12.0, 1.0, 0.16), Vector3(0.0, 0.95, 4.9), wood, true)
	_add_box(root, Vector3(0.16, 1.0, 10.0), Vector3(-5.9, 0.95, 0.0), wood, true)
	_add_box(root, Vector3(0.16, 1.0, 10.0), Vector3(5.9, 0.95, 0.0), wood, true)
	# Shade pavilion & bench
	for sx in [-2.6, 2.6]:
		for sz in [-3.2, -0.4]:
			_add_box(root, Vector3(0.22, 3.1, 0.22), Vector3(float(sx), 2.0, float(sz)), wood, true)
	_add_box(root, Vector3(6.6, 0.28, 4.2), Vector3(0.0, 3.65, -1.8), roof, false)
	_add_box(root, Vector3(0.26, 0.26, 0.26), Vector3(0.0, 3.38, -1.8), lamp, false)
	_add_box(root, Vector3(3.4, 0.14, 0.60), Vector3(0.0, 0.88, -1.8), wood, true)
	return root

# ============================================================================
# 16. SMALL MOUNTAIN RELAY FACILITY (Stasiun Relay Gunung)
# ============================================================================
static func build_mountain_facility(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "MountainFacility"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var conc := MaterialLibrary.get_pbr("concrete_worn", Vector3(0.26, 0.26, 0.26), Color(0.72, 0.72, 0.70), 0.88)
	var steel := MaterialLibrary.get_pbr("metal", Vector3(0.35, 0.35, 0.35), Color(0.68, 0.70, 0.72), 0.50, 0.55)
	var red_b := MaterialLibrary.get_flat(Color(0.95, 0.18, 0.14), 0.2, 0.0, Color(1.0, 0.18, 0.12), 2.8)
	var win := MaterialLibrary.get_dynamic_window_material()

	# Concrete highland pad + operations building
	_add_box(root, Vector3(24.0, 4.2, 18.0), Vector3(0.0, -1.9, 0.0), conc, true)
	_add_box(root, Vector3(11.0, 4.4, 8.2), Vector3(-4.2, 2.4, 0.0), conc, true)
	_add_box(root, Vector3(6.2, 1.4, 0.14), Vector3(-4.2, 2.8, 4.14), win, false)
	# Tall radio relay antenna tower with blinking red aviation beacon
	_add_cyl(root, 0.28, 1.35, 22.0, Vector3(5.8, 11.2, -2.0), steel, true, 8)
	_add_cyl(root, 0.32, 0.32, 0.45, Vector3(5.8, 22.4, -2.0), red_b, false, 8)
	# Satellite dish on roof
	_add_cyl(root, 1.6, 0.35, 0.75, Vector3(-4.2, 5.2, 0.0), steel, false, 12)
	# Helipad circle on concrete apron
	var pad_m := MaterialLibrary.get_flat(Color(0.92, 0.76, 0.18), 0.6)
	_add_cyl(root, 4.4, 4.4, 0.06, Vector3(4.8, 0.24, 4.2), pad_m, false, 18)
	return root


