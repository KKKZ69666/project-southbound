shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stage 2.2 Texture & Shoreline Overhaul PBR Terrain Splat Shader
// Features: Organic noise-broken biome edges (grass/dirt/rock/sand), dual-scale anti-tiling,
// PBR normal maps, wet coastal & riverbank shoreline darkening, and rain wetness sheen.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.075;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_near = world_pos.xz * uv_scale;
	vec2 uv_far  = world_pos.xz * (uv_scale * 0.26);

	// Dual-scale anti-tiling + organic noise for crisp natural biome borders
	float macro_a = sin(world_pos.x * 0.021 + 0.5) * cos(world_pos.z * 0.019 - 0.3);
	float macro_b = cos(world_pos.x * 0.055 - world_pos.z * 0.047 + 1.1);
	float edge_noise = sin(world_pos.x * 0.35 + macro_b * 2.5) * cos(world_pos.z * 0.31 - macro_a * 2.2) * 0.14;
	float macro = 0.88 + 0.12 * macro_a + 0.06 * macro_b;

	vec3 c_grass = mix(texture(grass_albedo, uv_near).rgb, texture(grass_albedo, uv_far).rgb, 0.40) * vec3(0.58, 0.72, 0.44);
	vec3 c_dirt  = mix(texture(dirt_albedo, uv_near * 0.95).rgb, texture(dirt_albedo, uv_far).rgb, 0.36) * vec3(0.74, 0.65, 0.50);
	vec3 c_sand  = mix(texture(sand_albedo, uv_near * 1.15).rgb, texture(sand_albedo, uv_far).rgb, 0.32) * vec3(0.92, 0.84, 0.66);
	vec3 c_rock  = mix(texture(rock_albedo, uv_near * 0.70).rgb, texture(rock_albedo, uv_far * 0.8).rgb, 0.38) * vec3(0.60, 0.59, 0.56);

	// Perturb splat weights with high-frequency organic edge noise for sharp grass-to-dirt borders
	vec4 w = COLOR;
	w.r = max(0.0, w.r + edge_noise);
	w.g = max(0.0, w.g - edge_noise * 0.85);
	w.a = max(0.0, w.a + edge_noise * 0.45);
	// Sharpen transitions slightly so dirt/gravel patches feel crisp rather than blurry
	w = pow(w, vec4(1.35));
	float sum_w = max(w.r + w.g + w.b + w.a, 0.001);
	w /= sum_w;

	vec3 col = (c_grass * w.r + c_dirt * w.g + c_sand * w.b + c_rock * w.a) * macro;

	// Slope/crevice contact AO
	float slope_ao = mix(0.80, 1.0, clamp(world_nrm.y, 0.0, 1.0));
	col *= slope_ao;

	// Wet shoreline sand/mud band right along Ocean (Y=-1.6) & River/Lake (Y=-0.85)
	float shore_ocean = 1.0 - smoothstep(-1.75, -0.55, world_pos.y);
	float shore_wet = clamp(shore_ocean * smoothstep(120.0, 160.0, world_pos.z), 0.0, 1.0);
	float total_wet = clamp(max(wetness, shore_wet * 0.92), 0.0, 1.0);

	float puddle_mask = smoothstep(0.32, 0.84, macro_b * 0.5 + 0.5) * total_wet * clamp(world_nrm.y, 0.0, 1.0);
	col *= mix(1.0, 0.64, shore_wet);
	col *= mix(1.0, 0.76, wetness);

	vec3 n_grass = texture(grass_normal, uv_near).rgb;
	vec3 n_rock  = texture(rock_normal, uv_near * 0.72).rgb;
	NORMAL_MAP = normalize(mix(n_grass, n_rock, clamp(w.a + w.g * 0.55, 0.0, 1.0)));
	NORMAL_MAP_DEPTH = mix(0.88, 0.28, puddle_mask);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.92, 0.36, total_wet), 0.14, puddle_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.68, total_wet);
}
