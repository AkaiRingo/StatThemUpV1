import { fit, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel arrow projectile",
  desc: "Crisp pixel-art wooden arrow with steel tip, red fletching, and subtle wind ticks.",
  tags: ["custom", "projectile", "arrow", "ranger", "loop"],
  size: [40, 16],
  origin: [32, 8],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#1e1410", "#7c4a24", "#b83028", "#9cb4c8", "#ffffff"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;

  // Outline behind shaft
  p.line(-19, -1, 1, -1, C[0]);
  p.line(-19, 1, 1, 1, C[0]);

  // Wooden shaft
  p.line(-18, 0, 0, 0, C[1]);

  // Red fletching feathers
  p.line(-20, -2, -16, -1, C[2]);
  p.line(-20, 2, -16, 1, C[2]);
  p.dot(-21, -2, C[0]);
  p.dot(-21, 2, C[0]);
  p.dot(-19, -1, WHITE);

  // Steel triangular arrowhead with dark outline
  p.dot(3, 0, C[0]);
  p.dot(2, -1, C[0]);
  p.dot(2, 1, C[0]);
  p.dot(1, -2, C[0]);
  p.dot(1, 2, C[0]);
  p.dot(0, -2, C[0]);
  p.dot(0, 2, C[0]);
  p.px(2, 0, WHITE);
  p.px(1, 0, C[3]);
  p.px(1, -1, WHITE);
  p.px(1, 1, C[3]);
  p.px(0, -1, C[3]);
  p.px(0, 1, C[3]);

  // Two subtle alternating wind ticks trailing cleanly
  const off1 = Math.round(ph * 6);
  const off2 = Math.round(((ph + 0.5) % 1) * 6);
  const a1 = Math.sin(ph * Math.PI);
  const a2 = Math.sin(((ph + 0.5) % 1) * Math.PI);
  if (a1 > 0.2) p.line(-22 - off1, -2, -24 - off1, -2, WHITE, a1);
  if (a2 > 0.2) p.line(-22 - off2, 2, -24 - off2, 2, C[3], a2);
  void TAU;
}
