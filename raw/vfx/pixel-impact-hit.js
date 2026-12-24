import { fit, ease, seg, burst, TAU, WHITE } from "../../core/index.js";
import { pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel impact hit",
  desc: "Punchy centered 4-point warm white-yellow pixel hit star with 4 flying sparks.",
  tags: ["custom", "impact", "hit", "one-shot"],
  size: [48, 48],
  origin: [24, 24],
  duration: 0.4375,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#4a1808", "#d05018", "#ffb830", "#fff2a0", "#ffffff"],
    seed: 4,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  if (u < 0.55) {
    const k = 1 - u / 0.55;
    const arm = Math.max(2, Math.round(10 * ease.outCubic(Math.min(1, u * 3.5)) * k + 2));
    pixelStar4(p, 0, 0, arm, WHITE, u < 0.25 ? C[3] : C[2], C[0], Math.min(1, k * 1.4));
  }

  burst(4, o.seed, (r, i) => {
    const a = (i / 4) * TAU + 0.78 + r.range(-0.2, 0.2);
    const d = 4 + ease.outCubic(u) * r.range(10, 14);
    const sx = Math.round(Math.cos(a) * d);
    const sy = Math.round(Math.sin(a) * d);
    const fade = u < 0.45 ? 1 : (1 - u) / 0.55;
    p.rect(sx, sy, 2, 2, u < 0.3 ? WHITE : C[2], fade);
  });
}
