// Draws the Aurora Play app icon (1024x1024 PNG). Usage: swift make-icon.swift out.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Rounded square (macOS icon grid: 824pt body inside 1024 canvas)
let inset: CGFloat = 100
let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let path = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(path)
ctx.setFillColor(NSColor.black.cgColor)
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(path)
ctx.clip()
let space = CGColorSpaceCreateDeviceRGB()
let bg = CGGradient(colorsSpace: space, colors: [
    NSColor(red: 0.04, green: 0.05, blue: 0.16, alpha: 1).cgColor,
    NSColor(red: 0.10, green: 0.07, blue: 0.30, alpha: 1).cgColor,
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: inset), end: CGPoint(x: 0, y: size - inset), options: [])

// Aurora ribbons
func ribbon(_ color: NSColor, _ y: CGFloat, _ amp: CGFloat, _ width: CGFloat) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: inset - 40, y: y))
    p.addCurve(to: CGPoint(x: size - inset + 40, y: y + 60),
               control1: CGPoint(x: size * 0.35, y: y + amp), control2: CGPoint(x: size * 0.65, y: y - amp))
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 60, color: color.cgColor)
    ctx.setStrokeColor(color.withAlphaComponent(0.85).cgColor)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.addPath(p)
    ctx.strokePath()
    ctx.restoreGState()
}
ribbon(NSColor(red: 0.30, green: 0.95, blue: 0.70, alpha: 1), 640, 220, 70)
ribbon(NSColor(red: 0.35, green: 0.75, blue: 1.00, alpha: 1), 560, -180, 46)
ribbon(NSColor(red: 0.70, green: 0.45, blue: 1.00, alpha: 1), 470, 160, 34)
ctx.restoreGState()

// Play triangle
let tri = CGMutablePath()
tri.move(to: CGPoint(x: 410, y: 330))
tri.addLine(to: CGPoint(x: 410, y: 694))
tri.addLine(to: CGPoint(x: 720, y: 512))
tri.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 24, color: NSColor.black.withAlphaComponent(0.5).cgColor)
ctx.addPath(tri)
ctx.setFillColor(NSColor.white.cgColor)
ctx.fillPath()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
