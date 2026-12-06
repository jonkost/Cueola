import Foundation

/// The talent's script, made from the show's shared record the same way the
/// website makes it (ptAssembleCueolaScript and
/// assemblePrompterScriptFromBeats in cueola-app.js):
///
/// - If the Script Op saved its own words, those are the script.
/// - Otherwise every rundown row becomes `[N] Row name`, then its speaker,
///   then its script words. Segment rows and cut rows are left out, and do
///   not use up a row number.
public enum ShowScript {
    /// The script from the whole show record.
    public static func script(from doc: [String: Any]) -> String {
        let saved = doc["prompter"] as? [String: Any]
        let savedText = saved?["text"] as? String
        let beats = (doc["beats"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        if let savedText, Wire.string(saved?["source"]) != "assembled" { return savedText }
        if let savedText, beats.isEmpty { return savedText }
        return assemble(beats)
    }

    static func isSegment(_ b: [String: Any]) -> Bool { Wire.string(b["style"]) == "segment" }

    static func isCut(_ b: [String: Any]) -> Bool {
        (b["disabled"] as? Bool) == true || Wire.string(b["executionState"]) == "disabled"
    }

    /// The row number the crew sees for a rundown position. Segment rows do
    /// not count.
    public static func rowNumber(index: Int, beats: [[String: Any]]) -> Int {
        var n = 0
        for (i, b) in beats.enumerated() where i <= index && !isSegment(b) { n += 1 }
        return max(1, n)
    }

    public static func assemble(_ beats: [[String: Any]]) -> String {
        var parts: [String] = []
        for (i, b) in beats.enumerated() where !isSegment(b) && !isCut(b) {
            let n = rowNumber(index: i, beats: beats)
            let info = Wire.string(b["info"]) ?? ""
            let header = info.isEmpty ? "[\(n)]" : "[\(n)] \(info)"
            let d = (b["cues"] as? [String: Any])?["script"] as? [String: Any]
            let copy = cueText(d)
            if copy.isEmpty { parts.append(header); continue }
            let speaker = speakerLabel(d)
            let firstLine = copy.components(separatedBy: "\n").first ?? ""
            let opensWithSpeaker = Formatting.speaker(firstLine.trimmingCharacters(in: .whitespaces)) != nil
            var out = header + "\n"
            if !speaker.isEmpty && !opensWithSpeaker { out += speaker.uppercased() + ":\n" }
            if Wire.string(d?["scriptType"]) == "Dialogue" { out += "[DIALOGUE]\n" }
            parts.append(out + copy)
        }
        return clean(parts.joined(separator: "\n\n"))
    }

    /// A script cue's words. A dialogue cue keeps its words in its note.
    static func cueText(_ d: [String: Any]?) -> String {
        let text = Wire.string(d?["text"]) ?? ""
        let note = Wire.string(d?["dialogueNote"]) ?? ""
        if Wire.string(d?["scriptType"]) == "Dialogue" { return clean(note.isEmpty ? text : note) }
        return clean(text.isEmpty ? note : text)
    }

    /// Who reads it: the cue's speaker, or its cue words without the verb
    /// ("Cue Host" reads as HOST).
    static func speakerLabel(_ d: [String: Any]?) -> String {
        for key in ["speaker", "customSrc", "who"] {
            if let s = Wire.string(d?[key]), !s.isEmpty { return s }
        }
        let off = Wire.string(d?["off"]).flatMap { $0.isEmpty ? nil : $0 } ?? Wire.string(d?["ready"]) ?? ""
        let on = Wire.string(d?["on"]).flatMap { $0.isEmpty ? nil : $0 } ?? Wire.string(d?["take"]) ?? ""
        var cue = off.isEmpty ? on : off
        cue = cue.replacingOccurrences(of: "\\s+[—·]\\s*Begin\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        cue = cue.replacingOccurrences(of: "^(cue|standby)\\s+", with: "", options: [.regularExpression, .caseInsensitive])
        return cue.trimmingCharacters(in: .whitespaces)
    }

    /// Line endings made plain and trailing spaces dropped; blank lines kept.
    static func clean(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        t = t.replacingOccurrences(of: "\u{00a0}", with: " ")
        t = t.replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The rundown row on air, from the record's position. nil when there is
    /// none. Same rule as the website: `activeIdx`, else `prompter.activeIdx`.
    public static func liveRow(from doc: [String: Any]) -> Int? {
        let raw = Wire.number(doc["activeIdx"]) ?? Wire.number((doc["prompter"] as? [String: Any])?["activeIdx"])
        guard let idx = raw.map({ Int($0) }), idx >= 0 else { return nil }
        let beats = (doc["beats"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        return rowNumber(index: idx, beats: beats)
    }

    /// The show caller is on the Live screen right now (it stamps
    /// `busExecutor.ts` every 5 seconds). Only then does a talent that just
    /// linked take the live row straight away.
    public static func callerIsLive(_ doc: [String: Any], now: Date) -> Bool {
        guard let ts = Wire.number((doc["busExecutor"] as? [String: Any])?["ts"]) else { return false }
        return abs(now.timeIntervalSince1970 * 1000 - ts) < 60_000
    }
}
