import Foundation

/// One row of the script: the rundown row it belongs to and its words.
public struct ScriptRow: Equatable, Identifiable {
    /// The rundown row number, or nil for words before the first row.
    public var number: Int?
    public var name: String
    public var text: String
    public var id: String { number.map { "r\($0)" } ?? "pre" }

    public init(number: Int?, name: String, text: String) {
        self.number = number
        self.name = name
        self.text = text
    }

    /// The title the talent sees above the row: "3  WEATHER".
    public var title: String {
        let n = number.map(String.init) ?? ""
        let words = name.uppercased()
        if n.isEmpty { return words }
        return words.isEmpty ? n : "\(n)  \(words)"
    }

    /// Words the talent reads. Directions in [square brackets] do not count.
    public var wordCount: Int { Script.wordCount(text) }
}

public enum Script {
    /// A line like "[3] Weather" starts row 3. The same rule as the website.
    public static func rows(_ text: String) -> [ScriptRow] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var rows: [(number: Int?, name: String, lines: [String])] = []
        for line in lines {
            if let header = header(line.trimmingCharacters(in: .whitespaces)) {
                rows.append((header.0, header.1, []))
                continue
            }
            if rows.isEmpty { rows.append((nil, "", [])) }
            rows[rows.count - 1].lines.append(line)
        }
        return rows.compactMap { r in
            var body = r.lines
            while let first = body.first, first.trimmingCharacters(in: .whitespaces).isEmpty { body.removeFirst() }
            while let last = body.last, last.trimmingCharacters(in: .whitespaces).isEmpty { body.removeLast() }
            // Empty words before the first row are nothing.
            if r.number == nil && body.isEmpty { return nil }
            return ScriptRow(number: r.number, name: r.name, text: body.joined(separator: "\n"))
        }
    }

    /// "[12] Sports" gives (12, "Sports").
    public static func header(_ line: String) -> (Int, String)? {
        guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { return nil }
        let digits = line[line.index(after: line.startIndex)..<close]
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber), let n = Int(digits) else { return nil }
        let rest = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
        return (n, rest)
    }

    public static func wordCount(_ text: String) -> Int {
        var t = ""
        var inside = false
        for ch in text {
            if ch == "[" { inside = true; t.append(" "); continue }
            if ch == "]" { inside = false; t.append(" "); continue }
            if !inside { t.append(ch) }
        }
        var count = 0
        var inWord = false
        for ch in t {
            let wordy = ch.isLetter || ch.isNumber || ch == "'" || ch == "\u{2019}"
            if wordy && !inWord { count += 1 }
            inWord = wordy
        }
        return count
    }

    /// The script a new show starts with, so there is something to roll.
    public static let sample = """
    [1] Open
    Good morning, and welcome to the show. I'm your host, and here is what is coming up in the next half hour.

    [2] Top story
    Our top story today: the new studio opens its doors to students this week. Crews have spent the summer wiring cameras, lights and sound.
    [Pause for the package.]

    [3] Weather
    Time for a look outside. Expect sunshine this morning, clouds by the afternoon, and a chance of rain tonight. Bring a jacket.

    [4] Sports
    In sports, the home team won on Friday night in the last ten seconds. Coach says the team will be ready for next week.

    [5] Close
    That's our show for today. Thanks for watching, and we'll see you tomorrow.
    """
}
