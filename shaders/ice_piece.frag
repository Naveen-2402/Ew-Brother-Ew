#version 460 core
#include <flutter/runtime_effect.glsl>

// The things on the board in Ice Slide (lib/ui/features/play/ice_scene.dart), one per draw:
// boulder, snow, hole, cracked ice, carved arrow, the lantern and the flag. (0, 0) is the middle
// of the cell.

precision highp float;

uniform float uCell; // px
uniform float uKind; // 0 rock, 1 snow, 2 hole, 3 crack, 4 arrow, 5 lantern, 6 flag
uniform float uSeed;
uniform float uTime;
uniform vec2 uDir;   // arrow: where it points. Lantern: how it leans
uniform float uOpen; // hole and crack: 0 whole to 1 broken. Flag: 1 = reached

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

// Distance to the border between plates, and which plate.
vec2 plates(vec2 p) {
  vec2 n = floor(p);
  vec2 f = fract(p);
  float d1 = 9.0;
  float d2 = 9.0;
  float id = 0.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      vec2 c = n + g;
      float d = length(g + vec2(hash(c + 3.7), hash(c + 41.3)) - f);
      if (d < d1) {
        d2 = d1;
        d1 = d;
        id = hash(c + 7.0);
      } else if (d < d2) {
        d2 = d;
      }
    }
  }
  return vec2(d2 - d1, id);
}

// Colours here are premultiplied from the first layer on.
vec4 over(vec4 under, vec3 c, float a) {
  return vec4(mix(under.rgb, c, a), under.a + (1.0 - under.a) * a);
}

vec4 rock(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float ang = atan(p.y, p.x);
  // Shadow on the ice, away from the moon.
  vec2 s = (p - vec2(0.07, 0.17)) * vec2(1.0, 1.35);
  o = over(o, vec3(0.005, 0.02, 0.05), 0.62 * smoothstep(0.50, 0.22, length(s)));
  vec2 q = p - vec2(0.0, -0.03);
  float r = 0.385 + 0.055 * (noise(vec2(cos(ang), sin(ang)) * 1.7 + uSeed * 9.0) - 0.5) * 2.0;
  float d = length(q * vec2(1.0, 1.06)) - r;
  float a = smoothstep(px, -px, d);
  vec2 b = q / r;
  float z = sqrt(max(1.0 - dot(b, b), 0.0));
  // Chipped faces: each plate tilts its own way.
  vec2 pl = plates(q * 5.2 + uSeed * 13.0);
  vec3 n = normalize(vec3(b * 0.95, z + 0.18) + 0.55 * vec3(pl.y - 0.5, fract(pl.y * 7.3) - 0.5, 0.0));
  float moon = max(dot(n, normalize(vec3(-0.45, -0.65, 0.60))), 0.0);
  float low = max(dot(n, normalize(vec3(0.3, 0.8, 0.2))), 0.0);
  vec3 c = mix(vec3(0.105, 0.120, 0.180), vec3(0.440, 0.480, 0.600), moon);
  c *= 0.80 + 0.35 * fbm(q * 13.0 + uSeed * 5.0);
  c *= 0.72 + 0.28 * smoothstep(0.0, 0.10, pl.x);
  c += vec3(0.05, 0.20, 0.20) * low * 0.6; // light coming back off the ice
  // Snow lies on top, thicker towards the back.
  float line = -0.05 + 0.13 * sin(q.x * 9.0 + uSeed * 20.0) + 0.16 * (fbm(q * 7.0 + uSeed * 3.0) - 0.5);
  float cap = smoothstep(0.03, -0.03, q.y - line * 0.75 + abs(b.x) * 0.06);
  vec3 snow = mix(vec3(0.50, 0.62, 0.82), vec3(0.95, 0.98, 1.0), clamp(moon * 0.95 + 0.18, 0.0, 1.0));
  float lip = smoothstep(0.09, 0.0, abs(q.y - line * 0.75 + abs(b.x) * 0.06 - 0.03));
  c *= 1.0 - 0.35 * lip * (1.0 - cap);
  c = mix(c, snow, cap);
  return over(o, c, a);
}

vec4 snowPatch(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float ang = atan(p.y, p.x);
  float wob = noise(vec2(cos(ang), sin(ang)) * 2.1 + uSeed * 7.0) - 0.5;
  float r = 0.455 + 0.07 * wob;
  float d = pow(pow(abs(p.x), 3.0) + pow(abs(p.y), 3.0), 1.0 / 3.0) - r;
  o = over(o, vec3(0.0, 0.03, 0.07), 0.42 * smoothstep(0.08, -0.08, length((p - vec2(0.02, 0.05)) * vec2(1.0, 1.02)) - r - 0.02));
  float a = smoothstep(px, -px, d);
  float h1 = fbm(p * 5.5 + uSeed * 11.0) + 0.55 * smoothstep(0.0, -0.20, d);
  float h2 = fbm((p + vec2(0.035, 0.05)) * 5.5 + uSeed * 11.0) + 0.55 * smoothstep(0.0, -0.20, length(p + vec2(0.035, 0.05)) - r);
  float lit = clamp(0.70 + (h1 - h2) * 1.5, 0.0, 1.0);
  vec3 c = mix(vec3(0.46, 0.59, 0.82), vec3(0.96, 0.985, 1.0), lit);
  c += step(0.94, hash(floor(p * uCell / 1.5))) * 0.18;
  return over(o, c, a);
}

vec4 hole(vec2 p, float px, float open) {
  vec4 o = vec4(0.0);
  float ang = atan(p.y, p.x);
  float saw = noise(vec2(ang * 2.4 + uSeed * 9.0, 1.0)) * 0.6 + abs(fract(ang * 1.12 + uSeed) - 0.5) * 0.5;
  float r = (0.33 + 0.11 * (saw - 0.4)) * mix(0.25, 1.0, open);
  float d = length(p) - r;
  o = over(o, vec3(0.70, 0.88, 0.97), 0.55 * smoothstep(0.075, 0.0, abs(d - 0.02)) * open);
  float a = smoothstep(px, -px, d);
  // Look down past the thick edge to black water.
  float wall = length(p - vec2(0.0, 0.085)) - r;
  vec3 cut = mix(vec3(0.13, 0.44, 0.56), vec3(0.50, 0.80, 0.90), smoothstep(0.0, 0.085, wall)) * (0.8 + 0.35 * noise(vec2(ang * 14.0, 3.0)));
  float wave = noise(p * 9.0 + vec2(uTime * 0.35, -uTime * 0.22)) - 0.5 + 0.5 * (noise(p * 17.0 - uTime * 0.4) - 0.5);
  vec3 water = mix(vec3(0.004, 0.014, 0.034), vec3(0.018, 0.075, 0.115), smoothstep(-0.1, 0.35, wave));
  water += vec3(0.35, 0.85, 0.75) * smoothstep(0.32, 0.42, wave) * 0.35;
  vec3 c = mix(water, cut, smoothstep(-px, px, wall));
  o = over(o, c, a);
  // A few chips floating.
  for (int i = 0; i < 3; i++) {
    float k = float(i);
    vec2 at = vec2(cos(k * 2.3 + uSeed * 6.0), sin(k * 2.3 + uSeed * 6.0)) * 0.17 + 0.012 * vec2(sin(uTime * 0.9 + k * 2.0), cos(uTime * 0.7 + k));
    vec2 q = p - at - vec2(0.0, 0.03);
    float w = 0.6 * k + uSeed * 9.0;
    q = vec2(cos(w) * q.x - sin(w) * q.y, sin(w) * q.x + cos(w) * q.y);
    float chip = box(q, vec2(0.055, 0.035), 0.008) + 0.012 * noise(q * 40.0);
    o = over(o, mix(vec3(0.42, 0.70, 0.82), vec3(0.85, 0.95, 1.0), step(q.y, 0.0)), 0.88 * smoothstep(px, -px, chip) * a * open);
  }
  return o;
}

vec4 crack(vec2 p, float px) {
  float d = max(abs(p.x), abs(p.y));
  float fade = smoothstep(0.50, 0.36, d);
  vec2 warp = p + 0.05 * (vec2(noise(p * 6.0 + uSeed), noise(p * 6.0 + 30.0 + uSeed)) - 0.5);
  float ang = atan(warp.y, warp.x) + uSeed * 6.28;
  float len = length(warp);
  // A few long breaks from the weak spot, wandering, with shattered plates between them.
  float turn = ang * 6.0 / 6.2832;
  turn += 0.62 * (noise(vec2(len * 13.0, floor(turn) * 5.0 + uSeed * 7.0)) - 0.5) * smoothstep(0.0, 0.12, len);
  float ray = abs(fract(turn) - 0.5) * len * 1.05;
  float reach = 0.24 + 0.26 * hash(vec2(floor(turn), uSeed * 5.0));
  float rays = smoothstep(0.016 + px * 0.5, 0.002, ray) * smoothstep(0.01, 0.05, len) * smoothstep(reach + 0.06, reach - 0.04, len);
  vec2 pl = plates(warp * 4.6 + uSeed * 21.0);
  float shards = smoothstep(0.055 + px, 0.005, pl.x) * smoothstep(0.42, 0.16, len);
  float web = max(rays, shards * 0.80) * fade;
  float under = max(smoothstep(0.055, 0.0, ray) * smoothstep(reach + 0.06, reach - 0.04, len), shards * 0.5) * fade;
  vec4 o = vec4(0.0);
  o = over(o, vec3(0.62, 0.82, 0.92), (0.13 + 0.34 * pl.y * smoothstep(0.46, 0.22, len)) * fade); // bruised, milky plates
  o = over(o, vec3(0.02, 0.09, 0.15), 0.40 * under);
  o = over(o, vec3(0.93, 0.985, 1.0), web * 0.95);
  return o;
}

vec4 arrow(vec2 p, float px) {
  vec2 q = vec2(dot(p, uDir), dot(p, vec2(-uDir.y, uDir.x))); // along, across
  float plate = box(p, vec2(0.43), 0.13);
  vec4 o = vec4(0.0);
  o = over(o, vec3(0.62, 0.32, 0.52), 0.15 * smoothstep(px, -px, plate));
  o = over(o, vec3(0.98, 0.62, 0.78), 0.34 * smoothstep(0.022 + px, 0.0, abs(plate + 0.02)));
  float run = 0.0;
  float d = 9.0;
  for (int i = 0; i < 2; i++) {
    float at = -0.17 + 0.25 * float(i);
    vec2 c = vec2(q.x - at, abs(q.y));
    float k = abs(c.x + c.y * 0.92 - 0.10) * 0.735;
    k = max(k - 0.052, c.y - 0.255);
    d = min(d, k);
  }
  run = 0.5 + 0.5 * sin((q.x * 7.5) - uTime * 3.2);
  float cut = smoothstep(px, -px, d);
  vec3 glow = mix(vec3(0.93, 0.38, 0.62), vec3(1.0, 0.80, 0.90), run);
  o = over(o, vec3(0.94, 0.40, 0.65), 0.42 * exp(-max(d, 0.0) * 17.0) * smoothstep(0.10, -0.12, plate));
  o = over(o, glow * mix(0.72, 1.0, smoothstep(-0.05, 0.0, d)), cut);
  return o;
}

vec4 lantern(vec2 p, float px) {
  vec4 o = vec4(0.0);
  vec2 s = (p - vec2(0.0, 0.30)) * vec2(1.0, 2.7);
  o = over(o, vec3(0.03, 0.02, 0.03), 0.55 * smoothstep(0.34, 0.16, length(s)));
  // Lean from the runners up.
  vec2 q = p - vec2(uDir.x * (0.32 - p.y) * 0.55, 0.0);
  q.y -= uDir.y * 0.03;
  vec3 brass = mix(vec3(1.0, 0.83, 0.47), vec3(0.30, 0.15, 0.06), smoothstep(-0.20, 0.22, q.x + 0.15 * q.y));
  brass += vec3(0.8, 0.7, 0.5) * exp(-pow((q.x + 0.10) * 16.0, 2.0)) * 0.55;
  float run = min(box(q - vec2(-0.155, 0.315), vec2(0.035, 0.022), 0.02), box(q - vec2(0.155, 0.315), vec2(0.035, 0.022), 0.02));
  float curl = abs(length((q - vec2(0.0, 0.285)) * vec2(1.0, 2.4)) - 0.27) - 0.016;
  curl = max(curl, 0.275 - q.y);
  run = min(run, curl);
  float foot = min(box(q - vec2(0.0, 0.245), vec2(0.205, 0.030), 0.018), box(q - vec2(0.0, 0.195), vec2(0.155, 0.030), 0.012));
  float body = q.y + 0.055;
  float wide = 0.165 - 0.55 * body * body;
  float glass = max(abs(q.x) - wide, abs(q.y - 0.0) - 0.185);
  float cap = max(abs(q.x) - (0.075 + 0.75 * (q.y + 0.305)), abs(q.y + 0.235) - 0.055);
  float knob = min(length(q - vec2(0.0, -0.305)) - 0.038, 9.0);
  float ring = abs(length((q - vec2(0.0, -0.385)) * vec2(1.0, 1.1)) - 0.075) - 0.014;
  // Glow around it.
  o = over(o, vec3(1.0, 0.60, 0.24), 0.40 * exp(-length((q - vec2(0.0, 0.02)) * vec2(1.0, 0.85)) * 5.0));
  float g = smoothstep(px, -px, glass);
  float nx = clamp(q.x / max(wide, 0.01), -1.0, 1.0);
  vec2 f = q - vec2(0.012 * sin(uTime * 9.0) - uDir.x * 0.05, 0.075);
  float heat = exp(-length(f * vec2(1.25, 0.72)) * 8.5);
  vec3 lit = vec3(0.86, 0.36, 0.10) * (0.40 + 0.55 * (1.0 - nx * nx)) + vec3(1.0, 0.62, 0.24) * heat * 1.25;
  float flame = length(vec2(f.x * (1.35 + 3.6 * (0.09 - f.y)), f.y * 0.56 + 0.012 * sin(uTime * 13.0))) - 0.063;
  lit = mix(lit, vec3(1.0, 0.96, 0.80), smoothstep(0.030, -0.018, flame));
  lit += vec3(1.0, 0.92, 0.80) * 0.45 * exp(-pow((nx + 0.62) * 6.0, 2.0)) * smoothstep(0.19, 0.10, abs(q.y));
  o = over(o, lit, g * 0.96);
  float bars = min(abs(abs(q.x) - wide * 0.98) - 0.011, abs(q.x) - 0.006);
  bars = max(bars, abs(q.y) - 0.185);
  o = over(o, brass * 0.62, 0.72 * smoothstep(px, -px, bars));
  o = over(o, vec3(0.32, 0.19, 0.12) + brass * 0.25, smoothstep(px, -px, run));
  o = over(o, brass, smoothstep(px, -px, min(min(foot, cap), min(knob, ring))));
  return o;
}

vec4 flagPiece(vec2 p, float px) {
  vec4 o = vec4(0.0);
  float beat = 0.5 + 0.5 * sin(uTime * 2.2);
  // Its place on the ice: a green ring, so the cell reads at a glance.
  vec2 e = (p - vec2(0.0, 0.13)) * vec2(1.0, 1.28);
  float d = length(e) - 0.40;
  o = over(o, vec3(0.42, 0.95, 0.52), (0.17 + 0.16 * uOpen) * smoothstep(px, -px, d));
  o = over(o, vec3(0.62, 1.0, 0.66), (0.62 + 0.30 * beat) * smoothstep(0.024 + px, 0.0, abs(d)));
  o = over(o, vec3(0.55, 1.0, 0.62), 0.32 * exp(-max(d, 0.0) * 15.0) * step(0.0, d) * (0.5 + 0.5 * beat));
  // Pole and cloth.
  float pole = box(p - vec2(-0.145, -0.10), vec2(0.018, 0.33), 0.012);
  float ball = length(p - vec2(-0.145, -0.445)) - 0.034;
  vec2 q = p - vec2(-0.13, -0.275);
  float along = clamp(q.x / 0.48, 0.0, 1.0);
  float wind = sin(q.x * 13.0 - uTime * 5.0) * 0.034 * along + sin(q.x * 7.0 - uTime * 3.1) * 0.022 * along;
  float y = q.y - wind;
  float tall = 0.158 * (1.0 - 0.10 * along);
  float notch = 0.48 - 0.12 * (1.0 - abs(y) / tall);
  float cloth = max(max(-q.x, q.x - notch), abs(y) - tall);
  float fold = cos(q.x * 13.0 - uTime * 5.0) * along;
  vec3 c = mix(vec3(0.10, 0.50, 0.24), vec3(0.50, 0.98, 0.55), 0.55 + 0.42 * fold);
  c = mix(c, vec3(0.95, 1.0, 0.90), smoothstep(0.012 + px, 0.0, abs(y) - 0.022) * 0.75);
  o = over(o, vec3(0.0, 0.05, 0.05), 0.30 * smoothstep(0.03, -0.02, length((p - vec2(-0.12, 0.235)) * vec2(1.0, 2.2)) - 0.09));
  o = over(o, c, smoothstep(px, -px, cloth));
  o = over(o, mix(vec3(0.95, 0.86, 0.70), vec3(0.35, 0.22, 0.14), smoothstep(-0.165, -0.125, p.x)), smoothstep(px, -px, pole));
  o = over(o, vec3(1.0, 0.84, 0.46), smoothstep(px, -px, ball));
  return o;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uCell;
  float px = 0.7 / uCell;
  vec4 o;
  if (uKind < 0.5) {
    o = rock(p, px);
  } else if (uKind < 1.5) {
    o = snowPatch(p, px);
  } else if (uKind < 2.5) {
    o = hole(p, px, uOpen);
  } else if (uKind < 3.5) {
    o = crack(p, px);
  } else if (uKind < 4.5) {
    o = arrow(p, px);
  } else if (uKind < 5.5) {
    o = lantern(p, px);
  } else {
    o = flagPiece(p, px);
  }
  o = clamp(o, 0.0, 1.0);
  fragColor = o;
}
