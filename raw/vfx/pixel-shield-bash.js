import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelHeaterShield, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel shield bash",
  desc: "Steel-gold heater shield slamming forward with shock arc and golden stun stars.",
  tags: ["custom", "melee", "shield", "knight", "one-shot"],
  size: [64, 64],
  origin: [20, 52],
  duration: 0.64,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#1e2438", "#506484", "#9ab0c8", "#ffd048", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Shield slams forward from x=0 to x=14, holds, then fades cleanly
  const slamU = ease.outBack(seg(u, 0, 0.25));
  const shieldX = Math.round(slamU * 14);
  const shieldY = -26;
  const shieldFade = u < 0.55 ? 1 : (1 - u) / 0.45;
  pixelHeaterShield(p, shieldX, shieldY, 8, 10, C[0], C[2], C[1], C[3], shieldFade);

  // Crisp golden shock-arc ")" expanding right after slam impact
  if (u > 0.16 && u < 0.72) {
    const au = seg(u, 0.16, 0.72);
    const ar = 10 + ease.outCubic(au) * 14;
    const af = 1 - au;
    p.arc(shieldX - 1, shieldY, ar, (k) => 2 + 2.5 * Math.sin(k * Math.PI), -0.9, 0.9, (k, v) => (v > 0.55 ? WHITE : C[3]), af);
  }

  // Two golden stun stars popping above after slam
  if (u > 0.20 && u < 0.92) {
    const su = seg(u, 0.20, 0.92);
    const sf = su < 0.6 ? 1 : (1 - su) / 0.4;
    const rise = ease.outCubic(su) * 7;
    pixelStar4(p, shieldX + 4, shieldY - 11 - rise, su < 0.35 ? 3 : 2, WHITE, C[3], C[0], sf);
    pixelStar4(p, shieldX + 16, shieldY - 6 - rise * 0.7, 2, WHITE, C[3], C[0], sf);
  }
}
