// Draws App Sales Overview's icon: a glass cloche over three rising bars (your numbers under glass), the mark of
// asc-peek (docs/asc-peek.svg there), in silver on black. 1024 px PNG.
// Usage: swift scripts/make-icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

// Top-left origin.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

// Ground: black, lifted a little towards the top.
let ground = CGGradient(colorsSpace: space, colors: [color(0x1b1b1e), color(0x000000)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(ground, startCenter: CGPoint(x: 512, y: 358), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 358), endRadius: 820, options: [.drawsAfterEndLocation])

// The SVG's 120-unit box, scaled so the mark fills about three quarters of the icon, centred.
let scale: CGFloat = 1024 / 120 * 0.78
ctx.translateBy(x: 512 - 60 * scale, y: 512 - 60 * scale)
ctx.scaleBy(x: scale, y: scale)

let metal = CGGradient(colorsSpace: space, colors: [color(0xf4f4f6), color(0x9a9aa0)] as CFArray, locations: [0, 1])!

/// Fills the path's outline (or the path itself) with the silver gradient, light at the top.
func silver(_ path: CGPath, width: CGFloat? = nil, alpha: CGFloat = 1) {
    ctx.saveGState()
    ctx.addPath(path)
    if let width {
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
    }
    ctx.clip()
    ctx.setAlpha(alpha)
    ctx.drawLinearGradient(metal, start: CGPoint(x: 0, y: 20), end: CGPoint(x: 0, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

// The cloche: M20 92 C20 50 38 24 60 24 C82 24 100 50 100 92 Z
let dome = CGMutablePath()
dome.move(to: CGPoint(x: 20, y: 92))
dome.addCurve(to: CGPoint(x: 60, y: 24), control1: CGPoint(x: 20, y: 50), control2: CGPoint(x: 38, y: 24))
dome.addCurve(to: CGPoint(x: 100, y: 92), control1: CGPoint(x: 82, y: 24), control2: CGPoint(x: 100, y: 50))
dome.closeSubpath()
// A faint glass tint inside, so the dome reads as glass, not as a line.
ctx.saveGState()
ctx.addPath(dome)
ctx.setFillColor(color(0xffffff, 0.05))
ctx.fillPath()
ctx.restoreGState()
// Only the arc is drawn; the plate closes it.
let arc = CGMutablePath()
arc.move(to: CGPoint(x: 20, y: 94))
arc.addCurve(to: CGPoint(x: 60, y: 24), control1: CGPoint(x: 20, y: 50), control2: CGPoint(x: 38, y: 24))
arc.addCurve(to: CGPoint(x: 100, y: 94), control1: CGPoint(x: 82, y: 24), control2: CGPoint(x: 100, y: 50))
silver(arc, width: 4)

// The plate: M8 96 H112
let plate = CGMutablePath()
plate.move(to: CGPoint(x: 8, y: 96))
plate.addLine(to: CGPoint(x: 112, y: 96))
silver(plate, width: 4)

// The highlight: M33 54 C35 43 41 35 48 31
let highlight = CGMutablePath()
highlight.move(to: CGPoint(x: 33, y: 54))
highlight.addCurve(to: CGPoint(x: 48, y: 31), control1: CGPoint(x: 35, y: 43), control2: CGPoint(x: 41, y: 35))
silver(highlight, width: 3)

// The glass's faint edges.
let edges = CGMutablePath()
edges.move(to: CGPoint(x: 43, y: 29))
edges.addCurve(to: CGPoint(x: 35, y: 92), control1: CGPoint(x: 35, y: 50), control2: CGPoint(x: 33, y: 72))
edges.move(to: CGPoint(x: 77, y: 29))
edges.addCurve(to: CGPoint(x: 85, y: 92), control1: CGPoint(x: 85, y: 50), control2: CGPoint(x: 87, y: 72))
silver(edges, width: 2, alpha: 0.35)

// The bars.
for (x, y, height) in [(44.0, 66.0, 16.0), (56.0, 56.0, 26.0), (68.0, 46.0, 36.0)] {
    silver(CGPath(roundedRect: CGRect(x: x, y: y, width: 8, height: height), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
}

let destination = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
CGImageDestinationFinalize(destination)
