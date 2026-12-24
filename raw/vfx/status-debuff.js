import { fit, cycle } from "../../core/index.js";
import { pixelChevron } from "./_pixel_helpers.js";

export const meta = {
  name: "Status debuff",
  desc: "Crisp crimson-magenta pixel downward chevrons drifting down on both flanks.",
  tags: ["custom", "status", "debuff", "down", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#380a20", "#8a1c42", "#d83c66", "#ff8aa8", "#ffd8e4"],
    seed: 9,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);

  cycle(t, meta.duration, 6, o.seed, 0.8, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = Math.round(side * r.range(16, 22));
    const y = Math.round(-46 + k * r.range(34, 42));
    const a = Math.sin(k * Math.PI);
    pixelChevron(p, x, y, 1, C[3], C[1], a);
  });
}
