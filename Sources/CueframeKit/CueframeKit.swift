#if os(iOS)
    import SwiftUI
    @_exported import ScrawlKit

    public typealias Cueframe = Scrawl

    extension View {
        /// External opt-in makes the capture gesture easy to gate to internal builds.
        /// Unpaired installations stay inactive.
        public func cueframe(enabled: Bool = true, trigger: ScrawlTrigger = .threeFingerLongPress) -> some View
        {
            scrawl(trigger: trigger, isEnabled: enabled)
        }
    }
#endif
