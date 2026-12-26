import CoreGraphics
import Foundation
import ImageIO

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func draw(_ size: Int) throws -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                 bytesPerRow: 0, space: space,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    canvas.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let square = CGRect(x: 87, y: 87, width: 850, height: 850)
    let outline = CGPath(roundedRect: square, cornerWidth: 188, cornerHeight: 188, transform: nil)
    canvas.saveGState()
    canvas.addPath(outline)
    canvas.clip()
    let colors = [
        CGColor(red: 0.13, green: 0.36, blue: 0.36, alpha: 1),
        CGColor(red: 0.05, green: 0.20, blue: 0.23, alpha: 1)
    ]
    if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]) {
        canvas.drawLinearGradient(gradient, start: CGPoint(x: 150, y: 960), end: CGPoint(x: 800, y: 110), options: [])
    }
    canvas.restoreGState()
    canvas.setStrokeColor(red: 0.93, green: 0.96, blue: 0.87, alpha: 1)
    canvas.setLineWidth(46)
    canvas.setLineCap(.round)
    let center = CGPoint(x: 474, y: 536)
    canvas.strokeEllipse(in: CGRect(x: center.x - 216, y: center.y - 216, width: 432, height: 432))
    canvas.strokeEllipse(in: CGRect(x: center.x - 57, y: center.y - 57, width: 114, height: 114))
    canvas.setStrokeColor(red: 0.97, green: 0.70, blue: 0.40, alpha: 1)
    canvas.setLineWidth(43)
    canvas.addArc(center: center, radius: 140, startAngle: 0, endAngle: .pi * 1.57, clockwise: false)
    canvas.addQuadCurve(to: CGPoint(x: 775, y: 287), control: CGPoint(x: 650, y: 391))
    canvas.strokePath()
    guard let image = canvas.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    return image
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let url = output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, try draw(points * scale), nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
