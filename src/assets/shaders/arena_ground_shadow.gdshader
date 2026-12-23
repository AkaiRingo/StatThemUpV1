shader_type canvas_item;

uniform vec4 shadow_color : source_color = vec4(0.03, 0.06, 0.04, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec2 pixel_grid = vec2(32.0, 10.0);

void fragment() {
	vec2 grid = max(pixel_grid, vec2(1.0));
	vec2 px_uv = (floor(UV * grid) + vec2(0.5)) / grid;
	vec2 p = (px_uv - vec2(0.5)) * 2.0;
	float d = length(p);

	float alpha = 0.0;
	if (d < 0.48) {
		alpha = 0.62;
	} else if (d < 0.78) {
		alpha = 0.38;
	} else if (d < 0.98) {
		alpha = 0.16;
	}

	COLOR = vec4(shadow_color.rgb, alpha * shadow_color.a * opacity);
}
