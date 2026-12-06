import Foundation

/// The five kinds of formatting the talent sees, read the same way as the
/// website (scriptLineHTML in cueola-prompter-engine.js):
///
/// - `HOST:` alone on a line is a speaker tag.
/// - `*words*` or `**words**` are punched: bold, underlined, in the accent color.
/// - `[words]` is a note for the talent, not read aloud: a yellow box.
/// - `[STOP]`, `[PAUSE]`, `[HOLD]`, `[BREAK]`... is a red STOP line.
/// - `[UPDATE]`, `[EDIT]`, `[DIALOGUE]` mean nothing and are dropped.
public enum ScriptLine: Equatable {
    case speaker(String)
    case words([Run], gapBefore: Bool)
    case stop(String, before: [Run], after: [Run])
}

public struct Run: Equatable {
    public enum Kind: Equatable { case plain, punch, note }
    public var text: String
    public var kind: Kind
    public init(_ text: String, _ kind: Kind = .plain) { self.text = text; self.kind = kind }
}

public enum Formatting {
    /// A row's words as lines to draw. Lines that show nothing leave no gap;
    /// a blank line between words leaves a gap before the next line.
    public static func lines(_ text: String) -> [ScriptLine] {
        var out: [ScriptLine] = []
        var blank = false
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if !out.isEmpty { blank = true }
                continue
            }
            if Script.header(trimmed) != nil { continue }
            if let who = speaker(trimmed) {
                out.append(.speaker(who))
                blank = false
                continue
            }
            let text = dropDeadMarks(raw)
            if text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let stop = stopMark(text) {
                out.append(.stop(stop.label, before: runs(stop.before), after: runs(stop.after)))
            } else {
                out.append(.words(runs(text), gapBefore: blank))
            }
            blank = false
        }
        return out
    }

    /// "HOST:" gives "HOST". Up to three words, with at least one letter.
    public static func speaker(_ line: String) -> String? {
        guard line.hasSuffix(":"), line.count >= 2, line.count <= 32 else { return nil }
        let name = String(line.dropLast())
        guard let first = name.unicodeScalars.first, CharacterSet.alphanumerics.contains(first), first.isASCII else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " .'&/-"))
        guard name.unicodeScalars.allSatisfy({ $0.isASCII && allowed.contains($0) }) else { return nil }
        guard name.contains(where: { $0.isLetter }) else { return nil }
        guard name.split(separator: " ").count <= 3 else { return nil }
        return name.trimmingCharacters(in: .whitespaces).uppercased()
    }

    static let stopWords = ["TECHNICAL DIFFICULTIES", "AUTO PAUSE", "STOP HERE", "BREAK", "PAUSE", "STOP", "HOLD"]
    static let deadWords = ["UPDATE", "EDIT", "DIALOGUE"]

    static func dropDeadMarks(_ text: String) -> String {
        var t = text
        for word in deadWords {
            while let r = t.range(of: "\\[\\s*\(word)\\s*\\]\\s*", options: [.regularExpression, .caseInsensitive]) {
                t.removeSubrange(r)
            }
        }
        return t
    }

    static func stopMark(_ text: String) -> (label: String, before: String, after: String)? {
        let pattern = "\\[\\s*(" + stopWords.joined(separator: "|") + ")\\b[^\\]]*\\]"
        guard let r = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let mark = text[r].uppercased()
        let label = mark.contains("TECHNICAL DIFFICULTIES") ? "STOP · TECHNICAL DIFFICULTIES" : "STOP"
        return (label,
                String(text[..<r.lowerBound]).trimmingCharacters(in: .whitespaces),
                String(text[r.upperBound...]).trimmingCharacters(in: .whitespaces))
    }

    /// Words with their notes and punches.
    public static func runs(_ text: String) -> [Run] {
        var out: [Run] = []
        func add(_ s: String, _ k: Run.Kind) {
            guard !s.isEmpty else { return }
            if k == .plain, let last = out.last, last.kind == .plain { out[out.count - 1].text += s } else { out.append(Run(s, k)) }
        }
        let chars = Array(text)
        var i = 0
        var plain = ""
        func flush() { add(plain, .plain); plain = "" }
        while i < chars.count {
            let c = chars[i]
            if c == "[", let close = chars[(i + 1)...].firstIndex(of: "]") {
                flush()
                let inner = String(chars[(i + 1)..<close]).trimmingCharacters(in: .whitespaces)
                if !inner.isEmpty { add(inner.uppercased(), .note) }
                i = close + 1
                continue
            }
            if c == "*" {
                let double = i + 1 < chars.count && chars[i + 1] == "*"
                let open = double ? 2 : 1
                let start = i + open
                // A punch opens before a non-space and is not glued to a word.
                let before = i > 0 ? chars[i - 1] : " "
                if start < chars.count, !chars[start].isWhitespace, chars[start] != "*", !(before.isLetter || before.isNumber || before == "*") {
                    var j = start
                    var found: Int?
                    while j < chars.count, chars[j] != "\n" {
                        if chars[j] == "*" {
                            let closeOK = !double || (j + 1 < chars.count && chars[j + 1] == "*")
                            let after = j + open < chars.count ? chars[j + open] : " "
                            if closeOK, !chars[j - 1].isWhitespace, !(after.isLetter || after.isNumber || after == "*") { found = j; break }
                        }
                        j += 1
                    }
                    if let end = found {
                        flush()
                        add(String(chars[start..<end]), .punch)
                        i = end + open
                        continue
                    }
                }
            }
            plain.append(c)
            i += 1
        }
        flush()
        return out
    }
}
