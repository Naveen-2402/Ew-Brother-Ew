#version 460 core
#include <flutter/runtime_effect.glsl>

// The Play tab (lib/ui/features/play/village_scene.dart), one place on the map per game. Its
// windows light up as stars are earned. (0, 0) is its middle; the ground is at y = 0.80.

precision highp float;

uniform float uScale; // px per unit
uniform float uKind;  // 0 lake, 1 potion shop, 2 towers, 3 forge, 4 twin garden, 5 clock tower,
                      // 6 observatory, 7 post office
uniform float uLit;   // 0 nothing earned yet, 1 every window on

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
  return 0.55 * noise(p) + 0.29 * noise(p * 2.03 + 17.0) + 0.16 * noise(p * 4.1 + 9.0);
}

float box(vec2 p, vec2 b, float r) {
  vec2 d = abs(p) - b + r;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

#define px (0.7 / uScale)

// Colours are premultiplied from the first layer on.
vec4 over(vec4 u, vec3 c, float a) {
  return vec4(mix(u.rgb, c, a), u.a + (1.0 - u.a) * a);
}

float cov(float d) {
  return smoothstep(px, -px, d);
}

vec4 shadow(vec4 o, vec2 p, vec2 at, vec2 size) {
  return over(o, vec3(0.008, 0.016, 0.035), 0.62 * smoothstep(1.15, 0.45, length((p - at) / size)));
}

// A wall between left/right and top/bottom: moonlit stone or plaster.
vec4 wall(vec4 o, vec2 p, vec4 r, vec3 col, float bricks) {
  vec2 m = (r.xy + r.zw) * 0.5;
  vec2 h = (r.zw - r.xy) * 0.5;
  float d = box(p - m, h, 0.01);
  float side = (p.x - m.x) / h.x;
  vec3 c = col * (0.62 + 0.26 * side + 0.30 * (fbm(p * 11.0) - 0.5));
  if (bricks > 0.5) {
    vec2 g = p / vec2(0.130, 0.062);
    g.x += 0.5 * mod(floor(g.y), 2.0);
    vec2 f = abs(fract(g) - 0.5);
    c *= (0.84 + 0.30 * hash(floor(g))) * (1.0 - 0.35 * smoothstep(0.40, 0.49, max(f.x, f.y)));
  }
  c *= 1.0 - 0.45 * smoothstep(0.16, 0.0, p.y - r.y); // shade of the eaves
  c *= 1.0 - 0.25 * smoothstep(0.10, 0.0, r.w - p.y);
  return over(o, c, cov(d));
}

// A tiled gable roof: apex at (m, top), eaves at y = bottom.
vec4 gable(vec4 o, vec2 p, float m, float top, float bottom, float w, vec3 col) {
  float t = clamp((p.y - top) / (bottom - top), 0.0, 1.0);
  float sag = 0.030 * sin(t * 3.1416);
  float d = max(abs(p.x - m) - w * t + sag, max(top - p.y, p.y - bottom));
  float rows = (p.y - top) / 0.052;
  float tile = fract((p.x - m) / 0.075 + 0.5 * mod(floor(rows), 2.0));
  vec3 c = col * (0.66 + 0.40 * (p.x - m) / w + 0.28 * (hash(vec2(floor((p.x - m) / 0.075 + 0.5 * mod(floor(rows), 2.0)), floor(rows))) - 0.5));
  c *= 0.70 + 0.42 * fract(rows);
  c *= 1.0 - 0.25 * smoothstep(0.40, 0.5, abs(tile - 0.5));
  c += vec3(0.30, 0.36, 0.48) * smoothstep(0.030, 0.0, abs(abs(p.x - m) - w * t + sag + 0.012)) * step(m, p.x) * 0.55;
  return over(o, c, cov(d));
}

// A window that comes on once uLit passes at. warm: its colour.
vec4 window(vec4 o, vec2 p, vec2 m, vec2 h, float at, vec3 warm) {
  float d = box(p - m, h, 0.012);
  float on = smoothstep(at - 0.02, at + 0.02, uLit);
  o = over(o, vec3(0.055, 0.050, 0.075), cov(d - 0.016));
  vec3 dark = mix(vec3(0.050, 0.070, 0.130), vec3(0.190, 0.240, 0.370), smoothstep(h.y, -h.y, p.y - m.y + (p.x - m.x) * 0.6));
  vec3 lit = mix(warm * 0.80, vec3(1.0, 0.95, 0.76), smoothstep(h.y * 1.4, 0.0, length(p - m)));
  vec3 c = mix(dark, lit, on);
  c *= 1.0 - 0.55 * smoothstep(0.012, 0.005, min(abs(p.x - m.x), abs(p.y - m.y)));
  o = over(o, c, cov(d));
  return over(o, warm, on * 0.50 * exp(-max(d, 0.0) * 11.0) * step(0.0, d));
}

vec4 door(vec4 o, vec2 p, vec2 foot, vec2 size, vec3 col) {
  vec2 q = p - foot + vec2(0.0, size.y);
  float d = q.y < 0.0 ? length(q * vec2(1.0, 1.1)) - size.x : max(abs(q.x) - size.x, q.y - size.y);
  o = over(o, vec3(0.05, 0.045, 0.06), cov(d - 0.022));
  vec3 c = col * (0.70 + 0.35 * step(0.5, fract(q.x / 0.045)) * 0.4 + 0.3 * noise(p * vec2(30.0, 6.0)));
  o = over(o, c, cov(d));
  return over(o, vec3(1.0, 0.82, 0.45), cov(length(q - vec2(size.x * 0.55, size.y * 0.35)) - 0.014));
}

// Warm light lying on the ground in front of a lit place.
vec4 spill(vec4 o, vec2 p, vec2 at, vec3 col, float on) {
  return over(o, col, 0.55 * on * exp(-length((p - at) * vec2(1.6, 4.6))));
}

const vec3 WARM = vec3(1.0, 0.64, 0.24);

vec4 lake(vec4 o, vec2 p) {
  // A small frozen lake with the lantern on it, and the fisher's hut behind.
  o = shadow(o, p, vec2(0.52, 0.18), vec2(0.36, 0.10));
  o = wall(o, p, vec4(0.28, -0.20, 0.74, 0.16), vec3(0.42, 0.30, 0.26), 0.0);
  o = gable(o, p, 0.51, -0.58, -0.14, 0.36, vec3(0.62, 0.72, 0.88));
  o = window(o, p, vec2(0.41, -0.02), vec2(0.060, 0.065), 0.05, WARM);
  o = door(o, p, vec2(0.60, 0.16), vec2(0.065, 0.17), vec3(0.34, 0.20, 0.15));
  vec2 q = (p - vec2(-0.10, 0.42)) / vec2(0.92, 0.36);
  float a = atan(q.y, q.x);
  float rim = length(q) - 0.97 - 0.09 * (noise(vec2(cos(a), sin(a)) * 2.1 + 3.0) - 0.5);
  o = over(o, vec3(0.80, 0.88, 0.98) * (0.72 + 0.35 * noise(p * 20.0)), smoothstep(0.13, 0.04, rim));
  vec3 ice = mix(vec3(0.090, 0.260, 0.370), vec3(0.200, 0.470, 0.560), fbm(p * vec2(3.0, 7.0)));
  ice += vec3(0.10, 0.75, 0.50) * smoothstep(0.46, 0.75, fbm(vec2(p.x * 2.4 + 5.0, p.y * 9.0))) * (0.25 + 0.55 * uLit); // aurora in the ice
  float cr = abs(noise(p * vec2(4.0, 9.0) + 9.0) - 0.5);
  ice += vec3(0.55, 0.75, 0.85) * smoothstep(0.028, 0.0, cr) * 0.6;
  o = over(o, ice, smoothstep(px * 2.0, -px * 2.0, rim * 0.4));
  // The lantern and the flag.
  vec2 l = p - vec2(-0.40, 0.40);
  float on = smoothstep(0.02, 0.10, uLit);
  o = over(o, WARM, (0.20 + 0.60 * on) * exp(-length(l * vec2(1.0, 1.5)) * 6.5));
  o = over(o, vec3(0.55, 0.38, 0.20), cov(box(l - vec2(0.0, 0.085), vec2(0.075, 0.016), 0.01)));
  o = over(o, mix(vec3(0.45, 0.30, 0.20), vec3(1.0, 0.86, 0.50), 0.3 + 0.7 * on), cov(box(l, vec2(0.050, 0.075), 0.03)));
  o = over(o, vec3(0.55, 0.38, 0.20), cov(box(l + vec2(0.0, 0.090), vec2(0.040, 0.018), 0.01)));
  vec2 f = p - vec2(0.24, 0.42);
  o = over(o, vec3(0.86, 0.78, 0.62), cov(box(f + vec2(0.0, 0.10), vec2(0.011, 0.20), 0.005)));
  o = over(o, mix(vec3(0.16, 0.60, 0.28), vec3(0.50, 0.96, 0.52), 0.5 + 0.5 * cos(f.x * 24.0)), cov(max(abs(f.y + 0.225 + 0.012 * sin(f.x * 24.0)) - 0.068, max(-f.x, f.x - 0.20 + abs(f.y + 0.225) * 0.5))));
  return o;
}

vec4 potions(vec4 o, vec2 p) {
  vec3 green = vec3(0.42, 0.95, 0.45);
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.80, 0.16));
  o = wall(o, p, vec4(0.24, -0.86, 0.38, -0.30), vec3(0.42, 0.36, 0.42), 1.0); // chimney
  o = wall(o, p, vec4(-0.50, 0.00, 0.50, 0.80), vec3(0.62, 0.54, 0.56), 0.0);
  // The upper floor hangs over.
  o = wall(o, p, vec4(-0.58, -0.34, 0.58, 0.20), vec3(0.74, 0.62, 0.56), 0.0);
  float beam = min(min(abs(p.y + 0.31), abs(p.y - 0.18)), min(abs(abs(p.x) - 0.555), abs(abs(p.x) - 0.24)));
  beam = min(beam, abs(abs(p.x) - 0.40 - (p.y + 0.06) * 0.42));
  o = over(o, vec3(0.180, 0.115, 0.110), cov(max(beam - 0.022, box(p - vec2(0.0, -0.07), vec2(0.58, 0.27), 0.0))));
  o = gable(o, p, 0.0, -1.00, -0.28, 0.74, vec3(0.40, 0.30, 0.56));
  float ring = length(p - vec2(0.0, -0.52)) - 0.105;
  float on = smoothstep(0.03, 0.09, uLit);
  o = over(o, vec3(0.12, 0.08, 0.12), cov(ring - 0.022));
  o = over(o, mix(vec3(0.11, 0.18, 0.20), mix(green, vec3(0.95, 1.0, 0.75), smoothstep(0.1, 0.0, length(p - vec2(0.0, -0.52)))), on), cov(ring));
  o = over(o, green, on * 0.50 * exp(-max(ring, 0.0) * 10.0) * step(0.0, ring));
  o = window(o, p, vec2(0.0, -0.06), vec2(0.105, 0.095), 0.30, WARM);
  o = window(o, p, vec2(-0.40, -0.06), vec2(0.062, 0.085), 0.55, green);
  o = window(o, p, vec2(0.40, -0.06), vec2(0.062, 0.085), 0.75, vec3(0.80, 0.45, 1.0));
  o = window(o, p, vec2(0.23, 0.48), vec2(0.165, 0.130), 0.16, WARM);
  // Bottles in the shop window.
  for (int i = 0; i < 3; i++) {
    vec2 b = p - vec2(0.125 + 0.105 * float(i), 0.555);
    float d = min(length(b) - 0.040, box(b + vec2(0.0, 0.055), vec2(0.012, 0.030), 0.004));
    o = over(o, i == 0 ? green : (i == 1 ? vec3(0.35, 0.70, 1.0) : vec3(1.0, 0.45, 0.65)), cov(d) * 0.95);
  }
  o = door(o, p, vec2(-0.24, 0.80), vec2(0.105, 0.29), vec3(0.24, 0.42, 0.30));
  // The flask sign.
  o = over(o, vec3(0.24, 0.20, 0.24), cov(box(p - vec2(-0.66, 0.10), vec2(0.13, 0.012), 0.004)));
  vec2 s = p - vec2(-0.72, 0.30);
  float flask = min(length(s) - 0.095, box(s + vec2(0.0, 0.12), vec2(0.030, 0.050), 0.008));
  o = over(o, green, (0.15 + 0.45 * on) * exp(-max(flask, 0.0) * 13.0));
  o = over(o, mix(vec3(0.62, 0.80, 0.80), mix(vec3(0.16, 0.45, 0.25), green, 0.35 + 0.65 * on), step(-0.02, s.y)), cov(flask));
  return spill(o, p, vec2(0.10, 0.86), WARM, smoothstep(0.1, 0.4, uLit));
}

vec4 oneTower(vec4 o, vec2 p, float x, float top, float w, vec3 col, float s) {
  o = wall(o, p, vec4(x - w, top, x + w, 0.80), col, 1.0);
  float floors = floor((0.80 - top) / 0.215);
  for (int j = 0; j < 7; j++) {
    if (float(j) >= floors) break;
    for (int i = 0; i < 2; i++) {
      vec2 m = vec2(x + (float(i) - 0.5) * w * 0.92, top + 0.125 + 0.215 * float(j));
      o = window(o, p, m, vec2(0.040, 0.056), 0.04 + 0.92 * hash(vec2(float(j) + s, float(i) + 2.0)), WARM);
    }
  }
  float rim = box(p - vec2(x, top - 0.015), vec2(w + 0.035, 0.032), 0.01);
  o = over(o, col * (0.95 + 0.5 * (p.x - x) / w), cov(rim));
  float merlon = max(abs(fract((p.x - x) / 0.092) - 0.5) * 0.092 - 0.026, box(p - vec2(x, top - 0.075), vec2(w + 0.030, 0.036), 0.0));
  return over(o, col * 0.86, cov(merlon));
}

vec4 towers(vec4 o, vec2 p) {
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.90, 0.15));
  o = oneTower(o, p, 0.06, -0.86, 0.200, vec3(0.42, 0.50, 0.76), 3.0);
  o = oneTower(o, p, -0.42, -0.30, 0.200, vec3(0.74, 0.46, 0.46), 8.0);
  o = oneTower(o, p, 0.52, -0.06, 0.190, vec3(0.78, 0.62, 0.44), 14.0);
  float pole = box(p - vec2(0.06, -1.03), vec2(0.010, 0.12), 0.004);
  o = over(o, vec3(0.75, 0.72, 0.74), cov(pole));
  vec2 f = p - vec2(0.07, -1.09);
  o = over(o, vec3(0.98, 0.74, 0.34), cov(max(abs(f.y) - 0.055 * (1.0 - f.x / 0.20), max(-f.x, f.x - 0.20))));
  return spill(o, p, vec2(0.05, 0.86), WARM, smoothstep(0.2, 0.7, uLit));
}

vec4 forge(vec4 o, vec2 p) {
  float on = 0.30 + 0.70 * smoothstep(0.0, 0.25, uLit); // the fire never goes out
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.92, 0.16));
  o = wall(o, p, vec4(0.26, -1.00, 0.54, 0.00), vec3(0.46, 0.40, 0.44), 1.0);
  o = over(o, vec3(0.62, 0.54, 0.56), cov(box(p - vec2(0.40, -1.00), vec2(0.175, 0.035), 0.01)));
  o = wall(o, p, vec4(-0.62, -0.10, 0.66, 0.80), vec3(0.52, 0.45, 0.47), 1.0);
  o = gable(o, p, 0.02, -0.66, -0.04, 0.84, vec3(0.36, 0.30, 0.36));
  // The open arch, with the hearth inside.
  vec2 q = p - vec2(0.16, 0.36);
  float a = q.y < 0.0 ? length(q) - 0.30 : max(abs(q.x) - 0.30, q.y - 0.44);
  o = over(o, vec3(0.60, 0.50, 0.48) * (0.7 + 0.5 * hash(floor(vec2(atan(q.x, -q.y) * 4.0, 1.0)))), cov(a - 0.060));
  vec3 fire = mix(vec3(0.16, 0.05, 0.04), vec3(1.0, 0.42, 0.10), on * smoothstep(0.62, 0.05, length((p - vec2(0.16, 0.74)) * vec2(0.9, 1.0))));
  fire = mix(fire, vec3(1.0, 0.86, 0.45), on * smoothstep(0.24, 0.0, length((p - vec2(0.16, 0.76)) * vec2(0.75, 1.25))));
  o = over(o, fire, cov(a));
  o = over(o, vec3(1.0, 0.45, 0.14), on * 0.42 * exp(-max(a, 0.0) * 6.5) * step(0.0, a));
  o = window(o, p, vec2(-0.40, 0.28), vec2(0.085, 0.095), 0.35, WARM);
  o = window(o, p, vec2(0.02, -0.26), vec2(0.075, 0.075), 0.65, WARM);
  // An anvil on its block, black against the fire.
  vec2 n = p - vec2(0.12, 0.60);
  float an = min(box(n, vec2(0.110, 0.032), 0.01), max(abs(n.x) - 0.034 - 0.5 * abs(n.y - 0.055), abs(n.y - 0.055) - 0.045));
  an = min(an, max(abs(n.y + 0.012) - 0.020 * (1.0 - (-n.x - 0.10) / 0.11), max(n.x + 0.10, -n.x - 0.21)));
  an = min(an, box(n - vec2(0.0, 0.155), vec2(0.075, 0.060), 0.01));
  o = over(o, vec3(0.045, 0.030, 0.035), cov(an));
  return spill(o, p, vec2(0.16, 0.86), vec3(1.0, 0.50, 0.18), on);
}

vec4 twins(vec4 o, vec2 p) {
  // A stone gate at the water's edge: fire on one post, the moon in the pool.
  float on = 0.25 + 0.75 * smoothstep(0.0, 0.20, uLit);
  vec2 q = (p - vec2(0.0, 0.58)) / vec2(0.92, 0.30);
  float a = atan(q.y, q.x);
  float rim = length(q) - 0.96 - 0.10 * (noise(vec2(cos(a), sin(a)) * 2.4 + 9.0) - 0.5);
  o = over(o, vec3(0.34, 0.33, 0.40) * (0.65 + 0.7 * noise(p * 17.0)), smoothstep(0.13, 0.05, rim));
  vec3 w = mix(vec3(0.030, 0.090, 0.180), vec3(0.070, 0.200, 0.320), fbm(p * vec2(3.0, 13.0)));
  // The gate's reflection, then the moon's.
  float ry = 0.46 - (p.y - 0.46);
  float mirrorGate = min(box(vec2(abs(p.x) - 0.42, ry - 0.04), vec2(0.085, 0.42), 0.0), abs(length(vec2(p.x, (ry + 0.36) * 1.15)) - 0.42) - 0.085 + step(-0.36, ry) * 9.0);
  w = mix(w, vec3(0.075, 0.105, 0.175), 0.7 * smoothstep(0.03, -0.03, mirrorGate + 0.02 * sin(p.y * 90.0)));
  vec2 m = p - vec2(0.0, 0.62);
  w += vec3(0.62, 0.86, 1.0) * (0.35 + 0.65 * on) * (smoothstep(0.012, -0.012, length(m * vec2(1.0, 1.7) + vec2(0.012 * sin(p.y * 70.0), 0.0)) - 0.115) + 0.45 * exp(-length(m * vec2(1.0, 1.9)) * 7.0));
  o = over(o, w, smoothstep(px * 2.0, -px * 2.0, rim * 0.35));
  // Posts and arch.
  o = wall(o, p, vec4(-0.505, -0.36, -0.335, 0.50), vec3(0.60, 0.57, 0.64), 1.0);
  o = wall(o, p, vec4(0.335, -0.36, 0.505, 0.50), vec3(0.60, 0.57, 0.64), 1.0);
  vec2 r = vec2(p.x, (p.y + 0.36) * 1.15);
  float arch = max(abs(length(r) - 0.42) - 0.088, p.y + 0.36);
  float st = floor((atan(r.x, -r.y) / 3.1416 + 0.5) * 11.0);
  float jt = abs(fract((atan(r.x, -r.y) / 3.1416 + 0.5) * 11.0) - 0.5);
  o = over(o, vec3(0.62, 0.59, 0.67) * (0.62 + 0.30 * hash(vec2(st, 4.0)) + 0.25 * p.x) * (1.0 - 0.45 * smoothstep(0.42, 0.49, jt)), cov(arch));
  // Ivy.
  float ivy = smoothstep(0.52, 0.66, fbm(p * 7.0 + 3.0)) * step(0.0, -min(arch, box(vec2(p.x + 0.42, p.y - 0.07), vec2(0.085, 0.43), 0.0)));
  o = over(o, mix(vec3(0.05, 0.14, 0.10), vec3(0.20, 0.38, 0.22), noise(p * 34.0)), ivy * 0.9);
  // The fire spirit under the arch.
  vec2 f = p - vec2(0.0, -0.10);
  o = over(o, vec3(1.0, 0.50, 0.16), on * 0.70 * exp(-length(f) * 4.6));
  float y = (0.17 - f.y) / 0.42;
  float fw = 0.135 * sqrt(clamp(y * 5.0, 0.0, 1.0)) * pow(clamp(1.0 - y, 0.0, 1.0), 0.72) * 1.28;
  float d = max(abs(f.x + 0.025 * sin(f.y * 16.0)) - fw, max(-y, y - 1.0) * 0.4);
  o = over(o, mix(vec3(0.95, 0.30, 0.08), vec3(1.0, 0.90, 0.55), smoothstep(-0.01, -0.09, d)), cov(d) * (0.45 + 0.55 * on));
  return o;
}

vec4 clock(vec4 o, vec2 p) {
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.62, 0.15));
  o = wall(o, p, vec4(-0.56, 0.34, 0.56, 0.80), vec3(0.62, 0.50, 0.46), 1.0);
  o = gable(o, p, 0.0, 0.02, 0.38, 0.70, vec3(0.36, 0.27, 0.34));
  o = wall(o, p, vec4(-0.28, -0.62, 0.28, 0.80), vec3(0.76, 0.62, 0.52), 1.0);
  o = gable(o, p, 0.0, -1.10, -0.60, 0.38, vec3(0.32, 0.36, 0.56));
  o = over(o, vec3(0.90, 0.74, 0.42), cov(box(p - vec2(0.0, -0.595), vec2(0.335, 0.024), 0.008)));
  float on = smoothstep(0.02, 0.08, uLit);
  vec2 f = p - vec2(0.0, -0.31);
  float r = length(f);
  o = over(o, vec3(1.0, 0.80, 0.44), on * 0.55 * exp(-max(r - 0.21, 0.0) * 8.0));
  o = over(o, vec3(0.90, 0.72, 0.38), cov(r - 0.225));
  o = over(o, mix(vec3(0.42, 0.44, 0.54), vec3(1.0, 0.93, 0.74), 0.15 + 0.85 * on), cov(r - 0.190));
  float a = atan(f.x, -f.y) / 6.2832 * 12.0;
  o = over(o, vec3(0.16, 0.11, 0.14), cov(max(abs(fract(a + 0.5) - 0.5) * r * 0.5236 - 0.010, abs(r - 0.160) - 0.017)));
  float hand = min(max(abs(f.x) - 0.011, max(f.y, -f.y - 0.150)), max(abs(dot(f, vec2(0.5, 0.866))) - 0.014, max(-dot(f, vec2(0.866, -0.5)), dot(f, vec2(0.866, -0.5)) - 0.095)));
  o = over(o, vec3(0.16, 0.10, 0.14), cov(min(hand, r - 0.020)));
  o = window(o, p, vec2(0.0, 0.14), vec2(0.070, 0.105), 0.22, WARM);
  o = window(o, p, vec2(-0.42, 0.57), vec2(0.065, 0.085), 0.45, WARM);
  o = window(o, p, vec2(0.42, 0.57), vec2(0.065, 0.085), 0.70, WARM);
  o = door(o, p, vec2(0.0, 0.80), vec2(0.105, 0.26), vec3(0.46, 0.22, 0.18));
  return spill(o, p, vec2(0.0, 0.86), WARM, smoothstep(0.1, 0.5, uLit));
}

vec4 dome(vec4 o, vec2 p) {
  vec3 blue = vec3(0.55, 0.78, 1.0);
  float on = smoothstep(0.02, 0.10, uLit);
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.84, 0.15));
  // The telescope looks out of the slit.
  vec2 t = p - vec2(0.10, -0.42);
  t = vec2(dot(t, vec2(0.56, -0.83)), dot(t, vec2(0.83, 0.56)));
  float tube = max(abs(t.y) - 0.062 - 0.030 * step(0.42, t.x), max(-t.x, t.x - 0.60));
  o = over(o, mix(vec3(0.90, 0.72, 0.40), vec3(0.34, 0.22, 0.14), smoothstep(-0.08, 0.09, t.y)), cov(tube));
  o = over(o, blue, on * 0.8 * exp(-length(t - vec2(0.62, 0.0)) * 9.0));
  o = wall(o, p, vec4(-0.52, -0.06, 0.52, 0.80), vec3(0.60, 0.60, 0.72), 1.0);
  vec2 q = p - vec2(0.0, -0.08);
  float d = max(length(q) - 0.56, q.y);
  float z = sqrt(max(0.0, 1.0 - dot(q, q) / 0.3136));
  float lit = clamp(dot(vec3(q / 0.56, z), normalize(vec3(0.55, -0.55, 0.62))), 0.0, 1.0);
  vec3 c = mix(vec3(0.130, 0.170, 0.290), vec3(0.560, 0.690, 0.840), lit);
  c *= 1.0 - 0.28 * smoothstep(0.020, 0.006, abs(fract(atan(q.x / max(z * 0.56, 0.05), 1.0) * 2.4) - 0.5) * 0.3);
  o = over(o, c, cov(d));
  vec2 s = vec2(dot(q, vec2(0.56, -0.83)), dot(q, vec2(0.83, 0.56)));
  o = over(o, mix(vec3(0.035, 0.050, 0.110), blue * 0.80, on * 0.75), cov(max(abs(s.y) - 0.085, max(d, -s.x + 0.06))));
  o = over(o, mix(vec3(0.90, 0.72, 0.40), vec3(0.40, 0.26, 0.16), smoothstep(-0.07, 0.07, t.y)), cov(max(tube, -t.x + 0.02)) * step(0.10, s.x));
  o = over(o, vec3(0.86, 0.72, 0.44), cov(box(p - vec2(0.0, -0.065), vec2(0.590, 0.030), 0.01)));
  o = window(o, p, vec2(-0.32, 0.26), vec2(0.068, 0.110), 0.18, WARM);
  o = window(o, p, vec2(0.32, 0.26), vec2(0.068, 0.110), 0.42, WARM);
  o = window(o, p, vec2(0.0, 0.16), vec2(0.068, 0.075), 0.68, blue);
  o = door(o, p, vec2(0.0, 0.80), vec2(0.105, 0.27), vec3(0.24, 0.30, 0.50));
  return spill(o, p, vec2(0.0, 0.86), WARM, smoothstep(0.1, 0.5, uLit));
}

vec4 post(vec4 o, vec2 p) {
  float on = smoothstep(0.02, 0.08, uLit);
  o = shadow(o, p, vec2(0.05, 0.80), vec2(0.88, 0.16));
  o = wall(o, p, vec4(-0.44, -0.74, -0.30, -0.20), vec3(0.50, 0.38, 0.40), 1.0);
  o = wall(o, p, vec4(-0.60, -0.02, 0.60, 0.80), vec3(0.78, 0.66, 0.56), 0.0);
  o = gable(o, p, 0.0, -0.72, 0.04, 0.78, vec3(0.62, 0.28, 0.27));
  o = window(o, p, vec2(0.0, -0.24), vec2(0.080, 0.080), 0.60, WARM);
  o = window(o, p, vec2(-0.38, 0.42), vec2(0.100, 0.120), 0.14, WARM);
  o = window(o, p, vec2(0.38, 0.42), vec2(0.100, 0.120), 0.36, WARM);
  o = door(o, p, vec2(0.0, 0.80), vec2(0.115, 0.29), vec3(0.62, 0.22, 0.20));
  // The sign: a letter closed with red wax.
  vec2 s = p - vec2(0.0, 0.135);
  float card = box(s, vec2(0.205, 0.125), 0.012);
  o = over(o, vec3(1.0, 0.80, 0.50), (0.12 + 0.35 * on) * exp(-max(card, 0.0) * 14.0));
  o = over(o, vec3(0.95, 0.90, 0.80) * (0.62 + 0.38 * on), cov(card));
  float flap = abs(s.y + 0.125 - (0.205 - abs(s.x)) * 0.72);
  o = over(o, vec3(0.45, 0.36, 0.32), cov(max(flap - 0.008, card)));
  o = over(o, vec3(0.80, 0.13, 0.13), cov(length(s - vec2(0.0, 0.018)) - 0.048));
  o = over(o, vec3(1.0, 0.45, 0.40), cov(length(s - vec2(-0.012, 0.006)) - 0.014));
  // A letter box by the door.
  vec2 b = p - vec2(0.74, 0.62);
  o = over(o, vec3(0.24, 0.18, 0.18), cov(box(b - vec2(0.0, 0.12), vec2(0.018, 0.10), 0.0)));
  o = over(o, vec3(0.78, 0.20, 0.18) * (0.75 + 1.4 * b.x), cov(max(box(b, vec2(0.085, 0.080), 0.03), -9.0)));
  o = over(o, vec3(0.10, 0.05, 0.06), cov(box(b + vec2(0.0, 0.020), vec2(0.052, 0.010), 0.004)));
  return spill(o, p, vec2(0.0, 0.86), WARM, smoothstep(0.1, 0.5, uLit));
}

void main() {
  vec2 p = FlutterFragCoord().xy / uScale;
  vec4 o = vec4(0.0);
  if (uKind < 0.5) {
    o = lake(o, p);
  } else if (uKind < 1.5) {
    o = potions(o, p);
  } else if (uKind < 2.5) {
    o = towers(o, p);
  } else if (uKind < 3.5) {
    o = forge(o, p);
  } else if (uKind < 4.5) {
    o = twins(o, p);
  } else if (uKind < 5.5) {
    o = clock(o, p);
  } else if (uKind < 6.5) {
    o = dome(o, p);
  } else {
    o = post(o, p);
  }
  fragColor = clamp(o, 0.0, 1.0);
}
