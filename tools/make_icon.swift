import Cocoa
import ImageIO
import UniformTypeIdentifiers
let S = 1024
let cs = CGColorSpaceCreateDeviceRGB()

func triVerts(_ c: CGPoint, _ r: CGFloat, _ rot: CGFloat) -> [CGPoint] {
    var v: [CGPoint] = []
    for i in 0..<3 { let a = -CGFloat.pi/2 + CGFloat(i) * (2 * .pi/3) + rot
        v.append(CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)) }
    return v
}
func ang(_ a: CGPoint, _ b: CGPoint) -> CGFloat { atan2(b.y - a.y, b.x - a.x) }
func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { sqrt(pow(a.x-b.x,2)+pow(a.y-b.y,2)) }
func reuleaux(_ v: [CGPoint]) -> CGPath {
    let a = dist(v[0], v[1]); let p = CGMutablePath(); p.move(to: v[1])
    p.addArc(center: v[0], radius: a, startAngle: ang(v[0], v[1]), endAngle: ang(v[0], v[2]), clockwise: false)
    p.addArc(center: v[1], radius: a, startAngle: ang(v[1], v[2]), endAngle: ang(v[1], v[0]), clockwise: false)
    p.addArc(center: v[2], radius: a, startAngle: ang(v[2], v[0]), endAngle: ang(v[2], v[1]), clockwise: false)
    p.closeSubpath(); return p
}
func maskFor(_ path: CGPath, _ r: CGFloat) -> CGImage {
    let m = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    m.setFillColor(NSColor.white.cgColor)
    m.addPath(path); m.fillPath()
    m.setStrokeColor(NSColor.white.cgColor); m.setLineWidth(2 * r); m.setLineJoin(.round); m.setLineCap(.round)
    m.addPath(path); m.strokePath()
    return m.makeImage()!
}

// 单音符遮罩（旋转 + 渐变）
func noteMask() -> CGImage {
    let m = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    guard let f = NSFont(name: "Apple Symbols", size: 760) else { return m.makeImage()! }
    let str = "\u{266A}" as NSString
    let attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: NSColor.white]
    let sz = str.size(withAttributes: attrs)
    let ns = NSGraphicsContext(cgContext: m, flipped: false)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ns
    str.draw(at: NSPoint(x: (CGFloat(S) - sz.width) / 2 - 4,
                         y: (CGFloat(S) - sz.height) / 2 + 20), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
    return m.makeImage()!
}

let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let rect = CGRect(x: 44, y: 44, width: CGFloat(S) - 88, height: CGFloat(S) - 88)
let bgp = CGPath(roundedRect: rect, cornerWidth: 224, cornerHeight: 224, transform: nil)
ctx.saveGState(); ctx.addPath(bgp); ctx.clip()
let colors = [CGColor(colorSpace: cs, components: [1, 1, 1, 1])!,
              CGColor(colorSpace: cs, components: [0.88, 0.92, 1.0, 1])!] as CFArray
let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 980), end: CGPoint(x: 512, y: 44), options: [])
ctx.restoreGState()

func fillMasked(_ mask: CGImage, _ cs2: [CGColor], _ a: CGPoint, _ b: CGPoint, shadow: Bool = false) {
    ctx.saveGState()
    if shadow {
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 40,
                      color: CGColor(colorSpace: cs, components: [0.05, 0.15, 0.45, 0.40]))
    }
    ctx.clip(to: CGRect(x: 0, y: 0, width: S, height: S), mask: mask)
    let gg = CGGradient(colorsSpace: cs, colors: cs2 as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(gg, start: a, end: b, options: [])
    ctx.restoreGState()
}

let v1 = triVerts(CGPoint(x: 480, y: 525), 265, 0.16)
fillMasked(maskFor(reuleaux(v1), 34),
           [CGColor(colorSpace: cs, components: [0.24, 0.47, 1.0, 0.80])!,
            CGColor(colorSpace: cs, components: [0.52, 0.38, 0.99, 0.55])!],
           CGPoint(x: 220, y: 780), CGPoint(x: 760, y: 240))
let v2 = triVerts(CGPoint(x: 555, y: 495), 235, -0.44)
fillMasked(maskFor(reuleaux(v2), 30),
           [CGColor(colorSpace: cs, components: [1.0, 0.56, 0.22, 0.78])!,
            CGColor(colorSpace: cs, components: [1.0, 0.33, 0.46, 0.50])!],
           CGPoint(x: 340, y: 780), CGPoint(x: 860, y: 220))

let nm = noteMask()
// 外层淡紫描边
for ang in stride(from: 0, to: Double.pi * 2, by: Double.pi / 8) {
    let dx = CGFloat(cos(ang)) * 11, dy = CGFloat(sin(ang)) * 11
    ctx.saveGState()
    ctx.clip(to: CGRect(x: dx, y: dy, width: CGFloat(S), height: CGFloat(S)), mask: nm)
    ctx.setFillColor(NSColor(calibratedRed: 0.55, green: 0.48, blue: 0.98, alpha: 0.85).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(S), height: CGFloat(S)))
    ctx.restoreGState()
}
// 白色描边（膨胀 8 个方向）
for ang in stride(from: 0, to: Double.pi * 2, by: Double.pi / 4) {
    let dx = CGFloat(cos(ang)) * 6, dy = CGFloat(sin(ang)) * 6
    ctx.saveGState()
    ctx.clip(to: CGRect(x: dx, y: dy, width: CGFloat(S), height: CGFloat(S)), mask: nm)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(S), height: CGFloat(S)))
    ctx.restoreGState()
}
// 音符：渐变蓝
fillMasked(nm,
           [CGColor(colorSpace: cs, components: [0.10, 0.24, 0.92, 1])!,
            CGColor(colorSpace: cs, components: [0.62, 0.34, 0.97, 1])!],
           CGPoint(x: 360, y: 800), CGPoint(x: 780, y: 360), shadow: true)

// 音符高光
ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: 0, width: CGFloat(S), height: CGFloat(S)), mask: nm)
let hl = CGGradient(colorsSpace: cs, colors: [CGColor(colorSpace: cs, components: [1,1,1,0.35])!,
                                              CGColor(colorSpace: cs, components: [1,1,1,0])!] as CFArray, locations: [0,1])!
ctx.drawLinearGradient(hl, start: CGPoint(x: 360, y: 820), end: CGPoint(x: 560, y: 420), options: [])
ctx.restoreGState()

// 星点
func star(_ c: CGPoint, _ r: CGFloat) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: c.x, y: c.y + r))
    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + r*0.18, y: c.y + r*0.18))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x + r*0.18, y: c.y - r*0.18))
    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - r*0.18, y: c.y - r*0.18))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x - r*0.18, y: c.y + r*0.18))
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 16, color: CGColor(colorSpace: cs, components: [1,1,1,0.9])!)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.addPath(p); ctx.fillPath(); ctx.restoreGState()
}
star(CGPoint(x: 790, y: 330), 26)
star(CGPoint(x: 470, y: 600), 15)
star(CGPoint(x: 600, y: 440), 11)

ctx.saveGState()
ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 4, dy: 4), cornerWidth: 220, cornerHeight: 220, transform: nil))
ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.78, 0.84, 0.96, 0.9])!)
ctx.setLineWidth(3); ctx.strokePath(); ctx.restoreGState()

let img = ctx.makeImage()!
let url = URL(fileURLWithPath: "/tmp/icons/perchTX12.png")
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil)
CGImageDestinationFinalize(dest)
print("saved")
