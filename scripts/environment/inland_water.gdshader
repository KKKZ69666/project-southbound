shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Stage 2.2 Flowing Inland River & Highland Lake Water Shader
// Animated downstream current for Sungai Selatan and shimmering reflections for Danau Lembah.

uniform vec3 water_color : source_color = vec3(0.07, 0.34, 0.42);
uniform vec3 deep_color : source_color = vec3(0.04, 0.20, 0.28);
uniform vec3 sky_tint : source_color = vec3(0.48, 0.64, 0.78);
uniform float flow_speed = 1.65;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	// Downstream current flows North -> South (+Z)
	float t = TIME * flow_speed;
	float w1 = sin(p.x * 0.55 + (p.y - t * 2.2) * 0.45);
	float w2 = cos(p.x * 0.85 - (p.y - t * 1.6) * 0.62);
	NORMAL = normalize(NORMAL + vec3(w1 * 0.04, 0.0, w2 * 0.04));

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	vec3 col = mix(deep_color, water_color, 0.55 + 0.25 * w1);
	col = mix(col, sky_tint * 0.88, fresnel * 0.40);

	// Subtle sunlit river current streaks
	float streak = smoothstep(0.78, 0.96, 0.5 + 0.5 * sin(p.x * 1.4 + sin(p.y * 0.15)) * cos((p.y - t * 2.6) * 0.5));
	col = mix(col, vec3(0.82, 0.90, 0.92), streak * 0.16);

	ALBEDO = col;
	ROUGHNESS = 0.14;
	METALLIC = 0.08;
	SPECULAR = 0.60;
	ALPHA = 0.86;
}
