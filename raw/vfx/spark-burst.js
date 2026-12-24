import { fit, ease, seg, burst, TAU, WHITE } from "../../core/index.js";
import { pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Spark burst",
  desc: "Crisp pixel spark flash with an expanding 1px shock ring and 8 flying pixel sparks.",
  tags: ["custom", "impact", "spark", "burst", "one-shot"],
  size: [64, 64],
  origin: [32, 36],
  duration: 0.45,
  loop: false,
  fps: 24,
  bg: "dark",
  options: {
    palette: ["#4a1808", "#c84c14", "#ffaa28", "#ffe478", "#ffffff"],
    seed: 7,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const cy = -6;
  const u = seg(t, 0, meta.duration);

  if (u < 0.35) {
    const k = 1 - u / 0.35;
    const arm = Math.max(2, Math.round(8 * k));
    pixelStar4(p, 0, cy, arm, WHITE, C[3], C[1], Math.min(1, k * 1.4));
    if (u < 0.14) {
      p.circle(0, cy, 3, WHITE);
    }
  }

  const ringU = seg(u, 0.04, 0.58);
  if (ringU > 0 && ringU < 1) {
    const r = 4 + 14 * ease.outCubic(ringU);
    p.ring(0, cy, r, 1.2, ringU < 0.35 ? WHITE : C[2], 1 - ringU);
  }

  burst(8, o.seed, (r, i) => {
    const a = (i / 8) * TAU + r.range(-0.18, 0.18);
    const dist = r.range(4, 9) + ease.outCubic(u) * r.range(12, 17);
    const sx = Math.round(Math.cos(a) * dist);
    const sy = Math.round(cy + Math.sin(a) * dist + u * u * 6);
    const col = u < 0.25 ? WHITE : u < 0.6 ? C[3] : C[1];
    const alpha = Math.max(0, 1 - Math.max(0, u - 0.35) / 0.65);
    if (alpha <= 0.05) return;
    if (u < 0.5) {
      p.rect(sx, sy, 2, 2, col, alpha);
    } else {
      p.dot(sx, sy, col, alpha);
    }
  });
}
