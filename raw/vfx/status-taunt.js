import { fit, TAU } from "../../core/index.js";
import { pixelEllipseRim } from "./_pixel_helpers.js";

export const meta = {
  name: "Status taunt",
  desc: "Bold crimson-gold stepped pixel aggro ring behind feet with rotating spikes.",
  tags: ["custom", "status", "taunt", "aggro", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 0.833,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#4a0d0a", "#c8281c", "#f46822", "#ffd24a", "#ffffff"],
    seed: 6,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const rx = 22 + Math.round(Math.sin(ph * TAU) * 1);
  const ry = 7;

  pixelEllipseRim(p, 0, 0, rx, ry, C[0], 1, 1);
  pixelEllipseRim(p, 0, -1, rx - 1, ry - 1, C[1], 1, 2);
  pixelEllipseRim(p, 0, -1, rx - 3, ry - 2, C[3], 0.9, 1);

  // 4 rotating outward pixel chevron spikes around the aggro ring
  for (let i = 0; i < 4; i++) {
    const a = ph * TAU + (i * TAU) / 4;
    const bx = Math.round(Math.cos(a) * rx);
    const by = Math.round(-1 + Math.sin(a) * ry);
    const nx = Math.round(Math.cos(a) * (rx + 4));
    const ny = Math.round(-1 + Math.sin(a) * (ry + 2));
    p.line(bx, by, nx, ny, C[2], 1);
    p.dot(nx, ny, C[4], 1);
  }
}
