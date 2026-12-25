// Draws Resources/AppIcon.icns. Run from the project folder after changing it: swift scripts/make-icon.swift
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// Drawn on a 1024 grid with the origin at the bottom left. The body is 824 wide, as Apple's template asks.
func draw(in c: CGContext) {
    let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
    c.addPath(body); c.setFillColor(color(0x4338A8)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(body); c.clip()
    let sky = CGGradient(colorsSpace: space, colors: [color(0x3B2F9E), color(0xA24BB5), color(0xFF9A6B)] as CFArray, locations: [0, 0.52, 1])!
    c.drawLinearGradient(sky, start: point(512, 924), end: point(512, 250), options: [.drawsAfterEndLocation])

    // The notch, turned over so there's something to sit on.
    let notch = CGMutablePath()
    notch.move(to: point(100, 100)); notch.addLine(to: point(100, 236))
    notch.addQuadCurve(to: point(206, 300), control: point(196, 236))
    notch.addQuadCurve(to: point(270, 356), control: point(212, 356))
    notch.addLine(to: point(754, 356))
    notch.addQuadCurve(to: point(818, 300), control: point(812, 356))
    notch.addQuadCurve(to: point(924, 236), control: point(828, 236))
    notch.addLine(to: point(924, 100)); notch.closeSubpath()
    c.addPath(notch); c.setFillColor(color(0x0B0A10)); c.fillPath()

    // Legs
    c.setStrokeColor(color(0xFFB23E)); c.setLineWidth(18); c.setLineCap(.round)
    for x in [CGFloat(478), 548] { c.move(to: point(x, 440)); c.addLine(to: point(x, 365)); c.strokePath() }

    // Tail, behind the body
    let tail = CGMutablePath()
    tail.move(to: point(390, 530)); tail.addLine(to: point(228, 430))
    tail.addQuadCurve(to: point(262, 392), control: point(216, 392))
    tail.addLine(to: point(470, 440)); tail.closeSubpath()
    c.addPath(tail); c.setFillColor(color(0xD9D4F2)); c.fillPath()

    // Beak
    let beak = CGMutablePath()
    beak.move(to: point(690, 716)); beak.addLine(to: point(792, 672)); beak.addLine(to: point(690, 640)); beak.closeSubpath()
    c.addPath(beak); c.setFillColor(color(0xFFB23E)); c.fillPath()

    // Head and body
    let bird = CGMutablePath()
    bird.move(to: point(330, 500))
    bird.addCurve(to: point(476, 690), control1: point(360, 590), control2: point(450, 600))
    bird.addCurve(to: point(598, 794), control1: point(490, 754), control2: point(538, 794))
    bird.addCurve(to: point(716, 676), control1: point(664, 794), control2: point(716, 742))
    bird.addCurve(to: point(510, 412), control1: point(716, 520), control2: point(640, 412))
    bird.addCurve(to: point(330, 500), control1: point(420, 412), control2: point(350, 440))
    bird.closeSubpath()
    c.addPath(bird); c.setFillColor(color(0xFFFFFF)); c.fillPath()

    // Wing
    let wing = CGMutablePath()
    wing.move(to: point(352, 508))
    wing.addCurve(to: point(588, 600), control1: point(430, 600), control2: point(530, 640))
    wing.addCurve(to: point(352, 508), control1: point(590, 470), control2: point(450, 440))
    wing.closeSubpath()
    c.addPath(wing); c.setFillColor(color(0xB9B0E8)); c.fillPath()

    // Eye
    c.setFillColor(color(0x1B1630)); c.fillEllipse(in: CGRect(x: 606, y: 678, width: 44, height: 44))
    c.setFillColor(color(0xFFFFFF)); c.fillEllipse(in: CGRect(x: 628, y: 700, width: 13, height: 13))
    c.restoreGState()
}

let folder = FileManager.default.temporaryDirectory.appending(path: "Perch-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(in: context)
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: folder.appending(path: "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", folder.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
print(tool.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
