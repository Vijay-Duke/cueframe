import AVFoundation
import AppKit
import Foundation

typealias Object = [String: Any]
let fm = FileManager.default
let prefs = UserDefaults.standard
let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(
    "Cueframe")
var library: URL {
    if let env = ProcessInfo.processInfo.environment["CUEFRAME_HOME"] { return URL(fileURLWithPath: env) }
    if let url = prefs.url(forKey: "folder"), fm.isWritableFile(atPath: url.path) { return url }
    return support.appendingPathComponent("Captures")
}

struct HelperError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("Cueframe: \(message)\n".utf8))
    exit(1)
}
func emit(_ object: Any) {
    if let bytes = try? JSONSerialization.data(
        withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    {
        FileHandle.standardOutput.write(bytes + Data([10]))
    }
}
func option(_ name: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

extension URL {
    func file(_ name: String) -> URL { appendingPathComponent(name) }
    var exists: Bool { fm.fileExists(atPath: path) }
    func child(_ name: String) throws -> URL {
        let item = resolvingSymlinksInPath().standardizedFileURL.file(name)
        let root = resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard !name.isEmpty, !name.hasPrefix("/"), !name.split(separator: "/").contains(".."),
            item.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root)
        else {
            throw HelperError("Unsafe bundle path.")
        }
        return item
    }
    func read() throws -> Object {
        guard let size = try resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 64 * 1024 * 1024,
            let doc = try JSONSerialization.jsonObject(with: Data(contentsOf: self)) as? Object
        else {
            throw HelperError("Invalid or oversized document.")
        }
        return doc
    }
    func write(_ object: Object) throws {
        try JSONSerialization.data(
            withJSONObject: object, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        ).write(to: self, options: .atomic)
    }
}
extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String { self[k] as? String ?? "" }
    func int(_ k: String) -> Int { (self[k] as? NSNumber)?.intValue ?? 0 }
    func num(_ k: String) -> Double { (self[k] as? NSNumber)?.doubleValue ?? 0 }
    func rows(_ k: String) -> [Object] { self[k] as? [Object] ?? [] }
    func obj(_ k: String) -> Object { self[k] as? Object ?? [:] }
}

func core(_ op: String, _ capture: Object, _ options: Object = [:]) throws -> Object {
    var request = options
    request["op"] = op
    request["capture"] = capture
    let input = try JSONSerialization.data(withJSONObject: request)
    guard input.count < 64 * 1024 * 1024 else { throw HelperError("Recording log too large.") }
    var size = max(8192, input.count)
    while size <= 128 * 1024 * 1024 {
        var bytes = [UInt8](repeating: 0, count: size)
        let n = input.withUnsafeBytes { raw in
            cue_run(raw.bindMemory(to: UInt8.self).baseAddress, input.count, &bytes, size)
        }
        guard n != 0 else { throw HelperError("Blood engine failed (\(blood_last_trap_code())).") }
        if n > size {
            size = Int(n)
            continue
        }
        guard let result = try JSONSerialization.jsonObject(with: Data(bytes.prefix(Int(n)))) as? Object else {
            break
        }
        if !result.str("error").isEmpty { throw HelperError(result.str("error")) }
        return result
    }
    throw HelperError("Response exceeds the memory budget.")
}

func captures() -> [URL] {
    let paths =
        (try? fm.contentsOfDirectory(
            at: library, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
    let bundles = paths.filter { $0.pathExtension == "scrawl" && $0.file("scrawl.json").exists }
    var created: [URL: Date] = [:]
    for bundle in bundles {
        let attrs = try? bundle.resourceValues(forKeys: [.creationDateKey])
        created[bundle] = attrs?.creationDate ?? Date.distantPast
    }
    return bundles.sorted { a, b in
        let left = created[a] ?? Date.distantPast
        let right = created[b] ?? Date.distantPast
        if left == right { return a.lastPathComponent > b.lastPathComponent }
        return left > right
    }
}
func resolve(_ name: String) throws -> URL {
    if name != "latest" { return URL(fileURLWithPath: name) }
    guard let last = captures().first else { throw HelperError("No captures yet. Try cueframe demo.") }
    return last
}
func newBundle(_ out: String? = nil) throws -> URL {
    let url =
        out.map { URL(fileURLWithPath: $0) }
        ?? library.file("cue-\(nowMs())-\(UUID().uuidString.prefix(6)).scrawl")
    guard !url.exists else { throw HelperError("Destination already exists. Choose a new folder.") }
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return url
}
func base(_ url: URL, _ mode: String, _ app: String, _ w: Int, _ h: Int, _ duration: Int) -> Object {
    let frame: Object = ["x": 0, "y": 0, "width": w, "height": h, "scale": 1.0]
    let target: Object = ["mode": mode, "frame": frame, "displayId": 0, "app": app]
    return [
        "version": 1, "id": url.deletingPathExtension().lastPathComponent, "createdAtMs": nowMs(),
        "durationMs": duration, "target": target, "strokes": [], "events": [],
        "transcript": ["source": "none", "text": "", "segments": []] as Object,
        "contactSheet": "contact-sheet.png", "video": "recording.mp4",
    ]
}

func agentText(_ c: Object, _ url: URL, _ opts: Object = [:]) throws -> String {
    var options = opts
    if options["path"] == nil { options["path"] = url.path }
    return try core("brief", c, options).str("text")
}
