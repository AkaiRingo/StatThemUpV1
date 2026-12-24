import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelBastionWall, pixelHeaterShield } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel iron bastion",
  desc: "Crenellated castle-turret bastion shield walls and golden crest around the knight.",
  tags: ["custom", "buff", "shield", "knight", "one-shot"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.833,
  loop: false,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#1e2436", "#4e6282", "#9eb6cc", "#ffd24a", "#ffffff"],
    seed: 6,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const riseU = ease.outBack(seg(u, 0, 0.26));
  const fade = u < 0.62 ? 1 : (1 - u) / 0.38;

  // Steel-gold ground bastion ring
  const rx = 10 + ease.outCubic(Math.min(1, u * 2.4)) * 13;
  pixelEllipseRim(p, 0, 0, rx, Math.round(rx * 0.3), C[0], fade, 1);
  pixelEllipseRim(p, 0, -1, rx - 1, Math.max(2, Math.round(rx * 0.3) - 1), C[3], fade, 1);

  // Two chunky crenellated turret shield walls rising on left & right flanks
  const wallH = Math.max(6, Math.round(riseU * 23));
  pixelBastionWall(p, -18, 0, 5, wallH, C[0], C[2], C[1], C[3], fade);
  pixelBastionWall(p, 18, 0, 5, wallH, C[0], C[2], C[1], C[3], fade);

  // Bold golden crest heater shield flashing at chest height
  if (u > 0.12 && u < 0.85) {
    const cu = seg(u, 0.12, 0.85);
    const cf = cu < 0.6 ? 1 : (1 - cu) / 0.4;
    pixelHeaterShield(p, 0, -28, 6, 8, C[0], cu < 0.35 ? WHITE : C[3], C[1], C[3], cf);
  }
}
