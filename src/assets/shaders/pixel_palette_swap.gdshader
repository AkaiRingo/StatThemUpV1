shader_type canvas_item;

uniform bool enabled = false;
uniform bool use_luminance_ramp = true;
uniform bool has_highlight = false;
uniform bool has_outline = false;
uniform vec4 src_outline : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 src_dark : source_color = vec4(0.25, 0.25, 0.25, 1.0);
uniform vec4 src_mid : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 src_light : source_color = vec4(1.0);
uniform vec4 src_highlight : source_color = vec4(1.0);
uniform vec4 dst_outline : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 dst_dark : source_color = vec4(0.25, 0.25, 0.25, 1.0);
uniform vec4 dst_mid : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 dst_light : source_color = vec4(1.0);
uniform vec4 dst_highlight : source_color = vec4(1.0);
uniform float tolerance = 0.03;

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

float _luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 out_rgb = tex.rgb;
	if (enabled && tex.a > 0.001) {
		if (use_luminance_ramp) {
			float lum = _luma(tex.rgb);
			float l_outline = _luma(src_outline.rgb);
			float l_dark = _luma(src_dark.rgb);
			float l_mid = _luma(src_mid.rgb);
			float l_light = _luma(src_light.rgb);
			float l_highlight = _luma(src_highlight.rgb);

			if (has_outline && lum <= l_outline) {
				out_rgb = dst_outline.rgb;
			} else if (has_outline && lum < l_dark) {
				float t = clamp((lum - l_outline) / max(0.0001, l_dark - l_outline), 0.0, 1.0);
				out_rgb = mix(dst_outline.rgb, dst_dark.rgb, t);
			} else if (lum <= l_dark) {
				out_rgb = dst_dark.rgb;
			} else if (lum < l_mid) {
				float t = clamp((lum - l_dark) / max(0.0001, l_mid - l_dark), 0.0, 1.0);
				out_rgb = mix(dst_dark.rgb, dst_mid.rgb, t);
			} else if (lum < l_light) {
				float t = clamp((lum - l_mid) / max(0.0001, l_light - l_mid), 0.0, 1.0);
				out_rgb = mix(dst_mid.rgb, dst_light.rgb, t);
			} else if (has_highlight && lum < l_highlight) {
				float t = clamp((lum - l_light) / max(0.0001, l_highlight - l_light), 0.0, 1.0);
				out_rgb = mix(dst_light.rgb, dst_highlight.rgb, t);
			} else if (has_highlight) {
				out_rgb = dst_highlight.rgb;
			} else {
				out_rgb = dst_light.rgb;
			}
		} else {
			if (distance(tex.rgb, src_light.rgb) <= tolerance) {
				out_rgb = dst_light.rgb;
			} else if (distance(tex.rgb, src_mid.rgb) <= tolerance) {
				out_rgb = dst_mid.rgb;
			} else if (distance(tex.rgb, src_dark.rgb) <= tolerance) {
				out_rgb = dst_dark.rgb;
			}
		}
	}
	vec3 final_rgb = out_rgb * v_modulate.rgb;
	if (arena_light_enabled && tex.a > 0.001) {
		vec3 lit = final_rgb * arena_ambient_tint.rgb;
		float lum = dot(lit, vec3(0.299, 0.587, 0.114));
		float foot_t = smoothstep(0.56, 0.94, UV.y);
		lit = mix(lit, lit * arena_ground_shadow_tint.rgb, foot_t * arena_ground_shadow_strength);
		float top_t = 1.0 - smoothstep(0.14, 0.52, UV.y);
		lit += arena_sky_fill_color.rgb * (top_t * arena_sky_fill_strength * (0.35 + 0.65 * lum));
		lit = mix(lit, arena_depth_mist_color.rgb, clamp(arena_depth_mist_amount, 0.0, 0.5));
		final_rgb = clamp(lit, vec3(0.0), vec3(1.0));
	}
	COLOR = vec4(final_rgb, tex.a * v_modulate.a);
}
