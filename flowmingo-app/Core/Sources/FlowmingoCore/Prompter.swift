import Foundation

/// Everything the prompter is doing: the script, where it is, and what is on
/// the talent's screen on top of the words. Every control goes through here:
/// a button, a key, or a desk record from the show (the website's operator,
/// the Script Op, KeyWi Bird, the director's TAKE).
public struct Prompter: Equatable {
    /// The Wrap button's countdown.
    public static let wrapSeconds: TimeInterval = 120
    /// A remote Back or Ahead lets go by itself after this long, unless a
    /// fresh record keeps it held (a deck sends one record per press).
    public static let holdExpiry: TimeInterval = 3
    /// How long a row change on the show waits for the TAKE's own cue before
    /// the talent lets go of a hold on its own.
    public static let releaseGrace: TimeInterval = 0.6

    public private(set) var motion = Motion()
    public private(set) var rows: [ScriptRow] = []
    /// Where each row's divider starts on the talent's canvas.
    public private(set) var rowTops: [Double] = []
    /// Where each row lands for a cue: its first line on the read line.
    public private(set) var landTops: [Double] = []
    /// Where each STOP line is.
    public private(set) var stopTops: [Double] = []

    public var look = Look()
    /// Every TAKE cues the prompter to that row.
    public var follow = true
    public var pace = false
    public var rehearsal = false
    public var clock = ClockState()
    /// What covers the script, if anything.
    public enum Slate: String, Equatable, CaseIterable { case none, standby, bars, tech }
    public var slate: Slate = .none
    public var slateOn: Bool { slate != .none }
    /// The question card (the Message button).
    public var message: String?

    // The show.
    /// The rundown row on air (its display number), once the show said.
    public private(set) var liveRow: Int?
    private var liveRowPrev: Int?
    /// The roll stopped at this row and waits for its TAKE.
    public private(set) var heldAtRow: Int?
    /// The talent is past the row on air.
    public private(set) var aheadOfLive = false
    private var seenHolds: Set<Int> = []
    private var pendingResume = false
    private var pendingSeek: (row: Int, payload: DeskPayload)?
    private var holdExpires: Date?
    private var release: (row: Int, held: Int, at: Date)?

    public init(script: String = Script.sample) {
        rows = Script.rows(script)
    }

    public static func == (a: Prompter, b: Prompter) -> Bool {
        a.motion == b.motion && a.rows == b.rows && a.look == b.look && a.clock == b.clock
            && a.slate == b.slate && a.message == b.message && a.follow == b.follow
            && a.liveRow == b.liveRow && a.heldAtRow == b.heldAtRow
    }

    // MARK: Script and layout

    /// New words. `keepPlace` is for a script that changed during the show:
    /// the read line stays where it is. Otherwise it goes back to the top.
    public mutating func setScript(_ text: String, keepPlace: Bool = false) {
        rows = Script.rows(text)
        rowTops = []
        landTops = []
        stopTops = []
        if !keepPlace {
            motion.roll(false)
            motion.jump(to: 0)
            heldAtRow = nil
        }
    }

    /// The talent screen laid the words out again. `end` is where the last
    /// line sits under the read line.
    public mutating func setLayout(rowTops tops: [Double], landTops lands: [Double]? = nil, stopTops stops: [Double] = [], end: Double) {
        let lands = lands ?? tops
        stopTops = stops
        // The same layout measured again (it is measured often, and can wobble
        // by a fraction of a point): nothing changed.
        if tops.count == rowTops.count, abs(end - motion.end) < 1,
           zip(tops, rowTops).allSatisfy({ abs($0 - $1) < 1 }) {
            landTops = lands
            return
        }
        let oldTops = rowTops, oldEnd = motion.end
        rowTops = tops
        landTops = lands
        // Grow the end first so nothing is clipped on the way.
        motion.setEnd(max(end, oldEnd))
        if !oldTops.isEmpty, oldTops.count == tops.count {
            // A text size change: keep each spot the same way through its row.
            motion.remap { Prompter.carry($0, from: oldTops, oldEnd, to: tops, end) }
        }
        motion.setEnd(end)
        if let p = pendingSeek {
            pendingSeek = nil
            seekRow(p.row, p.payload, retry: true)
        }
    }

    /// A spot in the old layout, at the same place in the same row of the new one.
    static func carry(_ x: Double, from old: [Double], _ oldEnd: Double, to new: [Double], _ newEnd: Double) -> Double {
        var i = 0
        for (k, top) in old.enumerated() where top <= x + 0.5 { i = k }
        let a = old[i], b = i + 1 < old.count ? old[i + 1] : oldEnd
        let c = new[i], d = i + 1 < new.count ? new[i + 1] : newEnd
        let through = b > a ? max(0, min(1, (x - a) / (b - a))) : 0
        return c + through * (d - c)
    }

    /// The row under the read line.
    public var currentRowIndex: Int? {
        guard !rowTops.isEmpty else { return nil }
        let here = motion.headedTo + 1
        var found = 0
        for (i, top) in rowTops.enumerated() where top <= here { found = i }
        return found
    }

    public var currentRow: ScriptRow? {
        guard let i = currentRowIndex, i < rows.count else { return nil }
        return rows[i]
    }

    /// The first row after the live row, for the NEXT chip.
    public var nextRow: ScriptRow? {
        guard let live = liveRow, heldAtRow == nil else { return nil }
        return rows.first { ($0.number ?? 0) > live }
    }

    public var heldRow: ScriptRow? {
        guard let held = heldAtRow else { return nil }
        return rows.first { $0.number == held }
    }

    /// Cue the prompter to a rundown row by its number.
    public mutating func cueRow(number: Int) {
        seekRow(number, DeskPayload())
    }

    // MARK: Controls

    /// What the app has to ask before a control can act.
    public enum Ask: Equatable { case message }

    /// A press. `down` is false when a held control is let go.
    @discardableResult
    public mutating func press(_ control: Control, down: Bool = true, now: Date = Date()) -> Ask? {
        if control.isHold {
            if down {
                motion.setHold(control == .back ? .back : .ahead)
                heldAtRow = nil
            } else if motion.hold.rawValue == control.rawValue {
                letGoOfHold()
            }
            holdExpires = nil
            return nil
        }
        guard down else { return nil }
        switch control {
        case .prev: stepRow(-1)
        case .next: stepRow(1)
        case .play: motion.rolling ? stop() : start()
        case .top: toTop()
        case .follow: follow.toggle()
        case .slower: motion.setSpeed(motion.speed - Motion.speedStep)
        case .faster: motion.setSpeed(motion.speed + Motion.speedStep)
        case .speed: break
        case .clock: applyClock(clockOn ? "clock_off" : "clock_timeofday", now: now)
        case .slate: if slate == .none { showSlate(.standby) } else { slate = .none }
        case .message:
            if message != nil { message = nil } else { return .message }
        case .wrap:
            if clock.mode == .wrap { clock.mode = .off } else { startWrap(Prompter.wrapSeconds, now: now) }
        case .clear: clearOverlays()
        case .back, .ahead: break
        }
        return nil
    }

    /// Send the talent a message. Empty words take it down.
    public mutating func sendMessage(_ words: String) {
        let w = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        message = w.isEmpty ? nil : String(w.prefix(280))
    }

    public mutating func setSpeed(_ value: Double) { motion.setSpeed(value) }

    private mutating func start() {
        heldAtRow = nil
        motion.roll(true)
    }

    private mutating func stop() {
        motion.roll(false)
        pendingResume = false
    }

    /// The operator dragged or scrolled the script. Works any time, rolling
    /// or not, and moves the script by that many canvas points.
    public mutating func nudge(by delta: Double) {
        motion.nudge(by: delta)
        recalcHolds()
    }

    private mutating func toTop() {
        stop()
        motion.jump(to: 0)
        heldAtRow = nil
        recalcHolds()
    }

    private mutating func letGoOfHold() {
        motion.setHold(.none)
        holdExpires = nil
        recalcHolds()
    }

    private mutating func showSlate(_ kind: Slate) {
        slate = kind
        stop()
    }

    private mutating func clearOverlays() {
        slate = .none
        clock.mode = .off
        message = nil
    }

    private mutating func startWrap(_ seconds: Double, now: Date) {
        clock.mode = .wrap
        clock.label = "Wrap up"
        clock.target = now.addingTimeInterval(seconds)
        clock.wrapSec = Int(seconds)
    }

    /// Prev row and Next row: glide to the row before or after the one under
    /// the read line. A second quick press counts from where the first one
    /// is headed.
    private mutating func stepRow(_ dir: Int) {
        guard let i = currentRowIndex, !landTops.isEmpty else { return }
        let target = dir > 0 ? i + 1 : max(0, i - 1)
        guard target < landTops.count else { return }
        heldAtRow = nil
        pendingResume = false
        motion.glide(to: landTops[target])
    }

    // MARK: The show

    /// The show's record named a row on air. The first time this screen sees
    /// one it only notes it, unless the show caller is live right now.
    public mutating func showMovedTo(row n: Int, now: Date) {
        guard n != liveRow else { return }
        // A lost cue must not strand the talent at HOLDING: give the TAKE's
        // own cue a moment, then let go on the record alone.
        if let held = heldAtRow, !motion.rolling, held <= n {
            release = (n, held, now.addingTimeInterval(Prompter.releaseGrace))
        }
        noteLiveRow(n)
    }

    private mutating func noteLiveRow(_ n: Int) {
        guard n >= 1, n != liveRow else { return }
        liveRowPrev = liveRow
        liveRow = n
        recalcHolds()
    }

    /// Every row past the live row that already sits at or above the read
    /// line is crossed, never a hold to stop at. Rebuilt on every live-row
    /// change and every jump.
    private mutating func recalcHolds() {
        seenHolds = []
        guard let live = liveRow else { return }
        let here = motion.position + 0.5
        for (i, row) in rows.enumerated() {
            guard let n = row.number, n > live, i < rowTops.count else { continue }
            if rowTops[i] <= here { seenHolds.insert(n) }
        }
    }

    /// Cue a row (seek_row_N). A TAKE moves the prompter only while Follow is
    /// on, and starts the roll only when it says so; otherwise the talent
    /// waits for Play. `advance` moves only a talent that is behind.
    mutating func seekRow(_ n: Int, _ p: DeskPayload, retry: Bool = false) {
        guard n >= 1 else { return }
        let backward = liveRow.map { live in n < live || (n == live && (liveRowPrev.map { n < $0 } ?? false)) } ?? false
        let advance = p.advance && !backward
        let forceRoll = p.take && p.roll
        let mayRoll = p.take ? forceRoll : true
        if p.take && !follow {
            noteLiveRow(n)
            return
        }
        guard let i = rows.firstIndex(where: { $0.number == n }), i < landTops.count else {
            // The words are not laid out yet: try once more after they are.
            if !retry { pendingSeek = (n, p) }
            if p.take { noteLiveRow(n) }
            return
        }
        let pos = motion.position
        let land = landTops[i]
        if advance {
            let after = rows.indices.first { $0 > i && ($0 < rowTops.count) && (rows[$0].number ?? 0) > n }
            let afterTop = after.map { rowTops[$0] } ?? .infinity
            if land - pos <= 8 && afterTop > pos {
                // Already inside row n: let go of the hold where the talent is.
                let resume = !motion.rolling && (forceRoll || (mayRoll && (heldAtRow != nil || pendingResume)))
                pendingResume = false
                noteLiveRow(n)
                heldAtRow = nil
                aheadOfLive = false
                recalcHolds()
                if resume { motion.roll(true) }
                return
            }
            if afterTop <= pos {
                // Past row n: stay put. Holding right at the next row is the
                // plan; anything further is AHEAD.
                if !motion.gliding { pendingResume = false }
                noteLiveRow(n)
                aheadOfLive = heldAtRow != n + 1
                recalcHolds()
                return
            }
        }
        aheadOfLive = false
        if !motion.rolling && (forceRoll || (mayRoll && heldAtRow != nil)) { pendingResume = true }
        else if !mayRoll || !motion.gliding { pendingResume = false }
        noteLiveRow(n)
        heldAtRow = nil
        motion.glide(to: land)
    }

    // MARK: Desk records

    /// Apply one control from the show. Returns false when it found nothing
    /// to do (a find with no match).
    @discardableResult
    public mutating func apply(_ c: DeskControl, now: Date = Date()) -> Bool {
        let a = c.action
        func tail(_ prefix: String) -> Double? { a.hasPrefix(prefix) ? Double(a.dropFirst(prefix.count)) : nil }

        if let v = tail("speed_set_") { motion.setSpeed(v); return true }
        if let v = tail("size_set_") { look.size = min(Look.sizeMax, max(Look.sizeMin, v.rounded())); return true }
        if let v = tail("seek_set_") {
            let pct = min(100, max(0, v))
            heldAtRow = nil
            motion.jump(to: motion.end * pct / 100)
            recalcHolds()
            return true
        }
        if let v = tail("seek_line_") {
            let n = min(200, max(-200, v))
            pendingResume = false
            motion.glide(to: motion.headedTo + n * look.linePitch)
            return true
        }
        if let v = tail("seek_row_") { seekRow(Int(v), c.payload); return true }
        if a == "seek_text" { return find(c.payload.query ?? "") }
        if a.hasPrefix("clock_") || a.hasPrefix("wrapup_") { applyClock(a, now: now); return true }
        if a == "question_on" { sendMessage(c.payload.text ?? ""); return true }
        if a == "question_off" { message = nil; return true }
        if a.hasPrefix("theme_") {
            let name = String(a.dropFirst(6))
            if Look.themes.contains(name) { look.theme = name }
            return true
        }
        switch a {
        case "overlays_clear": clearOverlays()
        case "slate_tech_on": showSlate(.tech)
        case "slate_bars_on": showSlate(.bars)
        case "slate_standby_on": showSlate(.standby)
        case "slate_tech_off", "slate_bars_off", "slate_standby_off": slate = .none
        case "hold_back", "hold_ahead":
            motion.setHold(a == "hold_back" ? .back : .ahead)
            heldAtRow = nil
            holdExpires = now.addingTimeInterval(Prompter.holdExpiry)
        case "hold_off": letGoOfHold()
        case "row_prev": stepRow(-1)
        case "row_next": stepRow(1)
        case "follow_on": follow = true
        case "follow_off": follow = false
        case "pace_on": pace = true
        case "pace_off": pace = false
        case "rehearsal_on": rehearsal = true; follow = false
        case "rehearsal_off": rehearsal = false; follow = true
        case "pause": stop()
        case "resume": start()
        case "speed_up": motion.setSpeed(motion.speed + 10)
        case "speed_down": motion.setSpeed(motion.speed - 10)
        case "size_up": look.size = min(Look.sizeMax, look.size + 4)
        case "size_down": look.size = max(Look.sizeMin, look.size - 4)
        case "align_left": look.align = .left
        case "align_center": look.align = .center
        case "align_right": look.align = .right
        case "mirror": look.mirror.toggle()
        case "rowinfo_on": look.rowInfo = true
        case "rowinfo_off": look.rowInfo = false
        case "readline_center": look.readLine = .center
        case "readline_high": look.readLine = .high
        case "width_narrow": look.width = .narrow
        case "width_normal": look.width = .normal
        case "width_wide": look.width = .wide
        case "brake_start": motion.drive = .brake
        case "boost_start": motion.drive = .boost
        case "brake_stop", "boost_stop": motion.drive = .normal
        case "direction_reverse": motion.reverse = true
        case "direction_forward": motion.reverse = false
        case "reset", "rewind": toTop()
        default: break   // hide_interface and fullscreen are the website's own window
        }
        return true
    }

    private mutating func applyClock(_ a: String, now: Date) {
        if a == "clock_off" { clock.mode = .off; clock.label = ""; clock.target = nil }
        else if a == "clock_timeofday" { clock.mode = .timeofday; clock.label = "Time"; clock.target = nil }
        else if a.hasPrefix("clock_until_") {
            let rest = String(a.dropFirst("clock_until_".count))
            let parts = rest.components(separatedBy: "_label_")
            let ms = Double(parts[0]) ?? now.timeIntervalSince1970 * 1000
            clock.mode = .countdown
            clock.label = parts.count > 1 ? Prompter.decodeLabel(parts[1]) : "Countdown"
            clock.target = Date(timeIntervalSince1970: ms / 1000)
        } else if a.hasPrefix("clock_duration_") {
            let sec = max(1, Double(a.dropFirst("clock_duration_".count)) ?? 60)
            clock.mode = .duration
            clock.label = "Duration"
            clock.target = now.addingTimeInterval(sec)
        } else if a.hasPrefix("wrapup_") {
            startWrap(max(1, Double(a.dropFirst("wrapup_".count)) ?? 300), now: now)
        } else if a == "clock_size_up" { clock.size = min(4, clock.size + 1) }
        else if a == "clock_size_down" { clock.size = max(0, clock.size - 1) }
    }

    /// The website writes a countdown's label with encodeURIComponent.
    static func decodeLabel(_ s: String) -> String {
        s.removingPercentEncoding ?? s
    }

    /// Find words: glide the first row holding them to the read line,
    /// looking forward from the read line first.
    private mutating func find(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty, !landTops.isEmpty else { return false }
        let start = (currentRowIndex ?? -1) + 1
        let order = Array(rows.indices.dropFirst(start)) + Array(rows.indices.prefix(start))
        guard let i = order.first(where: { i in
            i < landTops.count && (rows[i].text.lowercased().contains(q) || rows[i].name.lowercased().contains(q))
        }) else { return false }
        pendingResume = false
        heldAtRow = nil
        motion.glide(to: landTops[i])
        return true
    }

    // MARK: Each frame

    /// One frame of motion.
    public mutating func tick(_ seconds: Double, now: Date = Date()) {
        if let until = holdExpires, now >= until { letGoOfHold() }
        if let r = release, now >= r.at {
            release = nil
            if heldAtRow == r.held, !motion.rolling { seekRow(r.row, DeskPayload(advance: true)) }
        }
        let before = motion.position
        let wasGliding = motion.gliding
        motion.step(seconds)
        if wasGliding && !motion.gliding {
            // A cue landed.
            recalcHolds()
            if pendingResume && !motion.rolling { motion.roll(true) }
            pendingResume = false
            return
        }
        guard motion.rolling, !motion.gliding, motion.hold == .none, !motion.reverse else { return }
        // A STOP line in the words stops the roll as it reaches the read line.
        if stopTops.contains(where: { before < $0 && $0 <= motion.position }) {
            stop()
            return
        }
        checkRowHold()
    }

    /// Hold at the next row: the roll stops when a row beyond the one on air
    /// reaches the read line, and waits for the next TAKE.
    private mutating func checkRowHold() {
        guard let live = liveRow else { return }
        for (i, row) in rows.enumerated() {
            guard let n = row.number, n > live, i < rowTops.count else { continue }
            if seenHolds.contains(n) { continue }
            if rowTops[i] <= motion.position {
                seenHolds.insert(n)
                stop()
                heldAtRow = n
                aheadOfLive = false
            }
            return
        }
    }

    // MARK: Faces

    public var clockOn: Bool { clock.mode == .timeofday || clock.mode == .countdown || clock.mode == .duration }
    public var wrapEnds: Date? { clock.mode == .wrap ? clock.target : nil }

    public func face(_ control: Control) -> ControlFace {
        var f = ControlFace(label: control.label, symbol: control.symbol, value: "", lit: .off, held: false)
        switch control {
        case .play where motion.rolling:
            f.label = "Pause"
            f.symbol = "pause.fill"
        case .follow where follow:
            f.lit = .on
        case .speed:
            f.value = String(Int(motion.speed))
        case .clock where clockOn, .slate where slateOn, .message where message != nil, .wrap where wrapEnds != nil:
            f.lit = .air
        case .back where motion.hold == .back, .ahead where motion.hold == .ahead:
            f.held = true
        default:
            break
        }
        return f
    }

    /// Seconds left on the wrap countdown, never below zero.
    public func wrapLeft(now: Date) -> TimeInterval? {
        wrapEnds.map { max(0, $0.timeIntervalSince(now)) }
    }

    /// "1:05" for a countdown.
    public static func minutesSeconds(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    // MARK: The report

    /// Seconds left in the row under the read line and in the script, at the
    /// speed the talent reads.
    public var rowLeft: Double? {
        guard let i = currentRowIndex, motion.speed > 0 else { return nil }
        let next = i + 1 < rowTops.count ? rowTops[i + 1] : motion.end
        return max(0, next - motion.position) / motion.speed
    }

    public var scriptLeft: Double? {
        guard motion.speed > 0, motion.end > 0 else { return nil }
        return max(0, motion.end - motion.position) / motion.speed
    }

    /// How far through the script, 0 to 100.
    public var progress: Double {
        motion.end > 0 ? min(100, max(0, motion.position / motion.end * 100)) : 0
    }

    /// What this screen is doing, in the website's words. Every operator
    /// screen and KeyWi Bird light their keys from this.
    public func state(now: Date) -> [String: Any] {
        var clockState: [String: Any] = ["mode": clock.mode.rawValue, "label": clock.label,
                                         "targetTs": (clock.target?.timeIntervalSince1970 ?? 0) * 1000,
                                         "size": clock.size]
        if clock.mode == .wrap { clockState["wrapSec"] = clock.wrapSec }
        let row = currentRow
        var s: [String: Any] = [
            "status": motion.rolling ? "running" : "paused",
            "running": motion.rolling,
            "position": motion.position.rounded(),
            "offset": motion.headedTo.rounded(),
            "targetSpeed": motion.speed,
            "effectiveSpeed": motion.effectiveSpeed,
            "playing": motion.rolling,
            "speed": motion.speed,
            "size": look.size,
            "align": look.align.rawValue,
            "theme": look.theme,
            "mirrored": look.mirror,
            "rowInfoOn": look.rowInfo,
            "readLine": look.readLine.rawValue,
            "width": look.width.rawValue,
            "follow": follow,
            "hold": motion.hold == .none ? "" : motion.hold.rawValue,
            "pace": pace,
            "rehearsal": rehearsal,
            "standbyOn": slate == .standby,
            "techSlateOn": slate == .tech,
            "colorBarsOn": slate == .bars,
            "questionOn": message != nil,
            "questionText": message ?? "",
            "clockState": clockState,
            "ahead": aheadOfLive,
            "rowName": row?.name ?? "",
            "ts": (now.timeIntervalSince1970 * 1000).rounded(),
        ]
        s["heldAtRow"] = heldAtRow.map { $0 as Any } ?? NSNull()
        s["rowNum"] = row?.number.map { $0 as Any } ?? NSNull()
        s["rowLeftSec"] = rowLeft.map { $0.rounded() as Any } ?? NSNull()
        s["scriptLeftSec"] = scriptLeft.map { $0.rounded() as Any } ?? NSNull()
        return s
    }
}

/// The clock on the talent screen: time of day, a countdown to a time, a
/// timer, or the wrap.
public struct ClockState: Equatable {
    public enum Mode: String, Equatable { case off, timeofday, countdown, duration, wrap }
    public var mode = Mode.off
    public var label = ""
    public var target: Date?
    /// 0 to 4; 1 is regular.
    public var size = 1
    public var wrapSec = 0

    public init() {}

    /// Seconds left on a countdown, timer or wrap.
    public func left(now: Date) -> Double? {
        guard mode != .off, mode != .timeofday, let target else { return nil }
        return max(0, target.timeIntervalSince(now))
    }

    /// The overlay's scale for its size (the website's --pt-ovl-scale).
    public var scale: Double { [0.85, 1, 1.2, 1.45, 1.75][max(0, min(4, size))] }
}
