#version 460 core
#include <flutter/runtime_effect.glsl>

// Twin Walkers, the light that moves (lib/ui/features/play/twin_scene.dart), added over
// twin_garden.frag: the fire's glow on the stones, the moon spirit's glow in the water, slow
// light nets on the pond, and the beam that joins the two on a win.

precision highp float;

uniform vec2 uSize;
uniform float uShore;
uniform float uCell;
uniform vec3 uFire; // x, y, strength
uniform vec3 uMoon;
uniform float uTime;
uniform float uPower; // win: 0 to 1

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

// Two drifting ripples: bright where they cross, like light on the floor of a pool.
float nets(vec2 q, float t) {
  float a = abs(noise(q + vec2(t * 0.30, t * 0.17)) - 0.5);
  float b = abs(noise(q * 1.35 + vec2(-t * 0.22, t * 0.26) + 11.0) - 0.5);
  return smoothstep(0.16, 0.0, a + b * 0.75);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  vec3 c = vec3(0.0);
  float land = smoothstep(uShore + 3.0 * u, uShore - 3.0 * u, p.y);
  float flick = 0.90 + 0.10 * noise(vec2(uTime * 6.0, 1.0));

  // Fire: strong and close on the courtyard, a stretched shimmer on the water.
  vec2 f = p - uFire.xy;
  float fd = length(f) / uCell;
  float glow = (0.62 * exp(-fd * 1.05) + 0.20 * exp(-fd * 0.36)) * flick * uFire.z * (1.0 + 0.9 * uPower);
  c += mix(vec3(1.0, 0.36, 0.09), vec3(1.0, 0.66, 0.26), exp(-fd * 0.9)) * glow * (0.10 + 0.90 * land);

  if (p.y > uShore - 6.0 * u) {
    float wet = 1.0 - land;
    float n = nets(p / (19.0 * u), uTime);
    vec2 m = p - uMoon.xy;
    float md = length(m) / uCell;
    float soft = exp(-md * 0.80);
    c += vec3(0.16, 0.40, 0.52) * n * 0.20 * wet;
    c += mix(vec3(0.20, 0.50, 0.95), vec3(0.72, 0.90, 1.0), soft) * (0.46 * soft + 0.15 * exp(-md * 0.33)) * (0.86 + 0.5 * n) * uMoon.z * wet * (1.0 + 0.9 * uPower);
    // Rings that keep leaving the moon spirit.
    float ring = sin(md * 7.5 - uTime * 2.6);
    c += vec3(0.45, 0.75, 0.95) * smoothstep(0.80, 1.0, ring) * exp(-md * 1.5) * smoothstep(0.35, 0.7, md) * 0.40 * uMoon.z * wet;
  }

  if (uPower > 0.001) {
    // A ribbon of light from one to the other, warm turning cool.
    vec2 a = uFire.xy;
    vec2 b = uMoon.xy;
    float t = clamp((p.y - a.y) / max(b.y - a.y, 1.0), 0.0, 1.0);
    float x = mix(a.x, b.x, t) + sin(t * 6.2832 + uTime * 2.4) * uCell * 0.34 * sin(t * 3.1416);
    float x2 = mix(a.x, b.x, t) - sin(t * 6.2832 + uTime * 2.4) * uCell * 0.34 * sin(t * 3.1416);
    float in1 = smoothstep(-2.0, 2.0, p.y - a.y) * smoothstep(-2.0, 2.0, b.y - p.y);
    float w = uCell * 0.085;
    float band = exp(-abs(p.x - x) / w) + exp(-abs(p.x - x2) / w) + 0.45 * exp(-abs(p.x - mix(x, x2, 0.5)) / (w * 5.0));
    c += mix(vec3(1.0, 0.60, 0.22), vec3(0.45, 0.78, 1.0), smoothstep(0.30, 0.70, t)) * band * in1 * uPower * 0.85;
    // Where they meet at the shore.
    vec2 mid = vec2(mix(a.x, b.x, 0.5), uShore);
    float r = length((p - mid) * vec2(1.0, 1.7)) / uCell;
    c += vec3(1.0, 0.90, 0.85) * exp(-r * 1.6) * 0.65 * uPower;
  }
  c += (hash(p + fract(uTime)) - 0.5) / 255.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 0.0);
}
