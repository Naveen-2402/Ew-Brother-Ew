#version 460 core
#include <flutter/runtime_effect.glsl>

// The Play tab (lib/ui/features/play/village_scene.dart), what a game's name is made of. Fills the
// whole box; the painter cuts the letters out of it. uKind is the place, as in village_place.frag.

precision highp float;

uniform float uLine; // height of a line of letters
uniform float uKind;
uniform float uLit; // 0 to 1: the stars earned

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

// Clear blue ice with cracks, frosted at the top.
vec3 ice(vec2 q, float y) {
  vec3 c = mix(vec3(0.62, 0.90, 1.00), vec3(0.22, 0.60, 0.86), smoothstep(0.15, 0.95, y));
  c += 0.22 * (fbm(q * vec2(5.0, 9.0)) - 0.5);
  float vein = abs(fbm(q * 3.2 + 6.0) - 0.5);
  c += vec3(0.55, 0.60, 0.55) * smoothstep(0.022, 0.0, vein);
  float snow = 0.36 + 0.10 * noise(vec2(q.x * 7.0, 3.0));
  return mix(c, vec3(0.97, 0.99, 1.0), smoothstep(snow + 0.03, snow - 0.03, y));
}

// Glass, filled with potion as far as the stars go.
vec3 potion(vec2 q, float y) {
  vec3 glass = mix(vec3(0.58, 0.70, 0.74), vec3(0.36, 0.48, 0.54), y);
  float top = mix(0.84, 0.22, uLit) + 0.035 * sin(q.x * 9.0);
  vec3 c = mix(vec3(0.62, 1.00, 0.45), vec3(0.10, 0.66, 0.34), smoothstep(top, 1.0, y));
  vec2 g = q * 9.0;
  vec2 off = vec2(hash(floor(g) + 1.0), hash(floor(g) + 2.0)) * 0.5 + 0.25;
  float d = length(fract(g) - off);
  float r = 0.10 + 0.16 * hash(floor(g) + 5.0);
  c += 0.45 * smoothstep(0.07, 0.0, abs(d - r)) * step(0.45, hash(floor(g) + 7.0));
  c = mix(glass, c, smoothstep(top - 0.015, top + 0.015, y));
  return c + vec3(0.7, 0.9, 0.7) * smoothstep(0.025, 0.0, abs(y - top));
}

// Brick, with windows that light up.
vec3 brick(vec2 q, float y) {
  vec2 g = q * vec2(5.0, 9.0);
  g.x += 0.5 * mod(floor(g.y), 2.0);
  vec2 f = fract(g);
  vec3 c = mix(vec3(0.90, 0.66, 0.54), vec3(1.0, 0.85, 0.66), hash(floor(g)));
  c *= 1.05 - 0.30 * y;
  c = mix(vec3(0.60, 0.42, 0.38), c, smoothstep(0.0, 0.09, min(f.x, 1.0 - f.x) * 1.8) * smoothstep(0.0, 0.12, min(f.y, 1.0 - f.y)));
  // One window in three.
  vec2 w = q * vec2(5.2, 3.4) + vec2(0.0, 0.15);
  vec2 k = abs(fract(w) - 0.5);
  float in1 = smoothstep(0.03, -0.03, max(k.x - 0.17, k.y - 0.24)) * step(0.62, hash(floor(w) + 21.0));
  float on = step(hash(floor(w) + 11.0), 0.10 + 0.90 * uLit);
  return mix(c, mix(vec3(0.30, 0.27, 0.40), vec3(1.0, 0.95, 0.55), on), in1);
}

// Iron out of the fire: white hot below, a dark crust above.
vec3 iron(vec2 q, float y) {
  float n = fbm(q * vec2(5.0, 6.0));
  float heat = clamp(0.44 + 0.62 * y + 0.75 * (n - 0.5) + 0.12 * uLit, 0.0, 1.0);
  vec3 c = mix(vec3(0.62, 0.17, 0.07), vec3(1.0, 0.45, 0.10), smoothstep(0.22, 0.55, heat));
  c = mix(c, vec3(1.0, 0.90, 0.55), smoothstep(0.62, 1.0, heat));
  return c + vec3(1.0, 0.6, 0.2) * 0.5 * smoothstep(0.03, 0.0, abs(n - 0.42));
}

// Fire over still water.
vec3 twin(vec2 q, float y) {
  float cut = 0.58 + 0.030 * sin(q.x * 11.0);
  float n = fbm(vec2(q.x * 6.0, y * 4.0));
  vec3 fire = mix(vec3(1.0, 0.40, 0.14), vec3(1.0, 0.86, 0.42), smoothstep(0.12, 0.60, y + 0.35 * (n - 0.5)));
  float wave = sin((y - cut) * 62.0 + 3.0 * sin(q.x * 5.0));
  vec3 moon = mix(vec3(0.72, 0.89, 1.0), vec3(0.30, 0.55, 0.92), smoothstep(0.58, 0.95, y)) + 0.10 * wave;
  vec3 c = mix(fire, moon, smoothstep(cut - 0.012, cut + 0.012, y));
  return mix(c, vec3(1.0, 0.98, 0.92), smoothstep(0.022, 0.0, abs(y - cut)));
}

// Brass, brushed and polished.
vec3 brass(vec2 q, float y) {
  float s = 0.5 + 0.5 * sin(y * 7.5 - 0.9 + 0.5 * sin(q.x * 0.9));
  vec3 c = mix(vec3(0.74, 0.45, 0.13), vec3(1.0, 0.87, 0.50), s);
  c += 0.10 * (noise(vec2(q.x * 2.0, y * 60.0)) - 0.5);
  float shine = exp(-pow((fract((q.x + y * 0.5) * 0.45) - 0.5) * 9.0, 2.0));
  return c + vec3(0.42, 0.36, 0.22) * shine;
}

// A piece of the sky, with stars that join up.
vec3 starry(vec2 q) {
  vec3 c = mix(vec3(0.33, 0.36, 0.86), vec3(0.66, 0.44, 0.88), fbm(q * 1.4 + 2.0));
  c = mix(c, vec3(0.38, 0.72, 0.98), smoothstep(0.45, 0.8, fbm(q * 2.1 + 20.0)) * 0.7);
  for (int i = 0; i < 2; i++) {
    vec2 g = q * (i == 0 ? 6.0 : 12.0) + float(i) * 5.0;
    vec2 off = vec2(hash(floor(g) + 1.0), hash(floor(g) + 2.0)) * 0.6 + 0.2;
    vec2 d = fract(g) - off;
    float ray = 0.012 / (abs(d.x * d.y) * 14.0 + 0.012);
    float s = smoothstep(0.17, 0.02, length(d)) + 0.55 * ray * smoothstep(0.42, 0.0, length(d));
    c += vec3(1.0, 0.98, 0.90) * s * step(0.35, hash(floor(g) + 9.0));
  }
  return c;
}

// Letter paper with an airmail border.
vec3 paper(vec2 q, float y) {
  vec3 c = vec3(0.985, 0.935, 0.820) * (0.92 + 0.12 * fbm(q * 7.0));
  float band = fract((q.x + y) * 1.7);
  vec3 mail = mix(vec3(0.84, 0.24, 0.22), vec3(0.20, 0.38, 0.70), step(0.5, band));
  float gap = smoothstep(0.10, 0.13, abs(fract(band * 2.0) - 0.5));
  return mix(c, mix(mail, c, 1.0 - gap), smoothstep(0.62, 0.635, y));
}

void main() {
  vec2 q = FlutterFragCoord().xy / uLine;
  float y = fract(q.y); // within the line
  vec3 c;
  if (uKind < 0.5) {
    c = ice(q, y);
  } else if (uKind < 1.5) {
    c = potion(q, y);
  } else if (uKind < 2.5) {
    c = brick(q, y);
  } else if (uKind < 3.5) {
    c = iron(q, y);
  } else if (uKind < 4.5) {
    c = twin(q, y);
  } else if (uKind < 5.5) {
    c = brass(q, y);
  } else if (uKind < 6.5) {
    c = starry(q);
  } else {
    c = paper(q, y);
  }
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
