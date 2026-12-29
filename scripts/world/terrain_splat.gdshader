shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stage 2.2 Upgraded 4-layer World-Space PBR Terrain Splat Shader
// Features: Dual-scale anti-tiling, PBR normal mapping, slope/valley contact AO,
// cohesive GTA SA Definitive Edition-inspired warm tropical palette, and rain wetness sheen.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.065;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_near = world_pos.xz * uv_scale;
	vec2 uv_far  = world_pos.xz * (uv_scale * 0.27);

	// Dual-scale anti-tiling macro modulation (breaks up flat hillside repetition)
	float macro_a = sin(world_pos.x * 0.019 + 0.5) * cos(world_pos.z * 0.017 - 0.3);
	float macro_b = cos(world_pos.x * 0.047 - world_pos.z * 0.039 + 1.1);
	float macro = 0.90 + 0.10 * macro_a + 0.06 * macro_b;

	// Blend near detail + far macro sample to eliminate repetitive grid tiling
	vec3 c_grass = mix(texture(grass_albedo, uv_near).rgb, texture(grass_albedo, uv_far).rgb, 0.42) * vec3(0.68, 0.80, 0.56);
	vec3 c_dirt  = mix(texture(dirt_albedo, uv_near * 0.9).rgb, texture(dirt_albedo, uv_far).rgb, 0.38) * vec3(0.80, 0.72, 0.58);
	vec3 c_sand  = mix(texture(sand_albedo, uv_near * 1.1).rgb, texture(sand_albedo, uv_far).rgb, 0.35) * vec3(0.95, 0.87, 0.70);
	vec3 c_rock  = mix(texture(rock_albedo, uv_near * 0.65).rgb, texture(rock_albedo, uv_far * 0.8).rgb, 0.40) * vec3(0.64, 0.63, 0.60);

	vec4 w = COLOR;
	float sum_w = max(w.r + w.g + w.b + w.a, 0.001);
	w /= sum_w;

	vec3 col = (c_grass * w.r + c_dirt * w.g + c_sand * w.b + c_rock * w.a) * macro;

	// Subtle crevice/slope AO darkening for grounded 3D terrain depth
	float slope_ao = mix(0.84, 1.0, clamp(world_nrm.y, 0.0, 1.0));
	col *= slope_ao;

	// Rain wetness darkens porous soil/grass and adds subtle wet specular sheen
	float puddle_mask = smoothstep(0.35, 0.85, macro_b * 0.5 + 0.5) * wetness * clamp(world_nrm.y, 0.0, 1.0);
	col *= mix(1.0, 0.74, wetness);

	// Blend normal maps (grass + rock/dirt) for sunlit micro-relief
	vec3 n_grass = texture(grass_normal, uv_near).rgb;
	vec3 n_rock  = texture(rock_normal, uv_near * 0.7).rgb;
	NORMAL_MAP = normalize(mix(n_grass, n_rock, clamp(w.a + w.g * 0.5, 0.0, 1.0)));
	NORMAL_MAP_DEPTH = mix(0.75, 0.30, puddle_mask);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.92, 0.44, wetness), 0.16, puddle_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.65, wetness);
}
