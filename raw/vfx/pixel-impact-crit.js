import { fit, ease, seg, TAU, WHITE } from "../../core/index.js";
import { pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel impact crit",
  desc: "Dramatic golden-white X-cross flash, 8-ray starburst, and expanding 1px ring.",
  tags: ["custom", "impact", "crit", "one-shot"],
  size: [64, 64],
  origin: [32, 32],
  duration: 0.5625,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#4a1408", "#d83818", "#ffb828", "#fff090", "#ffffff"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Expanding crisp 1px shock ring
  const ringU = seg(u, 0.04, 0.72);
  if (ringU > 0 && ringU < 1) {
    p.ring(0, 0, 5 + ease.outCubic(ringU) * 17, 1.5, ringU < 0.3 ? WHITE : C[2], 1 - ringU);
  }

  // Diagonal X-cross flash
  if (u < 0.58) {
    const k = 1 - u / 0.58;
    const arm = Math.max(3, Math.round(14 * k + 3));
    const col = u < 0.25 ? WHITE : C[3];
    p.line(-arm, -arm, arm, arm, col, k * 1.2);
    p.line(-arm, arm, arm, -arm, col, k * 1.2);
    pixelStar4(p, 0, 0, Math.round(arm * 1.1), WHITE, C[2], C[0], k * 1.3);
  }

  // 8 flying crisp ray ticks
  if (u > 0.08) {
    const ru = seg(u, 0.08, 0.95);
    const rf = 1 - ru;
    for (let i = 0; i < 8; i++) {
      const a = (i / 8) * TAU;
      const r0 = 6 + ease.outCubic(ru) * 11;
      const r1 = r0 + 4 * (1 - ru * 0.5);
      p.line(Math.round(Math.cos(a) * r0), Math.round(Math.sin(a) * r0), Math.round(Math.cos(a) * r1), Math.round(Math.sin(a) * r1), i % 2 === 0 ? C[3] : C[1], rf);
    }
  }
}
