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
		var y_l := maxf(y_center, TerrainSampler.get_height(lx, lz)) + 0.08
		var y_r := maxf(y_center, TerrainSampler.get_height(rx, rz)) + 0.08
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
	var road_mat: StandardMaterial3D
	if is_dirt:
		road_mat = MaterialLibrary.get_pbr("dirt", Vector3(0.22, 0.22, 0.22), Color(0.72, 0.62, 0.48), 0.94)
	else:
		road_mat = MaterialLibrary.get_pbr("asphalt", Vector3(0.18, 0.18, 0.18), Color(0.42, 0.43, 0.46), 0.88)
	road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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

	# Dashed yellow centerline + shoulder lines for paved roads
	if not is_dirt:
		var yellow := MaterialLibrary.get_flat(Color(0.92, 0.72, 0.16), 0.65)
		var dash_count := int(total_len / 9.0)
		var yaw := atan2(fwd.x, fwd.y)
		for k in range(1, dash_count):
			var t := float(k) / float(dash_count)
			var cx := lerpf(p0.x, p1.x, t)
			var cz := lerpf(p0.z, p1.z, t)
			var cy := TerrainSampler.get_height(cx, cz) + 0.105
			var dash := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.22, 0.02, 3.6)
			dash.mesh = bm
			dash.material_override = yellow
			dash.position = Vector3(cx, cy, cz)
			dash.rotation.y = yaw
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(dash)

	# Raised urban sidewalks along both edges, gapped cleanly at cross-street intersections
	if with_sidewalks and not is_dirt:
		var sw_mat := MaterialLibrary.get_pbr("sidewalk", Vector3(0.32, 0.32, 0.32), Color(0.82, 0.80, 0.76), 0.86)
		var curb_mat := MaterialLibrary.get_pbr("concrete", Vector3(0.4, 0.4, 0.4), Color(0.72, 0.72, 0.70), 0.85)
		var yaw := atan2(fwd.x, fwd.y)
		var is_ns := absf(fwd.y) > absf(fwd.x)
		var cross_coords: Array = [-264.0, -144.0, -64.0, 0.0, 64.0, 144.0] if is_ns else [-264.0, -132.0, -64.0, 0.0, 64.0, 132.0, 264.0]
		var sw_segs := maxi(8, int(total_len / 8.0))
		var seg_len := total_len / float(sw_segs)
		for side in [-1.0, 1.0]:
			for i in range(sw_segs):
				var t := (float(i) + 0.5) / float(sw_segs)
				var mid_x := lerpf(p0.x, p1.x, t)
				var mid_z := lerpf(p0.z, p1.z, t)
				# Skip sidewalk piece if it overlaps a perpendicular arterial intersection
				var axis_val := mid_z if is_ns else mid_x
				var hits_cross := false
				for cc in cross_coords:
					if absf(axis_val - float(cc)) < 9.5:
						hits_cross = true
						break
				if hits_cross:
					continue
				var cx := mid_x + right.x * float(side) * (half_w + 1.55)
				var cz := mid_z + right.y * float(side) * (half_w + 1.55)
				var cy := TerrainSampler.get_height(cx, cz) + 0.11
				var sw_body := StaticBody3D.new()
				sw_body.collision_layer = 1
				sw_body.collision_mask = 0
				sw_body.position = Vector3(cx, cy, cz)
				sw_body.rotation.y = yaw
				var sc := CollisionShape3D.new()
				var sbox := BoxShape3D.new()
				sbox.size = Vector3(2.9, 0.20, seg_len + 0.15)
				sc.shape = sbox
				sw_body.add_child(sc)
				var smi := MeshInstance3D.new()
				var sbm := BoxMesh.new()
				sbm.size = sbox.size
				smi.mesh = sbm
				smi.material_override = sw_mat
				smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sw_body.add_child(smi)
				# Crisp curb edge facing the road
				var cmi := MeshInstance3D.new()
				var cbm := BoxMesh.new()
				cbm.size = Vector3(0.24, 0.22, seg_len + 0.15)
				cmi.mesh = cbm
				cmi.material_override = curb_mat
				cmi.position = Vector3(-float(side) * 1.35, 0.01, 0.0)
				cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sw_body.add_child(cmi)
				holder.add_child(sw_body)

	return holder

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
