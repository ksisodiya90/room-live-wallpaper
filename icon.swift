// Draws Room.icns. Run: swift icon.swift
import AppKit
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
func fade(_ s: [(CGColor, CGFloat)]) -> CGGradient { CGGradient(colorsSpace: space, colors: s.map(\.0) as CFArray, locations: s.map(\.1))! }
/// A soft square that turns into a circle as `power` goes to 2, with a gentle wave in it.
func ring(_ at: CGPoint, _ size: CGFloat, _ power: CGFloat, _ wave: CGFloat) -> CGPath {
  let p = CGMutablePath()
  for i in 0..<360 {
    let a = CGFloat(i) * .pi / 180, r = size / pow(pow(abs(cos(a)), power) + pow(abs(sin(a)), power), 1 / power) * (1 + wave * sin(3 * a + 0.6) + wave * 0.6 * sin(2 * a - 1))
    let q = CGPoint(x: at.x + r * cos(a), y: at.y + r * sin(a)); if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
  }
  p.closeSubpath(); return p
}
let g = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil), light = CGPoint(x: 585, y: 575)
g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: c(0, 0.35)); g.addPath(tile); g.setFillColor(c(0x1a0b2e)); g.fillPath(); g.restoreGState()
g.saveGState(); g.addPath(tile); g.clip()
g.drawRadialGradient(fade([(c(0xff8a5c), 0), (c(0xd8416f), 0.3), (c(0x5b2a86), 0.65), (c(0x170a2b), 1)]), startCenter: light, startRadius: 0, endCenter: light, endRadius: 720, options: .drawsAfterEndLocation)
for i in 0..<4 {
  let t = CGFloat(i) / 3, at = CGPoint(x: 512 + (light.x - 512) * t, y: 512 + (light.y - 512) * t)
  g.addPath(ring(at, 330 - 212 * t, 4.2 - 2.2 * t, 0.012 + 0.02 * t)); g.setLineWidth(30); g.setStrokeColor(c(0xfff0dc, 0.42 + 0.53 * t)); g.strokePath()
}
g.drawRadialGradient(fade([(c(0xffffff), 0), (c(0xfff3dd), 0.32), (c(0xffd2a0, 0.45), 0.42), (c(0xffb37a, 0), 1)]), startCenter: light, startRadius: 0, endCenter: light, endRadius: 105, options: [])
g.addPath(tile); g.setLineWidth(6); g.setStrokeColor(c(0xffffff, 0.16)); g.strokePath()
g.restoreGState()
let full = g.makeImage()!, dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Room.iconset")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
// 512 is the largest size kept: 1024 alone would be bigger than the whole app.
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512)] {
  let s = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  s.interpolationQuality = .high; s.draw(full, in: CGRect(x: 0, y: 0, width: px, height: px))
  try! NSBitmapImageRep(cgImage: s.makeImage()!).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("icon_\(name).png"))
}
let p = try! Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", dir.path, "-o", "Room.icns"]); p.waitUntilExit()
try? FileManager.default.removeItem(at: dir)
exit(p.terminationStatus)
