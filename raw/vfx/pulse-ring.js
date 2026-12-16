import { fit, at, cycle, band, sparkle, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Pulse ring",
  desc: "Seamless looping ground energy ring with orbiting glints and softly rising pixel motes.",
  tags: ["custom", "aura", "ring", "magic", "loop"],
  size: [64, 64],
  origin: [32, 42],
  duration: 1.0,
  loop: true,
  fps: 24,
  bg: "dark",
  options: {
    palette: ["#071224", "#0e2d54", "#1b5a8a", "#2ea4c8", "#6ee4f0", "#c8fbff", "#ffffff"],
    seed: 3,
  },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 7);
  const ph = (t % meta.duration) / meta.duration;
  const pulse = 0.5 + 0.5 * Math.sin(ph * TAU);

  // Inner steady ground aura band + outward expanding pulse band
  const baseR = 14 + pulse * 1.5;
  band(p, 0, 0, baseR, 0.34, 2.5, 0.85, C.slice(2), () => true, false);

  const rippleR = 8 + ph * 14;
  const rippleAlpha = Math.sin(ph * Math.PI) * 0.85;
  if (rippleAlpha > 0.05) {
    band(p, 0, 0, rippleR, 0.34, 1.5, rippleAlpha, C.slice(3), () => true, false);
  }

  // Two orbiting glints cycling cleanly across the period
  for (let i = 0; i < 2; i++) {
    const a = ph * TAU + i * Math.PI;
    const gx = Math.cos(a) * baseR;
    const gy = Math.sin(a) * baseR * 0.34;
    const arm = 2 + (Math.sin(ph * TAU * 2 + i) > 0.3 ? 1 : 0);
    sparkle(p, gx, gy - 1, arm, WHITE, C[5], 0.45);
  }

  // Seamlessly repeating rising pixel motes
  cycle(t, meta.duration, 10, o.seed, 0.55, (age, life, r) => {
    const k = age / life;
    const a = r.range(0, TAU);
    const rad = r.range(6, 17);
    const mx = Math.cos(a) * rad + Math.sin(k * TAU + a) * 1.2;
    const my = Math.sin(a) * rad * 0.34 - k * 20;
    const color = at(C.slice(3), 1 - k);
    p.dot(mx, my, k < 0.2 ? WHITE : color, 1 - k * 0.8);
    p.light(mx, my, C[4], 0.3 * (1 - k));
  });

  p.glow(0, -4, 18, C[4], 0.22 + 0.1 * pulse);
}
