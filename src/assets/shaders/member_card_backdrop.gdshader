shader_type canvas_item;

uniform vec4 bg_edge_color : source_color = vec4(0.24, 0.29, 0.37, 1.0);
uniform vec4 bg_center_color : source_color = vec4(0.34, 0.41, 0.50, 1.0);
uniform vec4 sigil_color : source_color = vec4(0.74, 0.88, 1.0, 1.0);
uniform vec4 sigil_core_color : source_color = vec4(0.94, 0.97, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.60, 0.82, 1.0, 1.0);
uniform float sigil_intensity : hint_range(0.0, 1.5) = 1.0;
uniform float sigil_scale : hint_range(0.1, 2.0) = 1.0;
uniform int sigil_points = 8;
uniform vec2 card_size = vec2(200.0, 252.0);
uniform float pixel_snap = 2.0;

const float PI_VAL = 3.14159265;
const float TAU_VAL = 6.28318530;

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
	return length(pa - ba * h);
}

float sd_star_point(vec2 p, float r_base, float r_tip, float half_w) {
	// Oriented along +X axis: hollow diamond spear / triangle outline protruding from ring
	if (p.x < r_base - 0.06 || p.x > r_tip + 0.04) {
		float tip_d = length(p - vec2(r_tip, 0.0));
		float base_d = min(length(p - vec2(r_base, half_w)), length(p - vec2(r_base, -half_w)));
		return min(tip_d, base_d);
	}
	vec2 ap = vec2(p.x, abs(p.y));
	float d_outer = sd_segment(ap, vec2(r_base, half_w), vec2(r_tip, 0.0));
	float d_spine = sd_segment(ap, vec2(r_base + 0.02, 0.0), vec2(r_tip - 0.04, 0.0));
	float d_inner_edge = sd_segment(ap, vec2(r_base + 0.015, half_w * 0.42), vec2(r_tip - 0.08, 0.0));
	return min(d_outer, min(d_inner_edge * 1.15, d_spine + 0.006));
}

float sd_rune_glyph(vec2 local_p, int kind) {
	// local_p.x = radial offset centered at 0, local_p.y = tangential offset centered at 0
	float h = 0.040;
	float w = 0.028;
	if (kind == 0) {
		// Vertical bar + side cross tick + dot
		float d_bar = sd_segment(local_p, vec2(-h, 0.0), vec2(h, 0.0));
		float d_tick = sd_segment(local_p, vec2(0.012, -w * 0.7), vec2(0.012, w * 0.7));
		float d_dot = length(local_p - vec2(-h * 0.65, w * 0.75)) - 0.007;
		return min(d_bar, min(d_tick, d_dot));
	} else if (kind == 1) {
		// Hollow diamond rune
		vec2 ap = abs(local_p);
		float d_edge = sd_segment(ap, vec2(h * 0.9, 0.0), vec2(0.0, w * 0.85));
		float d_core = length(local_p) - 0.008;
		return min(d_edge, d_core);
	}
	// Chevron / X rune
	float d_a = sd_segment(local_p, vec2(-h * 0.85, -w * 0.7), vec2(h * 0.85, w * 0.7));
	float d_b = sd_segment(local_p, vec2(-h * 0.85, w * 0.7), vec2(h * 0.85, -w * 0.7));
	float d_cap = sd_segment(local_p, vec2(h * 0.85, -w * 0.65), vec2(h * 0.85, w * 0.65));
	return min(min(d_a, d_b), d_cap);
}

void fragment() {
	vec2 sz = max(card_size, vec2(1.0));
	float snap = max(pixel_snap, 1.0);
	vec2 px = (floor((UV * sz) / snap) + 0.5) * snap;
	vec2 uv_s = px / sz;

	// Chamber gradient: brighter central aura fading to richer, darker corners/edges
	vec2 center_px = vec2(sz.x * 0.5, sz.y * 0.485);
	float unit = max(min(sz.x, sz.y) * 0.47, 1.0);
	vec2 p = (px - center_px) / unit;
	float r = length(p);
	float angle = atan(p.y, p.x);

	float radial_t = clamp(1.0 - r * 0.62, 0.0, 1.0);
	float vert_t = 1.0 - abs(uv_s.y - 0.48) * 1.45;
	float grad_t = clamp(radial_t * 0.72 + clamp(vert_t, 0.0, 1.0) * 0.28, 0.0, 1.0);
	vec3 col = mix(bg_edge_color.rgb, bg_center_color.rgb, grad_t);

	// Subtle top/bottom vignette inside chamber
	float edge_v = smoothstep(0.32, 0.52, abs(uv_s.y - 0.5));
	float edge_h = smoothstep(0.36, 0.52, abs(uv_s.x - 0.5));
	col *= (1.0 - (edge_v * 0.26 + edge_h * 0.16));

	if (sigil_intensity > 0.001) {
		float safe_scale = max(sigil_scale, 0.1);
		vec2 sp = p / safe_scale;
		float sr = r / safe_scale;

		// Concentric rings
		float d_outer_ring = abs(sr - 0.68) - 0.018;
		float d_inner_ring = abs(sr - 0.53) - 0.013;
		float d_core_ring = abs(sr - 0.24) - 0.010;
		float d_ring_accent = abs(sr - 0.605) - 0.004;

		// Rarity-specific outer star spikes
		float d_points = 10.0;
		if (sigil_points == 2) {
			float step2 = PI_VAL;
			float a2 = mod(angle + TAU_VAL + step2 * 0.5, step2) - step2 * 0.5;
			vec2 p2 = vec2(cos(a2), sin(a2)) * sr;
			d_points = sd_star_point(p2, 0.66, 0.96, 0.145) - 0.012;
		} else if (sigil_points == 3) {
			float step3 = TAU_VAL / 3.0;
			float a3 = mod(angle + PI_VAL * 0.5 + TAU_VAL + step3 * 0.5, step3) - step3 * 0.5;
			vec2 p3 = vec2(cos(a3), sin(a3)) * sr;
			d_points = sd_star_point(p3, 0.66, 0.96, 0.145) - 0.012;
		} else if (sigil_points == 4) {
			float step4 = TAU_VAL / 4.0;
			float a4 = mod(angle + TAU_VAL + step4 * 0.5, step4) - step4 * 0.5;
			vec2 p4 = vec2(cos(a4), sin(a4)) * sr;
			d_points = sd_star_point(p4, 0.66, 0.96, 0.145) - 0.012;
		} else if (sigil_points == 5) {
			float step5 = TAU_VAL / 5.0;
			float a5 = mod(angle + PI_VAL * 0.5 + TAU_VAL + step5 * 0.5, step5) - step5 * 0.5;
			vec2 p5 = vec2(cos(a5), sin(a5)) * sr;
			d_points = sd_star_point(p5, 0.66, 0.96, 0.135) - 0.012;
		} else if (sigil_points >= 8) {
			// 4 prominent cardinal spear points (0, 90, 180, 270 deg)
			float card_step = TAU_VAL / 4.0;
			float card_a = mod(angle + TAU_VAL + card_step * 0.5, card_step) - card_step * 0.5;
			vec2 p_card = vec2(cos(card_a), sin(card_a)) * sr;
			float d_card_pts = sd_star_point(p_card, 0.66, 0.96, 0.145) - 0.012;

			// 4 medium diagonal star points (45, 135, 225, 315 deg)
			float diag_a = mod(angle - PI_VAL * 0.25 + TAU_VAL + card_step * 0.5, card_step) - card_step * 0.5;
			vec2 p_diag = vec2(cos(diag_a), sin(diag_a)) * sr;
			float d_diag_pts = sd_star_point(p_diag, 0.66, 0.84, 0.095) - 0.010;
			d_points = min(d_card_pts, d_diag_pts);
		}

		// 12 arcane rune glyphs in the band between r = 0.55 and r = 0.66
		float glyph_step = TAU_VAL / 12.0;
		float shifted_a = angle + PI_VAL;
		float g_idx_f = floor(shifted_a / glyph_step);
		int g_kind = int(mod(g_idx_f, 3.0));
		float g_a = mod(shifted_a, glyph_step) - glyph_step * 0.5;
		vec2 g_local = vec2(sr - 0.605, g_a * 0.605);
		float d_glyphs = sd_rune_glyph(g_local, g_kind) - 0.009;
		float glyph_band = 1.0 - smoothstep(0.065, 0.095, abs(sr - 0.605));
		d_glyphs = mix(1.0, d_glyphs, glyph_band);

		// Subtle inner octagram (two 45-deg offset squares clipped inside r < 0.53)
		vec2 ap1 = abs(sp);
		float d_sq1 = abs(max(ap1.x, ap1.y) - 0.37) - 0.009;
		float cs = 0.70710678;
		vec2 pr = vec2(sp.x * cs - sp.y * cs, sp.x * cs + sp.y * cs);
		vec2 ap2 = abs(pr);
		float d_sq2 = abs(max(ap2.x, ap2.y) - 0.37) - 0.009;
		float d_octa = min(d_sq1, d_sq2);
		float inner_mask = step(sr, 0.535);
		d_octa = mix(1.0, d_octa, inner_mask);

		// Combine SDF distances
		float d_main = min(min(d_outer_ring, d_inner_ring), d_points);
		float d_detail = min(min(d_glyphs, d_octa), min(d_core_ring, d_ring_accent + 0.015));

		// Multi-layered radiance
		float aura = exp(-sr * sr * 2.6) * 0.20 * sigil_intensity;
		col += glow_color.rgb * aura;

		float halo_main = exp(-max(d_main, 0.0) * 18.0) * 0.28 * sigil_intensity;
		float halo_detail = exp(-max(d_detail, 0.0) * 22.0) * 0.12 * sigil_intensity;
		col += glow_color.rgb * (halo_main + halo_detail);

		// Crisp sigil strokes + hot core
		float px_aa = max(snap / (unit * safe_scale) * 0.65, 0.012);
		float stroke_main = 1.0 - smoothstep(-0.002, px_aa, d_main);
		float stroke_detail = (1.0 - smoothstep(-0.002, px_aa * 0.9, d_detail)) * 0.78;
		float stroke_core = 1.0 - smoothstep(-0.008, 0.004, d_main);

		float detail_alpha = clamp(stroke_detail * sigil_intensity, 0.0, 1.0);
		col = mix(col, sigil_color.rgb, detail_alpha * 0.56);

		float main_alpha = clamp(stroke_main * sigil_intensity, 0.0, 1.0);
		col = mix(col, sigil_color.rgb, main_alpha * 0.80);

		float core_alpha = clamp(stroke_core * sigil_intensity, 0.0, 1.0);
		col = mix(col, sigil_core_color.rgb, core_alpha * 0.36);
	}

	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
