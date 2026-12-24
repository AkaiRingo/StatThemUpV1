import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelHeaterShield, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel radiant aegis",
  desc: "Expanding golden-trimmed sky-blue protective dome arch with central heater shield crest.",
  tags: ["custom", "aoe", "shield", "aegis", "cleric", "one-shot"],
  size: [104, 72],
  origin: [52, 60],
  duration: 0.785,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#162c54", "#3694e0", "#88dcff", "#ffd44a", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const openU = ease.outCubic(Math.min(1, u * 2.1));
  const fade = u < 0.62 ? 1 : (1 - u) / 0.38;
  const rx = 14 + openU * 28;
  const ry = 14 + openU * 25;
  const gy = -2;

  // Ground anchor ellipse ring
  pixelEllipseRim(p, 0, gy, rx, Math.max(3, Math.round(rx * 0.19)), C[3], fade, 1);

  // Sparse Bayer-dithered sky-blue protective dome shell
  for (let dy = -Math.round(ry); dy <= 0; dy++) {
    for (let dx = -Math.round(rx); dx <= Math.round(rx); dx++) {
      const nd = Math.hypot(dx / rx, dy / ry);
      if (nd > 0.74 && nd <= 0.96) {
        p.dot(dx, gy + dy, C[2], 0.22 * fade);
      }
    }
  }

  // Bold golden outer arch + cyan inner arch
  const steps = 48;
  for (let i = 0; i <= steps; i++) {
    const a = Math.PI + (i / steps) * Math.PI;
    const ox = Math.round(Math.cos(a) * rx);
    const oy = Math.round(gy + Math.sin(a) * ry);
    const ix = Math.round(Math.cos(a) * (rx - 1.6));
    const iy = Math.round(gy + Math.sin(a) * (ry - 1.6));
    p.dot(ox, oy, C[0], fade);
    p.dot(ox, oy - 1, C[3], fade);
    p.dot(ix, iy, C[2], fade);
  }

  // Bold golden-blue pixel heater shield crest flashing at center
  if (u > 0.08 && u < 0.88) {
    const cu = seg(u, 0.08, 0.88);
    const cf = cu < 0.55 ? 1 : (1 - cu) / 0.45;
    pixelHeaterShield(p, 0, -25, 8, 10, C[0], C[3], C[1], cu < 0.35 ? WHITE : C[2], cf);
  }

  // Four golden 4-point sparkles along the protective dome crest
  const angles = [Math.PI * 1.18, Math.PI * 1.38, Math.PI * 1.62, Math.PI * 1.82];
  for (let i = 0; i < angles.length; i++) {
    const a = angles[i];
    const sx = Math.cos(a) * rx;
    const sy = gy + Math.sin(a) * ry - 1;
    const pulse = Math.sin(u * Math.PI * 2 + i) > 0 ? 2 : 1;
    pixelStar4(p, sx, sy, pulse, WHITE, C[3], 0, fade);
  }
}
