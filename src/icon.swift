// Builds the app icon as an .iconset:  swiftc -swift-version 5 icon.swift -o icon && ./icon AppIcon.iconset
// Style (same family as Cafeína, TeleProm, Archivador Skills and Proyectos): white tile; main shape filled
// with a vertical lilac → periwinkle → strong blue gradient, no shadow behind it; details in translucent
// white "glass"; pale lilac for what is secondary.
// Entornos: a display holding three windows in place, with another desktop waiting behind it.
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

/// Draws the icon on a 1024×1024 canvas (y up).
func drawIcon(_ c: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func gradient(_ colors: [CGColor], _ locs: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locs)!
    }

    // 1. Tile: macOS grid (824 px square, 100 px margin), white → very light gray, hairline edge, faint shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: rgb(0x000000, 0.18))
    c.addPath(rounded(tile, 185)); c.setFillColor(rgb(0xFFFFFF)); c.fillPath()
    c.restoreGState()
    c.saveGState(); c.addPath(rounded(tile, 185)); c.clip()
    c.drawLinearGradient(gradient([rgb(0xFFFEFF), rgb(0xF3F3F4)], [0, 1]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    c.restoreGState()
    c.addPath(rounded(tile.insetBy(dx: 1, dy: 1), 184))
    c.setStrokeColor(rgb(0x000000, 0.07)); c.setLineWidth(2); c.strokePath()

    // 2. The desktop behind, in the family's pale lilac.
    let back = CGRect(x: 318, y: 430, width: 480, height: 340)
    c.saveGState(); c.addPath(rounded(back, 62)); c.clip()
    c.drawLinearGradient(gradient([rgb(0xE8E1FB), rgb(0xD5CAF8)], [0, 1]),
                         start: CGPoint(x: 512, y: back.maxY), end: CGPoint(x: 512, y: back.minY), options: [])
    c.restoreGState()

    // 3. Main shape: the display with its stand.
    let screen = CGRect(x: 226, y: 336, width: 500, height: 360)
    let shape = rounded(screen, 66)
        .union(CGPath(rect: CGRect(x: 432, y: 262, width: 88, height: 90), transform: nil))
        .union(rounded(CGRect(x: 366, y: 240, width: 220, height: 48), 24))
    let body = shape.boundingBoxOfPath
    c.saveGState(); c.addPath(shape); c.clip(using: .winding)
    c.drawLinearGradient(gradient([rgb(0xC3A8FF), rgb(0xAE95FC), rgb(0x8C8CF9), rgb(0x6F86F9), rgb(0x4A4FF6), rgb(0x3328F4)],
                                  [0, 0.22, 0.45, 0.62, 0.82, 1]),
                         start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
    func bloom(_ hex: UInt32, _ a: CGFloat, _ p: CGPoint, _ r: CGFloat) {
        c.drawRadialGradient(gradient([rgb(hex, a), rgb(hex, 0)], [0, 1]), startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }
    bloom(0xC2A4FF, 0.9, CGPoint(x: body.midX + 60, y: body.maxY - 60), 280)
    bloom(0x7FA4FB, 0.8, CGPoint(x: body.minX + 70, y: body.midY), 230)
    bloom(0x2C1FF2, 0.6, CGPoint(x: body.midX + 80, y: body.minY + 20), 250)
    c.restoreGState()

    // 4. Three windows in frosted "glass", each in its place.
    func glass(_ r: CGRect, _ radius: CGFloat) {
        let path = rounded(r, radius)
        c.saveGState()
        c.setShadow(offset: .zero, blur: 16, color: rgb(0xF0F4FF, 0.55))
        c.addPath(path); c.setFillColor(rgb(0xEEF2FE, 0.5)); c.fillPath()
        c.restoreGState()
        c.saveGState(); c.addPath(path); c.clip()
        c.drawLinearGradient(gradient([rgb(0xF4F6FF, 0.92), rgb(0xE6ECFE, 0.78)], [0, 1]),
                             start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY), options: [])
        c.restoreGState()
        c.addPath(path); c.setStrokeColor(rgb(0xFFFFFF, 0.6)); c.setLineWidth(2); c.strokePath()
    }
    let pad: CGFloat = 48, gap: CGFloat = 28, inner = screen.insetBy(dx: pad, dy: pad)
    let left = (inner.width - gap) * 0.58, half = (inner.height - gap) / 2
    glass(CGRect(x: inner.minX, y: inner.minY, width: left, height: inner.height), 30)
    glass(CGRect(x: inner.minX + left + gap, y: inner.minY + half + gap, width: inner.width - left - gap, height: half), 30)
    glass(CGRect(x: inner.minX + left + gap, y: inner.minY, width: inner.width - left - gap, height: half), 30)
}

let out = CommandLine.arguments[1]
for (px, name) in [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),(256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")] {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    drawIcon(c)
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
