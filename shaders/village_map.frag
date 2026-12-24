#version 460 core
#include <flutter/runtime_effect.glsl>

// The Play tab (lib/ui/features/play/village_scene.dart), the land: a night sky, then a path
// winding down past the places, over a river between the puzzles and the quick games. Painted
// once into an image, together with village_place.frag.

precision highp float;

uniform vec2 uSize;
uniform float uHead; // where the land starts
uniform float uRow;  // height of one place's row
uniform float uUnit; // px per unit
uniform float uSwing; // how far the path swings from the middle, px
uniform float uRiver; // y of the river
uniform float uGap;   // extra land for the river after the fifth place, px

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

// Which row the height y is in (2.5 = halfway down the third place), without the river's land.
float rowAt(float y) {
  float shore = uHead + 4.70 * uRow;
  return ((y > shore ? max(shore, y - uGap) : y) - uHead) / uRow;
}

// The middle of the path at height y: straight down behind each place, then over to the other
// side between one place's words and the next one's.
float path(float y) {
  float r = rowAt(y) + 0.30;
  float over = clamp(fract(r) / 0.52, 0.0, 1.0);
  float side = mod(floor(r), 2.0) < 0.5 ? 1.0 : -1.0;
  return uSize.x * 0.5 + side * uSwing * cos(3.14159 * over) + 3.0 * uUnit * sin(y / (31.0 * uUnit));
}

vec3 sky(vec2 p, float u) {
  float y = clamp(p.y / uHead, 0.0, 1.0);
  vec3 c = mix(vec3(0.018, 0.026, 0.085), vec3(0.085, 0.120, 0.290), y);
  c = mix(c, vec3(0.330, 0.270, 0.430), smoothstep(0.55, 1.0, y) * 0.55);
  // The milky way, then stars.
  float way = exp(-pow((p.x - uSize.x * 0.38 + (p.y - uHead * 0.4) * 1.3) / (74.0 * u), 2.0));
  c += vec3(0.130, 0.130, 0.240) * way * (0.35 + 0.9 * fbm(p / (24.0 * u))) * (1.0 - y * 0.8);
  for (int i = 0; i < 2; i++) {
    float s = (i == 0 ? 8.0 : 19.0) * u;
    vec2 g = p / s + float(i) * 7.0;
    vec2 id = floor(g);
    vec2 off = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.7 + 0.15;
    float d = length(fract(g) - off) * s;
    float on = step(i == 0 ? 0.80 - 0.25 * way : 0.72, hash(id + 5.0));
    c += mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.90, 0.75), hash(id + 9.0)) * on * smoothstep((i == 0 ? 0.8 : 1.5) * u, 0.1 * u, d) * (0.3 + 0.7 * hash(id + 8.0)) * (1.0 - 0.75 * y);
  }
  vec2 m = (p - vec2(uSize.x - 62.0 * u, uHead * 0.40)) / u;
  float r = length(m);
  c += vec3(0.40, 0.48, 0.70) * exp(-r * 0.026) * 0.55;
  float sea = fbm(m * 0.09 + 4.0);
  vec3 face = mix(vec3(0.70, 0.76, 0.90), vec3(1.0, 0.985, 0.92), smoothstep(0.36, 0.62, sea));
  c = mix(c, face * (1.0 - 0.25 * smoothstep(6.0, 23.0, length(m + vec2(5.0, 5.0)))), smoothstep(23.6, 22.6, r));
  float cl = fbm(vec2(p.x / (110.0 * u), p.y / (20.0 * u)) + 3.0);
  return mix(c, vec3(0.28, 0.28, 0.46) + 0.25 * exp(-r * 0.02), smoothstep(0.52, 0.82, cl) * 0.45);
}

vec3 meadow(vec2 p, float u) {
  float n = fbm(p / (46.0 * u));
  vec3 c = mix(vec3(0.050, 0.095, 0.115), vec3(0.120, 0.200, 0.165), n);
  vec2 t = p / vec2(10.0 * u, 7.0 * u) + 1.5 * vec2(noise(p / (18.0 * u) + 40.0), noise(p / (18.0 * u)));
  t.x += 0.5 * mod(floor(t.y), 2.0) + hash(vec2(floor(t.y), 2.0));
  vec2 f = fract(t) - vec2(0.5, 1.0);
  float fan = noise(vec2(f.x / (0.4 - 0.7 * f.y) * 6.0 + hash(floor(t)) * 40.0, 2.0));
  c *= 0.80 + 0.50 * fan * smoothstep(0.0, -0.7, f.y);
  // Flowers in drifts.
  vec2 g = p / (12.0 * u);
  vec2 id = floor(g);
  vec2 off = vec2(hash(id + 21.0), hash(id + 32.0)) * 0.7 + 0.15;
  float d = length(fract(g) - off) * 12.0 * u;
  float on = step(0.55, hash(id + 13.0)) * smoothstep(0.56, 0.70, fbm(p / (60.0 * u) + 30.0));
  vec3 petal = mix(vec3(0.70, 0.72, 0.98), vec3(0.98, 0.80, 0.62), step(0.6, hash(id + 44.0)));
  return mix(c, petal * 0.78, on * smoothstep(1.7 * u, 0.8 * u, d));
}

vec3 cobble(vec2 p, float u) {
  vec2 g = p / (6.0 * u) + 0.55 * vec2(noise(p / (13.0 * u)), noise(p / (13.0 * u) + 31.0));
  g.x += 0.5 * mod(floor(g.y), 2.0) + 0.6 * hash(vec2(floor(g.y), 6.0));
  vec2 id = floor(g);
  vec2 f = fract(g) - 0.5;
  float r = pow(pow(abs(f.x), 3.0) + pow(abs(f.y) * 1.1, 3.0), 0.333) - 0.38 - 0.07 * hash(id);
  float v = 0.45 + 0.38 * hash(id + 3.0) - f.y * 0.35;
  return mix(mix(vec3(0.150, 0.145, 0.190), vec3(0.460, 0.420, 0.460), v), vec3(0.070, 0.075, 0.095), smoothstep(-0.05, 0.06, r));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = uUnit;
  vec3 c;
  float edge = uHead + 7.0 * u * (noise(vec2(p.x / (60.0 * u), 1.0)) - 0.5);
  if (p.y < edge) {
    c = sky(p, u);
    float up = edge - p.y;
    float h1 = (26.0 + 34.0 * noise(vec2(p.x / (85.0 * u), 2.0)) + 9.0 * noise(vec2(p.x / (22.0 * u), 5.0))) * u;
    c = mix(c, mix(vec3(0.110, 0.130, 0.260), vec3(0.200, 0.200, 0.340), clamp(1.0 - up / h1, 0.0, 1.0)), smoothstep(-0.8, 0.8, h1 - up));
    float h2 = (9.0 + 20.0 * noise(vec2(p.x / (64.0 * u) + 9.0, 2.0))) * u;
    // Pines along the nearer hill.
    float px1 = p.x / (9.0 * u);
    float tall = (8.0 + 13.0 * hash(vec2(floor(px1), 4.0))) * u;
    float pine = h2 + tall * (1.0 - abs(fract(px1) - 0.5) * 2.0 * (0.75 + 0.25 * step(0.5, fract(up / (4.0 * u)))));
    c = mix(c, vec3(0.040, 0.070, 0.120), smoothstep(-0.8, 0.8, pine - up));
    c = mix(c, vec3(0.055, 0.100, 0.130), smoothstep(-0.8, 0.8, h2 - up));
  } else {
    c = meadow(p, u);
    c *= mix(1.0, 1.30, exp(-(p.y - uHead) / (70.0 * u)));
    // Long soft folds of the land.
    float fold = noise(vec2(p.x / (190.0 * u), p.y / (62.0 * u)));
    c *= 0.74 + 0.52 * fold;
    c += vec3(0.030, 0.045, 0.090);

    // ---- The river.
    float ry = uRiver - 15.0 * u * sin(p.x / (62.0 * u)) + 6.0 * u * sin(p.x / (23.0 * u) + 1.0);
    float rw = (19.0 + 3.0 * noise(vec2(p.x / (30.0 * u), 3.0))) * u;
    float rd = abs(p.y - ry) - rw;
    c = mix(c, vec3(0.215, 0.205, 0.220) * (0.7 + 0.6 * noise(p / (3.5 * u))), smoothstep(8.0 * u, 3.0 * u, rd));
    if (rd < 1.0) {
      vec3 w = mix(vec3(0.050, 0.140, 0.230), vec3(0.020, 0.060, 0.130), smoothstep(0.0, -16.0 * u, rd));
      float flow = fbm(vec2(p.x / (26.0 * u), (p.y - ry) / (4.0 * u)));
      w += vec3(0.32, 0.48, 0.66) * smoothstep(0.56, 0.76, flow) * 0.65;
      w += vec3(0.60, 0.75, 0.85) * smoothstep(4.0 * u, 0.0, -rd) * 0.40 * noise(vec2(p.x / (5.0 * u), 2.0));
      c = mix(c, w, smoothstep(0.8, -0.8, rd));
    }

    // ---- The path.
    float cx = path(p.y);
    float slope = (path(p.y + 2.0) - path(p.y - 2.0)) / 4.0;
    float across = (p.x - cx) / sqrt(1.0 + slope * slope);
    // Narrower where it comes over the hill.
    float near = 0.45 + 0.55 * smoothstep(0.0, 70.0 * u, p.y - uHead);
    float pd = abs(across) - (13.5 + 2.5 * noise(vec2(p.y / (15.0 * u), 2.0))) * u * near;
    float dry = smoothstep(-2.0 * u, 6.0 * u, rd); // no cobbles in the water
    c *= 1.0 - 0.40 * smoothstep(7.0 * u, 0.0, pd) * dry;
    c = mix(c, cobble(p, u), smoothstep(1.0, -1.0, pd) * dry);
    // The bridge over the river.
    float bl = abs(p.y - (uRiver - 15.0 * u * sin(cx / (62.0 * u)) + 6.0 * u * sin(cx / (23.0 * u) + 1.0))) - 34.0 * u;
    float bd = max(abs(across) - 17.0 * u, bl);
    c *= 1.0 - 0.60 * smoothstep(10.0 * u, 0.0, max(abs(across - 5.0 * u) - 17.0 * u, bl)) * step(0.0, bd);
    if (bd < 1.0) {
      float k = p.y / (6.4 * u) + across * 0.004 / u;
      float plank = fract(k);
      vec3 wd = mix(vec3(0.200, 0.130, 0.100), vec3(0.430, 0.300, 0.215), 0.35 + 0.5 * hash(vec2(floor(k), 2.0)) + 0.35 * (fbm(vec2(across / (14.0 * u), k * 2.0)) - 0.5));
      wd *= 0.45 + 0.55 * smoothstep(0.0, 0.14, min(plank, 1.0 - plank));
      float rail = abs(abs(across) - 15.2 * u) - 1.9 * u;
      wd = mix(wd, vec3(0.560, 0.420, 0.320) * (0.8 + 0.3 * noise(p / (3.0 * u))), smoothstep(0.7, -0.7, rail));
      wd *= 1.0 - 0.35 * smoothstep(3.5 * u, 0.0, abs(abs(across) - 11.5 * u));
      c = mix(c, wd, smoothstep(0.8, -0.8, bd));
    }

    // ---- Trees and bushes, never on the path, a place, its name or the river.
    vec2 g = p / (33.0 * u);
    for (int j = -1; j <= 1; j++) {
      for (int i = -1; i <= 1; i++) {
        vec2 id = floor(g) + vec2(float(i), float(j));
        vec2 at = (id + 0.25 + 0.5 * vec2(hash(id + 1.0), hash(id + 2.0))) * 33.0 * u;
        float row = rowAt(at.y);
        float mid = uHead + (floor(row) + 0.46) * uRow + (row > 4.71 ? uGap : 0.0);
        float side = mod(floor(row), 2.0) < 0.5 ? -1.0 : 1.0;
        vec2 home = vec2(uSize.x * 0.5 + side * uSwing, mid);
        vec2 words = vec2(uSize.x * 0.5 - side * uSwing, mid); // the game's name
        float clear = step(35.0 * u, abs(at.x - path(at.y))) * step(26.0 * u, abs(at.x - path(at.y + 20.0 * u))) * step(26.0 * u, abs(at.x - path(at.y - 24.0 * u))) * step(1.0, length((at - home) / vec2(94.0 * u, uRow * 0.50))) * step(1.0, length((at - words) / vec2(100.0 * u, uRow * 0.40))) * step(44.0 * u, abs(at.y - uRiver)) * step(uHead + 9.0 * u, at.y);
        if (hash(id + 3.0) < 0.62 || clear < 0.5) continue;
        float r = (8.0 + 9.0 * hash(id + 4.0)) * u;
        c *= 1.0 - 0.50 * smoothstep(1.3, 0.3, length((p - at - vec2(3.0 * u, r * 0.75)) / vec2(r * 1.15, r * 0.6)));
        vec2 q = p - at;
        float leaf = fbm(p / (3.0 * u) + id.x);
        float d;
        if (hash(id + 6.0) > 0.45) {
          float ang = atan(q.y, q.x);
          d = length(q) - r * (0.88 + 0.16 * noise(vec2(cos(ang), sin(ang)) * 2.6 + id.y));
        } else {
          // A pine: three skirts.
          float y = (q.y + r * 1.7) / (r * 2.6);
          float skirt = 0.35 + 0.65 * fract(y * 3.0);
          d = max(abs(q.x) - r * 0.95 * clamp(y, 0.0, 1.0) * (0.55 + 0.45 * skirt), max(-y, y - 1.0) * r * 2.6);
        }
        float lit = clamp(0.50 + (q.x * 0.45 - q.y * 0.75) / r * 0.50, 0.0, 1.0);
        vec3 t = mix(vec3(0.026, 0.066, 0.088), vec3(0.150, 0.275, 0.235), lit * 0.8 + (leaf - 0.5) * 0.9);
        c = mix(c, t, smoothstep(0.8, -0.8, d + (leaf - 0.5) * 4.0 * u));
      }
    }
  }
  c *= 1.0 - 0.28 * smoothstep(0.60, 1.0, abs(p.x / uSize.x - 0.5) * 2.0);
  c += (hash(p + 0.5) - 0.5) / 200.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
