import { fit, ease, seg, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel melee slash",
  desc: "Crisp single sweeping diagonal silver-white blade crescent with 3 pixel sparks.",
  tags: ["custom", "melee", "slash", "one-shot"],
  size: [64, 64],
  origin: [24, 52],
  duration: 0.5,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#1e283c", "#506c90", "#9cc0e0", "#e4f4ff", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const cx = 4;
  const cy = -24;
  const r = 24;
  const sweepEnd = ease.outCubic(Math.min(1, u * 2.1));
  const sweepStart = ease.inQuad(seg(u, 0.22, 0.95));
  const aStart = -1.75 + sweepStart * 2.4;
  const aEnd = -1.75 + sweepEnd * 2.4;
  const fade = u < 0.55 ? 1 : (1 - u) / 0.45;

  if (aEnd > aStart + 0.05) {
    // Crisp dark steel back-edge
    p.arc(cx, cy, r + 1, (k) => 2 + 5 * Math.sin(k * Math.PI), aStart, aEnd, C[0], fade);
    // Steel body
    p.arc(cx, cy, r, (k) => 1.5 + 4.5 * Math.sin(k * Math.PI), aStart, aEnd, (k, v) => (v > 0.62 ? WHITE : v > 0.34 ? C[3] : C[1]), fade);
  }

  // Three crisp 2x2 impact sparks near slash front
  if (u > 0.14 && u < 0.78) {
    const su = seg(u, 0.14, 0.78);
    const sa = 1 - su;
    const pts = [
      [22 + su * 8, -22 + su * 4],
      [18 + su * 6, -12 + su * 7],
      [20 + su * 7, -34 - su * 4],
    ];
    for (const [sx, sy] of pts) {
      p.rect(Math.round(sx), Math.round(sy), 2, 2, su < 0.4 ? WHITE : C[2], sa);
    }
  }
}
