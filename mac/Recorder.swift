import AVFoundation
import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI

func microphones() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(
        deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
    ).devices
}
func displayAtPointer() -> NSScreen {
    NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.screens[0]
}
func flip(_ rect: CGRect) -> CGRect {
    CGRect(
        x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY, width: rect.width,
        height: rect.height)
}

final class HotKeys {
    static let shared = HotKeys()
    var handler: EventHandlerRef?
    var keys: [Int: EventHotKeyRef] = [:]
    var action: (Int) -> Void = { _ in }
    init() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                var key = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &key)
                if key.signature == 0x4355_4546 { HotKeys.shared.action(Int(key.id)) }
                return noErr
            }, 1, &spec, nil, &handler)
    }
    func remove(_ id: Int) {
        if let ref = keys.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
    }
    @discardableResult func add(_ id: Int, _ code: Int, _ modifiers: Int) -> Bool {
        remove(id)
        var key: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x4355_4546, id: UInt32(id)),
            GetApplicationEventTarget(), 0, &key)
        keys[id] = key
        return status == noErr
    }
}

final class PickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
final class RegionView: NSView {
    var origin: CGPoint?
    var box = CGRect.zero
    var completion: (CGRect?) -> Void = { _ in }
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
        guard let start = origin else { return }
        let p = event.locationInWindow
        box = CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y).standardized.integral
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        completion(box.width >= 24 && box.height >= 24 ? window?.convertToScreen(box) : nil)
    }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { completion(nil) } }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.46).setFill()
        bounds.fill()
        box.fill(using: .clear)
        NSColor.white.setStroke()
        NSBezierPath(rect: box).stroke()
        let text =
            box == .zero
            ? "Drag to select an area    ·    Esc to cancel" : "\(Int(box.width)) × \(Int(box.height))"
        (text as NSString).draw(
            at: CGPoint(x: bounds.midX - 180, y: bounds.maxY - 96),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 19, weight: .semibold), .foregroundColor: NSColor.white,
            ])
    }
}
@MainActor func selectRegion(_ screen: NSScreen) async -> CGRect? {
    let panel = PickerPanel(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .screenSaver
    let view = RegionView(frame: CGRect(origin: .zero, size: screen.frame.size))
    panel.contentView = view
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(view)
    defer { panel.orderOut(nil) }
    return await withCheckedContinuation { reply in
        view.completion = { [weak view] box in
            view?.completion = { _ in }
            reply.resume(returning: box)
        }
    }
}

final class Overlay: NSView {
    override var isFlipped: Bool { true }
    var ink = [Object]()
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.setStrokeColor(inkRed.withAlphaComponent(0.8).cgColor)
        ctx.setLineWidth(4)
        ctx.stroke(bounds)
        paint(ctx, ink, [], bounds.width, bounds.height)
    }
}

struct CapsuleView: View {
    let start: Date
    let finish: () -> Void
    let cancel: () -> Void
    let mark: () -> Void
    let choose: ((String) -> Void)?
    @State var targets = true
    var body: some View {
        HStack(spacing: 14) {
            if targets, let choose {
                ForEach(["region", "window", "display", "device"], id: \.self) { target in
                    Button(
                        ["region": "Area", "window": "Window", "display": "Screen", "device": "iPhone"][target]!
                    ) { choose(target) }
                    .help("Discard this start and switch recording target")
                }
            }
            Circle().fill(.red).frame(width: 10, height: 10)
            Text(start, style: .timer).monospacedDigit().frame(width: 62)
            Button(action: mark) { Image(systemName: "flag.fill") }.help("Mark this moment")
            Button(action: cancel) { Image(systemName: "xmark") }.help("Cancel recording")
            Button("Finish", action: finish).padding(.horizontal, 12).padding(.vertical, 6).background(
                .white, in: Capsule()
            ).foregroundStyle(.black)
        }.buttonStyle(.plain).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 17).frame(height: 48).background(Color(white: 0.10), in: Capsule()).task {
                try? await Task.sleep(for: .milliseconds(3500))
                withAnimation { targets = false }
            }
    }
}

@MainActor final class Recorder: NSObject, SCRecordingOutputDelegate, SCStreamDelegate {
    var stream: SCStream?
    var output: SCRecordingOutput?
    var root: URL!
    var doc: Object = [:]
    var rect = CGRect.zero
    var start: TimeInterval = 0
    var started = false, stopping = false, cancelled = false, ended = false
    var monitor: Any?, timer: Timer?, capsule: NSPanel?, overlay: NSPanel?, ink: Overlay?
    var strokes = [Object](), events = [Object](), flags = [Int](), cursor = [[Double]]()
    var snapshots = [Object]()
    var previousWindows = [Object]()
    var sampledAt = -2000
    var current = [Int](), strokeStart = 0, lastMove = 0, lastSave = 0, lastApp = ""
    var down: (CGPoint, Int)?
    var pageSession: String?
    var chooseTarget: ((String) -> Void)?
    var onComplete: (Result<URL?, Error>) -> Void = { _ in }
    var playback: Pipe?
    var elapsed: Int { max(0, Int((ProcessInfo.processInfo.systemUptime - start) * 1000)) }

    @MainActor func begin(
        mode: String, windowID: String? = nil, out: String? = nil, mic: Bool = true, seconds: Double? = nil,
        still: Bool = false
    ) async throws {
        guard !NSScreen.screens.isEmpty else { throw HelperError("Connect a display first.") }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            throw HelperError("Allow Screen Recording in Privacy & Security, then reopen Cueframe.")
        }
        if mic, !(await microphoneAllowed()) {
            throw HelperError("Allow microphone access or switch off narration.")
        }
        let screen = displayAtPointer()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw HelperError("Display disconnected.")
        }
        let cfg = SCStreamConfiguration()
        let filter: SCContentFilter
        var name = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Screen"
        rect = screen.frame
        if mode == "window" {
            let windows = content.windows.filter {
                $0.windowLayer == 0 && $0.owningApplication?.processID != getpid() && $0.frame.width > 50
                    && $0.frame.height > 50
            }
            var choice: SCWindow?
            if let filter = windowID, !filter.isEmpty {
                if let id = UInt32(filter) {
                    choice = windows.first { $0.windowID == id }
                } else {
                    choice = windows.first { win in
                        (win.title ?? "").localizedCaseInsensitiveContains(filter)
                            || (win.owningApplication?.applicationName ?? "").localizedCaseInsensitiveContains(
                                filter)
                    }
                }
            }
            if windowID == nil && !windows.isEmpty {
                let alert = NSAlert()
                alert.messageText = "Record a window"
                let popup = NSPopUpButton(frame: CGRect(x: 0, y: 0, width: 420, height: 30))
                for w in windows {
                    popup.menu?.addItem(
                        withTitle:
                            "\(w.owningApplication?.applicationName ?? "App")  —  \(w.title ?? "")  ·  \(w.windowID)",
                        action: nil, keyEquivalent: "")
                }
                popup.selectItem(at: 0)
                alert.accessoryView = popup
                alert.addButton(withTitle: "Record")
                alert.addButton(withTitle: "Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else {
                    onComplete(.success(nil))
                    return
                }
                choice = windows[popup.indexOfSelectedItem]
            }
            guard let win = choice else { throw HelperError("No matching window.") }
            filter = SCContentFilter(desktopIndependentWindow: win)
            rect = flip(win.frame)
            name = win.owningApplication?.applicationName ?? "Window"
            cfg.ignoreShadowsSingleWindow = true
        } else {
            let own = content.applications.filter { $0.processID == getpid() }
            filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
            if mode == "region" || mode == "recent" {
                let key = "area-\(display.displayID)"
                var choice: CGRect?
                if mode == "recent", let saved = prefs.string(forKey: key) {
                    let box = NSRectFromString(saved)
                    if box.width >= 24 && box.height >= 24 && screen.frame.contains(box) { choice = box }
                }
                if choice == nil { choice = await selectRegion(screen) }
                guard let box = choice else {
                    onComplete(.success(nil))
                    return
                }
                prefs.set(NSStringFromRect(box), forKey: key)
                rect = box
                cfg.sourceRect = CGRect(
                    x: rect.minX - screen.frame.minX, y: screen.frame.maxY - rect.maxY, width: rect.width,
                    height: rect.height)
            }
        }
        let scale = min(screen.backingScaleFactor, 3840 / max(rect.width, rect.height))
        cfg.width = max(2, Int(rect.width * scale / 2) * 2)
        cfg.height = max(2, Int(rect.height * scale / 2) * 2)
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        cfg.showsCursor = true
        cfg.captureMicrophone = mic
        if mic, let uid = prefs.string(forKey: "mic"), microphones().contains(where: { $0.uniqueID == uid }) {
            cfg.microphoneCaptureDeviceID = uid
        }
        root = try newBundle(out)
        doc = base(root, mode == "recent" ? "region" : mode, name, Int(rect.width), Int(rect.height), 0)
        var target = doc.obj("target")
        target["displayId"] = display.displayID
        target["frame"] = [
            "x": flip(rect).minX, "y": flip(rect).minY, "width": rect.width, "height": rect.height,
            "scale": scale,
        ]
        doc["target"] = target
        if still {
            cfg.captureMicrophone = false
            cfg.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            doc.removeValue(forKey: "video")
            doc["durationMs"] = 1
            doc["note"] = name + " screenshot"
            doc["keyframes"] = try core("build", doc).rows("keyframes")
            try fm.createDirectory(at: root.file("frames"), withIntermediateDirectories: false)
            try writePNG(image, root.file("frames/frame-01.png"))
            try sheet([image], root.file("contact-sheet.png"))
            try agentText(doc, root).write(to: root.file("summary.md"), atomically: true, encoding: .utf8)
            try root.file("scrawl.json").write(doc)
            onComplete(.success(root))
            return
        }
        try root.file("unfinished.json").write(doc)
        let conf = SCRecordingOutputConfiguration()
        conf.outputURL = root.file("recording.mp4")
        let recording = SCRecordingOutput(configuration: conf, delegate: self)
        let capture = SCStream(filter: filter, configuration: cfg, delegate: self)
        stream = capture
        output = recording
        try capture.addRecordingOutput(recording)
        start = ProcessInfo.processInfo.systemUptime
        try await capture.startCapture()
        guard !ended else { return }
        started = true
        sampleWindows(0)
        showOverlay(screen)
        if prefs.bool(forKey: "duck") {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = Bundle.main.executableURL
            process.arguments = ["_volume", "35"]
            process.standardInput = pipe
            try? process.run()
            playback = pipe
        }
        if let seconds { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.stop(false) } }
    }
    private func microphoneAllowed() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    func showOverlay(_ screen: NSScreen) {
        let panel = NSPanel(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = Overlay(frame: CGRect(origin: .zero, size: rect.size))
        panel.contentView = view
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.orderFrontRegardless()
        overlay = panel
        ink = view
        let width: CGFloat = chooseTarget == nil ? 296 : 580
        let frame = CGRect(
            x: screen.visibleFrame.midX - width / 2, y: screen.visibleFrame.maxY - 64, width: width, height: 52)
        let pill = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        pill.isOpaque = false
        pill.hidesOnDeactivate = false
        pill.backgroundColor = .clear
        pill.level = .screenSaver
        pill.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        pill.contentView = NSHostingView(
            rootView: CapsuleView(
                start: Date(), finish: { [weak self] in self?.stop(false) },
                cancel: { [weak self] in self?.stop(true) },
                mark: { [weak self] in
                    if let self { self.flags.append(self.elapsed) }
                }, choose: chooseTarget))
        if chooseTarget != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.7) { [weak pill] in
                pill?.setFrame(
                    CGRect(x: frame.midX - 148, y: frame.minY, width: 296, height: 52), display: true)
            }
        }
        pill.orderFrontRegardless()
        capsule = pill
        HotKeys.shared.add(3, kVK_Escape, 0)
        HotKeys.shared.add(4, kVK_ANSI_Z, cmdKey)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .scrollWheel,
        ]) { [weak self] event in self?.handle(event) }
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func position() -> CGPoint? {
        let p = NSEvent.mouseLocation
        guard rect.contains(p), capsule?.frame.contains(p) != true else { return nil }
        return CGPoint(x: (p.x - rect.minX) / rect.width, y: (rect.maxY - p.y) / rect.height)
    }
    func stroke(_ pts: [Int], _ start: Int, _ t: Int, annotating: Bool = false) -> Object {
        var row: Object = ["fw": Int(rect.width), "fh": Int(rect.height), "t0": start, "t1": t, "pts": pts]
        if pts.count >= 2 && annotating {
            row["on"] = controlLabel(CGPoint(x: Double(pts[0]) / 10000, y: Double(pts[1]) / 10000))
        }
        return row
    }
    func controlLabel(_ point: CGPoint) -> String {
        guard prefs.bool(forKey: "labels"), AXIsProcessTrusted() else { return "" }
        var element: AXUIElement?
        let system = AXUIElementCreateSystemWide()
        let frame = flip(rect)
        AXUIElementSetMessagingTimeout(system, 0.05)
        guard
            AXUIElementCopyElementAtPosition(
                system, Float(frame.minX + point.x * rect.width),
                Float(frame.minY + point.y * rect.height), &element) == .success,
            let element
        else { return "" }
        AXUIElementSetMessagingTimeout(element, 0.05)
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
                let name = value as? String, !name.isEmpty
            {
                return String(name.prefix(100)).replacingOccurrences(of: "\n", with: " ")
            }
        }
        return ""
    }
    func handle(_ e: NSEvent) {
        guard let p = position() else {
            down = nil
            return
        }
        let t = elapsed
        if t - sampledAt > 100 { sampleWindows(t) }
        switch e.type {
        case .scrollWheel:
            if let last = events.last, last.str("kind") == "scroll", t - last.int("t") < 150 { return }
            events.append([
                "t": t, "kind": "scroll", "x": p.x, "y": p.y, "dx": e.scrollingDeltaX, "dy": e.scrollingDeltaY,
            ])
        case .leftMouseDown, .rightMouseDown: down = (p, t)
        default:
            guard let (q, time) = down else { return }
            down = nil
            let dist = hypot((q.x - p.x) * rect.width, (q.y - p.y) * rect.height)
            if e.modifierFlags.contains(.shift) {
                if dist < 12 && t - time < 1000 && current.count <= 3 {
                    var s = stroke([Int(p.x * 10000), Int(p.y * 10000), 0], time, t, annotating: true)
                    s["pin"] = strokes.filter { $0["pin"] != nil }.count + 1
                    strokes.append(s)
                    current.removeAll()
                }
            } else if dist > 12 {
                events.append(["kind": "drag", "t": time, "t1": t, "x0": q.x, "y0": q.y, "x1": p.x, "y1": p.y])
            } else {
                events.append([
                    "kind": "click", "label": controlLabel(p), "t": time, "x": p.x, "y": p.y,
                    "button": e.type == .rightMouseUp ? "right" : "left",
                ])
            }
        }
    }
    func closeStroke() {
        if current.count >= 6 { strokes.append(stroke(current, strokeStart, elapsed, annotating: true)) }
        current.removeAll()
    }
    func undo() {
        if !current.isEmpty { current.removeAll() } else { _ = strokes.popLast() }
    }
    func sampleWindows(_ t: Int) {
        guard doc.obj("target").str("mode") == "display" else { return }
        sampledAt = t
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [Object] else { return }
        let display = flip(rect)
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var top = false
        var windows = [Object]()
        for item in list {
            let pid = Int32(item.int("kCGWindowOwnerPID"))
            guard pid != getpid(), item.int("kCGWindowLayer") == 0, item.num("kCGWindowAlpha") > 0.05 else {
                continue
            }
            let b = item.obj("kCGWindowBounds")
            let box = CGRect(x: b.num("X"), y: b.num("Y"), width: b.num("Width"), height: b.num("Height"))
            guard display.intersects(box), box.width >= 60, box.height >= 60 else { continue }
            let bounds = [
                Int(box.minX - display.minX), Int(box.minY - display.minY), Int(box.width), Int(box.height),
            ]
            let active = pid == front && !top
            if active { top = true }
            windows.append([
                "id": item.int("kCGWindowNumber"), "app": item.str("kCGWindowOwnerName"), "layer": 0,
                "bounds": bounds, "frontmost": active,
            ])
        }
        if !NSArray(array: previousWindows).isEqual(to: windows) {
            snapshots.append(["t": t, "windows": windows])
            previousWindows = windows
        }
    }
    func tick() {
        let t = elapsed
        if let p = position() {
            if t - lastMove >= 67 {
                if cursor.last?[1] != p.x || cursor.last?[2] != p.y { cursor.append([Double(t), p.x, p.y]) }
                lastMove = t
            }
            if NSEvent.modifierFlags.contains(.shift) && !NSEvent.modifierFlags.contains(.command) {
                let x = Int(p.x * 10000)
                let y = Int(p.y * 10000)
                if current.isEmpty {
                    strokeStart = t
                    current = [x, y, 0]
                } else if abs(current[current.count - 3] - x) + abs(current[current.count - 2] - y) > 12 {
                    if NSEvent.modifierFlags.contains(.option) { current = Array(current.prefix(3)) }
                    current += [x, y, t - strokeStart]
                }
            } else {
                closeStroke()
            }
        } else {
            closeStroke()
        }
        let visible = strokes.suffix(8).filter { t - $0.int("t1") < 1300 }
        ink?.ink = visible + (current.isEmpty ? [] : [stroke(current, strokeStart, t)])
        ink?.needsDisplay = true
        if t - sampledAt >= (t - lastMove < 500 ? 500 : 2000) { sampleWindows(t) }
        if t - lastSave > 2000 {
            lastSave = t
            let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
            if app != lastApp {
                events.append(["kind": "app_change", "t": t, "app": app])
                lastApp = app
            }
            checkpoint()
        }
    }
    func checkpoint() {
        doc["events"] = events
        doc["strokes"] = strokes
        doc["flags"] = flags
        doc["cursor"] = cursor
        doc["windows"] = snapshots
        doc["durationMs"] = elapsed
        try? root.file("unfinished.json").write(doc)
    }
    func stop(_ cancel: Bool) {
        guard started, !stopping, !ended, cancel || elapsed > 400 else { return }
        stopping = true
        cancelled = cancel
        if !cancel, chooseTarget != nil, doc.obj("target").str("mode") == "display" {
            pageSession = DevPage.activeBrowser()
        }
        closeStroke()
        checkpoint()
        hide()
        Task { @MainActor in
            do { try await stream?.stopCapture() } catch { complete(error) }
        }
    }
    func hide() {
        timer?.invalidate()
        timer = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        capsule?.orderOut(nil)
        overlay?.orderOut(nil)
        HotKeys.shared.remove(3)
        HotKeys.shared.remove(4)
        try? playback?.fileHandleForWriting.close()
        playback = nil
    }
    func complete(_ error: Error? = nil) {
        guard !ended else { return }
        ended = true
        hide()
        if let error {
            onComplete(.failure(error))
            return
        }
        if cancelled {
            try? fm.trashItem(at: root, resultingItemURL: nil)
            onComplete(.success(nil))
            return
        }
        if !stopping { checkpoint() }
        let folder = root!
        let data = doc
        Task.detached {
            do {
                var capture = data
                capture["durationMs"] = try await Media.probe(folder.file("recording.mp4")).int("durationMs")
                let ready = await attachAudio(folder, capture)
                _ = try finish(folder, ready)
                DispatchQueue.main.async { self.onComplete(.success(folder)) }
            } catch { DispatchQueue.main.async { self.onComplete(.failure(error)) } }
        }
    }
    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        DispatchQueue.main.async { self.complete() }
    }
    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        DispatchQueue.main.async { self.complete(error) }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { self.complete(error) }
    }
}
