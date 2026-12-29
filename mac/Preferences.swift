import AVFoundation
import ServiceManagement
import SwiftUI

struct Preferences: View {
    @ObservedObject var s: Studio
    @AppStorage("voice") var voice = false
    @AppStorage("disablePaste") var disablePaste = false
    @AppStorage("recordMode") var mode = "display"
    @AppStorage("labels") var labels = false
    @AppStorage("autoCopy") var autoCopy = false
    @AppStorage("links") var links = false
    @AppStorage("compressPhone") var compressPhone = false
    @AppStorage("duck") var duck = false
    @AppStorage("days") var days = 0
    @AppStorage("mic") var mic = ""
    @AppStorage("locale") var locale = ""
    @AppStorage("hex") var hex = false
    @AppStorage("hexModel") var hexModel = ""
    @AppStorage("hexLanguage") var hexLanguage = ""
    @AppStorage("command") var command = ""
    @State var folder = library
    @State var note = ""
    @State var login = SMAppService.mainApp.status == .enabled
    @State var inputs = microphones()
    @State var access = [Bool]()
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Logo()
                Text("Cueframe settings").font(.title2.bold())
                Spacer()
                Button("Done") { s.settings = false }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 20).padding(.top, 18)
            Form {
                Section("Capture") {
                    Toggle("Launch at login", isOn: $login).onChange(of: login) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch { note = error.localizedDescription }
                    }
                    Picker("Record button and shortcut", selection: $mode) {
                        Text("Full screen").tag("display")
                        Text("Choose a window").tag("window")
                        Text("Select an area").tag("region")
                        Text("Recent area").tag("recent")
                        Text("Connected iPhone").tag("device")
                    }
                    KeyEditor(studio: s, name: "startKey", title: "Record or finish")
                    Toggle("Disable paste shortcut", isOn: $disablePaste).onChange(of: disablePaste) {
                        s.bind()
                    }
                    if !disablePaste { KeyEditor(studio: s, name: "pasteKey", title: "Paste latest") }
                    if !s.shortcutWarning.isEmpty { Text(s.shortcutWarning).foregroundStyle(.orange) }
                    Toggle("Copy brief after recording", isOn: $autoCopy)
                    Toggle("Lower playback volume during recording", isOn: $duck)
                    Toggle("Record microphone and transcribe", isOn: $voice)
                    if voice {
                        Picker("Microphone", selection: $mic) {
                            Text("System default").tag("")
                            ForEach(inputs, id: \.uniqueID) { d in Text(d.localizedName).tag(d.uniqueID) }
                        }
                        if !mic.isEmpty && !inputs.contains(where: { $0.uniqueID == mic }) {
                            Text("Input disconnected. Using system default.").foregroundStyle(.orange)
                        }
                        TextField("Speech locale", text: $locale, prompt: Text("System language"))
                        Toggle("Use local Hex with Apple Speech fallback", isOn: $hex)
                        if hex {
                            TextField("Hex model", text: $hexModel, prompt: Text("First ready model"))
                            TextField("Hex language", text: $hexLanguage, prompt: Text("en"))
                            Text("Hex receives a WAV file locally. Word times are estimated.").font(.caption)
                        } else {
                            TextField(
                                "Custom transcriber", text: $command,
                                prompt: Text("Optional absolute executable path"))
                            Text(
                                "A custom program receives your audio file path. Only use an executable you trust."
                            ).font(.caption)
                        }
                        Button("Prepare Apple speech model") {
                            Task {
                                note = "Checking language support…"
                                guard let choice = await SpeechModel.choose(preferred: locale) else {
                                    note = "Unsupported language."
                                    return
                                }
                                do {
                                    try await SpeechModel.install(choice) { _ in }
                                    note = "Speech model ready."
                                } catch { note = error.localizedDescription }
                            }
                        }
                    }
                }
                Section("Storage") {
                    Picker("Keep recordings", selection: $days) {
                        Text("Forever").tag(0)
                        Text("7 days, briefs for 30 days").tag(7)
                        Text("30 days, briefs for 90 days").tag(30)
                    }
                    Toggle("Compress new cabled iPhone videos after one minute", isOn: $compressPhone)
                    Text("Keeps a smaller HEVC version when possible and moves the original movie to Trash.")
                        .font(.caption)
                    Text(folder.path).font(.caption).textSelection(.enabled)
                    HStack {
                        Button("Change…") {
                            let p = NSOpenPanel()
                            p.canChooseDirectories = true
                            p.canChooseFiles = false
                            p.canCreateDirectories = true
                            if p.runModal() == .OK, let path = p.url {
                                prefs.set(path, forKey: "folder")
                                folder = library
                                s.refresh()
                            }
                        }
                        Button("Reset") {
                            prefs.removeObject(forKey: "folder")
                            folder = library
                            s.refresh()
                        }
                        Button("Show in Finder") { NSWorkspace.shared.open(library) }
                    }
                }
                Section("Privacy & Security") {
                    HStack {
                        Label("Drag Cueframe to the permission list", systemImage: "hand.draw")
                            .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                            .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                        Spacer()
                        Button("Reopen app") {
                            Task {
                                do {
                                    let config = NSWorkspace.OpenConfiguration()
                                    config.createsNewApplicationInstance = true
                                    if let url = s.url { config.arguments = ["preview", url.path] }
                                    _ = try await NSWorkspace.shared.openApplication(
                                        at: Bundle.main.bundleURL, configuration: config)
                                    NSApp.terminate(nil)
                                } catch { note = error.localizedDescription }
                            }
                        }.disabled(s.recording || !s.busy.isEmpty || s.pendingDelivery != nil)
                    }
                    Text(
                        "For Screen Recording or Accessibility, open Settings below. If access still shows as missing after you grant it, reopen the app."
                    ).font(.caption)
                    ForEach(0..<4, id: \.self) { i in
                        HStack {
                            Text(
                                [
                                    "Screen recording", "Microphone", "Accessibility for paste",
                                    "Camera for iPhone",
                                ][i])
                            Spacer()
                            if access.count == 4 && access[i] {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                            }
                            Button("Settings…") {
                                let name = ["ScreenCapture", "Microphone", "Accessibility", "Camera"][i]
                                NSWorkspace.shared.open(
                                    URL(
                                        string:
                                            "x-apple.systempreferences:com.apple.preference.security?Privacy_"
                                            + name)!)
                            }
                        }
                    }
                    Toggle("Include Accessibility labels for clicks and marks", isOn: $labels)
                    Text("Requires Accessibility. Control names may include private information.").font(
                        .caption)
                    Toggle("Allow cueframe:// capture links", isOn: $links)
                    Text("When enabled, other apps and websites can request a recording.").font(.caption)
                }
                Section("Agents and updates") {
                    HStack {
                        Button("Install CLI") {
                            do {
                                let bin = fm.homeDirectoryForCurrentUser.file(".local/bin")
                                try fm.createDirectory(at: bin, withIntermediateDirectories: true)
                                try fm.createSymbolicLink(
                                    at: bin.file("cueframe"), withDestinationURL: Bundle.main.executableURL!)
                                note = "Installed in ~/.local/bin."
                            } catch { note = error.localizedDescription }
                        }
                        Button("Copy skill command") {
                            copyBrief("npx skills add Vijay-Duke/cueframe")
                            note = "Command copied."
                        }
                        Link(
                            "Releases ↗",
                            destination: URL(string: "https://github.com/Vijay-Duke/cueframe/releases")!)
                    }
                    Button("Create a sample") {
                        s.settings = false
                        s.sample()
                    }
                }
            }.formStyle(.grouped)
            if !note.isEmpty { Text(note).padding(.bottom, 12) }
        }.frame(width: 540, height: 635).preferredColorScheme(.dark).task {
            while !Task.isCancelled {
                inputs = microphones()
                access = [
                    CGPreflightScreenCaptureAccess(),
                    AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, AXIsProcessTrusted(),
                    AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
                ]
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
