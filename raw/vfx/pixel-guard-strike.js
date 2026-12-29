import { fit, ease, seg, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel guard strike",
  desc: "Crisp vertical crescent swing arc with zero shield.",
  tags: ["custom", "melee", "slash", "knight", "one-shot"],
  size: [64, 64],
  origin: [20, 52],
  duration: 0.48,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#1e2b45", "#5a86c8", "#9cd4ff", "#e8f6ff", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Bold vertical crescent arc ")" sweeping forward cleanly without a shield
  const cx = 10 + ease.outCubic(u) * 6;
  const cy = -26;
  const r = 10 + ease.outCubic(u) * 14;
  const fade = u < 0.45 ? 1 : (1 - u) / 0.55;

  // Outer crisp steel-blue body + bright white leading edge
  p.arc(
    cx - 1,
    cy,
    r + 1,
    (k) => 2.5 + 3.0 * Math.sin(k * Math.PI),
    -1.05,
    1.05,
    (k, v) => (v > 0.72 ? WHITE : v > 0.42 ? C[3] : C[2]),
    fade
  );
  if (u < 0.65) {
    const innerFade = 1 - seg(u, 0, 0.65);
    p.arc(
      cx - 3,
      cy,
      Math.max(4, r - 3),
      (k) => 1.5 + 1.5 * Math.sin(k * Math.PI),
      -0.95,
      0.95,
      (k, v) => (v > 0.6 ? C[2] : C[1]),
      innerFade
    );
  }
}
