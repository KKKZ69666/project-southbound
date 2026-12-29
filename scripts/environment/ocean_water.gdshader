shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stage 2.2 Advanced Mobile-Compatible Coastal Ocean Shader
// Features: Multi-directional swells, sun specular shimmer, depth-based turquoise/cobalt
// absorption, animated shoreline foam crest, Fresnel sky reflection, and quality-tier detail.

uniform vec3 shallow_color : source_color = vec3(0.07, 0.42, 0.48);
uniform vec3 deep_color : source_color = vec3(0.02, 0.14, 0.28);
uniform vec3 foam_color : source_color = vec3(0.88, 0.93, 0.95);
uniform vec3 sky_tint : source_color = vec3(0.45, 0.62, 0.78);
uniform float wave_speed = 0.82;
uniform float wave_amp = 0.11;
uniform float shore_z = 192.0;
uniform int water_quality = 2; // 0=low, 1=medium, 2=high, 3=ultra

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float s1 = sin(dot(wp.xz, vec2(0.031, 0.067)) + t * 1.15);
	float s2 = sin(dot(wp.xz, vec2(-0.049, 0.041)) - t * 0.88);
	float disp = (s1 * 0.55 + s2 * 0.45) * wave_amp;
	if (water_quality >= 2) {
		float s3 = cos(dot(wp.xz, vec2(0.022, -0.053)) + t * 0.65);
		disp += s3 * wave_amp * 0.28;
	}
	VERTEX.y += disp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos.xz;

	// Distance-attenuated multi-directional normal ripples (crisp near shore, silky horizon)
	float dist_cam = length(p - CAMERA_POSITION_WORLD.xz);
	float ripple_fade = 1.0 - smoothstep(65.0, 290.0, dist_cam);
	float r1 = cos(dot(p, vec2(0.29, 0.21)) + t * 1.45);
	float r2 = sin(dot(p, vec2(-0.23, 0.35)) - t * 1.20);
	vec3 n_off = vec3(r1 * 0.045, 0.0, r2 * 0.045) * ripple_fade;
	if (water_quality >= 2) {
		float r3 = cos(dot(p, vec2(0.58, -0.43)) + t * 1.95);
		float r4 = sin(dot(p, vec2(-0.49, -0.52)) - t * 1.68);
		n_off += vec3(r3 * 0.030, 0.0, r4 * 0.030) * ripple_fade;
	}
	if (water_quality >= 3) {
		float r5 = sin(dot(p, vec2(1.05, 0.82)) + t * 2.45);
		n_off += vec3(r5 * 0.016, 0.0, -r5 * 0.016) * ripple_fade;
	}
	NORMAL = normalize(NORMAL + n_off);

	// Depth gradient from curved shoreline south into open tropical sea
	float shore_curve = sin(p.x * 0.012) * 18.0 + cos(p.x * 0.032) * 7.0;
	float dist_from_shore = max(0.0, (p.y + shore_curve) - shore_z);
	float depth_t = clamp(dist_from_shore / 74.0, 0.0, 1.0);

	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, depth_t));

	// Layered surf foam crests along beach shoreline
	float foam_band = 1.0 - smoothstep(0.0, 13.5, dist_from_shore);
	float foam_wave = 0.5 + 0.5 * sin(dist_from_shore * 0.92 - t * 2.3 + sin(p.x * 0.09) * 2.6);
	float foam_lace = 0.5 + 0.5 * cos(p.x * 0.65 + p.y * 0.55 - t * 1.4);
	float foam = foam_band * smoothstep(0.38, 0.88, foam_wave * (0.72 + 0.28 * foam_lace)) * 0.64;

	// Fresnel reflection tinted by live atmospheric sky (rich reflections without blown-out brightness)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	float refl_strength = water_quality >= 2 ? 0.52 : (water_quality >= 1 ? 0.38 : 0.22);
	vec3 final_col = mix(water_col, sky_tint * 0.86, fresnel * refl_strength);
	final_col = mix(final_col, foam_color, foam);

	ALBEDO = final_col;
	ROUGHNESS = mix(0.11, 0.54, foam);
	METALLIC = 0.10;
	SPECULAR = 0.72;
	ALPHA = clamp(0.80 + depth_t * 0.18 + foam * 0.20, 0.78, 0.98);
}
