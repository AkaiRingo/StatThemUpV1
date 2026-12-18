import { fit, band, sparkle, cycle, at, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status taunt",
  desc: "Warm pulsing gold-red aggro ground ring with orbiting sparks at feet.",
  tags: ["custom", "status", "taunt", "aggro", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.0,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#380a08", "#801812", "#c93218", "#f06822", "#ffae38", "#ffe47a", "#ffffff"],
    seed: 6,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = 0.5 + 0.5 * Math.sin(ph * TAU);

  const r = 15 + pulse * 1.5;
  band(p, 0, 1, r, 0.34, 2.2, 0.85, C.slice(2), () => true, false);

  for (let i = 0; i < 3; i++) {
    const a = ph * TAU + (i * TAU) / 3;
    const gx = Math.cos(a) * r;
    const gy = 1 + Math.sin(a) * r * 0.34;
    sparkle(p, gx, gy, 2, WHITE, C[4], 0.4);
  }

  cycle(t, meta.duration, 8, o.seed, 0.5, (age, life, rng) => {
    const k = age / life;
    const a = rng.range(0, TAU);
    const rad = rng.range(11, 17);
    const mx = Math.cos(a) * rad;
    const my = 1 + Math.sin(a) * rad * 0.34 - k * 14;
    p.dot(mx, my, at(C.slice(3), 1 - k), 1 - k * 0.8);
    p.light(mx, my, C[3], 0.22 * (1 - k));
  });
}
