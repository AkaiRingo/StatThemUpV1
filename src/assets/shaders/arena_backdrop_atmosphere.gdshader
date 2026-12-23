shader_type canvas_item;

uniform vec4 light_color : source_color = vec4(0.52, 0.80, 0.88, 1.0);
uniform vec4 vignette_color : source_color = vec4(0.02, 0.05, 0.04, 1.0);
uniform float clearing_glow_strength : hint_range(0.0, 0.5) = 0.12;
uniform float horizon_mist_strength : hint_range(0.0, 0.5) = 0.10;
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.24;

void fragment() {
	// Soft radial clearing light pool around center-ground
	vec2 pool_d = (UV - vec2(0.50, 0.70)) * vec2(1.05, 1.85);
	float pool = 1.0 - smoothstep(0.10, 0.72, length(pool_d));
	float pool_a = pool * clearing_glow_strength;

	// Gentle breathing horizon mist band along treeline (y ~ 0.42)
	float breath = 0.82 + 0.18 * sin(TIME * 0.55 + UV.x * 3.14159);
	float band = 1.0 - smoothstep(0.0, 0.16, abs(UV.y - 0.46));
	float wave = 0.72 + 0.28 * sin(UV.x * 9.0 + TIME * 0.32);
	float mist_a = band * wave * breath * horizon_mist_strength;

	// Soft edge vignette darkening outer trees
	vec2 vig_d = (UV - vec2(0.5, 0.54)) * vec2(1.55, 1.35);
	float vig = smoothstep(0.52, 1.22, length(vig_d));
	float vig_a = vig * vignette_strength;

	// Blend light pool + mist over vignette in a single pass
	float l_a = clamp(pool_a + mist_a, 0.0, 0.65);
	float out_a = clamp(l_a + vig_a * (1.0 - l_a), 0.0, 0.85);
	vec3 out_rgb = vec3(0.0);
	if (out_a > 0.0001) {
		out_rgb = (light_color.rgb * l_a + vignette_color.rgb * (vig_a * (1.0 - l_a))) / out_a;
	}

	COLOR = vec4(out_rgb, out_a);
}
