import AVKit
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

func stamp(_ t: Int) -> String { String(format: "%d:%02d", t / 60000, t / 1000 % 60) }

struct Entry: Identifiable {
    let url: URL
    let title: String
    let detail: String
    let text: String
    var id: String { url.path }
    init?(_ folder: URL) {
        guard let doc = try? folder.file("scrawl.json").read(), let title = try? core("review", doc).str("text")
        else { return nil }
        self.url = folder
        self.title = title
        let date = Date(timeIntervalSince1970: doc.num("createdAtMs") / 1000)
        self.detail =
            "\(stamp(doc.int("durationMs")))  ·  "
            + (doc.obj("transcript").str("source") == "example"
                ? "Sample" : date.formatted(date: .abbreviated, time: .shortened))
        self.text = title + " " + doc.obj("transcript").str("text") + " " + doc.obj("target").str("app")
    }
}

@MainActor final class Studio: ObservableObject {
    @Published var entries = [Entry]()
    @Published var url: URL?
    @Published var doc: Object = [:]
    @Published var index = 0
    @Published var selected = Set<Int>()
    @Published var title = ""
    @Published var narration = true
    @Published var paths = true
    @Published var template = "Brief"
    @Published var query = ""
    @Published var marksOnly = false
    @Published var pinned = false
    @Published var busy = ""
    @Published var status = ""
    @Published var problem = ""
    @Published var preview = false
    @Published var settings = false
    @Published var full = false
    @Published var expanded = false
    @Published var player: AVPlayer?
    @Published var pendingDelivery: Task<Void, Never>?
    @Published var pendingSession = ""
    @Published var recording = false
    @Published var masks = [Int: [CGRect]]()
    @Published var masking = false
    @Published var shortcutWarning = ""
    weak var window: NSWindow?
    var recorder: Recorder?
    var toast: Task<Void, Never>?
    var frames: [Object] { doc.rows("keyframes") }
    var current: Object { frames.indices.contains(index) ? frames[index] : [:] }
    var shown: [Int] {
        let queryOptions: Object = ["query": query, "mark": marksOnly ? 1 : 0]
        return (try? core("review", doc, queryOptions)["times"] as? [Int]) ?? []
    }
    private var inferredTitle = ""
    var sharingTitle: String {
        if title == inferredTitle && (!narration || selected.count < frames.count) {
            return "Capture highlights"
        }
        return title
    }
    var brief: String {
        guard let url, !selected.isEmpty else { return "Choose one or more moments to copy." }
        let choices = selected.count == frames.count ? [] : selected.sorted()
        let options: Object = [
            "title": sharingTitle, "narration": narration, "path": paths ? url.path : "", "selected": choices,
            "template": template,
        ]
        return (try? agentText(doc, url, options)) ?? "Cannot build a brief for this capture."
    }
    var movie: URL? {
        guard let file = try? url?.child(doc.str("video")), file.exists else { return nil }
        return file
    }
    func message(_ text: String) {
        status = text
        toast?.cancel()
        toast = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { status = "" }
        }
    }
    func jump(_ n: Int) {
        guard frames.indices.contains(n) else { return }
        index = n
        if let player {
            player.seek(
                to: CMTime(value: Int64(max(0, current.int("t") - doc.int("videoOffsetMs"))), timescale: 1000),
                toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }
    func togglePlayer() {
        if let player {
            player.pause()
            self.player = nil
        } else if let movie {
            player = AVPlayer(url: movie)
            jump(index)
            player?.play()
        }
    }
    func image(_ f: Object, original: Bool = false) -> URL? {
        guard let url else { return nil }
        if original, let file = try? url.child("frames-full/" + (f.str("file") as NSString).lastPathComponent),
            file.exists
        {
            return file
        }
        return try? url.child(f.str("file"))
    }
    func load(_ root: URL) {
        do {
            let input = try root.file("scrawl.json").read()
            let name = try core("review", input).str("text")
            guard !input.rows("keyframes").isEmpty else { throw HelperError("No frames found.") }
            player?.pause()
            player = nil
            masks.removeAll()
            url = root
            doc = input
            title = name
            inferredTitle =
                input.str("note").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? name : ""
            pinned = root.file(".pinned").exists
            query = ""
            full = false
            marksOnly = false
            preview = false
            selected = Set(frames.map { $0.int("index") })
            index = frames.lastIndex(where: { $0.str("reason") == "mark" }) ?? 0
            if !entries.contains(where: { $0.url == root }), let item = Entry(root) {
                entries.insert(item, at: 0)
            }
        } catch { problem = error.localizedDescription }
    }
    func refresh() { entries = captures().compactMap(Entry.init) }
    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    func work(_ text: String, _ task: @escaping () async throws -> URL?) {
        guard busy.isEmpty, !recording else { return }
        busy = text
        Task {
            defer { busy = "" }
            do {
                if let u = try await task() {
                    refresh()
                    load(u)
                }
            } catch { problem = error.localizedDescription }
        }
    }
    func sample() {
        work("Building the example…") {
            let root = try newBundle()
            _ = try await demo(root)
            return root
        }
    }
    func open() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.message = "Open a .scrawl folder or import a video."
        guard panel.runModal() == .OK, let u = panel.url else { return }
        if u.hasDirectoryPath {
            load(u)
            return
        }
        work("Importing video…") {
            let dest = try newBundle()
            let log = u.deletingPathExtension().appendingPathExtension("json")
            _ = try await importMovie(u, log.exists ? log : nil, dest)
            return dest
        }
    }
    func saveMovie(_ zoom: Bool) {
        guard let url else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = [.mpeg4Movie]
        p.nameFieldStringValue = "Cueframe-\(nowMs()).mp4"
        guard p.runModal() == .OK, let out = p.url else { return }
        let data = doc
        work("Rendering movie…") {
            try await exportMovie(url, data, out, zoom ? ["--zoom"] : [])
            NSWorkspace.shared.activateFileViewerSelecting([out])
            return nil
        }
    }
    func protect() {
        guard let url else { return }
        do {
            try pin(url, !pinned)
            pinned.toggle()
            message(pinned ? "Protected from cleanup" : "Protection removed")
        } catch { problem = error.localizedDescription }
    }
    func copy(_ image: Bool = false) {
        guard !selected.isEmpty else { return }
        guard image, let url else {
            copyBrief(brief)
            message("Brief copied")
            return
        }
        do {
            let data = try selectedSheet(url, doc, selected, masks)
            copyBrief(brief)
            guard NSPasteboard.general.setData(data, forType: .png) else {
                throw HelperError("Brief copied. Could not attach the contact sheet.")
            }
            message("Brief and selected frames copied")
        } catch { problem = error.localizedDescription }
    }
    func pasteLatest() {
        guard let latest = captures().first, let data = try? latest.file("scrawl.json").read(),
            let text = try? agentText(data, latest)
        else { return }
        copyBrief(text, image: try? latest.child("contact-sheet.png"))
        guard AXIsProcessTrusted() else {
            show()
            problem = "Brief copied. Allow Accessibility in System Settings for automatic paste."
            return
        }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }
    }
    func bind() {
        let keys = HotKeys.shared
        let start = BindingKey.get("startKey")
        let paste = BindingKey.get("pasteKey")
        keys.remove(1)
        keys.remove(2)
        keys.remove(5)
        let first = keys.add(1, start.code, start.modifiers)
        let second = prefs.bool(forKey: "disablePaste") || keys.add(2, paste.code, paste.modifiers)
        let still = keys.add(5, kVK_ANSI_4, optionKey | shiftKey)
        shortcutWarning =
            !first || !second
            ? "Shortcut in use. Choose another in Settings."
            : (still ? "" : "Screenshot shortcut unavailable. Use the Record menu.")
        keys.action = { [weak self] code in
            guard let self else { return }
            switch code {
            case 1: self.record(prefs.string(forKey: "recordMode") ?? "display")
            case 2: self.pasteLatest()
            case 3: self.recorder?.stop(true)
            case 4: self.recorder?.undo()
            case 5: if self.recorder == nil { self.record("region", still: true) }
            default: break
            }
        }
    }
    func cancelSend() {
        pendingDelivery?.cancel()
        pendingDelivery = nil
        message("Delivery cancelled")
    }
    func record(_ mode: String, still: Bool = false) {
        if pendingDelivery != nil { cancelSend() }
        if let recorder {
            recorder.stop(false)
            return
        }
        guard busy.isEmpty else { return }
        player?.pause()
        player = nil
        settings = false
        if mode == "device" {
            work("Waiting for iPhone…") {
                let root = try await phoneMovie(nil)
                if prefs.bool(forKey: "compressPhone") {
                    Task { [weak self] in
                        try? await Task.sleep(for: .seconds(60))
                        guard prefs.bool(forKey: "compressPhone"), let self, self.busy.isEmpty, !self.recording,
                            self.player == nil
                        else { return }
                        do {
                            if try await compressPhone(root), self.url == root {
                                self.doc = try root.file("scrawl.json").read()
                                self.message("iPhone movie compressed")
                            }
                        } catch { self.message("Original retained. " + error.localizedDescription) }
                    }
                }
                return root
            }
            return
        }
        recording = true
        let session = Recorder()
        recorder = session
        session.chooseTarget = { [weak self, weak session] target in
            guard let self, let session, session.started, !session.stopping else { return }
            session.onComplete = { [weak self] result in
                guard let self else { return }
                self.recorder = nil
                self.recording = false
                if case .failure(let error) = result {
                    self.show()
                    self.problem = error.localizedDescription
                    return
                }
                if target == "device" { self.show() }
                self.record(target)
            }
            session.stop(true)
        }
        session.onComplete = { [weak self] result in
            guard let self else { return }
            let destination = self.recorder?.pageSession
            self.recording = false
            self.recorder = nil
            self.show()
            switch result {
            case .success(let root):
                if let root {
                    self.refresh()
                    self.load(root)
                    if prefs.bool(forKey: "autoCopy") { self.copy() }
                    if let destination {
                        self.pendingDelivery = Task { [weak self] in
                            try? await Task.sleep(for: .seconds(5))
                            guard !Task.isCancelled, let self else { return }
                            self.pendingDelivery = nil
                            do {
                                let state = try await DeliveryQueue.shared.send(
                                    root, ["--session", destination, "--retry"])
                                self.message(state)
                            } catch { self.problem = error.localizedDescription }
                        }
                        self.pendingSession = destination
                    }
                }
            case .failure(let error): self.problem = error.localizedDescription
            }
        }
        window?.orderOut(nil)
        Task {
            do {
                while NSEvent.modifierFlags.contains(.shift) { try await Task.sleep(for: .milliseconds(25)) }
                try await session.begin(mode: mode, mic: !still && prefs.bool(forKey: "voice"), still: still)
            } catch { session.onComplete(.failure(error)) }
        }
    }
}
