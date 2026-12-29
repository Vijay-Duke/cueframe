import AVFoundation
import AppKit

let help = """
    Cueframe 0.1.0    Screen evidence for coding agents

      cueframe [app]                              Open the library and menu bar
      cueframe demo [--out PATH]                  Generate an interactive sample
      cueframe record --duration SEC [--silent] [--area | --window ID | --iphone]
      cueframe screenshot [--area | --window ID] [--out PATH]
      cueframe import MOVIE [--timeline FILE] [--out PATH] [--no-transcribe]
      cueframe preview BUNDLE                     Review locally
      cueframe inspect BUNDLE [--json | --marks | --brief Bug|Review|Timeline]
      cueframe frames BUNDLE --from TIME --to TIME [--count N] [--out DIR]
      cueframe zoom BUNDLE --at TIME|PHRASE | --mark N [--count N] [--out PNG]
      cueframe export BUNDLE --out FILE [--zoom] [--size N] [--fps N] [--hevc]
                      [--crop auto|full|x,y,w,h] [--no-ink] [--no-clicks]
      cueframe report BUNDLE --out FILE.html [--select 1,3] [--no-narration]
      Optional --cover FRAME,x,y,width,height uses fractions from the top left.
      Add --sheet for PNG output instead of HTML.
      cueframe autocrop BUNDLE [--margin 0.2] [--out PATH] [--full]
      cueframe reprocess BUNDLE [--out PATH] [--transcribe]
      cueframe compress-phone BUNDLE              Convert cabled iPhone MOV to smaller HEVC
      cueframe retranscribe BUNDLE [--command /path/to/transcriber | --hex]
      cueframe recover BUNDLE                     Complete an interrupted capture
      cueframe send BUNDLE --clipboard            Copy the brief and contact sheet
      cueframe send BUNDLE --session ID [--dry-run] [--retry] [--reroute]
      cueframe pin BUNDLE [--off]                 Protect from cleanup
      cueframe clean [--dry-run] [--days 7|30]    Move expired files to Trash
      cueframe devices | mic list|watch|set ID | skill | doctor
      cueframe speech-model [--install] [--locale ID]

      cueframe dev --origin URL --session ID [--port 47778] [--auto-send]
      cueframe route --registered
      cueframe serve [--port 47777] [--transcribe]
      cueframe link --scheme NAME --url BASE [--qr FILE.png]

    With Scrawl installed: serve --usb, route, remote delivery with --scrawl, autocrop --serve.
    BUNDLE can be latest. Times accept M:SS, fractional seconds and milliseconds.
    """

func copyBrief(_ text: String, image: URL? = nil) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(text, forType: .string)
    if let image, let data = try? Data(contentsOf: image) { board.setData(data, forType: .png) }
}
func pin(_ root: URL, _ value: Bool) throws {
    let path = try root.child(".pinned")
    if value {
        try Data().write(to: path, options: .atomic)
    } else if path.exists {
        try fm.removeItem(at: path)
    }
}
func clean(_ days: Int, _ dry: Bool) throws {
    guard [0, 7, 30].contains(days) else { throw HelperError("Select 7 or 30 days.") }
    for root in captures() where root.lastPathComponent.hasPrefix("cue-") {
        guard
            let values = try? root.resourceValues(forKeys: [
                .isSymbolicLinkKey, .creationDateKey, .contentModificationDateKey,
            ]),
            values.isSymbolicLink == false, let created = values.creationDate,
            let modified = values.contentModificationDate
        else { continue }
        let pending = [".media-pending", ".media-sending", ".deliver.json", "unfinished.json"].contains {
            root.file($0).exists
        }
        let state: Object = [
            "age": max(0, Int(-created.timeIntervalSinceNow)),
            "idle": max(0, Int(-modified.timeIntervalSinceNow)),
            "days": days, "pinned": root.file(".pinned").exists, "pending": pending,
        ]
        let decision = try core("cleanup", ["durationMs": 0], ["storage": state]).str("text")
        if decision == "keep" { continue }
        let files =
            decision == "bundle"
            ? [root]
            : ["recording.mp4", "recording.mov", "audio.wav", "frames-full", "contact-sheet-full.png", "zoom"]
                .map(root.file)
        for f in files where f.exists {
            print(dry ? "Would trash" : "Trash", f.path)
            if !dry { try fm.trashItem(at: f, resultingItemURL: nil) }
        }
    }
}

func recover(_ root: URL) async throws {
    guard !root.file("scrawl.json").exists else { throw HelperError("Bundle is already complete.") }
    for item in ["frames", "frames-full", "audio.wav", "recording.mp4", "recording.mov", "unfinished.json"] {
        if (try? root.file(item).resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            throw HelperError("Recovery cannot use symbolic links.")
        }
    }
    let file = root.file("recording.mp4").exists ? "recording.mp4" : "recording.mov"
    let info = try await Media.probe(root.child(file))
    var doc =
        (try? root.file("unfinished.json").read())
        ?? base(root, "display", "Recovered", info.int("width"), info.int("height"), 0)
    doc["video"] = file
    doc["durationMs"] = info.int("durationMs")
    if doc.obj("transcript").str("text").isEmpty { doc = await attachAudio(root, doc) }
    _ = try finish(root, doc)
}

func reprocess(_ root: URL, _ input: Object, _ out: String?, _ args: [String]) async throws -> URL {
    let dest = try newBundle(out)
    var doc = input
    doc["id"] = dest.deletingPathExtension().lastPathComponent
    doc["createdAtMs"] = nowMs()
    for field in ["video", "audio"] where !doc.str(field).isEmpty {
        let src = try root.child(doc.str(field))
        let name =
            field == "audio" ? "audio.wav" : src.pathExtension == "mov" ? "recording.mov" : "recording.mp4"
        if src.exists { try fm.copyItem(at: src, to: dest.file(name)) }
        doc[field] = name
    }
    if args.contains("--transcribe") {
        doc = try await transcribe(
            dest, doc, command: option("--command", in: args), hex: args.contains("--hex"))
    }
    guard let margin = Double(option("--margin", in: args) ?? "0.16"), (0...0.5).contains(margin) else {
        throw HelperError("Margin must be between 0 and 0.5.")
    }
    _ = try finish(dest, doc, options: ["full": args.contains("--full"), "margin": margin])
    return dest
}

func extract(_ root: URL, _ doc: Object, _ args: [String]) throws -> URL {
    let zoom = args.first == "zoom"
    let query = option(zoom ? "--at" : "--from", in: args) ?? (zoom ? "" : "0")
    guard let count = Int(option("--count", in: args) ?? "9"),
        let mark = Int(option("--mark", in: args) ?? "0"), mark >= 0
    else { throw HelperError("Invalid frame count or mark.") }
    let plan = try core(
        zoom ? "zoom" : "frames", doc,
        ["query": query, "to": option("--to", in: args) ?? "", "mark": mark, "count": count])
    let decoder = try Decoder(root, doc, edge: zoom ? 960 : 4096)
    let name = "\(nowMs())" + (zoom ? ".png" : "")
    let destination =
        try option("--out", in: args).map { URL(fileURLWithPath: $0) } ?? root.child("zoom/" + name)
    guard !destination.exists else { throw HelperError("Destination already exists.") }
    try fm.createDirectory(
        at: zoom ? destination.deletingLastPathComponent() : destination, withIntermediateDirectories: true)
    var images = [CGImage]()
    for (i, t) in (plan["times"] as? [Int] ?? []).enumerated() {
        if zoom {
            let frame = try annotated(decoder, doc, t)
            let stamped = try bitmap(frame.width, frame.height) { ctx in
                drawImage(ctx, frame, CGRect(x: 0, y: 0, width: frame.width, height: frame.height))
                rounded(
                    ctx, CGRect(x: 12, y: frame.height - 48, width: 132, height: 38), 10,
                    .black.withAlphaComponent(0.78))
                label(String(format: "%.3f s", Double(t) / 1000), 23, Double(frame.height) - 42, 20)
            }
            images.append(stamped)
        } else {
            try writePNG(decoder.frame(t), destination.file(String(format: "frame-%03d-%d.png", i + 1, t)))
        }
    }
    if zoom { try sheet(images, destination) }
    print(plan.str("text"))
    return destination
}

func phoneMovie(_ out: String?, seconds: Double? = nil) async throws -> URL {
    let root = try newBundle(out)
    let movie = root.file("recording.mov")
    let proc = Process()
    let control = Pipe()
    let messages = Pipe()
    proc.executableURL = Bundle.main.executableURL
    proc.arguments = ["_mirror", movie.path]
    proc.standardInput = control
    proc.standardOutput = messages
    try proc.run()
    var markers = [Double]()
    var start = 0
    var problem = ""
    for try await line in messages.fileHandleForReading.bytes.lines {
        guard let row = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object else { continue }
        switch row.str("event") {
        case "recording":
            start = row.int("startedAt")
            if let seconds {
                DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                    try? control.fileHandleForWriting.write(contentsOf: Data("stop\n".utf8))
                }
            }
        case "marker": markers.append(Double(row.int("at") - start) / 1000)
        case "error": problem = row.str("message")
        default: break
        }
    }
    proc.waitUntilExit()
    guard proc.terminationStatus == 0, movie.exists else {
        throw HelperError(problem.isEmpty ? "Phone recording cancelled." : problem)
    }
    let log = root.file("timeline.json")
    try log.write(["markers": markers])
    _ = try await importMovie(movie, log, root, mirror: true)
    return root
}

func compatibility(_ args: [String]) throws {
    let scrawl = URL(
        fileURLWithPath: ProcessInfo.processInfo.environment["SCRAWL_BIN"]
            ?? "/Applications/Scrawl.app/Contents/MacOS/scrawl")
    guard fm.isExecutableFile(atPath: scrawl.path) else {
        throw HelperError("This integration needs Scrawl 0.3.15. Set SCRAWL_BIN to its executable.")
    }
    var args = args
    if args.count > 1 && ["send", "autocrop"].contains(args[0]) && args[1] == "latest" {
        args[1] = try resolve("latest").path
    }
    let p = Process()
    p.executableURL = scrawl
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    exit(p.terminationStatus)
}

func completedCapture(_ root: URL, _ args: [String]) throws {
    if args.contains("--note") || args.contains("--clipboard") {
        var doc = try root.file("scrawl.json").read()
        if let note = option("--note", in: args) {
            doc["note"] = note
            try root.file("scrawl.json").write(doc)
            try agentText(doc, root).write(to: root.file("summary.md"), atomically: true, encoding: .utf8)
        }
        if args.contains("--clipboard") {
            copyBrief(try agentText(doc, root), image: try root.child("contact-sheet.png"))
        }
    }
    print(root.path)
}

func cli(_ args: [String]) async throws {
    let cmd = args[0]
    let rest = Array(args.dropFirst())
    let output = option("--out", in: args)
    switch cmd {
    case "--version", "-V": print("Cueframe 0.1.0")
    case "--help", "help", "-h": print(help)
    case "skill": print(try String(contentsOf: Bundle.main.resourceURL!.file("SKILL.md"), encoding: .utf8))
    case "demo":
        let u = try newBundle(output)
        _ = try await demo(u)
        try completedCapture(u, args)
    case "screenshot":
        let id = option("--window", in: args)
        let mode = args.contains("--area") ? "region" : args.contains("--window") ? "window" : "display"
        if let root = try await timedRecording(mode, id, output, false, 0, still: true) {
            try completedCapture(root, args)
        }
    case "record":
        guard let duration = Double(option("--duration", in: args) ?? "5"), (0.5...86400).contains(duration)
        else { throw HelperError("Use --duration 0.5 through 86400.") }
        if args.contains("--iphone") {
            print(try await phoneMovie(output, seconds: duration).path)
            return
        }
        let id = option("--window", in: args)
        let mode = args.contains("--area") ? "region" : args.contains("--window") ? "window" : "display"
        let url = try await timedRecording(mode, id, output, !args.contains("--silent"), duration)
        if let url { try completedCapture(url, args) }
    case "devices": emit(Phone.cabled())
    case "doctor":
        emit(
            [
                "screen": CGPreflightScreenCaptureAccess(), "accessibility": AXIsProcessTrusted(),
                "microphone": AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                "library": library.path,
            ] as Object)
    case "mic":
        if rest.first == "set" {
            guard rest.count > 1,
                rest[1] == "default" || microphones().contains(where: { $0.uniqueID == rest[1] })
            else { throw HelperError("Choose an input from mic list.") }
            prefs.set(rest[1] == "default" ? nil : rest[1], forKey: "mic")
        }
        var last = ""
        repeat {
            let inputs = microphones()
            let names = inputs.map(\.uniqueID).joined(separator: ",")
            if names != last || rest.first != "watch" {
                emit(
                    inputs.map {
                        [
                            "id": $0.uniqueID, "name": $0.localizedName,
                            "selected": $0.uniqueID
                                == (prefs.string(forKey: "mic")
                                    ?? AVCaptureDevice.default(for: .audio)?.uniqueID)
                                ,
                        ] as Object
                    })
                last = names
            }
            if rest.first == "watch" { try await Task.sleep(for: .seconds(1)) }
        } while rest.first == "watch"
    case "speech-model":
        await SpeechModel.run(install: args.contains("--install"), preferred: option("--locale", in: args))
    case "import":
        let movie: URL
        if let src = rest.first, !src.hasPrefix("--") {
            let path = URL(fileURLWithPath: src)
            movie =
                path.pathExtension == "json" ? path.deletingPathExtension().appendingPathExtension("mp4") : path
        } else {
            let dir = fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            guard
                let newest = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter({
                    $0.pathExtension == "mp4"
                        && $0.deletingPathExtension().appendingPathExtension("json").exists
                }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).first
            else { throw HelperError("Specify a movie to import.") }
            movie = newest
        }
        let json =
            option("--timeline", in: args).map { URL(fileURLWithPath: $0) }
            ?? movie.deletingPathExtension().appendingPathExtension("json")
        if args.contains("--timeline") && !json.exists { throw HelperError("Timeline not found.") }
        let root = try newBundle(output)
        _ = try await importMovie(
            movie, json.exists ? json : nil, root, voice: !args.contains("--no-transcribe"))
        try completedCapture(root, args)
    case "clean":
        try clean(
            Int(option("--days", in: args) ?? "") ?? prefs.integer(forKey: "days"), args.contains("--dry-run"))
    case "dev": try await serve(args)
    case "route" where args.contains("--registered"):
        guard let row = DevPage.current() else { throw HelperError("No active page registered.") }
        emit(row)
    case "serve" where !args.contains("--usb") && !args.contains("--scrawl"): try await serve(args)
    case "link" where args.contains("--url") && !args.contains("--scrawl"): try setupLink(args)
    case "hex":
        let api = try await Hex.connect()
        emit(["ready": api.ready, "model": api.model ?? ""])
    case "serve", "route", "link", "lab", "tune", "fixture", "capture-sim", "autocrop-eval", "windows",
        "sck-probe":
        try compatibility(args.filter { $0 != "--scrawl" })
    case "send" where args.contains("--scrawl"), "autocrop" where args.contains("--serve"):
        try compatibility(args.filter { $0 != "--scrawl" })
    default:
        guard let name = rest.first, !name.hasPrefix("-") else {
            throw HelperError("Supply a bundle path or latest. Run cueframe --help.")
        }
        let root = try resolve(name)
        if cmd == "recover" {
            try await recover(root)
            print(root.path)
            return
        }
        let doc = try root.file("scrawl.json").read()
        switch cmd {
        case "report":
            guard let output else { throw HelperError("Specify --out FILE.html") }
            var selection = Set(doc.rows("keyframes").map { $0.int("index") })
            if let list = option("--select", in: args) {
                let raw = list.split(separator: ",", omittingEmptySubsequences: false)
                let ids = Set(raw.compactMap { Int($0) })
                guard !ids.isEmpty, ids.count == raw.count, ids.isSubset(of: selection) else {
                    throw HelperError("Invalid frame selection.")
                }
                selection = ids
            } else if args.contains("--select") {
                throw HelperError("Specify frame numbers.")
            }
            var masks = [Int: [CGRect]]()
            for i in args.indices where args[i] == "--cover" {
                let parts =
                    i + 1 < args.count
                    ? args[i + 1].split(separator: ",", omittingEmptySubsequences: false) : []
                let nums = parts.dropFirst().compactMap { Double($0) }
                guard parts.count == 5, let n = Int(parts[0]), selection.contains(n), nums.count == 4,
                    nums.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
                    nums[2] > 0, nums[3] > 0, nums[0] + nums[2] <= 1, nums[1] + nums[3] <= 1
                else {
                    throw HelperError(
                        "Use --cover FRAME,x,y,width,height for a selected frame with fractions in 0…1.")
                }
                masks[n, default: []].append(CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3]))
            }
            if args.contains("--sheet") {
                let data = try selectedSheet(root, doc, selection, masks)
                try data.write(to: URL(fileURLWithPath: output), options: .withoutOverwriting)
                print(output)
                return
            }
            try share(
                root, doc, URL(fileURLWithPath: output), selected: selection,
                title: option("--title", in: args) ?? "Capture highlights",
                voice: !args.contains("--no-narration"), masks: masks)
            print(output)
        case "inspect":
            if args.contains("--json") {
                emit(doc)
            } else if args.contains("--marks") {
                emit(doc.rows("marks"))
            } else {
                print(try agentText(doc, root, ["template": option("--brief", in: args) ?? "Brief"]))
            }
        case "frames", "zoom": print(try extract(root, doc, args).path)
        case "pin": try pin(root, !args.contains("--off"))
        case "send" where args.contains("--clipboard"):
            copyBrief(try agentText(doc, root), image: try root.child("contact-sheet.png"))
        case "send": print(try await DeliveryQueue.shared.send(root, args))
        case "export":
            let dest =
                output.map { URL(fileURLWithPath: $0) }
                ?? fm.urls(for: .moviesDirectory, in: .userDomainMask)[0].file(
                    root.deletingPathExtension().lastPathComponent + ".mp4")
            try await exportMovie(root, doc, dest, args)
            print(dest.path)
        case "reprocess", "autocrop": print(try await reprocess(root, doc, output, args).path)
        case "compress-phone":
            print(try await compressPhone(root) ? "Compressed" : "Original retained")
        case "retranscribe":
            let revised = try await transcribe(
                root, doc, command: option("--command", in: args), hex: args.contains("--hex"))
            _ = try finish(root, revised)
            print(root.path)
        default: throw HelperError("Unknown command. Run cueframe --help.")
        }
    }
}

@MainActor func timedRecording(
    _ mode: String, _ id: String?, _ output: String?, _ mic: Bool, _ duration: Double, still: Bool = false
) async throws -> URL? {
    let recorder = Recorder()
    HotKeys.shared.action = { n in
        if n == 3 { recorder.stop(true) }
        if n == 4 { recorder.undo() }
    }
    return try await withCheckedThrowingContinuation { reply in
        recorder.onComplete = { result in
            recorder.onComplete = { _ in }
            reply.resume(with: result)
        }
        Task {
            do {
                try await recorder.begin(
                    mode: mode, windowID: id, out: output, mic: mic, seconds: duration, still: still)
            } catch { recorder.onComplete(.failure(error)) }
        }
    }
}
