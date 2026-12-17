shader_type canvas_item;

uniform bool enabled = false;
uniform vec4 src_light : source_color = vec4(1.0);
uniform vec4 src_mid : source_color = vec4(0.5);
uniform vec4 src_dark : source_color = vec4(0.25);
uniform vec4 dst_light : source_color = vec4(1.0);
uniform vec4 dst_mid : source_color = vec4(0.5);
uniform vec4 dst_dark : source_color = vec4(0.25);
uniform float tolerance = 0.03;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 out_rgb = tex.rgb;
	if (enabled && tex.a > 0.001) {
		if (distance(tex.rgb, src_light.rgb) <= tolerance) {
			out_rgb = dst_light.rgb;
		} else if (distance(tex.rgb, src_mid.rgb) <= tolerance) {
			out_rgb = dst_mid.rgb;
		} else if (distance(tex.rgb, src_dark.rgb) <= tolerance) {
			out_rgb = dst_dark.rgb;
		}
	}
	COLOR = vec4(out_rgb * v_modulate.rgb, tex.a * v_modulate.a);
}
