#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// A room of the library (lib/ui/features/focus/library/room_scene.dart): a Chettinad hall, traced
// as a box with teak pillars. The Athangudi tile floor is polished and mirrors the room; light
// comes through barred windows on the left, or through an open roof, with dust in it, and from a
// brass lamp. Books, readers and furniture are painted on top with the same camera.

uniform vec2 uSize;     // px
uniform float uTime;    // seconds
uniform float uDay;     // 0 night, 1 day
uniform float uLight;   // 1 open, 0 locked (dark)
uniform float uSky;     // 0 windows, 1 open roof
uniform float uPattern; // tile pattern, 0 to 4
uniform vec3 uWall;     // plaster
uniform vec3 uDado;     // painted lower wall
uniform vec3 uTileA;    // tile ground
uniform vec3 uTileB;    // tile motif
uniform vec3 uTileC;    // tile accent

out vec4 fragColor;

// The room, in metres. Same numbers in room_scene.dart.
const float W = 2.7;      // half width
const float H = 3.7;      // height
const float D = 7.2;      // depth
const float EYE = 1.55;   // camera height
const float FOCAL = 0.83; // of the width
const float HORIZON = 0.44;
const vec3 LAMP = vec3(0.0, 2.45, 4.3);
const vec3 TEAK = vec3(0.36, 0.19, 0.10);

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 1 inside [a, b], soft edges.
float band(float a, float b, float x, float e) {
  return smoothstep(a - e, a + e, x) * (1.0 - smoothstep(b - e, b + e, x));
}

// How open the left wall is at (z, y): two tall windows with iron bars.
float windows(vec2 q, float e) {
  float z = abs(q.x - 3.55) - 1.25;
  float open = band(-0.62, 0.62, z, e) * band(0.85, 2.95, q.y, e);
  float bars = smoothstep(0.018, 0.018 + e, abs(fract(z / 0.2) - 0.5) * 0.2);
  float rail = smoothstep(0.03, 0.03 + e, abs(q.y - 2.2));
  return open * bars * rail;
}

// How open the roof is at (x, z).
float roofHole(vec2 q, float e) {
  float open = band(-1.35, 1.35, q.x, e) * band(2.7, 5.5, q.y, e);
  float beams = smoothstep(0.04, 0.04 + e, abs(fract(q.x / 0.9) - 0.5) * 0.9);
  return open * beams;
}

// Sun (or moon) reaching point p.
float sun(vec3 p, float e) {
  vec3 a = p + vec3(-1.0, 0.72, 0.16) * (p.x + W);
  vec3 b = p + vec3(-0.30, 1.0, 0.12) * (H - p.y);
  return mix(windows(a.zy, e), roofHole(b.xz, e), uSky);
}

vec3 sunTone() { return mix(vec3(0.20, 0.27, 0.55), vec3(1.55, 1.12, 0.66), uDay); }

vec3 skyTone(vec2 q) {
  vec3 day = mix(vec3(1.0, 0.90, 0.70), vec3(0.52, 0.78, 0.92), clamp(q.y * 0.35 - 0.2, 0.0, 1.0));
  vec2 g = q * 9.0;
  float star = step(0.93, hash(floor(g))) * (1.0 - smoothstep(0.0, 0.22, length(fract(g) - 0.5)));
  star *= 0.6 + 0.4 * sin(uTime * 1.5 + 40.0 * hash(floor(g) + 3.0));
  vec3 night = vec3(0.07, 0.07, 0.19) + vec3(0.9, 0.88, 0.8) * star;
  return mix(night, day * 1.25, uDay);
}

vec3 lightAt(vec3 p, vec3 n, float e) {
  vec3 amb = mix(vec3(0.17, 0.15, 0.27), vec3(0.74, 0.68, 0.62), uDay);
  // Skylight falls off away from the opening.
  float open = mix(0.75 + 0.25 * (1.0 - smoothstep(-W, W, p.x)), 0.7 + 0.45 * exp(-0.35 * dot(p.xz - vec2(0.0, 4.1), p.xz - vec2(0.0, 4.1))), uSky);
  vec3 l = LAMP - p;
  float d2 = dot(l, l);
  float lamp = (0.25 + 0.75 * max(dot(n, l) / sqrt(d2), 0.0)) / (1.0 + 0.42 * d2);
  // Corners are darker.
  float ao = smoothstep(0.0, 0.7, W - abs(p.x) + 0.25) * smoothstep(-0.35, 0.6, p.y) * smoothstep(-0.2, 0.9, H - p.y);
  return (amb * open * (0.55 + 0.45 * ao)
      + vec3(1.9, 1.12, 0.48) * lamp * (1.0 - 0.72 * uDay)
      + sunTone() * sun(p, e) * max(dot(n, normalize(mix(vec3(-1.0, 0.72, 0.16), vec3(-0.30, 1.0, 0.12), uSky))), 0.0));
}

vec3 teak(vec2 q) {
  float g = noise(vec2(q.x * 26.0, q.y * 1.7)) * 0.6 + noise(vec2(q.x * 70.0, q.y * 3.0)) * 0.4;
  return TEAK * (0.72 + 0.6 * g);
}

// One tile, p in 0..1: returns weights (ground, motif, accent).
vec3 tile(vec2 p, float e) {
  vec2 c = p - 0.5;
  float r = length(c);
  float a = atan(c.y, c.x);
  float corner = length(abs(c) - 0.5);
  float m = 0.0;
  float k = 0.0;
  if (uPattern < 0.5) { // eight-petal flower, quarter rings in the corners
    float petal = 0.34 * (0.45 + 0.55 * abs(cos(a * 4.0)));
    m = 1.0 - smoothstep(petal - e, petal + e, r);
    m = max(m, band(0.20, 0.27, corner, e));
    k = max(1.0 - smoothstep(0.09 - e, 0.09 + e, r), 1.0 - smoothstep(0.12 - e, 0.12 + e, corner));
  } else if (uPattern < 1.5) { // star in a diamond
    float dia = abs(c.x) + abs(c.y);
    m = 1.0 - smoothstep(0.5 - e, 0.5 + e, dia);
    float star = min(max(abs(c.x), abs(c.y)), dia * 0.7071);
    k = 1.0 - smoothstep(0.19 - e, 0.19 + e, star);
    k -= 1.0 - smoothstep(0.08 - e, 0.08 + e, r);
  } else if (uPattern < 2.5) { // interlaced circles
    float d1 = min(length(c - vec2(0.5, 0.0)), length(c + vec2(0.5, 0.0)));
    float d2 = min(length(c - vec2(0.0, 0.5)), length(c + vec2(0.0, 0.5)));
    m = max(1.0 - smoothstep(0.5 - e, 0.5 + e, d1), 0.0) * (1.0 - smoothstep(0.5 - e, 0.5 + e, d2));
    k = 1.0 - smoothstep(0.08 - e, 0.08 + e, r);
    k = max(k, 1.0 - smoothstep(0.10 - e, 0.10 + e, corner));
  } else if (uPattern < 3.5) { // tumbling squares
    float dia = abs(c.x) + abs(c.y);
    m = band(0.30, 0.42, dia, e);
    k = 1.0 - smoothstep(0.16 - e, 0.16 + e, max(abs(c.x), abs(c.y)));
    m = max(m, 1.0 - smoothstep(0.14 - e, 0.14 + e, abs(abs(c.x) - 0.5) + abs(abs(c.y) - 0.5)));
  } else { // sun rays
    m = smoothstep(-e * 9.0, e * 9.0, sin(a * 12.0)) * band(0.17, 0.44, r, e);
    k = max(1.0 - smoothstep(0.12 - e, 0.12 + e, r), 1.0 - smoothstep(0.10 - e, 0.10 + e, corner));
  }
  k = clamp(k, 0.0, 1.0);
  m = clamp(m, 0.0, 1.0) * (1.0 - k);
  return vec3(1.0 - m - k, m, k);
}

vec3 floorColor(vec3 p, float e) {
  vec2 q = p.xz * 1.75 + vec2(0.5, 0.0);
  float te = clamp(e * 1.75, 0.004, 0.5);
  vec3 w = mix(tile(fract(q), te), vec3(0.55, 0.32, 0.13), smoothstep(0.10, 0.42, te));
  vec3 col = uTileA * w.x + uTileB * w.y + uTileC * w.z;
  col *= 0.90 + 0.16 * hash(floor(q)); // hand-made: no two alike
  vec2 g = abs(fract(q) - 0.5);
  col *= 1.0 - 0.35 * smoothstep(0.488 - te, 0.5, max(g.x, g.y));
  // A red oxide border along the walls.
  float edge = smoothstep(W - 0.52 - e, W - 0.52 + e, abs(p.x));
  edge = max(edge, smoothstep(D - 0.42 - e, D - 0.42 + e, p.z));
  return mix(col, vec3(0.42, 0.13, 0.10), edge);
}

// Nearest hit on an upright cylinder between two heights, or 1e5.
float cylinder(vec3 ro, vec3 rd, vec2 c, float r, float y0, float y1) {
  vec2 o = ro.xz - c;
  float a = dot(rd.xz, rd.xz);
  float b = dot(o, rd.xz);
  float disc = b * b - a * (dot(o, o) - r * r);
  if (disc < 0.0) return 1e5;
  float t = (-b - sqrt(disc)) / a;
  float y = ro.y + rd.y * t;
  return (t > 0.01 && y > y0 && y < y1) ? t : 1e5;
}

// What the ray meets: colour in rgb, distance in w. The floor comes back unlit by reflection.
vec4 room(vec3 ro, vec3 rd, float px) {
  float tx = ((rd.x > 0.0 ? W : -W) - ro.x) / (abs(rd.x) < 1e-4 ? 1e-4 : rd.x);
  float ty = ((rd.y > 0.0 ? H : 0.0) - ro.y) / (abs(rd.y) < 1e-4 ? 1e-4 : rd.y);
  float tz = (D - ro.z) / max(rd.z, 1e-4);
  if (ty < 0.001) ty = 1e4;
  float t = min(tx, min(ty, tz));

  // Two pairs of pillars, each with a stone foot and a carved head.
  float shaft = 1e5;
  float block = 1e5;
  vec2 at = vec2(0.0);
  for (int i = 0; i < 4; i++) {
    vec2 c = vec2(i == 0 || i == 2 ? -1.95 : 1.95, i < 2 ? 3.1 : 5.6);
    float s = cylinder(ro, rd, c, 0.17, 0.3, 3.05);
    float b = min(cylinder(ro, rd, c, 0.25, 0.0, 0.3), cylinder(ro, rd, c, 0.27, 3.05, H));
    if (min(s, b) < min(shaft, block)) {
      at = c;
      shaft = s;
      block = b;
    }
  }
  float tp = min(shaft, block);
  if (tp < t) {
    vec3 p = ro + rd * tp;
    vec3 n = normalize(vec3(p.x - at.x, 0.0, p.z - at.y));
    float round_ = atan(n.x, n.z);
    vec3 col = teak(vec2(round_ * 0.3, p.y)) * 1.25;
    if (block < shaft) {
      if (p.y < 1.0) {
        col = vec3(0.30, 0.27, 0.27);
      } else {
        col *= 0.75 + 0.5 * smoothstep(0.35, 0.65, abs(fract(p.y * 5.0) - 0.5) * 2.0);
      }
    } else {
      col *= 1.0 - 0.45 * band(2.80, 2.84, p.y, 0.01) - 0.45 * band(0.46, 0.50, p.y, 0.01);
      col = mix(col, vec3(0.80, 0.52, 0.18), 0.8 * band(2.88, 2.98, p.y, 0.01));
    }
    vec3 lit = lightAt(p + n * 0.02, n, 0.03);
    // Polish: the window and the lamp slide along the wood.
    vec3 rr = reflect(rd, n);
    float spec = pow(max(dot(rr, normalize(LAMP - p)), 0.0), 40.0) * (1.0 - 0.6 * uDay);
    float side = pow(max(-rr.x, 0.0), 12.0) * band(0.8, 2.9, p.y, 0.3) * (0.10 + 0.55 * uDay) * (1.0 - uSky);
    return vec4(col * lit + vec3(1.0, 0.72, 0.4) * spec * 0.5 + sunTone() * side * 0.35, tp);
  }

  vec3 p = ro + rd * t;
  float e = px * t;
  if (t == ty) {
    if (rd.y < 0.0) return vec4(floorColor(p, e / max(abs(rd.y), 0.08)) * lightAt(p, vec3(0.0, 1.0, 0.0), 0.02 + e), t);
    // Teak ceiling on cross beams.
    float hole = roofHole(p.xz, 0.01 + e) * uSky;
    float beam = band(0.36, 0.64, fract(p.z / 0.8), 0.03 + e);
    vec3 col = teak(p.zx * vec2(0.6, 1.0)) * mix(0.62, 1.15, beam) * lightAt(p, vec3(0.0, -1.0, 0.0), 0.1);
    return vec4(mix(col, skyTone(p.xz * vec2(1.0, 0.8)), hole), t);
  }
  bool back = t == tz;
  vec2 q = back ? vec2(p.x, p.y) : vec2(p.z, p.y);
  vec3 n = back ? vec3(0.0, 0.0, -1.0) : vec3(-sign(rd.x), 0.0, 0.0);
  float dado = 1.0 - smoothstep(1.02 - e, 1.02 + e, q.y);
  float patches = noise(q * 1.3) * 0.6 + noise(q * 5.0) * 0.4;
  vec3 col = mix(uWall * (0.90 + 0.16 * patches), uDado * (0.86 + 0.22 * patches), dado);
  col = mix(col, uDado * 0.55, band(1.02, 1.07, q.y, e));
  col = mix(col, uDado * 0.8, band(3.28, 3.34, q.y, e) * (1.0 - dado));
  if (!back && rd.x > 0.0) {
    // The far side: tall teak doors with panels.
    float z = abs(q.x - 4.35) - 1.25;
    float door = band(-0.52, 0.52, z, e) * band(0.0, 2.5, q.y, e);
    vec2 cell = abs(fract(vec2(z / 0.52, q.y / 0.62)) - 0.5);
    float panel = smoothstep(0.34, 0.40, max(cell.x, cell.y));
    col = mix(col, teak(q) * mix(0.75, 1.35, panel), door);
    col = mix(col, teak(q) * 1.5, band(-0.60, 0.60, z, e) * band(0.0, 2.6, q.y, e) * (1.0 - door));
  }
  col *= lightAt(p, n, 0.03 + e);
  if (!back && rd.x < 0.0 && uSky < 0.5) {
    float z = abs(q.x - 3.55) - 1.25;
    float frame = band(-0.72, 0.72, z, e) * band(0.75, 3.05, q.y, e);
    float open = band(-0.62, 0.62, z, e) * band(0.85, 2.95, q.y, e);
    col = mix(col, teak(q) * (0.4 + 0.5 * uDay), frame);
    float leaf = smoothstep(0.42, 0.62, noise(q * vec2(3.0, 2.2) + vec2(sin(uTime * 0.4) * 0.12, 0.0)) + 0.35 * (1.6 - q.y));
    vec3 view = mix(skyTone(q), mix(vec3(0.03, 0.04, 0.08), vec3(0.32, 0.50, 0.26), uDay), leaf);
    col = mix(col, mix(vec3(0.06, 0.04, 0.04), view, windows(q, e)), open);
  }
  return vec4(col, t);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 s = vec2(frag.x - 0.5 * uSize.x, uSize.y * HORIZON - frag.y) / uSize.x;
  vec3 ro = vec3(0.0, EYE, 0.0);
  vec3 rd = normalize(vec3(s, FOCAL));
  float px = 1.2 / uSize.x;

  vec4 hit = room(ro, rd, px);
  vec3 col = hit.rgb;
  vec3 p = ro + rd * hit.w;
  if (p.y < 0.004) {
    // Hand-polished tiles: a mirror that ripples a little.
    vec2 q = floor(p.xz * 1.75 + vec2(0.5, 0.0));
    vec3 n = normalize(vec3((hash(q) - 0.5) * 0.018, 1.0, (hash(q + 7.0) - 0.5) * 0.018));
    vec3 r = reflect(rd, n);
    vec3 seen = room(vec3(p.x, 0.01, p.z), r, px * 3.0).rgb;
    float f = 0.13 + 0.62 * pow(1.0 - max(-rd.y, 0.0), 4.0);
    col = mix(col, seen, f * 0.85);
    float glint = pow(max(dot(r, normalize(LAMP - p)), 0.0), 160.0);
    col += vec3(1.0, 0.66, 0.30) * glint * (0.7 - 0.5 * uDay);
  }

  // Light standing in the dusty air.
  float air = 0.0;
  float step_ = hit.w / 14.0;
  float along = step_ * hash(frag * 0.37);
  for (int i = 0; i < 14; i++) {
    vec3 a = ro + rd * along;
    air += sun(a, 0.16) * (0.65 + 0.7 * noise(a.zy * 2.1 + vec2(uTime * 0.05, -uTime * 0.03)));
    along += step_;
  }
  col += sunTone() * air * step_ * mix(0.05, 0.075, uDay);
  // Motes.
  vec2 g = s * 34.0 + vec2(uTime * 0.10, uTime * -0.06 + sin(uTime * 0.2));
  float mote = step(0.965, hash(floor(g))) * (1.0 - smoothstep(0.0, 0.10, length(fract(g) - 0.3 - 0.4 * hash(floor(g) + 1.0))));
  col += sunTone() * mote * clamp(air * 0.16, 0.0, 0.8);
  // Lamp haze.
  vec3 l = LAMP - ro;
  float near = length(cross(rd, l));
  col += vec3(1.0, 0.60, 0.24) * 0.10 / (0.12 + near * near * 2.4) * (0.55 - 0.45 * uDay);

  // Locked: only moonlight is left.
  float grey = dot(col, vec3(0.3, 0.55, 0.15));
  col = mix(vec3(0.17, 0.16, 0.34) * grey * 2.6, col, uLight);

  vec2 v = frag / uSize - 0.5;
  col *= 1.0 - 0.55 * dot(v, v);
  col = col / (1.0 + 0.32 * col) * 1.16;
  col += (hash(frag) - 0.5) / 255.0;
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
