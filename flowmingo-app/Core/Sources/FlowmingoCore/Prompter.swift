import Foundation

/// Everything the prompter is doing: the script, where it is, and what is on
/// the talent's screen on top of the words. Every press of a control goes
/// through here, from a button, a key or (later) the show link.
public struct Prompter: Equatable {
    public static let wrapSeconds: TimeInterval = 120

    public private(set) var motion = Motion()
    public private(set) var rows: [ScriptRow] = []
    /// Where each row starts on the talent's canvas. The talent screen
    /// measures this; until it has, row jumps do nothing.
    public private(set) var rowTops: [Double] = []

    /// Every TAKE cues the prompter to that row (used once the show is linked).
    public var follow = true
    public var clockOn = false
    public var slateOn = false
    public var message: String?
    public var wrapEnds: Date?

    public init(script: String = Script.sample) {
        rows = Script.rows(script)
    }

    // MARK: Script and layout

    /// New words. The read line goes back to the top.
    public mutating func setScript(_ text: String) {
        rows = Script.rows(text)
        rowTops = []
        motion.roll(false)
        motion.jump(to: 0)
    }

    /// The talent screen laid the words out again. `end` is where the last
    /// line sits under the read line.
    public mutating func setLayout(rowTops tops: [Double], end: Double) {
        // The same layout measured again (it is measured often, and can wobble
        // by a fraction of a point): nothing changed.
        if tops.count == rowTops.count, abs(end - motion.end) < 1,
           zip(tops, rowTops).allSatisfy({ abs($0 - $1) < 1 }) {
            return
        }
        let oldTops = rowTops, oldEnd = motion.end
        rowTops = tops
        // Grow the end first so nothing is clipped on the way.
        motion.setEnd(max(end, oldEnd))
        if !oldTops.isEmpty, oldTops.count == tops.count {
            // A text size change: keep each spot the same way through its row.
            motion.remap { Prompter.carry($0, from: oldTops, oldEnd, to: tops, end) }
        }
        motion.setEnd(end)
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

    /// Cue the prompter to a rundown row by its number (the director's TAKE).
    public mutating func cueRow(number: Int) {
        guard let i = rows.firstIndex(where: { $0.number == number }), i < rowTops.count else { return }
        motion.glide(to: rowTops[i])
    }

    // MARK: Controls

    /// What the app has to ask before a control can act.
    public enum Ask: Equatable { case message }

    /// A press. `down` is false when a held control is let go.
    @discardableResult
    public mutating func press(_ control: Control, down: Bool = true, now: Date = Date()) -> Ask? {
        if control.isHold {
            if down { motion.setHold(control == .back ? .back : .ahead) }
            else if motion.hold.rawValue == control.rawValue { motion.setHold(.none) }
            return nil
        }
        guard down else { return nil }
        switch control {
        case .prev:
            if let i = currentRowIndex, !rowTops.isEmpty { motion.glide(to: rowTops[max(0, i - 1)]) }
        case .next:
            if let i = currentRowIndex, i + 1 < rowTops.count { motion.glide(to: rowTops[i + 1]) }
        case .play:
            motion.roll(!motion.rolling)
        case .top:
            motion.roll(false)
            motion.jump(to: 0)
        case .follow:
            follow.toggle()
        case .slower:
            motion.setSpeed(motion.speed - Motion.speedStep)
        case .faster:
            motion.setSpeed(motion.speed + Motion.speedStep)
        case .speed:
            break
        case .clock:
            if clockOn { clockOn = false } else { clockOn = true; wrapEnds = nil }
        case .slate:
            slateOn.toggle()
        case .message:
            if message != nil { message = nil } else { return .message }
        case .wrap:
            if wrapEnds != nil { wrapEnds = nil } else { wrapEnds = now.addingTimeInterval(Prompter.wrapSeconds); clockOn = false }
        case .clear:
            clockOn = false
            slateOn = false
            message = nil
            wrapEnds = nil
        case .back, .ahead:
            break
        }
        return nil
    }

    /// Send the talent a message. Empty words take it down.
    public mutating func sendMessage(_ words: String) {
        let w = words.trimmingCharacters(in: .whitespacesAndNewlines)
        message = w.isEmpty ? nil : w
    }

    public mutating func setSpeed(_ value: Double) { motion.setSpeed(value) }

    /// One frame of motion.
    public mutating func tick(_ seconds: Double) { motion.step(seconds) }

    // MARK: Faces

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
}
