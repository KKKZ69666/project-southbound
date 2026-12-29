shader_type sky;

// Stage 2.2 Mobile-Compatible Atmospheric Scattering Sky Shader for MILESTONE 87
// Features: Rayleigh zenith-to-horizon scattering, Mie solar halo & crisp sun disc,
// animated drifting procedural FBM cumulus clouds lit by sun color, and starry night sky.

uniform vec3 sky_top_color : source_color = vec3(0.11, 0.36, 0.76);
uniform vec3 sky_horizon_color : source_color = vec3(0.84, 0.68, 0.50);
uniform vec3 ground_color : source_color = vec3(0.18, 0.20, 0.18);
uniform vec3 sun_color : source_color = vec3(1.0, 0.90, 0.72);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.96, 0.90);
uniform vec3 cloud_shadow_color : source_color = vec3(0.46, 0.52, 0.60);

uniform float cloud_cover : hint_range(0.0, 1.0) = 0.22;
uniform float cloud_speed = 0.008;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float scattering_strength : hint_range(0.0, 1.5) = 0.85;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_clouds(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	for (int i = 0; i < 4; i++) {
		v += amp * noise2d(p);
		p = p * 2.04 + vec2(17.3, 9.2);
		amp *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = dir.y;

	// 1. Rayleigh atmospheric vertical gradient
	float horizon_t = pow(1.0 - clamp(elev, 0.0, 1.0), 3.4);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_t);

	// Ground hemisphere bounce
	if (elev < 0.0) {
		float g_t = clamp(-elev * 4.5, 0.0, 1.0);
		col = mix(sky_horizon_color * 0.72, ground_color, g_t);
	}

	// 2. Mie forward scattering halo & glowing sun/moon disc
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie_halo = pow(sun_dot, 8.0) * 0.34 * scattering_strength * (1.0 - night_factor * 0.75);
	float sun_corona = pow(sun_dot, 64.0) * 0.65 * (1.0 - night_factor * 0.6);
	float sun_disc = smoothstep(0.9982, 0.9994, sun_dot) * (1.0 - night_factor * 0.45);

	col += sun_color * (mie_halo + sun_corona) * (1.0 - cloud_cover * 0.55);
	col = mix(col, sun_color * 2.4, sun_disc * (1.0 - cloud_cover * 0.75));

	// 3. Animated procedural cumulus cloud layer projected onto upper sky dome
	if (elev > 0.015) {
		vec2 cloud_uv = dir.xz / (elev + 0.18) * 1.45 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);
		float n = fbm_clouds(cloud_uv);
		float thresh = mix(0.68, 0.24, cloud_cover);
		float density = smoothstep(thresh, thresh + 0.24, n);
		// Fade clouds cleanly toward horizon to avoid harsh edges
		density *= smoothstep(0.015, 0.18, elev);
		// Sunlit cloud rims vs cool undersides
		float sun_lit = clamp(0.45 + pow(sun_dot, 3.0) * 0.55 + (1.0 - n) * 0.25, 0.0, 1.0);
		vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, sun_lit);
		col = mix(col, c_col, density * clamp(0.35 + cloud_cover * 0.65, 0.0, 0.94));
	}

	// 4. Subtle twinkling stars on clear nights
	if (night_factor > 0.25 && elev > 0.08) {
		vec2 star_grid = floor(dir.xz / (elev + 0.1) * 145.0);
		float star_rnd = hash21(star_grid);
		if (star_rnd > 0.992) {
			float twinkle = 0.65 + 0.35 * sin(TIME * 2.4 + star_rnd * 90.0);
			col += vec3(0.85, 0.90, 1.0) * twinkle * night_factor * (1.0 - cloud_cover * 0.85) * smoothstep(0.08, 0.32, elev);
		}
	}

	COLOR = col;
}
