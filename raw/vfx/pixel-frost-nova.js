import { fit, ease, seg, burst, TAU, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelDiamond } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel frost nova",
  desc: "Expanding 6-point cyan-white snowflake ground ring with 5 erupting ice crystals.",
  tags: ["custom", "aoe", "ice", "frost", "mage", "one-shot"],
  size: [104, 68],
  origin: [52, 56],
  duration: 0.785,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#102c52", "#2872b8", "#62c8ff", "#d4f6ff", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const expand = ease.outCubic(Math.min(1, u * 2.2));
  const fade = u < 0.56 ? 1 : (1 - u) / 0.44;
  const rx = 10 + expand * 32;
  const ry = Math.max(3, Math.round(rx * 0.22));
  const gy = -2;

  // 6-point snowflake ground spokes + stepped ellipse ring
  pixelEllipseRim(p, 0, gy, rx, ry, C[1], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(4, rx - 3), Math.max(2, ry - 1), C[3], fade, 1);
  for (let i = 0; i < 6; i++) {
    const a = (i / 6) * TAU;
    const tx = Math.round(Math.cos(a) * rx);
    const ty = Math.round(gy + Math.sin(a) * ry);
    p.line(0, gy, tx, ty, i % 2 === 0 ? WHITE : C[2], fade);
  }

  // 5 chunky stepped diamond ice crystals bursting upward
  const spires = [
    { x: -30, h: 20, w: 4, d: 0.12 },
    { x: -15, h: 28, w: 5, d: 0.06 },
    { x: 0, h: 35, w: 6, d: 0.0 },
    { x: 15, h: 27, w: 5, d: 0.08 },
    { x: 30, h: 19, w: 4, d: 0.14 },
  ];
  if (u < 0.78) {
    for (const s of spires) {
      const su = ease.outBack(seg(u, s.d, s.d + 0.26));
      if (su <= 0.05) continue;
      const curH = Math.max(4, Math.round(s.h * su));
      const cy = gy - Math.round(curH * 0.5);
      const cf = u < 0.52 ? 1 : (0.78 - u) / 0.26;
      pixelDiamond(p, s.x, cy, s.w, Math.round(curH * 0.5), C[2], C[0], cf);
      // Dark shadow facet on right half & bright white highlight on left edge
      for (let dy = -Math.round(curH * 0.4); dy <= Math.round(curH * 0.35); dy++) {
        p.dot(s.x + 1, cy + dy, C[1], cf);
        p.dot(s.x - 1, cy + dy, dy < 0 ? WHITE : C[3], cf);
      }
      p.dot(s.x, cy - Math.round(curH * 0.5), WHITE, cf);
    }
  }

  // Shattering into 8 crisp pixel ice shards after peak
  if (u > 0.45) {
    const sh = seg(u, 0.45, 0.98);
    const sf = 1 - sh;
    burst(8, o.seed, (r, i) => {
      const sx = Math.round((i - 3.5) * 9 + r.range(-3, 3) + (i < 4 ? -sh * 8 : sh * 8));
      const sy = Math.round(-12 - r.range(6, 22) + sh * 18);
      p.rect(sx, sy, 2, 2, i % 2 === 0 ? WHITE : C[3], sf);
    });
  }
}
