import Foundation

/// How the script moves. One position, one speed, the same rules as the
/// website's prompter (cueola-prompter-engine.js), so the copy rolls the same
/// on a website screen and in the app.
///
/// Speed is in points per second on the talent screen's canvas. The speed
/// number the operator sees (5 to 200) is that same number: at 60 the copy
/// moves 60 points a second.
public struct Motion: Equatable {
    public static let speedMin = 5.0
    public static let speedMax = 200.0
    public static let speedStep = 5.0
    /// A held Back or Ahead: two and a half times the speed, never slower
    /// than 120 (so a slow roll still shuttles), never faster than 300.
    static let holdFactor = 2.5
    static let holdMin = 120.0
    static let holdCap = 300.0
    /// The ramp to a new speed (and from still at Play).
    static let easeSeconds = 0.27
    /// A frame after a stall never moves more than this much time.
    static let stepCap = 0.1

    public enum Hold: String, Equatable { case none, back, ahead }
    /// KeyWi Bird's dials: brake to a quarter (never under 2), boost to two
    /// and a half times (never over 300), or roll backward.
    public enum Drive: String, Equatable { case normal, brake, boost }

    /// Where the read line is in the script, in canvas points from the top.
    public private(set) var position: Double = 0
    /// How fast the copy is moving right now (eases toward the speed).
    public private(set) var velocity: Double = 0
    /// The end of the script: the furthest the position can go.
    public private(set) var end: Double = 0
    /// How fast the copy moves when nothing is held, with brake and boost.
    public var effectiveSpeed: Double { rolling ? abs(cruiseIfRolling) : 0 }
    var cruiseIfRolling: Double {
        var v = speed
        if drive == .brake { v = max(2, speed * 0.25) }
        if drive == .boost { v = min(speed * Motion.holdFactor, Motion.holdCap) }
        return v
    }
    /// The speed the operator set.
    public private(set) var speed: Double = 60
    public private(set) var rolling = false
    public private(set) var hold: Hold = .none
    public var drive: Drive = .normal
    public var reverse = false

    struct Glide: Equatable {
        var from: Double, to: Double, v0: Double, duration: Double, t: Double
    }
    private var glide: Glide?

    public init(speed: Double = 60) {
        self.speed = Motion.clamp(speed, Motion.speedMin, Motion.speedMax)
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { max(lo, min(hi, v)) }

    /// How long a cue takes, from how far it goes: short hops stay quick,
    /// long jumps stay readable (0.55 to 2 seconds, the website's timing).
    public static func glideSeconds(_ distance: Double) -> Double {
        clamp(0.45 + abs(distance) * 0.0008, 0.55, 2.0)
    }

    /// The speed the copy wants right now, with a held button applied.
    var cruise: Double {
        switch hold {
        case .back: return -Motion.clamp(speed * Motion.holdFactor, Motion.holdMin, Motion.holdCap)
        case .ahead: return Motion.clamp(speed * Motion.holdFactor, Motion.holdMin, Motion.holdCap)
        case .none:
            guard rolling else { return 0 }
            return reverse ? -cruiseIfRolling : cruiseIfRolling
        }
    }

    public var gliding: Bool { glide != nil }
    /// Where the copy is headed: mid-glide, that is where it will land.
    public var headedTo: Double { glide?.to ?? position }

    public mutating func setEnd(_ value: Double) {
        end = max(0, value)
        position = Motion.clamp(position, 0, end)
        if glide != nil { glide!.to = Motion.clamp(glide!.to, 0, end) }
    }

    public mutating func setSpeed(_ value: Double) {
        speed = Motion.clamp(value.rounded(), Motion.speedMin, Motion.speedMax)
    }

    public mutating func roll(_ on: Bool) { rolling = on }

    public mutating func setHold(_ value: Hold) { hold = value }

    /// A cue: glide to a spot with a soft start and a soft landing, ending at
    /// the rolling speed so the roll carries straight on.
    public mutating func glide(to spot: Double) {
        let dest = Motion.clamp(spot, 0, end)
        glide = Glide(from: position, to: dest, v0: velocity, duration: Motion.glideSeconds(dest - position), t: 0)
    }

    /// A hard set, with no travel (Top, a new script).
    public mutating func jump(to spot: Double) {
        glide = nil
        position = Motion.clamp(spot, 0, end)
        velocity = cruise
    }

    /// A hand on the script (a drag or a scroll wheel): move it right away.
    /// Any glide toward a cue ends; a roll carries on from the new spot.
    public mutating func nudge(by delta: Double) {
        glide = nil
        position = Motion.clamp(position + delta, 0, end)
    }

    /// The copy itself moved (a text size change): carry the position with
    /// it so the line under the read line stays put.
    public mutating func shift(by delta: Double) {
        position = Motion.clamp(position + delta, 0, end)
        if glide != nil { glide!.to = Motion.clamp(glide!.to + delta, 0, end) }
    }

    /// The words were laid out again (a new text size): move every spot the
    /// copy is at or headed to through the same map, so nothing jumps.
    public mutating func remap(_ map: (Double) -> Double) {
        position = Motion.clamp(map(position), 0, end)
        if var g = glide {
            g.from = map(g.from)
            g.to = Motion.clamp(map(g.to), 0, end)
            glide = g
        }
    }

    /// One frame. Returns true when the copy reached the end and stopped.
    @discardableResult
    public mutating func step(_ seconds: Double) -> Bool {
        let dt = Motion.clamp(seconds, 0, Motion.stepCap)
        let want = cruise
        if var g = glide {
            // The landing spot rides the roll, so landing hands straight back
            // to the roll with no seam.
            g.to = Motion.clamp(g.to + want * dt, 0, end)
            g.t += dt
            let u = Motion.clamp(g.t / g.duration, 0, 1)
            let u2 = u * u, u3 = u2 * u
            let h00 = 2 * u3 - 3 * u2 + 1, h10 = u3 - 2 * u2 + u
            let h01 = -2 * u3 + 3 * u2, h11 = u3 - u2
            let p = h00 * g.from + h10 * g.duration * g.v0 + h01 * g.to + h11 * g.duration * want
            if dt > 0 { velocity = (p - position) / dt }
            position = p
            if u >= 1 {
                position = g.to
                velocity = want
                glide = nil
            } else {
                glide = g
            }
        } else {
            // Ease to the wanted speed: Play, a speed change and a held
            // button all ramp instead of jumping.
            let k = 1 - exp(-dt / Motion.easeSeconds)
            velocity += (want - velocity) * k
            if abs(velocity - want) < 0.5 { velocity = want }
            position += velocity * dt
        }
        if position >= end && want > 0 {
            position = end
            velocity = 0
            glide = nil
            rolling = false
            hold = .none
            return true
        }
        if position <= 0 && want < 0 {
            position = 0
            velocity = 0
            glide = nil
        } else {
            position = Motion.clamp(position, 0, end)
        }
        return false
    }
}
