// Room: a live wallpaper. Silk folds with lines, rings or shapes that follow the mouse, drawn behind the desktop icons.
import AppKit
import Combine
import IOKit.ps
import MetalKit
import ServiceManagement
import SwiftUI

let shader = """
#include <metal_stdlib>
using namespace metal;
struct U { float4 c1, c2, ink; float2 m, click; float t, a, lines, pull, count, shape, thick, age, bright; };
struct V { float4 p [[position]]; float2 v; };
vertex V vs(uint i [[vertex_id]]) { float2 v = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(v, 0, 1), v }; }
float h(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float2 h2(float2 p) { return float2(h(p), h(p + 71.7)); }
float n(float2 p) { float2 i = floor(p), f = fract(p); f = f*f*f*(f*(f*6 - 15) + 10);
  return mix(mix(h(i), h(i + float2(1,0)), f.x), mix(h(i + float2(0,1)), h(i + float2(1,1)), f.x), f.y); }

// What a pattern needs: the place g in its grid, the mouse there, one pixel, line thickness, squares per unit, time, mouse effect.
struct G { float2 g, mouse; float px, thick, scale, t, pull; };
float ink(float d, G c) { float w = c.thick * 1.2; return 1 - smoothstep(c.px * max(w - .6, 0.), c.px * (w + .6), abs(d)); }  // a line where d is 0
float fill(float d, G c) { return 1 - smoothstep(-c.px, c.px, d); }  // solid where d is below 0
float near(float2 id, G c) { float2 q = (id - c.mouse) / c.scale; return min(c.pull, 1.) * exp(-dot(q, q) * 4.5); }
float segment(float2 p, float2 a, float2 b) { float2 q = p - a, e = b - a; return length(q - e * clamp(dot(q, e) / dot(e, e), 0., 1.)); }
float2 star(float2 id, float t) { float2 r = h2(id); return id + .5 + .38 * sin(t * (.15 + .35 * r) + r.yx * 6.28); }

float dots(G c, bool square) {
  float2 id = floor(c.g) + .5, f = c.g - id; float k = near(id, c), wave = n(id * .23 + c.t * .06), r = mix(.1 + .2 * wave, .42, k);
  if (!square) return fill(length(f) - r, c);
  float a = (wave - .5) * 1.6 + k * 1.2; f = abs(float2(f.x * cos(a) - f.y * sin(a), f.x * sin(a) + f.y * cos(a)));
  float d = max(f.x, f.y) - r * .707;
  return max(ink(d, c), fill(d, c) * .22);
}
float honeycomb(G c) {
  float2 r = float2(1, 1.7320508), a = c.g - r * floor(c.g / r) - r * .5, b = c.g - r * .5;
  b = b - r * floor(b / r) - r * .5;
  float2 f = dot(a, a) < dot(b, b) ? a : b, id = c.g - f;
  float wave = n(id * .45 + c.t * .12), e = .5 - max(dot(abs(f), r * .5), abs(f.x));
  return max(ink(e - .05, c), fill(.05 - e, c) * (.4 * wave * wave * wave + .5 * near(id, c)));
}
// Needles that drift with the silk and turn to point at the mouse.
float needles(G c) {
  float2 id = floor(c.g) + .5, f = c.g - id; float a = n(id * .13 + c.t * .05) * 9.4;
  float2 q = c.mouse - id, dir = float2(cos(a), sin(a)), to = q / (length(q) + 1e-3);
  if (dot(dir, to) < 0) to = -to;
  dir = mix(dir, to, min(c.pull, 1.) * exp(-dot(q, q) / (c.scale * c.scale) * 1.2)); dir /= length(dir) + 1e-4;
  return ink(segment(f, -dir * .36, dir * .36), c) * (.45 + .55 * max(n(id * .3 - c.t * .1), near(id, c)));
}
G zoom(G c, float k, float2 shift) { c.g = c.g * k + shift; c.mouse = c.mouse * k + shift; c.px *= k; c.scale *= k; return c; }
// One sheet of small targets, each with its own size and number of rings. The rings slowly spread.
float targets(G c, float share, thread bool &hit) {
  float2 id = floor(c.g) + .5, r = h2(id + 3.7); if (h(id + 9.1) > share) return 0;
  float k = near(id, c), R = mix(mix(.17, .47, r.x), .49, k * .7); float2 f = c.g - id - (r.yx - .5) * 2 * (.5 - R);
  float d = length(f); if (d > R + c.px * 2) return 0;
  hit = true;
  // never so many rings that they run into each other
  float most = floor(R / (c.px * (3.5 + 2.5 * c.thick))), gap = R / clamp(2 + floor(6 * h(id + 4.7)), 1., max(most, 1.)), x = d / gap - c.t * (.08 + .2 * r.y), e = (fract(x + .5) - .5) * gap;
  return max(ink(d - R, c), ink(e, c) * smoothstep(R, R - gap * .7, d)) * (.5 + .5 * max(n(id * .4 + c.t * .1), k));
}
float circles(G c) {
  bool hit = false; float o = targets(c, .72, hit);
  if (!hit) o = targets(zoom(c, 2.1, 17.3), .8, hit) * .85;
  if (!hit) o = targets(zoom(c, 4.3, 41.9), .5, hit) * .7;
  return o;
}
float net(G c) { float2 e = abs(fract(c.g) - .5); return max(max(ink(e.x, c), ink(e.y, c)), fill(length(e) - c.px * (2 + 2 * c.thick), c)); }
// Soap bubbles at three depths: a bright rim, a window reflection, a rainbow film, and a wobble as they rise.
float bubbles(G c0, thread float3 &tint) {
  float o = 0;
  for (int i = 2; i >= 0; i--) {
    G c = zoom(c0, i == 0 ? 1 : i == 1 ? 1.8 : 3.1, float2(i * 7.3, -c0.t * (.16 + .05 * i)));
    float2 id = floor(c.g) + .5, r = h2(id + i * 5.1); if (h(id + 2.9 + i) > .62) continue;
    float k = near(id, c), size = mix(.09, .34, r.x * r.x) * (1 + .25 * k), room = max(.5 - size - .1, 0.);
    float2 f = c.g - id - float2((r.y - .5) * 2 * room + .09 * sin(c.t * (.5 + r.y) + r.x * 40), (h(id + 8.8) - .5) * 2 * room);
    f *= 1 + .05 * float2(sin(c.t * 1.7 + r.x * 20), -sin(c.t * 1.7 + r.x * 20)); f /= size;
    float d = length(f), in = fill((d - 1) * size, c); if (in <= 0) continue;
    float2 a = f - float2(-.4, .46), b = f - float2(.42, -.5); a = float2(a.x * .8 + a.y * .6, a.y * .8 - a.x * .6);
    float v = .05 + .55 * pow(min(d, 1.), 5.) + .9 * exp(-a.x * a.x * 14 - a.y * a.y * 60) + .4 * exp(-dot(b, b) * 45) + .15 * k;
    v = in * max(v, ink((d - 1) * size + c.px, c) * .9) * (1 - .27 * i);
    if (v > o) { o = v; tint = .72 + .45 * cos(6.2832 * (d * .9 + atan2(f.y, f.x) * .16 + c.t * .05 + r.y + float3(0, .33, .67))); }
  }
  return o;
}
// A night sky: many tiny stars that twinkle at their own pace. Lines join them only close to the mouse.
float stars(G c) {
  float2 i = floor(c.g), pt[9]; float o = 0, lit = min(c.pull, 1.) * exp(-dot(c.g - c.mouse, c.g - c.mouse) / (c.scale * c.scale) * 9);
  for (int k = 0; k < 9; k++) {
    float2 id = i + float2(k % 3 - 1, k / 3 - 1), r = h2(id + 1.3); pt[k] = star(id, c.t * .25);
    float2 q = abs(c.g - pt[k]); float big = r.x * r.x * r.x, size = c.px * (.7 + 1.5 * big) * c.thick;
    float tw = .5 + .5 * sin(c.t * (1.5 + 3 * r.y) + r.x * 60); tw = .12 + .88 * tw * tw * (.6 + .4 * sin(c.t * 7.3 * (1 + r.y) + r.y * 90));
    float glint = big > .35 ? (exp(-q.x * 11 - q.y * 90) + exp(-q.y * 11 - q.x * 90)) * tw * .8 : 0;
    o = max(o, max((1 - smoothstep(size * .5, size * 1.6, length(q))) * tw * 1.6, glint));
  }
  for (int l = 0; l < 2; l++) {  // fainter ones behind
    float2 g = c.g * (l ? 5.3 : 2.9) + 13.7, id = floor(g), r = h2(id); float d = length(g - id - .06 - .88 * r) / (l ? 5.3 : 2.9);
    o = max(o, (1 - smoothstep(c.px * .4, c.px * 1.3, d)) * (.25 + .55 * pow(.5 + .5 * sin(c.t * (1 + 3 * r.y) + r.x * 50), 2.)) * (l ? .5 : .8) * step(h(id + 4.4), .6));
  }
  if (lit > .02) for (int k = 0; k < 9; k++) if (k != 4) o = max(o, lit * .6 * ink(segment(c.g, pt[4], pt[k]), c) * smoothstep(1.35, .6, length(pt[4] - pt[k])));
  return o;
}
// Slanting rain at four depths that leans with the mouse, and rings where it lands.
float rain(float2 p, float2 m, float px, float count, float thick, float t, float pull) {
  float o = 0, lean = .1 + .16 * m.x * pull;
  for (int i = 0; i < 4; i++) {
    float s = count * (.55 + .5 * i), x = (p.x - p.y * lean) * s + i * 31.7, col = floor(x), r = h(float2(col, 3.3 + i)), len = .28 - .04 * i;
    float y = p.y * (.55 + .2 * i) + t * (1.15 - .17 * i) * (.8 + .4 * r) + r * 57, f = fract(y), one = step(h(float2(col, floor(y) + i)), .42);
    float e = abs(fract(x) - .2 - .6 * h(float2(col, floor(y)))) / s, body = f < len ? pow(1 - f / len, 1.6) * smoothstep(0., .01, f) : 0;
    float w = px * thick * (1.1 - .15 * i) * (.35 + .65 * body);
    o = max(o, one * body * (1 - smoothstep(w * .5, w + px, e)) * (1.15 - .25 * i));
  }
  if (p.y < -.62) for (int i = 0; i < 2; i++) {
    float2 g = float2(p.x, (p.y + 1) * 3.2) * (3.5 + i * 2.2) + i * 9.1, id = floor(g); float a = t * 1.1 + h(id + i) * 7, life = fract(a); float2 at = .3 + .4 * h2(id + floor(a));
    float d = length(g - id - at), w = px * (3.5 + i * 2.2) * 2.2;
    if (h(id + floor(a) * 1.7) < .6) o = max(o, .6 * (1 - life) * (1 - life) * (1 - smoothstep(w * .4, w * 1.4, abs(d - life * .28))) * smoothstep(-.62, -.75, p.y));
  }
  return o;
}
// Each one wanders on its own path and flashes like a real firefly: quickly on, slowly out, then dark for a while.
float fireflies(G c) {
  float2 i = floor(c.g); float o = 0;
  for (int k = 0; k < 9; k++) {
    float2 id = i + float2(k % 3 - 1, k / 3 - 1), r = h2(id + 6.1); float t = c.t * (.7 + .6 * r.x), z = r.y * 50;
    float2 at = id + .5 + .4 * float2(sin(t * .53 + z), cos(t * .41 + z * 1.7)) + .2 * float2(sin(t * 1.27 + z * 2.3), sin(t * 1.09 + z * 3.1)) + .07 * float2(cos(t * 3.1 + z), sin(t * 2.7 + z));
    float P = 3.5 + 4 * r.x, a = c.t / P + r.y * 9, s = fract(a) * P, on = 0; float which = h(id + floor(a) * 3.1);
    if (which > .2) on = smoothstep(0., .12, s) * exp(-max(s - .12, 0.) * 1.9);
    if (which > .65) on = max(on, .8 * smoothstep(.75, .87, s) * exp(-max(s - .87, 0.) * 1.9));  // some flash twice
    on = max(on, .4 * near(at, c));
    float2 q = c.g - at; float d = dot(q, q), body = c.px * 1.5 * c.thick;
    o += (.1 + on) * (1 - smoothstep(body * .5, body * 1.7, sqrt(d))) + on * (.5 * exp(-d * 260) + .28 * exp(-d * 30));
  }
  return min(o, 1.5);
}

fragment float4 fs(V in [[stage_in]], constant U &u [[buffer(0)]]) {
  float2 one = float2(u.a, 1), p0 = in.v * one, m = u.m * one, away = p0 - u.click * one;
  // a click sends out one ring that pushes everything it passes
  float far = length(away), z = (far - u.age * 1.1) * 6, ring = u.age < 5 ? exp(-z * z - u.age * 1.3) : 0;
  float2 p = p0 - away / (far + .001) * ring * .1, q = p - m, drift = float2(u.t * .02, u.t * .014), w = p * .8 + drift;
  float d = dot(q, q), px0 = length(fwidth(p0)) * .7;
  w += .55 * float2(n(w * 1.3 + u.t * .03), n(w * 1.3 + 9 - u.t * .025));
  float k = n(w * 1.2) + .4 * u.pull * exp(-d * 5), fold = .5 + .5 * sin(k * 19.8), line;
  int s = int(u.shape + .5);
  float3 tint = 1;
  if (s == 12) line = rain(p, u.m, px0, u.count, u.thick, u.t, u.pull);
  else if (s == 0 || s == 5 || s == 14) {  // drawn from one height map
    float l = k * u.count;
    if (s == 5) l = (p.y + .16 * sin(p.x * 2.2 + u.t * .25 + k * 4) - .22 * u.pull * exp(-d * 6)) * u.count;
    if (s == 14) l *= .7;
    float f = max(fwidth(l), px0 * .05), e = abs(fract(l) - .5), t = u.thick * 1.1;
    line = s == 14 ? .5 * (1 - smoothstep(-f, f, e - .04 - .13 * u.thick)) : 1 - smoothstep(f * max(t - .6, 0.), f * (t + .6), e);
  } else {  // drawn on a grid that swells like glass under the mouse
    float scale = u.count * (s == 1 ? .28 : s == 10 ? .3 : s == 11 || s == 15 ? .4 : .6);
    float2 at = p - q * .3 * u.pull * exp(-d * 4) + drift;
    if (s == 9) at += .16 * float2(n(w * 1.6), n(w * 1.6 + 5));
    G c = { at * scale, (m + drift) * scale, 0, u.thick, scale, u.t, u.pull };
    c.px = max(length(fwidth(c.g)) * .7, px0 * scale * .5);
    switch (s) {
      case 1: line = circles(c); break;     case 4: line = honeycomb(c); break;
      case 6: line = needles(c); break;     case 9: line = net(c); break;
      case 10: line = bubbles(c, tint); break;
      case 11: line = stars(c); break;      case 15: line = fireflies(c); break;
      default: line = dots(c, s == 3);
    }
  }
  float3 c = mix(u.c1.rgb, u.c2.rgb, smoothstep(0., 1.3, length(in.v * float2(.8, .9))));
  float3 col = mix(u.ink.rgb, .5 + .5 * cos(6.2832 * (p0.x * .28 + p0.y * .18 - u.t * .03 + float3(0, .67, .33))), u.ink.w);
  c *= .82 + .36 * fold * fold;
  c += u.c1.rgb * (.8 * u.pull * exp(-d * 3.5) + .5 * ring) * (1 - .8 * u.bright);
  float amount = line * u.lines * (.14 + .4 * exp(-d * 5) + ring) + ring * .02;
  // in the dark, lines are light added to the room; in a bright room they are a deep ink of the same colour
  c = mix(c + col * tint * amount, mix(c, col * col * tint * .22, min(amount * 4.5, .92)), u.bright);
  return float4(pow(c, 1 / 2.2) + (h(in.p.xy * .013) - .5) * .012, 1);
}
"""

typealias RGB = SIMD3<Float>
func rgb(_ hex: UInt32) -> RGB { RGB(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255 }
struct Mood { let name: String, room: RGB, edge: RGB }
let moods = [
  Mood(name: "Sunrise", room: rgb(0xc4593a), edge: rgb(0x2a0b14)), Mood(name: "Garnet", room: rgb(0xc43a68), edge: rgb(0x2b0617)),
  Mood(name: "Forest", room: rgb(0x3b8a68), edge: rgb(0x06201c)), Mood(name: "Sky", room: rgb(0xe08a6c), edge: rgb(0x351440)),
  Mood(name: "Midnight", room: rgb(0x6a3fb0), edge: rgb(0x0c0620)), Mood(name: "Lagoon", room: rgb(0x1f8391), edge: rgb(0x04191f)),
  Mood(name: "Harbor", room: rgb(0x3f7fc4), edge: rgb(0x06152b)), Mood(name: "Night", room: rgb(0x75486f), edge: rgb(0x0d0612)),
  Mood(name: "Black", room: rgb(0x26262b), edge: rgb(0x050506)), Mood(name: "Slate", room: rgb(0x5b7083), edge: rgb(0x0e141b)),
  Mood(name: "Rose", room: rgb(0xd9708f), edge: rgb(0x361020)), Mood(name: "Moss", room: rgb(0x7d8c3c), edge: rgb(0x171c08)),
  Mood(name: "Copper", room: rgb(0xb8743c), edge: rgb(0x2a1407)), Mood(name: "Plum", room: rgb(0x9a3f9e), edge: rgb(0x220824)),
  Mood(name: "Ocean", room: rgb(0x2560b8), edge: rgb(0x040f2b)),
]
let patterns: [(name: String, icon: String, shape: Int)] = [
  ("Lines", "scribble.variable", 0), ("Circles", "circle.circle", 1), ("Waves", "water.waves", 5),
  ("Stars", "sparkles", 11), ("Rain", "cloud.rain", 12), ("Fireflies", "light.max", 15),
  ("Bubbles", "bubbles.and.sparkles", 10), ("Honeycomb", "circle.hexagongrid", 4), ("Mesh", "grid", 9),
  ("Needles", "location.north.line", 6), ("Dots", "circle.grid.3x3.fill", 2), ("Squares", "square", 3),
  ("Zebra", "alternatingcurrent", 14),
]  // shape is the number in the shader, and what is saved
let inks = [
  ("Cream", rgb(0xffedd2)), ("White", rgb(0xffffff)), ("Gold", rgb(0xffc04d)), ("Coral", rgb(0xff6b57)),
  ("Pink", rgb(0xff7ac0)), ("Violet", rgb(0xa98bff)), ("Aqua", rgb(0x5fe6dc)), ("Lime", rgb(0xb4f06a)),
]
let rainbow = inks.count, ownInk = inks.count + 1
let own = moods.count  // the index that means "my own colour"

final class Settings: ObservableObject {
  static let shared = Settings(), d = UserDefaults.standard
  static func num(_ k: String, _ def: Double) -> Double { d.object(forKey: k) as? Double ?? def }
  /// Saved by name, so the list of rooms can grow. Older versions saved a number, where 8 was "my colour".
  @Published var mood = moods.firstIndex { $0.name == d.string(forKey: "room") } ?? (d.string(forKey: "room") != nil || d.integer(forKey: "mood") == 8 ? own : min(max(d.integer(forKey: "mood"), 0), 7)) {
    didSet { Self.d.set(mood < own ? moods[mood].name : "My colour", forKey: "room") }
  }
  @Published var bright = d.bool(forKey: "bright") { didSet { Self.d.set(bright, forKey: "bright") } }
  @Published var darkness = num("darkness", 0.3) { didSet { Self.d.set(darkness, forKey: "darkness") } }
  @Published var brightness = num("brightness", 0.4) { didSet { Self.d.set(brightness, forKey: "brightness") } }
  @Published var tab = 0
  /// Minutes between changes; 0 is never.
  @Published var every = d.object(forKey: "every") as? Int ?? (d.object(forKey: "cycle") as? Bool == false ? 0 : 1) { didSet { Self.d.set(every, forKey: "every") } }
  @Published var mix = d.bool(forKey: "mix") { didSet { Self.d.set(mix, forKey: "mix") } }
  @Published var ink = min(max(d.integer(forKey: "ink"), 0), ownInk) { didSet { Self.d.set(ink, forKey: "ink") } }
  @Published var customInk = UInt32(clamping: d.object(forKey: "customInk") as? Int ?? 0xff8a3d) { didSet { Self.d.set(Int(customInk), forKey: "customInk") } }
  @Published var thick = num("thick", 1) { didSet { Self.d.set(thick, forKey: "thick") } }
  @Published var clicks = d.object(forKey: "clicks") as? Bool ?? true { didSet { Self.d.set(clicks, forKey: "clicks") } }
  @Published var lock = d.object(forKey: "lock") as? Bool ?? true { didSet { Self.d.set(lock, forKey: "lock") } }
  @Published var saver = d.object(forKey: "saver") as? Bool ?? true { didSet { Self.d.set(saver, forKey: "saver") } }
  @Published var custom = UInt32(clamping: d.object(forKey: "custom") as? Int ?? 0x2a9d8f) { didSet { Self.d.set(Int(custom), forKey: "custom") } }
  @Published var pattern = (patterns.first { $0.shape == d.integer(forKey: "pattern") } ?? patterns[0]).shape { didSet { Self.d.set(pattern, forKey: "pattern") } }
  @Published var lines = num("lines", 1) { didSet { Self.d.set(lines, forKey: "lines") } }
  @Published var count = num("count", 9) { didSet { Self.d.set(count, forKey: "count") } }
  @Published var speed = num("speed", 1) { didSet { Self.d.set(speed, forKey: "speed") } }
  @Published var pull = num("pull", 1) { didSet { Self.d.set(pull, forKey: "pull") } }

  @Published var login = SMAppService.mainApp.status == .enabled
  @Published var problem = ""

  var colours: (RGB, RGB) { let c = base(mood); return shade(c.0, c.1) }
  func base(_ i: Int) -> (RGB, RGB) { i < own ? (moods[i].room, moods[i].edge) : (rgb(custom), rgb(custom) * 0.17) }
  /// The dark or the bright version of a room.
  func shade(_ room: RGB, _ edge: RGB) -> (RGB, RGB) {
    if !bright { let k = Float(1 - 0.88 * darkness); return (room * k, edge * k) }
    let w = Float(0.2 + 0.65 * brightness), white = RGB(1, 1, 1), grey = room.sum() / 3
    let room = simd_clamp(RGB(repeating: grey) + (room - grey) * 1.35, RGB(repeating: 0), white)  // livelier, as white washes colour out
    return (room + (white - room) * w, room + (white - room) * w * 0.55)
  }
  /// The last number is how much of the rainbow to use.
  var inkColour: SIMD4<Float> { ink == rainbow ? [1, 1, 1, 1] : SIMD4(ink == ownInk ? rgb(customInk) : inks[ink].1, 0) }
  func surprise() {
    every = 0
    mood = (0..<own).filter { $0 != mood }.randomElement()!
    pattern = patterns.map(\.shape).filter { $0 != pattern }.randomElement()!
    ink = (0...rainbow).filter { $0 != ink }.randomElement()!
  }
}

struct Uniforms {
  var c1 = SIMD4<Float>(), c2 = SIMD4<Float>(), ink = SIMD4<Float>(1, 1, 1, 0), m = SIMD2<Float>(), click = SIMD2<Float>()
  var t: Float = 0, a: Float = 1, lines: Float = 1, pull: Float = 1, count: Float = 9, shape: Float = 0, thick: Float = 1, age: Float = 99, bright: Float = 0
}

/// The clock and the colour, shared so that every screen shows the same room.
final class Room {
  static let shared = Room()
  var t = 0.0, last = CACurrentMediaTime(), changed = CACurrentMediaTime()
  var ink = Settings.shared.inkColour, pattern = Settings.shared.pattern, shown = Float(1), bright = Float(Settings.shared.bright ? 1 : 0)
  var click = NSPoint.zero, clicked = -99.0, onBattery = false, nextPower = 0.0
  var c1 = Settings.shared.colours.0, c2 = Settings.shared.colours.1

  func tick() {
    let s = Settings.shared, now = CACurrentMediaTime(), dt = min(now - last, 0.1)
    last = now
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { t += dt * s.speed }
    if s.every == 0 { changed = now } else if now - changed > Double(s.every) * 60 {
      changed = now; s.mood = (s.mood + 1) % own
      if s.mix { s.pattern = patterns[((patterns.firstIndex { $0.shape == s.pattern } ?? 0) + 1) % patterns.count].shape }
    }
    // The old pattern fades out before the new one fades in.
    if pattern != s.pattern { shown -= Float(dt * 4); if shown <= 0 { shown = 0; pattern = s.pattern } } else { shown = min(1, shown + Float(dt * 2.5)) }
    if now > nextPower {
      nextPower = now + 5
      let source = IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo().takeRetainedValue())?.takeUnretainedValue()
      onBattery = source.map { $0 as String } == kIOPMBatteryPowerKey
    }
    let k = Float(1 - exp(-dt * 0.9)), to = s.colours
    c1 += (to.0 - c1) * k; c2 += (to.1 - c2) * k; ink += (s.inkColour - ink) * min(1, k * 4); bright += ((s.bright ? 1 : 0) - bright) * min(1, k * 2)
  }
  /// Runs back and forth over five hours, so the numbers stay small enough for the graphics chip to be exact.
  var time: Float { let p = t.truncatingRemainder(dividingBy: 36000); return Float(p < 18000 ? p : 36000 - p) }
}

final class Painter: NSObject, MTKViewDelegate {
  static let device = MTLCreateSystemDefaultDevice()!
  static let queue = device.makeCommandQueue()!
  static let pipeline: MTLRenderPipelineState = {
    let lib = try! device.makeLibrary(source: shader, options: nil), d = MTLRenderPipelineDescriptor()
    d.vertexFunction = lib.makeFunction(name: "vs"); d.fragmentFunction = lib.makeFunction(name: "fs")
    d.colorAttachments[0].pixelFormat = .bgra8Unorm
    return try! device.makeRenderPipelineState(descriptor: d)
  }()
  var mouse = SIMD2<Double>(0, 0), last = CACurrentMediaTime()

  static func encode(_ pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer, _ u: Uniforms) {
    var u = u
    let e = buffer.makeRenderCommandEncoder(descriptor: pass)!
    e.setRenderPipelineState(pipeline); e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
  }
  static func uniforms(_ c1: RGB, _ c2: RGB, _ m: SIMD2<Double>, _ t: Float, _ aspect: Double) -> Uniforms {
    let s = Settings.shared, lin = { (c: RGB) in SIMD4<Float>(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2), 1) }
    let i = s.inkColour, l = lin(RGB(i.x, i.y, i.z))
    return Uniforms(c1: lin(c1), c2: lin(c2), ink: [l.x, l.y, l.z, i.w], m: SIMD2<Float>(m), t: t, a: Float(aspect), lines: Float(s.lines), pull: Float(s.pull), count: Float(s.count), shape: Float(s.pattern), thick: Float(s.thick), bright: s.bright ? 1 : 0)
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
  func draw(in view: MTKView) {
    guard let f = view.window?.frame, f.height > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
      let buffer = Self.queue.makeCommandBuffer() else { return }
    Room.shared.tick()
    let now = CACurrentMediaTime(), dt = min(now - last, 0.1), p = NSEvent.mouseLocation
    last = now
    // On the other screens the light keeps its place, just outside the edge nearest the mouse.
    let to = SIMD2(min(max((p.x - f.minX) / f.width * 2 - 1, -1.3), 1.3), min(max((p.y - f.minY) / f.height * 2 - 1, -1.3), 1.3))
    mouse += (to - mouse) * (1 - exp(-dt * 5))
    let room = Room.shared, slow = Settings.shared.saver && (room.onBattery || ProcessInfo.processInfo.isLowPowerModeEnabled)
    view.preferredFramesPerSecond = slow ? 24 : 60
    var u = Self.uniforms(room.c1, room.c2, mouse, room.time, f.width / f.height)
    u.shape = Float(room.pattern); u.lines *= room.shown; u.bright = room.bright
    u.ink = [pow(room.ink.x, 2.2), pow(room.ink.y, 2.2), pow(room.ink.z, 2.2), room.ink.w]
    u.click = [Float((room.click.x - f.minX) / f.width * 2 - 1), Float((room.click.y - f.minY) / f.height * 2 - 1)]
    u.age = Float(min(now - room.clicked, 99))
    Self.encode(pass, buffer, u)
    buffer.present(drawable); buffer.commit()
  }
}

/// Draws one still picture to a PNG file.
func picture(_ u: Uniforms, _ width: Int, _ height: Int, _ url: URL) throws {
  let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
  d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
  let tex = Painter.device.makeTexture(descriptor: d)!, pass = MTLRenderPassDescriptor(), b = Painter.queue.makeCommandBuffer()!
  pass.colorAttachments[0].texture = tex; pass.colorAttachments[0].storeAction = .store
  Painter.encode(pass, b, u); b.commit(); b.waitUntilCompleted()
  let srgb = CGColorSpace(name: CGColorSpace.sRGB)!, img = CIImage(mtlTexture: tex, options: [.colorSpace: srgb])!.oriented(.downMirrored)
  try CIContext().writePNGRepresentation(of: img, to: url, format: .RGBA8, colorSpace: srgb)
}

/// Apps can't draw on the lock screen, but macOS shows the system wallpaper there. So this keeps a matching picture as the system wallpaper.
final class LockPicture {
  static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Room/pictures", isDirectory: true)
  var watch: AnyCancellable?, was = Settings.shared.lock, round = 0

  func start() {
    watch = Settings.shared.objectWillChange.debounce(for: .seconds(1.5), scheduler: RunLoop.main).sink { [weak self] _ in self?.settingsChanged() }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.apply() }
    draw()
  }
  func settingsChanged() {
    let on = Settings.shared.lock
    if on { draw() } else if was { restore() }
    was = on
  }
  func file(_ s: NSScreen) -> String { "screen-\(id(s))-" }
  func id(_ s: NSScreen) -> UInt32 { s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 ?? 0 }
  func ours(_ url: URL?) -> Bool { url?.path.hasPrefix(Self.folder.path) ?? false }

  func draw() {
    guard Settings.shared.lock else { return }
    round += 1
    let mine = round, stamp = Int(Date().timeIntervalSince1970 * 1000), t = Room.shared.time
    let jobs = NSScreen.screens.map { s in
      (URL(fileURLWithPath: "\(file(s))\(stamp).png", relativeTo: Self.folder), Int(s.frame.width * s.backingScaleFactor), Int(s.frame.height * s.backingScaleFactor),
        Painter.uniforms(Settings.shared.colours.0, Settings.shared.colours.1, [0.3, 0.2], t, s.frame.width / s.frame.height))
    }
    DispatchQueue.global(qos: .utility).async {
      do {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        for (url, w, h, u) in jobs { try picture(u, w, h, url) }
      } catch { return NSLog("Room: could not save the lock screen picture: \(error)") }
      DispatchQueue.main.async { if mine == self.round { self.apply() } }
    }
  }
  /// The newest picture for a screen. The name is new each time, because macOS keeps showing the old picture under a name it knows.
  func newest(_ s: NSScreen) -> URL? {
    let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
    return all.filter { $0.lastPathComponent.hasPrefix(file(s)) }.max { $0.lastPathComponent < $1.lastPathComponent }
  }
  func apply() {
    guard Settings.shared.lock else { return }
    for s in NSScreen.screens {
      let now = NSWorkspace.shared.desktopImageURL(for: s)
      guard let url = newest(s), now?.path != url.path else { continue }
      if let now, !ours(now) { UserDefaults.standard.set(now.path, forKey: "before-\(id(s))") }
      do { try NSWorkspace.shared.setDesktopImageURL(url, for: s, options: [:]) } catch { NSLog("Room: could not set the lock screen picture: \(error)"); continue }
      // Keep the two newest: another space may still show the one before.
      let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
      for old in all.filter({ $0.lastPathComponent.hasPrefix(file(s)) }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).dropFirst(2) { try? FileManager.default.removeItem(at: old) }
    }
  }
  func restore() {
    round += 1
    for s in NSScreen.screens where ours(NSWorkspace.shared.desktopImageURL(for: s)) {
      let path = UserDefaults.standard.string(forKey: "before-\(id(s))") ?? "/System/Library/CoreServices/DefaultDesktop.heic"
      try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: path), for: s, options: [:])
    }
  }
}
let lockPicture = LockPicture()

/// The name on the left, a switch on the right.
struct Switches: ToggleStyle {
  func makeBody(configuration c: Configuration) -> some View {
    HStack { c.label; Spacer(); Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch).labelsHidden().controlSize(.small) }
  }
}
/// A small press, so every tile feels like a button.
struct Tile: ButtonStyle {
  func makeBody(configuration c: Configuration) -> some View { c.label.contentShape(Rectangle()).scaleEffect(c.isPressed ? 0.94 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed) }
}
struct Panel: View {
  @ObservedObject var s = Settings.shared

  func color(_ c: RGB) -> Color { Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
  func picker(_ title: String, _ value: UInt32, _ set: @escaping (UInt32) -> Void) -> some View {
    ColorPicker(title, selection: Binding(get: { color(rgb(value)) }, set: { c in
      guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
      let b = { (v: CGFloat) in UInt32(min(max(v, 0), 1) * 255 + 0.5) }
      set(b(n.redComponent) << 16 | b(n.greenComponent) << 8 | b(n.blueComponent))
    }), supportsOpacity: false)
  }
  func swatch(_ i: Int, _ name: String) -> some View {
    let c = s.base(i), look = s.shade(c.0, c.1)
    return Button { s.mood = i; s.every = 0 } label: {
      VStack(spacing: 4) {
        RoundedRectangle(cornerRadius: 9).fill(RadialGradient(colors: [color(look.0), color(look.1)], center: .center, startRadius: 0, endRadius: 40)).frame(height: 38)
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12)))
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(s.mood == i ? Color.accentColor : .clear, lineWidth: 3))
        Text(name).font(.caption).lineLimit(1)
      }
    }.buttonStyle(Tile()).accessibilityLabel(name).accessibilityAddTraits(s.mood == i ? .isSelected : [])
  }
  func inkDot(_ i: Int, _ name: String, _ fill: some ShapeStyle) -> some View {
    Button { s.ink = i } label: {
      VStack(spacing: 3) {
        Circle().fill(fill).overlay(Circle().strokeBorder(.primary.opacity(0.12))).padding(4).overlay(Circle().strokeBorder(s.ink == i ? Color.accentColor : .clear, lineWidth: 2.5)).frame(width: 38, height: 38)
        Text(name).font(.caption)
      }.frame(maxWidth: .infinity)
    }.buttonStyle(Tile()).accessibilityLabel(name).accessibilityAddTraits(s.ink == i ? .isSelected : [])
  }
  func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
    GridRow { Text(name); Slider(value: value, in: range).accessibilityLabel(name) }
  }
  func columns(_ n: Int, _ gap: CGFloat) -> [GridItem] { Array(repeating: GridItem(.flexible(), spacing: gap), count: n) }

  var colourTab: some View {
    VStack(alignment: .leading, spacing: 14) {
      Picker("Mode", selection: $s.bright) { Label("Dark", systemImage: "moon").tag(false); Label("Bright", systemImage: "sun.max").tag(true) }.pickerStyle(.segmented).labelsHidden()
      HStack {
        Text(s.bright ? "How bright" : "How dark")
        Slider(value: s.bright ? $s.brightness : $s.darkness, in: 0...1).accessibilityLabel(s.bright ? "How bright" : "How dark")
      }
      LazyVGrid(columns: columns(4, 8), spacing: 10) {
        ForEach(moods.indices, id: \.self) { i in swatch(i, moods[i].name) }
        swatch(own, "Mine")
      }
      picker("My own colour", s.custom) { s.custom = $0; s.mood = own; s.every = 0 }
      Divider()
      Picker("Change colour", selection: $s.every) {
        Text("Never").tag(0); Text("Every minute").tag(1); Text("Every 5 minutes").tag(5); Text("Every 30 minutes").tag(30); Text("Every hour").tag(60)
      }
      Toggle("Change the pattern too", isOn: $s.mix).disabled(s.every == 0)
    }
  }
  var lineTab: some View {
    VStack(alignment: .leading, spacing: 16) {
      LazyVGrid(columns: columns(5, 4), spacing: 10) {
        ForEach(inks.indices, id: \.self) { i in inkDot(i, inks[i].0, color(inks[i].1)) }
        inkDot(rainbow, "Rainbow", AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
        inkDot(ownInk, "Mine", color(rgb(s.customInk)))
      }
      picker("My own line colour", s.customInk) { s.customInk = $0; s.ink = ownInk }
      Divider()
      Grid(alignment: .leading, verticalSpacing: 12) {
        slider("Brightness", $s.lines, 0...2); slider("Thickness", $s.thick, 0.5...3); slider("How many", $s.count, 4...24)
        slider("Speed", $s.speed, 0...5); slider("Mouse effect", $s.pull, 0...2)
      }
      Button("Reset sliders") { s.lines = 1; s.thick = 1; s.count = 9; s.speed = 1; s.pull = 1 }
    }
  }
  var patternTab: some View {
    VStack(alignment: .leading, spacing: 14) {
      LazyVGrid(columns: columns(3, 8), spacing: 8) {
        ForEach(patterns, id: \.shape) { p in
          Button { s.pattern = p.shape } label: {
            VStack(spacing: 5) { Image(systemName: p.icon).font(.title3).frame(height: 24); Text(p.name).font(.caption) }
              .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Rectangle())
              .background(RoundedRectangle(cornerRadius: 9).fill(.quaternary.opacity(0.6)))
              .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(s.pattern == p.shape ? Color.accentColor : .clear, lineWidth: 3))
          }.buttonStyle(Tile()).accessibilityLabel(p.name).accessibilityAddTraits(s.pattern == p.shape ? .isSelected : [])
        }
      }
      Button("Surprise me") { s.surprise() }
    }
  }
  var moreTab: some View {
    VStack(alignment: .leading, spacing: 14) {
      Group {
      Toggle("Ripple when I click", isOn: $s.clicks)
      Toggle("Match my lock screen", isOn: $s.lock)
      Toggle("Save power on battery", isOn: $s.saver)
      Toggle("Open when I log in", isOn: Binding(get: { s.login }, set: { on in
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; s.problem = "" } catch { s.problem = error.localizedDescription }
        s.login = SMAppService.mainApp.status == .enabled
      }))
      }.toggleStyle(Switches())
      if !s.problem.isEmpty { Text(s.problem).font(.caption).foregroundStyle(.red) }
      Divider()
      Button("Turn off wallpaper") { lockPicture.restore(); NSApp.terminate(nil) }
    }
  }
  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 9) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 0) {
          Text("Room Live Wallpaper").font(.headline)
          Text("\(patterns.first { $0.shape == s.pattern }?.name ?? "") · \(s.mood < own ? moods[s.mood].name : "My colour")").font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
      }
      Picker("Settings", selection: $s.tab) { Text("Colour").tag(0); Text("Lines").tag(1); Text("Patterns").tag(2); Text("More").tag(3) }.pickerStyle(.segmented).labelsHidden()
      Group { switch s.tab { case 0: colourTab; case 1: lineTab; case 2: patternTab; default: moreTab } }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }.padding(16).frame(width: 320).fixedSize()
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  var walls: [(NSWindow, Painter)] = [], status: NSStatusItem?
  let popover = NSPopover()

  func applicationDidFinishLaunching(_ n: Notification) {
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status?.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Room wallpaper settings")
    status?.button?.target = self; status?.button?.action = #selector(togglePanel)
    NotificationCenter.default.addObserver(self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    // Mouse clicks only: this needs no permission, and only the place of the last click is used.
    NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in
      guard Settings.shared.clicks, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
      Room.shared.click = NSEvent.mouseLocation; Room.shared.clicked = CACurrentMediaTime()
    }
    rebuild(); lockPicture.start()
    if !UserDefaults.standard.bool(forKey: "seen") { UserDefaults.standard.set(true, forKey: "seen"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showPanel() } }  // the icon needs a moment to get its place
  }
  func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { showPanel(); return false }

  @objc func rebuild() {
    walls.forEach { $0.0.close() }
    walls = NSScreen.screens.map { screen in
      let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false), v = MTKView(frame: .zero, device: Painter.device), p = Painter()
      w.isReleasedWhenClosed = false; w.animationBehavior = .none
      w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))  // above the wallpaper, below the icons
      w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
      w.ignoresMouseEvents = true; w.hasShadow = false; w.backgroundColor = .black
      v.colorPixelFormat = .bgra8Unorm; v.delegate = p; v.isPaused = false
      w.contentView = v; w.setFrame(screen.frame, display: true); w.orderFront(nil)
      // Nothing is drawn while the desktop is fully covered.
      NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak w, weak v] _ in
        v?.isPaused = !(w?.occlusionState.contains(.visible) ?? false)
      }
      return (w, p)
    }
    if lockPicture.watch != nil { lockPicture.draw() }
  }
  @objc func togglePanel() { if popover.isShown { popover.close() } else { showPanel() } }
  /// The settings drop down from the icon in the menu bar.
  func showPanel() {
    guard let icon = status?.button, !popover.isShown else { return }
    Settings.shared.login = SMAppService.mainApp.status == .enabled  // it can also be changed in System Settings
    if popover.contentViewController == nil {
      let host = NSHostingController(rootView: Panel()); host.sizingOptions = .preferredContentSize  // as tall as the tab needs
      popover.contentViewController = host; popover.behavior = .transient; popover.delegate = self
    }
    NSApp.activate(ignoringOtherApps: true)
    popover.show(relativeTo: icon.bounds, of: icon, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
    DispatchQueue.main.async { icon.highlight(self.popover.isShown) }
  }
  var picking: Bool { NSColorPanel.sharedColorPanelExists && NSColorPanel.shared.isVisible }
  /// Apple's colour picker is a window of its own, so clicks in it must not close the settings.
  func popoverShouldClose(_ p: NSPopover) -> Bool { !picking }
  func popoverDidClose(_ n: Notification) { status?.button?.highlight(false); if picking { NSColorPanel.shared.close() } }
  func applicationDidResignActive(_ n: Notification) { popover.close() }
}

/// `Room --shots folder` draws the settings window, every colour, and the mouse in two places, to PNG files and quits.
@MainActor func shots(_ dir: String) {
  func save(_ name: String, _ u: Uniforms) { try! picture(u, 960, 600, URL(fileURLWithPath: "\(dir)/\(name).png")) }
  let s = Settings.shared
  for tab in 0...3 {
    s.tab = tab
    let panel = NSHostingView(rootView: Panel())
    panel.frame.size = panel.fittingSize; panel.layoutSubtreeIfNeeded()
    let bits = panel.bitmapImageRepForCachingDisplay(in: panel.bounds)!
    panel.cacheDisplay(in: panel.bounds, to: bits)
    try! bits.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/tab-\(tab).png"))
  }
  let kept = (s.bright, s.darkness, s.brightness)
  func shade(_ m: Mood, _ bright: Bool, _ k: Double) -> (RGB, RGB) {
    (s.bright, s.darkness, s.brightness) = (bright, k, k); defer { (s.bright, s.darkness, s.brightness) = kept }
    return s.shade(m.room, m.edge)
  }
  for (i, p) in patterns.enumerated() {
    for (look, bright, k, count) in [("dark", false, 0.75, Float(12)), ("bright", true, 0.5, Float(9))] {
      let c = shade(moods[i % own], bright, k)
      var u = Painter.uniforms(c.0, c.1, [0.3, 0.2], 40, 1.6)
      u.ink = [1, 0.85, 0.65, 0]; u.lines = 1; u.pull = 1; u.thick = 1; u.count = count; u.shape = Float(p.shape); u.bright = bright ? 1 : 0
      save("\(look)-\(p.name)", u)
      if !bright, [11, 12, 15, 10].contains(p.shape) { for f in 1...3 { u.t = 40 + Float(f) * 0.5; save("move-\(p.name)-\(f)", u) } }
    }
    var mine = Painter.uniforms(s.colours.0, s.colours.1, [0.3, 0.2], 40, 1.6)
    mine.shape = Float(p.shape); save("mine-\(p.name)", mine)  // with the settings in use now
  }
  for (i, k) in [0.0, 0.5, 1].enumerated() {
    for bright in [false, true] { let c = shade(moods[6], bright, k); var u = Painter.uniforms(c.0, c.1, [0.3, 0.2], 40, 1.6); u.ink = [1, 0.85, 0.65, 0]; u.lines = 1; u.count = 9; u.pull = 1; u.thick = 1; u.shape = 0; u.bright = bright ? 1 : 0; save("tone-\(bright ? "bright" : "dark")-\(i)", u) }
  }
}

@main enum Main {
  static func main() {
    let a = CommandLine.arguments
    if a.count == 3, a[1] == "--shots" { return MainActor.assumeIsolated { _ = NSApplication.shared; shots(a[2]) } }
    if a.count == 2, a[1] == "--open-at-login" {  // the same as the switch in the settings
      do { try SMAppService.mainApp.register() } catch { print(error.localizedDescription) }
      return print(SMAppService.mainApp.status == .enabled ? "on" : "not on: status \(SMAppService.mainApp.status.rawValue)")
    }
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate; app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }
}
