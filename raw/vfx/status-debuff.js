import { fit, at, cycle, TAU } from "../../core/index.js";

export const meta = {
  name: "Status debuff",
  desc: "Subtle violet-red downward particles drifting down around the unit.",
  tags: ["custom", "status", "debuff", "down", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.2,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#1e0918", "#471436", "#7a1f52", "#b32d62", "#e04f75", "#ff8aa8", "#ffd4e0"],
    seed: 9,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);

  cycle(t, meta.duration, 8, o.seed, 0.72, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = side * r.range(10, 17);
    const y = r.range(-36, -24) + k * r.range(24, 34);
    const fade = Math.sin(k * Math.PI);
    const col = at(C.slice(2), 1 - k * 0.5);

    p.dot(x, y, col, fade * 0.9);
    p.dot(x, y - 1.5, C[2], fade * 0.6);
    p.light(x, y, C[3], 0.18 * fade);
  });
}
