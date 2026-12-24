#version 460 core
#include <flutter/runtime_effect.glsl>

// The potion shop behind Jugs (lib/ui/features/play/jugs_scene.dart): a plastered wall, a moonlit
// window, an oil lamp, shelves of out-of-focus bottles, the copper pipe over the jugs and the
// counter they stand on. Drawn once into an image, so it may cost more than a live shader.

precision highp float;

uniform vec2 uSize;     // canvas, px
uniform float uCounter; // back edge of the counter, px from the top
uniform float uPipe;    // middle of the pipe, px from the top; below 0 = no pipe (share levels)
uniform vec3 uJars;     // middle of each jug, px; below 0 = no such jug

out vec4 fragColor;

const vec3 WARM = vec3(1.0, 0.66, 0.32);
const vec3 COOL = vec3(0.52, 0.66, 1.0);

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

// Potion colours, never the green of a solved jug.
vec3 potion(float h) {
  vec3 c = vec3(0.26, 0.56, 0.95);
  c = mix(c, vec3(0.80, 0.30, 0.62), step(0.22, h));
  c = mix(c, vec3(0.96, 0.58, 0.20), step(0.44, h));
  c = mix(c, vec3(0.52, 0.34, 0.90), step(0.66, h));
  return mix(c, vec3(0.20, 0.66, 0.68), step(0.86, h));
}

// One row of bottles standing on y = 0 ([p] in units of 1/360 of the width, y up), out of focus by [blur].
vec4 bottles(vec2 p, float pitch, float seed, float blur) {
  float id = floor(p.x / pitch);
  float h = hash(vec2(id, seed));
  float k = hash(vec2(id + 3.1, seed + 1.7));
  float m = hash(vec2(id + 8.4, seed + 5.2));
  if (h > 0.90) return vec4(0.0); // a gap on the shelf
  vec2 q = vec2(p.x - (id + 0.5) * pitch + (m - 0.5) * pitch * 0.14, p.y);
  float tall = mix(20.0, 38.0, k);
  float wide = pitch * mix(0.27, 0.40, m);
  float d;
  float neck = box(q - vec2(0.0, tall + 5.0), vec2(wide * 0.34, 8.0), 1.5);
  if (h < 0.34) {
    d = min(length(q - vec2(0.0, wide)) - wide, box(q - vec2(0.0, wide * 2.0 + 2.0), vec2(wide * 0.26, wide * 0.6 + 4.0), 1.5));
    tall = wide * 2.6 + 2.0;
  } else if (h < 0.66) {
    d = min(box(q - vec2(0.0, tall * 0.5), vec2(wide, tall * 0.5), 5.0), neck);
    tall += 13.0;
  } else {
    d = min(box(q - vec2(0.0, tall * 0.36), vec2(wide * 1.12, tall * 0.36), 3.0), box(q - vec2(0.0, tall * 0.76), vec2(wide * 0.9, 2.5), 1.0));
    tall *= 0.83;
  }
  float a = 1.0 - smoothstep(-blur, blur, d);
  float fill = tall * mix(0.35, 0.72, hash(vec2(id + 1.3, seed + 9.0)));
  vec3 c = potion(k);
  float inside = 1.0 - smoothstep(-blur * 1.5, blur * 1.5, q.y - fill);
  vec3 glass = vec3(0.17, 0.17, 0.27);
  vec3 col = mix(glass, c * mix(0.62, 0.26, clamp(q.y / max(fill, 1.0), 0.0, 1.0)), inside);
  col += COOL * 0.24 * exp(-pow((q.x + wide * 0.55) / (1.2 + blur), 2.0));       // window on the glass
  col += WARM * 0.30 * exp(-pow((q.x - wide * 0.66) / (1.0 + blur), 2.0));       // lamp on the glass
  col = mix(col, vec3(0.36, 0.23, 0.15), smoothstep(tall - 5.0, tall - 3.0, q.y)); // cork or lid
  return vec4(col, a);
}

// A lit copper tube: [v] runs -1 to 1 across it.
vec3 copper(float v, float grain) {
  float n = sqrt(max(1.0 - v * v, 0.0));
  vec3 c = vec3(0.34, 0.15, 0.09) * (0.35 + 0.85 * n);
  c += vec3(1.0, 0.62, 0.40) * 0.75 * exp(-pow((v + 0.42) * 5.0, 2.0));
  c += WARM * 0.16 * exp(-pow((v - 0.62) * 6.0, 2.0));
  return c * (0.82 + 0.3 * grain) + vec3(0.02, 0.10, 0.09) * smoothstep(0.55, 0.85, grain); // a little verdigris
}

// The spout over the jug at [x]: a collar, a short bend and a brass wheel.
vec4 spout(vec2 p, float x, float u) {
  if (x < 0.0) return vec4(0.0);
  vec2 q = (p - vec2(x, uPipe)) / u;
  float collar = box(q, vec2(9.0, 8.5), 2.0);
  float drop = box(q - vec2(0.0, 13.0), vec2(5.0, 9.0), 1.0);
  float lip = box(q - vec2(0.0, 21.0), vec2(6.6, 2.4), 1.2);
  float d = min(collar, min(drop, lip));
  float a = 1.0 - smoothstep(-0.6, 0.6, d);
  float v = collar < 0.0 ? q.y / 8.5 : q.x / (lip < 0.0 ? 6.6 : 5.0);
  vec3 c = copper(clamp(v, -1.0, 1.0), noise(p * 0.12));
  // The wheel above the collar.
  vec2 w = q - vec2(0.0, -15.0);
  float ring = abs(length(w * vec2(1.0, 2.3)) - 9.0) - 1.5;
  float stem = box(q - vec2(0.0, -11.0), vec2(1.5, 5.0), 0.5);
  float wheel = min(ring, stem);
  float wa = 1.0 - smoothstep(-0.6, 0.6, wheel);
  vec3 brass = mix(vec3(0.42, 0.26, 0.10), vec3(1.0, 0.80, 0.42), smoothstep(6.0, -8.0, w.x + w.y * 2.0));
  return vec4(mix(c, brass, wa), max(a, wa));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0; // the same unit as JugsLayout
  float counter = uCounter;
  vec2 lamp = vec2(uSize.x * 0.875, counter * 0.335);
  float lx = lamp.x / u;
  vec2 win = vec2(uSize.x * 0.205, counter * 0.40);
  float room = clamp(p.y / counter, 0.0, 1.0);

  // Lime plaster: blotches, trowel strokes, a few hairline cracks.
  vec2 q = p / uSize.x;
  float blotch = fbm(q * 5.0 + 2.0);
  float stroke = fbm(q * vec2(9.0, 26.0) + 7.0);
  vec3 wall = mix(vec3(0.115, 0.085, 0.165), vec3(0.215, 0.150, 0.235), blotch);
  wall *= 0.84 + 0.30 * stroke;
  float crack = abs(fbm(q * 7.0 + 31.0) - 0.5);
  wall *= 1.0 - 0.38 * (1.0 - smoothstep(0.0, 0.010, crack)) * smoothstep(0.52, 0.66, blotch);
  // Worn away low down: old brick shows through.
  float worn = smoothstep(0.56, 0.68, fbm(q * 4.0 + 13.0) + 0.16 * room - 0.06);
  vec2 bq = p / u / vec2(30.0, 13.0);
  bq.x += 0.5 * mod(floor(bq.y), 2.0);
  vec2 bf = abs(fract(bq) - 0.5);
  float joint = max(smoothstep(0.44, 0.48, bf.x), smoothstep(0.38, 0.46, bf.y));
  vec3 brick = mix(vec3(0.270, 0.125, 0.120), vec3(0.200, 0.090, 0.110), hash(floor(bq))) * (0.8 + 0.4 * noise(p * 0.3));
  wall = mix(wall, mix(brick, vec3(0.13, 0.10, 0.15), joint), worn * 0.75);
  vec3 col = wall;

  // The window: deep blue night, a moon, hills, wooden bars.
  vec2 wq = (p - win) / u;
  float hw = 37.0;
  float hh = 46.0;
  float arch = wq.y < -hh + hw ? length(wq - vec2(0.0, -hh + hw)) - hw : max(abs(wq.x) - hw, wq.y - hh);
  vec3 sky = mix(vec3(0.075, 0.090, 0.225), vec3(0.265, 0.260, 0.520), smoothstep(-hh, hh, wq.y));
  vec2 mq = wq - vec2(9.0, -16.0);
  sky += COOL * 0.55 * exp(-length(mq) * 0.055);
  float moon = 1.0 - smoothstep(9.2, 10.4, length(mq));
  sky = mix(sky, vec3(0.97, 0.95, 0.88) * (0.80 + 0.26 * noise(mq * 0.34 + 4.0)), moon);
  vec2 sg = floor(wq / 7.0);
  float star = step(0.80, hash(sg + 2.0)) * (1.0 - smoothstep(0.0, 1.0, length(fract(wq / 7.0) - 0.5) * 7.0 - 0.4));
  sky += vec3(0.9, 0.9, 1.0) * star * (1.0 - moon) * smoothstep(20.0, -10.0, wq.y);
  float hill = 22.0 - 9.0 * noise(vec2(wq.x * 0.05 + 2.0, 1.0)) - 4.0 * noise(vec2(wq.x * 0.16, 4.0));
  sky = mix(sky, vec3(0.055, 0.050, 0.120), smoothstep(-0.7, 0.7, wq.y - hill));
  float bar = min(abs(wq.x), abs(wq.y + 2.0)) - 1.7;
  sky = mix(sky, vec3(0.075, 0.045, 0.065), 1.0 - smoothstep(-0.6, 0.6, bar));
  float reveal = smoothstep(7.0, 6.0, arch) * smoothstep(-0.6, 0.6, arch); // the thick edge of the wall
  col = mix(col, mix(vec3(0.24, 0.20, 0.33), vec3(0.40, 0.42, 0.66), smoothstep(-30.0, 40.0, wq.y - wq.x)), reveal);
  col = mix(col, sky, 1.0 - smoothstep(-0.6, 0.6, arch));
  float sill = box(wq - vec2(0.0, hh + 5.0), vec2(hw + 10.0, 3.6), 1.0);
  col = mix(col, vec3(0.36, 0.33, 0.50) * (1.1 - 0.10 * (wq.y - hh)), 1.0 - smoothstep(-0.6, 0.6, sill));

  // Shelves of bottles, softer the further from the counter.
  float s1 = counter * 0.62;
  float s2 = counter * 0.865;
  vec2 b1 = vec2(p.x, s1 - p.y) / u;
  if (b1.x > 122.0 && b1.y > 0.0 && b1.y < 74.0) {
    vec4 b = bottles(b1 - vec2(122.0, 0.0), 29.0, 3.0, 1.5);
    col = mix(col, b.rgb * 0.86, b.a);
  }
  vec2 b2 = vec2(p.x, s2 - p.y) / u;
  if (b2.y > 0.0 && b2.y < 74.0) {
    vec4 b = bottles(b2, 33.0, 11.0, 1.5);
    col = mix(col, b.rgb * 0.80, b.a);
  }
  float grain = fbm(vec2(q.x * 7.0, q.y * 90.0));
  vec3 plank = mix(vec3(0.165, 0.090, 0.080), vec3(0.290, 0.165, 0.120), grain);
  float o1 = max(118.0 - b1.x, abs(b1.y + 4.0) - 4.0);
  float o2 = b2.y > -8.0 && b2.y < 0.0 ? -1.0 : 1.0;
  col *= 1.0 - 0.55 * exp(-max(-b1.y - 8.0, 0.0) * 0.12) * step(b1.y, -8.0) * smoothstep(112.0, 122.0, b1.x); // shadow under
  col *= 1.0 - 0.55 * exp(-max(-b2.y - 8.0, 0.0) * 0.12) * step(b2.y, -8.0);
  col = mix(col, plank * (1.25 + 0.11 * b1.y), 1.0 - smoothstep(-0.7, 0.7, o1));
  col = mix(col, plank * (1.25 + 0.11 * b2.y), step(o2, 0.0));

  // Moonlight falls through the window into the room, with dust in it.
  vec2 bd = normalize(vec2(0.62, 0.78));
  vec2 br = (p - win) / u;
  float beamAlong = dot(br, bd);
  float beamAcross = dot(br, vec2(bd.y, -bd.x));
  float beam = smoothstep(38.0, 20.0, abs(beamAcross)) * smoothstep(20.0, 90.0, beamAlong) * exp(-beamAlong * 0.0045);
  beam *= 0.72 + 0.5 * fbm(vec2(beamAcross * 0.06, beamAlong * 0.012) + 3.0);
  col += COOL * beam * 0.115;
  float mote = step(0.955, hash(floor(p / u / 5.0) + 0.5)) * (1.0 - smoothstep(0.2, 1.0, length(fract(p / u / 5.0) - 0.5) * 5.0));
  col += vec3(0.8, 0.88, 1.0) * mote * beam * 0.42;

  // The lamp: hung by a chain, its light on everything around it.
  vec2 lq = (p - lamp) / u;
  float far = length(lq);
  col += col * WARM * 3.4 * exp(-far * 0.0125);
  col += WARM * (0.30 * exp(-far * 0.045) + 0.055 * exp(-far * 0.012));
  float chain = abs(lq.x) - (0.9 + 0.5 * step(0.5, fract(lq.y / 5.0)));
  col = mix(col, vec3(0.42, 0.27, 0.14), (1.0 - smoothstep(-0.4, 0.4, chain)) * step(lq.y, -22.0));
  float cap = box(lq - vec2(0.0, -19.0), vec2(8.0 + 0.45 * (lq.y + 24.0), 4.0), 1.5);
  float cup = box(lq - vec2(0.0, 17.0), vec2(11.0, 3.2), 1.5);
  float globe = length(lq * vec2(1.0, 0.86)) - 14.0;
  float gl = 1.0 - smoothstep(-0.8, 0.8, globe);
  col = mix(col, col * 0.4 + vec3(1.0, 0.60, 0.24) * 0.62 + WARM * 0.22 * smoothstep(-14.0, 0.0, globe), gl);
  vec2 fl = lq - vec2(0.0, 5.0);
  float flame = length(vec2(fl.x * (1.5 + 0.09 * (2.0 - fl.y)), fl.y * 0.62)) - 4.6;
  col += vec3(1.0, 0.72, 0.34) * 0.75 * exp(-length(fl * vec2(1.0, 0.75)) * 0.16) * gl;
  col = mix(col, vec3(1.0, 0.97, 0.84), (1.0 - smoothstep(-1.4, 1.2, flame)) * gl);
  vec3 brass = mix(vec3(0.95, 0.70, 0.34), vec3(0.34, 0.18, 0.08), smoothstep(-9.0, 9.0, lq.x));
  col = mix(col, brass, 1.0 - smoothstep(-0.6, 0.6, min(cap, cup)));

  // The pipe across the room, with a tap over each jug.
  if (uPipe > 0.0) {
    float v = (p.y - uPipe) / (5.2 * u);
    float below = (p.y - uPipe) / u;
    col *= 1.0 - 0.34 * smoothstep(4.0, 8.0, below) * exp(-max(below - 8.0, 0.0) * 0.16);
    col = mix(col, copper(clamp(v, -1.0, 1.0), noise(vec2(p.x * 0.05, p.y * 0.4) / u)), 1.0 - smoothstep(0.90, 1.02, abs(v)));
    vec4 s = spout(p, uJars.x, u);
    col = mix(col, s.rgb, s.a);
    s = spout(p, uJars.y, u);
    col = mix(col, s.rgb, s.a);
    s = spout(p, uJars.z, u);
    col = mix(col, s.rgb, s.a);
  }

  // The counter: a polished top seen from slightly above, a copper gutter, then the panelled front.
  float cy = (p.y - counter) / u;
  if (cy > 0.0) {
    float top = 30.0;
    if (cy < top) {
      float near = cy / top;
      float g = fbm(vec2(q.x * 5.0 + near * 0.4, near * 5.0 + 3.0)) * 0.6 + 0.4 * fbm(vec2(q.x * 9.0, near * 26.0));
      vec3 wood = mix(vec3(0.200, 0.098, 0.070), vec3(0.430, 0.225, 0.130), g);
      wood *= 0.62 + 0.55 * near;
      wood += COOL * 0.10 * exp(-pow((p.x / u - 118.0 - cy) / 34.0, 2.0)); // the moon on the polish
      wood += WARM * 0.34 * exp(-pow((p.x / u - lx) / 46.0, 2.0)) * (0.35 + 0.65 * near);
      col = wood * (1.0 - 0.55 * exp(-cy * 0.42));
      float gv = (cy - 22.0) / 5.0;
      if (abs(gv) < 1.0) {
        vec3 c = copper(-gv * 0.96, noise(vec2(p.x * 0.05, 3.0))) * 0.72; // hollow: lit from below
        c *= 0.45 + 0.75 * smoothstep(-0.7, 0.9, gv);
        col = mix(col, c, 1.0 - smoothstep(0.86, 1.0, abs(gv)));
      }
    } else {
      float fy = cy - top;
      float px = p.x / u;
      float board = floor(px / 45.0);
      float bx = fract(px / 45.0) * 45.0;
      float g = fbm(vec2(px * 0.20 + board * 7.0, fy * 0.018 + board * 3.0)) * 0.65 + 0.35 * fbm(vec2(px * 0.9 + board, fy * 0.05));
      vec3 wood = mix(vec3(0.120, 0.060, 0.066), vec3(0.265, 0.140, 0.108), g);
      wood *= 1.0 - 0.6 * exp(-min(bx, 45.0 - bx) * 0.9);
      wood *= mix(1.0, 0.42, smoothstep(0.0, 190.0, fy));
      wood += WARM * 0.085 * exp(-length(vec2(px - lx, fy * 0.8)) * 0.014);
      col = wood * (1.0 - 0.75 * exp(-max(fy - 5.0, 0.0) * 0.22) * step(5.0, fy));
      if (fy < 5.0) col = mix(vec3(0.62, 0.35, 0.20), vec3(0.19, 0.09, 0.07), fy / 5.0) * (0.8 + 0.4 * g); // rounded edge
    }
  }

  // Corners fall dark; the top stays calm under the text.
  vec2 vig = (p / uSize - vec2(0.5, 0.5)) * vec2(1.0, 0.82);
  col *= 1.0 - 0.95 * dot(vig, vig);
  col *= mix(0.62, 1.0, smoothstep(0.0, counter * 0.30, p.y));
  col += (hash(p) - 0.5) / 128.0;
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
