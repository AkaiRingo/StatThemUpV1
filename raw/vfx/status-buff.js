import { fit, cycle, WHITE } from "../../core/index.js";
import { pixelChevron } from "./_pixel_helpers.js";

export const meta = {
  name: "Status buff",
  desc: "Crisp golden pixel upward chevrons rising cleanly along both flanks of the unit.",
  tags: ["custom", "status", "buff", "up", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#4a2c08", "#a87018", "#f0ba30", "#fff099", "#ffffff"],
    seed: 8,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);

  cycle(t, meta.duration, 6, o.seed, 0.8, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = Math.round(side * r.range(16, 22));
    const y = Math.round(-4 - k * r.range(34, 42));
    const a = Math.sin(k * Math.PI);
    pixelChevron(p, x, y, -1, k < 0.3 ? WHITE : C[2], C[1], a);
  });
}
