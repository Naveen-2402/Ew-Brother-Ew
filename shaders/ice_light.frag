#version 460 core
#include <flutter/runtime_effect.glsl>

// Live light over the frozen lake in Ice Slide (lib/ui/features/play/ice_scene.dart): the aurora,
// its reflection in the board, and the pool of lantern light. Added to the picture below.

precision highp float;

uniform vec2 uSize;     // canvas, px
uniform float uHorizon; // far shore, px from the top
uniform vec4 uBoard;    // left, top, right, bottom of the clear ice, px
uniform float uCell;
uniform float uTime;    // seconds
uniform float uPower;   // 0, rising to 1 when the level is solved
uniform vec3 uLamp;     // the lantern: x, y and how bright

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

// One curtain of light. x: along the sky, h: 0 at the horizon to 1 at the top.
vec3 curtain(float x, float h, float seed, float soft) {
  float t = uTime * 0.045 + seed;
  float bend = noise(vec2(x * 1.3 + t, seed)) + 0.5 * noise(vec2(x * 2.9 - t * 1.6, seed + 4.0));
  float low = 0.16 + 0.34 * bend * 0.66;
  float rays = noise(vec2(x * 17.0 + bend * 9.0, uTime * 0.21 + seed)) * 0.65 + noise(vec2(x * 41.0 + bend * 16.0, uTime * 0.34)) * 0.35;
  rays = mix(rays, 0.5, soft);
  float over = h - low;
  float body = smoothstep(-0.05 - 0.10 * soft, 0.03 + 0.05 * soft, over) * exp(-max(over, 0.0) * (5.4 - 2.6 * rays));
  float shine = body * (0.30 + 1.05 * rays) * (0.45 + 0.75 * noise(vec2(x * 1.1 - t * 2.0, seed + 9.0)));
  vec3 c = mix(vec3(0.16, 0.95, 0.56), vec3(0.13, 0.66, 0.82), smoothstep(0.03, 0.20, over));
  c = mix(c, vec3(0.56, 0.30, 0.88), smoothstep(0.16, 0.46, over));
  return c * shine;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float x = p.x / uSize.x;
  vec3 col = vec3(0.0);
  float power = 0.62 + 0.75 * uPower;

  if (p.y < uHorizon) {
    float h = (uHorizon - p.y) / uHorizon;
    col = curtain(x, h, 2.0, 0.0) + 0.62 * curtain(x + 0.37, h * 1.15 - 0.08, 7.0, 0.0);
    col *= power * smoothstep(0.10, 0.28, h) * (1.0 - 0.55 * smoothstep(0.55, 1.0, h));
  } else {
    vec2 q = max(uBoard.xy - p, p - uBoard.zw);
    float on = 1.0 - smoothstep(-3.0, 2.0, max(q.x, q.y));
    float down = (p.y - uHorizon) / (uSize.y - uHorizon);
    if (on > 0.0) {
      // The ice mirrors the sky, smeared downwards and broken by its unevenness.
      vec2 b = (p - uBoard.xy) / uCell;
      float rough = noise(b * vec2(1.6, 0.5) + 3.0) - 0.5;
      float h = 0.10 + down * 0.95 + rough * 0.05;
      vec3 sky = curtain(x + rough * 0.035, h, 2.0, 0.75) + 0.62 * curtain(x + 0.37 + rough * 0.05, h * 1.15 - 0.08, 7.0, 0.75);
      col = sky * on * (0.30 + 0.45 * uPower) * (0.75 + 0.5 * noise(b * 2.2));
    } else {
      col = vec3(0.10, 0.50, 0.42) * 0.10 * power * (1.0 - down); // a green breath on the snow
    }
    // Lantern light: a warm pool, a streak below it, glints in the frost.
    vec2 l = (p - uLamp.xy) / uCell;
    float dist = length(l);
    float flicker = 0.94 + 0.06 * sin(uTime * 7.3) * sin(uTime * 3.1);
    float pool = exp(-dist * 0.98) * 0.62 + exp(-dist * 0.36) * 0.19;
    float streak = exp(-abs(l.x) * 4.5) * smoothstep(0.0, 0.4, l.y) * exp(-l.y * 0.75) * 0.34 * on;
    vec2 g = p / uCell * 7.0;
    vec2 gc = floor(g);
    vec2 ga = 0.2 + 0.6 * vec2(hash(gc + 3.0), hash(gc + 11.0));
    float glint = step(0.62, hash(gc)) * (1.0 - smoothstep(0.0, 0.16, length(fract(g) - ga))) * (0.5 + 0.5 * sin(uTime * 3.0 + hash(gc + 4.0) * 40.0));
    col += vec3(1.0, 0.58, 0.24) * (pool + streak) * uLamp.z * flicker * (0.62 + 0.38 * on) * (0.80 + 0.35 * noise(p * 0.05));
    col += vec3(1.0, 0.82, 0.55) * glint * pool * 1.1 * uLamp.z;
  }
  col = clamp(col, 0.0, 1.0);
  fragColor = vec4(col, max(col.r, max(col.g, col.b)));
}
