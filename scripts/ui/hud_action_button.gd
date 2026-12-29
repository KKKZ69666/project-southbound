class_name HudActionButton
extends Button
## Sleek, tactile obsidian-glass mobile HUD action button for MILESTONE 87.
## Renders layered drop shadow, specular top rim, dual accent bezel, crisp custom vector icons,
## and active press glow while preserving standard Godot Button touch/mouse signals.

var icon_type: String = "" # "jump", "sprint", "crouch", "jab", "cam", "pause"
var label_text: String = ""
var accent_color: Color = Color(0.96, 0.78, 0.28)
var is_circular: bool = true

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	flat = true
	text = ""
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("pressed", empty)
	add_theme_stylebox_override("focus", empty)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func setup(p_icon: String, p_label: String, p_accent: Color, p_circular: bool = true) -> void:
	icon_type = p_icon
	label_text = p_label
	accent_color = p_accent
	is_circular = p_circular
	queue_redraw()

func _draw() -> void:
	var pressed_now := is_pressed()
	var hovered := is_hovered()
	var center := size * 0.5
	var sc := 0.92 if pressed_now else 1.0

	if is_circular:
		var r := minf(size.x, size.y) * 0.48 * sc
		# Soft drop shadow
		draw_circle(center + Vector2(0.0, 3.5), r + 1.5, Color(0.0, 0.0, 0.0, 0.46))
		# Outer dark casing ring
		draw_circle(center, r + 1.0, Color(0.03, 0.04, 0.06, 0.92))
		# Obsidian-glass core fill (lights up with accent when pressed)
		var fill_col := accent_color.darkened(0.35) if pressed_now else Color(0.08, 0.10, 0.14, 0.80 if hovered else 0.72)
		draw_circle(center, r - 1.5, fill_col)
		# Subtle upper glass specular arc
		draw_arc(center + Vector2(0.0, -1.0), r - 4.5, PI * 1.15, PI * 1.85, 24, Color(1.0, 1.0, 1.0, 0.22 if not pressed_now else 0.38), 2.0, true)
		# Subtle inner colored tint halo
		draw_arc(center, r - 4.0, 0.0, TAU, 36, Color(accent_color.r, accent_color.g, accent_color.b, 0.26), 3.0, true)
		# Crisp outer accent bezel
		var ring_col := Color(1.0, 0.98, 0.92, 0.98) if pressed_now else Color(accent_color.r, accent_color.g, accent_color.b, 0.94)
		draw_arc(center, r - 1.2, 0.0, TAU, 40, ring_col, 2.6, true)
	else:
		# Sleek rounded-rect pill for top-bar buttons (CAM / PAUSE)
		var rect := Rect2(Vector2.ZERO, size).grow(-1.0 if pressed_now else 0.0)
		var shadow_sb := StyleBoxFlat.new()
		shadow_sb.bg_color = Color(0.0, 0.0, 0.0, 0.42)
		shadow_sb.set_corner_radius_all(11)
		draw_style_box(shadow_sb, Rect2(rect.position + Vector2(0.0, 2.5), rect.size))

		var sb := StyleBoxFlat.new()
		sb.bg_color = accent_color.darkened(0.32) if pressed_now else Color(0.08, 0.10, 0.14, 0.82 if hovered else 0.74)
		sb.border_color = Color(1.0, 0.98, 0.92, 0.98) if pressed_now else Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		draw_style_box(sb, rect)

	var icon_col := Color(1.0, 0.99, 0.95, 1.0) if pressed_now else Color(0.96, 0.97, 0.99, 0.96)
	var accent_hi := Color(1.0, 0.99, 0.95, 1.0) if pressed_now else accent_color.lightened(0.28)
	var ic := center + (Vector2(0.0, -7.5) if (is_circular and label_text != "") else Vector2.ZERO)

	match icon_type:
		"jump":
			# Upward double-chevron leap icon
			_draw_chevron(ic + Vector2(0.0, -3.5), Vector2(0.0, -1.0), 11.0, accent_hi, 3.2)
			_draw_chevron(ic + Vector2(0.0, 4.5), Vector2(0.0, -1.0), 8.5, icon_col, 2.4)
		"sprint":
			# Forward twin speed chevrons (>>)
			_draw_chevron(ic + Vector2(-5.5, 0.0), Vector2(1.0, 0.0), 9.5, icon_col, 2.8)
			_draw_chevron(ic + Vector2(4.0, 0.0), Vector2(1.0, 0.0), 10.5, accent_hi, 3.2)
		"crouch":
			# Downward duck chevron + ground bar
			_draw_chevron(ic + Vector2(0.0, -3.0), Vector2(0.0, 1.0), 10.0, accent_hi, 3.0)
			draw_line(ic + Vector2(-10.0, 7.0), ic + Vector2(10.0, 7.0), icon_col, 2.5, true)
		"jab":
			# Dynamic melee impact starburst / strike emblem
			var pts := PackedVector2Array()
			for i in range(10):
				var ang := -PI * 0.5 + (float(i) / 10.0) * TAU
				var rad := 11.5 if (i % 2 == 0) else 5.2
				pts.append(ic + Vector2(cos(ang), sin(ang)) * rad)
			draw_colored_polygon(pts, accent_hi)
			draw_circle(ic, 3.4, icon_col)
		"cam":
			# Compact camera lens icon on left + CAM text
			var l_pos := Vector2(16.0, center.y)
			draw_rect(Rect2(l_pos - Vector2(8.0, 5.5), Vector2(16.0, 11.0)), icon_col, false, 1.8)
			draw_circle(l_pos, 3.2, accent_hi)
			draw_string(ThemeDB.fallback_font, Vector2(28.0, center.y + 4.5), "CAM", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, icon_col)
		"pause":
			# Crisp twin vertical pause bars
			draw_rect(Rect2(center + Vector2(-6.5, -7.5), Vector2(4.2, 15.0)), accent_hi, true)
			draw_rect(Rect2(center + Vector2(2.3, -7.5), Vector2(4.2, 15.0)), accent_hi, true)
		"steer_left":
			_draw_chevron(ic + Vector2(-2.0, 0.0), Vector2(-1.0, 0.0), 13.0, accent_hi, 3.6)
		"steer_right":
			_draw_chevron(ic + Vector2(2.0, 0.0), Vector2(1.0, 0.0), 13.0, accent_hi, 3.6)
		"gas":
			_draw_chevron(ic + Vector2(0.0, -4.0), Vector2(0.0, -1.0), 12.0, accent_hi, 3.4)
			_draw_chevron(ic + Vector2(0.0, 4.0), Vector2(0.0, -1.0), 9.0, icon_col, 2.4)
		"brake":
			draw_rect(Rect2(ic - Vector2(9.0, 7.0), Vector2(18.0, 14.0)), accent_hi, false, 2.8)
			draw_line(ic + Vector2(-5.5, 0.0), ic + Vector2(5.5, 0.0), icon_col, 3.0, true)
		"horn":
			draw_circle(ic, 9.5, Color(accent_hi.r, accent_hi.g, accent_hi.b, 0.25))
			draw_arc(ic, 9.5, 0.0, TAU, 24, accent_hi, 2.2, true)
			draw_circle(ic, 3.8, icon_col)
		"exit":
			draw_rect(Rect2(ic - Vector2(9.0, 8.0), Vector2(10.0, 16.0)), icon_col, false, 2.2)
			_draw_chevron(ic + Vector2(5.5, 0.0), Vector2(1.0, 0.0), 8.5, accent_hi, 2.8)

	if is_circular and label_text != "":
		var font := ThemeDB.fallback_font
		var fsize := 10
		var tw := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize).x
		var tx := center.x - tw * 0.5
		var ty := center.y + 19.5
		draw_string(font, Vector2(tx + 1.0, ty + 1.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, 0.85))
		draw_string(font, Vector2(tx, ty), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.95, 0.96, 0.98, 0.95))

func _draw_chevron(pos: Vector2, dir: Vector2, sz: float, col: Color, width: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var tip := pos + dir * (sz * 0.52)
	var left := pos - dir * (sz * 0.38) - perp * (sz * 0.78)
	var right := pos - dir * (sz * 0.38) + perp * (sz * 0.78)
	draw_line(left, tip, col, width, true)
	draw_line(tip, right, col, width, true)
