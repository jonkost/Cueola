import Foundation

/// The prompter desk: one small record per control in the show's shared
/// record (`prompter.desk.<family>`). The website's operator, the Script Op
/// and KeyWi Bird all write here; the talent screen applies any record it has
/// not applied yet. A port of the website's receiver (cueola-prompter-desk.js).
public enum Desk {
    /// A talent that just linked replays a look record only if it is this
    /// recent.
    public static let replayMaxAge: TimeInterval = 6 * 60 * 60
    /// The look of the show: safe to replay on a talent that just linked.
    /// Never a play, a seek or a scroll.
    static let replayFamilies: Set<String> = ["slate", "question", "clock", "wrap", "clear", "rowinfo", "readline", "width", "follow", "pace"]

    public static func family(of action: String) -> String {
        let a = action
        if a.isEmpty { return "" }
        if a == "pause" || a == "resume" { return "play" }
        if a == "speed_up" || a == "speed_down" || a.hasPrefix("speed_set_") { return "speed" }
        if a == "size_up" || a == "size_down" || a.hasPrefix("size_set_") { return "size" }
        if a.hasPrefix("seek_line_") { return "nudge" }
        if a.hasPrefix("seek_") || a.hasPrefix("row_") || a == "reset" || a == "rewind" { return "seek" }
        let prefixes: [(String, String)] = [("hold_", "hold"), ("follow_", "follow"), ("pace_", "pace"),
                                            ("rehearsal_", "rehearsal"), ("align_", "align"), ("theme_", "theme"),
                                            ("direction_", "direction"), ("brake_", "brake"), ("boost_", "boost"),
                                            ("slate_", "slate"), ("question_", "question")]
        for (p, f) in prefixes where a.hasPrefix(p) { return f }
        if a == "clock_size_up" || a == "clock_size_down" { return "clocksize" }
        if a.hasPrefix("clock_") { return "clock" }
        if a.hasPrefix("wrapup_") { return "wrap" }
        if a == "overlays_clear" { return "clear" }
        if a.hasPrefix("rowinfo_") { return "rowinfo" }
        if a.hasPrefix("readline_") { return "readline" }
        if a.hasPrefix("width_") { return "width" }
        if a == "mirror" { return "mirror" }
        if a == "hide_interface" { return "panel" }
        if a == "fullscreen" { return "fullscreen" }
        return "other"
    }
}

/// One control to apply.
public struct DeskControl: Equatable {
    public var family: String
    public var id: String
    public var action: String
    public var at: Double
    public var by: String
    public var source: String
    public var payload: DeskPayload

    public init(family: String, id: String, action: String, at: Double = 0, by: String = "", source: String = "", payload: DeskPayload = DeskPayload()) {
        self.family = family; self.id = id; self.action = action; self.at = at; self.by = by; self.source = source; self.payload = payload
    }
}

/// What a control can carry with it.
public struct DeskPayload: Equatable {
    /// A TAKE from the rundown.
    public var take = false
    /// The TAKE may start the roll (no operator is linked).
    public var roll = false
    /// Only move if the talent is behind this row.
    public var advance = false
    /// The row's planned length, for pace.
    public var secs: Double = 0
    /// A question's words.
    public var text: String?
    /// Words to find in the script.
    public var query: String?

    public init(take: Bool = false, roll: Bool = false, advance: Bool = false, secs: Double = 0, text: String? = nil, query: String? = nil) {
        self.take = take; self.roll = roll; self.advance = advance; self.secs = secs; self.text = text; self.query = query
    }

    public init(_ raw: Any?) {
        let p = raw as? [String: Any] ?? [:]
        take = (p["take"] as? Bool) == true
        roll = (p["roll"] as? Bool) == true
        advance = (p["advance"] as? Bool) == true
        secs = Wire.number(p["secs"]) ?? 0
        text = Wire.string(p["text"])
        query = Wire.string(p["q"])
    }
}

/// The talent's side of the desk.
public struct DeskReceiver {
    private var seen: [String: String] = [:]
    private var booted = false
    private var nudgeWriter: String?
    private var nudgeSeenTotal = 0.0

    public init() {}

    /// The whole desk from the show's record. Returns the controls to apply
    /// now, oldest first. The first call is the link: it replays only the
    /// look of the show and remembers everything else as seen. Records this
    /// screen wrote itself (`me`) are noted and skipped.
    public mutating func adopt(_ desk: [String: Any]?, now: Date, me: String = "") -> [DeskControl] {
        let first = !booted
        booted = true
        guard let desk else { return [] }
        let nowMs = now.timeIntervalSince1970 * 1000
        var out: [DeskControl] = []
        for family in desk.keys.sorted() {
            guard let record = desk[family] as? [String: Any],
                  let id = Wire.string(record["id"]), !id.isEmpty,
                  let action = Wire.string(record["action"]), !action.isEmpty,
                  seen[family] != id else { continue }
            seen[family] = id
            let by = Wire.string(record["by"]) ?? ""
            let at = Wire.number(record["at"]) ?? 0
            if first {
                if family == "nudge" {
                    nudgeWriter = by
                    nudgeSeenTotal = Wire.number(record["total"]) ?? 0
                    continue
                }
                if !Desk.replayFamilies.contains(family) { continue }
                if abs(nowMs - at) > Desk.replayMaxAge * 1000 { continue }
            }
            if !me.isEmpty && by == me { continue }
            var control = DeskControl(family: family, id: id, action: action, at: at, by: by,
                                      source: Wire.string(record["source"]) ?? "",
                                      payload: DeskPayload(record["payload"]))
            if family == "nudge" {
                let owed = nudgeOwed(record, by: by)
                if owed == 0 { continue }
                control.action = "seek_line_" + DeskReceiver.number(owed)
            }
            out.append(control)
        }
        return out.sorted { $0.at < $1.at }
    }

    /// A scroll record, turned into the lines still owed. The sender keeps a
    /// running total, so skipped records still add up to the right place.
    private mutating func nudgeOwed(_ record: [String: Any], by: String) -> Double {
        let total = Wire.number(record["total"])
        let last = Wire.number(record["last"]) ?? 0
        var owed: Double
        if let total, by == nudgeWriter { owed = total - nudgeSeenTotal } else { owed = last }
        nudgeWriter = by
        nudgeSeenTotal = total ?? 0
        owed = (owed * 1000).rounded() / 1000
        return max(-200, min(200, owed))
    }

    static func number(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(v)
    }
}
