import Foundation

// Local API v2. Discovery can select a port, never a host or redirect.
struct Hex {
    let port: Int
    let token: String
    var ready = [String]()
    var model: String? {
        let preferred = prefs.string(forKey: "hexModel") ?? ""
        return
            ([preferred, "parakeet_unified_en", "parakeet_v3", "parakeet_v2", "whisper_large_v3_turbo"] + ready)
            .first { !$0.isEmpty && ready.contains($0) }
    }

    static func connect() async throws -> Hex {
        var locations = ["hex", "voice-control"].map { support.deletingLastPathComponent().file($0) }
        if let dir = ProcessInfo.processInfo.environment["HEX_APPLICATION_SUPPORT_DIR"], !dir.isEmpty {
            locations = [URL(fileURLWithPath: dir)]
        }
        for location in locations {
            guard let cfg = try? location.file("local-api.json").read(), cfg.str("apiVersion") == "2",
                (1...65535).contains(cfg.int("port")), !cfg.str("token").isEmpty,
                cfg.str("token").utf8.allSatisfy({ $0 > 32 && $0 < 127 })
            else { continue }
            var api = Hex(port: cfg.int("port"), token: cfg.str("token"))
            guard let health = try? await api.request("/health") as? Object,
                health.str("apiVersion") == "2",
                let models = try? await api.request("/models") as? [Object]
            else { continue }
            api.ready = models.filter { $0["installed"] as? Bool == true && $0["verified"] as? Bool == true }
                .map { $0.str("id") }
            return api
        }
        throw HelperError("Could not connect to local Hex API v2.")
    }

    private func request(_ path: String, body: Data? = nil, query: [URLQueryItem] = []) async throws -> Any {
        var address = URLComponents()
        address.scheme = "http"
        address.host = "127.0.0.1"
        address.port = port
        address.path = path
        if !query.isEmpty { address.queryItems = query }
        var req = URLRequest(url: address.url!, timeoutInterval: body == nil ? 2 : 120)
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        if let body {
            req.httpMethod = "POST"
            req.httpBody = body
        }
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw HelperError("Hex request failed.")
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    func transcribe(_ wav: URL, duration: Int) async throws -> Object {
        guard let model else { throw HelperError("Prepare a model in Hex first.") }
        let query = [
            URLQueryItem(name: "model", value: model),
            URLQueryItem(
                name: "language",
                value: prefs.string(forKey: "hexLanguage").flatMap { $0.isEmpty ? nil : $0 } ?? "en"),
        ]
        guard
            let reply = try await request("/transcriptions", body: Data(contentsOf: wav), query: query)
                as? Object,
            let text = reply["transcript"] as? String
        else { throw HelperError("Hex returned no transcript.") }
        let parts = text.split(whereSeparator: { $0.isWhitespace })
        let total = max(1, parts.reduce(0) { $0 + $1.count })
        var offset = 0
        var segments = [Object]()
        for part in parts {
            let start = duration * offset / total
            offset += part.count
            segments.append(["text": String(part), "t0": start, "t1": duration * offset / total])
        }
        return ["text": text, "segments": segments, "source": "hex:" + model, "estimated": true]
    }
}
