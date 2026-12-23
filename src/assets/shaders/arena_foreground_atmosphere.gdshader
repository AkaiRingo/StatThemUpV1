shader_type canvas_item;

uniform vec4 ray_color : source_color = vec4(0.52, 0.80, 0.88, 1.0);
uniform vec4 mote_color : source_color = vec4(0.76, 0.96, 0.56, 1.0);
uniform float ray_strength : hint_range(0.0, 0.25) = 0.055;
uniform float mote_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec2 pixel_grid = vec2(498.0, 214.0);

void fragment() {
	vec2 grid = max(pixel_grid, vec2(1.0));
	vec2 px = floor(UV * grid);
	vec2 px_uv = (px + vec2(0.5)) / grid;

	// Subtle angled canopy light shafts from central clearing gap
	float sway = sin(TIME * 0.28) * 0.012;
	float diag_a = px_uv.x + (px_uv.y - 0.10) * 0.30 - 0.46 + sway;
	float shaft_a = 1.0 - smoothstep(0.015, 0.085, abs(diag_a));
	float diag_b = px_uv.x - (px_uv.y - 0.05) * 0.22 - 0.58 - sway * 0.8;
	float shaft_b = 1.0 - smoothstep(0.010, 0.065, abs(diag_b));
	float ray_y_fade = (1.0 - smoothstep(0.32, 0.86, px_uv.y)) * smoothstep(0.0, 0.12, px_uv.y);
	float ray_a = clamp((shaft_a * 0.65 + shaft_b * 0.45) * ray_y_fade * ray_strength, 0.0, 0.25);

	// 8 sparse pixel-snapped drifting firefly / forest pollen motes
	float mote_a = 0.0;
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		float seed_x = fract(sin(fi * 12.9898 + 1.23) * 43758.5453);
		float seed_y = fract(sin(fi * 78.2330 + 4.56) * 24634.6345);
		float mx = 0.08 + 0.84 * fract(seed_x + TIME * (0.008 + 0.004 * fract(fi * 0.37)) + sin(TIME * (0.45 + fi * 0.07) + fi) * 0.018);
		float my = 0.18 + 0.66 * fract(seed_y + sin(TIME * (0.34 + fi * 0.05) + fi * 2.1) * 0.06);
		vec2 m_px = floor(vec2(mx, my) * grid);
		float dist = max(abs(px.x - m_px.x), abs(px.y - m_px.y));
		float twinkle = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TIME * (1.2 + fi * 0.23) + fi * 1.9), 2.0);
		if (dist < 0.6) {
			mote_a = max(mote_a, twinkle * mote_strength);
		} else if (dist < 1.6) {
			mote_a = max(mote_a, twinkle * mote_strength * 0.22);
		}
	}

	float out_a = clamp(ray_a + mote_a * (1.0 - ray_a), 0.0, 0.90);
	vec3 out_rgb = vec3(0.0);
	if (out_a > 0.0001) {
		out_rgb = (ray_color.rgb * ray_a * (1.0 - mote_a) + mote_color.rgb * mote_a) / out_a;
	}

	COLOR = vec4(out_rgb, out_a);
}
