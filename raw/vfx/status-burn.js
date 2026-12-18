import { fit, at, cycle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status burn",
  desc: "Crackling pixel flames and rising ember sparks licking around the unit.",
  tags: ["custom", "status", "burn", "fire", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.0,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#3a0d08", "#8a1f17", "#d9381e", "#ff7722", "#ffb833", "#fff099", "#ffffff"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);
  const ph = (t % meta.duration) / meta.duration;

  // Two small flickering flame tongues on left and right flanks
  for (let side = -1; side <= 1; side += 2) {
    const fx = side * 12;
    const sway = Math.sin(ph * TAU * 2 + side) * 1.4;
    const h = 8 + 2.5 * Math.sin(ph * TAU * 3 + side * 1.7);
    p.ellipse(fx, -4, 3.2, 4.2, C[2], 0.8);
    p.line(fx, -2, fx + sway, -2 - h, C[3], 0.9);
    p.dot(fx + sway * 0.6, -5, C[4], 0.95);
    p.px(Math.round(fx + sway * 0.3), -4, C[5]);
    p.glow(fx, -6, 8, C[3], 0.25);
  }

  // Seamlessly repeating rising embers & sparks
  cycle(t, meta.duration, 12, o.seed, 0.55, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x0 = side * r.range(7, 16);
    const x = x0 + Math.sin(k * TAU + r.range(0, TAU)) * 2.2;
    const y = r.range(-6, 0) - k * r.range(18, 28);
    const col = k < 0.2 ? WHITE : at(C.slice(2), 1 - k);
    p.dot(x, y, col, (1 - k) * 0.95);
    p.light(x, y, C[3], 0.28 * (1 - k));
  });
}
