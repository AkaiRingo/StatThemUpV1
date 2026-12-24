import { fit, cycle, TAU, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pulse ring",
  desc: "Seamless looping crisp pixel ground ring with orbiting glints and rising dots.",
  tags: ["custom", "aura", "ring", "magic", "loop"],
  size: [64, 64],
  origin: [32, 42],
  duration: 1.0,
  loop: true,
  fps: 24,
  bg: "dark",
  options: {
    palette: ["#0e2d54", "#1b6a9a", "#3ec4dc", "#b2f5ff", "#ffffff"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = 0.5 + 0.5 * Math.sin(ph * TAU);

  const rx = 14 + Math.round(pulse * 1.5);
  const ry = Math.round(rx * 0.35);
  pixelEllipseRim(p, 0, 0, rx, ry, C[1], 1, 2);
  pixelEllipseRim(p, 0, -1, rx - 1, Math.max(2, ry - 1), C[2], 1, 1);

  const rippleR = 7 + ph * 14;
  const rippleA = Math.sin(ph * Math.PI) * 0.85;
  if (rippleA > 0.1) {
    pixelEllipseRim(p, 0, 0, rippleR, rippleR * 0.35, C[3], rippleA, 1);
  }

  for (let i = 0; i < 2; i++) {
    const a = ph * TAU + i * Math.PI;
    const gx = Math.cos(a) * rx;
    const gy = Math.sin(a) * ry - 1;
    pixelStar4(p, gx, gy, 2, WHITE, C[3], 0, 1);
  }

  cycle(t, meta.duration, 6, o.seed, 0.55, (age, life, r) => {
    const k = age / life;
    const a = r.range(0, TAU);
    const rad = r.range(6, 16);
    const mx = Math.round(Math.cos(a) * rad);
    const my = Math.round(Math.sin(a) * rad * 0.35 - k * 18);
    const col = k < 0.25 ? WHITE : k < 0.65 ? C[3] : C[2];
    p.dot(mx, my, col, Math.sin(k * Math.PI));
  });
}
