import { fit, TAU, WHITE } from "../../core/index.js";
import { pixelStar4 } from "./_pixel_helpers.js";

export const meta = {
  name: "Status stunned",
  desc: "Three crisp golden pixel stars orbiting neatly above the character's crown.",
  tags: ["custom", "status", "stun", "debuff", "loop"],
  size: [64, 72],
  origin: [32, 62],
  duration: 1.0,
  loop: true,
  fps: 12,
  bg: "dark",
  options: {
    palette: ["#3d2408", "#c88618", "#ffd84a", "#fff6b8", "#ffffff"],
    seed: 2,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 5);
  const ph = (t % meta.duration) / meta.duration;
  const cx = 0;
  const cy = -50;
  const rx = 14;
  const ry = 3;

  // Dotted crisp orbit guide line
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * TAU + ph * TAU;
    p.dot(cx + Math.round(Math.cos(a) * rx), cy + Math.round(Math.sin(a) * ry), C[2], 0.45);
  }

  // Sort 3 stars by depth (sin a) so front star renders slightly larger and on top
  const stars = [0, 1, 2].map((i) => {
    const a = ph * TAU + (i * TAU) / 3;
    return {
      x: cx + Math.cos(a) * rx,
      y: cy + Math.sin(a) * ry,
      depth: Math.sin(a),
    };
  });
  stars.sort((a, b) => a.depth - b.depth);

  for (const s of stars) {
    const isFront = s.depth > 0.25;
    const arm = isFront ? 3 : 2;
    const clampedY = Math.max(-54, Math.min(-46, Math.round(s.y)));
    pixelStar4(p, s.x, clampedY, arm, WHITE, isFront ? C[2] : C[3], C[0], 1);
  }
}
