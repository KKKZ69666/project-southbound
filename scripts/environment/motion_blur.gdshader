shader_type canvas_item;

// Stage 2.2 Subtle Velocity-Driven Directional Camera Motion Blur (Android-friendly 5-tap)
// blur_strength is 0.0 at rest (ZERO permanent screen blur); activates only during fast camera turns/sprint.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 blur_dir = vec2(0.0, 0.0);
uniform float blur_strength : hint_range(0.0, 0.025) = 0.0;

void fragment() {
	if (blur_strength <= 0.0002) {
		COLOR = vec4(0.0, 0.0, 0.0, 0.0);
	} else {
		vec2 uv = SCREEN_UV;
		vec2 step_uv = blur_dir * blur_strength;
		vec3 sum = texture(screen_tex, uv).rgb * 0.32;
		sum += texture(screen_tex, clamp(uv + step_uv * 0.5, vec2(0.001), vec2(0.999))).rgb * 0.22;
		sum += texture(screen_tex, clamp(uv - step_uv * 0.5, vec2(0.001), vec2(0.999))).rgb * 0.22;
		sum += texture(screen_tex, clamp(uv + step_uv, vec2(0.001), vec2(0.999))).rgb * 0.12;
		sum += texture(screen_tex, clamp(uv - step_uv, vec2(0.001), vec2(0.999))).rgb * 0.12;
		COLOR = vec4(sum, clamp(blur_strength * 55.0, 0.0, 0.72));
	}
}
