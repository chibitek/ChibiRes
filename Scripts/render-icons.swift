import AppKit
import CoreGraphics

let assets = URL(fileURLWithPath: CommandLine.arguments[1])

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func bitmap(_ size: Int, draw: (CGContext, CGFloat) -> Void) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setShouldAntialias(true)
    context.interpolationQuality = .high
    draw(context, CGFloat(size))
    let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawAppIcon(_ c: CGContext, _ s: CGFloat) {
    let u = s / 1024
    let tile = CGRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let tilePath = roundedRect(tile, 185 * u)

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12 * u), blur: 28 * u, color: color(0x000000, 0.32))
    c.addPath(tilePath)
    c.setFillColor(color(0x004F71))
    c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tilePath)
    c.clip()
    let background = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(0x00B398), color(0x00808A), color(0x004F71)] as CFArray, locations: [0, 0.45, 1])!
    c.drawLinearGradient(background, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(glow, startCenter: CGPoint(x: 330 * u, y: 820 * u), startRadius: 0, endCenter: CGPoint(x: 330 * u, y: 820 * u), endRadius: 520 * u, options: [])
    c.restoreGState()

    let bezel = CGRect(x: 214 * u, y: 352 * u, width: 596 * u, height: 404 * u)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 24 * u, color: color(0x00283A, 0.45))
    c.addPath(roundedRect(bezel, 44 * u))
    c.setFillColor(color(0xFFFFFF))
    c.fillPath()
    c.restoreGState()

    c.addPath(CGPath(roundedRect: CGRect(x: 462 * u, y: 268 * u, width: 100 * u, height: 92 * u), cornerWidth: 14 * u, cornerHeight: 14 * u, transform: nil))
    c.setFillColor(color(0xEAF4F2))
    c.fillPath()
    c.addPath(roundedRect(CGRect(x: 356 * u, y: 236 * u, width: 312 * u, height: 44 * u), 22 * u))
    c.setFillColor(color(0xFFFFFF))
    c.fillPath()

    let screen = bezel.insetBy(dx: 30 * u, dy: 30 * u)
    c.saveGState()
    c.addPath(roundedRect(screen, 20 * u))
    c.clip()
    let screenGradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(0x0B3A52), color(0x004F71)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(screenGradient, start: CGPoint(x: screen.minX, y: screen.minY), end: CGPoint(x: screen.maxX, y: screen.maxY), options: [])

    let center = CGPoint(x: screen.midX, y: screen.midY)
    let frames: [(CGFloat, UInt32, CGFloat)] = [(0.86, 0x00B398, 0.55), (0.62, 0x2FD3B6, 0.8), (0.38, 0xF2A900, 1)]
    for (scale, hex, alpha) in frames {
        let w = screen.width * scale
        let h = w * 9 / 16
        let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        c.addPath(roundedRect(rect, 10 * u * scale + 4 * u))
        c.setStrokeColor(color(hex, alpha))
        c.setLineWidth(14 * u)
        c.strokePath()
    }
    let dot = CGRect(x: center.x - 30 * u, y: center.y - 17 * u, width: 60 * u, height: 34 * u)
    c.addPath(roundedRect(dot, 8 * u))
    c.setFillColor(color(0xF2A900))
    c.fillPath()

    c.setStrokeColor(color(0xFFFFFF, 0.92))
    c.setLineWidth(16 * u)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    let arm: CGFloat = 46 * u
    let corners = [
        (CGPoint(x: screen.minX + 44 * u, y: screen.maxY - 44 * u), CGVector(dx: 1, dy: -1)),
        (CGPoint(x: screen.maxX - 44 * u, y: screen.maxY - 44 * u), CGVector(dx: -1, dy: -1)),
        (CGPoint(x: screen.minX + 44 * u, y: screen.minY + 44 * u), CGVector(dx: 1, dy: 1)),
        (CGPoint(x: screen.maxX - 44 * u, y: screen.minY + 44 * u), CGVector(dx: -1, dy: 1))
    ]
    for (point, direction) in corners {
        c.move(to: CGPoint(x: point.x + direction.dx * arm, y: point.y))
        c.addLine(to: point)
        c.addLine(to: CGPoint(x: point.x, y: point.y + direction.dy * arm))
        c.strokePath()
    }
    c.restoreGState()
}

func drawMenuIcon(_ c: CGContext, _ s: CGFloat) {
    let u = s / 18
    c.setStrokeColor(color(0x000000))
    c.setFillColor(color(0x000000))
    c.setLineWidth(1.5 * u)
    c.setLineJoin(.round)
    c.setLineCap(.round)
    let bezel = CGRect(x: 1.75 * u, y: 5 * u, width: 14.5 * u, height: 10 * u)
    c.addPath(roundedRect(bezel, 2 * u))
    c.strokePath()
    c.move(to: CGPoint(x: 9 * u, y: 5 * u))
    c.addLine(to: CGPoint(x: 9 * u, y: 3 * u))
    c.move(to: CGPoint(x: 5.5 * u, y: 2.25 * u))
    c.addLine(to: CGPoint(x: 12.5 * u, y: 2.25 * u))
    c.strokePath()
    let inner = CGRect(x: 6.5 * u, y: 8.4 * u, width: 5 * u, height: 3.2 * u)
    c.addPath(roundedRect(inner, 0.8 * u))
    c.fillPath()
    c.setLineWidth(1.25 * u)
    let arm = 1.6 * u
    let points = [(CGPoint(x: 4.2 * u, y: 12.6 * u), 1.0, -1.0), (CGPoint(x: 13.8 * u, y: 12.6 * u), -1.0, -1.0), (CGPoint(x: 4.2 * u, y: 7.4 * u), 1.0, 1.0), (CGPoint(x: 13.8 * u, y: 7.4 * u), -1.0, 1.0)]
    for (p, dx, dy) in points {
        c.move(to: CGPoint(x: p.x + dx * arm, y: p.y))
        c.addLine(to: p)
        c.addLine(to: CGPoint(x: p.x, y: p.y + dy * arm))
        c.strokePath()
    }
}

func write(_ data: Data, _ path: URL) throws {
    try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: path)
}

let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try write(bitmap(pixels, draw: drawAppIcon), iconSet.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
try write(try JSONSerialization.data(withJSONObject: ["images": images, "info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys]), iconSet.appendingPathComponent("Contents.json"))

let menuSet = assets.appendingPathComponent("MenuBarIcon.imageset")
var menuImages: [[String: String]] = []
for scale in [1, 2, 3] {
    let name = "MenuBarIcon@\(scale)x.png"
    try write(bitmap(18 * scale, draw: drawMenuIcon), menuSet.appendingPathComponent(name))
    menuImages.append(["idiom": "universal", "scale": "\(scale)x", "filename": name])
}
try write(try JSONSerialization.data(withJSONObject: ["images": menuImages, "info": ["author": "xcode", "version": 1], "properties": ["template-rendering-intent": "template"]], options: [.prettyPrinted, .sortedKeys]), menuSet.appendingPathComponent("Contents.json"))

let logoSet = assets.appendingPathComponent("Logo.imageset")
var logoImages: [[String: String]] = []
for scale in [1, 2, 3] {
    let name = "Logo@\(scale)x.png"
    try write(bitmap(64 * scale, draw: drawAppIcon), logoSet.appendingPathComponent(name))
    logoImages.append(["idiom": "universal", "scale": "\(scale)x", "filename": name])
}
try write(try JSONSerialization.data(withJSONObject: ["images": logoImages, "info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys]), logoSet.appendingPathComponent("Contents.json"))

let accent = assets.appendingPathComponent("AccentColor.colorset")
let accentJSON: [String: Any] = ["colors": [
    ["idiom": "universal", "color": ["color-space": "srgb", "components": ["red": "0x00", "green": "0xB3", "blue": "0x98", "alpha": "1.000"]]],
    ["idiom": "universal", "appearances": [["appearance": "luminosity", "value": "dark"]], "color": ["color-space": "srgb", "components": ["red": "0x2F", "green": "0xD3", "blue": "0xB6", "alpha": "1.000"]]]
], "info": ["author": "xcode", "version": 1]]
try write(try JSONSerialization.data(withJSONObject: accentJSON, options: [.prettyPrinted, .sortedKeys]), accent.appendingPathComponent("Contents.json"))
try write(try JSONSerialization.data(withJSONObject: ["info": ["author": "xcode", "version": 1]], options: [.prettyPrinted]), assets.appendingPathComponent("Contents.json"))
print("rendered")
