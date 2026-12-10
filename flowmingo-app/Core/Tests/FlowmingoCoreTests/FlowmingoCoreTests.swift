import XCTest
@testable import FlowmingoCore

final class ScriptTests: XCTestCase {
    func testRowsSplitOnNumberedHeaders() {
        let rows = Script.rows("Hello\n\n[1] Open\nGood morning.\n\n[2]  Weather \nSun today.\n")
        XCTAssertEqual(rows.map(\.number), [nil, 1, 2])
        XCTAssertEqual(rows[1].text, "Good morning.")
        XCTAssertEqual(rows[2].name, "Weather")
        XCTAssertEqual(rows[2].title, "2  WEATHER")
    }

    func testEmptyWordsBeforeFirstRowAreDropped() {
        XCTAssertEqual(Script.rows("\n\n[1] Open\nHi").count, 1)
    }

    func testBracketWordsAreNotHeadersOrCounted() {
        let rows = Script.rows("[1] Open\n[Pause] Hello there")
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].wordCount, 2)
    }
}

final class MotionTests: XCTestCase {
    func run(_ m: inout Motion, seconds: Double) {
        var t = 0.0
        while t < seconds { m.step(1.0 / 60); t += 1.0 / 60 }
    }

    func testPlayRollsAtTheSpeed() {
        var m = Motion(speed: 60)
        m.setEnd(10_000)
        m.roll(true)
        run(&m, seconds: 3)
        // About 60 a second once the ramp is done (the ramp loses a little).
        XCTAssertEqual(m.velocity, 60, accuracy: 0.01)
        XCTAssertEqual(m.position, 180 - 60 * 0.27, accuracy: 3)
    }

    func testSpeedStaysInRange() {
        var m = Motion()
        m.setSpeed(1)
        XCTAssertEqual(m.speed, 5)
        m.setSpeed(999)
        XCTAssertEqual(m.speed, 200)
    }

    func testStopsAtTheEnd() {
        var m = Motion(speed: 200)
        m.setEnd(100)
        m.roll(true)
        run(&m, seconds: 2)
        XCTAssertEqual(m.position, 100)
        XCTAssertFalse(m.rolling)
    }

    func testHoldBackMovesBackwardWhilePaused() {
        var m = Motion(speed: 60)
        m.setEnd(10_000)
        m.jump(to: 1000)
        m.setHold(.back)
        run(&m, seconds: 1)
        XCTAssertLessThan(m.position, 950)
        m.setHold(.none)
        run(&m, seconds: 2)   // the ease to still takes about a second and a half
        XCTAssertEqual(m.velocity, 0)
    }

    func testGlideLandsOnTheSpot() {
        var m = Motion()
        m.setEnd(10_000)
        m.glide(to: 2000)
        run(&m, seconds: 2.1)
        XCTAssertEqual(m.position, 2000, accuracy: 0.001)
        XCTAssertFalse(m.gliding)
    }

    func testGlideWhileRollingCarriesOn() {
        var m = Motion(speed: 60)
        m.setEnd(10_000)
        m.roll(true)
        run(&m, seconds: 1)
        m.glide(to: 3000)
        run(&m, seconds: 2.1)
        XCTAssertGreaterThan(m.position, 3000)
        XCTAssertEqual(m.velocity, 60, accuracy: 0.5)
    }

    func testAStallNeverLeaps() {
        var m = Motion(speed: 200)
        m.setEnd(10_000)
        m.roll(true)
        m.step(5)   // five seconds lost: counts as a tenth
        XCTAssertLessThan(m.position, 21)
    }
}

final class PrompterTests: XCTestCase {
    func laidOut() -> Prompter {
        var p = Prompter()
        p.setLayout(rowTops: [0, 400, 900, 1300, 1700], end: 2000)
        return p
    }

    func settle(_ p: inout Prompter) { for _ in 0..<200 { p.tick(1.0 / 60) } }

    func testPlayTurnsToPause() {
        var p = laidOut()
        XCTAssertEqual(p.face(.play).label, "Play")
        p.press(.play)
        XCTAssertEqual(p.face(.play).label, "Pause")
        XCTAssertEqual(p.face(.play).symbol, "pause.fill")
    }

    func testNextAndPrevRow() {
        var p = laidOut()
        p.press(.next)
        settle(&p)
        XCTAssertEqual(p.motion.position, 400, accuracy: 0.01)
        XCTAssertEqual(p.currentRow?.number, 2)
        p.press(.next)
        settle(&p)
        XCTAssertEqual(p.currentRow?.number, 3)
        p.press(.prev)
        settle(&p)
        XCTAssertEqual(p.currentRow?.number, 2)
    }

    func testTwoQuickNextsGoTwoRows() {
        var p = laidOut()
        p.press(.next)
        p.tick(0.05)
        p.press(.next)
        settle(&p)
        XCTAssertEqual(p.currentRow?.number, 3)
    }

    func testScrollMovesTheScriptAnyTime() {
        var p = laidOut()
        p.nudge(by: 250)
        XCTAssertEqual(p.motion.position, 250, accuracy: 0.01)
        p.nudge(by: -1000)
        XCTAssertEqual(p.motion.position, 0, accuracy: 0.01)
        p.nudge(by: 5000)
        XCTAssertEqual(p.motion.position, 2000, accuracy: 0.01)
        // While rolling, the roll carries on from the new spot.
        p.press(.top)
        p.press(.play)
        p.nudge(by: 500)
        p.tick(0.5)
        XCTAssertTrue(p.motion.rolling)
        XCTAssertGreaterThan(p.motion.position, 500)
        // A scroll ends a glide toward a cue.
        p.press(.play)
        p.press(.next)
        p.tick(0.05)
        let here = p.motion.position
        p.nudge(by: 10)
        settle(&p)
        // It stays near where the hand left it (Pause still eases to a
        // stop), well short of row 3 at 900 that the cue was headed for.
        XCTAssertLessThan(p.motion.position, here + 100)
    }

    func testTopStopsAndGoesHome() {
        var p = laidOut()
        p.press(.play)
        settle(&p)
        p.press(.top)
        XCTAssertEqual(p.motion.position, 0)
        XCTAssertFalse(p.motion.rolling)
    }

    func testSpeedButtonsStepByFive() {
        var p = laidOut()
        p.press(.faster)
        XCTAssertEqual(p.face(.speed).value, "65")
        p.press(.slower)
        p.press(.slower)
        XCTAssertEqual(p.face(.speed).value, "55")
    }

    func testHoldButtonsLetGo() {
        var p = laidOut()
        p.press(.ahead)
        XCTAssertTrue(p.face(.ahead).held)
        p.press(.back, down: false)   // the other one let go: no change
        XCTAssertTrue(p.face(.ahead).held)
        p.press(.ahead, down: false)
        XCTAssertFalse(p.face(.ahead).held)
    }

    func testOnScreenThingsLightAndClear() {
        var p = laidOut()
        let now = Date(timeIntervalSince1970: 1000)
        p.press(.clock, now: now)
        p.press(.slate, now: now)
        XCTAssertEqual(p.press(.message, now: now), .message)
        p.sendMessage("  Wrap in one  ")
        XCTAssertEqual(p.message, "Wrap in one")
        XCTAssertEqual(p.face(.clock).lit, .air)
        XCTAssertEqual(p.face(.message).lit, .air)
        p.press(.wrap, now: now)
        XCTAssertFalse(p.clockOn, "the wrap countdown takes the clock's place")
        XCTAssertEqual(p.wrapLeft(now: now.addingTimeInterval(30)), 90)
        p.press(.clear, now: now)
        XCTAssertFalse(p.slateOn)
        XCTAssertNil(p.message)
        XCTAssertNil(p.wrapEnds)
    }

    func testCueRowByNumber() {
        var p = laidOut()
        p.cueRow(number: 4)
        settle(&p)
        XCTAssertEqual(p.currentRow?.number, 4)
    }

    func testTextSizeChangeKeepsThePlaceInTheRow() {
        var p = laidOut()
        p.press(.next)
        settle(&p)
        p.press(.ahead)
        for _ in 0..<30 { p.tick(1.0 / 60) }
        p.press(.ahead, down: false)
        settle(&p)
        let before = p.motion.position
        let through = (before - 400) / 500
        // Everything twice as tall.
        p.setLayout(rowTops: [0, 800, 1800, 2600, 3400], end: 4000)
        XCTAssertEqual(p.currentRow?.number, 2)
        XCTAssertEqual((p.motion.position - 800) / 1000, through, accuracy: 0.001)
    }

    func testRemeasureMidGlideDoesNotPush() {
        var p = laidOut()
        p.press(.next)
        p.tick(1.0 / 60)
        // The screen measures again, a fraction of a point off, every frame.
        for k in 0..<120 {
            let wobble = k % 2 == 0 ? 0.4 : -0.3
            p.setLayout(rowTops: [0, 400 + wobble, 900, 1300, 1700], end: 2000)
            p.tick(1.0 / 60)
        }
        settle(&p)
        XCTAssertEqual(p.motion.position, 400, accuracy: 1)
        XCTAssertEqual(p.currentRow?.number, 2)
    }

    func testTextSizeChangeMidGlideStillLandsOnTheRow() {
        var p = laidOut()
        p.press(.next)
        for _ in 0..<20 { p.tick(1.0 / 60) }
        p.setLayout(rowTops: [0, 800, 1800, 2600, 3400], end: 4000)
        settle(&p)
        XCTAssertEqual(p.motion.position, 800, accuracy: 1)
    }

    func testMinutesSeconds() {
        XCTAssertEqual(Prompter.minutesSeconds(120), "2:00")
        XCTAssertEqual(Prompter.minutesSeconds(64.2), "1:05")
        XCTAssertEqual(Prompter.minutesSeconds(0), "0:00")
    }
}

final class FormattingTests: XCTestCase {
    func testSpeakerTag() {
        XCTAssertEqual(Formatting.speaker("Host:"), "HOST")
        XCTAssertEqual(Formatting.speaker("CO-ANCHOR:"), "CO-ANCHOR")
        XCTAssertNil(Formatting.speaker("This is a long sentence that ends:"))
        XCTAssertNil(Formatting.speaker("12:"))
    }

    func testPunchAndNote() {
        XCTAssertEqual(Formatting.runs("Tonight, *three big stories* [turn to camera 2] now."),
                       [Run("Tonight, "), Run("three big stories", .punch), Run(" "), Run("TURN TO CAMERA 2", .note), Run(" now.")])
        XCTAssertEqual(Formatting.runs("a **bold** b"), [Run("a "), Run("bold", .punch), Run(" b")])
        XCTAssertEqual(Formatting.runs("2*3*4"), [Run("2*3*4")])
    }

    func testStopAndDeadMarks() {
        let lines = Formatting.lines("HOST:\nHello [UPDATE] there.\n\nNext line\n[STOP]")
        XCTAssertEqual(lines, [
            .speaker("HOST"),
            .words([Run("Hello there.")], gapBefore: false),
            .words([Run("Next line")], gapBefore: true),
            .stop("STOP", before: [], after: [])
        ])
        if case .stop(let label, _, _) = Formatting.lines("[Technical difficulties, stand by]")[0] {
            XCTAssertEqual(label, "STOP · TECHNICAL DIFFICULTIES")
        } else { XCTFail() }
    }
}

final class PlaybackClockTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testPlayingClipCountsDown() {
        let c = PlaybackClock.from(live: ["status": "play", "cueId": "c1", "name": "Package", "type": "video", "dur": 90, "remaining": 42], receivedAt: t0)!
        XCTAssertEqual(c.phase, .play)
        XCTAssertEqual(c.reading(now: t0), "0:42")
        XCTAssertEqual(c.reading(now: t0.addingTimeInterval(40)), "0:02")
        XCTAssertTrue(c.urgent(now: t0.addingTimeInterval(35)))
        XCTAssertEqual(c.reading(now: t0.addingTimeInterval(99)), "0:00")
    }

    func testPausedIsFrozenAndStillIsHold() {
        let p = PlaybackClock.from(live: ["status": "pause", "cueId": "c1", "type": "video", "dur": 90, "remaining": 30], receivedAt: t0)!
        XCTAssertEqual(p.reading(now: t0.addingTimeInterval(20)), "0:30")
        let h = PlaybackClock.from(live: ["status": "play", "cueId": "c2", "type": "image", "remaining": NSNull(), "hold": true], receivedAt: t0)!
        XCTAssertEqual(h.reading(now: t0), "HOLD")
    }

    func testIdleIsNothing() {
        XCTAssertNil(PlaybackClock.from(live: ["status": "idle"], receivedAt: t0))
        XCTAssertNil(PlaybackClock.from(live: nil, receivedAt: t0))
    }
}
