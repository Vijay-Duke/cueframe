import Carbon.HIToolbox
import SwiftUI

struct BindingKey: Equatable {
    let code: Int
    let modifiers: Int
    let label: String
    static func get(_ action: String) -> Self {
        if let row = prefs.dictionary(forKey: action), let code = row["code"] as? Int,
            let mods = row["mods"] as? Int, let label = row["label"] as? String
        {
            return Self(code: code, modifiers: mods, label: label)
        }
        let extra = prefs.bool(forKey: "extraModifier")
        return Self(
            code: action == "startKey" ? kVK_ANSI_S : kVK_ANSI_V,
            modifiers: optionKey | shiftKey | (extra ? controlKey : 0),
            label: (extra ? "⌃⌥⇧" : "⌥⇧") + (action == "startKey" ? "S" : "V"))
    }
    static func parse(_ event: NSEvent) -> Self? {
        let flags = event.modifierFlags
        guard !flags.intersection([.control, .option, .command]).isEmpty,
            let letter = event.charactersIgnoringModifiers?.uppercased(), letter.count == 1,
            letter.first?.isLetter == true || letter.first?.isNumber == true
        else { return nil }
        var mods = 0
        var title = ""
        for (flag, mask, symbol) in [
            (NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
            (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
        ] where flags.contains(flag) {
            mods |= mask
            title += symbol
        }
        if mods == cmdKey && "QZXCVWA".contains(letter) { return nil }
        return Self(code: Int(event.keyCode), modifiers: mods, label: title + letter)
    }
}

struct KeyEditor: View {
    @ObservedObject var studio: Studio
    let name: String
    let title: String
    @State var listening: Any?
    @State var note = ""
    @State var current: BindingKey?
    func stop() {
        if let listening { NSEvent.removeMonitor(listening) }
        listening = nil
    }
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Button(listening == nil ? (current ?? BindingKey.get(name)).label : "Press keys…") {
                    if listening != nil {
                        stop()
                        return
                    }
                    note = "Use a letter or number with ⌃, ⌥ or ⌘. Esc cancels."
                    listening = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                        if event.keyCode == kVK_Escape {
                            stop()
                            note = ""
                            return nil
                        }
                        guard let key = BindingKey.parse(event) else {
                            NSSound.beep()
                            return nil
                        }
                        let other = BindingKey.get(name == "startKey" ? "pasteKey" : "startKey")
                        guard key != other, HotKeys.shared.add(9, key.code, key.modifiers) else {
                            note = "Already in use. Try a different shortcut."
                            return nil
                        }
                        HotKeys.shared.remove(9)
                        stop()
                        prefs.set(["mods": key.modifiers, "code": key.code, "label": key.label], forKey: name)
                        current = key
                        studio.bind()
                        note = ""
                        return nil
                    }
                }
                Button("Reset") {
                    stop()
                    prefs.removeObject(forKey: name)
                    current = nil
                    studio.bind()
                    note = ""
                }
            }
            if !note.isEmpty { Text(note).font(.caption) }
        }.onDisappear { stop() }
    }
}
