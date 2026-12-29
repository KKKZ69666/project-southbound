shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Mobile-compatible coastal ocean shader with non-orthogonal multi-wave ripples,
// deep-to-shallow tropical blue-green tint, natural shoreline foam, and soft Fresnel.

uniform vec3 shallow_color : source_color = vec3(0.08, 0.36, 0.44);
uniform vec3 deep_color : source_color = vec3(0.02, 0.13, 0.26);
uniform vec3 foam_color : source_color = vec3(0.82, 0.88, 0.90);
uniform vec3 sky_tint : source_color = vec3(0.42, 0.58, 0.72);
uniform float wave_speed = 0.75;
uniform float wave_amp = 0.09;
uniform float shore_z = 192.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	// Non-orthogonal swells to avoid any regular grid/polka-dot pattern
	float s1 = sin(dot(wp.xz, vec2(0.031, 0.067)) + t * 1.15);
	float s2 = sin(dot(wp.xz, vec2(-0.049, 0.041)) - t * 0.88);
	float s3 = cos(dot(wp.xz, vec2(0.022, -0.053)) + t * 0.65);
	VERTEX.y += (s1 * 0.45 + s2 * 0.35 + s3 * 0.20) * wave_amp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos.xz;

	// Multi-directional fine normal ripples (distance-attenuated so horizon stays smooth)
	float dist_cam = length(p - CAMERA_POSITION_WORLD.xz);
	float ripple_fade = 1.0 - smoothstep(60.0, 260.0, dist_cam);
	float r1 = cos(dot(p, vec2(0.27, 0.19)) + t * 1.4);
	float r2 = sin(dot(p, vec2(-0.21, 0.33)) - t * 1.15);
	float r3 = cos(dot(p, vec2(0.14, -0.29)) + t * 0.9);
	vec3 n_off = vec3((r1 + r3) * 0.035, 0.0, (r2 - r3) * 0.035) * ripple_fade;
	NORMAL = normalize(NORMAL + n_off);

	// Depth gradient from curved shoreline south into open sea
	float shore_curve = sin(p.x * 0.018) * 14.0 + cos(p.x * 0.041) * 6.0;
	float dist_from_shore = max(0.0, (p.y + shore_curve) - shore_z);
	float depth_t = clamp(dist_from_shore / 72.0, 0.0, 1.0);

	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, depth_t));

	// Soft surf foam line near beach
	float foam_band = 1.0 - smoothstep(0.0, 10.5, dist_from_shore);
	float foam_wave = 0.5 + 0.5 * sin(dist_from_shore * 0.85 - t * 2.1 + sin(p.x * 0.09) * 2.2);
	float foam = foam_band * smoothstep(0.45, 0.92, foam_wave) * 0.48;

	// Gentle Fresnel sky reflection
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 final_col = mix(water_col, sky_tint * 0.85, fresnel * 0.32);
	final_col = mix(final_col, foam_color, foam);

	ALBEDO = final_col;
	ROUGHNESS = mix(0.24, 0.55, foam);
	METALLIC = 0.04;
	SPECULAR = 0.42;
	ALPHA = clamp(0.80 + depth_t * 0.18 + foam * 0.18, 0.78, 0.98);
}
