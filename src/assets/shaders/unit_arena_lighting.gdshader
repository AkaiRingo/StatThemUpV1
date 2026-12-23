shader_type canvas_item;

uniform bool arena_light_enabled = false;
uniform vec4 arena_ambient_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 arena_ground_shadow_tint : source_color = vec4(0.36, 0.50, 0.38, 1.0);
uniform float arena_ground_shadow_strength : hint_range(0.0, 1.0) = 0.52;
uniform vec4 arena_sky_fill_color : source_color = vec4(0.50, 0.78, 0.90, 1.0);
uniform float arena_sky_fill_strength : hint_range(0.0, 0.5) = 0.16;
uniform vec4 arena_depth_mist_color : source_color = vec4(0.18, 0.31, 0.34, 1.0);
uniform float arena_depth_mist_amount : hint_range(0.0, 0.5) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 rgb = tex.rgb * v_modulate.rgb;
	if (arena_light_enabled && tex.a > 0.001) {
		vec3 lit = rgb * arena_ambient_tint.rgb;
		float lum = dot(lit, vec3(0.299, 0.587, 0.114));
		float foot_t = smoothstep(0.56, 0.94, UV.y);
		lit = mix(lit, lit * arena_ground_shadow_tint.rgb, foot_t * arena_ground_shadow_strength);
		float top_t = 1.0 - smoothstep(0.14, 0.52, UV.y);
		lit += arena_sky_fill_color.rgb * (top_t * arena_sky_fill_strength * (0.35 + 0.65 * lum));
		lit = mix(lit, arena_depth_mist_color.rgb, clamp(arena_depth_mist_amount, 0.0, 0.5));
		rgb = clamp(lit, vec3(0.0), vec3(1.0));
	}
	COLOR = vec4(rgb, tex.a * v_modulate.a);
}
