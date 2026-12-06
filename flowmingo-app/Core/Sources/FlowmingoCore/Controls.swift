import Foundation

/// THE control set: fifteen controls in three rows of five, the same names,
/// order and keys as the website (cueola-prompter-controls.js).
public enum Control: String, CaseIterable, Identifiable {
    case prev, back, play, ahead, next
    case top, follow, slower, speed, faster
    case clock, slate, message, wrap, clear

    public var id: String { rawValue }

    public static let groups: [(name: String, controls: [Control])] = [
        ("Roll", [.prev, .back, .play, .ahead, .next]),
        ("Place and speed", [.top, .follow, .slower, .speed, .faster]),
        ("On screen", [.clock, .slate, .message, .wrap, .clear])
    ]

    public var label: String {
        switch self {
        case .prev: return "Prev row"
        case .back: return "Back"
        case .play: return "Play"
        case .ahead: return "Ahead"
        case .next: return "Next row"
        case .top: return "Top"
        case .follow: return "Follow"
        case .slower: return "Slower"
        case .speed: return "Speed"
        case .faster: return "Faster"
        case .clock: return "Clock"
        case .slate: return "Slate"
        case .message: return "Message"
        case .wrap: return "Wrap"
        case .clear: return "Clear"
        }
    }

    /// The SF Symbol on the button.
    public var symbol: String {
        switch self {
        case .prev: return "chevron.up"
        case .back: return "backward.fill"
        case .play: return "play.fill"
        case .ahead: return "forward.fill"
        case .next: return "chevron.down"
        case .top: return "arrow.up.to.line"
        case .follow: return "link"
        case .slower: return "minus"
        case .speed: return "speedometer"
        case .faster: return "plus"
        case .clock: return "clock"
        case .slate: return "rectangle.inset.filled"
        case .message: return "text.bubble"
        case .wrap: return "timer"
        case .clear: return "xmark"
        }
    }

    /// What the keyboard list shows.
    public var key: String {
        switch self {
        case .prev: return "↑"
        case .back: return "←"
        case .play: return "Space"
        case .ahead: return "→"
        case .next: return "↓"
        case .top: return "T"
        case .follow: return "F"
        case .slower: return "["
        case .speed: return ""
        case .faster: return "]"
        case .clock: return "C"
        case .slate: return "S"
        case .message: return "M"
        case .wrap: return "W"
        case .clear: return "Esc"
        }
    }

    public var does: String {
        switch self {
        case .prev: return "Jump to the start of the row before."
        case .back: return "Hold to roll backward. Let go and it stops."
        case .play: return "Start the roll. While rolling it reads Pause."
        case .ahead: return "Hold to roll forward fast. Let go and it stops."
        case .next: return "Jump to the start of the next row."
        case .top: return "Stop and go to the top of the script."
        case .follow: return "On: every TAKE cues the prompter to that row. Off: you place it by hand."
        case .slower: return "Speed down by 5."
        case .speed: return "Shows the speed the talent screen is really running at."
        case .faster: return "Speed up by 5."
        case .clock: return "Show or hide the clock for the talent."
        case .slate: return "Cover the script with Standby."
        case .message: return "Send the talent a short message or a question."
        case .wrap: return "Show a wrap up countdown for the talent."
        case .clear: return "Take everything off the screen but the script."
        }
    }

    /// Back and Ahead work while held down.
    public var isHold: Bool { self == .back || self == .ahead }
    /// Speed only shows a number.
    public var isReadout: Bool { self == .speed }
}

/// How a control looks right now, from what the talent screen is doing.
public struct ControlFace: Equatable {
    public enum Lit: Equatable { case off, on, air }
    public var label: String
    public var symbol: String
    public var value: String
    /// `on`: a mode that is on (blue). `air`: the talent sees it (yellow).
    public var lit: Lit
    public var held: Bool
}
