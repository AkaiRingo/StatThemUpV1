import { fit, TAU, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Status shield",
  desc: "Crisp full-body azure pixel energy bubble scaled to wrap 160x160 chibi units.",
  tags: ["custom", "status", "shield", "buff", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#162852", "#2e64c8", "#5eb8ff", "#a8eaff", "#ffffff"],
    seed: 8,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const cx = 0;
  const cy = -25;
  const rx = 23;
  const ry = 28;

  // Faint Bayer-dithered outer shell band only — keeps chibi center completely readable
  const glintCenter = -0.9 + ph * 2.2;
  for (let dy = -ry + 2; dy <= ry - 2; dy++) {
    for (let dx = -rx + 2; dx <= rx - 2; dx++) {
      const nd = Math.hypot(dx / rx, dy / ry);
      if (nd > 0.72 && nd < 0.92) {
        p.dot(cx + dx, cy + dy, C[2], 0.19);
      }
      // Periodic diagonal white highlight glint sweeping across the upper shell once per loop
      const diag = (dx / rx - dy / ry) * 0.55;
      if (nd > 0.60 && nd < 0.94 && Math.abs(diag - glintCenter) < 0.14 && dy < 8) {
        p.dot(cx + dx, cy + dy, nd > 0.80 ? WHITE : C[3], 0.62);
      }
    }
  }

  // Bold crisp 2px stepped outer rim (dark azure outer + bright sky-cyan inner)
  pixelEllipseRim(p, cx, cy, rx, ry, C[1], 1, 1);
  pixelEllipseRim(p, cx, cy, rx - 1, ry - 1, C[2], 1, 1);

  // Subtle top highlight arc on upper-left crest
  for (let i = 0; i <= 14; i++) {
    const a = Math.PI * 1.10 + (i / 14) * Math.PI * 0.42;
    p.dot(cx + Math.round(Math.cos(a) * (rx - 2)), cy + Math.round(Math.sin(a) * (ry - 2)), C[3], 0.95);
  }

  // Subtle ground anchor ticks showing bubble contacts the feet
  p.dot(-7, cy + ry - 1, C[3], 0.8);
  p.dot(7, cy + ry - 1, C[3], 0.8);

  // Two crisp 3x3 white-cyan sparkles orbiting smoothly along the rim
  for (let i = 0; i < 2; i++) {
    const a = ph * TAU + i * Math.PI + 0.5;
    const sx = cx + Math.cos(a) * rx;
    const sy = cy + Math.sin(a) * ry;
    pixelStar4(p, sx, sy, 1, WHITE, C[3], 0, 1);
  }
}
