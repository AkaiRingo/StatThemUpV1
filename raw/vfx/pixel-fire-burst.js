import { fit, ease, seg, burst, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel fire burst",
  desc: "White-yellow core flash expanding into a bold 5-lobe orange-crimson pixel explosion.",
  tags: ["custom", "impact", "fire", "burst", "mage", "one-shot"],
  size: [72, 64],
  origin: [36, 36],
  duration: 0.64,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#4a100a", "#c82e18", "#ff7820", "#ffe058", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  // Expanding 5-lobe stepped flame ring
  if (u < 0.72) {
    const bu = u / 0.72;
    const baseR = 4 + ease.outCubic(bu) * 19;
    const fade = bu < 0.55 ? 1 : (1 - bu) / 0.45;
    for (let i = 0; i < 5; i++) {
      const a = (i / 5) * TAU - Math.PI / 2 + bu * 0.25;
      const lx = Math.cos(a) * (baseR * 0.52);
      const ly = Math.sin(a) * (baseR * 0.48);
      const lr = Math.max(2, (1 - bu * 0.45) * 9);
      p.circle(lx, ly, lr + 1, C[0], fade);
      p.circle(lx, ly, lr, bu < 0.3 ? C[2] : C[1], fade);
      p.circle(lx, ly, lr * 0.62, bu < 0.35 ? WHITE : C[3], fade);
    }
    if (bu < 0.35) {
      p.circle(0, 0, Math.round(9 * (1 - bu / 0.35) + 2), WHITE);
    }
  }

  // 6 chunky rising pixel embers
  burst(6, o.seed, (r, i) => {
    const a = (i / 6) * TAU + r.range(-0.25, 0.25);
    const d = 6 + ease.outCubic(u) * r.range(16, 22);
    const ex = Math.round(Math.cos(a) * d);
    const ey = Math.round(Math.sin(a) * d * 0.85 - u * 10);
    const fade = 1 - seg(u, 0.35, 1.0);
    if (fade <= 0.05) return;
    p.rect(ex, ey, 2, 2, u < 0.45 ? C[3] : C[1], fade);
  });
}
