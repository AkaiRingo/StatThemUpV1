import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelEllipseRim, pixelPlus, pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel sanctuary light",
  desc: "Radiant golden-white sky-beam pillar descending onto a wide sanctuary ring with rising crosses.",
  tags: ["custom", "aoe", "heal", "sanctuary", "cleric", "one-shot"],
  size: [108, 76],
  origin: [54, 64],
  duration: 0.857,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#4a3208", "#c89020", "#ffe058", "#4ce068", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const gy = -2;
  const openU = ease.outCubic(Math.min(1, u * 2.2));
  const fade = u < 0.62 ? 1 : (1 - u) / 0.38;

  // Wide golden sanctuary ground ring
  const rx = 14 + openU * 28;
  const ry = Math.max(3, Math.round(rx * 0.21));
  pixelEllipseRim(p, 0, gy, rx, ry, C[1], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(6, rx - 3), Math.max(2, ry - 1), C[2], fade, 1);
  pixelEllipseRim(p, 0, gy - 1, Math.max(4, rx - 8), Math.max(1, ry - 2), WHITE, fade * 0.75, 1);

  // Descending golden-white sky-beam pillar
  if (u < 0.72) {
    const bu = u / 0.72;
    const beamBottom = gy - 1;
    const beamTop = -57;
    const halfW = Math.max(3, Math.round((bu < 0.25 ? 10 + bu * 32 : 18 * (1 - (bu - 0.25) / 0.75))));
    for (let y = beamTop; y <= beamBottom; y++) {
      for (let x = -halfW; x <= halfW; x++) {
        const ax = Math.abs(x);
        const col = ax <= halfW * 0.35 ? WHITE : ax <= halfW * 0.75 ? C[2] : C[1];
        const a = (ax <= halfW * 0.45 ? 0.52 : ax <= halfW * 0.8 ? 0.32 : 0.2) * (1 - Math.max(0, bu - 0.4) / 0.6);
        p.dot(x, y, col, a);
      }
    }
  }

  // Sun-cross ray burst near top of sanctuary ring
  if (u > 0.08 && u < 0.58) {
    const ru = seg(u, 0.08, 0.58);
    pixelStar4(p, 0, -24, Math.round(14 * Math.sin(ru * Math.PI) + 2), WHITE, C[2], 0, 1 - ru * 0.4);
  }

  // 6 rising emerald & gold pixel '+' healing crosses across the wide party area
  const crosses = [
    [-32, -4, 0.06, C[3]],
    [-18, -8, 0.14, C[2]],
    [-6, -3, 0.22, C[3]],
    [10, -7, 0.10, C[2]],
    [22, -4, 0.18, C[3]],
    [34, -6, 0.26, C[2]],
  ];
  for (const [cx, cy0, delay, col] of crosses) {
    const cu = seg(u, delay, Math.min(1, delay + 0.58));
    if (cu <= 0 || cu >= 1) continue;
    pixelPlus(p, cx, Math.round(cy0 - cu * 38), col === C[3] ? 2 : 1, WHITE, col, Math.sin(cu * Math.PI));
  }
}
