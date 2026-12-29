import CryptoKit
import Foundation

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

// Explicit local delivery. The endpoint never comes from a recording or URL link.
// Queue receipts live outside imported bundles so opening a bundle cannot send it.
actor DeliveryQueue {
    static let shared = DeliveryQueue()
    private var folder: URL {
        if let dir = ProcessInfo.processInfo.environment["CUEFRAME_OUTBOX"] { return URL(fileURLWithPath: dir) }
        return support.file("Outbox")
    }
    private var active = Set<String>()
    private func port() throws -> Int {
        let env = ProcessInfo.processInfo.environment
        if let override = env["CUEFRAME_OPENCODE_PORT"] {
            guard let n = Int(override), (1...65535).contains(n) else {
                throw HelperError("Invalid OpenCode port.")
            }
            return n
        }
        let home = fm.homeDirectoryForCurrentUser
        for path in [".local/state/opencode/service.json", ".config/opencode/service.json"] {
            guard let config = try? home.file(path).read() else { continue }
            if let u = URL(string: config.str("url")), ["127.0.0.1", "localhost"].contains(u.host),
                let p = u.port
            {
                return p
            }
            if ["", "127.0.0.1", "localhost"].contains(config.str("hostname")),
                (1...65535).contains(config.int("port"))
            {
                return config.int("port")
            }
        }
        return 49374
    }
    func send(_ root: URL, _ args: [String], retrying: URL? = nil) async throws -> String {
        let root = root.resolvingSymlinksInPath()
        guard active.insert(root.path).inserted else { throw HelperError("Delivery already in progress.") }
        defer { active.remove(root.path) }
        let old = try retrying?.read() ?? [:]
        var doc = try root.file("scrawl.json").read()
        let original = doc.obj("destination").str("session")
        let requested = option("--session", in: args) ?? old.str("session")
        guard !requested.isEmpty || args.contains("--recorded") else {
            throw HelperError("Pass --session ID or --recorded to confirm the recipient.")
        }
        let target = try port()
        let image = try root.child("contact-sheet.png")
        guard image.exists else { throw HelperError("No contact sheet to attach.") }
        let delivery: Object = [
            "session": requested, "recorded": original,
            "reroute": args.contains("--reroute") || old["reroute"] as? Bool == true,
            "attachment": image.absoluteString,
        ]
        let options: Object = ["delivery": delivery, "path": root.path]
        let id = try core("destination", doc, options).str("text")
        let payload = try core("prompt", doc, options).str("text")
        let key = SHA256.hash(data: Data((root.path + "\n" + id).utf8)).map { String(format: "%02x", $0) }
            .joined()
        let receipt = folder.file(key + ".json")
        let digest = SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
        if args.contains("--dry-run") { return payload }
        if retrying != nil
            && (target != old.int("port") || doc.str("id") != old.str("capture") || digest != old.str("digest")
                || nowMs() - old.int("start") > 86_400_000)
        {
            throw HelperError("Recording, recipient or endpoint changed. Send manually after reviewing.")
        }
        let endpoint = URL(string: "http://127.0.0.1:\(target)/api/session/\(id)/prompt")!
        var request = URLRequest(url: endpoint, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.httpBody = Data(payload.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let password = ProcessInfo.processInfo.environment["OPENCODE_PASSWORD"], !password.isEmpty {
            request.setValue(
                "Basic " + Data("opencode:\(password)".utf8).base64EncodedString(),
                forHTTPHeaderField: "Authorization")
        }
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        let client = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { client.finishTasksAndInvalidate() }
        let status: Int
        do {
            let (_, response) = try await client.data(for: request)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch let error as URLError where error.code == .cannotConnectToHost { status = 0 }
        let now = nowMs()
        let start = old["start"] as? Int ?? now
        let state: Object = [
            "status": status, "age": max(0, (now - start) / 1000), "attempts": old.int("attempts"),
        ]
        let outcome = try core("retry", doc, ["delivery": state])
        if outcome.str("text") == "sent" {
            if receipt.exists { try? fm.removeItem(at: receipt) }
            doc["destination"] = ["session": id, "via": "explicit"]
            do { try root.file("scrawl.json").write(doc) } catch {
                return "Sent to \(id). Could not store the receipt. Avoid resending."
            }
            return "Sent to \(id)"
        }
        if outcome.str("text") == "queued", args.contains("--retry") || retrying != nil,
            let seconds = (outcome["times"] as? [Int])?.first
        {
            try fm.createDirectory(
                at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let file = retrying ?? receipt
            try file.write([
                "path": root.path, "session": id, "start": start, "port": target, "digest": digest,
                "capture": doc.str("id"),
                "attempts": old.int("attempts") + 1, "next": now + seconds * 1000,
                "reroute": args.contains("--reroute") || old["reroute"] as? Bool == true,
            ])
            return "Queued for \(id). Retry in \(seconds) seconds while Cueframe is running."
        }
        throw HelperError(
            "OpenCode did not accept the brief (HTTP \(status)). Verify the server and recipient.")
    }
    func poll() async {
        for file in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where file.pathExtension == "json" {
            guard let job = try? file.read(), job.int("next") <= nowMs() else { continue }
            do { _ = try await send(URL(fileURLWithPath: job.str("path")), [], retrying: file) } catch {
                try? fm.moveItem(at: file, to: file.appendingPathExtension("failed"))
            }
        }
    }
}
