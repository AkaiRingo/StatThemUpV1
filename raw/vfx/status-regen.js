import { fit, cycle, WHITE } from "../../core/index.js";
import { pixelPlus } from "./_pixel_helpers.js";

export const meta = {
  name: "Status regen",
  desc: "Six crisp emerald-white pixel plus signs rising smoothly along both sides of the unit.",
  tags: ["custom", "status", "regen", "heal", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#0f3f26", "#228c46", "#4ce06e", "#b8ffc0", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);

  cycle(t, meta.duration, 6, o.seed, 0.82, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = Math.round(side * r.range(12, 20));
    const y = Math.round(-4 - k * r.range(36, 44));
    const a = Math.sin(k * Math.PI);
    const big = r.next() < 0.45;
    pixelPlus(p, x, y, big ? 2 : 1, WHITE, k < 0.35 ? C[3] : C[2], a);
  });
}
