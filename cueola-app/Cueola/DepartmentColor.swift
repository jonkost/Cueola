import SwiftUI
import CueolaCore
#if os(iOS)
import UIKit
#else
import AppKit
#endif

extension Department {
    /// The department's color: the website's dark-theme color in Dark Mode,
    /// its white-theme color in Light Mode (--cue-* in index.html).
    var color: Color {
        let dark = rgb
        let light: (Double, Double, Double) = {
            func hex(_ v: Int) -> (Double, Double, Double) {
                (Double((v >> 16) & 0xff) / 255, Double((v >> 8) & 0xff) / 255, Double(v & 0xff) / 255)
            }
            switch self {
            case .video: return hex(0x2361d8)
            case .audio: return hex(0x0e7a52)
            case .playback: return hex(0xd63031)
            case .gfx: return hex(0xa86a00)
            case .lighting: return hex(0x7a35c9)
            case .script: return hex(0x0c7f92)
            }
        }()
        #if os(iOS)
        return Color(UIColor { t in
            let c = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #else
        return Color(NSColor(name: nil) { a in
            let c = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
        #endif
    }
}
