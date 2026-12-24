#version 460 core
#include <flutter/runtime_effect.glsl>

// What comes next (lib/ui/features/play/star_scene.dart), the sky seen from the observatory: the milky
// way, the open dome on both sides and the telescope. Painted once.

precision highp float;

uniform vec2 uSize;
uniform float uFloor; // where the room starts
uniform float uUnit;
uniform float uTurn; // which part of the sky: another one each level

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

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = uUnit;
  float y = clamp(p.y / uFloor, 0.0, 1.2);

  // ---- The sky.
  vec3 c = mix(vec3(0.014, 0.018, 0.060), vec3(0.050, 0.090, 0.210), y);
  c = mix(c, vec3(0.150, 0.150, 0.330), smoothstep(0.60, 1.10, y) * 0.8);
  vec2 k = p / u + vec2(uTurn * 131.0, uTurn * 57.0);
  float lean = 0.62 + 0.10 * sin(uTurn);
  float band = (p.x - uSize.x * 0.5) * lean + (p.y - uFloor * 0.46);
  band = band / (92.0 * u) + 0.9 * (fbm(k / 90.0) - 0.5);
  float way = exp(-band * band);
  float cloud = fbm(k / 38.0 + 4.0);
  c += mix(vec3(0.140, 0.120, 0.330), vec3(0.420, 0.250, 0.420), cloud) * way * (0.25 + 1.1 * cloud);
  c += vec3(0.340, 0.300, 0.260) * exp(-band * band * 9.0) * smoothstep(0.35, 0.75, fbm(k / 22.0 + 30.0)) * 0.55;
  // Dust lanes in front of it.
  c *= 1.0 - 0.62 * way * smoothstep(0.52, 0.74, fbm(k / 30.0 + vec2(60.0, 9.0)));
  c += vec3(0.02, 0.16, 0.17) * smoothstep(0.58, 0.85, fbm(k / 70.0 + 80.0));
  for (int i = 0; i < 3; i++) {
    float s = (i == 0 ? 5.0 : (i == 1 ? 11.0 : 34.0)) * u;
    vec2 g = p / s + float(i) * 7.0 + floor(uTurn) * 3.0;
    vec2 id = floor(g);
    vec2 off = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.7 + 0.15;
    float d = length(fract(g) - off) * s;
    float on = step((i == 0 ? 0.86 - 0.42 * way : (i == 1 ? 0.74 : 0.70)), hash(id + 5.0));
    float size = (i == 0 ? 0.7 : (i == 1 ? 1.0 : 1.5)) * u;
    vec3 tint = mix(vec3(0.70, 0.82, 1.0), vec3(1.0, 0.86, 0.70), hash(id + 9.0));
    c += tint * on * (smoothstep(size, 0.1 * u, d) + (i == 2 ? 0.22 * exp(-d / (3.0 * u)) : 0.0)) * (0.35 + 0.65 * hash(id + 8.0));
  }

  // ---- Far hills.
  float up = uFloor - p.y;
  float h = (16.0 + 26.0 * noise(vec2(p.x / (80.0 * u), 2.0))) * u;
  c = mix(c, vec3(0.040, 0.055, 0.120), smoothstep(0.8, -0.8, up - h));

  // ---- The open dome: ribbed plates curving in from both sides.
  float side = abs(p.x - uSize.x * 0.5);
  float open = uSize.x * 0.5 - (7.0 + 30.0 * pow(1.0 - clamp(p.y / uFloor, 0.0, 1.0), 2.2)) * u;
  float dd = open - side;
  c *= 1.0 - 0.45 * smoothstep(26.0 * u, 0.0, dd);
  if (dd < 1.0) {
    float t = fract(p.y / (46.0 * u));
    vec3 m = mix(vec3(0.075, 0.090, 0.150), vec3(0.200, 0.235, 0.340), 0.5 + 0.5 * noise(p / (9.0 * u)));
    m *= 0.55 + 0.45 * smoothstep(0.0, 0.06, min(t, 1.0 - t));
    m += vec3(0.42, 0.36, 0.24) * smoothstep(2.6 * u, 1.2 * u, abs(dd + 2.0 * u));
    float bolt = length(vec2(dd + 8.0 * u, (t - 0.5) * 46.0 * u));
    m += vec3(0.30, 0.32, 0.38) * smoothstep(2.0 * u, 1.0 * u, bolt);
    c = mix(c, m, smoothstep(0.7, -0.7, dd));
  }

  // ---- The room: a brass rail and dark boards.
  float down = p.y - uFloor;
  if (down > -1.0) {
    float n = floor(down / (44.0 * u));
    float grain = fbm(vec2(p.x / (80.0 * u) + n * 9.0, p.y / (5.0 * u)));
    vec3 w = mix(vec3(0.060, 0.050, 0.085), vec3(0.165, 0.125, 0.170), grain);
    w *= 0.70 + 0.30 * smoothstep(0.0, 0.05, fract(down / (44.0 * u)));
    w += vec3(0.030, 0.045, 0.110) * exp(-down / (80.0 * u)); // starlight on the floor
    w *= 1.0 - 0.45 * clamp(down / max(uSize.y - uFloor, 1.0), 0.0, 1.0);
    float rail = down / (9.0 * u);
    vec3 b = mix(vec3(1.00, 0.83, 0.46), vec3(0.30, 0.16, 0.06), smoothstep(0.12, 0.95, rail));
    b *= 0.85 + 0.30 * noise(vec2(p.x / (50.0 * u), rail * 4.0));
    w = mix(w, b, step(rail, 1.0));
    w *= 1.0 - 0.55 * smoothstep(12.0 * u, 0.0, down - 9.0 * u) * step(1.0, rail);
    c = mix(c, w, smoothstep(-0.7, 0.7, down));
  }
  // Darker behind the title.
  c *= mix(0.62, 1.0, smoothstep(0.0, 110.0 * u, p.y));
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
