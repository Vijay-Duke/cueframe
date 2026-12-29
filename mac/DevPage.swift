import AppKit
import Darwin
import Foundation

// The developer selects the session at startup. A page can only signal focus.
// No URL paths, keystrokes, DOM contents or session IDs cross this socket.
struct DevPage {
    let origin: String
    let session: String
    let automatic: Bool
    let port: UInt16

    static var file: URL {
        if let path = ProcessInfo.processInfo.environment["CUEFRAME_ROUTING_DIR"] {
            return URL(fileURLWithPath: path).file("active.json")
        }
        return support.file("Routing/active.json")
    }
    static func current() -> Object? {
        guard let row = try? file.read(), (0...2000).contains(nowMs() - row.int("time")),
            !row.str("session").isEmpty, let pid = row["pid"] as? Int32, kill(pid, 0) == 0
        else { return nil }
        return row
    }
    static func activeBrowser() -> String? {
        guard let row = current(), row["automatic"] as? Bool == true,
            let browser = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
            [
                "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox",
                "com.brave.Browser", "com.microsoft.edgemac", "com.google.Chrome.canary", "app.zen-browser.zen",
            ].contains(browser)
        else { return nil }
        return row.str("session")
    }
    init(_ args: [String], port: UInt16) throws {
        guard let origin = option("--origin", in: args), let url = URLComponents(string: origin),
            let scheme = url.scheme, ["http", "https"].contains(scheme), let host = url.host,
            ["127.0.0.1", "localhost"].contains(host),
            let p = url.port, (1...65535).contains(p), origin == "\(scheme)://\(host):\(p)",
            let session = option("--session", in: args)
        else {
            throw HelperError("Use dev --origin http://localhost:3000 --session ses_example")
        }
        self.session = try core("destination", ["durationMs": 0], ["delivery": ["session": session]]).str(
            "text")
        self.origin = origin
        self.automatic = args.contains("--auto-send")
        self.port = port
        try fm.createDirectory(
            at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
    }
    func handle(_ fd: Int32) throws {
        var buf = [UInt8](repeating: 0, count: 4096)
        var data = Data()
        while data.range(of: Data([13, 10, 13, 10])) == nil {
            let n = Darwin.recv(fd, &buf, buf.count, 0)
            guard n > 0, data.count + n <= 16384 else { throw HelperError("Missing headers") }
            data.append(contentsOf: buf.prefix(n))
        }
        let lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\r\n")
        var headers = [String: String]()
        for line in lines.dropFirst() {
            if line.isEmpty { break }
            let pair = line.split(separator: ":", maxSplits: 1)
            guard pair.count == 2 else { throw HelperError("Invalid header") }
            let name = pair[0].lowercased()
            guard headers[name] == nil else { throw HelperError("Repeated header") }
            headers[name] = pair[1].trimmingCharacters(in: .whitespaces)
        }
        guard headers["host"] == "127.0.0.1:\(port)" else { throw HelperError("Invalid host") }
        var reply = ""
        var type = "text/plain"
        switch lines.first {
        case "GET /sdk.js HTTP/1.1":
            type = "application/javascript"
            reply = """
                (() => {
                  if (window.top !== window || location.origin !== '\(origin)' || window.__cueframeActive) return;
                  window.__cueframeActive = true;
                  const ping = () => {
                    const active = document.hasFocus() && document.visibilityState === 'visible';
                    fetch('http://127.0.0.1:\(port)/' + (active ? 'focus' : 'blur'), {
                      method:'POST', mode:'no-cors', credentials:'omit', referrerPolicy:'no-referrer'
                    }).catch(() => {});
                  };
                  ping();
                  addEventListener('focus', ping);
                  addEventListener('blur', ping);
                  setInterval(() => { if (document.hasFocus()) ping(); }, 750);
                })();
                """
        case "POST /focus HTTP/1.1", "POST /blur HTTP/1.1":
            guard headers["origin"] == origin, headers["content-length"] == "0",
                headers["transfer-encoding"] == nil
            else { throw HelperError("Page rejected") }
            if lines[0].contains("/focus ") {
                try Self.file.write([
                    "pid": getpid(), "origin": origin, "session": session, "automatic": automatic,
                    "time": nowMs(),
                ])
            } else if (try? Self.file.read().int("pid")) == Int(getpid()) {
                try? fm.removeItem(at: Self.file)
            }
        default: throw HelperError("Unknown endpoint")
        }
        let output =
            "HTTP/1.1 200 OK\r\nContent-Type: \(type)\r\nCache-Control: no-store\r\nContent-Length: \(reply.utf8.count)\r\nConnection: close\r\n\r\n\(reply)"
        let bytes = Data(output.utf8)
        bytes.withUnsafeBytes { raw in
            var sent = 0
            while sent < raw.count {
                let n = Darwin.send(fd, raw.baseAddress!.advanced(by: sent), raw.count - sent, 0)
                if n <= 0 { break }
                sent += n
            }
        }
    }
}
