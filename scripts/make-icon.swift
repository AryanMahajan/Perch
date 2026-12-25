// Draws Resources/AppIcon.icns and Resources/MenuBarIcon.pdf. Run from the project folder after changing it: swift scripts/make-icon.swift
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// Drawn on a 1024 grid with the origin at the bottom left. The body is 824 wide, as Apple's template asks.
func draw(in c: CGContext) {
    let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.addPath(body); c.setFillColor(color(0x000000)); c.fillPath()
    drawBird(in: c, color: color(0xFFFFFF), lineWidth: 36)
}

/// A bird in flight, as one line.
func drawBird(in c: CGContext, color: CGColor, lineWidth: CGFloat) {
    let bird = CGMutablePath()
    bird.move(to: point(788, 604))                                                                    // beak
    bird.addLine(to: point(722, 640))
    bird.addCurve(to: point(574, 588), control1: point(690, 706), control2: point(590, 690))          // head
    bird.addCurve(to: point(440, 790), control1: point(566, 670), control2: point(520, 744))          // near wing
    bird.addCurve(to: point(398, 652), control1: point(412, 750), control2: point(398, 704))
    bird.addCurve(to: point(272, 690), control1: point(364, 678), control2: point(320, 692))          // far wing
    bird.addCurve(to: point(404, 462), control1: point(276, 590), control2: point(326, 506))
    bird.addLine(to: point(262, 372))                                                                 // tail
    bird.addCurve(to: point(476, 330), control1: point(326, 326), control2: point(404, 330))
    bird.addCurve(to: point(730, 566), control1: point(630, 330), control2: point(726, 430))          // belly
    bird.closeSubpath()
    c.translateBy(x: -13, y: -42)
    c.addPath(bird)
    c.setStrokeColor(color); c.setLineWidth(lineWidth); c.setLineCap(.round); c.setLineJoin(.round)
    c.strokePath()
}

// The menu bar icon is just the bird, with a heavier line because it's so small.
var page = CGRect(x: 0, y: 0, width: 600, height: 600)
let pdf = CGContext(URL(fileURLWithPath: "Resources/MenuBarIcon.pdf") as CFURL, mediaBox: &page, nil)!
pdf.beginPDFPage(nil)
pdf.translateBy(x: -212, y: -212)
drawBird(in: pdf, color: color(0x000000), lineWidth: 46)
pdf.endPDFPage()
pdf.closePDF()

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
