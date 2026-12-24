import { fit, ease, seg, burst } from "../../core/index.js";
import { pixelEllipseRim, pixelBubble } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel poison splash",
  desc: "Stepped lime-emerald ground puddle with upward splashing drops and popping bubbles.",
  tags: ["custom", "impact", "poison", "splash", "one-shot"],
  size: [64, 56],
  origin: [32, 46],
  duration: 0.714,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#102a14", "#226e28", "#4cc43a", "#b4ff5c", "#f4ffc9"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Expanding flat stepped ground puddle
  const fade = u < 0.58 ? 1 : (1 - u) / 0.42;
  const rx = Math.round(8 + ease.outCubic(Math.min(1, u * 2.4)) * 16);
  const ry = Math.max(2, Math.round(rx * 0.25));
  p.ellipse(0, 0, rx, ry, C[0], fade);
  p.ellipse(0, 0, Math.max(1, rx - 1), Math.max(1, ry - 1), C[1], fade);
  pixelEllipseRim(p, 0, 0, Math.max(1, rx - 2), Math.max(1, ry - 1), C[3], fade, 1);

  // 5 upward splashing pixel droplets arcing down onto puddle
  burst(5, o.seed, (r, i) => {
    const spread = (i - 2) * 8 + r.range(-2, 2);
    const vy = -r.range(26, 34);
    const du = Math.min(1, u * 1.45);
    const dx = Math.round(spread * du);
    const dy = Math.round(vy * du + 36 * du * du);
    if (dy <= 1) {
      p.rect(dx, dy, 2, 2, du < 0.4 ? C[4] : C[3], 1 - du * 0.55);
    }
  });

  // 4 rising chunky poison bubbles that pop cleanly
  burst(4, o.seed + 17, (r, i) => {
    const bu = seg(u, 0.1 + i * 0.08, 0.96);
    if (bu <= 0 || bu >= 1) return;
    const bx = Math.round((i - 1.5) * 9 + r.range(-2, 2));
    const by = Math.round(-2 - bu * r.range(22, 30));
    if (bu < 0.72) {
      pixelBubble(p, bx, by, i % 2 === 0 ? 2 : 1, C[0], C[2], C[4], 1);
    } else {
      const pk = (bu - 0.72) / 0.28;
      const sp = 1 + Math.round(pk * 3);
      p.dot(bx - sp, by, C[3], 1 - pk);
      p.dot(bx + sp, by, C[3], 1 - pk);
      p.dot(bx, by - sp, C[4], 1 - pk);
    }
  });
}
