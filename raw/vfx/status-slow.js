import { fit, at, cycle, band, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status slow",
  desc: "Slowly sinking ice-blue drops with cool floor wave rings.",
  tags: ["custom", "status", "slow", "ice", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.4,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#0b1e2b", "#133b52", "#1e617d", "#3a94ad", "#70c8d6", "#b5eff2", "#ebffff"],
    seed: 7,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);
  const ph = (t % meta.duration) / meta.duration;

  // Cool pulsing small ripple ring at feet
  const r = 8 + ph * 9;
  const ringAlpha = Math.sin(ph * Math.PI) * 0.65;
  if (ringAlpha > 0.05) {
    band(p, 0, 1, r, 0.34, 1.3, ringAlpha, C.slice(2, 6), () => true, false);
  }

  // Slowly descending frost drops that splash gently at ground level
  cycle(t, meta.duration, 7, o.seed, 0.95, (age, life, rRng) => {
    const k = age / life;
    const side = rRng.next() < 0.5 ? -1 : 1;
    const x = side * rRng.range(9, 17);
    if (k < 0.75) {
      const fk = k / 0.75;
      const y = -32 + fk * 31;
      p.dot(x, y - 1.5, C[3], 0.6);
      p.px(Math.round(x), Math.round(y), C[5]);
      p.dot(x, y, C[4], 0.85);
      p.light(x, y, C[4], 0.2);
    } else {
      const rk = (k - 0.75) / 0.25;
      const span = 1.5 + rk * 4.0;
      const a = (1 - rk) * 0.8;
      p.line(x - span, 0, x + span, 0, rk < 0.4 ? WHITE : C[4], a);
    }
  });
}
