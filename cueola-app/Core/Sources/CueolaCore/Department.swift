import Foundation

/// The six departments, one column each in the rundown, in the website's
/// order (COL_DEFAULTS in cueola-app.js).
public enum Department: String, CaseIterable, Identifiable, Sendable {
    case video, audio, playback, gfx, lighting, script

    public var id: String { rawValue }

    /// The column heading, as the website writes it.
    public var label: String {
        switch self {
        case .video: return "Video"
        case .audio: return "Audio"
        case .playback: return "Playback"
        case .gfx: return "GFX"
        case .lighting: return "Lighting"
        case .script: return "Script"
        }
    }

    /// The word on the first line of a cue (getting ready).
    public var readyWord: String {
        switch self {
        case .video: return "READY"
        case .playback: return "ROLL"
        default: return "STANDBY"
        }
    }

    /// The word on the second line of a cue (the go).
    public var takeWord: String {
        switch self {
        case .video: return "TAKE"
        case .audio, .lighting: return "GO"
        case .playback: return "OUT"
        case .gfx: return "INSERT"
        case .script: return "CUE"
        }
    }

    /// The department's color in the dark theme (--cue-* in index.html),
    /// as red, green, blue from 0 to 1.
    public var rgb: (Double, Double, Double) {
        func hex(_ v: Int) -> (Double, Double, Double) {
            (Double((v >> 16) & 0xff) / 255, Double((v >> 8) & 0xff) / 255, Double(v & 0xff) / 255)
        }
        switch self {
        case .video: return hex(0x3f8cff)
        case .audio: return hex(0x22c17e)
        case .playback: return hex(0xf0524f)
        case .gfx: return hex(0xf0a422)
        case .lighting: return hex(0xab6ef8)
        case .script: return hex(0x2fc4d8)
        }
    }

    /// The SF Symbol for the column heading.
    public var symbol: String {
        switch self {
        case .video: return "video"
        case .audio: return "waveform"
        case .playback: return "play.rectangle"
        case .gfx: return "textformat"
        case .lighting: return "lightbulb"
        case .script: return "text.alignleft"
        }
    }
}
