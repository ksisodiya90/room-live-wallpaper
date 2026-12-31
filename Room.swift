// Room: a live wallpaper. Silk folds with lines, rings or shapes that follow the mouse, drawn behind the desktop icons.
import AppKit
import Combine
import IOKit.ps
import MetalKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

let shader = """
#include <metal_stdlib>
using namespace metal;
struct U { float4 c1, c2, ink; float2 m, click; float t, a, lines, pull, count, shape, thick, age, bright, flow, bend; };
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
  float2 id = floor(c.g) + .5, f = c.g - id; float k = near(id, c), wave = n(id * .23 + c.t * .06), r = square ? mix(.1 + .2 * wave, .36, k) : mix(.07 + .13 * wave, .28, k);
  if (!square) return fill(length(f) - r, c);
  float a = (wave - .5) * 1.6 + k * .8; f = abs(float2(f.x * cos(a) - f.y * sin(a), f.x * sin(a) + f.y * cos(a)));
  float d = max(f.x, f.y) - r * .707;
  return max(ink(d, c), fill(d, c) * .22);
}
float honeycomb(G c) {
  float2 r = float2(1, 1.7320508), a = c.g - r * floor(c.g / r) - r * .5, b = c.g - r * .5;
  b = b - r * floor(b / r) - r * .5;
  float2 f = dot(a, a) < dot(b, b) ? a : b, id = c.g - f;
  float wave = n(id * .45 + c.t * .12), e = .5 - max(dot(abs(f), r * .5), abs(f.x));
  return max(ink(e, c), .3 * wave * wave * wave + .16 * near(id, c));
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
// Many small round islands of different heights. Height lines around them give each its own number of rings, and neighbours flow together.
float islands(float2 g, float t) {
  float2 i = floor(g - .5); float o = 0;
  for (int k = 0; k < 4; k++) {
    float2 id = i + float2(k & 1, k >> 1), r = h2(id + 3.7), q = g - id - .5 - .24 * sin(t * (.05 + .06 * r) + r.yx * 40);
    float R = mix(.45, .75, r.x), x = 1 - dot(q, q) / (R * R); if (x > 0 && h(id + 9.1) < .8) o += x * x * x * mix(1.8, 6.5, r.y) * R * 1.4;
  }
  return o;
}
float net(G c) { float2 e = abs(fract(c.g) - .5); return max(ink(e.x, c), ink(e.y, c)); }
// Soap bubbles at three depths: a bright rim, a window reflection, a rainbow film, and a wobble as they rise.
float bubbles(G c0, thread float3 &tint) {
  float o = 0;
  for (int i = 2; i >= 0; i--) {
    G c = zoom(c0, i == 0 ? 1 : i == 1 ? 1.8 : 3.1, float2(i * 7.3, -c0.t * (.16 + .05 * i)));
    float2 id = floor(c.g) + .5, r = h2(id + i * 5.1); if (h(id + 2.9 + i) > (i == 2 ? .28 : i == 1 ? .48 : .62)) continue;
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
// A night sky: many tiny stars that twinkle at their own pace.
float stars(G c) {
  float2 i = floor(c.g); float o = 0;
  for (int k = 0; k < 9; k++) {
    float2 id = i + float2(k % 3 - 1, k / 3 - 1); if (any(abs(id + .5 - c.g) > 1.)) continue;
    float2 r = h2(id + 1.3), q = abs(c.g - star(id, c.t * .25)); float big = r.x * r.x * r.x, size = c.px * (.7 + 1.5 * big) * c.thick;
    if (big <= .35 && length(q) > size * 1.6) continue;
    float tw = .5 + .5 * sin(c.t * (1.5 + 3 * r.y) + r.x * 60); tw = .12 + .88 * tw * tw * (.6 + .4 * sin(c.t * 7.3 * (1 + r.y) + r.y * 90));
    float glint = big > .35 ? (exp(-q.x * 11 - q.y * 90) + exp(-q.y * 11 - q.x * 90)) * tw * .8 : 0;
    o = max(o, max((1 - smoothstep(size * .5, size * 1.6, length(q))) * tw * 1.6, glint));
  }
  for (int l = 0; l < 2; l++) {  // fainter ones behind
    float2 g = c.g * (l ? 5.3 : 2.9) + 13.7, id = floor(g), r = h2(id); float d = length(g - id - .06 - .88 * r) / (l ? 5.3 : 2.9);
    o = max(o, (1 - smoothstep(c.px * .4, c.px * 1.3, d)) * (.25 + .55 * pow(.5 + .5 * sin(c.t * (1 + 3 * r.y) + r.x * 50), 2.)) * (l ? .5 : .8) * step(h(id + 4.4), .6));
  }
  return o;
}
// Each one wanders on its own path and flashes like a real firefly: quickly on, slowly out, then dark for a while.
float fireflies(G c) {
  float2 i = floor(c.g); float o = 0;
  for (int k = 0; k < 9; k++) {
    float2 id = i + float2(k % 3 - 1, k / 3 - 1); if (any(abs(id + .5 - c.g) > 1.14)) continue;
    float2 r = h2(id + 6.1); float t = c.t * (.7 + .6 * r.x), z = r.y * 50;
    float2 at = id + .5 + .4 * float2(sin(t * .53 + z), cos(t * .41 + z * 1.7)) + .2 * float2(sin(t * 1.27 + z * 2.3), sin(t * 1.09 + z * 3.1)) + .07 * float2(cos(t * 3.1 + z), sin(t * 2.7 + z));
    float2 q = c.g - at; float d = dot(q, q); if (d > .22) continue;
    float P = 3.5 + 4 * r.x, a = c.t / P + r.y * 9, s = fract(a) * P, on = 0; float which = h(id + floor(a) * 3.1);
    if (which > .2) on = smoothstep(0., .12, s) * exp(-max(s - .12, 0.) * 1.9);
    if (which > .65) on = max(on, .8 * smoothstep(.75, .87, s) * exp(-max(s - .87, 0.) * 1.9));  // some flash twice
    on = max(on, .4 * near(at, c));
    float body = c.px * 1.5 * c.thick;
    o += (.1 + on) * (1 - smoothstep(body * .5, body * 1.7, sqrt(d))) + on * (.5 * exp(-d * 260) + .28 * exp(-d * 30));
  }
  return min(o, 1.5);
}

fragment float4 fs(V in [[stage_in]], constant U &u [[buffer(0)]]) {
  float2 one = float2(u.a, 1), p0 = in.v * one, m = u.m * one, away = p0 - u.click * one;
  // a click sends out one ring that pushes everything it passes
  float far = length(away), z = (far - u.age * 1.1) * 6, ring = u.age < 5 ? .5 * exp(-z * z - u.age * 1.3) : 0;
  float2 p = p0 - away / (far + .001) * ring * .1, q = p - m, drift = float2(u.t * .02, u.t * .014), w = p * .8 + drift;
  float d = dot(q, q), px0 = length(fwidth(p0)) * .7;
  w += .55 * float2(n(w * 1.3 + u.t * .03), n(w * 1.3 + 9 - u.t * .025));
  float k = n(w * 1.2) + .4 * u.bend * exp(-d * 5), fold = .5 + .5 * sin(k * 19.8), line;
  int s = int(u.shape + .5);
  float3 tint = 1;
  if (s == 0 || s == 5 || s == 14) {  // drawn from one height map
    float l = k * u.count;
    if (s == 5) l = (p.y + .16 * sin(p.x * 2.2 + u.t * .25 + k * 4) - .22 * u.bend * exp(-d * 6)) * u.count;
    if (s == 14) l *= .7;
    float f = max(fwidth(l), px0 * .05), e = abs(fract(l) - .5), t = u.thick * 1.1;
    line = s == 14 ? .5 * (1 - smoothstep(-f, f, e - .04 - .13 * u.thick)) : 1 - smoothstep(f * max(t - .6, 0.), f * (t + .6), e);
  } else if (s == 1) {
    float l = .15 * sin(u.t * .3 + p.x * 2 + p.y) + .36 * u.bend * exp(-d * 9) * u.count + islands((p + drift) * u.count * .24, u.t);
    float f = max(fwidth(l), px0 * .05), e = abs(fract(l) - .5), t = u.thick * 1.1;
    line = 1 - smoothstep(f * max(t - .6, 0.), f * (t + .6), e);
  }
  else if (s == 0 || s == 5 || s == 14) {  // drawn from one height map
    float l = k * u.count;
    if (s == 5) l = (p.y + .16 * sin(p.x * 2.2 + u.t * .25 + k * 4) - .22 * u.bend * exp(-d * 6)) * u.count;
    if (s == 14) l *= .7;
    float f = max(fwidth(l), px0 * .05), e = abs(fract(l) - .5), t = u.thick * 1.1;
    line = s == 14 ? .5 * (1 - smoothstep(-f, f, e - .04 - .13 * u.thick)) : 1 - smoothstep(f * max(t - .6, 0.), f * (t + .6), e);
  } else {  // drawn on a grid that swells like glass under the mouse
    float scale = u.count * (s == 10 ? .3 : s == 11 || s == 15 ? .4 : .6);
    float2 at = p - q * .18 * u.bend * exp(-d * 4) + drift;
    if (s == 9) at += .16 * float2(n(w * 1.6), n(w * 1.6 + 5));
    G c = { at * scale, (m + drift) * scale, 0, u.thick, scale, s == 10 || s == 15 ? u.flow : u.t, u.bend };
    c.px = max(length(fwidth(c.g)) * .7, px0 * scale * .5);
    switch (s) {
      case 4: line = honeycomb(c); break;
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
  bool solid = s == 2 || s == 3 || s == 4, tiny = s == 11 || s == 15;
  float amount = line * u.lines * (.14 + (solid ? .2 : .4) * min(u.pull, 1.) * exp(-d * 5) + ring) + ring * .02;
  // in the dark, lines are light added to the room; in a bright room they are a deep ink of the same colour
  c = mix(c + col * tint * amount, mix(c, s == 14 ? c * mix(float3(1), col, .4) * .5 : col * col * tint * .22, min(amount * (tiny ? 9. : 4.5), .92)), u.bright);
  return float4(pow(c, 1 / 2.2) + (h(in.p.xy * .013) - .5) * .012, 1);
}
"""

typealias RGB = SIMD3<Float>
func rgb(_ hex: UInt32) -> RGB { RGB(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255 }
struct Mood { let name: String, room: RGB, edge: RGB }
let moods = [
  Mood(name: "Sunrise", room: rgb(0xc4593a), edge: rgb(0x2a0b14)), Mood(name: "Garnet", room: rgb(0xc43a68), edge: rgb(0x2b0617)),
  Mood(name: "Forest", room: rgb(0x3b8a68), edge: rgb(0x06201c)), Mood(name: "Peach", room: rgb(0xe08a6c), edge: rgb(0x351440)),
  Mood(name: "Midnight", room: rgb(0x6a3fb0), edge: rgb(0x0c0620)), Mood(name: "Lagoon", room: rgb(0x1f8391), edge: rgb(0x04191f)),
  Mood(name: "Harbor", room: rgb(0x3f7fc4), edge: rgb(0x06152b)), Mood(name: "Night", room: rgb(0x75486f), edge: rgb(0x0d0612)),
  Mood(name: "Black", room: rgb(0x26262b), edge: rgb(0x050506)), Mood(name: "Slate", room: rgb(0x5b7083), edge: rgb(0x0e141b)),
  Mood(name: "Rose", room: rgb(0xd9708f), edge: rgb(0x361020)), Mood(name: "Moss", room: rgb(0x7d8c3c), edge: rgb(0x171c08)),
  Mood(name: "Copper", room: rgb(0xb8743c), edge: rgb(0x2a1407)), Mood(name: "Plum", room: rgb(0x9a3f9e), edge: rgb(0x220824)),
  Mood(name: "Ocean", room: rgb(0x2560b8), edge: rgb(0x040f2b)),
]
let patterns: [(name: String, shape: Int)] = [
  ("Lines", 0), ("Circles", 1), ("Waves", 5),
  ("Stars", 11), ("Fireflies", 15),
  ("Bubbles", 10), ("Honeycomb", 4), ("Mesh", 9),
  ("Needles", 6), ("Dots", 2), ("Squares", 3),
  ("Zebra", 14),
]  // shape is the number in the shader, and what is saved
let faint: Set = [11, 15]  // stars and fireflies need the dark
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
  @Published var mood = moods.firstIndex { $0.name == (d.string(forKey: "room") == "Sky" ? "Peach" : d.string(forKey: "room")) } ?? (d.string(forKey: "room") != nil || d.integer(forKey: "mood") == 8 ? own : min(max(d.integer(forKey: "mood"), 0), 7)) {
    didSet { Self.d.set(mood < own ? moods[mood].name : "My colour", forKey: "room") }
  }
  @Published var bright = d.bool(forKey: "bright") { didSet { Self.d.set(bright, forKey: "bright") } }
  @Published var darkness = num("darkness", 0.3) { didSet { Self.d.set(darkness, forKey: "darkness") } }
  @Published var brightness = num("brightness", 0.2) { didSet { Self.d.set(brightness, forKey: "brightness") } }
  /// Dark and bright follow the Mac's own setting.
  @Published var follow = d.bool(forKey: "follow") { didSet { Self.d.set(follow, forKey: "follow"); followMac() } }
  func followMac() { if follow { bright = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua } }
  @Published var tab = 0
  @Published var paused = false
  /// True until the first launch is over: shows a short note in the settings.
  @Published var welcome = !d.bool(forKey: "seen")
  /// The most frames a second: 30, 60 or 120.
  @Published var fps = d.object(forKey: "fps") as? Int ?? 60 { didSet { Self.d.set(fps, forKey: "fps") } }
  var open = false, auto = false  // the settings are open; the last change came from the timer
  /// Minutes between changes; 0 is never.
  @Published var every = d.object(forKey: "every") as? Int ?? 0 { didSet { Self.d.set(every, forKey: "every") } }
  @Published var mix = d.bool(forKey: "mix") { didSet { Self.d.set(mix, forKey: "mix") } }
  @Published var ink = min(max(d.integer(forKey: "ink"), 0), ownInk) { didSet { Self.d.set(ink, forKey: "ink") } }
  @Published var customInk = UInt32(clamping: d.object(forKey: "customInk") as? Int ?? 0xff8a3d) { didSet { Self.d.set(Int(customInk), forKey: "customInk") } }
  @Published var thick = num("thick", 1) { didSet { Self.d.set(thick, forKey: "thick") } }
  @Published var clicks = d.object(forKey: "clicks") as? Bool ?? false { didSet { Self.d.set(clicks, forKey: "clicks") } }
  @Published var lock = d.object(forKey: "lock") as? Bool ?? d.bool(forKey: "seen") { didSet { Self.d.set(lock, forKey: "lock") } }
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
  func shade(_ room: RGB, _ edge: RGB, by k: Double? = nil) -> (RGB, RGB) {
    if !bright { let k = Float(1 - 0.88 * (k ?? darkness)); return (room * k, edge * k) }
    let w = Float(0.2 + 0.65 * (k ?? brightness)), white = RGB(1, 1, 1), grey = room.sum() / 3
    let room = simd_clamp(RGB(repeating: grey) + (room - grey) * 1.35, RGB(repeating: 0), white)  // livelier, as white washes colour out
    return (room + (white - room) * w, room + (white - room) * w * 0.55)
  }
  /// The last number is how much of the rainbow to use.
  var inkColour: SIMD4<Float> { ink == rainbow ? [1, 1, 1, 1] : SIMD4(ink == ownInk ? rgb(customInk) : inks[ink].1, 0) }
  /// What to go back to after "Surprise me".
  @Published var before: (mood: Int, pattern: Int, ink: Int)?
  func surprise() {
    before = (mood, pattern, ink); Room.shared.changed = CACurrentMediaTime()
    mood = (0..<own).filter { $0 != mood }.randomElement()!
    pattern = patterns.map(\.shape).filter { $0 != pattern && !(bright && faint.contains($0)) }.randomElement()!
    ink = (0...rainbow).filter { $0 != ink }.randomElement()!
  }
  func undo() { if let b = before { (mood, pattern, ink, before) = (b.mood, b.pattern, b.ink, nil) } }
}

struct Uniforms: Equatable {
  var c1 = SIMD4<Float>(), c2 = SIMD4<Float>(), ink = SIMD4<Float>(1, 1, 1, 0), m = SIMD2<Float>(), click = SIMD2<Float>()
  var t: Float = 0, a: Float = 1, lines: Float = 1, pull: Float = 1, count: Float = 9, shape: Float = 0, thick: Float = 1, age: Float = 99, bright: Float = 0
  var flow: Float = 0, bend: Float = 1  // a clock that never turns back; how far things bend to the mouse
}

/// The clock and the colour, shared so that every screen shows the same room.
final class Room {
  static let shared = Room()
  var t = 0.0, flow = 0.0, last = CACurrentMediaTime(), changed = CACurrentMediaTime()
  var ink = Settings.shared.inkColour, pattern = Settings.shared.pattern, shown = Float(1), bright = Float(Settings.shared.bright ? 1 : 0)
  var click = NSPoint.zero, clicked = -99.0, slow = false, nextPower = 0.0
  var c1 = Settings.shared.colours.0, c2 = Settings.shared.colours.1

  var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  func tick() {
    let s = Settings.shared, now = CACurrentMediaTime(), dt = min(now - last, 0.1)
    last = now
    if !still && !s.paused { t += dt * s.speed; flow += dt * s.speed }
    if s.every == 0 || s.paused { changed = now } else if now - changed > Double(s.every) * 60 {
      changed = now; s.auto = true; s.mood = (s.mood + 1) % own
      if s.mix {
        let all = patterns.map(\.shape).filter { !(s.bright && faint.contains($0)) || $0 == s.pattern }
        s.pattern = all[((all.firstIndex(of: s.pattern) ?? 0) + 1) % all.count]
      }
    }
    // The old pattern fades out before the new one fades in. After five hours bubbles and fireflies start over the same way, unseen.
    if pattern != s.pattern || flow > 18000 && [10, 15].contains(pattern) { shown -= Float(dt * 4); if shown <= 0 { shown = 0; pattern = s.pattern; flow = 0 } } else { shown = min(1, shown + Float(dt * 2.5)) }
    if now > nextPower {
      nextPower = now + 5
      let source = IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo().takeRetainedValue())?.takeUnretainedValue()
      let battery = source.map { $0 as String } == kIOPMBatteryPowerKey, info = ProcessInfo.processInfo
      slow = s.saver && (battery || info.isLowPowerModeEnabled) || info.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }
    let k = Float(1 - exp(-dt * (s.open ? 6 : 0.9))), to = s.colours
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
  var mouse = SIMD2<Double>(0, 0), target = SIMD2<Double>(0, 0), last = CACurrentMediaTime(), moved = CACurrentMediaTime()
  var calm = 1.0, covered = false, nextLook = 0.0, drawn: Uniforms?, size = CGSize.zero

  static func encode(_ pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer, _ u: Uniforms) {
    var u = u
    let e = buffer.makeRenderCommandEncoder(descriptor: pass)!
    e.setRenderPipelineState(pipeline); e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
  }
  static func uniforms(_ c1: RGB, _ c2: RGB, _ m: SIMD2<Double>, _ t: Float, _ aspect: Double) -> Uniforms {
    let s = Settings.shared, lin = { (c: RGB) in SIMD4<Float>(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2), 1) }
    let i = s.inkColour, l = lin(RGB(i.x, i.y, i.z))
    return Uniforms(c1: lin(c1), c2: lin(c2), ink: [l.x, l.y, l.z, i.w], m: SIMD2<Float>(m), t: t, a: Float(aspect), lines: Float(s.lines), pull: Float(s.pull), count: Float(s.count), shape: Float(s.pattern), thick: Float(s.thick), bright: s.bright ? 1 : 0, flow: t, bend: Float(s.pull))
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
  /// True when windows hide nearly all of a screen. Looks at 24 by 15 places.
  static func hidden(_ screen: NSScreen) -> Bool {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [], b = CGDisplayBounds(screen.id)
    let windows = list.compactMap { w -> CGRect? in
      guard w[kCGWindowLayer as String] as? Int == 0, w[kCGWindowAlpha as String] as? Double ?? 0 >= 1, let r = w[kCGWindowBounds as String] else { return nil }
      return CGRect(dictionaryRepresentation: r as! CFDictionary)
    }
    var open = 0
    for x in 0..<24 { for y in 0..<15 {
      let p = CGPoint(x: b.minX + b.width * (Double(x) + 0.5) / 24, y: b.minY + b.height * (Double(y) + 0.5) / 15)
      if !windows.contains(where: { $0.contains(p) }) { open += 1 }
    } }
    return open < 54  // 15%
  }
  func draw(in view: MTKView) {
    guard let window = view.window, window.frame.height > 0 else { return }
    let f = window.frame, room = Room.shared, s = Settings.shared
    room.tick()
    let now = CACurrentMediaTime(), dt = min(now - last, 0.1), p = NSEvent.mouseLocation
    last = now
    // On the other screens the light keeps its place, just outside the edge nearest the mouse.
    let to = SIMD2(min(max((p.x - f.minX) / f.width * 2 - 1, -1.3), 1.3), min(max((p.y - f.minY) / f.height * 2 - 1, -1.3), 1.3))
    if to != target, !s.paused { target = to; moved = now }
    mouse += (target - mouse) * (1 - exp(-dt * 5))
    if max(abs(target.x - mouse.x), abs(target.y - mouse.y)) < 0.0005 { mouse = target }
    // When the mouse rests, everything but Lines settles down.
    let rest = room.pattern == 0 || now - moved < 3 ? 1 : 0.4
    calm = abs(rest - calm) < 0.002 ? rest : calm + (rest - calm) * (1 - exp(-dt * 1.5))

    if now > nextLook { nextLook = now + 1; covered = window.screen.map(Self.hidden) ?? false }
    // The full rate only while something moves quickly: the slow drift looks the same at 30.
    let busy = mouse != target || now - room.clicked < 5 || room.shown < 1 || s.speed > 2
    let rate = s.paused ? 10 : covered ? 15 : room.slow ? 24 : busy ? s.fps : 30
    if view.preferredFramesPerSecond != rate { view.preferredFramesPerSecond = rate }

    var u = Self.uniforms(room.c1, room.c2, mouse, room.time, f.width / f.height)
    u.shape = Float(room.pattern); u.lines *= room.shown; u.bright = room.bright; u.flow = Float(room.flow)
    u.pull *= Float(calm); u.bend = room.still ? 0 : u.pull
    u.ink = [pow(room.ink.x, 2.2), pow(room.ink.y, 2.2), pow(room.ink.z, 2.2), room.ink.w]
    u.click = [Float((room.click.x - f.minX) / f.width * 2 - 1), Float((room.click.y - f.minY) / f.height * 2 - 1)]
    u.age = Float(min(now - room.clicked, 99))
    // Nothing changed, nothing to draw.
    guard u != drawn || view.drawableSize != size, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let buffer = Self.queue.makeCommandBuffer() else { return }
    drawn = u; size = view.drawableSize
    Self.encode(pass, buffer, u)
    buffer.present(drawable); buffer.commit()
  }
}
extension Painter: NSWindowDelegate {
  /// Nothing is drawn while the desktop is fully covered.
  func windowDidChangeOcclusionState(_ n: Notification) {
    guard let w = n.object as? NSWindow else { return }
    (w.contentView as? MTKView)?.isPaused = !w.occlusionState.contains(.visible)
  }
}
extension NSScreen { var id: UInt32 { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 ?? 0 } }

/// Draws one still picture.
func image(_ u: Uniforms, _ width: Int, _ height: Int) -> CGImage {
  let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
  d.usage = .renderTarget; d.storageMode = .shared
  let tex = Painter.device.makeTexture(descriptor: d)!, pass = MTLRenderPassDescriptor(), b = Painter.queue.makeCommandBuffer()!
  pass.colorAttachments[0].texture = tex; pass.colorAttachments[0].storeAction = .store
  Painter.encode(pass, b, u); b.commit(); b.waitUntilCompleted()
  let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
  tex.getBytes(c.data!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
  return c.makeImage()!
}
/// Saves a picture as HEIC, or as PNG when the name ends in png.
func picture(_ u: Uniforms, _ width: Int, _ height: Int, _ url: URL) throws {
  try autoreleasepool {
    let type = (url.pathExtension == "png" ? UTType.png : .heic).identifier as CFString
    guard let file = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image(u, width, height), [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
    if !CGImageDestinationFinalize(file) { throw CocoaError(.fileWriteUnknown) }
  }
}

/// Apps can't draw on the lock screen, but macOS shows the system wallpaper there. So this keeps a matching picture as the system wallpaper.
final class LockPicture {
  static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Room/pictures", isDirectory: true)
  var watch: AnyCancellable?, was = Settings.shared.lock, round = 0, saved: Uniforms?
  /// Everything that changes how the picture looks.
  var look: Uniforms { Painter.uniforms(Settings.shared.colours.0, Settings.shared.colours.1, [0.3, 0.2], 0, 1) }

  func start() {
    watch = Settings.shared.objectWillChange.debounce(for: .seconds(1.5), scheduler: RunLoop.main).sink { [weak self] _ in self?.settingsChanged() }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in Settings.shared.lock ? self?.apply() : self?.restore() }
    // Changes made by the timer are saved only when the picture is about to be seen.
    let late = { [weak self] (_: Notification) in if let self, self.look != self.saved { self.draw() } }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: late)
    DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main, using: late)
    draw()
  }
  func settingsChanged() {
    let s = Settings.shared, on = s.lock, auto = s.auto
    s.auto = false
    if on != was { was = on; return on ? draw() : restore() }
    if on, !auto, look != saved { draw() }
  }
  func file(_ s: NSScreen) -> String { "screen-\(s.id)-" }
  func ours(_ url: URL?) -> Bool { url?.path.hasPrefix(Self.folder.path) ?? false }

  func draw() {
    guard Settings.shared.lock else { return }
    round += 1; saved = look
    let mine = round, stamp = Int(Date().timeIntervalSince1970 * 1000), t = Room.shared.time, flow = Float(Room.shared.flow)
    let jobs = NSScreen.screens.map { s in
      (URL(fileURLWithPath: "\(file(s))\(stamp).heic", relativeTo: Self.folder), Int(s.frame.width * s.backingScaleFactor), Int(s.frame.height * s.backingScaleFactor),
        Painter.uniforms(Settings.shared.colours.0, Settings.shared.colours.1, [0.3, 0.2], t, s.frame.width / s.frame.height))
    }
    DispatchQueue.global(qos: .utility).async {
      do {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        for (url, w, h, u) in jobs { var u = u; u.flow = flow; try picture(u, w, h, url) }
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
      if let now, !ours(now) {
        let o = NSWorkspace.shared.desktopImageOptions(for: s) ?? [:], c = (o[.fillColor] as? NSColor)?.usingColorSpace(.sRGB)
        UserDefaults.standard.set(now.path, forKey: "before-\(s.id)")
        UserDefaults.standard.set([o[.imageScaling] as? Int ?? 3, o[.allowClipping] as? Bool == false ? 0 : 1, c?.redComponent ?? 0, c?.greenComponent ?? 0, c?.blueComponent ?? 0], forKey: "options-\(s.id)")
      }
      do { try NSWorkspace.shared.setDesktopImageURL(url, for: s, options: [:]) } catch { NSLog("Room: could not set the lock screen picture: \(error)"); continue }
      // Keep the two newest: another space may still show the one before.
      let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
      for old in all.filter({ $0.lastPathComponent.hasPrefix(file(s)) }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).dropFirst(2) { try? FileManager.default.removeItem(at: old) }
    }
  }
  func restore() {
    round += 1
    for s in NSScreen.screens where ours(NSWorkspace.shared.desktopImageURL(for: s)) {
      let path = UserDefaults.standard.string(forKey: "before-\(s.id)") ?? "/System/Library/CoreServices/DefaultDesktop.heic"
      var options: [NSWorkspace.DesktopImageOptionKey: Any] = [:]
      if let o = UserDefaults.standard.array(forKey: "options-\(s.id)") as? [Double], o.count == 5 {
        options = [.imageScaling: Int(o[0]), .allowClipping: o[1] == 1, .fillColor: NSColor(srgbRed: o[2], green: o[3], blue: o[4], alpha: 1)]
      }
      try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: path), for: s, options: options)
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
/// Apple's colour picker, for the room or for the lines.
final class ColourPicker: NSObject {
  static let shared = ColourPicker()
  var room = true
  func open(room: Bool) {
    let p = NSColorPanel.shared, c = rgb(room ? Settings.shared.custom : Settings.shared.customInk)
    p.setTarget(nil); p.color = NSColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    self.room = room; p.showsAlpha = false; p.isContinuous = true; p.setTarget(self); p.setAction(#selector(changed)); p.orderFront(nil)
  }
  @objc func changed(_ p: NSColorPanel) {
    guard let n = p.color.usingColorSpace(.sRGB) else { return }
    let b = { (v: CGFloat) in UInt32(min(max(v, 0), 1) * 255 + 0.5) }, hex = b(n.redComponent) << 16 | b(n.greenComponent) << 8 | b(n.blueComponent), s = Settings.shared
    if room { s.custom = hex; s.mood = own } else { s.customInk = hex; s.ink = ownInk }
  }
}
struct Panel: View {
  @ObservedObject var s = Settings.shared

  func color(_ c: RGB) -> Color { Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
  func swatch(_ i: Int, _ name: String) -> some View {
    let c = s.base(i), look = s.shade(c.0, c.1, by: 0.3)  // one fixed shade, or they all look black in a dark room
    return Button { s.mood = i; if i == own { ColourPicker.shared.open(room: true) } } label: {
      VStack(spacing: 4) {
        RoundedRectangle(cornerRadius: 9).fill(RadialGradient(colors: [color(look.0), color(look.1)], center: .center, startRadius: 0, endRadius: 40)).frame(height: 38)
          .overlay { if i == own { Image(systemName: "plus").foregroundStyle(s.bright ? .black : .white).opacity(0.8) } }
          .overlay(frame(s.mood == i))
        Text(name).font(.caption).lineLimit(1)
      }
    }.buttonStyle(Tile()).accessibilityLabel(name).accessibilityAddTraits(s.mood == i ? .isSelected : [])
  }
  func frame(_ on: Bool) -> some View {
    RoundedRectangle(cornerRadius: 9).strokeBorder(on ? Color.accentColor : .primary.opacity(0.12), lineWidth: on ? 3 : 1)
  }
  func inkDot(_ i: Int, _ name: String, _ fill: some ShapeStyle) -> some View {
    Button { s.ink = i; if i == ownInk { ColourPicker.shared.open(room: false) } } label: {
      VStack(spacing: 3) {
        Circle().fill(fill).overlay(Circle().strokeBorder(.primary.opacity(0.12))).overlay { if i == ownInk { Image(systemName: "plus").font(.caption).foregroundStyle(.black.opacity(0.7)) } }
          .padding(4).overlay(Circle().strokeBorder(s.ink == i ? Color.accentColor : .clear, lineWidth: 2.5)).frame(width: 34, height: 34)
        Text(name).font(.caption)
      }.frame(maxWidth: .infinity)
    }.buttonStyle(Tile()).accessibilityLabel(name).accessibilityAddTraits(s.ink == i ? .isSelected : [])
  }
  func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
    GridRow { Text(name); Slider(value: value, in: range).accessibilityLabel(name) }
  }
  func columns(_ n: Int, _ gap: CGFloat) -> [GridItem] { Array(repeating: GridItem(.flexible(), spacing: gap), count: n) }

  /// Small real pictures of the patterns, drawn once.
  static let small: [Int: NSImage] = Dictionary(uniqueKeysWithValues: patterns.enumerated().map { i, p in
    let m = moods[[6, 1, 5, 4, 2, 13, 12, 14, 7, 11, 10, 8][i % 12]], lin = { (c: RGB) in SIMD4<Float>(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2), 1) }
    let u = Uniforms(c1: lin(m.room * 0.7), c2: lin(m.edge * 0.7), ink: [1, 0.85, 0.65, 0], m: [-0.3, 0.1], t: 41, a: 1.6, lines: 1.5, count: 6, shape: Float(p.shape), flow: 41)
    return (p.shape, NSImage(cgImage: image(u, 256, 160), size: NSSize(width: 64, height: 40)))
  })
  var patternTab: some View {
    VStack(alignment: .leading, spacing: 14) {
      LazyVGrid(columns: columns(4, 8), spacing: 10) {
        ForEach(patterns, id: \.shape) { p in
          Button { s.pattern = p.shape } label: {
            VStack(spacing: 4) {
              Image(nsImage: Self.small[p.shape]!).resizable().aspectRatio(1.6, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 9)).overlay(frame(s.pattern == p.shape))
              Text(p.name).font(.caption).lineLimit(1)
            }
          }.buttonStyle(Tile()).accessibilityLabel(p.name).accessibilityAddTraits(s.pattern == p.shape ? .isSelected : [])
        }
      }
      HStack { Button("Surprise me") { s.surprise() }; Button("Undo") { s.undo() }.disabled(s.before == nil) }
      Divider()
      Grid(alignment: .leading, verticalSpacing: 12) {
        slider("Line strength", $s.lines, 0...2); slider("Thickness", $s.thick, 0.5...3).disabled(s.pattern == 2)  // dots have no lines
        slider("How many", $s.count, 4...24); slider("Speed", $s.speed, 0...5).disabled(Room.shared.still); slider("Mouse effect", $s.pull, 0...2)
      }
      if Room.shared.still { Text("Your Mac is set to reduce motion, so Room stays still.").font(.caption).foregroundStyle(.secondary) }
      Button("Reset sliders") { s.lines = 1; s.thick = 1; s.count = 9; s.speed = 1; s.pull = 1 }
    }
  }
  var colourTab: some View {
    VStack(alignment: .leading, spacing: 12) {
      Picker("Mode", selection: Binding(get: { s.follow ? 2 : s.bright ? 1 : 0 }, set: { s.follow = $0 == 2; if $0 < 2 { s.bright = $0 == 1 } })) {
        Text("Dark").tag(0); Text("Bright").tag(1); Text("Same as Mac").tag(2)
      }.pickerStyle(.segmented).labelsHidden()
      HStack {
        Text(s.bright ? "How bright" : "How dark")
        Slider(value: s.bright ? $s.brightness : $s.darkness, in: 0...1).accessibilityLabel(s.bright ? "How bright" : "How dark")
      }
      Text("Room").font(.subheadline).foregroundStyle(.secondary)
      LazyVGrid(columns: columns(4, 8), spacing: 10) {
        ForEach(moods.indices, id: \.self) { i in swatch(i, moods[i].name) }
        swatch(own, "My own")
      }
      Text("Lines").font(.subheadline).foregroundStyle(.secondary)
      LazyVGrid(columns: columns(5, 4), spacing: 8) {
        ForEach(inks.indices, id: \.self) { i in inkDot(i, inks[i].0, color(inks[i].1)) }
        inkDot(rainbow, "Rainbow", AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
        inkDot(ownInk, "My own", color(rgb(s.customInk)))
      }
    }
  }
  var loginSwitch: some View {
    Toggle("Open when I log in", isOn: Binding(get: { s.login }, set: { on in
      do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; s.problem = "" } catch { s.problem = error.localizedDescription }
      s.login = SMAppService.mainApp.status == .enabled
    }))
  }
  var lockSwitch: some View {
    VStack(alignment: .leading, spacing: 3) {
      Toggle("Match my lock screen", isOn: $s.lock)
      Text("This changes your wallpaper picture. Turn it off to get yours back.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }
  var moreTab: some View {
    VStack(alignment: .leading, spacing: 14) {
      Group {
        loginSwitch; lockSwitch
        Toggle("Save power on battery", isOn: $s.saver)
        Toggle("Ripple when I click the desktop", isOn: $s.clicks)
      }.toggleStyle(Switches())
      if !s.problem.isEmpty { Text(s.problem).font(.caption).foregroundStyle(.red) }
      Divider()
      VStack(alignment: .leading, spacing: 6) {
        Text("Frames a second")
        Picker("Frames a second", selection: $s.fps) {
          Text("30").tag(30); Text("60").tag(60)
          if s.fps > 60 || NSScreen.screens.contains(where: { $0.maximumFramesPerSecond > 60 }) { Text("120 ProMotion").tag(120) }
        }.pickerStyle(.segmented).labelsHidden()
        Text("Used while things move. At rest Room drops to 30 to save power.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Divider()
      Picker("Change colour", selection: $s.every) {
        Text("Never").tag(0); Text("Every minute").tag(1); Text("Every 5 minutes").tag(5); Text("Every 30 minutes").tag(30); Text("Every hour").tag(60)
      }
      Toggle("Change the pattern too", isOn: $s.mix).toggleStyle(Switches()).disabled(s.every == 0)
      Divider()
      Button("Quit Room") { lockPicture.restore(); NSApp.terminate(nil) }
    }
  }
  var body: some View {
    VStack(spacing: 14) {
      if s.welcome, s.tab == 0 {
        VStack(alignment: .leading, spacing: 10) {
          Text("Room is on. Move your mouse over the desktop.").fixedSize(horizontal: false, vertical: true)
          loginSwitch; lockSwitch
        }.toggleStyle(Switches()).padding(12).background(RoundedRectangle(cornerRadius: 9).fill(Color.accentColor.opacity(0.18)))
      }
      HStack {
        Picker("Settings", selection: $s.tab) { Text("Pattern").tag(0); Text("Colour").tag(1); Text("More").tag(2) }.pickerStyle(.segmented).labelsHidden()
        Button { s.paused.toggle() } label: { Image(systemName: s.paused ? "play.fill" : "pause.fill").frame(width: 14) }
          .accessibilityLabel(s.paused ? "Play" : "Pause").help(s.paused ? "Play" : "Pause")
      }
      Group { switch s.tab { case 0: patternTab; case 1: colourTab; default: moreTab } }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }.padding(16).frame(width: 320).fixedSize()
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  var walls: [(NSWindow, Painter)] = [], status: NSStatusItem?
  let popover = NSPopover()
  var appearance: NSKeyValueObservation?, later: DispatchWorkItem?

  func applicationDidFinishLaunching(_ n: Notification) {
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status?.button?.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: "Room wallpaper settings")
    status?.button?.target = self; status?.button?.action = #selector(togglePanel)
    NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    appearance = NSApp.observe(\.effectiveAppearance, options: .initial) { _, _ in DispatchQueue.main.async { Settings.shared.followMac() } }
    Settings.shared.lock = Settings.shared.lock  // remembers the first choice, as the default differs for new users
    // Mouse clicks only: this needs no permission, and only the place of the last click on the desktop is used.
    NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in
      let now = CACurrentMediaTime(), room = Room.shared, p = NSEvent.mouseLocation
      guard Settings.shared.clicks, !Settings.shared.paused, !room.still, now - room.clicked > 1.5, Self.desktop(at: p) else { return }  // one ring at a time
      room.click = p; room.clicked = now
    }
    rebuild(); lockPicture.start()
    if !UserDefaults.standard.bool(forKey: "seen") { UserDefaults.standard.set(true, forKey: "seen"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.showPanel() } }  // the icon needs a moment to get its place
  }
  func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { showPanel(); return false }

  /// The desktop and its icons are the only windows below the normal ones.
  static func desktop(at p: NSPoint) -> Bool {
    let n = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0)
    guard n > 0, let w = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(n)) as? [[String: Any]])?.first else { return n <= 0 }
    return w[kCGWindowLayer as String] as? Int ?? 0 < 0
  }
  /// Plugging in a screen sends several of these in a row.
  @objc func screensChanged() {
    later?.cancel(); let job = DispatchWorkItem { [weak self] in self?.rebuild() }
    later = job; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: job)
  }
  func rebuild() {
    walls.forEach { $0.0.close() }
    walls = NSScreen.screens.map { screen in
      let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false), v = MTKView(frame: .zero, device: Painter.device), p = Painter()
      w.isReleasedWhenClosed = false; w.animationBehavior = .none
      w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))  // above the wallpaper, below the icons
      w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
      w.ignoresMouseEvents = true; w.hasShadow = false; w.backgroundColor = .black
      v.colorPixelFormat = .bgra8Unorm; v.delegate = p; v.isPaused = false
      w.contentView = v; w.setFrame(screen.frame, display: true); w.orderFront(nil)
      w.delegate = p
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
    Settings.shared.open = true
    popover.show(relativeTo: icon.bounds, of: icon, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
    DispatchQueue.main.async { icon.highlight(self.popover.isShown) }
  }
  var picking: Bool { NSColorPanel.sharedColorPanelExists && NSColorPanel.shared.isVisible }
  /// Apple's colour picker is a window of its own, so clicks in it must not close the settings.
  func popoverShouldClose(_ p: NSPopover) -> Bool { !picking }
  func popoverDidClose(_ n: Notification) { Settings.shared.open = false; Settings.shared.welcome = false; status?.button?.highlight(false); if picking { NSColorPanel.shared.close() } }
  func applicationDidResignActive(_ n: Notification) { popover.close() }
}

/// `Room --shots folder` draws the settings window, every colour, and the mouse in two places, to PNG files and quits.
@MainActor func shots(_ dir: String) {
  func save(_ name: String, _ u: Uniforms) { try! picture(u, 960, 600, URL(fileURLWithPath: "\(dir)/\(name).png")) }
  let s = Settings.shared
  for tab in 0...2 {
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
      if !bright, [11, 15, 10].contains(p.shape) { for f in 1...3 { u.t = 40 + Float(f) * 0.5; u.flow = u.t; save("move-\(p.name)-\(f)", u) } }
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
