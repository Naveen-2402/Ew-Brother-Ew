#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The rock of one mountain, or of a whole range (Stats, Your week). The outline is a path in Dart:
// its height is the data. Gullies run down from the peak, snow lies above a fixed line.

uniform vec2 uPeak;   // the top, px
uniform float uBase;  // y of the foot
uniform float uAlone; // 1 one mountain, 0 a range
uniform float uSnow;  // y of the snow line
uniform vec3 uRock;
uniform vec3 uAir;    // the haze at the foot
uniform vec3 uSun;    // colour of the light
uniform float uFrom;  // the light comes from the left (-1) to the right (1)
uniform float uSeed;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float ridged(vec2 p) {
  float s = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    s += a * (1.0 - abs(2.0 * noise(p) - 1.0));
    p = p * 2.03 + vec2(17.1, 9.2);
    a *= 0.5;
  }
  return s;
}

// How far the rock stands out towards us.
float rock(vec2 p) {
  float down = max(p.y - uPeak.y, 0.0);
  vec2 rays = vec2((p.x - uPeak.x) / (down * 0.5 + 10.0) * 2.4, down * 0.014);
  vec2 slabs = vec2(p.x * 0.050 + p.y * 0.022, p.y * 0.024);
  return ridged(mix(slabs, rays, uAlone) + uSeed) + 0.22 * ridged(p * 0.085 + uSeed * 1.7);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float h = rock(p);
  vec2 g = vec2(rock(p + vec2(1.2, 0.0)) - h, rock(p + vec2(0.0, 1.2)) - h) / 1.2;
  float down = p.y - uPeak.y;
  float side = uAlone * clamp((p.x - uPeak.x - 4.0 * sin(down * 0.13 + uSeed)) / (5.0 + max(down, 0.0) * 0.16), -1.0, 1.0);
  vec3 n = normalize(vec3(side * 0.95 - g.x * 9.0, -0.35 - g.y * 7.0, 0.9));
  float lit = clamp(dot(n, normalize(vec3(uFrom * 0.85, -0.5, 0.45))), 0.0, 1.0);
  vec3 c = uRock * (0.34 + 1.05 * lit) * (0.92 + 0.16 * noise(vec2(p.x * 0.02 + uSeed, p.y * 0.35)));
  float snow = smoothstep(-5.0, 5.0, uSnow - p.y + (noise(p * 0.11 + uSeed) - 0.5) * 20.0 + (h - 0.75) * 26.0);
  c = mix(c, vec3(0.93, 0.96, 1.0) * (0.46 + 0.62 * lit), snow);
  c *= uSun;
  float foot = clamp(1.0 - (uBase - p.y) / 58.0, 0.0, 1.0);
  c = mix(c, uAir, foot * foot * 0.62);
  fragColor = vec4(c, 1.0);
}
