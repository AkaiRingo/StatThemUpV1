import { fit, cycle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status burn",
  desc: "Chunky 3-tone pixel flank flames and rising 2x2 embers across full unit height.",
  tags: ["custom", "status", "burn", "fire", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.833,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#4d100a", "#c83018", "#ff7820", "#ffd448", "#ffffff"],
    seed: 3,
  },
};

function drawFlame(p, fx, baseY, h, sway, C) {
  const ih = Math.max(6, Math.round(h));
  const ix = Math.round(fx);
  for (let row = 0; row < ih; row++) {
    const u = row / ih;
    const halfW = Math.max(0, Math.round((1 - u) * 3.4 + (u < 0.3 ? 0.6 : 0)));
    const ox = Math.round(sway * u * u);
    const py = baseY - row;
    for (let dx = -halfW; dx <= halfW; dx++) {
      const adx = Math.abs(dx);
      let col = C[2];
      if (adx === halfW || row === 0) col = C[0];
      else if (row >= 1 && row <= ih * 0.45 && adx <= 1) col = row <= 3 ? C[3] : C[2];
      else if (u > 0.72) col = C[1];
      p.dot(ix + ox + dx, py, col, 1);
    }
  }
}

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;

  for (let side = -1; side <= 1; side += 2) {
    const fx = side * 17;
    const sway = Math.sin(ph * TAU * 2 + side * 1.4) * 1.8;
    const h = 11 + Math.sin(ph * TAU * 2 + side * 0.5) * 2.5;
    drawFlame(p, fx, -4, h, sway, C);
  }

  cycle(t, meta.duration, 6, o.seed, 0.58, (age, life, r) => {
    const k = age / life;
    const side = r.next() < 0.5 ? -1 : 1;
    const x = Math.round(side * r.range(12, 21) + Math.sin(k * TAU) * 1.5);
    const y = Math.round(-6 - k * r.range(30, 42));
    const col = k < 0.25 ? WHITE : k < 0.6 ? C[3] : k < 0.85 ? C[2] : C[1];
    const alpha = k < 0.75 ? 1 : (1 - k) / 0.25;
    if (k < 0.5) {
      p.rect(x, y, 2, 2, col, alpha);
    } else {
      p.dot(x, y, col, alpha);
    }
  });
}
