import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor final class Desktop: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let studio = Studio()
    let arguments: [String]
    var window: NSWindow!
    var item: NSStatusItem?
    var cleanup: Timer?
    init(_ args: [String]) { arguments = args }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let app = NSMenu()
        app.addItem(
            withTitle: "About Cueframe", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        app.addItem(withTitle: "Settings…", action: #selector(preferences), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Cueframe", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: "Quit Cueframe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        let file = NSMenu(title: "Window")
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = file
        NSApp.mainMenu = main
        let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        bar.button?.image = NSImage(systemSymbolName: "viewfinder.circle", accessibilityDescription: "Cueframe")
        let menu = NSMenu()
        menu.delegate = self
        bar.menu = menu
        item = bar
        let rect = CGRect(x: 0, y: 0, width: 1370, height: 805)
        window = NSWindow(
            contentRect: rect, styleMask: [.closable, .resizable, .miniaturizable, .titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = rgb(0x1c1d22)
        window.title = "Cueframe"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: StudioView(s: studio))
        window.setContentSize(rect.size)
        window.center()
        studio.window = window
        studio.show()
        studio.refresh()
        if arguments.first == "preview" && arguments.count > 1 {
            do { studio.load(try resolve(arguments[1])) } catch { studio.problem = error.localizedDescription }
        } else if let entry = studio.entries.first {
            studio.load(entry.url)
        } else if !arguments.contains("--record") {
            studio.sample()
        }
        if let path = option("--snapshot", in: arguments) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                guard let view = self.window.contentView,
                    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { fail("Unable to render review.") }
                view.cacheDisplay(in: view.bounds, to: rep)
                do {
                    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
                    exit(0)
                } catch { fail(error.localizedDescription) }
            }
            return
        }
        studio.bind()
        if arguments.contains("--record") { studio.record("display") }
        if arguments.contains("--iphone") { studio.record("device") }
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
            Task { await DeliveryQueue.shared.poll() }
        }
        maintenance()
        cleanup = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.maintenance() }
        }
    }
    func maintenance() {
        guard !studio.recording && studio.busy.isEmpty else { return }
        Task {
            try? clean(prefs.integer(forKey: "days"), false)
            let roots = (try? fm.contentsOfDirectory(at: library, includingPropertiesForKeys: nil)) ?? []
            for root in roots
            where root.lastPathComponent.hasPrefix("cue-") && root.file("unfinished.json").exists
                && !root.file("scrawl.json").exists
            {
                let attrs = try? root.file("unfinished.json").resourceValues(forKeys: [
                    .contentModificationDateKey
                ])
                if let d = attrs?.contentModificationDate, d.timeIntervalSinceNow < -60 {
                    try? await recover(root)
                }
            }
            studio.refresh()
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        studio.show()
        return true
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let address = urls.first, address.scheme == "cueframe" else { return }
        studio.show()
        guard prefs.bool(forKey: "links") else {
            studio.settings = true
            return
        }
        switch address.host {
        case "record-screen": studio.record("display")
        case "record-area": studio.record("region")
        case "record-window": studio.record("window")
        case "record-device": studio.record("device")
        case "open-settings": preferences()
        case "open-latest-capture": if let latest = captures().first { studio.load(latest) }
        default: break
        }
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ selector: Selector, _ data: String? = nil) {
            let row = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
            row.target = self
            row.representedObject = data
        }
        add(studio.recording ? "Finish recording" : "Record screen", #selector(record(_:)), "display")
        if !studio.recording {
            add("Record window…", #selector(record(_:)), "window")
            add("Record area…", #selector(record(_:)), "region")
            add("Record iPhone…", #selector(record(_:)), "device")
        }
        menu.addItem(.separator())
        add("Open Cueframe", #selector(openLibrary))
        for entry in studio.entries.prefix(5) {
            add(String(entry.title.prefix(48)), #selector(openRecent(_:)), entry.id)
        }
        menu.addItem(.separator())
        add("Settings…", #selector(preferences))
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @objc func preferences() {
        studio.show()
        studio.settings = true
    }
    @objc func openLibrary() {
        studio.refresh()
        studio.show()
    }
    @objc func openRecent(_ row: NSMenuItem) {
        if let path = row.representedObject as? String {
            studio.load(URL(fileURLWithPath: path))
            studio.show()
        }
    }
    @objc func record(_ row: NSMenuItem) { studio.record(row.representedObject as? String ?? "display") }
}
@MainActor func desktop(_ args: [String]) {
    let app = NSApplication.shared
    let delegate = Desktop(args)
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
