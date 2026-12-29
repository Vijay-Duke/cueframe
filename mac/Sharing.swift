import ImageIO
import SwiftUI

// Read decoded pixels instead of forwarding the original file or its metadata.
func share(
    _ url: URL, _ doc: Object, _ dest: URL, selected: Set<Int>, title: String, voice: Bool,
    masks: [Int: [CGRect]] = [:]
) throws {
    guard !dest.exists else { throw HelperError("Choose a new report name.") }
    var images = [String]()
    for frame in doc.rows("keyframes") where selected.contains(frame.int("index")) {
        let file = try url.child(frame.str("file"))
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let raw = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw HelperError("Cannot read selected image.") }
        let pixels = try bitmap(raw.width, raw.height) { ctx in
            drawImage(ctx, raw, CGRect(x: 0, y: 0, width: raw.width, height: raw.height))
            ctx.setFillColor(NSColor.black.cgColor)
            for rect in masks[frame.int("index")] ?? [] {
                let scale = CGAffineTransform(scaleX: CGFloat(raw.width), y: CGFloat(raw.height))
                ctx.fill(rect.applying(scale).integral)
            }
        }
        guard let data = NSBitmapImageRep(cgImage: pixels).representation(using: .png, properties: [:]) else {
            throw HelperError("Cannot encode frame.")
        }
        images.append(data.base64EncodedString())
    }
    let report = try core(
        "report", doc, ["selected": selected.sorted(), "images": images, "title": title, "narration": voice])
    try Data(report.str("text").utf8).write(to: dest, options: .withoutOverwriting)
}

struct MaskEditor: View {
    @ObservedObject var s: Studio
    @State var draft: CGRect?
    var frameNumber: Int { s.current.int("index") }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Cover details in frame \(frameNumber)").font(.title2.bold())
                Spacer()
                Button("Undo") { _ = s.masks[frameNumber]?.popLast() }.disabled(
                    s.masks[frameNumber, default: []].isEmpty)
                Button("Done") { s.masking = false }.keyboardShortcut(.defaultAction)
            }
            Text(
                "Drag a box over sensitive pixels. Covers apply only to this frame in the HTML report. Review the captions and other frames separately."
            ).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
            Picture(url: s.image(s.current)).overlay {
                GeometryReader { geo in
                    let size = geo.size
                    let rects = (s.masks[frameNumber] ?? []) + (draft.map { [$0] } ?? [])
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(rects.indices, id: \.self) { i in
                            let rect = rects[i]
                            Color.black.frame(width: rect.width * size.width, height: rect.height * size.height)
                                .offset(x: rect.minX * size.width, y: rect.minY * size.height)
                        }
                    }.contentShape(Rectangle()).gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { v in
                                let a = v.startLocation
                                let b = v.location
                                draft = CGRect(
                                    x: a.x / size.width, y: a.y / size.height, width: (b.x - a.x) / size.width,
                                    height: (b.y - a.y) / size.height
                                )
                                .standardized.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                            }.onEnded { _ in
                                if let draft, !draft.isEmpty { s.masks[frameNumber, default: []].append(draft) }
                                draft = nil
                            })
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(24).frame(width: 860, height: 640).preferredColorScheme(.dark)
    }
}

extension Studio {
    func saveReport() {
        guard let url else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "Cueframe-\(nowMs()).html"
        panel.message =
            "Includes \(selected.count) selected frames with covers, actions, title and \(narration ? "narration text" : "no narration"). No audio, movie or bundle links."
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        let data = doc
        let keep = selected
        let name = title
        let voice = narration
        let boxes = masks
        work("Building offline report…") {
            try await Task.detached {
                try share(url, data, dest, selected: keep, title: name, voice: voice, masks: boxes)
            }.value
            NSWorkspace.shared.activateFileViewerSelecting([dest])
            return nil
        }
    }
}
