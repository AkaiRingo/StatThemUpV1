import { fit, cycle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel fireball projectile",
  desc: "Chunky crimson-outlined teardrop fireball with flickering stepped flame tail.",
  tags: ["custom", "projectile", "fireball", "mage", "loop"],
  size: [44, 24],
  origin: [34, 12],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#4a100c", "#c82e18", "#ff7c1e", "#ffe058", "#ffffff"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const wag = Math.round(Math.sin(ph * TAU * 2) * 1.4);

  // Symmetric tapered flickering teardrop flame tail (clean rounded contour, no flat edge)
  const tailLen = 19;
  for (let i = 0; i <= tailLen; i++) {
    const k = i / tailLen; // 0 near head .. 1 tail tip
    const x = -2 - i;
    const wave = Math.sin(ph * TAU * 2 - k * 4.2) * (1.2 * k);
    const halfH = Math.max(0.8, 5.2 * Math.pow(1 - k, 0.85));
    const y0 = Math.round(-halfH + wave);
    const y1 = Math.round(halfH + wave);
    for (let y = y0; y <= y1; y++) {
      const distEdge = Math.min(y - y0, y1 - y);
      let col = C[1];
      if (y === y0 || y === y1 || i === tailLen) col = C[0];
      else if (k < 0.62 && distEdge >= 1) col = k < 0.32 ? C[3] : C[2];
      p.dot(x, y, col, 1);
    }
  }

  // Chunky outlined fireball head
  p.circle(-2, 0, 5.5, C[0]);
  p.circle(-2, 0, 4.5, C[1]);
  p.circle(-1, 0, 3.6, C[2]);
  p.circle(0, 0, 2.5, C[3]);
  p.circle(0, 0, 1.3, WHITE);

  // Two trailing pixel embers
  cycle(t, meta.duration, 2, o.seed, 0.45, (age, life, r) => {
    const k = age / life;
    const x = Math.round(-16 - k * 12);
    const y = Math.round(r.range(-4, 4) + Math.sin(k * TAU) * 1.5);
    const col = k < 0.35 ? C[3] : k < 0.7 ? C[2] : C[1];
    p.rect(x, y, 2, 2, col, 1 - k * 0.7);
  });
}
