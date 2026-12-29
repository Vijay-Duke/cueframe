import AppKit
import CoreImage
import CryptoKit
import Darwin
import Foundation

// The receiver never listens on a public interface. A reverse proxy with TLS
// can forward an iPhone team's requests to this loopback socket.
private func token() throws -> String {
    guard let key = ProcessInfo.processInfo.environment["CUEFRAME_INGEST_TOKEN"],
        (32...256).contains(key.utf8.count),
        key.utf8.allSatisfy({ $0 > 32 && $0 < 127 })
    else {
        throw HelperError("Set CUEFRAME_INGEST_TOKEN to a random secret of 32–256 printable ASCII characters.")
    }
    return key
}
func setupLink(_ args: [String]) throws {
    guard let scheme = option("--scheme", in: args), let base = option("--url", in: args),
        let address = URLComponents(string: base), address.host != nil, address.user == nil,
        address.password == nil, address.fragment == nil,
        address.scheme == "https"
            || (address.scheme == "http" && ["127.0.0.1", "localhost"].contains(address.host)),
        scheme.range(of: "^[A-Za-z][A-Za-z0-9+.-]*$", options: .regularExpression) != nil
    else {
        throw HelperError(
            "Use --scheme yourapp --url https://your-ingest-host or http://127.0.0.1:47777 for a simulator.")
    }
    var link = URLComponents()
    link.scheme = scheme
    link.host = "scrawl"
    var items = [URLQueryItem(name: "url", value: base), URLQueryItem(name: "token", value: try token())]
    if let session = option("--session", in: args) {
        items.append(URLQueryItem(name: "session", value: session))
    }
    link.queryItems = items
    guard let text = link.string else { throw HelperError("Invalid setup link.") }
    if let path = option("--qr", in: args) {
        let file = URL(fileURLWithPath: path)
        guard !file.exists, let filter = CIFilter(name: "CIQRCodeGenerator") else {
            throw HelperError("Choose a new QR file.")
        }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
            let qr = CIContext().createCGImage(output, from: output.extent.insetBy(dx: -32, dy: -32))
        else { throw HelperError("Cannot render setup code.") }
        try writePNG(qr, file)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    print(text)
}

private func sendReply(_ fd: Int32, _ status: String, _ body: Object) {
    guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
    let header =
        "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nConnection: close\r\nContent-Length: \(data.count)\r\n\r\n"
    let response = Data(header.utf8) + data
    response.withUnsafeBytes { raw in
        var sent = 0
        while sent < raw.count {
            let n = Darwin.send(fd, raw.baseAddress!.advanced(by: sent), raw.count - sent, 0)
            if n <= 0 { break }
            sent += n
        }
    }
}

private func receive(_ fd: Int32, key: String, voice: Bool) async throws {
    var buffer = [UInt8](repeating: 0, count: 65536)
    var data = Data()
    let delim = Data([13, 10, 13, 10])
    let start = ProcessInfo.processInfo.systemUptime
    func readBytes(_ maxBytes: Int) throws {
        let n = Darwin.recv(fd, &buffer, min(maxBytes, buffer.count), 0)
        guard n > 0 else { throw HelperError("Truncated upload.") }
        data.append(contentsOf: buffer.prefix(n))
    }
    while data.range(of: delim) == nil {
        guard data.count < 16384, ProcessInfo.processInfo.systemUptime - start < 5 else {
            throw HelperError("Header timeout.")
        }
        try readBytes(16384 - data.count)
    }
    guard let boundary = data.range(of: delim),
        let header = String(data: data[..<boundary.lowerBound], encoding: .utf8)
    else { throw HelperError("Malformed header.") }
    let lines = header.components(separatedBy: "\r\n")
    let auth = lines.filter { $0.lowercased().hasPrefix("authorization:") }
    let expected = Array(("Bearer " + key).utf8)
    let provided = Array(
        (auth.first ?? "").dropFirst("authorization:".count).trimmingCharacters(in: .whitespaces).utf8)
    guard auth.count == 1, expected.count == provided.count,
        timingsafe_bcmp(expected, provided, expected.count) == 0
    else {
        sendReply(fd, "401 Unauthorized", [:])
        return
    }
    let sanitized = lines.filter { !$0.lowercased().hasPrefix("authorization:") }.joined(separator: "\r\n")
    let plan = try core("ingest", ["durationMs": 0], ["query": sanitized])
    if plan.str("text") == "probe" {
        sendReply(fd, "200 OK", ["ok": true])
        return
    }
    guard let size = (plan["times"] as? [Int])?.first else { throw HelperError("Missing size.") }
    data = Data(data[boundary.upperBound...])
    guard data.count <= size else { throw HelperError("Excess data.") }
    while data.count < size {
        guard ProcessInfo.processInfo.systemUptime - start < 120 else { throw HelperError("Upload timeout.") }
        try readBytes(size - data.count)
    }
    let count = data.prefix(4).reduce(0) { ($0 << 8) + Int($1) }
    guard count > 0, count <= 8 * 1024 * 1024, count + 4 < data.count else {
        throw HelperError("Invalid timeline size.")
    }
    let json = Data(data[4..<(count + 4)])
    guard try JSONSerialization.jsonObject(with: json) is Object else { throw HelperError("Invalid timeline.") }
    let fingerprint = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    let inbox = library.file(".received")
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let receipt = inbox.file(fingerprint)
    if !receipt.exists {
        let temp = fm.temporaryDirectory.file(UUID().uuidString)
        try fm.createDirectory(
            at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: temp) }
        let movie = temp.file("recording.mp4")
        let timeline = temp.file("timeline.json")
        try json.write(to: timeline)
        try data[(4 + count)...].write(to: movie)
        data.removeAll()
        let url = try newBundle()
        _ = try await importMovie(movie, timeline, url, voice: voice)
        try fm.copyItem(at: timeline, to: url.file("timeline.json"))
        try receipt.write(["id": url.lastPathComponent])
    }
    sendReply(fd, "200 OK", ["ok": true, "state": "saved", "delivered": false, "sessionTitle": "Cueframe"])
}

func serve(_ args: [String]) async throws {
    let dev = args.first == "dev"
    let key = dev ? "" : try token()
    guard let port = UInt16(option("--port", in: args) ?? (dev ? "47778" : "47777")), port > 0 else {
        throw HelperError("Invalid port.")
    }
    let page = dev ? try DevPage(args, port: port) : nil
    let sock = socket(AF_INET, SOCK_STREAM, 0)
    guard sock >= 0 else { throw HelperError("Cannot open socket.") }
    defer { close(sock) }
    var one: Int32 = 1
    setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &one, 4)
    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = port.bigEndian
    addr.sin_addr.s_addr = inet_addr("127.0.0.1")
    let bound = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    guard bound == 0, listen(sock, 8) == 0 else { throw HelperError("Port unavailable.") }
    let path = dev ? "/sdk.js" : "/ingest"
    emit(["listening": "http://127.0.0.1:\(port)\(path)"])
    while true {
        let client = Darwin.accept(sock, nil, nil)
        if client < 0 {
            if errno == EINTR { continue }
            throw HelperError("Receiver stopped.")
        }
        defer { close(client) }
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        do {
            if let page {
                try page.handle(client)
            } else {
                try await receive(client, key: key, voice: args.contains("--transcribe"))
            }
        } catch {
            sendReply(client, "400 Bad Request", ["ok": false, "error": "Invalid or incomplete upload"])
        }
    }
}
