shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// MILESTONE 87 Weathered Open-World Asphalt PBR Shader (Android Mobile-friendly)
// Features: Dual-scale anti-tiling asphalt grain + normal relief, subtle dark dual tire-wear
// wheel tracks along lanes, curb-edge grime & white shoulder lines, organic patch weathering,
// and rain wetness sheen + puddle mirror streaks.

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_rough  : filter_linear_mipmap, repeat_enable;

uniform vec3 base_tint : source_color = vec3(0.46, 0.44, 0.41);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float show_edge_lines : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// World-space dual-scale UVs avoid obvious tiling while UV.x tracks road cross-section (0..1)
	vec2 uv_near = v_world_pos.xz * 0.24;
	vec2 uv_far  = v_world_pos.xz * 0.055;

	vec3 alb_n = texture(asphalt_albedo, uv_near).rgb;
	vec3 alb_f = texture(asphalt_albedo, uv_far).rgb;
	vec3 col = mix(alb_n, alb_f, 0.38) * base_tint;

	// Subtle macro asphalt repair patches & weathering variation
	float macro = sin(v_world_pos.x * 0.045 + 0.7) * cos(v_world_pos.z * 0.041 - 0.4);
	float patch_var = 0.90 + 0.10 * macro;
	col *= patch_var;

	// Tire-wear darkening bands along both lanes (UV.x around 0.20, 0.34 and 0.66, 0.80)
	float u = UV.x;
	float t1 = exp(-pow((u - 0.20) * 14.0, 2.0));
	float t2 = exp(-pow((u - 0.34) * 14.0, 2.0));
	float t3 = exp(-pow((u - 0.66) * 14.0, 2.0));
	float t4 = exp(-pow((u - 0.80) * 14.0, 2.0));
	float tire_wear = clamp(t1 + t2 + t3 + t4, 0.0, 1.0);
	col *= mix(1.0, 0.78, tire_wear * 0.72);

	// Subtle warm dust & gutter grime near road curbs (u < 0.08 or u > 0.92)
	float gutter = smoothstep(0.11, 0.0, min(u, 1.0 - u));
	col = mix(col, vec3(0.28, 0.25, 0.20), gutter * 0.42);

	// Crisp weathered white shoulder edge stripes (like Reference Photos 3 & 10)
	float edge_l = smoothstep(0.022, 0.008, abs(u - 0.055));
	float edge_r = smoothstep(0.022, 0.008, abs(u - 0.945));
	float edge_line = clamp(edge_l + edge_r, 0.0, 1.0) * show_edge_lines;
	float paint_wear = 0.78 + 0.22 * alb_n.r;
	col = mix(col, vec3(0.76, 0.74, 0.68) * paint_wear, edge_line * 0.82);

	// Wetness darkening & subtle rain puddles in tire ruts
	float puddle = smoothstep(0.25, 0.78, macro * 0.5 + 0.5 + tire_wear * 0.35) * wetness;
	col *= mix(1.0, 0.62, wetness);

	float base_r = clamp(texture(asphalt_rough, uv_near).r * 0.94, 0.55, 0.98);
	float rough = mix(base_r, 0.26, wetness);
	rough = mix(rough, 0.09, puddle);
	rough = mix(rough, 0.74, edge_line * 0.5);

	ALBEDO = col;
	NORMAL_MAP = texture(asphalt_normal, uv_near).rgb;
	NORMAL_MAP_DEPTH = mix(1.25, 0.22, puddle);
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.38, 0.76, wetness);
}
