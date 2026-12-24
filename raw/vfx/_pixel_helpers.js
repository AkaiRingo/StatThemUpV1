// Shared crisp pixel-art drawing helpers for custom project VFX.
// STRICT RULE: Zero soft alpha blur, zero glow(), zero light(), zero disc(), zero blend().
// Only integer-cell opaque/Bayer-dithered pixel primitives so every PNG pixel has alpha 0 or 255.

import { TAU } from "../../core/index.js";

/** Crisp 1px stepped pixel ellipse rim (optionally thick = 2 for bold silhouette). */
export function pixelEllipseRim(p, cx, cy, rx, ry, color, alpha = 1, thick = 1) {
  const steps = Math.max(24, Math.ceil(TAU * Math.max(rx, ry) * 2.2));
  const icx = Math.round(cx);
  const icy = Math.round(cy);
  const seen = new Set();
  for (let i = 0; i < steps; i++) {
    const a = (i / steps) * TAU;
    const x = icx + Math.round(Math.cos(a) * rx);
    const y = icy + Math.round(Math.sin(a) * ry);
    const key = (y + 512) * 1024 + (x + 512);
    if (!seen.has(key)) {
      seen.add(key);
      p.dot(x, y, color, alpha);
      if (thick >= 2) {
        const ix = icx + Math.round(Math.cos(a) * Math.max(0, rx - 1));
        const iy = icy + Math.round(Math.sin(a) * Math.max(0, ry - 1));
        p.dot(ix, iy, color, alpha);
      }
    }
  }
}

/** Crisp pixel diamond / crystal shard centered at (cx, cy). */
export function pixelDiamond(p, cx, cy, rx, ry, fillColor, outlineColor = 0, alpha = 1) {
  const icx = Math.round(cx);
  const icy = Math.round(cy);
  const rxi = Math.max(1, Math.round(rx));
  const ryi = Math.max(1, Math.round(ry));
  for (let dy = -ryi; dy <= ryi; dy++) {
    for (let dx = -rxi; dx <= rxi; dx++) {
      const m = Math.abs(dx) / rxi + Math.abs(dy) / ryi;
      if (m <= 1.0) {
        const isEdge = outlineColor && m > 1.0 - Math.max(1 / rxi, 1 / ryi) * 0.98;
        p.dot(icx + dx, icy + dy, isEdge ? outlineColor : fillColor, alpha);
      }
    }
  }
}

/** Bold 4-point pixel star / sparkle with optional 1px outline. */
export function pixelStar4(p, cx, cy, arm, coreColor, armColor, outlineColor = 0, alpha = 1) {
  const ix = Math.round(cx);
  const iy = Math.round(cy);
  const a = Math.max(1, Math.round(arm));
  if (outlineColor) {
    for (let d = 1; d <= a; d++) {
      p.dot(ix + d, iy - 1, outlineColor, alpha);
      p.dot(ix + d, iy + 1, outlineColor, alpha);
      p.dot(ix - d, iy - 1, outlineColor, alpha);
      p.dot(ix - d, iy + 1, outlineColor, alpha);
      p.dot(ix - 1, iy + d, outlineColor, alpha);
      p.dot(ix + 1, iy + d, outlineColor, alpha);
      p.dot(ix - 1, iy - d, outlineColor, alpha);
      p.dot(ix + 1, iy - d, outlineColor, alpha);
    }
    p.dot(ix + a + 1, iy, outlineColor, alpha);
    p.dot(ix - a - 1, iy, outlineColor, alpha);
    p.dot(ix, iy + a + 1, outlineColor, alpha);
    p.dot(ix, iy - a - 1, outlineColor, alpha);
  }
  for (let d = 1; d <= a; d++) {
    const col = d <= 1 ? coreColor : armColor;
    p.dot(ix + d, iy, col, alpha);
    p.dot(ix - d, iy, col, alpha);
    p.dot(ix, iy + d, col, alpha);
    p.dot(ix, iy - d, col, alpha);
  }
  p.dot(ix, iy, coreColor, alpha);
}

/** Crisp 3x3 (size=1) or 5x5 (size=2) pixel healing plus sign. */
export function pixelPlus(p, cx, cy, size, coreColor, edgeColor, alpha = 1) {
  const ix = Math.round(cx);
  const iy = Math.round(cy);
  const s = Math.max(1, Math.round(size));
  for (let d = 1; d <= s; d++) {
    const col = d === 1 && s >= 2 ? coreColor : edgeColor;
    p.dot(ix + d, iy, col, alpha);
    p.dot(ix - d, iy, col, alpha);
    p.dot(ix, iy + d, col, alpha);
    p.dot(ix, iy - d, col, alpha);
  }
  p.dot(ix, iy, coreColor, alpha);
}

/** Bold chunky pixel healing cross with 1px dark outline and inner highlight. */
export function pixelBoldCross(p, cx, cy, halfLen, halfThick, outlineCol, fillCol, hiCol, alpha = 1) {
  const ix = Math.round(cx);
  const iy = Math.round(cy);
  const inside = (dx, dy) =>
    (Math.abs(dx) <= halfLen && Math.abs(dy) <= halfThick) ||
    (Math.abs(dy) <= halfLen && Math.abs(dx) <= halfThick);
  for (let dy = -halfLen - 1; dy <= halfLen + 1; dy++) {
    for (let dx = -halfLen - 1; dx <= halfLen + 1; dx++) {
      if (inside(dx, dy)) {
        const isHi = Math.abs(dx) <= Math.max(0, halfThick - 1) && Math.abs(dy) <= Math.max(0, halfThick - 1);
        const isEdgeHi = (dx === -halfLen + 1 || dy === -halfLen + 1) && Math.abs(dx) <= halfThick && Math.abs(dy) <= halfThick;
        p.dot(ix + dx, iy + dy, isHi || isEdgeHi ? hiCol : fillCol, alpha);
      } else if (
        outlineCol &&
        (inside(dx - 1, dy) || inside(dx + 1, dy) || inside(dx, dy - 1) || inside(dx, dy + 1))
      ) {
        p.dot(ix + dx, iy + dy, outlineCol, alpha);
      }
    }
  }
}

/** Crisp 5x3 pixel chevron: dirY = -1 for up (^), +1 for down (v). */
export function pixelChevron(p, cx, cy, dirY, color, darkColor = 0, alpha = 1) {
  const ix = Math.round(cx);
  const iy = Math.round(cy);
  const d = dirY >= 0 ? 1 : -1;
  // Center tip & arms
  p.dot(ix, iy, color, alpha);
  p.dot(ix - 1, iy - d, color, alpha);
  p.dot(ix + 1, iy - d, color, alpha);
  p.dot(ix - 2, iy - 2 * d, color, alpha);
  p.dot(ix + 2, iy - 2 * d, color, alpha);
  if (darkColor) {
    p.dot(ix, iy + d, darkColor, alpha);
    p.dot(ix - 1, iy, darkColor, alpha);
    p.dot(ix + 1, iy, darkColor, alpha);
    p.dot(ix - 2, iy - d, darkColor, alpha);
    p.dot(ix + 2, iy - d, darkColor, alpha);
  }
}

/** Chunky classic heater shield shape with outline, fill, inner rim, and optional crest. */
export function pixelHeaterShield(p, cx, cy, halfW, halfH, outlineCol, rimCol, fillCol, crestCol = 0, alpha = 1) {
  const icx = Math.round(cx);
  const icy = Math.round(cy);
  const hw = Math.max(3, Math.round(halfW));
  const hh = Math.max(4, Math.round(halfH));
  const topY = -hh;
  const splitY = -Math.round(hh * 0.1);
  const halfWidthAt = (dy) => {
    if (dy < topY || dy > hh) return -1;
    if (dy <= splitY) return hw;
    const k = (dy - splitY) / Math.max(1, hh - splitY);
    return Math.round(hw * Math.pow(1 - k, 0.78));
  };
  for (let dy = topY; dy <= hh; dy++) {
    const w = halfWidthAt(dy);
    if (w < 0) continue;
    for (let dx = -w; dx <= w; dx++) {
      const adx = Math.abs(dx);
      const isOuter = dy === topY || dy === hh || adx === w || (dy > splitY && adx >= halfWidthAt(dy + 1) + 1);
      const isInnerRim = !isOuter && (dy === topY + 1 || dy === hh - 1 || adx === w - 1 || (dy > splitY && adx >= halfWidthAt(dy + 1)));
      let col = fillCol;
      if (isOuter) col = outlineCol;
      else if (isInnerRim) col = rimCol;
      else if (crestCol && ((adx <= 1 && Math.abs(dy + 1) <= Math.round(hh * 0.48)) || (Math.abs(dy + Math.round(hh * 0.18)) <= 1 && adx <= Math.round(hw * 0.48)))) {
        col = crestCol;
      }
      p.dot(icx + dx, icy + dy, col, alpha);
    }
  }
}

/** Crenellated castle-turret bastion shield wall ([ ][ ][ ] top), echoing icon_skill_iron_bastion. */
export function pixelBastionWall(p, cx, cy, halfW, height, outlineCol, rimCol, fillCol, crestCol = 0, alpha = 1) {
  const icx = Math.round(cx);
  const botY = Math.round(cy);
  const h = Math.max(6, Math.round(height));
  const hw = Math.max(3, Math.round(halfW));
  const topY = botY - h;
  const inside = (dx, dy) => {
    if (Math.abs(dx) > hw || dy > 0 || dy < -h) return false;
    // Battlement notches on the top 2 rows
    if (dy <= -h + 1) {
      return Math.abs(dx) === hw || Math.abs(dx) <= 1;
    }
    return true;
  };
  for (let dy = -h; dy <= 0; dy++) {
    for (let dx = -hw; dx <= hw; dx++) {
      if (!inside(dx, dy)) continue;
      const isEdge = !inside(dx - 1, dy) || !inside(dx + 1, dy) || !inside(dx, dy - 1) || !inside(dx, dy + 1);
      const isRim = !isEdge && (dy === -h + 2 || dx === -hw + 1 || dx === hw - 1);
      const isCrest = crestCol && Math.abs(dx) <= 1 && dy >= -h + 4 && dy <= -3;
      const col = isEdge ? outlineCol : isCrest ? crestCol : isRim ? rimCol : fillCol;
      p.dot(icx + dx, botY + dy, col, alpha);
    }
  }
  void topY;
}

/** Crisp pixel poison bubble with 1px dark rim and bright top-left highlight. */
export function pixelBubble(p, cx, cy, r, rimCol, fillCol, hiCol, alpha = 1) {
  const icx = Math.round(cx);
  const icy = Math.round(cy);
  const ri = Math.max(1, Math.round(r));
  if (ri === 1) {
    p.dot(icx, icy, hiCol, alpha);
    p.dot(icx + 1, icy, rimCol, alpha);
    p.dot(icx, icy + 1, rimCol, alpha);
    p.dot(icx + 1, icy + 1, fillCol, alpha);
    return;
  }
  for (let dy = -ri; dy <= ri; dy++) {
    for (let dx = -ri; dx <= ri; dx++) {
      const d = Math.hypot(dx, dy);
      if (d <= ri + 0.15) {
        const isRim = d >= ri - 0.85;
        p.dot(icx + dx, icy + dy, isRim ? rimCol : fillCol, alpha);
      }
    }
  }
  p.dot(icx - Math.max(0, ri - 1), icy - Math.max(0, ri - 1), hiCol, alpha);
}
