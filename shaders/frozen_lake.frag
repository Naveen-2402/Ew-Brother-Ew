#version 460 core
#include <flutter/runtime_effect.glsl>

// The frozen lake behind Ice Slide (lib/ui/features/play/ice_scene.dart): night sky, snowy hills,
// the village on the far shore, snow on the lake and the board swept clear in it. Drawn once into
// an image; the aurora and the lantern's light are added live by ice_light.frag.

precision highp float;

uniform vec2 uSize;     // canvas, px
uniform float uHorizon; // far shore, px from the top
uniform vec4 uBoard;    // left, top, right, bottom of the clear ice, px
uniform float uCell;    // one cell of the board, px

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

vec2 hash2(vec2 p) {
  return vec2(hash(p + 3.7), hash(p + 41.3));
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
  float v = 0.5 * noise(p);
  p = p * 2.03 + 17.0;
  v += 0.25 * noise(p);
  p = p * 2.01 + 9.0;
  v += 0.125 * noise(p);
  p = p * 2.02 + 5.0;
  v += 0.0625 * noise(p);
  return v / 0.9375;
}

float box(vec2 p, vec2 b, float r) {
  vec2 d = abs(p) - b + r;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

// Distance to the nearest border between broken plates of ice.
float plates(vec2 p) {
  vec2 n = floor(p);
  vec2 f = fract(p);
  float d1 = 9.0;
  float d2 = 9.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      float d = length(g + hash2(n + g) - f);
      if (d < d1) {
        d2 = d1;
        d1 = d;
      } else if (d < d2) {
        d2 = d;
      }
    }
  }
  return d2 - d1;
}

// A row of snowy pines: how much of [p] they cover (x along the shore, y up) and their snow.
vec2 pines(vec2 p, float pitch, float tall, float seed) {
  float id = floor(p.x / pitch);
  float cover = 0.0;
  float snow = 0.0;
  for (int i = -1; i <= 1; i++) {
    float k = id + float(i);
    float h = tall * (0.55 + 0.65 * hash(vec2(k, seed)));
    float cx = (k + 0.5 + 0.5 * (hash(vec2(k, seed + 2.0)) - 0.5)) * pitch;
    float y = p.y / h;
    if (y < 0.0 || y > 1.0) continue;
    float tier = fract(y * 4.6);
    float w = h * 0.30 * (1.0 - y) * (1.0 - 0.42 * tier) + 0.3;
    float dx = abs(p.x - cx);
    float in1 = 1.0 - smoothstep(w - 0.5, w + 0.5, dx);
    cover = max(cover, in1);
    snow = max(snow, in1 * smoothstep(0.62, 0.95, 1.0 - tier) * step(p.x, cx + w * 0.4));
  }
  return vec2(cover, snow);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  vec3 col;

  if (p.y < uHorizon) {
    float up = (uHorizon - p.y) / u; // units above the shore
    float high = clamp((uHorizon - p.y) / uHorizon, 0.0, 1.0);
    col = mix(vec3(0.085, 0.165, 0.265), vec3(0.018, 0.028, 0.075), pow(high, 0.6));
    vec2 g = p / u / 9.0;
    vec2 cell = floor(g);
    vec2 at = 0.2 + 0.6 * hash2(cell);
    float s = step(0.70, hash(cell + 9.0)) * (1.0 - smoothstep(0.0, 0.05 + 0.08 * hash(cell + 5.0), length(fract(g) - at)));
    col += vec3(0.85, 0.92, 1.0) * s * smoothstep(0.12, 0.5, high) * 0.85;
    float x = p.x / u;
    // Far hills with lit snow, then nearer ones.
    float r1 = 34.0 + 34.0 * fbm(vec2(x * 0.012 + 3.0, 1.0)) + 9.0 * fbm(vec2(x * 0.06, 4.0));
    float slope1 = fbm(vec2(x * 0.055 + up * 0.045, up * 0.03)) - 0.5;
    vec3 far = mix(vec3(0.085, 0.130, 0.225), vec3(0.260, 0.350, 0.500), smoothstep(-0.10, 0.20, slope1 + (up - r1 + 22.0) * 0.012));
    col = mix(col, far, smoothstep(0.7, -0.7, up - r1));
    float r2 = 14.0 + 24.0 * fbm(vec2(x * 0.017 + 21.0, 2.0)) + 4.0 * fbm(vec2(x * 0.09, 8.0));
    float slope2 = fbm(vec2(x * 0.07 - up * 0.06, up * 0.05 + 7.0)) - 0.5;
    vec3 close = mix(vec3(0.050, 0.085, 0.155), vec3(0.180, 0.260, 0.390), smoothstep(-0.05, 0.22, slope2 + (up - r2 + 12.0) * 0.02));
    col = mix(col, close, smoothstep(0.7, -0.7, up - r2));
    col += vec3(0.10, 0.20, 0.26) * exp(-up * 0.06) * 0.55; // cold haze over the ice
    vec2 t1 = pines(vec2(x, up + 1.0), 7.0, 15.0, 3.0);
    col = mix(col, mix(vec3(0.022, 0.045, 0.085), vec3(0.19, 0.27, 0.38), t1.y * 0.7), t1.x);
    // Three huts of the village, windows lit.
    for (int i = 0; i < 3; i++) {
      float k = float(i);
      vec2 h = vec2(x - uSize.x / u * (0.60 + 0.115 * k) - 6.0 * hash(vec2(k, 1.0)), up);
      float wide = 9.0 - 1.4 * k;
      float wall = box(h - vec2(0.0, 4.5), vec2(wide, 4.5), 0.4);
      float roof = max(abs(h.x) * 0.62 + (h.y - 16.5), 8.4 - h.y);
      col = mix(col, vec3(0.085, 0.055, 0.065), smoothstep(0.5, -0.5, wall));
      col = mix(col, vec3(0.36, 0.45, 0.60) * (0.75 + 0.03 * (h.y - 9.0) * 3.0), smoothstep(0.5, -0.5, roof));
      float win = min(box(h - vec2(-wide * 0.45, 4.6), vec2(1.5, 1.7), 0.3), box(h - vec2(wide * 0.40, 4.6), vec2(1.5, 1.7), 0.3));
      col = mix(col, vec3(1.0, 0.74, 0.34), smoothstep(0.4, -0.4, win));
      col += vec3(1.0, 0.55, 0.20) * 0.38 * exp(-max(win, 0.0) * 0.32);
    }
    vec2 t2 = pines(vec2(x + 31.0, up + 2.0), 13.0, 27.0, 8.0);
    float edge = smoothstep(0.42, 0.30, abs(p.x / uSize.x - 0.72)); // leave the village in view
    float show = 1.0 - edge * step(0.30, p.x / uSize.x);
    col = mix(col, mix(vec3(0.014, 0.030, 0.062), vec3(0.23, 0.32, 0.45), t2.y * 0.8), t2.x * show);
  } else {
    float down = (p.y - uHorizon) / u;
    // Snow lying on the lake, in low drifts lit from the sky.
    vec2 q = p / u;
    float near = smoothstep(0.0, 60.0, down);
    // Long dunes with a lit side and a shaded side, and fine wind lines on them.
    float bend = q.y + 13.0 * noise(vec2(q.x * 0.011 + 3.0, q.y * 0.012)) + 5.0 * noise(vec2(q.x * 0.03, q.y * 0.02 + 8.0));
    float dune = fract(bend / 46.0);
    float lit = smoothstep(0.0, 0.72, dune) * smoothstep(1.0, 0.90, dune);
    lit = 0.20 + 0.62 * lit + 0.10 * (noise(vec2(q.x * 0.035, bend * 0.55)) - 0.5);
    vec3 snow = mix(vec3(0.115, 0.180, 0.315), vec3(0.285, 0.390, 0.570), clamp(lit, 0.0, 1.0));
    snow *= 0.85 + 0.25 * near;
    vec2 sg = q / 5.0;
    vec2 sc = floor(sg);
    float spark = step(0.80, hash(sc + 1.0)) * (1.0 - smoothstep(0.0, 0.11, length(fract(sg) - 0.2 - 0.6 * hash2(sc))));
    snow += vec3(0.8, 0.92, 1.0) * spark * 0.34 * near;
    snow *= mix(1.0, 0.62, smoothstep(uBoard.w, uSize.y, p.y)); // quiet under the buttons
    col = snow;

    // The board: clear dark ice with banks of swept snow around it.
    vec2 mid = 0.5 * (uBoard.xy + uBoard.zw);
    vec2 halfB = 0.5 * (uBoard.zw - uBoard.xy);
    float d = box(p - mid, halfB + 1.5 * u, 7.0 * u) / u;
    float ragged = d + 5.0 * (fbm(q * 0.11 + 2.0) - 0.5) * smoothstep(-1.0, 3.0, d) - 1.0;
    vec2 b = (p - uBoard.xy) / uCell;
    float deep = fbm(b * 0.55 + 4.0);
    vec3 ice = mix(vec3(0.030, 0.105, 0.190), vec3(0.075, 0.235, 0.345), deep);
    ice += vec3(0.05, 0.11, 0.13) * smoothstep(0.55, 0.8, fbm(b * vec2(1.3, 0.8) + 11.0));
    vec2 warp = b * 0.62 + 0.30 * vec2(fbm(b * 0.9), fbm(b * 0.9 + 30.0));
    float vein = plates(warp);
    ice += vec3(0.42, 0.62, 0.72) * (1.0 - smoothstep(0.0, 0.028, vein)) * (0.10 + 0.32 * noise(b * 1.1));
    ice += vec3(0.22, 0.38, 0.46) * (1.0 - smoothstep(0.0, 0.16, vein)) * 0.17; // the crack seen going down
    float vein2 = plates(warp * 2.7 + 8.0);
    ice += vec3(0.35, 0.50, 0.60) * (1.0 - smoothstep(0.0, 0.03, vein2)) * 0.15 * smoothstep(0.5, 0.75, noise(b * 0.8 + 6.0));
    // Air frozen into it.
    vec2 bg = b * 5.0;
    vec2 bc = floor(bg);
    float bub = length(fract(bg) - 0.3 - 0.4 * hash2(bc));
    float br = 0.05 + 0.13 * hash(bc + 2.0);
    float cluster = smoothstep(0.58, 0.74, noise(b * 0.9 + 14.0)) * step(0.45, hash(bc + 8.0));
    ice += vec3(0.55, 0.74, 0.84) * cluster * (0.32 * (1.0 - smoothstep(0.0, 0.05, abs(bub - br))) + 0.10 * step(bub, br));
    // The cells, scored into the ice.
    vec2 c = abs(fract(b + 0.5) - 0.5) * uCell;
    float inner = step(0.02, b.x) * step(0.02, b.y) * step(b.x, (uBoard.z - uBoard.x) / uCell - 0.02) * step(b.y, (uBoard.w - uBoard.y) / uCell - 0.02);
    float score = 1.0 - smoothstep(0.3, 1.1, min(c.x, c.y));
    ice += vec3(0.50, 0.70, 0.82) * score * inner * (0.17 + 0.12 * noise(b * 3.0));
    ice *= 0.95 + 0.10 * mod(floor(b.x) + floor(b.y), 2.0);
    ice *= 1.0 - 0.55 * exp(min(d, 0.0) * 0.30); // shade of the bank
    float onIce = 1.0 - smoothstep(0.0, 1.0, ragged);
    float rise = smoothstep(0.0, 9.0, ragged);
    vec3 bank = mix(vec3(0.66, 0.80, 0.96), snow * 1.12, rise);
    bank *= 0.86 + 0.32 * fbm(q * 0.30);
    col = mix(mix(snow, bank, 1.0 - smoothstep(4.0, 15.0, ragged)), ice, onIce);
  }

  vec2 vig = p / uSize - 0.5;
  col *= 1.0 - 0.55 * dot(vig, vig);
  col += (hash(p) - 0.5) / 128.0;
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
