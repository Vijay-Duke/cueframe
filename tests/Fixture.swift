import AppKit

let app = NSApplication.shared
let frame = NSRect(x: 100, y: 100, width: 640, height: 480)
let w = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
w.title = "Cueframe synthetic test window"
w.backgroundColor = NSColor.systemIndigo
let label = NSTextField(labelWithString: "Only this window should be captured")
label.textColor = .white
label.font = NSFont.systemFont(ofSize: 23, weight: .bold)
label.sizeToFit()
label.setFrameOrigin(NSPoint(x: 80, y: 224))
w.contentView?.addSubview(label)
w.orderFrontRegardless()
try String(w.windowNumber).write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { t in
    w.backgroundColor = w.backgroundColor == NSColor.systemIndigo ? .systemTeal : .systemIndigo
}
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(0) }
app.run()
