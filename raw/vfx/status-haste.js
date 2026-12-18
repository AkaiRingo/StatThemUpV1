import { fit, at, cycle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status haste",
  desc: "Crisp cyan-blue horizontal speed streaks trailing left with swirling wind sparks.",
  tags: ["custom", "status", "haste", "speed", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 0.9,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#102054", "#1f4799", "#3478e0", "#5cb8ff", "#a3e4ff", "#d8f8ff", "#ffffff"],
    seed: 4,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);

  // Horizontal speed streaks zipping backward (left) past the unit
  cycle(t, meta.duration, 9, o.seed, 0.42, (age, life, r) => {
    const k = age / life;
    const x0 = r.range(4, 16);
    const x = x0 - k * r.range(24, 34);
    const y = r.range(-34, -2);
    const len = r.range(5, 9) * Math.sin(k * Math.PI);
    if (len < 0.6) return;
    const col = k < 0.35 ? WHITE : at(C.slice(2), 1 - k);
    p.line(x, y, x - len, y, col, Math.sin(k * Math.PI) * 0.9);
    p.light(x - len * 0.5, y, C[3], 0.2 * (1 - k));
  });

  // Swirling wind motes around torso/feet
  cycle(t, meta.duration, 8, o.seed + 11, 0.5, (age, life, r) => {
    const k = age / life;
    const a = r.range(0, TAU) + k * TAU * 0.6;
    const rx = r.range(9, 17);
    const x = Math.cos(a) * rx - k * 4;
    const y = r.range(-26, -2) + Math.sin(a) * 3.0;
    p.dot(x, y, k < 0.25 ? WHITE : C[4], Math.sin(k * Math.PI) * 0.85);
  });
}
