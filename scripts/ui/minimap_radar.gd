class_name MinimapRadar
extends Control
## Classic circular open-world radar minimap rendering Simpang 87 roads, districts,
## live NPC blips, and RyuDX's live position & facing arrow.

var player: Node3D
var map_scale: float = 0.85 # pixels per world meter

func _ready() -> void:
	custom_minimum_size = Vector2(138, 138)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

var _redraw_accum: float = 0.0

func _process(delta: float) -> void:
	if not visible:
		return
	_redraw_accum += delta
	if _redraw_accum >= 0.066:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.48

	# Radar background (grounded dark olive-slate terrain)
	draw_circle(center, radius, Color(0.11, 0.15, 0.11, 0.88))

	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var p_yaw := 0.0
	if player and player.has_node("ModelPivot"):
		p_yaw = (player.get_node("ModelPivot") as Node3D).rotation.y

	# Southern coastal ocean tint on radar
	var coast_sy: float = center.y + (176.0 - p_pos.z) * map_scale
	if coast_sy < center.y + radius:
		var ocean_top := maxf(center.y - radius, coast_sy)
		draw_rect(Rect2(center.x - radius, ocean_top, radius * 2.0, (center.y + radius) - ocean_top), Color(0.08, 0.30, 0.46, 0.72))

	# Inland River (Sungai Selatan) vertical band around x = 312
	var riv_sx: float = center.x + (312.0 - p_pos.x) * map_scale
	if absf(riv_sx - center.x) < radius - 4.0:
		var rdy := sqrt(maxf(0.0, radius * radius - (riv_sx - center.x) * (riv_sx - center.x)))
		draw_line(Vector2(riv_sx, center.y - rdy + 4.0), Vector2(riv_sx, center.y + rdy - 4.0), Color(0.12, 0.48, 0.64, 0.84), 6.0)

	# Draw road grid lines with crisp dark edge casing + bright asphalt fill
	var road_edge := Color(0.05, 0.06, 0.07, 0.92)
	var road_fill := Color(0.46, 0.48, 0.50, 0.95)
	for pass_idx in range(2):
		var col_use := road_edge if pass_idx == 0 else road_fill
		var pad := 2.4 if pass_idx == 0 else 0.0
		for road_x in [-396.0, -264.0, -132.0, -64.0, 0.0, 64.0, 132.0, 264.0, 396.0]:
			var sx: float = center.x + (float(road_x) - p_pos.x) * map_scale
			if absf(sx - center.x) < radius - 4.0:
				var dy := sqrt(maxf(0.0, radius * radius - (sx - center.x) * (sx - center.x)))
				var w := (5.0 if road_x == 0.0 else 2.8) + pad
				draw_line(Vector2(sx, center.y - dy + 3.0), Vector2(sx, center.y + dy - 3.0), col_use, w)
		for road_z in [-396.0, -264.0, -144.0, -64.0, 0.0, 64.0, 144.0]:
			var sy: float = center.y + (float(road_z) - p_pos.z) * map_scale
			if absf(sy - center.y) < radius - 4.0:
				var dx := sqrt(maxf(0.0, radius * radius - (sy - center.y) * (sy - center.y)))
				var w := (5.0 if road_z == 0.0 else 2.8) + pad
				draw_line(Vector2(center.x - dx + 3.0, sy), Vector2(center.x + dx - 3.0, sy), col_use, w)

	# Key regional landmark markers (Bundaran, City Hall, School, Lighthouse, Cliff Overlook, Mountain Relay)
	for lm in [
		[Vector2(0.0, 0.0), Color(0.98, 0.78, 0.24, 1.0), 6.0],
		[Vector2(-34.0, -336.0), Color(0.94, 0.84, 0.36, 0.95), 4.6],
		[Vector2(-336.0, -28.0), Color(0.38, 0.88, 0.56, 0.95), 4.4],
		[Vector2(-258.0, 204.0), Color(0.96, 0.34, 0.26, 0.95), 4.6],
		[Vector2(390.0, 204.0), Color(0.32, 0.86, 0.96, 0.95), 4.4],
		[Vector2(-378.0, -468.0), Color(0.96, 0.46, 0.22, 0.95), 4.4],
	]:
		var lp: Vector2 = lm[0]
		var lpos := center + Vector2(lp.x - p_pos.x, lp.y - p_pos.z) * map_scale
		if lpos.distance_to(center) < radius - 6.0:
			draw_circle(lpos, float(lm[2]) + 1.5, Color(0.05, 0.05, 0.06, 0.9))
			draw_circle(lpos, float(lm[2]), lm[1])

	# NPC blips
	for n in get_tree().get_nodes_in_group("npcs"):
		var npc := n as NPCController
		if not npc:
			continue
		var rel := Vector2(npc.global_position.x - p_pos.x, npc.global_position.z - p_pos.z) * map_scale
		if rel.length() > radius - 7.0:
			continue
		var col := Color(0.85, 0.90, 0.95, 0.85)
		if npc.npc_role == "mission_contact":
			col = Color(1.0, 0.82, 0.20, 1.0)
		elif npc.npc_role in ["shopkeeper", "mechanic"]:
			col = Color(0.28, 0.84, 0.92, 0.95)
		draw_circle(center + rel, 4.0, Color(0.04, 0.04, 0.05, 0.85))
		draw_circle(center + rel, 2.9, col)

	# Live traffic & parked drivable vehicle blips
	for vn in get_tree().get_nodes_in_group("vehicles"):
		var veh := vn as VehicleBase
		if not veh or not veh.visible or veh.control_mode == VehicleBase.ControlMode.MODE_PLAYER:
			continue
		var vrel := Vector2(veh.global_position.x - p_pos.x, veh.global_position.z - p_pos.z) * map_scale
		if vrel.length() > radius - 7.0:
			continue
		var vcol := Color(0.96, 0.66, 0.24, 0.90) if veh.control_mode == VehicleBase.ControlMode.MODE_NPC_TRAFFIC else Color(0.36, 0.86, 0.56, 0.85)
		draw_rect(Rect2(center + vrel - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), Color(0.04, 0.04, 0.05, 0.85))
		draw_rect(Rect2(center + vrel - Vector2(1.7, 1.7), Vector2(3.4, 3.4)), vcol)

	# Outlined RyuDX directional chevron
	var fwd := Vector2(sin(p_yaw), cos(p_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var tri_out := PackedVector2Array([
		center + fwd * 10.2,
		center - fwd * 6.5 + right * 6.5,
		center - fwd * 6.5 - right * 6.5,
	])
	var tri_in := PackedVector2Array([
		center + fwd * 8.2,
		center - fwd * 4.8 + right * 4.8,
		center - fwd * 4.8 - right * 4.8,
	])
	draw_colored_polygon(tri_out, Color(0.04, 0.05, 0.06, 0.95))
	draw_colored_polygon(tri_in, Color(1.0, 0.96, 0.86))

	# Classic bold double-ring obsidian & brass-gold bezel + North compass badge
	draw_arc(center, radius + 1.5, 0.0, TAU, 56, Color(0.05, 0.06, 0.07, 0.98), 5.5, true)
	draw_arc(center, radius - 1.0, 0.0, TAU, 56, Color(0.94, 0.76, 0.30, 0.96), 2.2, true)
	draw_circle(center + Vector2(0.0, -radius), 9.0, Color(0.05, 0.06, 0.08, 0.98))
	draw_arc(center + Vector2(0.0, -radius), 9.0, 0.0, TAU, 24, Color(0.94, 0.76, 0.30, 0.95), 1.6, true)
	draw_string(ThemeDB.fallback_font, center + Vector2(-4.2, -radius + 4.0), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(1.0, 0.88, 0.42))
