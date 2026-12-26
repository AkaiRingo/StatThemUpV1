import { fit, ease, seg, burst } from "../../core/index.js";
import { pixelEllipseRim, pixelBubble } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel boss slime slam",
  desc: "Royal emerald slime ground shockwave puddle with scalloped liquid splash wave, flying goo blobs, and popping bubbles.",
  tags: ["custom", "aoe", "poison", "slime", "boss", "one-shot"],
  size: [112, 76],
  origin: [56, 64],
  duration: 0.857,
  loop: false,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#142a16", "#275e2c", "#4aa83a", "#a8eb54", "#f0ffc4"],
    seed: 9,
  },
};

function drawSlimeSplashWave(p, gy, u, C) {
  const wu = seg(u, 0.0, 0.68);
  if (wu <= 0 || wu >= 1) return;
  const rise = wu < 0.28 ? ease.outCubic(wu / 0.28) : 1.0;
  const collapse = wu < 0.45 ? 1.0 : Math.pow(1 - (wu - 0.45) / 0.55, 0.9);
  const fade = wu < 0.62 ? 1.0 : (1 - wu) / 0.38;

  const halfW = Math.round(14 + ease.outCubic(Math.min(1, wu * 2.0)) * 28);
  const baseH = Math.round(14 * rise * collapse);
  if (baseH < 2) return;

  // Connected scalloped liquid wave crest with outward-flaring splash rim (zero 1px gaps)
  for (let px = -halfW; px <= halfW; px++) {
    const nx = px / Math.max(1, halfW); // -1 .. 1
    const absNx = Math.abs(nx);
    // Curve slightly down at the very outer 10% for a natural rounded splash crown
    const outerDrop = absNx > 0.88 ? Math.pow((absNx - 0.88) / 0.12, 1.5) * 0.65 : 0.0;
    const outerPeak = Math.exp(-Math.pow((absNx - 0.80) / 0.13, 2)) * 1.10;
    const midPeak = Math.exp(-Math.pow((absNx - 0.42) / 0.15, 2)) * 0.72;
    const centerPeak = Math.exp(-Math.pow(nx / 0.16, 2)) * 0.56;
    const h = Math.max(2, Math.round(baseH * Math.max(0.18, 0.36 + outerPeak + midPeak + centerPeak - outerDrop)));

    for (let row = 0; row < h; row++) {
      const py = gy - row;
      if (py < -52 || py > gy + 2) continue;
      const isTop = row >= h - 1;
      const isRim = row === h - 2;
      const isSide = absNx >= 0.96;
      const leftLight = nx < -0.10 && row > h * 0.40;
      let col = C[2];
      if (isTop || isSide) col = C[0];
      else if (isRim) col = leftLight ? C[4] : C[3];
      else if (row <= 2) col = C[1];
      else if (nx > 0.25 && row < h * 0.68) col = C[1];
      else if (px % 7 === 0 && row === Math.floor(h * 0.60)) col = C[3];
      p.dot(px, py, col, fade);
    }
  }
}

function drawDroplet(p, x, y, size, isBright, C, alpha) {
  const ix = Math.round(x);
  const iy = Math.round(y);
  if (ix < -50 || ix > 50 || iy < -56 || iy > 6) return;
  if (size >= 3) {
    // Chunky outlined 4x3 slime glob with specular corner
    p.rect(ix - 1, iy - 1, 4, 3, C[0], alpha);
    p.rect(ix, iy - 1, 2, 3, C[2], alpha);
    p.rect(ix - 1, iy, 4, 1, C[2], alpha);
    p.dot(ix, iy, isBright ? C[4] : C[3], alpha);
    p.dot(ix + 1, iy, C[3], alpha);
    p.dot(ix + 1, iy + 1, C[1], alpha);
  } else if (size === 2) {
    p.rect(ix - 1, iy, 3, 2, C[0], alpha);
    p.rect(ix, iy, 2, 1, isBright ? C[4] : C[3], alpha);
    p.dot(ix, iy + 1, C[2], alpha);
  } else {
    p.rect(ix, iy, 2, 2, C[2], alpha);
    p.dot(ix, iy, isBright ? C[4] : C[3], alpha);
    p.dot(ix + 1, iy + 1, C[0], alpha);
  }
}

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const gy = -2;
  const fade = u < 0.60 ? 1.0 : (1 - u) / 0.40;
  const expand = ease.outCubic(Math.min(1, u * 2.5));
  const rx = Math.round(16 + expand * 30);
  const ry = Math.max(3, Math.round(rx * 0.22));

  // Wide royal slime puddle with dark rim, deep shadow pool, and bright rim highlight
  p.ellipse(0, gy, rx, ry, C[0], fade);
  p.ellipse(0, gy, Math.max(2, rx - 1), Math.max(2, ry - 1), C[1], fade);
  p.ellipse(0, gy, Math.max(2, rx - 4), Math.max(2, ry - 2), C[2], fade);
  pixelEllipseRim(p, 0, gy - 1, Math.max(5, rx - 2), Math.max(2, ry - 1), C[3], fade, 1);

  // Expanding shockwave ground ripple ring
  if (u < 0.62) {
    const ru = seg(u, 0.0, 0.62);
    const rrx = Math.min(50, Math.round(12 + ease.outCubic(ru) * 38));
    const rry = Math.max(3, Math.round(rrx * 0.22));
    const rFade = ru < 0.4 ? 1.0 : (1 - ru) / 0.6;
    pixelEllipseRim(p, 0, gy, rrx, rry, ru < 0.25 ? C[4] : C[3], rFade, 1);
  }

  // Secondary inner ripple on the puddle surface
  if (u > 0.16 && u < 0.84) {
    const iu = seg(u, 0.16, 0.84);
    const irx = Math.round(6 + iu * 22);
    const iry = Math.max(2, Math.round(irx * 0.20));
    pixelEllipseRim(p, 0, gy, irx, iry, C[4], (1 - iu) * 0.9, 1);
  }

  // Connected scalloped liquid slime splash wave (crown rim)
  drawSlimeSplashWave(p, gy, u, C);

  // 14 energetic arcing slime globs launching wide from the slam
  burst(14, o.seed, (r, i) => {
    const delay = (i % 4) * 0.025;
    const du = seg(u, delay, 0.84);
    if (du <= 0 || du >= 1) return;
    const side = i % 2 === 0 ? -1 : 1;
    const spread = Math.floor(i / 2) + 1;
    const x0 = side * spread * 2.5;
    const vx = side * (12 + spread * 5.2 + r.range(-3, 3));
    const vy = -r.range(36, 54);
    const gravity = 66;
    const dx = x0 + vx * du;
    const dy = gy + vy * du + gravity * du * du;
    if (dy <= gy + 1) {
      const df = du < 0.72 ? 1.0 : (1 - du) / 0.28;
      const sz = i < 4 ? 3 : i < 10 ? 2 : 1;
      drawDroplet(p, dx, dy, sz, du < 0.42, C, df);
    }
  });

  // 7 chunky toxic bubbles rising from the puddle and popping cleanly
  burst(7, o.seed + 19, (r, i) => {
    const bu = seg(u, 0.10 + i * 0.06, 0.98);
    if (bu <= 0 || bu >= 1) return;
    const bx = Math.max(-42, Math.min(42, Math.round((i - 3) * 12 + r.range(-3, 3))));
    const by = Math.round(-4 - bu * r.range(18, 30));
    const br = i % 3 === 0 ? 3 : i % 2 === 0 ? 2 : 1;
    if (bu < 0.72) {
      pixelBubble(p, bx, by, br, C[0], C[2], C[4], 1);
    } else {
      const pk = (bu - 0.72) / 0.28;
      const sp = br + Math.round(pk * 3);
      p.dot(bx - sp, by, C[3], 1 - pk);
      p.dot(bx + sp, by, C[3], 1 - pk);
      p.dot(bx, by - sp, C[4], 1 - pk);
      p.dot(bx, by + sp - 1, C[2], 1 - pk);
    }
  });
}
