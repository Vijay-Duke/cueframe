import AppKit

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case nil, "app", "preview": MainActor.assumeIsolated { desktop(args) }
case "_volume": runPlaybackVolume(arguments: Array(args.dropFirst()))
case "_mirror":
    guard args.count > 1 else { fail("Missing phone movie path.") }
    Mirror.run(
        output: URL(fileURLWithPath: args[1]), deviceID: nil,
        microphone: prefs.string(forKey: "mic").map { ($0, $0) })
default:
    if args.isEmpty {
        print(help)
        exit(0)
    }
    Task {
        do {
            try await cli(args)
            exit(0)
        } catch { fail(error.localizedDescription) }
    }
    if args.first == "record" || args.first == "screenshot" {
        NSApplication.shared.run()
    } else {
        dispatchMain()
    }
}
