#version 460 core
#include <flutter/runtime_effect.glsl>

// Towers, the still part (lib/ui/features/play/town_scene.dart): the edge of town in the blue
// hour, with cobbled streets round n x n building lots. Painted once into an image.

precision highp float;

uniform vec2 uSize;
uniform float uHorizon;
uniform vec4 uBoard; // left, top, right, bottom of the lots
uniform float uCell;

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

vec3 sky(vec2 p, float u) {
  float y = clamp(p.y / uHorizon, 0.0, 1.0);
  vec3 c = mix(vec3(0.035, 0.050, 0.150), vec3(0.150, 0.170, 0.390), smoothstep(0.0, 0.62, y));
  c = mix(c, vec3(0.620, 0.330, 0.420), smoothstep(0.50, 0.90, y) * 0.85);
  c = mix(c, vec3(0.980, 0.590, 0.330), smoothstep(0.78, 1.05, y) * 0.80);
  // Long clouds lit from below.
  vec2 q = vec2(p.x / (150.0 * u), p.y / (19.0 * u));
  float n = fbm(q + 3.0);
  float under = fbm(q + vec2(0.0, 0.35) + 3.0);
  float m = smoothstep(0.47, 0.72, n);
  vec3 cl = mix(vec3(0.150, 0.140, 0.300), vec3(0.980, 0.520, 0.420), clamp((n - under) * 2.6 + 0.30 + 0.35 * y, 0.0, 1.0));
  c = mix(c, cl, m * (0.35 + 0.45 * y));
  // First stars.
  vec2 g = p / (21.0 * u);
  vec2 id = floor(g);
  vec2 off = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.7 + 0.15;
  float d = length(fract(g) - off) * 21.0 * u;
  c += vec3(0.9, 0.93, 1.0) * step(0.70, hash(id + 5.0)) * smoothstep(1.3 * u, 0.2 * u, d) * (1.0 - smoothstep(0.1, 0.6, y)) * (1.0 - m);
  return c;
}

// A row of far roofs: gables, a few chimneys and one church tower.
float roofs(vec2 p, float u, float w, float s, float tall) {
  float x = p.x / (w * u);
  float i = floor(x);
  float f = fract(x) - 0.5;
  float h = tall * (0.55 + 0.45 * hash(vec2(i, s)));
  float gable = h + (0.5 - abs(f)) * w * (0.55 + 0.35 * hash(vec2(i, s + 3.0)));
  float chim = step(abs(f - 0.22), 0.055) * (h + w * 0.52);
  float spire = step(0.93, hash(vec2(i, s + 7.0))) * step(abs(f), 0.20) * (h + w * 0.9 + (0.20 - abs(f)) * w * 3.6);
  return max(max(gable, chim), spire) * u;
}

vec3 cobble(vec2 p, float u) {
  vec2 g = p / (5.6 * u);
  g += 0.55 * vec2(noise(p / (13.0 * u)), noise(p / (13.0 * u) + 31.0)); // laid by hand
  g.x += 0.5 * mod(floor(g.y), 2.0) + 0.6 * hash(vec2(floor(g.y), 6.0));
  vec2 id = floor(g);
  vec2 f = fract(g) - 0.5;
  float r = pow(pow(abs(f.x), 3.0) + pow(abs(f.y) * 1.1, 3.0), 0.333) - 0.37 - 0.07 * hash(id);
  float v = 0.42 + 0.38 * hash(id + 3.0) + 0.35 * (fbm(p / (40.0 * u)) - 0.5) - f.y * 0.35;
  vec3 c = mix(vec3(0.100, 0.100, 0.165), vec3(0.330, 0.310, 0.415), v);
  return mix(c, vec3(0.052, 0.050, 0.090), smoothstep(-0.05, 0.06, r));
}

vec3 meadow(vec2 p, float u) {
  float n = fbm(p / (34.0 * u));
  vec3 c = mix(vec3(0.060, 0.100, 0.130), vec3(0.130, 0.190, 0.170), n);
  vec2 t = p / vec2(9.0 * u, 6.0 * u) + 2.2 * vec2(noise(p / (16.0 * u) + 40.0), noise(p / (16.0 * u)));
  t.x += 0.5 * mod(floor(t.y), 2.0) + hash(vec2(floor(t.y), 2.0));
  vec2 f = fract(t) - vec2(0.5, 1.0);
  float fan = noise(vec2(f.x / (0.4 - 0.7 * f.y) * 6.0 + hash(floor(t)) * 40.0, 2.0));
  return c * (0.82 + 0.40 * fan * smoothstep(0.0, -0.7, f.y));
}

// A round tree from above and in front; returns how much of it covers the pixel in a.
vec4 tree(vec2 p, vec2 at, float r, float u) {
  vec2 q = p - at;
  float ang = atan(q.y, q.x);
  float d = length(q) - r * (0.90 + 0.14 * noise(vec2(cos(ang), sin(ang)) * 2.6 + at.x));
  float leaf = fbm(p / (3.4 * u) + at.y);
  float lit = clamp(0.52 - (q.x * 0.35 + q.y * 0.85) / r * 0.62, 0.0, 1.0);
  vec3 c = mix(vec3(0.030, 0.075, 0.085), vec3(0.200, 0.330, 0.220), lit * 0.75 + (leaf - 0.5) * 0.9);
  c += vec3(0.55, 0.26, 0.14) * smoothstep(0.55, 1.0, lit) * smoothstep(0.45, 0.7, leaf) * 0.42;
  return vec4(c, smoothstep(0.8, -0.8, d + (leaf - 0.5) * 5.0 * u));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  vec3 c;
  if (p.y < uHorizon) {
    c = sky(p, u);
    float up = uHorizon - p.y;
    float hill = (20.0 + 22.0 * noise(vec2(p.x / (90.0 * u), 2.0)) + 6.0 * noise(vec2(p.x / (17.0 * u), 5.0))) * u;
    c = mix(c, vec3(0.255, 0.195, 0.360), smoothstep(-0.8, 0.8, hill - up));
    float r1 = roofs(p, u, 21.0, 3.0, 12.0);
    c = mix(c, vec3(0.150, 0.125, 0.255), smoothstep(-0.8, 0.8, r1 - up));
    float r2 = roofs(p + vec2(9.0 * u, 0.0), u, 29.0, 11.0, 7.0);
    c = mix(c, vec3(0.082, 0.078, 0.165), smoothstep(-0.8, 0.8, r2 - up));
    // A light here and there.
    vec2 g = vec2(p.x + 9.0 * u, up) / vec2(9.6 * u, 8.0 * u);
    vec2 f = abs(fract(g) - 0.5);
    float on = step(0.66, hash(floor(g) + 4.0)) * step(up, r2 - 5.0 * u) * step(2.0 * u, up);
    c = mix(c, vec3(1.0, 0.74, 0.36), on * step(f.x, 0.14) * step(f.y, 0.20));
  } else {
    vec2 mid = (uBoard.xy + uBoard.zw) * 0.5;
    vec2 ext = (uBoard.zw - uBoard.xy) * 0.5;
    c = meadow(p, u);
    c *= mix(1.25, 0.72, smoothstep(uHorizon, uSize.y, p.y));
    c += vec3(0.42, 0.20, 0.14) * 0.30 * exp(-(p.y - uHorizon) / (26.0 * u));
    // Four roads leave town, wider as they come nearer.
    vec2 q = p - mid;
    float bend = 9.0 * u * sin(q.y / (55.0 * u));
    float road = abs(q.x - bend * smoothstep(ext.y, ext.y + 60.0 * u, abs(q.y))) - 15.0 * u;
    road = min(road, abs(q.y - 7.0 * u * sin(q.x / (40.0 * u))) - 13.0 * u);
    // The paved square under everything, out to the signs.
    float d = box(q, ext + 0.93 * uCell, 0.34 * uCell);
    float pave = min(d, road);
    c *= 1.0 - 0.45 * smoothstep(8.0 * u, 0.0, pave);
    vec3 st = cobble(p, u);
    st *= 0.82 + 0.35 * fbm(p / (60.0 * u) + 8.0);
    c = mix(c, st, smoothstep(0.8, -0.8, pave));
    float curb = abs(d + 1.8 * u) - 1.8 * u;
    c = mix(c, vec3(0.420, 0.395, 0.500) * (0.75 + 0.5 * noise(p / (5.0 * u))), smoothstep(0.8, -0.8, max(curb, -road - 3.0 * u)));
    // The lots: kerb, then trodden earth and grass.
    vec2 g = (p - uBoard.xy) / uCell;
    if (box(q, ext, 0.0) < 0.0) {
      vec2 id = floor(g);
      vec2 f = fract(g) - 0.5;
      float l = box(f, vec2(0.445), 0.10);
      float px = 0.8 / uCell;
      c *= 1.0 - 0.40 * smoothstep(0.05, 0.0, l);
      vec3 kerb = mix(vec3(0.200, 0.190, 0.275), vec3(0.480, 0.450, 0.545), smoothstep(0.4, -0.4, f.y)) * (0.8 + 0.4 * noise(p / (3.0 * u)));
      c = mix(c, kerb, smoothstep(px, -px, l));
      float n = fbm(p / (11.0 * u) + hash(id) * 20.0);
      vec3 earth = mix(vec3(0.130, 0.105, 0.125), vec3(0.265, 0.215, 0.220), n);
      vec3 lot = mix(earth, meadow(p, u) * 1.55, smoothstep(0.40, 0.62, fbm(p / (17.0 * u) + hash(id) * 9.0) + 0.35 * smoothstep(-0.25, 0.0, l)));
      lot *= 0.66 + 0.34 * smoothstep(-0.40, -0.10, f.y); // the kerb's shade
      c = mix(c, lot, smoothstep(px, -px, l + 0.045));
    }
    // Trees on the four corners of the square.
    for (int i = 0; i < 4; i++) {
      vec2 s = vec2(i < 2 ? -1.0 : 1.0, mod(float(i), 2.0) * 2.0 - 1.0);
      vec2 at = mid + s * (ext + 0.50 * uCell);
      c *= 1.0 - 0.55 * smoothstep(0.42, 0.10, length((p - at - vec2(0.06, 0.20) * uCell) / uCell * vec2(1.0, 1.5)));
      vec4 t = tree(p, at - vec2(0.0, 0.05 * uCell), 0.33 * uCell, u);
      c = mix(c, t.rgb, t.a);
    }
    // And a hedge row along the horizon.
    float hr = uHorizon + (3.5 + 5.0 * noise(vec2(p.x / (7.0 * u), 1.0))) * u;
    c = mix(c, vec3(0.045, 0.070, 0.110) * (0.7 + 0.8 * fbm(p / (3.0 * u))), smoothstep(0.8, -0.8, p.y - hr));
  }
  c *= 1.0 - 0.25 * smoothstep(0.55, 1.0, abs(p.x / uSize.x - 0.5) * 2.0);
  c += (hash(p + 0.5) - 0.5) / 200.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
