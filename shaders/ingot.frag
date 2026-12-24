#version 460 core
#include <flutter/runtime_effect.glsl>

// Make the Number, one ingot (lib/ui/features/play/forge_scene.dart). Dark iron when cold; the
// number on it is painted in Dart. (0, 0) is its middle.

precision highp float;

uniform float uHalf; // half its side, px
uniform float uHeat; // 0 cold, 1 white hot
uniform float uPick; // 0 to 1: chosen
uniform float uGold; // 0 to 1: the target, made
uniform float uSeed;
uniform float uTime;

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

float box(vec2 p, vec2 b, float r) {
  vec2 d = abs(p) - b + r;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

// Height of the ingot: a block with sloping sides and a shallow dish for the number.
float tall(vec2 q) {
  float d = box(q, vec2(0.93, 0.93), 0.30);
  float up = smoothstep(0.0, -0.24, d);
  float dish = smoothstep(-0.30, -0.40, d);
  float dents = (fbm(q * 3.4 + uSeed * 19.0) - 0.5) * 0.30;
  return up - 0.30 * dish + dents * up;
}

vec3 glow(float h) {
  vec3 c = mix(vec3(0.42, 0.03, 0.01), vec3(1.0, 0.27, 0.04), smoothstep(0.0, 0.45, h));
  c = mix(c, vec3(1.0, 0.66, 0.20), smoothstep(0.40, 0.75, h));
  return mix(c, vec3(1.0, 0.95, 0.80), smoothstep(0.75, 1.0, h));
}

void main() {
  vec2 q = FlutterFragCoord().xy / uHalf;
  float px = 0.8 / uHalf;
  float d = box(q, vec2(0.93, 0.93), 0.30);
  vec4 o = vec4(0.0);
  // Shadow, and light thrown on the rack.
  float sh = 0.62 * smoothstep(0.30, -0.12, box(q - vec2(0.03, 0.14), vec2(0.90), 0.30));
  o = vec4(vec3(0.02, 0.008, 0.005) * sh, sh);
  float halo = exp(-max(d, 0.0) * 5.5) * max(uHeat * 0.85, max(uPick * 0.62, uGold * 0.70));
  vec3 hc = mix(vec3(1.0, 0.42, 0.11), vec3(1.0, 0.78, 0.33), uGold);
  o = vec4(mix(o.rgb, hc, halo * 0.75), o.a + (1.0 - o.a) * halo * 0.75);

  float e = 0.02;
  float h0 = tall(q);
  vec3 n = normalize(vec3(tall(q - vec2(e, 0.0)) - tall(q + vec2(e, 0.0)), tall(q - vec2(0.0, e)) - tall(q + vec2(0.0, e)), 0.115));
  float key = max(dot(n, normalize(vec3(-0.45, -0.72, 0.60))), 0.0);
  float low = max(dot(n, normalize(vec3(0.10, 0.90, 0.30))), 0.0);
  float hi = pow(max(dot(n, normalize(vec3(-0.28, -0.48, 0.86))), 0.0), 22.0);
  float grain = fbm(q * 9.0 + uSeed * 7.0);
  vec3 metal = mix(vec3(0.090, 0.092, 0.115), vec3(0.200, 0.200, 0.235), grain);
  metal = mix(metal, mix(vec3(0.42, 0.24, 0.05), vec3(0.80, 0.52, 0.16), grain), uGold);
  vec3 c = metal * (0.32 + 1.35 * key) + metal * hi * 1.4;
  c += mix(vec3(0.85, 0.30, 0.08), vec3(1.0, 0.70, 0.30), uGold) * low * 0.42; // fire below
  // Chosen: the edge heats up. Hot: all of it, scale flaking off dark.
  float rim = smoothstep(-0.36, -0.05, d);
  float hot = clamp(uHeat * 1.05 + uPick * (0.16 + 0.56 * rim) * (0.90 + 0.10 * sin(uTime * 5.0)), 0.0, 1.0);
  float scale = smoothstep(0.52, 0.66, fbm(q * 5.0 + uSeed * 3.0 + 9.0)) * smoothstep(1.0, 0.55, uHeat);
  vec3 g = glow(clamp(hot * (0.86 + 0.24 * grain), 0.0, 1.0));
  c = mix(c, g * (0.80 + 0.35 * key), smoothstep(0.02, 0.35, hot) * (1.0 - 0.40 * scale));
  // The gold one shines: a band of light passes.
  float band = q.x + q.y * 0.6 - (fract(uTime * 0.28) * 5.0 - 2.5);
  c += vec3(1.0, 0.92, 0.70) * uGold * exp(-band * band * 14.0) * 0.45;
  // A thin bright line keeps cold ones apart from the dark hearth.
  c += vec3(0.60, 0.42, 0.34) * smoothstep(0.045, 0.0, abs(d + 0.035)) * 0.42 * (1.0 - uHeat);
  float a = smoothstep(px, -px, d);
  o = vec4(mix(o.rgb, c, a), o.a + (1.0 - o.a) * a);
  fragColor = clamp(o, 0.0, 1.0);
}
