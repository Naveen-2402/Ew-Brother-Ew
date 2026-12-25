#version 460 core
#include <flutter/runtime_effect.glsl>

// Northern lights: the lower half of Today (lib/ui/features/today/below_lights.dart). Four curtains
// that drift slowly, over a few stars. Fades in from the page above.

precision highp float;

uniform vec2 uSize;
uniform float uTime;  // seconds
uniform float uFloor; // y of the horizon, px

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

void main() {
  vec2 p = FlutterFragCoord().xy;
  float t = uTime;
  float down = clamp(p.y / uFloor, 0.0, 1.0);
  float x = p.x / uSize.x;

  vec3 c = mix(vec3(0.112, 0.084, 0.143), vec3(0.050, 0.065, 0.165), smoothstep(0.0, 0.25, down));
  c = mix(c, vec3(0.150, 0.130, 0.310), smoothstep(0.55, 1.0, down));

  for (int i = 0; i < 4; i++) {
    float f = float(i);
    float foot = uFloor * (0.34 + 0.17 * f) + 46.0 * sin(x * 3.1 + f * 1.9 + t * 0.13) + 22.0 * sin(x * 7.3 - t * 0.11 + f * 4.0);
    float up = foot - p.y;
    float ray = 0.45 + 0.55 * noise(vec2(p.x * 0.060 + f * 31.0 + t * 0.25, f * 3.0));
    ray *= 0.70 + 0.50 * noise(vec2(p.x * 0.190 + f * 17.0, 2.0));
    float tall = 150.0 + 60.0 * noise(vec2(x * 4.0 + f * 9.0, t * 0.05));
    float lit = smoothstep(-7.0, 6.0, up) * exp(-max(up, 0.0) / tall * 2.3) * ray;
    vec3 low = mix(vec3(0.25, 0.92, 0.62), vec3(0.20, 0.72, 0.90), fract(f * 0.37));
    vec3 high = mix(vec3(0.50, 0.28, 0.90), vec3(0.86, 0.32, 0.66), fract(f * 0.61));
    c += mix(low, high, smoothstep(0.0, tall * 0.85, up)) * lit * 0.33 * (1.0 - 0.12 * f);
  }

  vec2 cell = floor(p / 7.0);
  float star = hash(cell);
  if (star > 0.965) {
    vec2 q = (fract(p / 7.0) - 0.5) * 7.0 - 3.0 * (vec2(hash(cell + 3.0), hash(cell + 9.0)) - 0.5);
    float on = smoothstep(1.0, 0.2, length(q)) * (0.3 + 0.6 * hash(cell + 5.0));
    c += vec3(0.85, 0.90, 1.00) * on * (1.0 - smoothstep(0.75, 0.95, down)) * smoothstep(0.04, 0.20, down);
  }

  float there = smoothstep(0.0, 30.0, p.y);
  fragColor = vec4(clamp(c, 0.0, 1.0) * there, there);
}
