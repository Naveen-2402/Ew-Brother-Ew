#version 460 core
#include <flutter/runtime_effect.glsl>

// Make the Number, the fire (lib/ui/features/play/forge_scene.dart), added over forge_room.frag:
// flames on the coals and their light on the room. It flares when two numbers fuse.

precision highp float;

uniform vec2 uSize;
uniform vec4 uHearth; // left, top, right, bottom of the opening
uniform float uTime;
uniform float uHeat;  // 0 calm, 1 roaring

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
  return 0.55 * noise(p) + 0.29 * noise(p * 2.03 + 17.0) + 0.16 * noise(p * 4.1 + 9.0);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  float cx = (uHearth.x + uHearth.z) * 0.5;
  float w = (uHearth.z - uHearth.x) * 0.5;
  float flick = 0.86 + 0.14 * noise(vec2(uTime * 5.0, 1.0)) + 0.10 * noise(vec2(uTime * 13.0, 7.0));
  vec3 c = vec3(0.0);
  float x = (p.x - cx) / w;
  float y = (uHearth.w - 16.0 * u - p.y) / u; // up from the coals

  if (abs(x) < 1.0 && y > -16.0 && p.y > uHearth.y) {
    float side = smoothstep(1.0, 0.72, abs(x));
    // Tongues of flame: noise pulled upwards, thinner with height.
    float tall = (44.0 + 74.0 * uHeat) * (0.70 + 0.60 * noise(vec2(x * 3.0, uTime * 0.8)));
    float h = y / tall;
    float n = fbm(vec2(p.x / (17.0 * u) + 0.5 * (noise(vec2(y * 0.05, uTime * 1.6)) - 0.5), y / 27.0 - uTime * 1.9));
    float fl = smoothstep(0.30 + 0.60 * h, 0.62 + 0.60 * h, n + 0.20 * (1.0 - h)) * step(-16.0, y) * side;
    vec3 col = mix(vec3(1.0, 0.70, 0.27), vec3(0.95, 0.22, 0.05), clamp(h * 1.25, 0.0, 1.0));
    c += col * fl * (0.50 + 0.32 * uHeat) * smoothstep(-16.0, 4.0, y);
    // Coals breathing.
    float glowing = fbm(p / (15.0 * u) + vec2(0.0, uTime * 0.16));
    c += vec3(1.0, 0.30, 0.06) * smoothstep(12.0, -10.0, y) * smoothstep(0.42, 0.72, glowing) * 0.55 * side;
    // Heat in the whole opening.
    c += vec3(0.85, 0.23, 0.05) * exp(-max(y, 0.0) / (62.0 + 60.0 * uHeat)) * 0.30 * flick * side;
    // Little sparks going up.
    for (int i = 0; i < 9; i++) {
      float k = float(i);
      float life = fract(uTime * (0.22 + 0.13 * hash(vec2(k, 2.0))) + hash(vec2(k, 3.0)));
      vec2 at = vec2(cx + w * (hash(vec2(k, 5.0)) * 1.5 - 0.75) + sin(life * 9.0 + k) * 7.0 * u, uHearth.w - 20.0 * u - life * (uHearth.w - uHearth.y) * 0.85);
      c += vec3(1.0, 0.62, 0.22) * exp(-length(p - at) / (1.25 * u)) * (1.0 - life) * 1.1;
    }
  }
  // Light on the room.
  float r = length((p - vec2(cx, uHearth.w - 24.0 * u)) * vec2(1.0, 0.80)) / (w * 1.5);
  c += vec3(1.0, 0.40, 0.12) * exp(-r * 2.2) * (0.13 + 0.26 * uHeat) * flick;
  c += (hash(p + fract(uTime)) - 0.5) / 255.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 0.0);
}
