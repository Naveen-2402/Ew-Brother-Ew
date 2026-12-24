#version 460 core
#include <flutter/runtime_effect.glsl>

// Make the Number, the still part (lib/ui/features/play/forge_scene.dart): a smithy at night. A
// stone hearth with a bed of coals and iron racks, an iron plate on chains for the target, tools
// on the wall and a workbench under the buttons. Painted once into an image.

precision highp float;

uniform vec2 uSize;
uniform vec4 uHearth; // left, top, right, bottom of the opening (the top is an arch)
uniform vec4 uPlate;  // left, top, right, bottom of the target's plate
uniform float uBench; // where the workbench starts
uniform vec3 uRacks;  // y of up to three racks, 0 = none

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

float box(vec2 p, vec2 b, float r) {
  vec2 d = abs(p) - b + r;
  return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float seg(vec2 p, vec2 a, vec2 b) {
  vec2 ab = b - a;
  float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
  return length(p - a - ab * t);
}

// The opening: straight sides, a flat arch on top.
float opening(vec2 p) {
  float cx = (uHearth.x + uHearth.z) * 0.5;
  float w = (uHearth.z - uHearth.x) * 0.5;
  float rise = w * 0.24;
  float rad = (w * w + rise * rise) / (2.0 * rise);
  float arch = length(p - vec2(cx, uHearth.y + rad)) - rad;
  float side = abs(p.x - cx) - w;
  return max(max(side, p.y - uHearth.w), p.y < uHearth.y + rise ? arch : -1e4);
}

vec3 iron(vec2 p, float u, float lit) {
  float n = fbm(p / (7.0 * u));
  float dents = noise(p / (3.6 * u) + 30.0);
  vec3 c = mix(vec3(0.045, 0.047, 0.058), vec3(0.155, 0.155, 0.175), n * 0.7 + dents * 0.3);
  return c * (0.7 + 0.8 * lit);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float u = min(uSize.x, uSize.y * 0.62) / 360.0;
  vec2 mid = (uHearth.xy + uHearth.zw) * 0.5;
  float w = (uHearth.z - uHearth.x) * 0.5;

  // ---- The wall: rough blocks, warm near the fire.
  vec2 g = p / vec2(58.0 * u, 29.0 * u);
  g.x += 0.5 * mod(floor(g.y), 2.0) + 0.23 * hash(vec2(floor(g.y), 3.0));
  g += 0.035 * vec2(noise(p / (12.0 * u)), noise(p / (12.0 * u) + 20.0));
  vec2 id = floor(g);
  vec2 f = fract(g) - 0.5;
  float d = box(f * vec2(58.0, 29.0), vec2(27.4, 12.9), 4.0);
  float grain = fbm(p / (13.0 * u) + hash(id) * 9.0);
  float fine = fbm(p / (3.5 * u));
  float v = 0.34 + 0.26 * hash(id + 2.0) + 0.50 * (grain - 0.4) + 0.24 * (fine - 0.5);
  float up = box(f * vec2(58.0, 29.0) + vec2(0.0, 1.6), vec2(27.4, 12.9), 4.0);
  v += 0.10 * smoothstep(-2.0, 0.5, up) * step(f.y, 0.0) - 0.12 * smoothstep(-3.0, 0.0, d) * step(0.0, f.y);
  vec3 stone = mix(vec3(0.045, 0.040, 0.055), vec3(0.235, 0.200, 0.215), clamp(v, 0.0, 1.0));
  vec3 c = mix(stone, vec3(0.020, 0.018, 0.024), smoothstep(-0.8, 0.8, d));
  float open = opening(p);
  float near = exp(-max(open, 0.0) / (74.0 * u));
  c *= 0.52 + 0.55 * smoothstep(uSize.y, 0.0, p.y);
  c += c * vec3(3.1, 1.25, 0.40) * near;

  // ---- Tools on the wall, left and right of the plate.
  vec2 hook = vec2(uPlate.x * 0.5, uPlate.y - 4.0 * u);
  vec2 q = p - hook;
  float shade1 = min(seg(q - vec2(4.0, 5.0) * u, vec2(0.0), vec2(0.0, 74.0 * u)) - 2.4 * u, box(q - vec2(4.0, 13.0) * u, vec2(15.0, 8.0) * u, 2.5 * u));
  c *= 1.0 - 0.55 * smoothstep(4.0 * u, -1.0, shade1);
  float shaft = seg(q, vec2(0.0), vec2(0.0, 74.0 * u)) - 2.4 * u;
  vec3 wood = mix(vec3(0.17, 0.09, 0.05), vec3(0.42, 0.24, 0.12), 0.55 + 0.45 * sin(q.x / u * 1.4) * 0.5 + 0.3 * (noise(vec2(q.x / u, q.y / (12.0 * u))) - 0.5));
  c = mix(c, wood, smoothstep(0.7, -0.7, shaft));
  float headd = box(q - vec2(0.0, 8.0 * u), vec2(15.0, 8.0) * u, 2.5 * u);
  vec3 steel = mix(vec3(0.33, 0.33, 0.38), vec3(0.085, 0.085, 0.105), smoothstep(0.0, 16.0 * u, q.y)) * (0.8 + 0.4 * noise(p / (2.5 * u)));
  c = mix(c, steel, smoothstep(0.7, -0.7, headd));
  // Tongs.
  vec2 t = p - vec2(uSize.x - hook.x, hook.y);
  float to = min(seg(t, vec2(-7.0, 0.0) * u, vec2(5.0, 58.0) * u), seg(t, vec2(7.0, 0.0) * u, vec2(-5.0, 58.0) * u));
  to = min(to, min(seg(t, vec2(5.0, 58.0) * u, vec2(1.5, 76.0) * u), seg(t, vec2(-5.0, 58.0) * u, vec2(-1.5, 76.0) * u))) - 1.9 * u;
  float to2 = to;
  c *= 1.0 - 0.50 * smoothstep(5.0 * u, 0.0, abs(to2 - 1.0 * u) - 1.0) * step(0.0, to);
  c = mix(c, vec3(0.23, 0.23, 0.27) * (0.7 + 0.7 * noise(t / (3.0 * u))), smoothstep(0.7, -0.7, to));
  c = mix(c, vec3(0.40, 0.38, 0.40), smoothstep(0.7, -0.7, length(t - vec2(0.0, 33.8 * u)) - 3.0 * u));

  // ---- The hearth: a ring of wedge stones round a hot dark hole.
  float cx = mid.x;
  float rise = w * 0.24;
  float rad = (w * w + rise * rise) / (2.0 * rise);
  float ring = 21.0 * u;
  float frame = max(open - ring, -open);
  if (open < ring + 6.0 * u) {
    c *= 1.0 - 0.6 * smoothstep(ring + 6.0 * u, ring, open) * step(ring, open);
  }
  if (frame < 0.8 && p.y < uHearth.w) {
    vec2 o = p - vec2(cx, uHearth.y + rad);
    float along = p.y < uHearth.y + rise * 1.05 ? atan(o.x, -o.y) * rad / (27.0 * u) : (p.y - uHearth.y) / (31.0 * u) + 40.0 * sign(p.x - cx);
    float cell2 = floor(along + 0.5);
    float joint = min(abs(fract(along + 0.5) - 0.0), abs(1.0 - fract(along + 0.5))) * 27.0 * u;
    float sv = 0.42 + 0.30 * hash(vec2(cell2, 7.0)) + 0.55 * (fbm(p / (9.0 * u) + cell2) - 0.45);
    vec3 st = mix(vec3(0.080, 0.062, 0.070), vec3(0.420, 0.315, 0.285), clamp(sv, 0.0, 1.0));
    st *= 0.35 + 0.65 * smoothstep(0.0, 2.4 * u, joint);
    st *= 1.0 - 0.45 * smoothstep(ring * 0.75, ring, open);
    st += vec3(1.0, 0.42, 0.13) * 0.50 * exp(-max(open, 0.0) / (5.0 * u)) * (0.45 + 0.75 * smoothstep(uHearth.y, uHearth.w, p.y));
    c = mix(c, st, smoothstep(0.8, -0.8, frame));
  }
  if (open < 0.8) {
    // Sooty back wall, brighter towards the coals.
    float low = smoothstep(uHearth.y, uHearth.w, p.y);
    vec2 b = p / vec2(30.0 * u, 14.0 * u);
    b.x += 0.5 * mod(floor(b.y), 2.0);
    vec2 bf = abs(fract(b) - 0.5);
    float mortar = smoothstep(0.45, 0.49, max(bf.x, bf.y * 0.96));
    float soot = fbm(p / (24.0 * u) + 5.0);
    vec3 back = mix(vec3(0.030, 0.014, 0.014), vec3(0.250, 0.075, 0.035), low * low) * (0.65 + 0.7 * soot) * (0.85 + 0.35 * hash(floor(b)));
    back *= 1.0 - 0.45 * mortar;
    back *= 0.45 + 0.55 * smoothstep(0.0, 26.0 * u, -open);
    // The bed of coals.
    float bed = uHearth.w - 25.0 * u - 9.0 * u * noise(vec2(p.x / (22.0 * u), 3.0));
    if (p.y > bed - 9.0 * u) {
      float best = 9.0;
      float idc = 0.0;
      vec2 lump = p / (12.5 * u);
      for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
          vec2 n = floor(lump) + vec2(float(i), float(j));
          vec2 at = n + vec2(hash(n + 1.7), hash(n + 9.1)) * 0.75 + 0.12;
          // A broken lump: five flat sides, each turned its own way.
          vec2 lq = lump - at;
          float turn = hash(n + 15.0) * 6.28;
          float r = 0.0;
          for (int m = 0; m < 5; m++) {
            float a = turn + float(m) * 1.2566 + 0.5 * hash(n + float(m) + 21.0);
            r = max(r, dot(lq, vec2(cos(a), sin(a))) * (0.95 + 0.35 * hash(n + float(m) + 33.0)));
          }
          r -= 0.10 * hash(n + 4.0);
          if (r < best && at.y * 12.5 * u > bed) {
            best = r;
            idc = hash(n + 6.0);
          }
        }
      }
      float in1 = smoothstep(0.60, 0.55, best);
      float hot = smoothstep(0.34, 0.60, best) * (0.45 + 0.55 * idc) + 0.35 * step(0.78, idc) * fbm(p / (4.0 * u));
      vec3 coal = mix(vec3(0.055, 0.030, 0.030), vec3(0.30, 0.09, 0.05), fbm(p / (3.0 * u)) * 0.8);
      coal = mix(coal, vec3(1.0, 0.36, 0.07), hot);
      coal = mix(coal, vec3(1.0, 0.82, 0.40), smoothstep(0.72, 1.0, hot) * 0.9);
      back = mix(back, coal, in1);
    }
    c = mix(c, back, smoothstep(0.8, -0.8, open));
    // Racks: two bars each, with the glow under them.
    for (int i = 0; i < 3; i++) {
      float y = i == 0 ? uRacks.x : (i == 1 ? uRacks.y : uRacks.z);
      if (y < 1.0) continue;
      float bar = abs(p.y - y) - 2.6 * u;
      float bar2 = abs(p.y - y - 8.0 * u) - 1.6 * u;
      float teeth = max(abs(mod(p.x - cx + 11.0 * u, 22.0 * u) - 11.0 * u) - 1.2 * u, abs(p.y - y - 4.0 * u) - 5.0 * u);
      float all = min(min(bar, bar2), teeth);
      c *= 1.0 - 0.5 * smoothstep(7.0 * u, 0.0, abs(p.y - y - 11.0 * u)) * step(open, 0.0) * 0.8;
      vec3 met = iron(p, u, 0.4) + vec3(0.55, 0.16, 0.04) * (0.20 + 0.45 * smoothstep(y - 2.0 * u, y + 3.0 * u, p.y));
      met += vec3(0.30, 0.22, 0.20) * smoothstep(1.2 * u, 0.0, abs(p.y - y + 1.8 * u));
      c = mix(c, met, smoothstep(0.7, -0.7, max(all, open)));
    }
  }

  // ---- The target's plate on two chains.
  vec2 pm = (uPlate.xy + uPlate.zw) * 0.5;
  vec2 ph = (uPlate.zw - uPlate.xy) * 0.5;
  for (int i = 0; i < 2; i++) {
    float x = pm.x + (i == 0 ? -1.0 : 1.0) * ph.x * 0.72;
    if (p.y < uPlate.y + 7.0 * u) {
      float k = p.y / (9.0 * u);
      float odd = mod(floor(k), 2.0);
      vec2 lk = vec2(p.x - x, (fract(k) - 0.5) * 9.0 * u);
      float link = odd > 0.5 ? abs(lk.x) - 1.1 * u : abs(length(lk * vec2(1.0, 0.62)) - 3.0 * u) - 0.95 * u;
      c *= 1.0 - 0.45 * smoothstep(3.5 * u, 0.0, abs(p.x - x - 3.0 * u));
      c = mix(c, mix(vec3(0.10, 0.10, 0.12), vec3(0.42, 0.40, 0.42), smoothstep(2.0 * u, -3.0 * u, lk.x + lk.y * 0.3)), smoothstep(0.7, -0.7, link));
    }
  }
  float pd = box(p - pm, ph, 13.0 * u);
  c *= 1.0 - 0.60 * smoothstep(13.0 * u, 0.0, box(p - pm - vec2(0.0, 7.0 * u), ph, 13.0 * u));
  vec3 face = iron(p, u, 0.45);
  float tilt = (p.y - pm.y) / ph.y;
  face *= 1.15 - 0.35 * tilt;
  float rimIn = smoothstep(-6.5 * u, -5.0 * u, pd);
  face = mix(face, mix(vec3(0.37, 0.36, 0.41), vec3(0.14, 0.13, 0.16), smoothstep(-1.0, 1.0, tilt)) * (0.85 + 0.3 * noise(p / (3.0 * u))), rimIn);
  face *= 1.0 - 0.55 * smoothstep(1.4 * u, 0.0, abs(pd + 5.6 * u));
  face += vec3(0.32, 0.11, 0.035) * smoothstep(0.2, 1.0, tilt) * 0.75; // the fire from below
  c = mix(c, face, smoothstep(0.8, -0.8, pd));
  for (int i = 0; i < 4; i++) {
    vec2 at = pm + vec2(i < 2 ? -1.0 : 1.0, mod(float(i), 2.0) * 2.0 - 1.0) * (ph - 11.5 * u);
    float r = length(p - at) - 3.1 * u;
    vec3 riv = mix(vec3(0.62, 0.58, 0.58), vec3(0.10, 0.09, 0.11), smoothstep(-3.0 * u, 3.0 * u, (p - at).x + (p - at).y));
    c = mix(c, riv, smoothstep(0.7, -0.7, r));
  }

  // ---- The workbench.
  float by = p.y - uBench;
  c *= 1.0 - 0.55 * smoothstep(-16.0 * u, 0.0, by) * step(by, 0.0);
  if (by > -0.8) {
    float plank = floor(by / (44.0 * u));
    float gr = fbm(vec2(p.x / (68.0 * u) + plank * 7.0, by / (3.4 * u)));
    float knot = fbm(vec2(p.x / (26.0 * u), by / (12.0 * u)) + plank * 3.0);
    vec3 wd = mix(vec3(0.080, 0.042, 0.030), vec3(0.265, 0.145, 0.085), gr * 0.75 + knot * 0.25);
    float gap = min(mod(by, 44.0 * u), 44.0 * u - mod(by, 44.0 * u));
    wd *= 0.35 + 0.65 * smoothstep(0.0, 1.8 * u, gap);
    wd *= 1.0 - 0.45 * smoothstep(0.0, uSize.y - uBench, by);
    wd += vec3(0.95, 0.42, 0.14) * 0.22 * exp(-by / (26.0 * u)) * exp(-pow((p.x - cx) / (w * 1.05), 2.0));
    // Iron edge.
    float edge = by - 9.0 * u;
    vec3 ie = iron(p, u, 0.8) + vec3(0.75, 0.30, 0.10) * 0.42 * smoothstep(3.0 * u, 0.0, by) * exp(-pow((p.x - cx) / w, 2.0));
    wd = mix(wd, ie, smoothstep(0.8, -0.8, edge));
    wd *= 1.0 - 0.45 * smoothstep(5.0 * u, 0.0, edge) * step(0.0, edge);
    float nail = length(vec2(mod(p.x, 46.0 * u) - 23.0 * u, by - 4.6 * u)) - 1.7 * u;
    wd = mix(wd, vec3(0.36, 0.33, 0.34), smoothstep(0.7, -0.7, nail));
    c = mix(c, wd, smoothstep(-0.8, 0.8, by));
  }
  c *= 1.0 - 0.38 * smoothstep(0.45, 1.05, length((p / uSize - vec2(0.5, 0.52)) * vec2(1.35, 1.0)));
  c += (hash(p + 0.5) - 0.5) / 200.0;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
