import { fit, at, cycle, sparkle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status buff",
  desc: "Subtle warm golden upward glints rising smoothly around the unit.",
  tags: ["custom", "status", "buff", "up", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.2,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#2e1d05", "#69450d", "#a87419", "#dfa628", "#ffd452", "#ffefb0", "#ffffff"],
    seed: 8,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);

  cycle(t, meta.duration, 8, o.seed, 0.72, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = side * r.range(10, 17);
    const y = r.range(-2, 2) - k * r.range(24, 34);
    const fade = Math.sin(k * Math.PI);
    const col = k < 0.25 ? WHITE : at(C.slice(2), 1 - k * 0.6);

    if (r.next() < 0.35) {
      sparkle(p, x, y, 2, col, C[4], 0.25 * fade);
    } else {
      // Tiny upward chevron / vertical glint
      p.dot(x, y, col, fade * 0.9);
      p.dot(x, y + 1.5, C[3], fade * 0.6);
    }
    p.light(x, y, C[4], 0.2 * fade);
  });
}
