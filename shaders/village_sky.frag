#version 460 core
#include <flutter/runtime_effect.glsl>

// The sky and the temple tank (water) behind the focus timer: lib/ui/features/focus/focus_scene.dart.
// Stars, drifting clouds lit by the moon, a cratered moon that becomes the sun at dawn, and all of
// it again in rippling water below the horizon. The village itself is drawn on top in Dart.
// No arrays, no loops: Flutter compiles this for Skia, OpenGL ES and Vulkan.

precision highp float;

uniform vec2 uSize;     // canvas, px
uniform vec2 uBody;     // centre of the moon or sun, px
uniform float uHorizon; // where the water starts, px from the top
uniform float uTime;    // seconds
uniform float uDay;     // 0 night, 0.5 dawn, 1 day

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

vec2 turn(vec2 p) {
  return vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 2.03;
}

float fbm(vec2 p) {
  float v = 0.5 * noise(p);
  p = turn(p);
  v += 0.25 * noise(p);
  p = turn(p);
  v += 0.125 * noise(p);
  p = turn(p);
  v += 0.0625 * noise(p);
  return v / 0.9375;
}

// One star per grid cell at most, twinkling. [keep]: how rare.
float stars(vec2 p, float grid, float keep, float t) {
  vec2 g = p * grid;
  vec2 cell = floor(g);
  float h = hash(cell + 7.0);
  vec2 at = vec2(0.2 + 0.6 * hash(cell + 1.7), 0.2 + 0.6 * hash(cell + 9.1));
  float d = length(fract(g) - at);
  float big = 0.05 + 0.07 * hash(cell + 3.3);
  float twinkle = 0.62 + 0.38 * sin(t * (0.7 + 2.0 * hash(cell + 5.0)) + h * 60.0);
  return step(keep, h) * (1.0 - smoothstep(0.0, big, d)) * twinkle;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  float w = uSize.x;
  vec2 p = px / w; // everything below is in screen widths
  vec2 body = uBody / w;
  float horizon = uHorizon / w;
  float t = uTime;

  // Below the horizon look at the mirrored sky, pushed about by ripples.
  float water = step(horizon, p.y);
  float depth = max(p.y - horizon, 0.0);
  // Waves keep one shape and grow towards you, as on real water.
  float near = 0.045 + depth;
  vec2 wave = vec2((p.x - 0.5) * 2.4 / near, log(near) * 17.0);
  float ripple = noise(wave + vec2(0.0, -t * 0.55)) - 0.5;
  float ripple2 = noise(wave * vec2(2.3, 2.1) + vec2(4.0, t * 0.8)) - 0.5;
  vec2 q = p;
  q.y = mix(p.y, horizon - depth * 1.05, water);
  q.x += water * (ripple * 0.07 + ripple2 * 0.03) * (0.2 + depth * 2.0);
  q.y += water * (ripple * 0.06 + ripple2 * 0.03) * (0.4 + depth * 2.0);

  float up = clamp((horizon - q.y) / max(horizon, 0.001), 0.0, 1.0); // 0 horizon, 1 top

  // Sky colour: night, dawn, day.
  vec3 night = mix(vec3(0.255, 0.200, 0.420), vec3(0.055, 0.040, 0.115), pow(up, 0.62));
  night += vec3(0.20, 0.09, 0.10) * exp(-up * 9.0);
  vec3 dawn = mix(vec3(0.985, 0.640, 0.350), vec3(0.700, 0.330, 0.430), smoothstep(0.0, 0.34, up));
  dawn = mix(dawn, vec3(0.200, 0.150, 0.360), smoothstep(0.22, 1.0, up));
  vec3 day = mix(vec3(0.930, 0.800, 0.610), vec3(0.290, 0.540, 0.640), smoothstep(0.0, 0.40, up));
  day = mix(day, vec3(0.090, 0.300, 0.470), smoothstep(0.25, 1.0, up));
  vec3 col = mix(night, dawn, smoothstep(0.0, 0.5, uDay));
  col = mix(col, day, smoothstep(0.5, 1.0, uDay));
  float dark = 1.0 - smoothstep(0.05, 0.5, uDay);

  // Moon and sun.
  vec2 away = q - body;
  float dist = length(away);
  float r = 0.066;
  float sun = smoothstep(0.25, 0.5, uDay);
  vec3 light = mix(vec3(0.80, 0.82, 1.0), vec3(1.0, 0.78, 0.48), sun);

  // Milky way: a faint band of dust, then stars. The moon and the horizon haze wash them out.
  float along = q.x * 0.75 + q.y;
  float band = exp(-pow((along - 0.62) * 4.2, 2.0)) * fbm(q * 7.0 + 3.0);
  float clear = dark * smoothstep(0.02, 0.35, up) * smoothstep(0.05, 0.42, dist);
  col += vec3(0.12, 0.10, 0.20) * band * clear;
  float s = stars(q, 26.0, 0.72, t) + 0.55 * stars(q + 3.7, 52.0, 0.62 - 0.25 * band, t);
  col += vec3(1.0, 0.95, 0.88) * s * clear * (1.0 - 0.6 * water);

  // Halo in the air around the light.
  float halo = exp(-dist * mix(9.0, 5.5, sun));
  col += light * halo * mix(0.34, 0.42, sun);
  col += light * exp(-dist * 26.0) * 0.30;

  // Clouds: long and low, brighter where the light is behind them.
  vec2 cp = vec2(q.x * 2.1 + t * 0.006, q.y * 6.4);
  float puff = fbm(cp + 1.6 * fbm(cp * 0.7 + 5.0 - t * 0.004));
  float cloud = smoothstep(0.50, 0.80, puff) * smoothstep(0.0, 0.12, up) * (1.0 - smoothstep(0.62, 1.0, up));

  // The disc: a lit ball with seas and craters, or a plain bright sun.
  vec2 m = away / r;
  float inside = (1.0 - smoothstep(0.97, 1.02, length(m))) * (1.0 - water); // the path of light stands in below
  float ball = sqrt(max(1.0 - dot(m, m), 0.0));
  float seas = smoothstep(0.42, 0.68, fbm(m * 1.7 + 11.0));
  float pits = fbm(m * 5.5 + 2.0);
  vec3 moon = vec3(0.97, 0.94, 0.86) * (0.50 + 0.52 * ball);
  moon *= 1.0 - 0.27 * seas;
  moon *= 0.86 + 0.26 * pits;
  vec3 disc = mix(moon, vec3(1.0, 0.90, 0.66) * (0.92 + 0.12 * ball), sun);
  col = mix(col, disc, inside);

  vec3 shade = mix(vec3(0.120, 0.095, 0.215), vec3(0.80, 0.46, 0.44), smoothstep(0.0, 0.5, uDay));
  shade = mix(shade, vec3(0.93, 0.89, 0.82), smoothstep(0.5, 1.0, uDay));
  float rim = exp(-dist * 6.5) * (1.0 - 0.45 * smoothstep(0.62, 0.86, puff));
  col = mix(col, shade + light * rim * 0.62, cloud * mix(0.66, 0.60, sun));

  // Water: darker, a little green, with a path of light under the moon.
  if (water > 0.5) {
    col *= mix(vec3(0.50, 0.53, 0.66), vec3(0.72, 0.78, 0.80), smoothstep(0.2, 1.0, uDay));
    float path = exp(-pow((p.x - body.x) / (0.040 + depth * 0.30), 2.0));
    float bits = noise(wave * vec2(1.5, 1.25) + vec2(1.0, -t * 0.9)) * 0.62 + noise(wave * vec2(3.4, 2.9) + vec2(6.0, t * 1.2)) * 0.38;
    float lift = smoothstep(-0.02, 0.10, horizon - body.y); // no path once it has set
    col += light * path * smoothstep(0.78 - 0.32 * path, 0.92 - 0.24 * path, bits) * lift * (0.95 - depth * 0.7);
    col *= 1.0 - 0.55 * smoothstep(0.10, 0.75, depth); // deep and quiet under the controls
  }

  // Fine grain, so the slow gradients don't show bands.
  col += (hash(px + fract(t) * 61.0) - 0.5) / 160.0;
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
