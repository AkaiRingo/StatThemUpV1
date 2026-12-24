import { fit, cycle, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status haste",
  desc: "Crisp cyan-white horizontal pixel wind-streaks zipping across full unit height.",
  tags: ["custom", "status", "haste", "speed", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.714,
  loop: true,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#102e64", "#2874d8", "#5ec4ff", "#b8eeff", "#ffffff"],
    seed: 4,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);

  cycle(t, meta.duration, 7, o.seed, 0.42, (age, life, r) => {
    const k = age / life;
    const xHead = Math.round(r.range(10, 22) - k * r.range(26, 36));
    const y = Math.round(r.range(-46, -6));
    const len = Math.max(3, Math.round(r.range(6, 11) * (0.6 + 0.4 * Math.sin(k * Math.PI))));
    const a = Math.sin(k * Math.PI);
    if (a < 0.12) return;
    p.line(xHead, y, xHead + len, y, (u) => (u < 0.25 ? WHITE : u < 0.65 ? C[3] : C[2]), a);
    if (len >= 8) {
      p.dot(xHead + 2, y + 1, C[1], a * 0.75);
    }
  });
}
