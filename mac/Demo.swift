import AVFoundation
import AppKit

func rgb(_ hex: Int) -> NSColor {
    NSColor(
        srgbRed: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255,
        alpha: 1)
}

// Same synthetic video for the permission-free tour and end-to-end tests.
func board(_ t: Int) throws -> CGImage {
    try bitmap(1280, 800) { ctx in
        let ink = rgb(0x252640)
        let sub = rgb(0x72758a)
        let purple = rgb(0x6354de)
        let open = t >= 1700 && t < 7300
        let sent = t >= 4400 && open
        rounded(ctx, CGRect(x: 0, y: 0, width: 1280, height: 800), 0, rgb(0xf1f2f8))
        rounded(ctx, CGRect(x: 0, y: 0, width: 1280, height: 82), 0, .white)
        rounded(ctx, CGRect(x: 48, y: 22, width: 38, height: 38), 12, purple)
        label("N", 57, 25, 24)
        label("Northstar", 100, 24, 26, ink, .bold)
        label("Workspace     /     Mobile team", 302, 30, 18, sub)
        label("Sprint board", 55, 136, 42, ink, .bold)
        label("Launch week   ·   6 tasks", 57, 194, 21, sub, .regular)
        rounded(ctx, CGRect(x: 1034, y: 150, width: 184, height: 54), 14, purple)
        label("+   New task", 1068, 163, 21)
        let titles = ["Backlog", "In progress", "Complete"]
        let cards = [
            ["Draft release notes", "Update icons"], ["Invite teammates", "Test notifications"],
            ["Build sign-in", "Fix tab order"],
        ]
        let colors = [0x7363e8, 0xf5a635, 0x1ab38c]
        for i in 0..<3 {
            let x = Double(56 + 398 * i)
            rounded(ctx, CGRect(x: x, y: 285, width: 14, height: 14), 7, rgb(colors[i]))
            label(titles[i], x + 26, 277, 23, ink)
            for j in 0..<2 {
                let y = Double(330 + 204 * j)
                rounded(ctx, CGRect(x: x, y: y, width: 366, height: 181), 19, .white)
                label("MOB-\(124+i*6+j)", x + 24, y + 22, 16, sub)
                label(cards[i][j], x + 24, y + 58, 24, ink)
                rounded(ctx, CGRect(x: x + 24, y: y + 117, width: 32, height: 32), 16, rgb(colors[(i + j) % 3]))
                label(["A", "B", "C"][i], x + 34, y + 124, 14)
                label(["Avery", "Bea", "Cam"][i], x + 68, y + 122, 18, sub)
            }
        }
        if open {
            rounded(ctx, CGRect(x: 0, y: 0, width: 1280, height: 800), 0, ink.withAlphaComponent(0.36))
            rounded(ctx, CGRect(x: 280, y: 174, width: 720, height: 450), 26, .white)
            label("Invite teammates", 330, 221, 34, ink, .bold)
            label("Add a collaborator to the Mobile team.", 330, 280, 22, sub, .regular)
            rounded(ctx, CGRect(x: 330, y: 344, width: 620, height: 72), 12, rgb(0xf0effa))
            label("alex@example.com", 352, 364, 24, ink, .regular)
            if sent { label("Invitation sent", 334, 444, 22, rgb(0x147d65)) }
            rounded(ctx, CGRect(x: 730, y: 510, width: 220, height: 64), 14, purple)
            label("Send invite", 775, 527, 24)
            label("Cancel", 598, 528, 22, sub)
        }
    }
}

func demo(_ root: URL) async throws -> Object {
    let writer = try AVAssetWriter(outputURL: root.file("recording.mp4"), fileType: .mp4)
    let input = AVAssetWriterInput(
        mediaType: .video,
        outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 800,
            AVVideoCompressionPropertiesKey: [AVVideoAllowFrameReorderingKey: false],
        ])
    let buffers = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1280, kCVPixelBufferHeightKey as String: 800,
        ])
    writer.add(input)
    guard writer.startWriting() else { throw HelperError("Cannot start the demo encoder.") }
    writer.startSession(atSourceTime: .zero)
    let context = CIContext()
    for tick in [0, 17, 44, 73, 88, 89] {
        var pixel: CVPixelBuffer?
        guard let pool = buffers.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixel) == 0,
            let pixel
        else {
            throw HelperError("Cannot allocate video buffer.")
        }
        context.render(CIImage(cgImage: try board(tick * 100)), to: pixel)
        while !input.isReadyForMoreMediaData && writer.status == .writing {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard buffers.append(pixel, withPresentationTime: CMTime(value: Int64(tick), timescale: 10)) else {
            throw HelperError("Cannot encode demo.")
        }
    }
    writer.endSession(atSourceTime: CMTime(value: 9, timescale: 1))
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else { throw HelperError("Cannot save demo.") }
    var doc = base(root, "window", "Northstar", 1280, 800, 9000)
    doc["note"] = "Invite button stays active after sending"
    doc["events"] =
        [
            ["kind": "click", "t": 1590, "x": 0.46, "y": 0.51, "label": "Invite teammates"],
            ["kind": "click", "t": 4260, "x": 0.66, "y": 0.68, "label": "Send invite"],
            ["kind": "click", "t": 7240, "x": 0.50, "y": 0.68, "label": "Cancel"],
        ] as [Object]
    var pts = [Int]()
    for i in 0...48 {
        let a = Double(i) * Double.pi / 24
        pts += [6560 + Int(1120 * cos(a)), 6775 + Int(650 * sin(a)), i * 15]
    }
    doc["strokes"] =
        [
            [
                "t0": 4750, "t1": 4750, "pin": 1, "fw": 1280, "fh": 800, "pts": [4120, 5700, 0],
                "on": "Invitation sent",
            ],
            ["t0": 5540, "t1": 6260, "fw": 1280, "fh": 800, "pts": pts, "on": "Send invite"],
        ] as [Object]
    let segments: [Object] = [
        ["t0": 100, "t1": 1050, "text": "Start on the sprint board."],
        ["t0": 1500, "t1": 2850, "text": "Open Invite teammates."],
        ["t0": 4200, "t1": 5020, "text": "After I send, I see the confirmation."],
        ["t0": 5500, "t1": 6750, "text": "But this button is still active. I can send twice."],
        ["t0": 7360, "t1": 8190, "text": "It should close after success."],
    ]
    doc["transcript"] =
        [
            "source": "example", "text": segments.map { $0.str("text") }.joined(separator: " "),
            "segments": segments,
        ] as Object
    return try finish(root, doc)
}
