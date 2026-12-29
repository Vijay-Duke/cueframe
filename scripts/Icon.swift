import AppKit

// Vector version of the in-app viewfinder mark.
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let edge = size * scale
        let ctx = CGContext(
            data: nil, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let factor = CGFloat(edge) / 1024
        ctx.scaleBy(x: factor, y: factor)
        let path = CGPath(
            roundedRect: CGRect(x: 96, y: 96, width: 832, height: 832), cornerWidth: 187, cornerHeight: 187,
            transform: nil)
        ctx.addPath(path)
        ctx.setShadow(
            offset: CGSize(width: 0, height: -12 * factor), blur: 24 * factor,
            color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(srgbRed: 0.68, green: 1, blue: 0.89, alpha: 1).cgColor,
                NSColor(srgbRed: 0.21, green: 0.82, blue: 0.74, alpha: 1).cgColor,
            ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(
            gradient, start: CGPoint(x: 220, y: 928), end: CGPoint(x: 800, y: 96), options: [])
        ctx.translateBy(x: 512, y: 512)
        let ink = NSColor(srgbRed: 0.08, green: 0.10, blue: 0.13, alpha: 1).cgColor
        ctx.setStrokeColor(ink)
        ctx.setFillColor(ink)
        ctx.setLineWidth(66)
        ctx.setLineCap(.round)
        for _ in 0..<4 {
            ctx.move(to: CGPoint(x: -252, y: 107))
            ctx.addLine(to: CGPoint(x: -252, y: 165))
            ctx.addQuadCurve(to: CGPoint(x: -165, y: 252), control: CGPoint(x: -252, y: 252))
            ctx.addLine(to: CGPoint(x: -107, y: 252))
            ctx.strokePath()
            ctx.rotate(by: .pi / 2)
        }
        ctx.move(to: CGPoint(x: -61, y: 113))
        ctx.addLine(to: CGPoint(x: 121, y: 12))
        ctx.addQuadCurve(to: CGPoint(x: 121, y: -12), control: CGPoint(x: 141, y: 0))
        ctx.addLine(to: CGPoint(x: -61, y: -113))
        ctx.addQuadCurve(to: CGPoint(x: -92, y: -94), control: CGPoint(x: -92, y: -130))
        ctx.addLine(to: CGPoint(x: -92, y: 94))
        ctx.addQuadCurve(to: CGPoint(x: -61, y: 113), control: CGPoint(x: -92, y: 130))
        ctx.fillPath()
        let file = "build/Cueframe.iconset/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: file))
    }
}
