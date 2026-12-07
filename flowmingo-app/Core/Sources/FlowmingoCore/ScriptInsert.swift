import Foundation

/// The pieces the Insert menu puts into a script, written the way the
/// talent screen reads them (see Formatting).
public enum ScriptInsert: String, CaseIterable, Identifiable {
    /// "[4] " on its own line: starts the next row.
    case row
    /// "HOST:" on its own line.
    case speaker
    /// "[ ]": a note the talent sees but does not read.
    case note
    /// "*words*": punched, bold and underlined.
    case punch
    /// "[STOP]" on its own line: the roll stops here once.
    case stop

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .row: return "New Row"
        case .speaker: return "Speaker"
        case .note: return "Note"
        case .punch: return "Punch"
        case .stop: return "Stop"
        }
    }

    public var help: String {
        switch self {
        case .row: return "Starts the next row, like [4] Weather."
        case .speaker: return "Who reads the next lines, like HOST:"
        case .note: return "A note in [brackets]. The talent sees it but does not read it."
        case .punch: return "Bold and underlined, like *this*."
        case .stop: return "A red STOP line. The roll stops here once."
        }
    }

    public var symbol: String {
        switch self {
        case .row: return "text.line.first.and.arrowtriangle.forward"
        case .speaker: return "person.wave.2"
        case .note: return "text.bubble"
        case .punch: return "bold.underline"
        case .stop: return "stop.circle"
        }
    }

    /// The result of an insert: the new words, and what to select after it,
    /// counted in characters from the start.
    public struct Result: Equatable {
        public var text: String
        public var selection: Range<Int>
    }

    /// Puts this piece into `text` over the characters `selection` covers.
    public func apply(to text: String, selection: Range<Int>) -> Result {
        let chars = Array(text)
        let lo = max(0, min(selection.lowerBound, chars.count))
        let hi = max(lo, min(selection.upperBound, chars.count))
        let before = String(chars[..<lo])
        let picked = String(chars[lo..<hi])
        let after = String(chars[hi...])

        // Pieces that take a line of their own get line breaks around them.
        func ownLine(_ line: String, selectFrom: Int, selectLength: Int) -> Result {
            var lead = ""
            if !before.isEmpty && !before.hasSuffix("\n") { lead = "\n" }
            if self == .row && !before.isEmpty && !before.hasSuffix("\n\n") { lead = before.hasSuffix("\n") ? "\n" : "\n\n" }
            let trail = after.hasPrefix("\n") ? "" : "\n"
            let start = before.count + lead.count
            return Result(text: before + lead + line + trail + after,
                          selection: (start + selectFrom)..<(start + selectFrom + selectLength))
        }

        switch self {
        case .row:
            let n = (Script.rows(text).compactMap(\.number).max() ?? 0) + 1
            let name = picked.isEmpty ? "Name" : picked.trimmingCharacters(in: .whitespacesAndNewlines)
            let head = "[\(n)] "
            return ownLine(head + name, selectFrom: head.count, selectLength: name.count)
        case .speaker:
            let name = picked.isEmpty ? "HOST" : picked.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return ownLine(name + ":", selectFrom: 0, selectLength: name.count)
        case .stop:
            let line = "[STOP]"
            return ownLine(line, selectFrom: line.count + 1, selectLength: 0)
        case .note, .punch:
            let open = self == .note ? "[" : "*"
            let close = self == .note ? "]" : "*"
            if picked.isEmpty {
                let start = before.count + open.count
                return Result(text: before + open + close + after, selection: start..<start)
            }
            let start = before.count + open.count
            return Result(text: before + open + picked + close + after,
                          selection: start..<(start + picked.count))
        }
    }
}
