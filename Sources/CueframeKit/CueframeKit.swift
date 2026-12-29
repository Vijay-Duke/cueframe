#if os(iOS)
import SwiftUI
@_exported import ScrawlKit

public typealias Cueframe = Scrawl

public extension View {
    /// External opt-in makes the capture gesture easy to gate to internal builds.
    /// Unpaired installations stay inactive.
    func cueframe(enabled: Bool = true, trigger: ScrawlTrigger = .threeFingerLongPress) -> some View {
        scrawl(trigger: trigger, isEnabled: enabled)
    }
}
#endif
