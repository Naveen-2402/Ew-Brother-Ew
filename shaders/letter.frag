#version 460 core
#include <flutter/runtime_effect.glsl>

// Think different (lib/ui/features/play/letter_scene.dart), a sheet of old letter paper with torn edges
// and folds, or (uKind 1) the front of an envelope.

precision highp float;

uniform vec2 uSize;
uniform float uUnit;
uniform float uKind;
uniform float uSeed;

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
  float rough = uKind < 0.5 ? 2.6 : 0.5;
  vec2 e = min(p, uSize - p);
  float edge = min(e.x, e.y) - rough * u * (0.35 * noise(p / (9.0 * u) + uSeed) + 0.65 * noise(p / (2.6 * u) + uSeed)) - 0.5;
  float cover = smoothstep(-0.6, 0.6, edge);
  float fibre = fbm(p / (2.1 * u) + uSeed);
  float stain = fbm(p / (64.0 * u) + uSeed * 3.0);
  vec3 c = mix(vec3(0.935, 0.850, 0.690), vec3(0.990, 0.945, 0.835), stain);
  c *= 0.945 + 0.085 * fibre;
  c = mix(c, vec3(0.700, 0.520, 0.330), 0.60 * smoothstep(12.0 * u, 0.0, edge) * (0.35 + 0.65 * stain));
  if (uKind < 0.5) {
    // Folded in three.
    for (int i = 1; i < 3; i++) {
      float d = p.y - uSize.y * float(i) / 3.0 - 1.5 * u * (noise(vec2(p.x / (40.0 * u), float(i))) - 0.5);
      c *= 1.0 - 0.09 * smoothstep(9.0 * u, 0.0, abs(d)) * step(0.0, d);
      c += 0.040 * smoothstep(7.0 * u, 0.0, abs(d)) * step(d, 0.0);
    }
  } else {
    c *= vec3(0.93, 0.87, 0.78);
    // The seams of the back of an envelope, meeting in the middle.
    vec2 q = p / uSize;
    float k = abs(q.x - 0.5) * 2.0;
    float low = (q.y - mix(0.56, 1.0, k)) * uSize.y;
    c *= 1.0 - 0.17 * smoothstep(6.0 * u, 0.0, -low) * step(low, 0.0);
    c += 0.05 * smoothstep(1.6 * u, 0.0, abs(low));
  }
  c *= 1.03 - 0.10 * p.y / uSize.y;
  fragColor = vec4(clamp(c, 0.0, 1.0) * cover, cover);
}
