import { fit, ease, seg, burst, TAU, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelDiamond, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel arcane meteor",
  desc: "Chunky violet-cyan crystal meteor slamming down at 0.14s into a rune-ring burst.",
  tags: ["custom", "aoe", "arcane", "meteor", "mage", "one-shot"],
  size: [104, 84],
  origin: [52, 72],
  duration: 0.8125,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#200e48", "#5c2bc4", "#a864ff", "#64e8ff", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const impactT = 0.14;
  const gy = -3;

  if (t < impactT) {
    // Diagonal meteor fall from (-34, -60) down to (0, -6) right at combat impact (0.14s)
    const fu = ease.inQuad(seg(t, 0, impactT));
    const mx = Math.round(-34 + fu * 34);
    const my = Math.round(-60 + fu * 54);

    // Crisp stepped comet tail behind meteor
    for (let i = 1; i <= 6; i++) {
      const tx = mx - i * 4;
      const ty = my - i * 6;
      if (ty < -66 || tx < -46) continue;
      const r = Math.max(1.5, 6.0 - i * 0.85);
      p.circle(tx, ty, r + 0.6, C[0], 1 - i * 0.12);
      p.circle(tx, ty, r, i <= 2 ? C[2] : C[1], 1 - i * 0.12);
      if (i <= 3) p.circle(tx, ty, Math.max(1, r * 0.5), i === 1 ? C[3] : C[2], 1 - i * 0.14);
    }

    // Chunky violet-cyan crystal meteorite with golden-white core
    pixelDiamond(p, mx, my, 7, 7, C[1], C[0], 1);
    pixelDiamond(p, mx + 1, my + 1, 5, 5, C[2], 0, 1);
    p.circle(mx + 1, my + 1, 3, C[3]);
    p.circle(mx + 1, my + 1, 1.5, WHITE);
    return;
  }

  const iu = seg(t, impactT, meta.duration);
  const fade = iu < 0.56 ? 1 : (1 - iu) / 0.44;

  // Bright impact star flash right on landing
  if (iu < 0.42) {
    const k = 1 - iu / 0.42;
    pixelStar4(p, 0, gy - 6, Math.round(16 * k + 4), WHITE, C[3], C[1], Math.min(1, k * 1.45));
    if (iu < 0.16) {
      p.circle(0, gy - 6, 9, WHITE);
    }
  }

  // Expanding violet-cyan diamond rune-ring on the ground
  const rx = 10 + ease.outCubic(Math.min(1, iu * 2.2)) * 31;
  const ry = Math.max(3, Math.round(rx * 0.24));
  pixelEllipseRim(p, 0, gy, rx, ry, C[0], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(4, rx - 2), Math.max(2, ry - 1), C[2], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(3, rx - 6), Math.max(2, ry - 2), C[3], fade * 0.85, 1);

  // Inner 4-point rune ticks
  if (iu < 0.75) {
    for (let i = 0; i < 4; i++) {
      const a = (i / 4) * TAU + Math.PI / 4;
      pixelDiamond(p, Math.cos(a) * rx * 0.72, gy - 1 + Math.sin(a) * ry * 0.72, 2, 2, C[3], C[0], fade);
    }
  }

  // 6 violet-cyan pixel star fragments popping outward and fading
  burst(6, o.seed, (r, i) => {
    const a = (i / 6) * TAU - Math.PI / 2 + r.range(-0.2, 0.2);
    const d = 6 + ease.outCubic(iu) * r.range(24, 34);
    const fx = Math.round(Math.cos(a) * d);
    const fy = Math.round(gy - 8 + Math.sin(a) * d * 0.58 - (1 - iu) * 8 + iu * iu * 16);
    if (fy < -66 || fy > 6 || fx < -46 || fx > 46) return;
    if (i % 2 === 0) {
      pixelStar4(p, fx, fy, iu < 0.45 ? 2 : 1, WHITE, C[2], 0, fade);
    } else {
      pixelDiamond(p, fx, fy, 2, 2, C[3], C[1], fade);
    }
  });
}
