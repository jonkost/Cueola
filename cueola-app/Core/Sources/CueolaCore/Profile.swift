import Foundation

/// The parts of a person's profile (profiles/{username}) the front door uses.
public struct Profile: Equatable, Sendable {
    public var username: String
    public var fullName: String
    public var isInstructor: Bool
    /// The show codes on this profile, newest first, as the cloud keeps them.
    public var sessions: [String]
    /// Codes an instructor tucked away on the dashboard.
    public var hidden: [String]
    /// An instructor turned this profile off.
    public var active: Bool

    public init(username: String, fullName: String, isInstructor: Bool = false,
                sessions: [String] = [], hidden: [String] = [], active: Bool = true) {
        self.username = username; self.fullName = fullName; self.isInstructor = isInstructor
        self.sessions = sessions; self.hidden = hidden; self.active = active
    }

    public init(username: String, record: [String: Any]) {
        self.username = Wire.string(record["username"]) ?? username
        fullName = Wire.string(record["fullName"]) ?? username
        isInstructor = Wire.string(record["role"]) == "admin"
        sessions = Self.codes(record["sessions"])
        hidden = Self.codes(record["hiddenSessions"])
        active = (record["active"] as? Bool) != false
    }

    /// The shows "Your sessions" lists: the first 30 codes, as the website
    /// does, less the ones an instructor hid. Students never hide shows.
    public var listed: [String] {
        let first = Array(sessions.prefix(30))
        return isInstructor ? first.filter { !hidden.contains($0) } : first
    }

    /// The first name, for "Hi, Sam".
    public var firstName: String {
        fullName.split(separator: " ").first.map(String.init) ?? username
    }

    /// A list of codes cleaned up: trimmed, capitals, no repeats.
    static func codes(_ raw: Any?) -> [String] {
        var out: [String] = []
        for c in (raw as? [Any]) ?? [] {
            let s = (Wire.string(c) ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            if !s.isEmpty && !out.contains(s) { out.append(s) }
        }
        return out
    }

    /// A show code as typed into the join box: capitals, spaces taken out
    /// (normalizeCode). Nil when it could not be a code.
    public static func cleanCode(_ typed: String) -> String? {
        let s = typed.uppercased().replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        return s.range(of: "^[A-Z0-9_-]{4,80}$", options: .regularExpression) != nil ? s : nil
    }

    /// A username as typed: trimmed, small letters, an "@" in front dropped
    /// (normalizeUsername). Nil when it could not be a username.
    public static func cleanUsername(_ typed: String) -> String? {
        var s = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasPrefix("@") { s.removeFirst() }
        return s.range(of: "^[a-z0-9][a-z0-9._-]{2,39}$", options: .regularExpression) != nil ? s : nil
    }
}
