#version 460 core
#include <flutter/runtime_effect.glsl>

// Think different (lib/ui/features/play/letter_scene.dart), the writing desk seen from above by
// candlelight. Painted once.

precision highp float;

uniform vec2 uSize;
uniform vec2 uCandle;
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

float box(vec2 p, vec2 b, float r) {
  vec2 d = abs(p) - b + r;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = uUnit;
  // Boards along the height, each with its own grain and a knot here and there.
  float wide = 92.0 * u;
  float n = floor(p.x / wide);
  float f = fract(p.x / wide);
  vec2 g = vec2(p.x + n * 37.0, p.y + n * 410.0) / u;
  vec2 knot = vec2((hash(vec2(n, 4.0)) * 0.5 + 0.25) * 92.0, 120.0 + 420.0 * hash(vec2(n, 9.0)));
  vec2 kd = (vec2(f * 92.0, p.y / u) - knot) * vec2(1.0, 0.45);
  float pull = exp(-dot(kd, kd) / 260.0);
  float ring = fbm(vec2(g.x / 9.0 + 3.4 * pull, g.y / 210.0));
  vec3 c = mix(vec3(0.150, 0.075, 0.050), vec3(0.420, 0.235, 0.135), ring);
  c *= 0.78 + 0.36 * noise(vec2(g.x / 1.3, g.y / 70.0));
  c *= 0.90 + 0.18 * hash(vec2(n, 2.0));
  c = mix(c, vec3(0.085, 0.040, 0.030), 0.8 * smoothstep(7.0, 3.0, length(kd)));
  float seam = min(f, 1.0 - f) * wide;
  c *= 0.30 + 0.70 * smoothstep(0.0, 2.4 * u, seam);
  c += vec3(0.10, 0.06, 0.03) * smoothstep(1.6 * u, 0.0, abs(seam - 3.2 * u));

  // A leather blotter under the letters.
  vec2 mid = vec2(uSize.x * 0.5, uSize.y * 0.56);
  float bd = box(p - mid, vec2(uSize.x * 0.5 - 7.0 * u, uSize.y * 0.40), 16.0 * u);
  c *= 1.0 - 0.55 * smoothstep(12.0 * u, 0.0, bd) * step(0.0, bd);
  vec3 hide = vec3(0.070, 0.130, 0.120) * (0.70 + 0.65 * fbm(p / (3.2 * u))) * (0.85 + 0.3 * fbm(p / (60.0 * u)));
  float gold = smoothstep(0.9 * u, 0.2 * u, abs(bd + 8.0 * u)) + 0.6 * smoothstep(0.7 * u, 0.1 * u, abs(bd + 11.5 * u));
  hide = mix(hide, vec3(0.620, 0.450, 0.200), 0.75 * gold);
  hide += vec3(0.07, 0.09, 0.08) * smoothstep(2.0 * u, 0.0, abs(bd + 1.4 * u));
  c = mix(c, hide, smoothstep(0.7, -0.7, bd));

  // An ink bottle, and a quill beside it.
  vec2 ink = (p - vec2(uSize.x * 0.20, uSize.y * 0.79)) / u;
  c *= 1.0 - 0.55 * smoothstep(34.0, 20.0, length(ink - vec2(-5.0, 6.0)));
  float ib = box(ink, vec2(21.0), 6.0);
  vec3 bottle = mix(vec3(0.120, 0.190, 0.300), vec3(0.420, 0.580, 0.720), smoothstep(-9.0, 0.0, ib) * (0.35 + 0.65 * smoothstep(12.0, -16.0, ink.x + ink.y)));
  float neck = length(ink);
  bottle = mix(bottle, vec3(0.560, 0.420, 0.220) * (0.7 + 0.8 * smoothstep(8.0, -8.0, ink.x + ink.y)), smoothstep(13.0, 12.0, neck));
  bottle = mix(bottle, vec3(0.020, 0.024, 0.070) + 0.30 * smoothstep(3.0, 1.0, length(ink + vec2(3.0, 3.5))), smoothstep(9.6, 8.6, neck));
  c = mix(c, bottle, smoothstep(0.6, -0.6, ib));
  vec2 qa = vec2(uSize.x * 0.34, uSize.y * 0.86);
  vec2 qb = vec2(uSize.x * 0.90, uSize.y * 0.72);
  vec2 ax = normalize(qb - qa);
  float long1 = length(qb - qa);
  float t = dot(p - qa, ax) / long1;
  float bend = 16.0 * u * sin(clamp(t, 0.0, 1.0) * 3.14159);
  float s = dot(p - qa, vec2(-ax.y, ax.x)) + bend;
  float vane = smoothstep(0.22, 0.42, t) * (1.0 - smoothstep(0.80, 1.0, t));
  float broad = (15.0 * sqrt(vane) + 3.0 * noise(vec2(t * 46.0, sign(s)))* vane) * u * (s > 0.0 ? 1.0 : 0.72);
  float shaded = abs(s - 7.0 * u) - max(broad, 1.4 * u);
  c *= 1.0 - 0.45 * smoothstep(5.0 * u, -3.0 * u, shaded) * step(0.0, t) * step(t, 1.0);
  float barb = fract((t * long1 - abs(s) * 1.1) / (2.6 * u));
  vec3 plume = mix(vec3(0.780, 0.800, 0.860), vec3(0.990, 0.970, 0.930), 0.4 + 0.6 * barb) * (s > 0.0 ? 0.86 : 1.0);
  plume = mix(plume, vec3(0.360, 0.420, 0.560), 0.55 * smoothstep(0.72, 0.98, t));
  c = mix(c, plume, smoothstep(0.7, -0.7, abs(s) - broad) * step(0.20, t) * step(t, 1.0));
  c = mix(c, mix(vec3(0.160, 0.090, 0.050), vec3(0.930, 0.860, 0.700), smoothstep(0.05, 0.16, t)), smoothstep(0.7, -0.7, abs(s) - mix(0.5, 1.5, smoothstep(0.0, 0.14, t)) * u) * step(0.0, t) * step(t, 0.93));

  // Candlelight.
  float d = length((p - uCandle) / vec2(1.0, 1.15)) / u;
  vec3 light = vec3(1.00, 0.80, 0.52) * (0.52 + 1.35 * exp(-d / 230.0)) + vec3(0.02, 0.05, 0.14);
  c *= light;
  c += vec3(0.20, 0.10, 0.03) * exp(-d / 60.0);

  // The candle from above: a brass dish, wax and the flame's light in it.
  vec2 q = (p - uCandle) / u;
  float r = length(q);
  c *= 1.0 - 0.55 * smoothstep(40.0, 24.0, length(q - vec2(-6.0, 8.0)));
  float dish = 0.5 + 0.5 * dot(normalize(q + 0.001), vec2(-0.5, -0.8)) * sin((r - 19.0) * 0.6);
  c = mix(c, mix(vec3(0.300, 0.150, 0.050), vec3(1.0, 0.78, 0.38), dish), smoothstep(0.7, -0.7, r - 25.0));
  float wax = 13.0 + 1.6 * noise(vec2(atan(q.y, q.x) * 2.0, 3.0));
  c *= 1.0 - 0.5 * smoothstep(5.0, 0.0, r - wax) * step(wax, r) * step(r, 25.0);
  vec3 w = mix(vec3(1.0, 0.93, 0.70), vec3(0.93, 0.70, 0.44), smoothstep(2.0, wax, r));
  w *= 1.0 - 0.18 * smoothstep(1.4, 0.0, abs(r - wax + 3.0));
  c = mix(c, w, smoothstep(0.7, -0.7, r - wax));

  c *= 1.0 - 0.35 * smoothstep(0.55, 1.05, length((p / uSize - 0.5) * vec2(1.0, 1.1)) * 1.4);
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
