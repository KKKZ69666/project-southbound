shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Mobile-friendly 4-layer world-space terrain splat shader (Grass, Dirt/Dry, Sand, Rock)
// Vertex COLOR encodes normalized splat weights: R=grass, G=dirt/dry, B=sand, A=rock.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.09;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * uv_scale;
	// Subtle macro color variation to break up texture tiling on large hills
	float macro = 0.90 + 0.14 * sin(world_pos.x * 0.023 + 0.5) * cos(world_pos.z * 0.021 - 0.3);

	vec3 c_grass = texture(grass_albedo, uv).rgb * vec3(0.76, 0.84, 0.68);
	vec3 c_dirt  = texture(dirt_albedo, uv * 0.85).rgb * vec3(0.84, 0.78, 0.66);
	vec3 c_sand  = texture(sand_albedo, uv * 1.1).rgb * vec3(0.96, 0.90, 0.76);
	vec3 c_rock  = texture(rock_albedo, uv * 0.65).rgb * vec3(0.70, 0.68, 0.65);

	vec4 w = COLOR;
	float sum_w = max(w.r + w.g + w.b + w.a, 0.001);
	w /= sum_w;

	vec3 col = (c_grass * w.r + c_dirt * w.g + c_sand * w.b + c_rock * w.a) * macro;
	// Darken slightly when wet during rain
	col *= mix(1.0, 0.78, wetness);

	ALBEDO = col;
	ROUGHNESS = mix(0.93, 0.52, wetness);
	METALLIC = 0.0;
}
