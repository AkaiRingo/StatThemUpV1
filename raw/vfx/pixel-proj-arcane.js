import { fit, cycle, TAU, WHITE } from "../../core/index.js";
import { pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel arcane bolt",
  desc: "Compact spinning violet pixel star-bolt with bright lavender core and trailing dots.",
  tags: ["custom", "projectile", "arcane", "mage", "loop"],
  size: [36, 20],
  origin: [26, 10],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#22104a", "#6030c8", "#a46cff", "#e2ccff", "#ffffff"],
    seed: 4,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const diag = Math.sin(ph * TAU * 2) > 0;

  // Compact violet trailing pixel dots
  cycle(t, meta.duration, 3, o.seed, 0.42, (age, life, r) => {
    const k = age / life;
    const x = Math.round(-5 - k * 14);
    const y = Math.round(Math.sin(k * TAU + r.range(0, TAU)) * 2);
    p.dot(x, y, k < 0.3 ? C[3] : k < 0.7 ? C[2] : C[1], 1 - k * 0.75);
  });

  // Main star-bolt rotating between cardinal (+) and diagonal (x)
  if (diag) {
    for (let d = 1; d <= 3; d++) {
      const col = d === 1 ? C[3] : C[2];
      p.dot(d, d, col);
      p.dot(-d, d, col);
      p.dot(d, -d, col);
      p.dot(-d, -d, col);
    }
    p.circle(0, 0, 2.2, C[0]);
    p.circle(0, 0, 1.5, C[3]);
    p.px(0, 0, WHITE);
  } else {
    pixelStar4(p, 0, 0, 4, WHITE, C[2], C[0], 1);
  }
}
