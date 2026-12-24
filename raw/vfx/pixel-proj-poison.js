import { fit, cycle, TAU } from "../../core/index.js";

export const meta = {
  name: "Pixel poison spit",
  desc: "Chunky bubbling toxic-green globule with dripping droplets behind it.",
  tags: ["custom", "projectile", "poison", "enemy", "loop"],
  size: [36, 22],
  origin: [26, 11],
  duration: 0.5,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#102a14", "#246e26", "#50c83a", "#b4ff5c", "#f4ffc9"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const wobble = Math.round(Math.sin(ph * TAU * 2) * 0.8);

  // Trailing acid drops
  cycle(t, meta.duration, 3, o.seed, 0.44, (age, life, r) => {
    const k = age / life;
    const x = Math.round(-7 - k * 13);
    const y = Math.round(r.range(-2, 2) + k * 2.5);
    p.rect(x, y, 2, 2, k < 0.4 ? C[3] : C[2], 1 - k * 0.75);
  });

  // Chunky wobbling poison blob with dark outline
  p.ellipse(-2, 0, 6.2, 4.4 + wobble * 0.4, C[0]);
  p.ellipse(-2, 0, 5.2, 3.4 + wobble * 0.4, C[1]);
  p.ellipse(-1, -0.5, 4.0, 2.5, C[2]);
  p.rect(-1, -2, 3, 2, C[3]);
  p.px(0, -2, C[4]);
  // Bubble notch on top
  p.px(-5, -3 + wobble, C[0]);
  p.px(-4, -3 + wobble, C[3]);
}
