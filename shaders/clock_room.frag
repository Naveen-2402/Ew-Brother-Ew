#version 460 core
#include <flutter/runtime_effect.glsl>

// Math Sprint (lib/ui/features/play/clock_scene.dart), the room behind the clock of the tower: stone,
// beams, the dial with the moon behind its glass, and the bench for the keys. Painted once.

precision highp float;

uniform vec2 uSize;
uniform vec2 uDial;
uniform float uR; // radius of the glass
uniform float uBench; // y of the bench's front edge
uniform float uUnit;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x);
  float b = mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x);
  return mix(a, b, f.y);
}

float fbm(vec2 p) {
  return 0.50 * noise(p) + 0.27 * noise(p * 2.03 + 17.0) + 0.15 * noise(p * 4.1 + 9.0) + 0.08 * noise(p * 8.3 + 3.0);
}

vec3 stone(vec2 p, float u) {
  vec2 g = p / vec2(58.0 * u, 27.0 * u);
  g.x += 0.5 * mod(floor(g.y), 2.0) + 0.20 * hash(vec2(floor(g.y), 3.0));
  vec2 id = floor(g);
  vec2 f = fract(g);
  vec2 e = min(f, 1.0 - f) * vec2(58.0, 27.0);
  float d = min(e.x, e.y) + 2.0 * (noise(p / (6.0 * u)) - 0.5);
  vec3 c = mix(vec3(0.200, 0.170, 0.205), vec3(0.330, 0.270, 0.280), 0.65 * hash(id) + 0.35 * fbm(p / (16.0 * u)));
  c *= 0.86 + 0.28 * fbm(p / (4.5 * u));
  c *= 1.0 + 0.22 * smoothstep(4.0, 1.4, e.y) * step(f.y, 0.5); // lit top edge
  return mix(vec3(0.075, 0.060, 0.080), c, smoothstep(0.2, 2.2, d));
}

vec3 wood(vec2 p, float u, float seed) {
  float rings = fbm(vec2(p.x / (90.0 * u), p.y / (6.5 * u)) + seed);
  float line = noise(vec2(p.x / (160.0 * u), p.y / (1.5 * u)) + seed * 3.0);
  vec3 c = mix(vec3(0.165, 0.092, 0.058), vec3(0.420, 0.250, 0.145), rings);
  return c * (0.80 + 0.32 * line);
}

// A beam along y, x from the middle, wide px on each side.
vec3 beam(vec3 c, vec2 p, float x, float wide, float u) {
  float d = abs(p.x - x) - wide;
  c *= 1.0 - 0.55 * smoothstep(13.0 * u, 0.0, d) * step(0.0, d);
  if (d > 1.0) return c;
  float side = (p.x - x) / wide;
  vec3 w = wood(p.yx, u, x) * (1.0 - 0.45 * abs(side) + 0.18 * smoothstep(0.75, 0.95, abs(side)));
  return mix(c, w, smoothstep(0.7, -0.7, d));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = uUnit;
  vec2 q = p - uDial;
  float r = length(q);
  float a = atan(q.x, -q.y);

  vec3 c = stone(p, u);
  c = beam(c, p, uSize.x * 0.5 - uR * 0.98, 13.0 * u, u);
  c = beam(c, p, uSize.x * 0.5 + uR * 0.98, 13.0 * u, u);
  // A cross beam over the dial, with iron straps.
  float by = uDial.y - uR * 1.30;
  float bd = abs(p.y - by) - 11.0 * u;
  c *= 1.0 - 0.60 * smoothstep(16.0 * u, 0.0, p.y - by - 11.0 * u) * step(0.0, p.y - by - 11.0 * u);
  if (bd < 1.0) {
    vec3 w = wood(p, u, 5.0) * (1.10 - 0.55 * smoothstep(-11.0 * u, 11.0 * u, p.y - by));
    float strap = abs(abs(p.x - uDial.x) - uR * 0.98) - 8.0 * u;
    w = mix(w, vec3(0.180, 0.180, 0.215) * (0.8 + 0.5 * noise(p / (2.0 * u))), smoothstep(0.6, -0.6, strap));
    vec2 bolt = vec2(abs(p.x - uDial.x) - uR * 0.98, p.y - by);
    w = mix(w, vec3(0.62, 0.60, 0.66), smoothstep(2.6 * u, 1.6 * u, length(bolt)) * 0.7);
    c = mix(c, w, smoothstep(0.7, -0.7, bd));
  }

  // Moonlight through the glass falls on everything around it.
  float away = max(r - uR, 0.0) / u;
  c *= 0.36 + 1.25 * exp(-away / 60.0);
  c += vec3(0.200, 0.130, 0.055) * exp(-away / 46.0);
  float ray = 0.5 + 0.5 * sin(a * 24.0);
  c += vec3(0.060, 0.042, 0.020) * ray * exp(-away / 90.0);

  // ---- The dial.
  float ring = abs(r - uR * 1.055) - uR * 0.062;
  c *= 1.0 - 0.60 * smoothstep(12.0 * u, 0.0, ring) * smoothstep(-0.4, 0.8, q.y / uR + 0.3) * step(0.0, ring);
  if (r < uR + 1.0) {
    vec3 g = mix(vec3(1.000, 0.955, 0.800), vec3(0.965, 0.780, 0.450), smoothstep(0.25, 1.05, r / uR));
    vec2 m = q - uR * vec2(0.34, -0.40);
    g += vec3(0.10, 0.10, 0.11) * exp(-dot(m, m) / (uR * uR * 0.16));
    g *= 0.95 + 0.10 * fbm(q / (22.0 * u) + 8.0);
    // Minutes, hours and the thin rings between them.
    float t = a / 6.28318 * 60.0;
    float dm = abs(fract(t + 0.5) - 0.5) / 60.0 * 6.28318 * r;
    float hour = step(abs(fract(t / 5.0 + 0.5) - 0.5), 0.09);
    float mark = smoothstep(0.6, -0.6, dm - (hour > 0.5 ? 2.2 : 0.7) * u) * smoothstep(0.6, -0.6, abs(r - uR * 0.905) - (hour > 0.5 ? 0.052 : 0.026) * uR);
    float rings = smoothstep(0.7 * u, 0.0, abs(r - uR * 0.965) - 0.5 * u) + smoothstep(0.7 * u, 0.0, abs(r - uR * 0.842) - 0.5 * u);
    g = mix(g, vec3(0.300, 0.170, 0.085), clamp(mark + rings * 0.7, 0.0, 1.0) * 0.88);
    g *= 1.0 - 0.40 * smoothstep(uR * 0.95, uR, r);
    c = mix(c, g, smoothstep(0.7, -0.7, r - uR));
  }
  if (ring < 1.0) {
    float across = (r - uR * 1.055) / (uR * 0.062);
    vec2 n = q / max(r, 1.0) * across;
    float lit = 0.5 + 0.5 * dot(normalize(vec3(n, 0.75)), normalize(vec3(-0.45, -0.75, 0.5)));
    vec3 b = mix(vec3(0.270, 0.140, 0.050), vec3(1.000, 0.800, 0.420), lit * lit);
    b *= 0.88 + 0.20 * noise(vec2(a * 40.0, across * 3.0));
    float rivet = length(vec2((fract(a / 6.28318 * 12.0 + 0.5) - 0.5) / 12.0 * 6.28318 * r, r - uR * 1.055));
    b = mix(b, vec3(1.0, 0.92, 0.66), 0.75 * smoothstep(3.0 * u, 1.6 * u, rivet));
    b *= 1.0 - 0.45 * smoothstep(1.4 * u, 0.0, abs(rivet - 3.4 * u));
    c = mix(c, b, smoothstep(0.7, -0.7, ring));
  }

  // ---- The bench.
  float down = p.y - uBench;
  c *= 1.0 - 0.50 * smoothstep(22.0 * u, 0.0, -down) * step(down, 0.0);
  if (down > -1.0) {
    float board = floor(down / (62.0 * u));
    vec3 w = wood(p + vec2(board * 90.0, 0.0), u, board * 2.0 + 1.0) * 0.78;
    w *= 1.0 - 0.60 * smoothstep(2.2 * u, 0.0, abs(fract(down / (62.0 * u) + 0.02) - 0.02) * 62.0 * u) * step(9.0 * u, down);
    w += vec3(0.50, 0.33, 0.17) * smoothstep(1.6 * u, 0.0, abs(down - 1.5 * u)) * 0.7;
    w *= 1.0 - 0.45 * smoothstep(0.0, 1.0, down / max(uSize.y - uBench, 1.0));
    w *= 0.70 + 0.55 * exp(-pow((p.x - uDial.x) / (uSize.x * 0.42), 2.0));
    c = mix(c, w, smoothstep(-0.7, 0.7, down));
  }
  c *= 1.0 - 0.30 * smoothstep(0.35, 0.75, abs(p.x / uSize.x - 0.5) + 0.16 * abs(p.y / uSize.y - 0.5));
  // Darker behind the title and the fuse.
  c *= mix(0.55, 1.0, smoothstep(0.0, uDial.y - uR * 1.45, p.y));
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
