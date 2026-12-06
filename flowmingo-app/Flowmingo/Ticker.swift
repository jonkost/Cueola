import Foundation
import QuartzCore
#if os(macOS)
import AppKit
#endif

/// Calls back once for every refresh of the screen, so the words move
/// smoothly at 60 or 120 frames a second.
@MainActor
final class Ticker: NSObject {
    private let onFrame: (CFTimeInterval) -> Void
    private var link: CADisplayLink?

    init(_ onFrame: @escaping (CFTimeInterval) -> Void) {
        self.onFrame = onFrame
        super.init()
        #if os(macOS)
        // The Mac app may start before a window exists; any screen's link
        // keeps time for the whole app.
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let l = screen.displayLink(target: self, selector: #selector(tick(_:)))
        #else
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        #endif
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick(_ link: CADisplayLink) {
        onFrame(link.timestamp)
    }
}
