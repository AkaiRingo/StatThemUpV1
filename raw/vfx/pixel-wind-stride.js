import { fit, ease, seg, TAU, WHITE } from "../../core/index.js";
import { pixelChevron } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel wind stride",
  desc: "Two crisp cyan-white pixel wind ribbons spiraling upward with green leaves and chevrons.",
  tags: ["custom", "buff", "wind", "ranger", "one-shot"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.714,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#10384e", "#2e96b8", "#74e8ff", "#4cc848", "#ffffff"],
    seed: 7,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const fade = u < 0.62 ? 1 : (1 - u) / 0.38;
  const riseTop = ease.outCubic(Math.min(1, u * 1.45));
  const riseBot = ease.inQuad(seg(u, 0.25, 0.95));

  // Two bold spiraling pixel wind ribbons from feet (y=0) to head (y=-48)
  for (let s = 0; s < 2; s++) {
    const phaseOff = s * Math.PI;
    const steps = 40;
    for (let i = 0; i <= steps; i++) {
      const k = i / steps;
      if (k < riseBot || k > riseTop) continue;
      const a = k * TAU * 1.65 + u * TAU * 0.8 + phaseOff;
      const rx = 20 - k * 4;
      const x = Math.round(Math.cos(a) * rx);
      const y = Math.round(-k * 48);
      const isFront = Math.sin(a) > 0.0;
      const col = isFront ? WHITE : C[2];
      p.rect(x, y + 1, 3, 1, C[0], fade * (isFront ? 0.85 : 0.65));
      p.rect(x, y, 3, 2, col, fade);
    }
  }

  // Three bold emerald-green pixel leaves sweeping upward
  for (let i = 0; i < 3; i++) {
    const lu = seg(u, i * 0.08, 0.92);
    if (lu <= 0 || lu >= 1) continue;
    const a = lu * TAU * 1.4 + i * 2.1;
    const lx = Math.round(Math.cos(a) * 21);
    const ly = Math.round(-4 - lu * 44);
    const lf = Math.sin(lu * Math.PI);
    p.rect(lx, ly, 2, 2, C[3], lf);
    p.dot(lx + 2, ly - 1, C[3], lf);
    p.dot(lx - 1, ly + 1, C[0], lf);
  }

  // Two crisp upward haste chevrons on flanks
  for (let side = -1; side <= 1; side += 2) {
    const cy = Math.round(-12 - ease.outCubic(u) * 34);
    pixelChevron(p, side * 18, cy, -1, C[2], C[0], fade);
  }
}
