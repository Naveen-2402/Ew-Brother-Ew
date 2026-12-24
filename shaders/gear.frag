#version 460 core
#include <flutter/runtime_effect.glsl>

// Math Sprint (lib/ui/features/play/clock_scene.dart), one gear of the clock. The light stays where
// it is while the gear turns.

precision highp float;

uniform float uR;
uniform float uTeeth;
uniform float uTurn; // radians
uniform float uIron; // 0 brass, 1 iron
uniform float uGlow; // 0 to 1: just turned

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

// Distance to the gear's outline, in units of its radius; below 0 inside.
float gear(vec2 q) {
  float r = length(q);
  float a = atan(q.y, q.x) - uTurn;
  float t = abs(fract(a / 6.28318 * uTeeth) - 0.5) * 2.0;
  float edge = mix(0.86, 1.0, smoothstep(0.62, 0.38, t + (r - 0.9) * 0.9));
  float d = r - edge;
  // Openings between five spokes.
  float s = abs(fract(a / 6.28318 * 5.0) - 0.5) / 5.0 * 6.28318 * r;
  float hole = max(max(0.30 - r, r - 0.66), 0.075 - (0.62832 * r - s));
  d = max(d, -hole);
  return max(d, 0.085 - r);
}

void main() {
  vec2 q = FlutterFragCoord().xy / uR;
  float px = 1.0 / uR;
  float d = gear(q);
  float cover = smoothstep(px, -px, d);
  if (cover <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  // The bevel: which way the nearest edge faces.
  vec2 e = vec2(0.018, 0.0);
  vec2 n = vec2(gear(q + e.xy) - gear(q - e.xy), gear(q + e.yx) - gear(q - e.yx)) / 0.036;
  float bevel = smoothstep(-0.050, -0.005, d);
  float lit = 0.55 + 0.45 * dot(n, vec2(-0.50, -0.80)) * bevel;
  float r = length(q);
  lit += 0.10 * smoothstep(0.02, 0.0, abs(r - 0.74)) + 0.12 * smoothstep(0.03, 0.0, abs(r - 0.22));
  float sweep = 0.5 + 0.5 * cos(2.0 * (atan(q.y, q.x) + 0.9));
  lit += 0.16 * (sweep - 0.5) * (0.6 + 0.4 * noise(vec2(r * 60.0, 1.0)));
  vec3 brass = mix(vec3(0.200, 0.095, 0.035), vec3(0.900, 0.640, 0.290), lit);
  vec3 iron = mix(vec3(0.075, 0.075, 0.105), vec3(0.480, 0.480, 0.560), lit);
  vec3 c = mix(brass, iron, uIron);
  c *= 0.84 + 0.26 * fbm(q * 7.0 + uTeeth);
  c += vec3(0.42, 0.26, 0.10) * uGlow * bevel;
  fragColor = vec4(clamp(c, 0.0, 1.0) * cover, cover);
}
