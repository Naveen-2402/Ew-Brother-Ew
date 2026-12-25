#version 460 core
#include <flutter/runtime_effect.glsl>

// Under the lake: the lower half of Today (lib/ui/features/today/below_lake.dart). The surface with
// its moving net of light, and beams that fall through it. See-through above the surface. What
// lives in the water and the lake floor are drawn in Dart.

precision highp float;

uniform vec2 uSize;
uniform float uTime;  // seconds
uniform float uTop;   // y of the surface, px
uniform float uFloor; // y of the lake floor, px
uniform float uDay;   // 0 night to 1 day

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

// The net of light under moving water.
float net(vec2 p, float t) {
  float c = 0.0;
  vec2 q = p;
  for (int i = 0; i < 4; i++) {
    float a = t * (0.50 + 0.13 * float(i));
    q = p + vec2(cos(a - q.x) + sin(a + q.y), sin(a - q.y) + cos(a + q.x));
    c += 1.0 / length(vec2(p.x / (sin(q.x + a) / 0.006), p.y / (cos(q.y + a) / 0.006)));
  }
  c = 1.17 - pow(c * 0.25, 1.4);
  return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float t = uTime;
  float edge = uTop + 3.2 * sin(p.x * 0.034 + t * 0.7) + 1.6 * sin(p.x * 0.091 - t);
  float d = p.y - edge;
  float deep = clamp(d / (uFloor - uTop), 0.0, 1.2);

  vec3 c = mix(vec3(0.150, 0.420, 0.560), vec3(0.075, 0.235, 0.420), smoothstep(0.0, 0.22, deep));
  c = mix(c, vec3(0.045, 0.120, 0.290), smoothstep(0.18, 0.62, deep));
  c = mix(c, vec3(0.055, 0.080, 0.200), smoothstep(0.55, 1.0, deep));
  // By day the sun reaches further down. Never too bright for light words.
  c += uDay * vec3(0.010, 0.075, 0.085) * (1.0 - 0.6 * deep);

  vec2 from = p - vec2(uSize.x * 0.72, uTop - 190.0);
  float a = atan(from.x, from.y);
  float beam = 0.55 * noise(vec2(a * 9.0 + t * 0.10, 1.0)) + 0.45 * noise(vec2(a * 23.0 - t * 0.16, 7.0));
  beam = smoothstep(0.50, 0.88, beam);
  c += vec3(0.40, 0.78, 0.86) * beam * (0.36 + 0.10 * uDay) * exp(-deep * 2.5) * smoothstep(0.0, 26.0, d);

  // Gone a hand's breadth down: not worked out where it can't be seen.
  if (d > 0.0 && d < 130.0) {
    c += vec3(0.45, 0.85, 0.90) * net(mod(p * vec2(0.030, 0.055), 6.2832) - 250.0, t * 0.6) * 0.32 * exp(-d * 0.030);
  }
  c += vec3(0.75, 0.95, 1.00) * exp(-abs(d - 1.0) * 0.75) * 0.55;
  c += vec3(0.30, 0.55, 0.65) * (noise(p * 0.012 + vec2(t * 0.02, 0.0)) - 0.5) * 0.10;

  float there = smoothstep(-0.6, 0.6, d);
  fragColor = vec4(clamp(c, 0.0, 1.0) * there, there);
}
