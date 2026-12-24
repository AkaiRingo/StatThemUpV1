import { fit, ease, seg, burst, WHITE } from "../../core/index.js";
import { pixelEllipseRim } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel boss cataclysm",
  desc: "Crimson-orange volcanic ground ring with 3 erupting stepped pixel fire pillars.",
  tags: ["custom", "aoe", "fire", "boss", "cataclysm", "one-shot"],
  size: [112, 76],
  origin: [56, 64],
  duration: 0.857,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#3a0a08", "#b82214", "#f86818", "#ffd848", "#ffffff"],
    seed: 9,
  },
};

function drawFirePillar(p, cx, baseY, maxH, halfW, u, delay, C) {
  const pu = seg(u, delay, 0.88);
  if (pu <= 0 || pu >= 1) return;
  const rise = pu < 0.28 ? ease.outCubic(pu / 0.28) : 1.0;
  const shrink = pu < 0.55 ? 1.0 : 1 - (pu - 0.55) / 0.45;
  const h = Math.max(4, Math.round(maxH * rise * (0.45 + 0.55 * shrink)));
  const hw = Math.max(2, Math.round(halfW * (0.4 + 0.6 * shrink)));

  for (let row = 0; row < h; row++) {
    const k = row / h;
    const taper = Math.max(1, Math.round(hw * (1 - k * 0.42) + (Math.sin(row * 0.9 + pu * 14) > 0.4 ? 1 : 0)));
    const py = baseY - row;
    for (let dx = -taper; dx <= taper; dx++) {
      const adx = Math.abs(dx);
      let col = C[2];
      if (adx === taper) col = C[0];
      else if (adx >= taper - 1 || k > 0.82) col = C[1];
      else if (adx <= Math.max(1, Math.floor(taper * 0.35)) && k < 0.72) col = k < 0.35 ? WHITE : C[3];
      p.dot(cx + dx, py, col, Math.min(1, shrink * 1.4));
    }
  }
}

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const gy = -2;
  const fade = u < 0.60 ? 1 : (1 - u) / 0.40;
  const rx = 14 + ease.outCubic(Math.min(1, u * 2.4)) * 30;
  const ry = Math.max(3, Math.round(rx * 0.2));

  // Crimson-orange volcanic ground crack ring
  pixelEllipseRim(p, 0, gy, rx, ry, C[0], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(6, rx - 2), Math.max(2, ry - 1), C[1], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(4, rx - 6), Math.max(2, ry - 2), C[3], fade * 0.85, 1);

  // Three erupting stepped pixel fire pillars (left, center tallest, right)
  drawFirePillar(p, -26, gy, 38, 7, u, 0.10, C);
  drawFirePillar(p, 0, gy, 49, 9, u, 0.0, C);
  drawFirePillar(p, 26, gy, 36, 7, u, 0.14, C);

  // 8 rising ember pixels
  burst(8, o.seed, (r, i) => {
    const eu = seg(u, 0.12 + (i % 4) * 0.06, 0.96);
    if (eu <= 0 || eu >= 1) return;
    const ex = Math.round((i - 3.5) * 11 + r.range(-3, 3));
    const ey = Math.round(-6 - eu * r.range(36, 48));
    p.rect(ex, ey, 2, 2, eu < 0.35 ? WHITE : eu < 0.65 ? C[3] : C[1], 1 - eu * 0.85);
  });
}
