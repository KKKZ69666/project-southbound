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

	// 1. Rich 3-band Rayleigh atmospheric vertical gradient + warm horizon haze belt
	float h_clamp = clamp(elev, 0.0, 1.0);
	float horizon_t = pow(1.0 - h_clamp, 2.75);
	float low_band  = pow(1.0 - h_clamp, 7.5);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_t);
	col = mix(col, sky_horizon_color * 1.12 + sun_color * 0.14 * (1.0 - night_factor), low_band * 0.55);

	// Ground hemisphere bounce
	if (elev < 0.0) {
		float g_t = clamp(-elev * 4.5, 0.0, 1.0);
		col = mix(sky_horizon_color * 0.72, ground_color, g_t);
	}

	// 2. Expanded golden Mie forward scattering halo & glowing sun/moon disc
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float broad_mie = pow(sun_dot, 3.5) * 0.28 * scattering_strength * (1.0 - night_factor * 0.85);
	float mie_halo = pow(sun_dot, 10.0) * 0.42 * scattering_strength * (1.0 - night_factor * 0.75);
	float sun_corona = pow(sun_dot, 72.0) * 0.75 * (1.0 - night_factor * 0.6);
	float sun_disc = smoothstep(0.9980, 0.9994, sun_dot) * (1.0 - night_factor * 0.45);

	col += sun_color * (broad_mie + mie_halo + sun_corona) * (1.0 - cloud_cover * 0.52);
	col = mix(col, sun_color * 2.6, sun_disc * (1.0 - cloud_cover * 0.75));

	// 3. Animated procedural cumulus cloud layer projected onto upper sky dome
	if (elev > 0.015) {
		vec2 cloud_uv = dir.xz / (elev + 0.18) * 1.45 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.45);
		float n = fbm_clouds(cloud_uv);
		float detail = noise2d(cloud_uv * 3.1 - vec2(TIME * cloud_speed * 0.6, 0.0));
		float n_comb = n * 0.84 + detail * 0.16;
		float thresh = mix(0.68, 0.24, cloud_cover);
		float density = smoothstep(thresh, thresh + 0.24, n_comb);
		// Fade clouds cleanly toward horizon to avoid harsh edges
		density *= smoothstep(0.015, 0.18, elev);
		// Warm backlit cloud rims vs deeper atmospheric undersides
		float silver_lining = pow(sun_dot, 6.0) * (1.0 - density * 0.65) * 0.45;
		float sun_lit = clamp(0.42 + pow(sun_dot, 3.0) * 0.55 + (1.0 - n_comb) * 0.24 + silver_lining, 0.0, 1.0);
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
