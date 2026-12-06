import Foundation

/// Outrangutan's clock: what playback is rolling and how long it has left,
/// read from the show's `outrangutan.live` record (the same record the
/// rundown's playback strip and KeyWi Bird read). Counted the same way as
/// the website's playoutNow(): a playing clip counts down from when the
/// record arrived, a paused one is frozen, a still with no timer is HOLD.
public struct PlaybackClock: Equatable {
    public enum Phase: String, Equatable { case pre, play, pause, hold }

    public var name: String
    public var phase: Phase
    /// When the clip ends (playing), or nil.
    public var endsAt: Date?
    /// Seconds left, frozen (paused or pre-wait), or nil.
    public var frozenLeft: Double?
    public var duration: Double

    /// nil when nothing is playing.
    public static func from(live: [String: Any]?, receivedAt: Date) -> PlaybackClock? {
        guard let live, let status = Wire.string(live["status"]), status != "idle",
              let cueId = Wire.string(live["cueId"]), !cueId.isEmpty else { return nil }
        let name = Wire.string(live["name"]).flatMap { $0.isEmpty ? nil : $0 } ?? "Playback"
        let type = Wire.string(live["type"]) ?? ""
        let dur = Wire.number(live["dur"]) ?? 0
        let remaining = Wire.number(live["remaining"])
        let held = (live["hold"] as? Bool) == true || (type == "image" && !(dur > 0))
        switch status {
        case "play" where held, "pause" where held:
            return PlaybackClock(name: name, phase: .hold, endsAt: nil, frozenLeft: nil, duration: dur)
        case "play":
            return PlaybackClock(name: name, phase: .play,
                                 endsAt: remaining.map { receivedAt.addingTimeInterval($0) },
                                 frozenLeft: nil, duration: dur)
        case "pause":
            return PlaybackClock(name: name, phase: .pause, endsAt: nil, frozenLeft: remaining, duration: dur)
        case "pre":
            return PlaybackClock(name: name, phase: .pre, endsAt: nil, frozenLeft: remaining, duration: dur)
        default:
            return nil
        }
    }

    /// Seconds left right now, or nil for HOLD or an unknown length.
    public func left(now: Date) -> Double? {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        return frozenLeft.map { max(0, $0) }
    }

    /// What the clock reads: "0:42", or "HOLD".
    public func reading(now: Date) -> String {
        if phase == .hold { return "HOLD" }
        guard let s = left(now: now) else { return "--:--" }
        return Prompter.minutesSeconds(s)
    }

    /// The small word above it.
    public var label: String {
        switch phase {
        case .play: return "CLIP ENDS IN"
        case .pause: return "CLIP PAUSED"
        case .pre: return "CLIP STARTS IN"
        case .hold: return "STILL ON AIR"
        }
    }

    /// The last ten seconds of a playing clip: time to get ready to talk.
    public func urgent(now: Date) -> Bool {
        phase == .play && (left(now: now) ?? 99) <= 10
    }
}
