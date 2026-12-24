#version 460 core
#include <flutter/runtime_effect.glsl>

// One glass jug of potion in Jugs (lib/ui/features/play/jugs_scene.dart). Drawn in the jug's own
// frame: x = 0 in the middle, y = 0 at the foot, up is negative y, as on the canvas. The canvas is
// turned while pouring, so the level of the liquid comes in as a line across the jug.

precision highp float;

uniform vec2 uJar;   // half width and height, px
uniform vec3 uLine;  // the surface: height in the middle, slope, and litres as px (0 = empty)
uniform float uWave; // ripples, px
uniform float uTime; // seconds
uniform vec3 uColor;
uniform float uGlow; // 0 to 1: the target amount, shining
uniform vec4 uEdge;  // light around the glass: colour and strength

out vec4 fragColor;

const vec3 WARM = vec3(1.0, 0.70, 0.38);
const vec3 COOL = vec3(0.70, 0.82, 1.0);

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
  float v = 0.55 * noise(p);
  p = p * 2.03 + 17.0;
  v += 0.29 * noise(p);
  p = p * 2.01 + 9.0;
  return v + 0.16 * noise(p);
}

// Rising bubbles, at most one per cell. x: rim, y: highlight.
vec2 bubbles(vec2 p, float cell, float keep, float speed) {
  float col = floor(p.x / cell);
  float v = p.y - uTime * speed * (0.7 + 0.6 * hash(vec2(col, 2.0)));
  vec2 id = vec2(col, floor(v / cell));
  float h = hash(id + 4.0);
  float r = cell * mix(0.08, 0.22, hash(id + 7.7));
  vec2 at = vec2(0.5 + 0.22 * sin(uTime * 1.7 + h * 40.0), 0.5);
  vec2 d = vec2(fract(p.x / cell), fract(v / cell)) - at;
  float len = length(d) * cell;
  float on = step(keep, h);
  float rim = (1.0 - smoothstep(0.0, 1.1, abs(len - r))) + 0.25 * (1.0 - smoothstep(r - 0.6, r, len));
  float dot1 = 1.0 - smoothstep(0.0, r * 0.45 + 0.4, length(d * cell + vec2(r * 0.35, -r * 0.35)));
  return vec2(rim, dot1) * on;
}

void main() {
  vec2 f = FlutterFragCoord().xy;
  float x = f.x;
  float up = -f.y;
  float a = uJar.x;
  float H = uJar.y;
  float e = a * 0.17; // how round the ends look from slightly above
  float nx = clamp(x / a, -1.0, 1.0);
  float z = sqrt(max(1.0 - nx * nx, 0.0));

  // Outline of the jug: straight sides, round foot, a lip that turns out a little.
  float flare = 2.6 * exp(-max(H - up, 0.0) * 0.16);
  float side = abs(x) - a - flare;
  float r = 15.0;
  float cx = max(abs(x) - (a - r), 0.0);
  float foot = -e * z + r - sqrt(max(r * r - cx * cx, 0.0));
  float rimBack = H + e * sqrt(max(1.0 - pow(x / (a + flare), 2.0), 0.0));
  float d = max(side, max(foot - up, up - rimBack));
  float glassMask = 1.0 - smoothstep(-0.7, 0.7, d);

  vec3 col = vec3(0.0); // premultiplied
  float alpha = 0.0;

  // Light around the glass: picked up, hinted, solved.
  float halo = exp(-max(d, 0.0) / 6.5) * (1.0 - glassMask) * uEdge.a;
  col += uEdge.rgb * halo * 0.62;
  alpha += halo * 0.16;

  // Empty glass: nearly nothing in the middle, thicker towards the sides.
  float thick = pow(1.0 - z, 1.6);
  vec3 glass = vec3(0.30, 0.36, 0.56);
  float ga = (0.10 + 0.42 * thick) * glassMask;
  col = mix(col, glass * ga, glassMask);
  alpha = mix(alpha, ga, glassMask);
  col += COOL * 0.24 * thick * glassMask * (0.6 + 0.4 * smoothstep(0.0, H, up));

  // The liquid.
  float ai = a - 3.6;
  float ni = clamp(x / ai, -1.0, 1.0);
  float zi = sqrt(max(1.0 - ni * ni, 0.0));
  float flat1 = 1.0 / (1.0 + 1.4 * abs(uLine.y));
  float wave = uWave * (0.62 * sin(x * 0.115 + uTime * 9.0) + 0.38 * sin(x * 0.21 - uTime * 12.5));
  float mid = uLine.x + uLine.y * x + wave;
  float front = mid - e * zi * flat1;
  float back = mid + e * zi * flat1;
  float inner = foot + 5.0;
  float has = smoothstep(0.2, 1.6, uLine.z);
  float inside = (1.0 - smoothstep(-0.8, 0.4, abs(x) - ai)) * smoothstep(-0.7, 0.7, up - inner) * (1.0 - smoothstep(H - 1.0, H + 1.0, up)) * has;
  float body = inside * (1.0 - smoothstep(-0.7, 0.7, up - front));
  float top = inside * smoothstep(-0.7, 0.7, up - front) * (1.0 - smoothstep(-0.7, 0.7, up - back));

  if (body > 0.0) {
    float deep = clamp((front - up) / max(H, 1.0), 0.0, 1.0);
    // Slow wisps of a lighter colour turning in it.
    vec2 w = vec2(ni * 1.5 + 0.5 * sin(up * 0.018 + uTime * 0.21), up / a * 0.85 - uTime * 0.10);
    float curl = fbm(w + 1.7 * fbm(w * 1.4 + vec2(3.0, uTime * 0.07)));
    vec3 c = mix(uColor * 1.02, uColor * 0.34, smoothstep(0.0, 0.85, deep));
    c = mix(c * 0.42, c, smoothstep(0.02, 0.62, zi));
    c += uColor * 0.62 * smoothstep(0.50, 0.86, curl) * zi;
    c += mix(uColor, vec3(1.0), 0.45) * 0.30 * smoothstep(0.66, 0.92, curl) * zi;
    // The lamp on the right gathers into a bright band on the far left, as in a real bottle.
    c += (uColor * 0.75 + WARM * 0.12) * exp(-pow((ni + 0.60) * 4.2, 2.0)) * (0.35 + 0.65 * exp(-deep * 3.0));
    c += uColor * 0.55 * exp(-max(up - inner, 0.0) * 0.075) * zi; // light held in the thick foot
    vec2 b = bubbles(vec2(x, up), 15.0, 0.74, 13.0) + 0.7 * bubbles(vec2(x + 5.0, up), 8.0, 0.80, 21.0);
    float fade = smoothstep(0.0, 5.0, front - up) * smoothstep(0.15, 0.6, zi);
    c += (mix(uColor, vec3(1.0), 0.55) * b.x * 0.42 + vec3(1.0) * b.y * 0.55) * fade;
    c += mix(uColor, vec3(1.0), 0.4) * uGlow * (0.10 + 0.07 * sin(uTime * 2.4)) * (0.4 + 0.6 * zi);
    // Bright line where the liquid climbs the glass.
    c += mix(uColor, vec3(1.0), 0.7) * 0.60 * (1.0 - smoothstep(0.0, 2.2, front - up));
    float o = 0.955 * body;
    col = mix(col, c, o);
    alpha = mix(alpha, 1.0, o);
  }
  if (top > 0.0) {
    float across = clamp((up - front) / max(back - front, 0.001), 0.0, 1.0);
    vec3 c = mix(uColor * 1.10 + 0.10, uColor * 0.52, across);
    c += COOL * 0.55 * exp(-pow((ni + 0.42) * 4.6, 2.0)) * smoothstep(0.15, 0.55, across); // the window in it
    c += vec3(0.30) * exp(-pow((across - 0.92) * 9.0, 2.0));
    c += uColor * uGlow * 0.25;
    col = mix(col, c, 0.93 * top);
    alpha = mix(alpha, 1.0, 0.93 * top);
  }

  // The thick foot: catches the colour above it.
  float base = glassMask * (1.0 - smoothstep(-0.7, 0.7, up - inner)) * (1.0 - smoothstep(0.86, 1.0, abs(nx)));
  vec3 baseCol = mix(vec3(0.34, 0.40, 0.58), uColor * 0.85 + 0.10, has) * (0.45 + 0.75 * smoothstep(0.2, 1.0, z));
  baseCol += vec3(0.6) * exp(-pow((up - foot - 1.6) / 1.1, 2.0)) * (0.35 + 0.65 * exp(-pow((nx + 0.4) * 3.0, 2.0)));
  col = mix(col, baseCol, base * 0.86);
  alpha = mix(alpha, 1.0, base * 0.86);

  // Reflections on the front: the window with its bar on the left, the lamp on the right.
  float along = up / H;
  float streak = smoothstep(0.80, 0.74, -nx) * smoothstep(0.47, 0.53, -nx);
  streak *= smoothstep(0.10, 0.16, along) * smoothstep(0.93, 0.87, along);
  streak *= 1.0 - 0.85 * (1.0 - smoothstep(1.0, 2.2, abs(up - H * 0.58)));
  col += COOL * streak * (0.10 + 0.24 * smoothstep(0.05, 0.95, along)) * glassMask;
  float line = exp(-pow((nx - 0.80) * 20.0, 2.0)) * smoothstep(0.05, 0.2, along) * smoothstep(1.0, 0.86, along);
  col += WARM * line * 0.62 * glassMask;
  col += COOL * 0.30 * exp(-pow((nx + 0.94) * 26.0, 2.0)) * glassMask;

  // The rim: a ring of thick glass, brightest in front.
  vec2 rq = vec2(x / (a + 2.0), (up - H) / e);
  float ring = abs(length(rq) - 1.0) * e;
  float rimLine = 1.0 - smoothstep(0.7, 2.1, ring * mix(1.0, 2.0, abs(rq.x)));
  float sideLine = (1.0 - smoothstep(0.0, 1.8, abs(abs(x) - a - 1.2))) * (1.0 - smoothstep(0.0, e * 0.7, abs(up - H)));
  rimLine = max(rimLine, sideLine);
  float lit = 0.42 + 0.38 * step(up, H) + 0.5 * exp(-pow((nx + 0.45) * 3.4, 2.0)) + 0.35 * exp(-pow((nx - 0.72) * 5.0, 2.0));
  vec3 rimCol = mix(vec3(0.66, 0.74, 0.95), WARM, smoothstep(0.2, 1.0, nx) * 0.6) * lit;
  rimCol = mix(rimCol, uEdge.rgb * 1.15, 0.6 * uEdge.a);
  col = mix(col, rimCol, rimLine * 0.86);
  alpha = max(alpha, rimLine * 0.86);
  float outline = (1.0 - smoothstep(0.0, 1.6, abs(d + 0.8))) * step(up, H);
  col += mix(COOL * 0.24, uEdge.rgb * 0.9, uEdge.a) * outline;
  alpha = max(alpha, outline * 0.4);

  alpha = clamp(alpha, 0.0, 1.0);
  // Highlights add light: colour may pass alpha a little, never 1.
  fragColor = vec4(clamp(col, 0.0, 1.0), alpha);
}
