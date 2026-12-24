import { fit, cycle } from "../../core/index.js";

export const meta = {
  name: "Pixel venom arrow",
  desc: "Poison-tipped wooden arrow with green fletching and dripping acid droplets.",
  tags: ["custom", "projectile", "poison", "arrow", "ranger", "loop"],
  size: [40, 16],
  origin: [32, 8],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#122a14", "#6e4622", "#3aa82e", "#9eff4a", "#f2ffc8"],
    seed: 5,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);

  // Shaft outline & wood shaft
  p.line(-19, -1, 0, -1, C[0]);
  p.line(-19, 1, 0, 1, C[0]);
  p.line(-18, 0, 0, 0, C[1]);

  // Toxic green fletching
  p.line(-20, -2, -16, -1, C[2]);
  p.line(-20, 2, -16, 1, C[2]);
  p.dot(-21, -2, C[0]);
  p.dot(-21, 2, C[0]);
  p.dot(-19, -1, C[3]);

  // Barbed bright venom arrowhead
  p.dot(3, 0, C[0]);
  p.dot(2, -1, C[0]);
  p.dot(2, 1, C[0]);
  p.dot(1, -2, C[0]);
  p.dot(1, 2, C[0]);
  p.dot(-1, -3, C[0]);
  p.dot(-1, 3, C[0]);
  p.px(2, 0, C[4]);
  p.px(1, 0, C[3]);
  p.px(1, -1, C[3]);
  p.px(1, 1, C[2]);
  p.px(0, -1, C[3]);
  p.px(0, 1, C[2]);
  p.px(-1, -2, C[2]);
  p.px(-1, 2, C[2]);

  // Two crisp dripping green acid droplets trailing behind
  cycle(t, meta.duration, 2, o.seed, 0.45, (age, life, r) => {
    const k = age / life;
    const x = Math.round(-6 - k * 18);
    const y = Math.round(r.range(-1, 1) + k * 4);
    const a = 1 - k * 0.7;
    p.dot(x, y, k < 0.4 ? C[4] : C[3], a);
    p.dot(x, y + 1, C[2], a);
  });
}
