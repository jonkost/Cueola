import Foundation

/// One department's cue in one row.
public struct Cue: Equatable, Sendable {
    /// The first line (getting ready). The website calls it `on`; older
    /// shows saved it as `take`.
    public var first: String
    /// The second line (the go). `off`, or `ready` in older shows.
    public var second: String
    /// Script cues: the words, or for Dialogue a short note about them.
    public var text: String
    public var scriptType: String
    public var dialogueNote: String
    /// The note for the crew, written in the cue editor.
    public var note: String

    public init(first: String = "", second: String = "", text: String = "",
                scriptType: String = "", dialogueNote: String = "", note: String = "") {
        self.first = first; self.second = second; self.text = text
        self.scriptType = scriptType; self.dialogueNote = dialogueNote; self.note = note
    }

    /// Reads one cue the way the website does (getCueOn, getCueOff).
    public init(record: [String: Any]) {
        func s(_ k: String) -> String { (Wire.string(record[k]) ?? "") }
        first = s("on").isEmpty ? s("take") : s("on")
        second = s("off").isEmpty ? s("ready") : s("off")
        text = s("text")
        scriptType = s("scriptType")
        dialogueNote = s("dialogueNote")
        note = s("notes").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The script words this cue carries (scriptCueText): for Dialogue the
    /// note about it, otherwise the words themselves.
    public var scriptText: String {
        let raw = scriptType == "Dialogue"
            ? (dialogueNote.isEmpty ? text : dialogueNote)
            : (text.isEmpty ? dialogueNote : text)
        return Rundown.cleanScript(raw)
    }

    /// "Script · 3 lines" or "Dialogue · 1 line", or nil with no words.
    public var scriptSummary: String? {
        let t = scriptText
        guard !t.isEmpty else { return nil }
        let n = t.split(whereSeparator: \.isNewline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        return "\(scriptType == "Dialogue" ? "Dialogue" : "Script") · \(n) \(n == 1 ? "line" : "lines")"
    }

    /// True when the cell shows the "+ VIDEO" add button instead of a cue.
    public func isEmpty(in department: Department) -> Bool {
        first.isEmpty && second.isEmpty && note.isEmpty && (department != .script || scriptText.isEmpty)
    }
}

/// One row of the rundown (a "beat" in the show record).
public struct Row: Identifiable, Equatable, Sendable {
    public var id: String
    /// "segment" is a heading across the whole table; anything else is a row.
    public var style: String
    public var name: String
    public var notes: String
    public var minutes: Int
    public var seconds: Int
    public var hidden: Bool
    public var cues: [Department: Cue]

    public init(id: String, style: String = "timed", name: String, notes: String = "",
                minutes: Int = 0, seconds: Int = 0, hidden: Bool = false, cues: [Department: Cue] = [:]) {
        self.id = id; self.style = style; self.name = name; self.notes = notes
        self.minutes = minutes; self.seconds = seconds; self.hidden = hidden; self.cues = cues
    }

    public var isSegment: Bool { style == "segment" }

    public init(record: [String: Any], index: Int) {
        id = Wire.string(record["id"]) ?? "row-\(index)"
        style = Wire.string(record["style"]) ?? "flex"
        name = Wire.string(record["info"]) ?? ""
        notes = Wire.string(record["notes"]) ?? ""
        minutes = Int(Wire.number(record["min"]) ?? 0)
        seconds = Int(Wire.number(record["sec"]) ?? 0)
        // isHiddenBeat: a segment heading is never hidden.
        hidden = style != "segment"
            && ((record["disabled"] as? Bool) == true || Wire.string(record["executionState"]) == "disabled")
        var cues: [Department: Cue] = [:]
        let raw = (record["cues"] as? [String: Any]) ?? [:]
        for d in Department.allCases {
            if let c = raw[d.rawValue] as? [String: Any] { cues[d] = Cue(record: c) }
        }
        self.cues = cues
    }

    /// How long the row runs, in seconds. A hidden row counts as none.
    public var runSeconds: Int { hidden ? 0 : max(0, minutes) * 60 + max(0, seconds) }

    /// "02:30", or "—" when no time is set (fmtDur).
    public var durationText: String {
        (minutes != 0 || seconds != 0) ? Rundown.pad(minutes) + ":" + Rundown.pad(seconds) : "—"
    }
}

/// The parts of the show record step 1 shows.
public struct Show: Equatable, Sendable {
    public var code: String
    public var name: String
    /// "18:30" or "6:30 PM" as typed, or empty.
    public var start: String
    public var rows: [Row]
    /// The on-air row: an index into `rows`, or nil before the first TAKE.
    public var liveIndex: Int?
    /// Goes up by one with every TAKE.
    public var liveSequence: Int
    /// Soft-deleted on the dashboard: the show reads as gone.
    public var deleted: Bool

    public init(code: String, name: String, start: String = "", rows: [Row],
                liveIndex: Int? = nil, liveSequence: Int = 0, deleted: Bool = false) {
        self.code = code; self.name = name; self.start = start; self.rows = rows
        self.liveIndex = liveIndex; self.liveSequence = liveSequence; self.deleted = deleted
    }

    /// Reads the show record (sessions/{code}) after FirestoreValue decoding.
    public init(code: String, record: [String: Any]) {
        self.code = code
        name = Wire.string(record["showName"]) ?? ""
        start = Wire.string(record["startTime"]) ?? ""
        let beats = (record["beats"] as? [Any]) ?? []
        rows = beats.enumerated().compactMap { i, b in (b as? [String: Any]).map { Row(record: $0, index: i) } }
        let live = (record["live"] as? [String: Any]) ?? [:]
        if let n = Wire.number(live["idx"]), n >= 0, Int(n) < rows.count { liveIndex = Int(n) } else { liveIndex = nil }
        liveSequence = Int(Wire.number(live["seq"]) ?? 0)
        deleted = record["deletedAt"] != nil && !(record["deletedAt"] is NSNull)
    }

    /// The fields of the show record step 1 needs.
    public static let fields = ["showName", "startTime", "beats", "live", "deletedAt"]

    /// What the table draws, in order: each row with its number and its
    /// start time.
    public struct Line: Identifiable, Equatable, Sendable {
        public var row: Row
        public var index: Int
        /// The row number. Segments have none and are skipped; hidden rows
        /// keep theirs, so numbers match Live and the paperwork.
        public var number: Int?
        /// The start time on the clock ("6:32 PM"), or "—".
        public var startText: String
        public var id: String { row.id + "#\(index)" }
    }

    public var lines: [Line] {
        var n = 0, offset = 0, out: [Line] = []
        for (i, r) in rows.enumerated() {
            let startText = Rundown.clock(start, offsetSeconds: offset)
            offset += r.runSeconds
            if r.isSegment {
                out.append(Line(row: r, index: i, number: nil, startText: startText))
            } else {
                n += 1
                out.append(Line(row: r, index: i, number: n, startText: startText))
            }
        }
        return out
    }

    public var totalSeconds: Int { rows.reduce(0) { $0 + $1.runSeconds } }
}

/// The website's small text rules.
public enum Rundown {
    public static func pad(_ n: Int) -> String { n < 10 && n >= 0 ? "0\(n)" : "\(n)" }

    /// "Ready CAM 1" under the READY word would say it twice, so the line
    /// shows "CAM 1" (cueLineBody). Text that starts some other way is left.
    public static func lineBody(_ text: String, word: String) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty, t.lowercased().hasPrefix(w.lowercased()) else { return t }
        var rest = t.dropFirst(w.count)
        // Only a whole word: "Readying" stays as it is.
        if let c = rest.first, c.isLetter && c.isLowercase { return t }
        while let c = rest.first, c == " " || c == ":" || c == "·" || c == "," || c == "-" || c.isWhitespace { rest = rest.dropFirst() }
        let body = rest.trimmingCharacters(in: .whitespaces)
        return body.isEmpty ? t : body
    }

    /// cleanPrompterText: even line endings, no trailing spaces, trimmed.
    public static func cleanScript(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "18:30", "6:30 PM" or "6 pm" as (hour, minute) on a 24 hour clock,
    /// or nil (normalizeTimeValue).
    public static func time(_ value: String) -> (Int, Int)? {
        let clean = value.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: ".", with: "").uppercased()
        if clean.isEmpty || clean == "—" { return nil }
        func groups(_ pattern: String) -> [String?]? {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)) else { return nil }
            return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: clean).map { String(clean[$0]) } }
        }
        if let g = groups("^(\\d{1,2})(?::(\\d{2}))?(?::\\d{2})?\\s*([AP]M)$") {
            var h = Int(g[1]!)!
            let mm = Int(g[2] ?? "0")!
            guard (1...12).contains(h), (0...59).contains(mm) else { return nil }
            if g[3] == "AM" && h == 12 { h = 0 }
            if g[3] == "PM" && h != 12 { h += 12 }
            return (h, mm)
        }
        if let g = groups("^(\\d{1,2}):(\\d{2})(?::\\d{2})?$") {
            let h = Int(g[1]!)!, mm = Int(g[2]!)!
            guard (0...23).contains(h), (0...59).contains(mm) else { return nil }
            return (h, mm)
        }
        return nil
    }

    /// The start time plus some seconds, as "6:32 PM" (clock), or "—".
    public static func clock(_ start: String, offsetSeconds: Int) -> String {
        guard let (h, m) = time(start) else { return "—" }
        let total = h * 60 + m + offsetSeconds / 60
        let rh = (total / 60) % 24, rm = total % 60
        return "\(rh % 12 == 0 ? 12 : rh % 12):\(pad(rm)) \(rh >= 12 ? "PM" : "AM")"
    }

    /// A length of time as "00:12:05" (fmtSecs).
    public static func length(_ seconds: Int) -> String {
        let t = max(0, seconds)
        return "\(pad(t / 3600)):\(pad((t % 3600) / 60)):\(pad(t % 60))"
    }

    /// The production clock (fmtProductionClock). At 29.97 it counts SMPTE
    /// drop-frame: real 29.97 frames, skipping frame numbers 00 and 01 at
    /// the top of every minute except each tenth; ";" marks drop-frame.
    public static func productionClock(milliseconds ms: Double, frameRate: Double = 29.97) -> String {
        guard ms.isFinite else { return "—" }
        let safe = max(0, ms)
        if frameRate == 29.97 {
            var fr = Int((safe / 1000 * 29.97 + 1e-6).rounded(.down))
            let tenMin = fr / 17982
            var rem = fr % 17982
            if rem < 2 { rem += 2 }
            fr += 18 * tenMin + 2 * ((rem - 2) / 1798)
            return "\(pad((fr / 108000) % 24)):\(pad((fr / 1800) % 60)):\(pad((fr / 30) % 60));\(pad(fr % 30))"
        }
        let total = Int(safe / 1000)
        let f = min(Int(frameRate) - 1, Int((safe.truncatingRemainder(dividingBy: 1000)) / 1000 * frameRate))
        return "\(pad(total / 3600)):\(pad((total % 3600) / 60)):\(pad(total % 60)):\(pad(f))"
    }
}
