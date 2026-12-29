import AVFoundation
import AppKit
import Speech

func process(_ executable: URL, _ args: [String]) throws -> Data {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = executable
    p.arguments = args
    p.standardOutput = pipe
    try p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    if p.terminationStatus != 0 {
        throw HelperError("\(executable.lastPathComponent) exited with \(p.terminationStatus).")
    }
    return data
}

func transcribe(_ url: URL, _ input: Object, command: String? = nil, hex: Bool = false) async throws -> Object {
    var doc = input
    let wav = try url.child("audio.wav")
    if !wav.exists {
        let movie = try url.child(doc.str("video"))
        guard try await Media.probe(movie).int("audioTracks") > 0 else { return doc }
        _ = try await Media.exportAudio(movie: movie, wav: wav)
    }
    doc["audio"] = "audio.wav"
    var result: Object
    if hex {
        result = try await Hex.connect().transcribe(wav, duration: doc.int("durationMs"))
    } else if let command {
        guard command.hasPrefix("/"),
            let response = try JSONSerialization.jsonObject(
                with: process(URL(fileURLWithPath: command), [wav.path])) as? Object
        else {
            throw HelperError("Pass an absolute executable path returning transcript JSON.")
        }
        result = response
        result["source"] = "command"
    } else {
        if !SpeechModel.analyzer && SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            _ = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
        }
        result = try await Transcriber.transcribe(wav, preferred: prefs.string(forKey: "locale"))
        result["source"] = "apple"
    }
    if let reason = result["missing"] as? String {
        result["missing"] = ["reason": reason, "retry": true] as Object
    }
    if result["segments"] == nil { result["segments"] = [] }
    if result["text"] == nil {
        result["text"] = result.rows("segments").map { $0.str("text") }.joined(separator: " ")
    }
    doc["transcript"] = result
    return doc
}

func attachAudio(_ url: URL, _ doc: Object) async -> Object {
    do {
        if prefs.bool(forKey: "hex") {
            if let result = try? await transcribe(url, doc, hex: true) { return result }
            return try await transcribe(url, doc)
        }
        return try await transcribe(
            url, doc, command: prefs.string(forKey: "command").flatMap { $0.isEmpty ? nil : $0 })
    } catch {
        var copy = doc
        copy["transcript"] =
            [
                "text": "", "source": "none", "segments": [],
                "missing": ["reason": error.localizedDescription, "retry": true] as Object,
            ] as Object
        if url.file("audio.wav").exists { copy["audio"] = "audio.wav" }
        return copy
    }
}

func importMovie(_ movie: URL, _ json: URL?, _ out: URL, voice: Bool = true, mirror: Bool = false) async throws
    -> Object
{
    let info = try await Media.probe(movie)
    let w = info.int("width")
    let h = info.int("height")
    let duration = info.int("durationMs")
    guard w > 0, h > 0, duration > 0, duration <= 86_400_000 else {
        throw HelperError("Select a playable video up to 24 hours long.")
    }
    let dest = movie.pathExtension.lowercased() == "mov" ? "recording.mov" : "recording.mp4"
    if movie.standardizedFileURL != out.file(dest).standardizedFileURL {
        try fm.copyItem(at: movie, to: out.file(dest))
    }
    var doc = base(out, "window", movie.deletingPathExtension().lastPathComponent, w, h, duration)
    doc["video"] = dest
    if json != nil || mirror {
        var log = try json?.read() ?? [:]
        let screen = log.obj("screen")
        log["width"] = screen.int("width") > 0 ? screen.int("width") : w
        log["height"] = screen.int("height") > 0 ? screen.int("height") : h
        let result = try core("phone", doc, ["timeline": log])
        doc = base(out, "device", log["app"] as? String ?? "iPhone", w, h, duration)
        doc["video"] = dest
        doc["events"] = result.rows("events").map { e in
            var event = e
            if e.str("kind") != "app_event" { event["button"] = "touch" }
            return event
        }
        doc["strokes"] = result.rows("strokes").map { s in
            var stroke = s
            stroke["fw"] = w
            stroke["fh"] = h
            stroke.removeValue(forKey: "pin")
            return stroke
        }
        doc["flags"] = result["times"]
        doc["source"] = "iphone"
        doc["device"] =
            [
                "width": w, "height": h, "name": log["device"] as? String ?? "iPhone",
                "capture": mirror ? "mirror" : "scrawlkit",
            ] as Object
        doc["context"] = log.obj("context").mapValues { String(describing: $0) }
        doc["contextChanges"] = log.rows("contextChanges").map { row -> Object in
            var item: Object = ["t": timeMS(row), "key": row.str("key")]
            if let val = row["value"], !(val is NSNull) { item["value"] = String(describing: val) }
            return item
        }
        let screens = log.rows("screens").sorted { $0.num("t") < $1.num("t") }
        doc["screens"] = screens.enumerated().compactMap { i, s -> Object? in
            if s.str("name").isEmpty { return nil }
            return [
                "name": s.str("name"), "t0": timeMS(s),
                "t1": i + 1 < screens.count ? timeMS(screens[i + 1]) : duration,
            ]
        }
    }
    try out.file("unfinished.json").write(doc)
    if voice && info.int("audioTracks") > 0 { doc = await attachAudio(out, doc) }
    return try finish(out, doc)
}
private func timeMS(_ row: Object) -> Int { Int(min(86400, max(0, row.num("t"))) * 1000) }

func exportInk(_ doc: Object, _ args: [String], _ w: Double, _ h: Double) -> Object {
    let offset = doc.int("videoOffsetMs")
    var lines = [Object]()
    var pins = [Object]()
    var rings = [Object]()
    var trails = [Object]()
    var lasers = [Object]()
    for stroke in doc.rows("strokes") where !args.contains("--no-ink") {
        guard let pts = stroke["pts"] as? [Int], pts.count >= 3, pts.count % 3 == 0 else { continue }
        let start = stroke.int("t0") - offset
        let end = stroke.int("t1") - offset + 1000
        func pos(_ i: Int) -> Double { Double(pts[i]) / 10000 }
        if stroke.int("pin") > 0 {
            pins.append([
                "t": start, "x": pos(0), "y": pos(1), "n": stroke.int("pin"), "fadeAt": end, "fadeMs": 300,
            ])
        } else if stroke["laser"] as? Bool == true {
            var frames = [Object]()
            for i in stride(from: 0, to: pts.count, by: 3) {
                var path = [Double]()
                for j in stride(from: max(0, i - 90), through: i, by: 3) {
                    let alpha = max(0, 1 - Double(pts[i + 2] - pts[j + 2]) / 420)
                    path += [pos(j), pos(j + 1), alpha]
                }
                frames.append(["t": start + pts[i + 2], "pts": path])
            }
            lasers.append(["frames": frames])
        } else {
            for i in stride(from: 3, to: pts.count, by: 3) {
                let x = pos(i - 3)
                let y = pos(i - 2)
                let u = pos(i)
                let v = pos(i + 1)
                let angle = atan2((v - y) * h, (u - x) * w)
                let dx = 2.5 * sin(angle) / w
                let dy = 2.5 * cos(angle) / h
                let polygon = [x - dx, y + dy, x + dx, y - dy, u + dx, v - dy, u - dx, v + dy]
                let snap: Object = ["t": start + pts[i + 2], "poly": polygon]
                lines.append(["snaps": [snap], "fadeAt": end, "fadeMs": 300])
            }
        }
    }
    for e in doc.rows("events") where !args.contains("--no-clicks") {
        if e.str("kind") == "click" {
            rings.append(["t": e.int("t") - offset, "x": e.num("x"), "y": e.num("y")])
        }
        if e.str("kind") == "drag" {
            trails.append([
                "t": e.int("t") - offset, "t1": e.int("t1") - offset,
                "pts": [e.num("x0"), e.num("y0"), e.num("x1"), e.num("y1")],
            ])
        }
    }
    return [
        "k": 1.0, "pinScale": 1.0, "strokes": lines, "pins": pins, "lasers": lasers, "ripples": rings,
        "trails": trails,
    ]
}

func exportMovie(_ root: URL, _ doc: Object, _ out: URL, _ args: [String]) async throws {
    guard !out.exists else { throw HelperError("Choose a new movie name.") }
    let video = try root.child(doc.str("video"))
    let info = try await Media.probe(video)
    let duration = info.int("durationMs")
    let w = info.num("width")
    let h = info.num("height")
    guard duration > 0, w > 0, h > 0 else { throw HelperError("Movie unavailable.") }
    let mode = option("--crop", in: args) ?? "auto"
    let path = try core("camera", doc, ["zoom": args.contains("--zoom"), "full": mode == "full"])
    guard var crop = path["crop"] as? [Double], crop.count == 4 else {
        throw HelperError("Invalid camera plan.")
    }
    if !["auto", "full"].contains(mode) {
        let coords = mode.split(separator: ",").compactMap { Double($0) }
        guard coords.count == 4, coords.allSatisfy({ $0.isFinite && $0 >= 0 }), coords[2] * coords[3] > 0 else {
            throw HelperError("Use --crop auto, full or x,y,width,height.")
        }
        let px = coords.contains { $0 > 1 }
        crop = [coords[0], coords[1], coords[0] + coords[2], coords[1] + coords[3]]
        if px { crop = [crop[0] / w, crop[1] / h, crop[2] / w, crop[3] / h] }
        guard crop[2] <= 1, crop[3] <= 1, !args.contains("--zoom") else {
            throw HelperError("Custom crop must fit the video and requires fixed zoom.")
        }
    }
    let size = Double(option("--size", in: args) ?? "1920") ?? 0
    let fps = Int(option("--fps", in: args) ?? "30") ?? 0
    guard (64...8192).contains(size), (1...120).contains(fps) else {
        throw HelperError("Invalid output size or frame rate.")
    }
    let cw = w * (crop[2] - crop[0])
    let ch = h * (crop[3] - crop[1])
    let factor = min(1, size / max(cw, ch))
    var plan: Object = [
        "video": video.path, "out": out.path, "codec": args.contains("--hevc") ? "hevc" : "h264",
        "width": max(2, Int(cw * factor / 2) * 2), "height": max(2, Int(ch * factor / 2) * 2), "fps": fps,
        "durationMs": duration,
        "crop": crop, "audioStartMs": 0, "audioLengthMs": duration, "ink": exportInk(doc, args, w, h),
    ]
    plan["camera"] = path["camera"]
    if !doc.str("audio").isEmpty, let audio = try? root.child(doc.str("audio")), audio.exists {
        plan["audio"] = audio.path
        plan["audioStartMs"] = doc.int("videoOffsetMs")
    } else if info.int("audioTracks") > 0 {
        plan["audio"] = video.path
    }
    let temp = fm.temporaryDirectory.file(UUID().uuidString + ".json")
    defer { try? fm.removeItem(at: temp) }
    try temp.write(plan)
    try await Exporter.run(plan: temp)
}

func compressPhone(_ root: URL) async throws -> Bool {
    let manifest = try root.child("scrawl.json")
    var doc = try manifest.read()
    guard doc.obj("device").str("capture") == "mirror", doc.str("video") == "recording.mov" else {
        throw HelperError("Choose an uncompressed cabled iPhone recording.")
    }
    let original = try root.child("recording.mov")
    let attributes = try original.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey])
    guard attributes.isSymbolicLink != true, let size = attributes.fileSize else {
        throw HelperError("Invalid source movie.")
    }
    let temp = try root.child(UUID().uuidString + ".mp4")
    defer { if temp.exists { try? fm.removeItem(at: temp) } }
    let input = try await Media.probe(original)
    try await exportMovie(
        root, doc, temp, ["--hevc", "--crop", "full", "--size", "1600", "--no-clicks", "--no-ink"])
    let output = try await Media.probe(temp)
    guard abs(input.int("durationMs") - output.int("durationMs")) <= 200,
        input.int("audioTracks") <= output.int("audioTracks"),
        output.int("width") > 0, output.int("height") > 0,
        let count = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize, count > 0, count < size
    else { return false }
    let dest = try root.child("recording.mp4")
    doc = try manifest.read()
    guard doc.str("video") == "recording.mov" else { return false }
    try fm.moveItem(at: temp, to: dest)
    doc["video"] = "recording.mp4"
    do { try manifest.write(doc) } catch {
        try? fm.removeItem(at: dest)
        throw error
    }
    try? fm.trashItem(at: original, resultingItemURL: nil)
    return true
}
