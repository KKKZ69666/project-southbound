class_name MinimapRadar
extends Control
## Classic circular open-world radar minimap rendering Simpang 87 roads, districts,
## live NPC blips, and RyuDX's live position & facing arrow.

var player: Node3D
var map_scale: float = 0.85 # pixels per world meter

func _ready() -> void:
	custom_minimum_size = Vector2(138, 138)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.48

	# Radar background
	draw_circle(center, radius, Color(0.10, 0.14, 0.12, 0.82))

	var p_pos := player.global_position if (player and is_instance_valid(player)) else Vector3.ZERO
	var p_yaw := 0.0
	if player and player.has_node("ModelPivot"):
		p_yaw = (player.get_node("ModelPivot") as Node3D).rotation.y

	# Southern coastal ocean tint on radar
	var coast_sy: float = center.y + (176.0 - p_pos.z) * map_scale
	if coast_sy < center.y + radius:
		var ocean_top := maxf(center.y - radius, coast_sy)
		draw_rect(Rect2(center.x - radius, ocean_top, radius * 2.0, (center.y + radius) - ocean_top), Color(0.08, 0.28, 0.44, 0.55))

	# Inland River (Sungai Selatan) vertical band around x = 312
	var riv_sx: float = center.x + (312.0 - p_pos.x) * map_scale
	if absf(riv_sx - center.x) < radius - 4.0:
		var rdy := sqrt(maxf(0.0, radius * radius - (riv_sx - center.x) * (riv_sx - center.x)))
		draw_line(Vector2(riv_sx, center.y - rdy + 4.0), Vector2(riv_sx, center.y + rdy - 4.0), Color(0.10, 0.44, 0.58, 0.75), 5.5)

	# Draw road grid lines clamped inside radar circle (Stage 2.1 1,320m highways & arterials)
	var road_col := Color(0.38, 0.40, 0.44, 0.9)
	for road_x in [-396.0, -264.0, -132.0, -64.0, 0.0, 64.0, 132.0, 264.0, 396.0]:
		var sx: float = center.x + (float(road_x) - p_pos.x) * map_scale
		if absf(sx - center.x) < radius - 4.0:
			var dy := sqrt(maxf(0.0, radius * radius - (sx - center.x) * (sx - center.x)))
			draw_line(Vector2(sx, center.y - dy + 3.0), Vector2(sx, center.y + dy - 3.0), road_col, 4.5 if road_x == 0.0 else 2.4)
	for road_z in [-396.0, -264.0, -144.0, -64.0, 0.0, 64.0, 144.0]:
		var sy: float = center.y + (float(road_z) - p_pos.z) * map_scale
		if absf(sy - center.y) < radius - 4.0:
			var dx := sqrt(maxf(0.0, radius * radius - (sy - center.y) * (sy - center.y)))
			draw_line(Vector2(center.x - dx + 3.0, sy), Vector2(center.x + dx - 3.0, sy), road_col, 4.5 if road_z == 0.0 else 2.4)

	# Key regional landmark markers (Bundaran, City Hall, School, Lighthouse, Cliff Overlook, Mountain Relay)
	for lm in [
		[Vector2(0.0, 0.0), Color(0.95, 0.76, 0.26, 0.95), 6.0],
		[Vector2(-34.0, -336.0), Color(0.92, 0.84, 0.36, 0.9), 4.5],
		[Vector2(-336.0, -28.0), Color(0.40, 0.86, 0.56, 0.9), 4.2],
		[Vector2(-258.0, 204.0), Color(0.95, 0.34, 0.28, 0.95), 4.5],
		[Vector2(390.0, 204.0), Color(0.32, 0.84, 0.95, 0.9), 4.2],
		[Vector2(-378.0, -468.0), Color(0.95, 0.42, 0.24, 0.9), 4.2],
	]:
		var lp: Vector2 = lm[0]
		var lpos := center + Vector2(lp.x - p_pos.x, lp.y - p_pos.z) * map_scale
		if lpos.distance_to(center) < radius - 6.0:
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
		draw_circle(center + rel, 3.2, col)

	# RyuDX center arrow
	var fwd := Vector2(sin(p_yaw), cos(p_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var tri := PackedVector2Array([
		center + fwd * 8.0,
		center - fwd * 5.0 + right * 5.0,
		center - fwd * 5.0 - right * 5.0,
	])
	draw_colored_polygon(tri, Color(1.0, 0.98, 0.92))

	# Outer brass-gold bezel + North indicator
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.92, 0.74, 0.32, 0.95), 3.0, true)
	draw_circle(center + Vector2(0.0, -radius), 7.5, Color(0.12, 0.14, 0.18, 0.95))
	draw_string(ThemeDB.fallback_font, center + Vector2(-4.0, -radius + 4.0), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(1.0, 0.84, 0.35))
