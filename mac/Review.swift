import AVKit
import AppKit
import ServiceManagement
import SwiftUI

let baseColor = Color(nsColor: rgb(0x16171b))
let panelColor = Color(nsColor: rgb(0x1c1d22))
let accent = Color(nsColor: rgb(0x83efd3))
let muted = Color(nsColor: rgb(0xa5a6b4))
let line = Color.white.opacity(0.095)

struct Logo: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(accent)
            Image(systemName: "viewfinder").font(.system(size: 23, weight: .bold))
            Image(systemName: "play.fill").font(.system(size: 10, weight: .black))
        }.foregroundStyle(baseColor).frame(width: 36, height: 36)
    }
}
struct Picture: View {
    let url: URL?
    var body: some View {
        if let url, let image = NSImage(contentsOf: url) {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            ContentUnavailableView("Frame unavailable", systemImage: "photo")
        }
    }
}
struct IconButton: View {
    let icon: String
    let title: String
    let action: () -> Void
    init(_ icon: String, _ title: String, _ action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}
struct StudioView: View {
    @ObservedObject var s: Studio
    @State private var search = ""
    @AppStorage("voice") private var voice = false
    @State private var before: Int?
    @State private var split: CGFloat = 0.5
    @AppStorage("recordMode") var mode = "display"
    var body: some View {
        HStack(spacing: 0) {
            if !s.expanded {
                libraryPane.frame(width: 224).background(panelColor)
                line.frame(width: 1)
            }
            VStack(spacing: 0) {
                if s.url != nil {
                    toolbar
                    line.frame(height: 1)
                    HStack(spacing: 0) {
                        stage
                        if !s.expanded {
                            line.frame(width: 1)
                            moments.frame(width: 302).background(panelColor)
                        }
                    }
                } else {
                    Spacer()
                    Logo().scaleEffect(1.6).padding(.bottom, 28)
                    Text("Show the exact moment").font(.largeTitle.bold())
                    Text("Record your screen, hold Shift to draw, then copy a brief for your agent.")
                        .foregroundStyle(muted).padding()
                    Button("Try the sample recording") { s.sample() }.controlSize(.large)
                    Spacer()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(minWidth: 1080, minHeight: 675)
            .background(baseColor)
            .foregroundStyle(Color.white)
            .tint(accent)
            .preferredColorScheme(.dark)
            .overlay(alignment: .top) {
                if s.pendingDelivery != nil {
                    HStack {
                        Text("Sending full recording brief to " + s.pendingSession + " in 5s").lineLimit(1)
                        Button("Cancel") { s.cancelSend() }.keyboardShortcut(.cancelAction)
                    }.padding(12).background(.regularMaterial, in: Capsule()).padding(.top, 8)
                }
            }
            .overlay(alignment: .bottom) {
                if !s.status.isEmpty || !s.busy.isEmpty {
                    HStack {
                        if !s.busy.isEmpty {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                        }
                        Text(s.busy.isEmpty ? s.status : s.busy).fontWeight(.medium)
                    }.padding(.vertical, 12).padding(.horizontal, 18).background(
                        .regularMaterial, in: Capsule()
                    ).shadow(radius: 10).padding(.bottom, 20)
                }
            }
            .sheet(isPresented: $s.settings) { Preferences(s: s) }
            .sheet(isPresented: $s.masking) { MaskEditor(s: s) }
            .sheet(isPresented: $s.preview) { briefPreview }
            .alert(
                "Cueframe",
                isPresented: Binding(get: { !s.problem.isEmpty }, set: { if !$0 { s.problem = "" } })
            ) {
                Button("OK") { s.problem = "" }
            } message: {
                Text(s.problem)
            }
            .onChange(of: s.url) { before = nil }
            .onExitCommand {
                before = nil
                s.expanded = false
            }
    }
    var libraryPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Logo()
                Text("Cueframe").font(.system(size: 21, weight: .bold)).tracking(-0.6)
            }.padding(.bottom, 28)
            HStack(spacing: 0) {
                Button {
                    s.record(mode)
                } label: {
                    HStack {
                        Image(systemName: "record.circle")
                        Text("Record").bold()
                        Spacer()
                        Text(BindingKey.get("startKey").label).font(.caption.weight(.medium))
                    }
                    .padding(.leading, 11).padding(.trailing, 8).frame(height: 39).contentShape(Rectangle())
                }
                Color.black.opacity(0.15).frame(width: 1, height: 22)
                Menu {
                    Button("Full screen") { s.record("display") }
                    Button("Window…") { s.record("window") }
                    Button("Select area…") { s.record("region") }
                    Button("Recent area") { s.record("recent") }
                    Button("Connected iPhone…") { s.record("device") }
                    Divider()
                    Button("Screenshot area…    ⌥⇧4") { s.record("region", still: true) }
                    Button("Screenshot window…") { s.record("window", still: true) }
                    Button("Screenshot screen") { s.record("display", still: true) }
                } label: {
                    Image(systemName: "chevron.down").frame(width: 33, height: 39)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(
                    "Choose what to record")
            }.buttonStyle(.plain).background(accent, in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(
                baseColor
            ).disabled(!s.busy.isEmpty)
            if !s.shortcutWarning.isEmpty {
                Text(s.shortcutWarning).font(.caption).foregroundStyle(.orange).padding(.top, 8)
            }
            Button {
                s.open()
            } label: {
                Label("Open or import", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).frame(
                    height: 36
                ).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain).padding(.top, 8).keyboardShortcut("o")
            Toggle(isOn: $voice) {
                Label(voice ? "Narration on" : "Microphone off", systemImage: voice ? "mic.fill" : "mic.slash")
                    .foregroundStyle(voice ? accent : muted)
            }.toggleStyle(.switch).controlSize(.small).padding(.top, 15)
            HStack {
                Text("LIBRARY").font(.caption.bold()).tracking(1.4)
                Spacer()
                Text("\(s.entries.count)").monospacedDigit()
            }.foregroundStyle(muted).padding(.top, 24).padding(.bottom, 12)
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("Search captures", text: $search).textFieldStyle(.plain)
            }.foregroundStyle(muted).padding(9).background(baseColor, in: RoundedRectangle(cornerRadius: 8))
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(
                        s.entries.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) }
                    ) { entry in
                        let active = s.url == entry.url
                        Button {
                            s.load(entry.url)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(entry.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.leading).lineSpacing(2)
                                Text(entry.detail).font(.system(size: 11)).foregroundStyle(
                                    active ? accent : muted)
                            }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    active ? accent.opacity(0.105) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        }.buttonStyle(.plain)
                    }
                }.padding(.vertical, 10)
            }
            Spacer(minLength: 0)
            Text("⇧  Draw    ·    ⇧ click  Pin").font(.caption).foregroundStyle(muted).padding(.bottom, 14)
            line.frame(height: 1)
            HStack {
                Button {
                    s.settings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }.buttonStyle(.plain).keyboardShortcut(",")
                Spacer()
                IconButton("folder", "Open library folder") { NSWorkspace.shared.open(library) }
            }.padding(.top, 12)
        }.padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 14)
    }

    var toolbar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(s.title).font(.system(size: 19, weight: .semibold)).lineLimit(1).help(s.title)
                HStack(spacing: 7) {
                    Text(s.doc.obj("target").str("app"))
                    Text("·")
                    Text(stamp(s.doc.int("durationMs")))
                    Text("·")
                    Text("\(s.frames.count) frames")
                    if s.doc.obj("transcript").str("source") == "example" {
                        Text("SAMPLE").font(.system(size: 10, weight: .bold)).tracking(0.7).foregroundStyle(
                            accent)
                    }
                }.font(.system(size: 12)).foregroundStyle(muted).lineLimit(1)
            }
            Spacer()
            IconButton(s.pinned ? "pin.fill" : "pin", "Protect from cleanup") { s.protect() }.foregroundStyle(
                s.pinned ? accent : .white)
            IconButton("folder", "Reveal capture") {
                if let url = s.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            Menu {
                Button("Selected moments as HTML…") { s.saveReport() }.disabled(s.selected.isEmpty)
                Button("Cover details in this frame…") { s.masking = true }
                Divider()
                Button("Movie with auto-zoom…") { s.saveMovie(true) }.disabled(s.movie == nil)
                Button("Movie with fixed view…") { s.saveMovie(false) }.disabled(s.movie == nil)
                Button("Open contact sheet") {
                    if let file = try? s.url?.child("contact-sheet.png") { NSWorkspace.shared.open(file) }
                }
                Button("Copy brief and selected frames") { s.copy(true) }.disabled(s.selected.isEmpty)
                Button("Copy this moment only") {
                    let previous = s.selected
                    let paths = s.paths
                    defer {
                        s.selected = previous
                        s.paths = paths
                    }
                    s.selected = [s.current.int("index")]
                    s.paths = false
                    s.copy(true)
                }.keyboardShortcut("c", modifiers: [.command, .option, .shift])
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }.fixedSize().controlSize(.large)
        }.padding(.horizontal, 24).frame(height: 82)
    }
    var stage: some View {
        VStack(spacing: 14) {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(nsColor: rgb(0xb6b8f7)), Color(nsColor: rgb(0x847cce)),
                        Color(nsColor: rgb(0x4b487b)),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let p = s.player {
                    VideoPlayer(player: p)
                } else if let ref = before, s.frames.indices.contains(ref) {
                    comparison(ref).padding(22)
                } else {
                    Picture(url: s.image(s.current, original: s.full)).clipShape(
                        RoundedRectangle(cornerRadius: 10)
                    ).shadow(color: .black.opacity(0.28), radius: 16, y: 10).padding(26)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 6) {
                IconButton(s.player == nil ? "play.fill" : "stop.fill", "Play movie from here") {
                    s.togglePlayer()
                }.keyboardShortcut(.space, modifiers: []).disabled(s.movie == nil)
                Text(stamp(s.current.int("t"))).monospacedDigit().fontWeight(.medium)
                Text("/  " + stamp(s.doc.int("durationMs"))).foregroundStyle(muted).monospacedDigit()
                Spacer()
                IconButton("chevron.left", "Previous moment") { s.jump(s.index - 1) }.keyboardShortcut(
                    .leftArrow, modifiers: []
                ).disabled(s.index == 0)
                Text("\(s.index+1) of \(s.frames.count)").foregroundStyle(muted).monospacedDigit()
                IconButton("chevron.right", "Next moment") { s.jump(s.index + 1) }.keyboardShortcut(
                    .rightArrow, modifiers: []
                ).disabled(s.index >= s.frames.count - 1)
                Spacer()
                IconButton(
                    (s.masks[s.current.int("index")] ?? []).isEmpty ? "rectangle.dashed" : "rectangle.fill",
                    "Cover details in the HTML report"
                ) { s.masking = true }
                IconButton("rectangle.split.2x1", before == nil ? "Compare frames (B)" : "Exit comparison (B)")
                {
                    if before == nil {
                        if s.player != nil { s.togglePlayer() }
                        before = max(0, s.index - 1)
                        if s.index == 0 { s.jump(1) }
                    } else {
                        before = nil
                    }
                }.keyboardShortcut("b", modifiers: []).disabled(s.frames.count < 2).foregroundStyle(
                    before == nil ? .white : accent)
                if s.url?.file("frames-full").exists == true {
                    IconButton(s.full ? "crop" : "rectangle.expand.vertical", "Toggle full frame") {
                        s.full.toggle()
                    }
                }
                IconButton(
                    s.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    "Focus view"
                ) { s.expanded.toggle() }
            }
            filmstrip
        }.padding(22)
    }
    func comparison(_ ref: Int) -> some View {
        VStack(spacing: 10) {
            HStack {
                Menu("Before  ·  #\(ref+1)") {
                    ForEach(s.frames.indices, id: \.self) { i in
                        Button("Frame \(i+1)  ·  " + stamp(s.frames[i].int("t"))) { before = i }
                    }
                }.fixedSize()
                Spacer()
                Text("After  ·  #\(s.index+1)").fontWeight(.semibold)
            }.padding(8).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Picture(url: s.image(s.current, original: true))
                        .frame(width: geo.size.width, height: geo.size.height).background(baseColor)
                    Picture(url: s.image(s.frames[ref], original: true))
                        .frame(width: geo.size.width, height: geo.size.height).background(baseColor)
                        .mask(alignment: .leading) { Rectangle().frame(width: geo.size.width * split) }
                    Rectangle().fill(.white).frame(width: 2).offset(x: geo.size.width * split - 1)
                    Image(systemName: "arrow.left.and.right.circle.fill").font(.title)
                        .foregroundStyle(baseColor, accent).offset(x: geo.size.width * split - 14)
                }.clipShape(RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged { v in
                            split = max(0, min(1, v.location.x / geo.size.width))
                        })
            }
            Slider(value: $split, in: 0...1).accessibilityLabel("Before and after")
        }
    }
    var filmstrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(s.frames.indices, id: \.self) { i in
                        let f = s.frames[i]
                        Button {
                            s.jump(i)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Picture(url: s.image(f)).frame(width: 104, height: 65).background(Color.black)
                                    .clipShape(RoundedRectangle(cornerRadius: 6)).padding(3)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9).stroke(
                                            s.index == i ? accent : .clear, lineWidth: 2))
                                HStack {
                                    Text(String(format: "%02d", i + 1)).fontWeight(.semibold)
                                    Text(stamp(f.int("t"))).foregroundStyle(muted)
                                    Spacer()
                                    if f.str("reason") == "mark" {
                                        Image(systemName: "pencil.tip").foregroundStyle(accent)
                                    }
                                }.font(.system(size: 11)).padding(.horizontal, 4)
                            }.opacity(s.selected.contains(i + 1) ? 1 : 0.38)
                        }.buttonStyle(.plain).id(i).accessibilityLabel("Frame \(i+1)")
                    }
                }.padding(2)
            }.frame(height: 105).onChange(of: s.index, initial: true) { _, i in
                reader.scrollTo(i, anchor: .center)
            }
        }
    }

    var moments: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Moments").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button(
                    s.marksOnly || !s.query.isEmpty
                        ? "Use matches" : (s.selected.count == s.frames.count ? "Clear" : "Select all")
                ) {
                    if s.marksOnly || !s.query.isEmpty {
                        s.selected = Set(s.shown)
                    } else {
                        s.selected =
                            s.selected.count == s.frames.count ? [] : Set(s.frames.map { $0.int("index") })
                    }
                }.buttonStyle(.plain).foregroundStyle(accent)
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(muted)
                TextField("Find words or actions", text: $s.query).textFieldStyle(.plain)
                Button {
                    s.marksOnly.toggle()
                } label: {
                    Image(
                        systemName: s.marksOnly
                            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
                    ).foregroundStyle(s.marksOnly ? accent : muted)
                }
                .buttonStyle(.plain).help("Only marked frames")
            }.padding(9).background(baseColor, in: RoundedRectangle(cornerRadius: 9))
            if let reason = s.doc.obj("transcript")["missing"] as? Object {
                Text(reason.str("reason")).foregroundStyle(.orange).font(.caption)
            }
            ScrollViewReader { reader in
                ScrollView {
                    let shown = s.shown
                    if shown.isEmpty { Text("No matching moments").foregroundStyle(muted).padding() }
                    LazyVStack(spacing: 4) {
                        ForEach(s.frames.indices, id: \.self) { i in
                            if shown.contains(s.frames[i].int("index")) { moment(i).id(i) }
                        }
                    }
                }.onChange(of: s.index) { _, i in reader.scrollTo(i, anchor: .center) }
            }
            line.frame(height: 1)
            HStack {
                Text("\(s.selected.count) of \(s.frames.count) included").foregroundStyle(muted)
                Spacer()
                Button("Edit brief") { s.preview = true }.buttonStyle(.plain).foregroundStyle(accent).disabled(
                    s.selected.isEmpty)
            }
            Button {
                s.copy()
            } label: {
                Label("Copy agent brief", systemImage: "doc.on.doc").fontWeight(.semibold).frame(
                    maxWidth: .infinity
                ).frame(height: 42)
                    .background(accent, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(baseColor)
            }.buttonStyle(.plain).disabled(s.selected.isEmpty).keyboardShortcut(
                "c", modifiers: [.command, .shift])
        }.padding(.horizontal, 17).padding(.vertical, 20)
    }
    func moment(_ i: Int) -> some View {
        let f = s.frames[i]
        let n = f.int("index")
        let active = s.index == i
        let reason = f.str("reason").replacingOccurrences(of: "_", with: " ").capitalized
        let event = f.str("event")
        return HStack(alignment: .top, spacing: 10) {
            Button {
                if s.selected.contains(n) { s.selected.remove(n) } else { s.selected.insert(n) }
            } label: {
                Image(systemName: s.selected.contains(n) ? "checkmark.square.fill" : "square").font(
                    .system(size: 15)
                ).foregroundStyle(s.selected.contains(n) ? accent : muted)
            }.buttonStyle(.plain).accessibilityLabel("Include frame \(n)")
            Button {
                s.jump(i)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(stamp(f.int("t"))).monospacedDigit().foregroundStyle(active ? accent : muted)
                        Text(reason).fontWeight(.semibold)
                        Spacer()
                        Text("#\(n)").foregroundStyle(muted)
                    }.font(.system(size: 12))
                    Text(f.str("said").isEmpty ? event : f.str("said")).font(.system(size: 13)).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if !f.str("said").isEmpty && !event.isEmpty {
                        Text(event).font(.system(size: 11)).foregroundStyle(muted).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).multilineTextAlignment(.leading)
        }.padding(11).background(
            active ? accent.opacity(0.105) : .clear, in: RoundedRectangle(cornerRadius: 10))
    }
    var briefPreview: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Agent brief").font(.title.bold())
            TextField("Describe the issue", text: $s.title).font(.title3).textFieldStyle(.roundedBorder)
            Picker("Format", selection: $s.template) {
                ForEach(["Brief", "Bug", "Review", "Timeline"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            HStack {
                Toggle("Include narration", isOn: $s.narration)
                Spacer()
                Toggle("Include local path", isOn: $s.paths)
            }
            ScrollView {
                Text(s.brief).font(.system(size: 13, design: .monospaced)).textSelection(.enabled).frame(
                    maxWidth: .infinity, alignment: .leading
                ).padding()
            }
            .background(baseColor, in: RoundedRectangle(cornerRadius: 10))
            Text(
                "Selections change the brief and exported highlights. Anyone with the folder can read the original files. Covers hide pixels only in HTML and selected contact sheets."
            ).font(.callout).foregroundStyle(muted)
            HStack {
                Button("Close") { s.preview = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Copy brief") {
                    s.copy()
                    s.preview = false
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 610, height: 600).preferredColorScheme(.dark)
    }
}
