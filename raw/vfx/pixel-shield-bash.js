import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelHeaterShield, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel shield bash",
  desc: "Large crimson-gold heater shield slamming forward with golden stun stars and no swing arc.",
  tags: ["custom", "melee", "shield", "knight", "one-shot"],
  size: [64, 64],
  origin: [20, 52],
  duration: 0.64,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#320b12", "#a81c28", "#ef4a48", "#ffd048", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Large crimson shield slams forward from x=0 to x=14, holds, then fades cleanly
  const slamU = ease.outBack(seg(u, 0, 0.25));
  const shieldX = Math.round(slamU * 14);
  const shieldY = -24;
  const shieldFade = u < 0.55 ? 1 : (1 - u) / 0.45;
  pixelHeaterShield(p, shieldX, shieldY, 12, 15, C[0], C[2], C[1], C[3], shieldFade);

  // Two golden stun stars popping above after slam
  if (u > 0.20 && u < 0.92) {
    const su = seg(u, 0.20, 0.92);
    const sf = su < 0.6 ? 1 : (1 - su) / 0.4;
    const rise = ease.outCubic(su) * 5;
    pixelStar4(p, shieldX + 4, shieldY - 16 - rise, su < 0.35 ? 3 : 2, WHITE, C[3], C[0], sf);
    pixelStar4(p, shieldX + 16, shieldY - 9 - rise * 0.7, 2, WHITE, C[3], C[0], sf);
  }
}
