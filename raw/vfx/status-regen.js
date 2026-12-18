import { fit, at, cycle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Status regen",
  desc: "Gently rising emerald-green healing sparks and tiny 3x3 pixel plus signs.",
  tags: ["custom", "status", "regen", "heal", "loop"],
  size: [64, 64],
  origin: [32, 48],
  duration: 1.2,
  loop: true,
  fps: 20,
  bg: "dark",
  options: {
    palette: ["#0b2616", "#15542b", "#248742", "#3ec25c", "#7ee887", "#c4ffbf", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);

  // Rising tiny 3x3 healing plus signs & glowing motes
  cycle(t, meta.duration, 10, o.seed, 0.78, (age, life, r) => {
    const k = age / life;
    const x = r.range(-16, 16) + Math.sin(k * TAU + r.range(0, TAU)) * 1.4;
    const y = r.range(-2, 2) - k * r.range(24, 34);
    const fade = Math.sin(k * Math.PI);
    const col = k < 0.25 ? WHITE : at(C.slice(2), 1 - k * 0.6);

    if (r.next() < 0.45) {
      // Tiny 3x3 pixel plus sign
      const ix = Math.round(x);
      const iy = Math.round(y);
      p.dot(ix, iy, col, fade);
      p.dot(ix - 1, iy, C[4], fade * 0.85);
      p.dot(ix + 1, iy, C[4], fade * 0.85);
      p.dot(ix, iy - 1, C[4], fade * 0.85);
      p.dot(ix, iy + 1, C[4], fade * 0.85);
    } else {
      p.dot(x, y, col, fade * 0.9);
    }
    p.light(x, y, C[3], 0.22 * fade);
  });
}
