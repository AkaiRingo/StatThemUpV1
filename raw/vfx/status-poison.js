import { fit, cycle, TAU } from "../../core/index.js";
import { pixelEllipseRim, pixelBubble } from "./_pixel_helpers.js";

export const meta = {
  name: "Status poison",
  desc: "Stepped toxic-green foot ring with chunky pixel bubbles rising full unit height.",
  tags: ["custom", "status", "poison", "toxic", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#102a14", "#247028", "#4cc43a", "#b4ff5c", "#f2ffc8"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = Math.round(Math.sin(ph * TAU) * 1);

  pixelEllipseRim(p, 0, 0, 19 + pulse, 5, C[1], 1, 1);
  pixelEllipseRim(p, 0, -1, 17 + pulse, 4, C[2], 0.85, 1);

  cycle(t, meta.duration, 6, o.seed, 0.75, (age, life, r) => {
    const k = age / life;
    const x0 = r.range(-19, 19);
    const x = Math.round(x0 + Math.sin(k * TAU + x0) * 1.4);
    const y = Math.round(-2 - k * r.range(36, 46));
    if (k < 0.76) {
      const rad = r.next() < 0.5 ? 2 : 1;
      pixelBubble(p, x, y, rad, C[0], C[2], C[4], 1);
    } else {
      const pk = (k - 0.76) / 0.24;
      const spread = 1 + Math.round(pk * 3);
      const a = 1 - pk;
      p.dot(x - spread, y, C[3], a);
      p.dot(x + spread, y, C[3], a);
      p.dot(x, y - spread, C[4], a);
      p.dot(x, y + spread, C[2], a);
    }
  });
}
