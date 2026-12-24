#version 460 core
#include <flutter/runtime_effect.glsl>

// Towers, one building (lib/ui/features/play/town_scene.dart): seen from the front and a little
// from above, so the number fits on the roof. It has as many floors as its height. (0, 0) is the
// middle of its lot; the roof's number is painted in Dart.

precision highp float;

uniform float uCell;   // px
uniform float uRise;   // height of the front in cells (0 = still in the ground)
uniform float uFloors; // 1 to 6
uniform float uSeed;
uniform float uLit;    // windows: 0 dusk, 1 all on
uniform float uPick;   // 0 to 1: selected
uniform float uBad;    // 0 to 1: the same height twice in a line
uniform float uGiven;  // 1 = part of the puzzle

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

vec4 over(vec4 under, vec3 c, float a) {
  return vec4(mix(under.rgb, c, a), under.a + (1.0 - under.a) * a);
}

// Every height has its own stone, so a line can be read at a glance.
vec3 stone(float n) {
  vec3 c = vec3(0.830, 0.640, 0.430);                       // 1 sand
  c = mix(c, vec3(0.800, 0.470, 0.340), step(1.5, n));      // 2 clay
  c = mix(c, vec3(0.690, 0.340, 0.390), step(2.5, n));      // 3 brick
  c = mix(c, vec3(0.500, 0.360, 0.600), step(3.5, n));      // 4 plum
  c = mix(c, vec3(0.300, 0.400, 0.680), step(4.5, n));      // 5 slate
  return mix(c, vec3(0.170, 0.490, 0.560), step(5.5, n));   // 6 teal
}

void main() {
  vec2 p = FlutterFragCoord().xy / uCell;
  float px = 0.75 / uCell;
  const float W = 0.375;      // half the width
  const float foot = 0.365;   // where the front meets the ground
  const float deep = 0.275;   // half the depth of the roof
  float front0 = foot - uRise;            // top of the front
  vec2 rc = vec2(0.0, front0 - deep);     // middle of the roof
  vec4 o = vec4(0.0);

  // Shadow on the ground, to the right.
  float sh = box(p - vec2(0.10 + uRise * 0.12, foot - 0.20), vec2(W + uRise * 0.10, 0.22), 0.06);
  o = over(o, vec3(0.015, 0.015, 0.05), 0.55 * smoothstep(0.10, -0.06, sh));

  // Glow round the whole shape: chosen (gold) or clashing (red).
  float shape = box(p - vec2(0.0, (rc.y - deep + foot) * 0.5), vec2(W, (foot - rc.y + deep) * 0.5), 0.05);
  float halo = exp(-max(shape, 0.0) * 13.0);
  o = over(o, vec3(1.0, 0.26, 0.22), halo * 0.80 * uBad);
  o = over(o, vec3(1.0, 0.78, 0.30), halo * 0.85 * uPick);

  vec3 base = stone(uFloors);
  float grain = fbm(p * 9.0 + uSeed * 31.0);

  // ---- Front.
  vec2 fp = vec2(p.x, p.y - front0); // down from the roof line
  float fd = max(abs(p.x) - W, max(-fp.y, p.y - foot));
  if (fd < px * 2.0) {
    float y = clamp(fp.y / max(uRise, 0.001), 0.0, 1.0);
    vec3 c = base * (0.40 + 0.24 * grain);
    c *= 1.0 - 0.32 * smoothstep(0.25, 1.0, abs(p.x) / W) - 0.18 * y;
    c = mix(c, c * vec3(1.35, 0.95, 0.85), 0.5 * smoothstep(0.0, -W, p.x)); // last light from the left
    // Courses of stone.
    float course = abs(fract(fp.y * 27.0) - 0.5);
    c *= 1.0 - 0.10 * smoothstep(0.32, 0.5, course);
    // Floors: a ledge under each, windows between.
    float fy = y * uFloors;
    float fl = min(floor(fy), uFloors - 1.0);
    float ff = fy - fl;
    float ph = uRise / uFloors;
    float ledge = min(ff, 1.0 - ff) * ph;
    c = mix(c, base * 0.92, 0.75 * smoothstep(0.012, 0.004, ledge) * step(0.5, fl + step(0.5, ff)));
    float ground = step(uFloors - 1.5, fl);
    float cols = 3.0;
    float wx = (p.x / W * 0.5 + 0.5) * cols;
    float wi = floor(wx);
    vec2 wf = vec2((fract(wx) - 0.5) * 2.0 * W / cols, (ff - 0.54) * ph);
    vec2 wh = vec2(0.070, min(ph * 0.30, 0.050));
    bool door = ground > 0.5 && abs(wi - 1.0) < 0.5;
    if (door) {
      wf.y -= ph * 0.12;
      wh = vec2(0.062, ph * 0.40);
    }
    float win = box(wf, wh, 0.012);
    float who = hash(vec2(wi + uSeed * 41.0, fl + 3.0));
    // At dusk a few are on already; on a win each comes on at its own moment.
    float early = step(0.80, who) * 0.85;
    float on = max(early, smoothstep(who * 0.62, who * 0.62 + 0.30, uLit));
    vec3 glass = mix(vec3(0.075, 0.095, 0.185), vec3(0.260, 0.270, 0.430), smoothstep(wh.y, -wh.y, wf.y + wf.x * 0.5));
    float inside = 0.80 + 0.35 * noise(vec2(wi * 3.0 + p.x * 30.0, fl * 5.0 + uSeed * 9.0));
    vec3 lamp = mix(vec3(1.0, 0.60, 0.20), vec3(1.0, 0.90, 0.58), smoothstep(0.06, 0.0, length(wf))) * inside;
    if (door) glass = vec3(0.120, 0.065, 0.060);
    vec3 pane = mix(glass, lamp, door ? on * 0.55 : on);
    float bars = min(abs(wf.x), abs(wf.y + wh.y * 0.2));
    pane *= 1.0 - (door ? 0.0 : 0.45) * smoothstep(0.009, 0.003, bars);
    c = mix(c, base * 1.02, smoothstep(px, -px, win - 0.016) * 0.85);
    c = mix(c, pane, smoothstep(px, -px, win));
    c += vec3(1.0, 0.56, 0.20) * on * 0.34 * exp(-max(win, 0.0) * 26.0) * step(0.0, win);
    // The roof's edge throws a shade.
    c *= 0.62 + 0.38 * smoothstep(0.0, 0.035, fp.y);
    c = mix(c, vec3(0.80, 0.16, 0.16), 0.30 * uBad);
    o = over(o, c, smoothstep(px, -px, fd));
  }

  // ---- Roof: a parapet round a flat terrace that carries the number.
  vec2 r = p - rc;
  float rd = box(r, vec2(W + 0.022, deep), 0.035);
  float hi = box(r + vec2(0.010, 0.014), vec2(W + 0.022, deep), 0.035);
  vec3 rim = base * (0.86 + 0.32 * grain) + vec3(0.34, 0.20, 0.17) * smoothstep(-0.022, 0.0, rd) * smoothstep(-0.03, 0.01, hi);
  rim = mix(rim, vec3(0.93, 0.74, 0.38) * (0.75 + 0.4 * grain), uGiven * 0.90);
  float in1 = box(r, vec2(W - 0.040, deep - 0.050), 0.025);
  vec3 terrace = base * 0.20 + vec3(0.018, 0.018, 0.045);
  terrace *= 0.86 + 0.32 * fbm(p * 15.0 + uSeed * 11.0);
  terrace *= 0.72 + 0.28 * smoothstep(-0.0, -0.045, in1);
  terrace *= 1.0 - 0.38 * smoothstep(-deep + 0.11, -deep + 0.05, r.y); // shade of the back wall
  terrace = mix(terrace, vec3(0.42, 0.06, 0.08), 0.62 * uBad);
  vec3 rc3 = mix(rim, terrace, smoothstep(px, -px, in1));
  rc3 += vec3(1.0, 0.60, 0.25) * 0.10 * uLit;
  o = over(o, rc3, smoothstep(px, -px, rd));
  // A line of light round it while it's chosen.
  o = over(o, vec3(1.0, 0.86, 0.45), uPick * smoothstep(0.018 + px, 0.004, abs(rd - 0.004)));

  // A chimney in the back corner.
  float side = hash(vec2(uSeed, 2.0)) > 0.5 ? 1.0 : -1.0;
  vec2 cp = r - vec2(side * (W - 0.075), -deep - 0.028);
  float ch = box(cp, vec2(0.036, 0.062), 0.008);
  o = over(o, base * 0.55 * (0.8 + 0.4 * smoothstep(0.03, -0.03, cp.x)), smoothstep(px, -px, ch));
  o = over(o, base * 0.95, smoothstep(px, -px, box(cp + vec2(0.0, 0.058), vec2(0.046, 0.014), 0.006)));
  fragColor = clamp(o, 0.0, 1.0);
}
