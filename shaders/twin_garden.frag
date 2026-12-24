#version 460 core
#include <flutter/runtime_effect.glsl>

// Twin Walkers, the still part (lib/ui/features/play/twin_scene.dart): a night garden. Above the
// shore a stone courtyard, below it the pond with a sunken courtyard of the same size.
// Painted once into an image.

precision highp float;

uniform vec2 uSize;
uniform float uHorizon; // where the sky ends
uniform float uShore;   // where the garden ends and the pond starts
uniform vec4 uUpper;    // left, top, right, bottom of the upper board
uniform vec4 uLower;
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

vec2 moonAt() {
  return vec2(uSize.x * 0.79, uHorizon * 0.46);
}

vec3 sky(vec2 p, float u) {
  float y = clamp(p.y / uHorizon, 0.0, 1.0);
  vec3 c = mix(vec3(0.022, 0.024, 0.075), vec3(0.120, 0.095, 0.245), pow(y, 1.3));
  c = mix(c, vec3(0.330, 0.200, 0.360), smoothstep(0.55, 1.0, y) * 0.75);
  // Stars, a few of them bigger.
  vec2 g = p / (13.0 * u);
  vec2 id = floor(g);
  float h = hash(id + 5.0);
  vec2 off = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.7 + 0.15;
  float d = length(fract(g) - off) * 13.0 * u;
  c += vec3(0.90, 0.93, 1.0) * step(0.74, h) * smoothstep(1.3 * u, 0.2 * u, d) * (0.35 + 0.65 * hash(id + 8.0)) * (1.0 - 0.8 * y);
  // Moon.
  vec2 m = (p - moonAt()) / u;
  float r = length(m);
  c += vec3(0.42, 0.50, 0.75) * exp(-r * 0.030) * 0.48;
  float disc = smoothstep(21.6, 20.6, r);
  float sea = fbm(m * 0.085 + 4.0);
  vec3 face = mix(vec3(0.72, 0.78, 0.92), vec3(1.0, 0.985, 0.93), smoothstep(0.36, 0.62, sea));
  face *= 1.0 - 0.22 * smoothstep(6.0, 21.0, length(m + vec2(5.0, 5.0)));
  c = mix(c, face, disc);
  // Thin clouds.
  float cl = fbm(vec2(p.x / (120.0 * u), p.y / (24.0 * u)) + 7.0);
  c = mix(c, vec3(0.34, 0.30, 0.50) + 0.25 * exp(-r * 0.02), smoothstep(0.52, 0.80, cl) * 0.50);
  return c;
}

float hill(float x, float u, float s, float tall) {
  float n = 0.62 * noise(vec2(x / (74.0 * u) + s, s)) + 0.28 * noise(vec2(x / (27.0 * u) + s, s + 4.0)) + 0.10 * noise(vec2(x / (9.0 * u), s + 9.0));
  return tall * u * n;
}

// Round tree tops in a row.
float trees(vec2 p, float u, float s, float size) {
  float d = 1e5;
  float w = size * u;
  float i0 = floor(p.x / w);
  for (int k = -1; k <= 1; k++) {
    float i = i0 + float(k);
    float r = w * (0.62 + 0.42 * hash(vec2(i, s)));
    vec2 q = p - vec2((i + 0.5 + 0.4 * (hash(vec2(i, s + 2.0)) - 0.5)) * w, uHorizon - r * 0.45);
    d = min(d, length(q * vec2(1.0, 0.92)) - r);
  }
  return d + (fbm(p / (5.0 * u) + s) - 0.5) * 7.0 * u;
}

vec3 grass(vec2 p, float u) {
  float n = fbm(p / (30.0 * u));
  vec3 c = mix(vec3(0.030, 0.070, 0.075), vec3(0.075, 0.140, 0.105), n);
  // Tufts: overlapping fans of short blades, darker at the root.
  vec2 t = p / vec2(13.0 * u, 8.0 * u) + 2.2 * vec2(noise(p / (18.0 * u) + 40.0), noise(p / (18.0 * u)));
  t.x += 0.5 * mod(floor(t.y), 2.0) + 0.35 * noise(vec2(floor(t.y) * 3.1, 4.0));
  vec2 tf = fract(t) - vec2(0.5, 1.0);
  float spread = tf.x / (0.35 - 0.75 * tf.y);
  float blade = noise(vec2(spread * 7.0 + hash(floor(t)) * 40.0, hash(floor(t)) * 9.0)) * (0.55 + 0.45 * smoothstep(0.0, -0.8, tf.y));
  c *= 0.72 + 0.62 * blade;
  c += vec3(0.08, 0.13, 0.17) * smoothstep(0.62, 0.9, blade) * 0.45;
  // Little flowers.
  vec2 g = p / (17.0 * u);
  vec2 id = floor(g);
  vec2 off = vec2(hash(id + 21.0), hash(id + 32.0)) * 0.7 + 0.15;
  float f = length(fract(g) - off) * 17.0 * u;
  float on = step(0.80, hash(id + 13.0));
  vec3 petal = mix(vec3(0.80, 0.74, 0.95), vec3(0.98, 0.78, 0.55), step(0.5, hash(id + 44.0)));
  c = mix(c, petal * 0.75, on * smoothstep(1.9 * u, 0.9 * u, f));
  return c;
}

// One courtyard: slabs with joints. Returns colour and height (for the light on the edges).
vec3 slabs(vec2 q, float seed, float px) {
  vec2 id = floor(q);
  vec2 f = fract(q) - 0.5;
  float h = hash(id + seed);
  float wob = (noise(q * 5.0 + seed) - 0.5) * 0.030;
  float d = box(f, vec2(0.468), 0.075) + wob;
  float in1 = smoothstep(px, -px, d);
  float grain = fbm(q * 4.5 + h * 20.0);
  float fine = fbm(q * 17.0 + seed);
  float v = 0.60 + 0.28 * h + 0.55 * (grain - 0.5) + 0.28 * (fine - 0.5);
  // Bevel: light from the upper right (the moon).
  float dx = box(f + vec2(0.02, -0.02), vec2(0.468), 0.075) - box(f - vec2(0.02, -0.02), vec2(0.468), 0.075);
  float edge = smoothstep(-0.085, -0.005, d);
  v += edge * dx * 7.0;
  // A chipped line across some slabs.
  float a = h * 6.28;
  float line = abs(dot(f, vec2(cos(a), sin(a))) + 0.10 * (noise(q * 4.0) - 0.5) - 0.08);
  v *= 1.0 - 0.45 * step(0.72, h) * smoothstep(0.022, 0.004, line) * in1;
  return vec3(max(v, 0.0), in1, grain);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  float px = 0.7 / uCell;
  vec3 c;

  if (p.y < uHorizon) {
    c = sky(p, u);
    float h1 = uHorizon - 14.0 * u - hill(p.x, u, 3.0, 52.0);
    c = mix(c, mix(vec3(0.150, 0.125, 0.270), vec3(0.090, 0.095, 0.205), clamp((p.y - h1) / (40.0 * u), 0.0, 1.0)), smoothstep(-0.8, 0.8, p.y - h1));
    float t1 = trees(p, u, 5.0, 21.0);
    float leaf = fbm(p / (3.2 * u));
    c = mix(c, mix(vec3(0.030, 0.050, 0.090), vec3(0.085, 0.120, 0.160), leaf * smoothstep(-16.0 * u, 0.0, t1)), smoothstep(0.8, -0.8, t1));
    float t2 = trees(p + vec2(40.0, -9.0 * u), u, 11.0, 14.0);
    c = mix(c, mix(vec3(0.016, 0.034, 0.055), vec3(0.055, 0.095, 0.105), leaf * smoothstep(-10.0 * u, 0.0, t2)), smoothstep(0.8, -0.8, t2));
  } else {
    float wave = 5.0 * u * (noise(vec2(p.x / (34.0 * u), 2.0)) - 0.5) + 2.5 * u * (noise(vec2(p.x / (11.0 * u), 8.0)) - 0.5);
    float s = p.y - uShore - wave; // below 0: garden
    // ---- The garden and its courtyard
    vec3 land = grass(p, u);
    land *= 0.70 + 0.40 * smoothstep(uHorizon, uShore, p.y);
    vec2 mid = (uUpper.xy + uUpper.zw) * 0.5;
    vec2 ext = (uUpper.zw - uUpper.xy) * 0.5;
    float d = box(p - mid, ext + 5.0 * u, 9.0 * u);
    land *= 1.0 - 0.60 * smoothstep(15.0 * u, 0.0, box(p - mid - vec2(0.0, 5.0 * u), ext + 5.0 * u, 9.0 * u));
    // Kerb.
    float kn = noise(p / (6.0 * u));
    vec3 kerb = mix(vec3(0.15, 0.14, 0.20), vec3(0.37, 0.35, 0.43), smoothstep(5.0 * u, -4.0 * u, d + (p.y - mid.y) / ext.y * 3.0 * u)) * (0.75 + 0.45 * kn);
    land = mix(land, kerb, smoothstep(0.8, -0.8, d));
    if (box(p - mid, ext, 0.0) < 0.0) {
      vec2 q = (p - uUpper.xy) / uCell;
      vec3 sl = slabs(q, 3.0, px);
      vec3 stone = mix(vec3(0.105, 0.090, 0.135), vec3(0.345, 0.305, 0.355), sl.x);
      vec3 moss = mix(vec3(0.020, 0.040, 0.035), vec3(0.085, 0.165, 0.080), fbm(p / (2.2 * u)));
      float creep = smoothstep(0.66, 0.80, sl.z) * 0.55;
      land = mix(moss, mix(stone, moss * 1.5, creep), sl.y);
    }
    // Reeds and wet stones along the shore.
    float wet = smoothstep(-16.0 * u, 0.0, s);
    land *= 1.0 - 0.55 * wet;
    // ---- The pond
    float deep = clamp((p.y - uShore) / (uSize.y - uShore), 0.0, 1.0);
    vec3 pond = mix(vec3(0.040, 0.105, 0.170), vec3(0.012, 0.030, 0.080), smoothstep(0.0, 0.9, deep));
    float rip = fbm(vec2(p.x / (30.0 * u), p.y / (8.0 * u)));
    pond += vec3(0.05, 0.10, 0.16) * smoothstep(0.50, 0.80, rip) * 0.8;
    // The moon lies in the water under itself.
    vec2 ref = vec2(moonAt().x, uLower.w + 62.0 * u);
    float jag = (fbm(vec2(p.y / (4.0 * u), 1.0)) - 0.5) * 26.0 * u;
    float col = exp(-abs(p.x + jag - ref.x) / (17.0 * u)) * exp(-abs(p.y - ref.y) / (56.0 * u));
    pond += vec3(0.62, 0.74, 0.95) * col * smoothstep(0.35, 0.62, noise(vec2(p.x / (22.0 * u), p.y / (2.6 * u)))) * 0.75;
    // Lily pads, away from the board.
    vec2 lm = (uLower.xy + uLower.zw) * 0.5;
    vec2 lh = (uLower.zw - uLower.xy) * 0.5;
    float ld = box(p - lm, lh + 5.0 * u, 9.0 * u);
    for (int i = 0; i < 9; i++) {
      float k = float(i);
      vec2 at = vec2(uSize.x * fract(0.11 + k * 0.618), mix(uShore + 26.0 * u, uSize.y - 20.0 * u, hash(vec2(k, 71.0))));
      float r = (8.0 + 8.0 * hash(vec2(k, 17.0))) * u;
      vec2 q = (p - at) * vec2(1.0, 1.5);
      float a = atan(q.y, q.x);
      float cutq = abs(mod(a + k * 1.7 + 3.1416, 6.2832) - 3.1416);
      float pad = max(length(q) - r, (0.24 - cutq) * r * 0.9);
      float away = step(r * 1.2, box(at - lm, lh + 5.0 * u, 9.0 * u));
      float vein = 0.85 + 0.15 * cos(a * 11.0);
      pond *= 1.0 - 0.45 * away * smoothstep(5.0 * u, 0.0, length(q - vec2(1.5, 5.0) * u) - r);
      pond = mix(pond, mix(vec3(0.045, 0.150, 0.120), vec3(0.130, 0.300, 0.190), clamp(length(q) / r, 0.0, 1.0)) * vein, away * smoothstep(0.8, -0.8, pad));
      // A flower on some.
      float pet = length(q + vec2(0.0, 2.0 * u)) - 4.2 * u * (0.75 + 0.25 * cos(a * 6.0));
      pond = mix(pond, mix(vec3(1.0, 0.92, 0.75), vec3(0.88, 0.62, 0.86), smoothstep(0.0, 3.6 * u, length(q + vec2(0.0, 2.0 * u)))), away * step(0.60, hash(vec2(k, 5.0))) * smoothstep(0.7, -0.7, pet));
    }
    // The sunken courtyard: a pale rim, slabs seen through the water.
    pond = mix(pond, pond * 0.45, smoothstep(17.0 * u, 0.0, ld));
    vec3 rim = mix(vec3(0.075, 0.190, 0.270), vec3(0.260, 0.460, 0.570), noise(p / (6.0 * u)));
    pond = mix(pond, rim, smoothstep(0.8, -0.8, ld));
    if (box(p - lm, lh, 0.0) < 0.0) {
      vec2 q = (p - uLower.xy) / uCell;
      vec2 bend = 0.020 * vec2(sin(q.y * 7.0 + q.x * 2.0), cos(q.x * 6.0 + q.y * 3.0));
      vec3 sl = slabs(q + bend, 29.0, px * 1.5);
      vec3 stone = mix(vec3(0.030, 0.085, 0.150), vec3(0.135, 0.300, 0.400), sl.x);
      pond = mix(vec3(0.010, 0.035, 0.070), stone, sl.y);
      pond += vec3(0.06, 0.13, 0.16) * smoothstep(0.55, 0.80, rip) * 0.6;
    }
    c = mix(land, pond, smoothstep(-0.8, 0.8, s));
    // Foam and light where water meets land.
    c += vec3(0.50, 0.66, 0.74) * exp(-abs(s - 1.6 * u) / (1.3 * u)) * (0.30 + 0.60 * noise(vec2(p.x / (7.0 * u), 4.0)));
    c += vec3(0.30, 0.45, 0.55) * exp(-abs(s - 7.0 * u) / (1.0 * u)) * smoothstep(0.45, 0.75, noise(vec2(p.x / (19.0 * u), 14.0))) * 0.5;
  }
  c *= 1.0 - 0.25 * smoothstep(0.55, 1.0, abs(p.x / uSize.x - 0.5) * 2.0);
  c += (hash(p + 0.5) - 0.5) / 200.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
