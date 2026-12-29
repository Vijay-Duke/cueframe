import AVFoundation
import AppKit
import ImageIO

func bitmap(_ width: Int, _ height: Int, _ draw: (CGContext) throws -> Void) throws -> CGImage {
    guard width > 0, height > 0, width <= 16384, height <= 16384, width * height <= 80_000_000,
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw HelperError("Cannot allocate bitmap.") }
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    try draw(ctx)
    guard let image = ctx.makeImage() else { throw HelperError("Cannot render frame.") }
    return image
}
func drawImage(_ ctx: CGContext, _ image: CGImage, _ rect: CGRect) {
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
    ctx.restoreGState()
}
func writePNG(_ image: CGImage, _ url: URL) throws {
    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw HelperError("PNG encoding failed.")
    }
    try data.write(to: url, options: .atomic)
}
func label(
    _ text: String, _ x: Double, _ y: Double, _ size: Double, _ color: NSColor = .white,
    _ weight: NSFont.Weight = .semibold
) {
    (text as NSString).draw(
        at: NSPoint(x: x, y: y),
        withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}
func rounded(_ ctx: CGContext, _ rect: CGRect, _ r: Double, _ color: NSColor) {
    ctx.setFillColor(color.cgColor)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
}
let inkRed = NSColor(srgbRed: 0.98, green: 0.23, blue: 0.18, alpha: 1)
func paint(_ ctx: CGContext, _ strokes: [Object], _ events: [Object], _ w: Double, _ h: Double) {
    let k = max(0.7, w / 1200)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for e in events {
        if e.str("kind") == "drag" {
            ctx.setStrokeColor(inkRed.withAlphaComponent(0.7).cgColor)
            ctx.setLineWidth(6 * k)
            ctx.move(to: CGPoint(x: e.num("x0") * w, y: e.num("y0") * h))
            ctx.addLine(to: CGPoint(x: e.num("x1") * w, y: e.num("y1") * h))
            ctx.strokePath()
        }
        guard ["click", "drag"].contains(e.str("kind")) else { continue }
        let suffix = e.str("kind") == "drag" ? "1" : ""
        let rect = CGRect(
            x: e.num("x" + suffix) * w - 14 * k, y: e.num("y" + suffix) * h - 14 * k, width: 28 * k,
            height: 28 * k)
        ctx.setFillColor(inkRed.withAlphaComponent(0.22).cgColor)
        ctx.fillEllipse(in: rect)
        ctx.setStrokeColor(inkRed.cgColor)
        ctx.setLineWidth(2 * k)
        ctx.strokeEllipse(in: rect)
    }
    for s in strokes {
        guard let pts = s["pts"] as? [Int], pts.count >= 3 else { continue }
        let x = Double(pts[0]) * w / 10000
        let y = Double(pts[1]) * h / 10000
        if s.int("pin") > 0 {
            let rect = CGRect(x: x - 16 * k, y: y - 16 * k, width: 32 * k, height: 32 * k)
            ctx.setFillColor(inkRed.cgColor)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2 * k)
            ctx.strokeEllipse(in: rect)
            let n = String(s.int("pin"))
            label(n, x - 5 * k * Double(n.count), y - 11 * k, 17 * k)
        } else {
            ctx.setStrokeColor(inkRed.cgColor)
            ctx.setLineWidth(5 * k)
            ctx.move(to: CGPoint(x: x, y: y))
            for i in stride(from: 3, to: pts.count - 1, by: 3) {
                ctx.addLine(to: CGPoint(x: Double(pts[i]) * w / 10000, y: Double(pts[i + 1]) * h / 10000))
            }
            ctx.strokePath()
        }
    }
}
func sheet(_ images: [CGImage], _ file: URL) throws {
    try writePNG(contactSheet(images), file)
}

func contactSheet(_ images: [CGImage], numbers: [Int] = []) throws -> CGImage {
    guard !images.isEmpty else { throw HelperError("No frames available.") }
    let cols = images.count == 1 ? 1 : images.count <= 4 ? 2 : images.count <= 12 ? 3 : 5
    let rows = (images.count + cols - 1) / cols
    let cell = min(720, 2400 / cols)
    let row = min(580, 9000 / rows)
    let image = try bitmap(cell * cols, row * rows) { ctx in
        ctx.setFillColor(NSColor(white: 0.10, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: cell * cols, height: row * rows))
        for (i, frame) in images.enumerated() {
            let scale = min(Double(cell - 12) / Double(frame.width), Double(row - 12) / Double(frame.height))
            let w = Double(frame.width) * scale
            let h = Double(frame.height) * scale
            let x = Double(i % cols * cell) + (Double(cell) - w) / 2
            let y = Double(i / cols * row) + (Double(row) - h) / 2
            drawImage(ctx, frame, CGRect(x: x, y: y, width: w, height: h))
            rounded(ctx, CGRect(x: x + 7, y: y + 7, width: 40, height: 30), 9, .black.withAlphaComponent(0.85))
            label(String(format: "%02d", numbers.indices.contains(i) ? numbers[i] : i + 1), x + 16, y + 12, 16)
        }
    }
    return image
}

final class Decoder {
    let generator: AVAssetImageGenerator
    let offset: Int
    let duration: Int
    init(_ root: URL, _ doc: Object, edge: Int = 2560) throws {
        let file = try root.child(doc.str("video"))
        guard file.exists else { throw HelperError("Original movie unavailable. Saved keyframes still work.") }
        generator = AVAssetImageGenerator(asset: AVURLAsset(url: file))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: edge, height: edge)
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = .zero
        offset = doc.int("videoOffsetMs")
        duration = max(0, doc.int("durationMs") - offset)
    }
    func frame(_ t: Int) throws -> CGImage {
        let time = CMTime(value: Int64(max(0, min(t - offset, duration - 1))), timescale: 1000)
        return try generator.copyCGImage(at: time, actualTime: nil)
    }
}

func sceneChanges(_ root: URL, _ doc: Object) throws -> [Int] {
    let decoder = try Decoder(root, doc, edge: 64)
    var last = [UInt8]()
    var scenes = [Int]()
    let step = max(450, decoder.duration / 240)
    for t in stride(from: 0, to: decoder.duration, by: step) {
        guard let image = try? decoder.frame(t), let ref = image.dataProvider?.data else { continue }
        let bytes = ref as Data
        let pixels = Array(bytes)
        if pixels.count == last.count && !pixels.isEmpty {
            var delta = 0
            for i in pixels.indices { delta += abs(Int(pixels[i]) - Int(last[i])) }
            if delta / pixels.count > 5 { scenes.append(t) }
        }
        last = pixels
    }
    return scenes
}

func annotated(_ decoder: Decoder, _ doc: Object, _ t: Int, frame: String? = nil) throws -> CGImage {
    let source = try decoder.frame(t)
    let ids = Set(
        doc.rows("marks").filter { $0.str("frame") == frame }.flatMap { $0["strokes"] as? [Int] ?? [] })
    let strokes = doc.rows("strokes").enumerated().filter { i, s in
        ids.contains(i)
            || ((frame == nil || s["laser"] as? Bool == true) && t >= s.int("t0")
                && t <= s.int("t1") + (s["laser"] as? Bool == true ? 420 : 1300))
    }.map(\.element)
    let events = doc.rows("events").filter { abs(max($0.int("t"), $0.int("t1")) - t) <= 500 }
    if strokes.isEmpty && events.isEmpty { return source }
    return try bitmap(source.width, source.height) { ctx in
        drawImage(ctx, source, CGRect(x: 0, y: 0, width: source.width, height: source.height))
        paint(ctx, strokes, events, Double(source.width), Double(source.height))
    }
}

func finish(_ url: URL, _ input: Object, options: Object = [:]) throws -> Object {
    var doc = input
    try url.file("unfinished.json").write(doc)
    let decoder = try Decoder(url, doc)
    if doc["scenes"] == nil { doc["scenes"] = try sceneChanges(url, doc) }
    let plan = try core("build", doc, options)
    doc["marks"] = plan.rows("marks")
    doc["keyframes"] = plan.rows("keyframes")
    var images = [CGImage]()
    var originals = [CGImage]()
    let display = doc.obj("target").str("mode") == "display"
    try fm.createDirectory(at: url.file("frames"), withIntermediateDirectories: true)
    if display { try fm.createDirectory(at: url.file("frames-full"), withIntermediateDirectories: true) }
    for f in plan.rows("keyframes") {
        var image = try annotated(decoder, doc, f.int("t"), frame: f.str("file"))
        let dest = try url.child(f.str("file"))
        if display, let b = f["crop"] as? [Double], b.count == 4 {
            originals.append(image)
            try writePNG(image, url.file("frames-full").file(dest.lastPathComponent))
            let w = Double(image.width)
            let h = Double(image.height)
            let rect = CGRect(x: b[0] * w, y: b[1] * h, width: (b[2] - b[0]) * w, height: (b[3] - b[1]) * h)
            image = image.cropping(to: rect.integral) ?? image
        }
        images.append(image)
        try writePNG(image, dest)
    }
    if display {
        try sheet(originals, url.file("contact-sheet-full.png"))
        let source = doc.obj("target").obj("frame")
        let crops = plan.rows("keyframes").compactMap { f -> Object? in
            guard let b = f["crop"] as? [Double], b.count == 4 else { return nil }
            let w = source.num("width")
            let h = source.num("height")
            return [
                "index": f.int("index"), "x": b[0] * w, "y": b[1] * h, "width": (b[2] - b[0]) * w,
                "height": (b[3] - b[1]) * h,
                "kind": b == [0, 0, 1, 1] ? "full" : "activity",
                "reason": "Cueframe activity and window bounds",
            ]
        }
        doc["autocrop"] =
            [
                "label": "Activity", "fullFrames": "frames-full", "fullContactSheet": "contact-sheet-full.png",
                "crops": crops,
            ] as Object
    }
    try sheet(images, url.file("contact-sheet.png"))
    try agentText(doc, url).write(to: url.file("summary.md"), atomically: true, encoding: .utf8)
    try url.file("scrawl.json").write(doc)
    try? fm.removeItem(at: url.file("unfinished.json"))
    return doc
}
