import { fit, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pixel piercing shot",
  desc: "Long gleaming arrow wrapped in a cyan-white sonic piercing chevron cone.",
  tags: ["custom", "projectile", "pierce", "ranger", "loop"],
  size: [48, 20],
  origin: [38, 10],
  duration: 0.428,
  loop: true,
  fps: 14,
  bg: "dark",
  options: {
    palette: ["#102a52", "#2878d0", "#68d8ff", "#d4f8ff", "#ffffff"],
    seed: 4,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = ph < 0.5 ? 0 : 1;

  // Crisp glowing speed lines behind the arrow
  const s1 = Math.round(ph * 8);
  const s2 = Math.round(((ph + 0.5) % 1) * 8);
  p.line(-24 - s1, -4, -18 - s1, -4, C[2], Math.sin(ph * Math.PI));
  p.line(-24 - s2, 4, -18 - s2, 4, C[2], Math.sin(((ph + 0.5) % 1) * Math.PI));

  // Long gleaming shaft with outline
  p.line(-24, -1, 3, -1, C[0]);
  p.line(-24, 1, 3, 1, C[0]);
  p.line(-24, 0, 4, 0, WHITE);
  p.line(-23, 0, -10, 0, C[3]);

  // Sharp cyan fletching
  p.line(-26, -3, -21, -1, C[1]);
  p.line(-26, 3, -21, 1, C[1]);
  p.dot(-25, -2, C[3]);
  p.dot(-25, 2, C[3]);

  // Piercing arrowhead
  p.dot(5, 0, WHITE);
  p.line(1, -2, 4, 0, C[3]);
  p.line(1, 2, 4, 0, C[3]);

  // Bold cyan-white sonic chevron cone wrapping the tip
  const coneX = 2 - pulse;
  p.line(coneX - 6, -5, coneX, 0, C[0]);
  p.line(coneX - 6, 5, coneX, 0, C[0]);
  p.line(coneX - 5, -5, coneX + 1, 0, C[2]);
  p.line(coneX - 5, 5, coneX + 1, 0, C[2]);
  p.line(coneX - 4, -4, coneX + 2, 0, WHITE);
  p.line(coneX - 4, 4, coneX + 2, 0, WHITE);

  // Second trailing sonic ring notch
  const ringX = -9 - Math.round(ph * 4);
  const ra = Math.sin(ph * Math.PI);
  if (ra > 0.15) {
    p.line(ringX - 2, -4, ringX, 0, C[3], ra);
    p.line(ringX - 2, 4, ringX, 0, C[3], ra);
  }
}
