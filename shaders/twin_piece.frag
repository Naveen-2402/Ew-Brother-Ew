#version 460 core
#include <flutter/runtime_effect.glsl>

// The things on the boards in Twin Walkers (lib/ui/features/play/twin_scene.dart), one per draw:
// wall, pit, ring and spirit, each for the garden (fire) or the pond (moon). (0, 0) is the middle
// of the cell.

precision highp float;

uniform float uCell;  // px
uniform float uKind;  // 0 wall, 1 pit, 2 ring, 3 spirit
uniform float uSide;  // 0 garden, 1 pond
uniform float uSeed;
uniform float uTime;
uniform vec2 uLean;   // spirit: which way its tail blows
uniform float uPower; // ring: 0 to 1 while its spirit is on it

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

// Colours are premultiplied from the first layer on.
vec4 over(vec4 under, vec3 c, float a) {
  return vec4(mix(under.rgb, c, a), under.a + (1.0 - under.a) * a);
}

vec4 wall(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float w = (noise(p * 6.0 + uSeed * 31.0) - 0.5) * 0.035;
  o = over(o, vec3(0.0, 0.01, 0.03), 0.60 * smoothstep(0.12, -0.10, box(p - vec2(0.03, 0.10), vec2(0.45, 0.42), 0.12)));
  float body = box(p - vec2(0.0, 0.02), vec2(0.450, 0.455), 0.10) + w;
  vec2 tq = p - vec2(0.0, -0.105);
  float top = box(tq, vec2(0.450, 0.330), 0.10) + w;
  float grain = fbm(p * 7.0 + uSeed * 17.0);
  // Front: rough blocks. Top: worn and mossy.
  float course = abs(p.y - 0.335 - 0.012 * sin(p.x * 11.0 + uSeed * 9.0));
  float joint = abs(p.x - (hash(vec2(uSeed, 3.0)) - 0.5) * 0.4) + step(p.y, 0.335) * 9.0;
  vec3 front = mix(vec3(0.085, 0.075, 0.120), vec3(0.260, 0.225, 0.275), grain);
  front *= 1.0 - 0.55 * smoothstep(0.030, 0.006, min(course, joint));
  front *= 1.0 - 0.45 * smoothstep(0.24, 0.47, p.y);
  float hi = box(tq + vec2(0.016, 0.022), vec2(0.450, 0.330), 0.10) + w;
  vec3 face = mix(vec3(0.360, 0.330, 0.400), vec3(0.640, 0.600, 0.670), grain);
  face += vec3(0.35, 0.38, 0.50) * smoothstep(-0.05, 0.0, top) * smoothstep(-0.03, 0.01, hi);
  float moss = smoothstep(0.42, 0.62, fbm(p * 4.0 + uSeed * 41.0) + 0.18 * smoothstep(-0.12, 0.0, top));
  face = mix(face, mix(vec3(0.075, 0.170, 0.085), vec3(0.270, 0.440, 0.190), fbm(p * 19.0)), moss * 0.88);
  if (uSide > 0.5) {
    // Under water: the same block, blue and grown over with crystals.
    front = mix(vec3(0.018, 0.075, 0.135), vec3(0.075, 0.230, 0.320), grain) * (1.0 - 0.4 * smoothstep(0.24, 0.47, p.y));
    front *= 1.0 - 0.45 * smoothstep(0.030, 0.006, min(course, joint));
    face = mix(vec3(0.095, 0.270, 0.380), vec3(0.300, 0.580, 0.690), grain);
    face += vec3(0.30, 0.50, 0.58) * smoothstep(-0.05, 0.0, top) * smoothstep(-0.03, 0.01, hi);
    float net = smoothstep(0.13, 0.0, abs(noise(p * 5.0 + vec2(uSeed * 9.0, 0.0)) - 0.5));
    face += vec3(0.22, 0.42, 0.46) * net * 0.55;
  }
  o = over(o, front, smoothstep(px, -px, body));
  o = over(o, face, smoothstep(px, -px, top));
  if (uSide > 0.5) {
    for (int i = 0; i < 3; i++) {
      float k = float(i);
      vec2 at = vec2((hash(vec2(k, uSeed)) - 0.5) * 0.5, -0.04 - 0.10 * hash(vec2(uSeed, k + 4.0)));
      vec2 q = p - at;
      float lean = (hash(vec2(k + 7.0, uSeed)) - 0.5) * 0.7;
      q.x -= lean * (-q.y);
      float tall = 0.15 + 0.12 * hash(vec2(k + 2.0, uSeed));
      float g = max(abs(q.x) - 0.050 * clamp((tall + q.y) / (tall * 0.45), 0.0, 1.0), max(q.y, -q.y - tall));
      vec3 col = mix(vec3(0.32, 0.74, 0.90), vec3(0.88, 0.99, 1.0), step(q.x, 0.0) * 0.75 + 0.25 * smoothstep(0.0, -tall, q.y));
      o = over(o, col, 0.93 * smoothstep(px, -px, g));
    }
  }
  return o;
}

vec4 pit(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float ang = atan(p.y, p.x);
  float len = length(p);
  if (uSide < 0.5) {
    // The slab has fallen in: broken edge, roots, nothing below.
    float saw = 0.5 * noise(vec2(ang * 2.6 + uSeed * 9.0, 2.0)) + 0.5 * abs(fract(ang * 1.27 + uSeed) - 0.5);
    float r = 0.345 + 0.10 * (saw - 0.35);
    float d = len - r;
    o = over(o, vec3(0.02, 0.015, 0.03), 0.60 * smoothstep(0.10, 0.0, d));
    o = over(o, vec3(0.50, 0.42, 0.48), 0.75 * smoothstep(0.035, 0.0, abs(d - 0.012)) * (0.5 + 0.5 * smoothstep(-0.2, 0.4, p.y)));
    float wallIn = length(p - vec2(0.0, 0.11)) - r;
    vec3 dirt = mix(vec3(0.085, 0.055, 0.060), vec3(0.230, 0.150, 0.130), fbm(vec2(ang * 5.0, len * 9.0)));
    vec3 c = mix(vec3(0.004, 0.003, 0.010), dirt, smoothstep(-0.03, 0.09, wallIn));
    o = over(o, c, smoothstep(px, -px, d));
    // A thin red breath, so it never reads as a dark slab.
    o = over(o, vec3(0.95, 0.22, 0.16), 0.55 * smoothstep(0.020 + px, 0.0, abs(d)));
    return o;
  }
  // The pond: a whirlpool.
  float d = len - 0.40;
  float turn = ang + 1.9 * log(max(len, 0.02)) + uTime * 1.7;
  float arm = 0.5 + 0.5 * sin(turn * 3.0);
  vec3 c = mix(vec3(0.004, 0.012, 0.035), vec3(0.050, 0.210, 0.330), smoothstep(0.04, 0.42, len));
  c += vec3(0.42, 0.72, 0.82) * smoothstep(0.72, 1.0, arm) * smoothstep(0.06, 0.26, len) * smoothstep(0.42, 0.30, len) * 0.75;
  o = over(o, c, smoothstep(0.05, -0.05, d));
  o = over(o, vec3(0.95, 0.30, 0.34), 0.50 * smoothstep(0.018 + px, 0.0, abs(d)));
  return o;
}

vec4 ring(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float len = length(p);
  float ang = atan(p.y, p.x);
  float beat = 0.5 + 0.5 * sin(uTime * 2.1 + uSide * 1.6);
  float hot = clamp(uPower, 0.0, 1.0);
  vec3 deep = uSide < 0.5 ? vec3(0.95, 0.36, 0.09) : vec3(0.24, 0.58, 0.98);
  vec3 bright = uSide < 0.5 ? vec3(1.0, 0.80, 0.42) : vec3(0.80, 0.95, 1.0);
  o = over(o, deep * 0.60, (0.20 + 0.30 * hot) * smoothstep(0.42, 0.30, len));
  // Two bands with signs cut between them.
  float d1 = abs(len - 0.405) - 0.016;
  float d2 = abs(len - 0.275) - 0.009;
  o = over(o, vec3(0.02, 0.01, 0.03), 0.55 * smoothstep(0.105, 0.075, abs(len - 0.340)));
  float n = 12.0;
  float slot = ang / 6.2832 * n + uTime * (uSide < 0.5 ? 0.10 : -0.10);
  float id = floor(slot);
  vec2 g = vec2((fract(slot) - 0.5) * 2.0 * 3.1416 * 0.34 / n, len - 0.340);
  float sign1;
  if (uSide < 0.5) {
    sign1 = abs(g.x + g.y * 0.9 * (mod(id, 2.0) * 2.0 - 1.0)) - 0.011; // sparks
    sign1 = max(sign1, abs(g.y) - 0.034);
  } else {
    sign1 = max(length(g) - 0.030, 0.026 - length(g - vec2(0.016, 0.0))); // crescents
  }
  float a1 = max(smoothstep(px, -px, d1), 0.85 * smoothstep(px, -px, d2));
  a1 = max(a1, 0.95 * smoothstep(px, -px, sign1));
  vec3 col = mix(deep, bright, 0.35 + 0.30 * beat + 0.35 * hot);
  o = over(o, deep, (0.30 + 0.20 * beat + 0.35 * hot) * exp(-abs(len - 0.340) * 13.0) * smoothstep(0.60, 0.45, len));
  o = over(o, col, a1);
  return o;
}

vec4 fire(vec2 p, float px) {
  vec4 o = vec4(0.0);
  vec2 s = (p - vec2(0.0, 0.31)) * vec2(1.0, 2.8);
  o = over(o, vec3(0.03, 0.01, 0.02), 0.50 * smoothstep(0.30, 0.10, length(s)));
  // Higher parts lag behind and lick.
  float up = clamp(0.30 - p.y, 0.0, 1.0);
  vec2 q = p;
  q.x -= uLean.x * up * up * 1.15;
  q.y -= uLean.y * up * 0.22;
  q.x += (noise(vec2(q.x * 3.0, q.y * 5.0 + uTime * 3.6)) - 0.5) * 0.30 * up;
  float y = (0.30 - q.y) / 0.74; // 0 at the foot, 1 at the tip
  float wide = 0.265 * sqrt(clamp(y * 5.0, 0.0, 1.0)) * pow(clamp(1.0 - y, 0.0, 1.0), 0.72) * 1.28;
  float d = abs(q.x) - wide;
  d = max(d, -y * 0.4);
  float out1 = smoothstep(0.055, -0.045, d) * step(0.0, y) * step(y, 1.0);
  o = over(o, vec3(1.0, 0.42, 0.10), 0.42 * exp(-length((p - vec2(0.0, 0.06)) * vec2(1.0, 0.85)) * 5.4));
  vec3 c = mix(vec3(0.93, 0.20, 0.06), vec3(1.0, 0.56, 0.12), smoothstep(0.02, -0.10, d));
  c = mix(c, vec3(1.0, 0.85, 0.36), smoothstep(-0.07, -0.17, d + y * 0.10));
  c = mix(c, vec3(1.0, 0.975, 0.80), smoothstep(-0.12, -0.24, d + y * 0.17));
  o = over(o, c, out1);
  // Eyes that look where it goes, and blink.
  float blink = step(0.965, fract(uTime * 0.23 + 0.1));
  vec2 look = clamp(-uLean, -0.4, 0.4) * vec2(0.10, 0.07);
  vec2 e = p - vec2(0.0, 0.085) - look;
  e.x = abs(e.x) - 0.072;
  float eye = length(e * vec2(1.0, mix(0.62, 5.0, blink))) - 0.030;
  o = over(o, vec3(0.20, 0.05, 0.03), smoothstep(px, -px, eye));
  float shine = length(e - vec2(-0.006, -0.018)) - 0.010;
  o = over(o, vec3(1.0, 0.95, 0.85), (1.0 - blink) * smoothstep(px, -px, shine));
  return o;
}

vec4 moon(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float len = length(p - vec2(0.0, 0.05));
  o = over(o, vec3(0.36, 0.68, 1.0), 0.50 * exp(-len * 5.2));
  // Its tail is a wake in the water, hanging down like a reflected flame.
  float down = clamp(p.y + 0.10, 0.0, 1.0);
  vec2 q = p;
  q.x -= uLean.x * down * down * 1.15;
  q.x += (noise(vec2(q.x * 3.0, q.y * 6.0 - uTime * 2.2)) - 0.5) * 0.26 * down;
  float y = (q.y + 0.10) / 0.62;
  float wide = 0.255 * pow(clamp(1.0 - y, 0.0, 1.0), 0.80);
  float d = abs(q.x) - wide;
  float tail = smoothstep(0.045, -0.050, d) * step(0.0, y) * step(y, 1.0);
  float bars = 0.62 + 0.38 * sin(q.y * 38.0 - uTime * 3.0);
  o = over(o, mix(vec3(0.80, 0.94, 1.0), vec3(0.34, 0.70, 1.0), clamp(y, 0.0, 1.0)), tail * mix(0.92, 0.80 * bars, smoothstep(0.35, 0.75, y)));
  vec2 b = p - vec2(0.0, -0.055);
  float r = length(b) / 0.245;
  float z = sqrt(max(1.0 - r * r, 0.0));
  float lit = clamp(dot(vec3(b / 0.245, z), normalize(vec3(0.45, -0.55, 0.75))), 0.0, 1.0);
  float sea = fbm(b * 9.0 + 3.0);
  vec3 c = mix(vec3(0.30, 0.56, 0.88), vec3(0.93, 0.985, 1.0), 0.25 + 0.75 * lit);
  c *= 0.86 + 0.22 * smoothstep(0.35, 0.60, sea);
  c += vec3(0.45, 0.65, 0.80) * pow(1.0 - z, 3.0) * 0.6;
  o = over(o, c, smoothstep(px * 4.0, -px * 4.0, (r - 1.0)));
  float blink = step(0.965, fract(uTime * 0.23 + 0.6));
  vec2 look = clamp(-uLean, -0.4, 0.4) * vec2(0.10, 0.07);
  vec2 e = b - vec2(0.0, 0.020) - look;
  e.x = abs(e.x) - 0.072;
  float eye = length(e * vec2(1.0, mix(0.62, 5.0, blink))) - 0.030;
  o = over(o, vec3(0.04, 0.12, 0.30), smoothstep(px, -px, eye));
  float shine = length(e - vec2(-0.006, -0.018)) - 0.010;
  o = over(o, vec3(1.0), (1.0 - blink) * smoothstep(px, -px, shine));
  return o;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uCell;
  float px = 0.7 / uCell;
  vec4 o;
  if (uKind < 0.5) {
    o = wall(p, px);
  } else if (uKind < 1.5) {
    o = pit(p, px);
  } else if (uKind < 2.5) {
    o = ring(p, px);
  } else if (uSide < 0.5) {
    o = fire(p, px);
  } else {
    o = moon(p, px);
  }
  fragColor = clamp(o, 0.0, 1.0);
}
