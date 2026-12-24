#version 460 core
#include <flutter/runtime_effect.glsl>

// The sky over Today and the habit garden (lib/ui/features/today/sky_scene.dart). It follows the
// clock: stars and a moon, dawn, a blue day, dusk. On Today a storm gathers as the reels near
// the limit: clouds, then rain, then lightning. The land in front is drawn in Dart.

precision highp float;

uniform vec2 uSize;
uniform float uTime;   // seconds
uniform vec2 uSun;     // px
uniform vec2 uMoon;    // px
uniform float uDay;    // 0 night to 1 day
uniform float uGlow;   // 0 to 1: dawn or dusk
uniform float uStorm;  // 0 clear to 1 storm
uniform float uFlash;  // lightning, 0 to 1
uniform float uBolt;   // where the lightning stands (0 to 1), also its shape
uniform float uLand;   // y of the horizon, px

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
  float v = 0.50 * noise(p);
  p = vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 2.03;
  v += 0.26 * noise(p);
  p = vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 2.03;
  v += 0.15 * noise(p);
  p = vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 2.03;
  return v + 0.09 * noise(p);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float up = clamp(1.0 - p.y / uLand, 0.0, 1.0); // 0 horizon, 1 top
  float t = uTime;

  // Deep enough at the top for light text, at any hour.
  vec3 night = mix(vec3(0.225, 0.215, 0.430), vec3(0.030, 0.038, 0.110), pow(up, 0.55));
  vec3 day = mix(vec3(0.640, 0.800, 0.880), vec3(0.120, 0.370, 0.620), smoothstep(0.0, 0.34, up));
  day = mix(day, vec3(0.055, 0.215, 0.450), smoothstep(0.30, 1.0, up));
  vec3 c = mix(night, day, uDay);
  vec3 glow = mix(vec3(1.000, 0.600, 0.290), vec3(0.720, 0.270, 0.400), smoothstep(0.0, 0.32, up));
  glow = mix(glow, vec3(0.170, 0.130, 0.350), smoothstep(0.24, 0.85, up));
  c = mix(c, glow, uGlow * (0.92 - 0.72 * uStorm));
  float clear = 1.0 - uStorm;
  float dark = (1.0 - uDay) * (1.0 - uGlow * 0.7) * clear;

  // Stars, and the milky way.
  if (dark > 0.02) {
    float way = exp(-pow((p.x * 0.8 + p.y * 1.3 - uSize.x * 0.72) / 64.0, 2.0));
    c += vec3(0.115, 0.105, 0.210) * way * (0.30 + fbm(p / 22.0)) * dark * smoothstep(0.05, 0.5, up);
    for (int i = 0; i < 2; i++) {
      float s = i == 0 ? 8.0 : 21.0;
      vec2 g = p / s + float(i) * 7.0;
      vec2 id = floor(g);
      vec2 off = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.7 + 0.15;
      float d = length(fract(g) - off) * s;
      float on = step(i == 0 ? 0.80 - 0.22 * way : 0.70, hash(id + 5.0));
      float wink = 0.65 + 0.35 * sin(t * (0.8 + 1.8 * hash(id + 3.0)) + 40.0 * hash(id + 4.0));
      c += mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.88, 0.72), hash(id + 9.0)) * on * wink * smoothstep(i == 0 ? 0.8 : 1.5, 0.1, d) * dark * smoothstep(0.02, 0.35, up);
    }
  }

  // The sun, behind the haze when it's low.
  float sd = length(p - uSun);
  float low = smoothstep(0.35, 0.0, 1.0 - uSun.y / uLand);
  vec3 warm = mix(vec3(1.0, 0.93, 0.74), vec3(1.0, 0.62, 0.30), low);
  float shine = max(uDay, uGlow) * mix(1.0, 0.10, uStorm);
  c += warm * (exp(-sd / 74.0) * 0.30 + exp(-sd / 21.0) * 0.34) * shine;
  c = mix(c, mix(vec3(1.0, 0.975, 0.86), vec3(1.0, 0.80, 0.48), low), smoothstep(16.6, 15.4, sd) * shine);

  // The moon.
  vec2 m = p - uMoon;
  float md = length(m);
  float full = (1.0 - uDay) * mix(1.0, 0.15, uStorm);
  c += vec3(0.42, 0.50, 0.74) * (exp(-md / 58.0) * 0.36 + exp(-md / 16.0) * 0.20) * full;
  vec3 face = mix(vec3(0.68, 0.74, 0.88), vec3(1.0, 0.985, 0.92), smoothstep(0.36, 0.62, fbm(m * 0.115 + 4.0)));
  face *= 1.0 - 0.30 * smoothstep(4.0, 17.0, length(m + vec2(4.0, 4.0)));
  c = mix(c, face, smoothstep(17.0, 16.0, md) * full);

  // Clouds: thin and few on a clear day, piling up into a storm.
  vec2 q = vec2(p.x / 96.0 + t * (0.010 + 0.030 * uStorm), p.y / 40.0);
  float bend = fbm(q * 0.8 + 5.0 - t * 0.006);
  float puff = fbm(q + 1.5 * bend);
  float lit = fbm(q + 1.5 * bend + vec2(0.10, -0.26)); // thinner towards the light above: a bright edge
  float cover = mix(0.60, 0.08, uStorm);
  float cloud = smoothstep(cover, cover + 0.24, puff) * mix(0.72, 1.0, uStorm);
  cloud *= mix(smoothstep(0.02, 0.30, up), 1.0, uStorm);
  float edge = clamp((puff - lit) * 3.4 + 0.40, 0.0, 1.0);
  vec3 fair = mix(vec3(0.150, 0.150, 0.290), vec3(0.830, 0.890, 0.940), uDay);
  fair = mix(fair, vec3(0.950, 0.520, 0.430), uGlow * 0.85) * (0.72 + 0.42 * edge);
  vec3 heavy = mix(vec3(0.045, 0.050, 0.085), vec3(0.215, 0.235, 0.300), edge) * mix(0.80, 1.25, uDay);
  heavy += vec3(0.100, 0.045, 0.035) * uGlow * edge;
  c = mix(c, mix(fair, heavy, smoothstep(0.10, 0.75, uStorm)), cloud * mix(0.62, 0.97, uStorm));

  // Lightning: the clouds light up from inside, and a bolt.
  if (uFlash > 0.01) {
    float bx = uSize.x * (0.50 + 0.36 * uBolt);
    c += vec3(0.50, 0.54, 0.78) * uFlash * (0.10 + 0.70 * exp(-abs(p.x - bx) / 95.0)) * (0.35 + 0.8 * puff);
    float yy = p.y / 15.0;
    float way = bx + 34.0 * (noise(vec2(yy * 0.35, uBolt * 91.0)) - 0.5) * 2.0 + 13.0 * (noise(vec2(yy, uBolt * 57.0)) - 0.5) * 2.0;
    float down = smoothstep(uLand * 0.10, uLand * 0.16, p.y);
    float bd = abs(p.x - way);
    c += (vec3(1.0, 0.98, 1.0) * smoothstep(1.6, 0.3, bd) + vec3(0.55, 0.60, 1.0) * exp(-bd / 7.0) * 0.55) * uFlash * down;
    float fork = way + (p.y - uLand * 0.46) * 0.72 + 9.0 * (noise(vec2(yy * 1.3, uBolt * 33.0)) - 0.5);
    float fd = abs(p.x - fork);
    float fy = smoothstep(uLand * 0.46, uLand * 0.48, p.y) * smoothstep(uLand * 0.78, uLand * 0.60, p.y);
    c += vec3(0.90, 0.92, 1.0) * smoothstep(1.1, 0.2, fd) * fy * uFlash * 0.8;
  }

  // Rain, in three depths.
  float wet = smoothstep(0.50, 0.95, uStorm);
  if (wet > 0.0) {
    for (int i = 0; i < 3; i++) {
      float k = float(i);
      float wide = 7.0 + 6.0 * k;
      vec2 r = vec2(p.x + p.y * 0.16, p.y);
      float col = floor(r.x / wide);
      float tall = 62.0 + 34.0 * k;
      float y = r.y / tall - t * (3.1 + 0.5 * k) + hash(vec2(col, k)) * 9.0;
      float drop = step(0.50, hash(vec2(col, floor(y) + k * 31.0)));
      float f = fract(y);
      float line = smoothstep(0.55 + 0.12 * k, 0.1, abs(fract(r.x / wide) - 0.5) * wide);
      c += vec3(0.55, 0.64, 0.80) * line * drop * smoothstep(0.62, 0.98, f) * smoothstep(1.0, 0.985, f) * wet * (0.16 + 0.12 * k);
    }
    c = mix(c, vec3(0.200, 0.225, 0.290) * mix(0.7, 1.2, uDay), wet * 0.38 * smoothstep(0.40, 0.0, up)); // grey haze far away
  }

  c += (hash(p + fract(t) * 61.0) - 0.5) / 160.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
