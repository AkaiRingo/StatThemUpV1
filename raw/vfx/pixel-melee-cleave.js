import { fit, ease, seg, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel melee cleave",
  desc: "Wide sweeping double crescent slash wave in bright gold-white and steel-blue.",
  tags: ["custom", "melee", "cleave", "aoe", "knight", "one-shot"],
  size: [96, 64],
  origin: [48, 52],
  duration: 0.714,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#1c2438", "#4874b0", "#9ad0ff", "#ffd44a", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const fade = u < 0.52 ? 1 : (1 - u) / 0.48;
  const headU = ease.outCubic(Math.min(1, u * 2.2));
  const tailU = ease.inQuad(seg(u, 0.2, 0.92));

  // Wide heroic upward-arching double crescent slash wave (zero column gaps!)
  const drawCrescent = (cy, rx, archH, maxThick, colOuter, colInner, colOutline) => {
    const xMin = Math.round(-rx + tailU * rx * 2 * 0.9);
    const xMax = Math.round(-rx + headU * rx * 2);
    if (xMax <= xMin + 2) return;
    for (let x = xMin; x <= xMax; x++) {
      const k = (x + rx) / (rx * 2); // 0 left .. 1 right
      const localK = (x - xMin) / Math.max(1, xMax - xMin);
      const arch = Math.sin(k * Math.PI);
      const taper = Math.pow(Math.sin(localK * Math.PI), 0.7);
      const thick = Math.max(1, Math.round(maxThick * taper));
      const yTop = Math.round(cy - arch * archH);
      if (colOutline) {
        p.dot(x, yTop - 1, colOutline, fade);
        p.dot(x, yTop + thick, colOutline, fade);
      }
      for (let d = 0; d < thick; d++) {
        const col = d <= Math.floor(thick * 0.45) ? colInner : colOuter;
        p.dot(x, yTop + d, col, fade);
      }
    }
  };

  // Bold outer gold-white heroic cleave crescent
  drawCrescent(-16, 38, 22, 6, C[3], WHITE, C[0]);
  // Distinct inner steel-blue trailing crescent below
  drawCrescent(-10, 29, 15, 4, C[1], C[2], C[0]);

  // 4 crisp flying pixel sparks across the cleave band
  if (u > 0.14 && u < 0.82) {
    const su = seg(u, 0.14, 0.82);
    const sf = 1 - su;
    const sparks = [
      [-28 - su * 6, -24 - su * 4],
      [28 + su * 8, -24 - su * 5],
      [-8, -36 - su * 6],
      [12 + su * 6, -32 - su * 5],
    ];
    for (const [sx, sy] of sparks) {
      p.rect(Math.round(sx), Math.round(sy), 2, 2, su < 0.4 ? WHITE : C[3], sf);
    }
  }
}
