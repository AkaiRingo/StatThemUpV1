import { fit, cycle, TAU, WHITE } from "../../core/index.js";
import { pixelDiamond, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel holy bolt",
  desc: "Warm golden diamond-cross pixel bolt with white center and cream flecks.",
  tags: ["custom", "projectile", "holy", "cleric", "loop"],
  size: [36, 20],
  origin: [26, 10],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#4a2c08", "#c88618", "#ffd44a", "#fff4b8", "#ffffff"],
    seed: 6,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = Math.sin(ph * TAU * 2) > 0 ? 4 : 3;

  cycle(t, meta.duration, 3, o.seed, 0.42, (age, life, r) => {
    const k = age / life;
    const x = Math.round(-5 - k * 14);
    const y = Math.round(r.range(-2, 2));
    p.dot(x, y, k < 0.35 ? WHITE : C[3], 1 - k * 0.75);
  });

  pixelDiamond(p, 0, 0, 4, 3, C[2], C[0], 1);
  pixelStar4(p, 0, 0, pulse, WHITE, C[3], 0, 1);
}
