import { Particles, Lights, P, Rng, fit, sparkle, ease, seg, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Spark burst",
  desc: "Crisp radial spark burst with a bright center flash, thin expanding shock ring, and fading gravity sparks.",
  tags: ["custom", "impact", "spark", "burst", "one-shot"],
  size: [64, 64],
  origin: [32, 36],
  duration: 0.65,
  loop: false,
  fps: 24,
  bg: "dark",
  options: {
    palette: ["#1a0905", "#5a1a08", "#a8380a", "#e66c14", "#ffb028", "#ffe478", "#ffffff"],
    seed: 7,
  },
};

export function create(o) {
  const C = fit(o.palette, 7);
  const R = new Rng(o.seed);
  const cy = -6;
  const ps = new Particles({
    rng: R,
    ground: () => 14,
    sparks: [WHITE, C[5], C[4], C[2]],
  });
  const lights = new Lights();
  lights.add(0, cy, 22, C[4], 0.55, 0.26);

  for (let i = 0; i < 22; i++) {
    const a = (i / 22) * TAU + R.range(-0.18, 0.18);
    const sp = R.range(36, 86);
    const life = R.range(0.2, 0.44);
    const kind = i % 5 === 0 ? P.STAR : P.SPARK;
    ps.spawn(kind, 0, cy, Math.cos(a) * sp, Math.sin(a) * sp - 18, life, C[4], 1, R.range(0, 0.04));
  }

  let t = 0;
  return {
    update(dt) {
      t += dt;
      ps.update(dt);
      lights.update(dt);
    },
    draw(p) {
      if (t < 0.14) {
        const k = 1 - t / 0.14;
        const arm = Math.max(2, Math.round(9 * k));
        sparkle(p, 0, cy, arm, WHITE, C[5], 0.7 * k);
        if (t < 0.06) {
          p.circle(0, cy, 4 * (1 - t / 0.06) + 1, WHITE);
        }
      }

      const ringU = seg(t, 0, 0.24);
      if (ringU > 0 && ringU < 1) {
        const r = 4 + 17 * ease.outCubic(ringU);
        const alpha = (1 - ringU) * 0.9;
        p.ring(0, cy, r, 1.4, ringU < 0.35 ? WHITE : C[5], alpha);
      }

      ps.draw(p);
      lights.draw(p);
    },
  };
}
