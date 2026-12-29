class_name RoadNetwork
extends RefCounted
## Terrain-conforming road ribbon, sidewalk, lane marking, traffic light,
## streetlamp, and road-sign builder for Stage 2 chunks.

static func build_road_strip(parent: Node3D, p0: Vector3, p1: Vector3, width: float,
		is_dirt: bool = false, with_sidewalks: bool = false, segs: int = 12) -> Node3D:
	var holder := Node3D.new()
	holder.name = "DirtRoad" if is_dirt else "AsphaltRoad"
	parent.add_child(holder)

	var dir_xz := Vector2(p1.x - p0.x, p1.z - p0.z)
	var total_len := dir_xz.length()
	if total_len < 1.0:
		return holder
	var fwd := dir_xz / total_len
	var right := Vector2(-fwd.y, fwd.x)
	var half_w := width * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var dists: Array[float] = []

	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var cx := lerpf(p0.x, p1.x, t)
		var cz := lerpf(p0.z, p1.z, t)
		var lx := cx - right.x * half_w
		var lz := cz - right.y * half_w
		var rx := cx + right.x * half_w
		var rz := cz + right.y * half_w
		var y_center := TerrainSampler.get_height(cx, cz)
		var y_l := maxf(y_center, TerrainSampler.get_height(lx, lz)) + 0.14
		var y_r := maxf(y_center, TerrainSampler.get_height(rx, rz)) + 0.14
		left_pts.append(Vector3(lx, y_l, lz))
		right_pts.append(Vector3(rx, y_r, rz))
		dists.append(t * total_len)

	var col_faces := PackedVector3Array()
	for i in range(segs):
		var a := left_pts[i]
		var b := right_pts[i]
		var c := left_pts[i + 1]
		var d := right_pts[i + 1]
		var v0 := dists[i] * 0.14
		var v1 := dists[i + 1] * 0.14

		# Clockwise winding when viewed from +Y so face normals point UP
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v0)); st.add_vertex(a)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(c)
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(b)

		st.set_uv(Vector2(1.0, v0)); st.add_vertex(b)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(c)
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(d)

		col_faces.append(a); col_faces.append(c); col_faces.append(b)
		col_faces.append(b); col_faces.append(c); col_faces.append(d)

	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var road_mat: Material
	if is_dirt:
		var dm := MaterialLibrary.get_pbr("dirt", Vector3(0.24, 0.24, 0.24), Color(0.64, 0.54, 0.40), 0.94)
		dm.cull_mode = BaseMaterial3D.CULL_DISABLED
		road_mat = dm
	else:
		road_mat = MaterialLibrary.get_road_asphalt_material(width >= 8.0)
	mi.material_override = road_mat
	holder.add_child(mi)

	# Road collision surface
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col_faces)
	cs.shape = shape
	sb.add_child(cs)
	holder.add_child(sb)

	# Double yellow centerlines on main avenues (>= 10m), dashed yellow on secondary roads
	# Stage 3.2: Batched into a single MultiMeshInstance3D (reduces ~60 draw calls/strip to 1)
	if not is_dirt:
		var yellow := MaterialLibrary.get_flat(Color(0.86, 0.66, 0.16), 0.78)
		var dash_count := int(total_len / 9.0)
		var yaw := atan2(fwd.x, fwd.y)
		var is_wide := width >= 10.0
		var offsets: Array = [-0.22, 0.22] if is_wide else [0.0]
		var dash_xforms: Array[Transform3D] = []
		var rot_basis := Basis(Vector3.UP, yaw)
		for k in range(1, dash_count):
			var t := float(k) / float(dash_count)
			var cx := lerpf(p0.x, p1.x, t)
			var cz := lerpf(p0.z, p1.z, t)
			var cy := TerrainSampler.get_height(cx, cz) + 0.165
			for off_val in offsets:
				var off: float = float(off_val)
				dash_xforms.append(Transform3D(rot_basis, Vector3(cx + right.x * off, cy, cz + right.y * off)))
		if not dash_xforms.is_empty():
			var bm := BoxMesh.new()
			bm.size = Vector3(0.14 if is_wide else 0.20, 0.02, 7.6 if is_wide else 3.8)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = bm
			mm.instance_count = dash_xforms.size()
			for idx in range(dash_xforms.size()):
				mm.set_instance_transform(idx, dash_xforms[idx])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "RoadDashesMM"
			mmi.multimesh = mm
			mmi.material_override = yellow
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 240.0
			holder.add_child(mmi)

	# Raised urban sidewalks along both edges, gapped cleanly at cross-street intersections
	# Stage 3.2: Batched into 2 MultiMeshInstance3Ds (sidewalk + curb) & 1 StaticBody3D
	if with_sidewalks and not is_dirt:
		var sw_mat := MaterialLibrary.get_pbr("sidewalk", Vector3(0.32, 0.32, 0.32), Color(0.74, 0.71, 0.66), 0.88)
		var curb_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.42, 0.42, 0.42), Color(0.62, 0.60, 0.56), 0.86)
		var yaw := atan2(fwd.x, fwd.y)
		var rot_basis := Basis(Vector3.UP, yaw)
		var is_ns := absf(fwd.y) > absf(fwd.x)
		var cross_coords: Array = [-396.0, -264.0, -144.0, -64.0, 0.0, 64.0, 144.0] if is_ns else [-396.0, -264.0, -132.0, -64.0, 0.0, 64.0, 132.0, 264.0, 396.0]
		var sw_segs := maxi(8, int(total_len / 8.0))
		var seg_len := total_len / float(sw_segs)
		var sw_size := Vector3(2.9, 0.20, seg_len + 0.15)
		var curb_size := Vector3(0.24, 0.22, seg_len + 0.15)
		var sw_xforms: Array[Transform3D] = []
		var curb_xforms: Array[Transform3D] = []
		for side in [-1.0, 1.0]:
			var side_f := float(side)
			var curb_local_off := rot_basis * Vector3(-side_f * 1.35, 0.01, 0.0)
			for i in range(sw_segs):
				var t := (float(i) + 0.5) / float(sw_segs)
				var mid_x := lerpf(p0.x, p1.x, t)
				var mid_z := lerpf(p0.z, p1.z, t)
				if TerrainSampler.is_in_river_or_lake(mid_x, mid_z, 8.0):
					continue
				# Skip sidewalk piece if it overlaps a perpendicular arterial intersection
				var axis_val := mid_z if is_ns else mid_x
				var hits_cross := false
				for cc in cross_coords:
					if absf(axis_val - float(cc)) < 9.5:
						hits_cross = true
						break
				if hits_cross:
					continue
				var cx := mid_x + right.x * side_f * (half_w + 1.55)
				var cz := mid_z + right.y * side_f * (half_w + 1.55)
				var cy := TerrainSampler.get_height(cx, cz) + 0.11
				var sw_pos := Vector3(cx, cy, cz)
				sw_xforms.append(Transform3D(rot_basis, sw_pos))
				curb_xforms.append(Transform3D(rot_basis, sw_pos + curb_local_off))

		if not sw_xforms.is_empty():
			var sbm := BoxMesh.new()
			sbm.size = sw_size
			var sw_mm := MultiMesh.new()
			sw_mm.transform_format = MultiMesh.TRANSFORM_3D
			sw_mm.mesh = sbm
			sw_mm.instance_count = sw_xforms.size()
			for idx in range(sw_xforms.size()):
				sw_mm.set_instance_transform(idx, sw_xforms[idx])
			var sw_mmi := MultiMeshInstance3D.new()
			sw_mmi.name = "SidewalksMM"
			sw_mmi.multimesh = sw_mm
			sw_mmi.material_override = sw_mat
			sw_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sw_mmi.visibility_range_end = 280.0
			holder.add_child(sw_mmi)

			var cbm := BoxMesh.new()
			cbm.size = curb_size
			var curb_mm := MultiMesh.new()
			curb_mm.transform_format = MultiMesh.TRANSFORM_3D
			curb_mm.mesh = cbm
			curb_mm.instance_count = curb_xforms.size()
			for idx in range(curb_xforms.size()):
				curb_mm.set_instance_transform(idx, curb_xforms[idx])
			var curb_mmi := MultiMeshInstance3D.new()
			curb_mmi.name = "CurbsMM"
			curb_mmi.multimesh = curb_mm
			curb_mmi.material_override = curb_mat
			curb_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			curb_mmi.visibility_range_end = 220.0
			holder.add_child(curb_mmi)

			var sw_body := StaticBody3D.new()
			sw_body.name = "SidewalksBody"
			sw_body.collision_layer = 1
			sw_body.collision_mask = 0
			var shared_box := BoxShape3D.new()
			shared_box.size = sw_size
			for xf in sw_xforms:
				var sc := CollisionShape3D.new()
				sc.shape = shared_box
				sc.transform = xf
				sw_body.add_child(sc)
			holder.add_child(sw_body)

	return holder

static func build_bridge(parent: Node3D, center: Vector3, length: float = 42.0,
		width: float = 11.5, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "RiverBridge"
	root.position = center
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var asphalt := MaterialLibrary.get_pbr("asphalt", Vector3(0.2, 0.2, 0.2), Color(0.42, 0.43, 0.46), 0.88)
	var conc := MaterialLibrary.get_pbr("concrete", Vector3(0.3, 0.3, 0.3), Color(0.76, 0.75, 0.72), 0.86)
	var rail := MaterialLibrary.get_flat(Color(0.26, 0.28, 0.32), 0.5, 0.5)
	var yellow := MaterialLibrary.get_flat(Color(0.92, 0.72, 0.16), 0.65)

	# Solid navigable bridge deck (collision_layer = 1)
	BuildingFactory._add_box(root, Vector3(length, 0.48, width), Vector3(0.0, 0.0, 0.0), conc, true)
	BuildingFactory._add_box(root, Vector3(length + 0.4, 0.08, width - 1.4), Vector3(0.0, 0.26, 0.0), asphalt, false)
	BuildingFactory._add_box(root, Vector3(length - 2.0, 0.03, 0.22), Vector3(0.0, 0.31, 0.0), yellow, false)

	# Guardrails + bridge piers down into riverbed
	for sz in [-width * 0.5 + 0.35, width * 0.5 - 0.35]:
		BuildingFactory._add_box(root, Vector3(length, 0.95, 0.35), Vector3(0.0, 0.72, float(sz)), conc, true)
		BuildingFactory._add_box(root, Vector3(length, 0.12, 0.42), Vector3(0.0, 1.24, float(sz)), rail, false)
	for px in [-length * 0.32, 0.0, length * 0.32]:
		for sz in [-width * 0.35, width * 0.35]:
			BuildingFactory._add_cyl(root, 0.55, 0.68, 5.4, Vector3(float(px), -2.7, float(sz)), conc, false, 8)
	add_streetlamp(root, Vector3(-length * 0.28, 0.25, -width * 0.5 + 0.5), 0.0)
	add_streetlamp(root, Vector3(length * 0.28, 0.25, width * 0.5 - 0.5), 180.0)
	return root

static func add_roundabout(parent: Node3D, pos: Vector3, outer_r: float = 11.5) -> void:
	var root := Node3D.new()
	root.name = "Roundabout"
	root.position = pos
	parent.add_child(root)
	var asphalt := MaterialLibrary.get_pbr("asphalt", Vector3(0.2, 0.2, 0.2), Color(0.42, 0.43, 0.46), 0.88)
	var curb := MaterialLibrary.get_pbr("concrete", Vector3(0.35, 0.35, 0.35), Color(0.80, 0.78, 0.74), 0.85)
	var grass := MaterialLibrary.get_pbr("grass", Vector3(0.3, 0.3, 0.3), Color(0.68, 0.78, 0.62), 0.92)
	var lamp := MaterialLibrary.get_dynamic_lamp_material()
	BuildingFactory._add_cyl(root, outer_r, outer_r, 0.16, Vector3(0.0, 0.06, 0.0), asphalt, true, 24)
	BuildingFactory._add_cyl(root, 4.6, 4.8, 0.42, Vector3(0.0, 0.24, 0.0), curb, true, 20)
	BuildingFactory._add_cyl(root, 4.1, 4.1, 0.46, Vector3(0.0, 0.26, 0.0), grass, false, 18)
	BuildingFactory._add_cyl(root, 0.35, 0.55, 2.8, Vector3(0.0, 1.8, 0.0), curb, true, 10)
	BuildingFactory._add_cyl(root, 0.42, 0.42, 0.42, Vector3(0.0, 3.35, 0.0), lamp, false, 10)

static func add_bus_shelter(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> void:
	var root := Node3D.new()
	root.name = "BusShelter"
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)
	var metal := MaterialLibrary.get_flat(Color(0.24, 0.28, 0.34), 0.48, 0.55)
	var glass := MaterialLibrary.get_flat(Color(0.65, 0.78, 0.86, 0.45), 0.15, 0.1)
	var wood := MaterialLibrary.get_pbr("wood", Vector3(0.4, 0.4, 0.4), Color(0.64, 0.46, 0.28), 0.84)
	var bin_mat := MaterialLibrary.get_flat(Color(0.20, 0.54, 0.30), 0.6)
	BuildingFactory._add_box(root, Vector3(4.2, 0.14, 1.7), Vector3(0.0, 2.55, 0.0), metal, false)
	for sx in [-1.85, 1.85]:
		BuildingFactory._add_box(root, Vector3(0.12, 2.5, 0.12), Vector3(float(sx), 1.25, -0.65), metal, true)
	BuildingFactory._add_box(root, Vector3(3.6, 2.1, 0.06), Vector3(0.0, 1.25, -0.68), glass, false)
	BuildingFactory._add_box(root, Vector3(2.8, 0.10, 0.48), Vector3(0.0, 0.50, -0.22), wood, true)
	BuildingFactory._add_cyl(root, 0.24, 0.20, 0.78, Vector3(2.45, 0.39, -0.2), bin_mat, true, 8)

static func add_road_sign(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0,
		sign_col: Color = Color(0.16, 0.54, 0.28)) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)
	var pole := MaterialLibrary.get_flat(Color(0.62, 0.64, 0.66), 0.5, 0.6)
	var board := MaterialLibrary.get_flat(sign_col, 0.45, 0.1)
	BuildingFactory._add_cyl(root, 0.05, 0.06, 3.2, Vector3(0.0, 1.6, 0.0), pole, false, 6)
	BuildingFactory._add_box(root, Vector3(1.5, 0.75, 0.08), Vector3(0.0, 2.85, 0.0), board, false)

static func add_crosswalk(parent: Node3D, pos: Vector3, rot_y_deg: float, width: float = 9.0) -> void:
	var white := MaterialLibrary.get_flat(Color(0.90, 0.90, 0.88), 0.72)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = rot_y_deg
	parent.add_child(holder)
	var count := 6
	for i in range(count):
		var offset := -width * 0.40 + (float(i) / float(count - 1)) * width * 0.80
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.025, 2.4)
		mi.mesh = bm
		mi.material_override = white
		mi.position = Vector3(offset, 0.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)

static func add_streetlamp(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var pole_mat := MaterialLibrary.get_flat(Color(0.24, 0.26, 0.28), 0.55, 0.5)
	var bulb_mat := MaterialLibrary.get_dynamic_lamp_material()

	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.07; pm.bottom_radius = 0.11; pm.height = 5.8; pm.radial_segments = 6
	pole.mesh = pm
	pole.material_override = pole_mat
	pole.position = Vector3(0.0, 2.9, 0.0)
	root.add_child(pole)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.10, 0.10, 1.35)
	arm.mesh = am
	arm.material_override = pole_mat
	arm.position = Vector3(0.0, 5.75, 0.62)
	root.add_child(arm)

	var bulb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.12, 0.44)
	bulb.mesh = bm
	bulb.material_override = bulb_mat
	bulb.position = Vector3(0.0, 5.66, 1.18)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bulb)

static func add_traffic_light(parent: Node3D, pos: Vector3, rot_y_deg: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y_deg
	parent.add_child(root)

	var pole_mat := MaterialLibrary.get_flat(Color(0.20, 0.22, 0.24), 0.5, 0.55)
	var box_mat := MaterialLibrary.get_flat(Color(0.12, 0.13, 0.15), 0.45, 0.3)
	var red_l := MaterialLibrary.get_flat(Color(0.95, 0.18, 0.14), 0.3, 0.0, Color(1.0, 0.2, 0.12), 1.4)
	var amb_l := MaterialLibrary.get_flat(Color(0.95, 0.72, 0.12), 0.3, 0.0, Color(1.0, 0.7, 0.1), 0.5)
	var grn_l := MaterialLibrary.get_flat(Color(0.18, 0.90, 0.36), 0.3, 0.0, Color(0.2, 1.0, 0.4), 1.8)

	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09; pm.bottom_radius = 0.13; pm.height = 5.4; pm.radial_segments = 6
	pole.mesh = pm; pole.material_override = pole_mat; pole.position = Vector3(0.0, 2.7, 0.0)
	root.add_child(pole)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.14, 0.14, 2.8)
	arm.mesh = am; arm.material_override = pole_mat; arm.position = Vector3(0.0, 5.2, 1.35)
	root.add_child(arm)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.36, 1.05, 0.30)
	head.mesh = hm; head.material_override = box_mat; head.position = Vector3(0.0, 4.9, 2.45)
	root.add_child(head)

	var mats := [red_l, amb_l, grn_l]
	var ys := [5.22, 4.90, 4.58]
	for i in range(3):
		var l := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.10; sm.height = 0.20; sm.radial_segments = 8; sm.rings = 4
		l.mesh = sm; l.material_override = mats[i]
		l.position = Vector3(0.0, ys[i], 2.60)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(l)
