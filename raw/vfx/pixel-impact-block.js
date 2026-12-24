import { fit, ease, seg, WHITE } from "../../core/index.js";
import { pixelHeaterShield } from "./_pixel_helpers.js";

export const meta = {
  name: "Pixel impact block",
  desc: "Crisp sky-blue heater shield silhouette popping forward with deflect sparks.",
  tags: ["custom", "impact", "block", "shield", "one-shot"],
  size: [56, 64],
  origin: [28, 36],
  duration: 0.5,
  loop: false,
  fps: 16,
  bg: "dark",
  options: {
    palette: ["#162c54", "#3278d8", "#7cd4ff", "#ffd44a", "#ffffff"],
    seed: 12,
  },
};

export function draw(p, t, o) {
  if (t >= meta.duration) return;
  const C = fit(o.palette, 5);
  const u = seg(t, 0, meta.duration);

  const fade = u < 0.5 ? 1 : (1 - u) / 0.5;
  const pop = u < 0.16 ? 0.8 + (u / 0.16) * 0.25 : 1.0;
  const hw = Math.round(11 * pop);
  const hh = Math.round(14 * pop);
  pixelHeaterShield(p, 0, -4, hw, hh, C[0], C[2], C[1], u < 0.3 ? WHITE : C[2], fade);

  // Diagonal white deflect glint across the shield face
  if (u < 0.45) {
    const gx = Math.round(-6 + (u / 0.45) * 10);
    p.line(gx, -12, gx + 4, -2, WHITE, 1 - u / 0.45);
  }

  // Three orange-gold deflect sparks flying right
  const su = ease.outCubic(u);
  const sf = 1 - u;
  const pts = [
    [10 + su * 10, -10 - su * 5],
    [12 + su * 9, -2 + su * 1],
    [9 + su * 11, 4 + su * 6],
  ];
  for (const [sx, sy] of pts) {
    p.rect(Math.round(sx), Math.round(sy), 2, 2, u < 0.3 ? WHITE : C[3], sf);
  }
}
