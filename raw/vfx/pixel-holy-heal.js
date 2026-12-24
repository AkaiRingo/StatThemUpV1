import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelBoldCross, pixelPlus } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel holy heal",
  desc: "Warm golden ground halo, vertical light ribbon, bold healing cross, and emerald sparkles.",
  tags: ["custom", "heal", "holy", "cleric", "one-shot"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.785,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#4a3208", "#c89020", "#ffe060", "#4ce068", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const fade = u < 0.60 ? 1 : (1 - u) / 0.40;
  const openU = ease.outCubic(Math.min(1, u * 2.5));

  // Crisp golden ground halo ring
  const rx = 8 + openU * 12;
  const ry = Math.max(2, Math.round(rx * 0.28));
  pixelEllipseRim(p, 0, 0, rx, ry, C[1], fade, 1);
  pixelEllipseRim(p, 0, -1, Math.max(2, rx - 2), Math.max(2, ry - 1), C[2], fade, 1);

  // Subtle vertical light ribbon sweeping upward (Bayer-dithered for crisp pixel art)
  if (u < 0.62) {
    const ru = u / 0.62;
    const beamH = Math.round(50 * ease.outCubic(Math.min(1, ru * 1.8)));
    const halfW = Math.max(2, Math.round(6 * (1 - ru * 0.6)));
    for (let y = -beamH; y <= -2; y++) {
      for (let x = -halfW; x <= halfW; x++) {
        const edge = Math.abs(x) === halfW;
        p.dot(x, y, edge ? C[2] : WHITE, (edge ? 0.35 : 0.22) * (1 - ru));
      }
    }
  }

  // Bold golden-white pixel '+' cross floating at chest height
  if (u > 0.08 && u < 0.88) {
    const cu = seg(u, 0.08, 0.88);
    const cy = Math.round(-22 - ease.outCubic(cu) * 14);
    const cf = cu < 0.55 ? 1 : (1 - cu) / 0.45;
    pixelBoldCross(p, 0, cy, 6, 2, C[0], C[2], WHITE, cf);
  }

  // Four tiny emerald & gold rising '+' sparkles
  const sparkCoords = [
    [-16, -6, 0.05, C[3]],
    [16, -8, 0.14, C[2]],
    [-12, -12, 0.24, C[2]],
    [14, -4, 0.30, C[3]],
  ];
  for (const [sx, sy0, delay, col] of sparkCoords) {
    const su = seg(u, delay, Math.min(1, delay + 0.55));
    if (su <= 0 || su >= 1) continue;
    pixelPlus(p, sx, Math.round(sy0 - su * 34), 1, WHITE, col, Math.sin(su * Math.PI));
  }
}
