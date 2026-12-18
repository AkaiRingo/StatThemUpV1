import { fit, at, cycle, band, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status poison",
  desc: "Rising toxic green bubbles, popping pixel droplets, and subtle floor mist.",
  tags: ["custom", "status", "poison", "toxic", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.2,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#0c1f12", "#174221", "#266e30", "#3da336", "#74d642", "#c8ff6b", "#f4ffc9"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = 0.5 + 0.5 * Math.sin(ph * TAU);

  // Light toxic mist band near feet
  band(p, 0, 1, 13 + pulse * 1.2, 0.32, 1.8, 0.55, C.slice(1, 5), () => true, false);

  // Rising toxic bubbles that pop into tiny pixel droplets
  cycle(t, meta.duration, 10, o.seed, 0.72, (age, life, r) => {
    const k = age / life;
    const x0 = r.range(-15, 15);
    const x = x0 + Math.sin(k * TAU + r.range(0, TAU)) * 1.8;
    const y = r.range(-2, 2) - k * r.range(22, 32);
    if (k < 0.78) {
      const col = at(C.slice(2), 1 - k * 0.5);
      p.circle(x, y, 1.3, col, 0.9);
      p.px(Math.round(x), Math.round(y), C[5]);
      p.light(x, y, C[4], 0.22 * (1 - k));
    } else {
      const pk = (k - 0.78) / 0.22;
      const spread = 1.5 + pk * 3.0;
      const a = (1 - pk) * 0.9;
      p.dot(x - spread, y, C[5], a);
      p.dot(x + spread, y, C[5], a);
      p.dot(x, y - spread * 0.8, WHITE, a * 0.8);
    }
  });
}
