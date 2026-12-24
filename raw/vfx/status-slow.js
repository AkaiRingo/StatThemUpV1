import { fit, cycle, TAU } from "../../core/index.js";
import { pixelEllipseRim, pixelDiamond } from "./_pixel_helpers.js";

export const meta = {
  name: "Status slow",
  desc: "Icy stepped foot ring with chunky pixel diamond frost flakes drifting downward.",
  tags: ["custom", "status", "slow", "ice", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.2,
  loop: true,
  fps: 10,
  bg: "dark",
  options: {
    palette: ["#102c48", "#246ea0", "#5cb8e6", "#b8f0ff", "#ffffff"],
    seed: 7,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const rPulse = Math.round(Math.sin(ph * TAU));

  pixelEllipseRim(p, 0, 0, 18 + rPulse, 5, C[1], 1, 1);
  pixelEllipseRim(p, 0, -1, 14, 4, C[2], 0.75, 1);

  cycle(t, meta.duration, 5, o.seed, 0.96, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = Math.round(side * r.range(12, 21));
    const y = Math.round(-48 + k * 48);
    const a = k < 0.15 ? k / 0.15 : k > 0.85 ? (1 - k) / 0.15 : 1;
    pixelDiamond(p, x, y, 2, 2, C[3], C[1], a);
    p.dot(x, y, C[4], a);
  });
}
