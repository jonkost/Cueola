import XCTest
@testable import FlowmingoCore

/// The script made from the rundown, the same way the website makes it.
final class ShowScriptTests: XCTestCase {
    func beat(_ info: String, _ script: [String: Any]? = nil, style: String? = nil, disabled: Bool = false) -> [String: Any] {
        var b: [String: Any] = ["info": info]
        if let script { b["cues"] = ["script": script] }
        if let style { b["style"] = style }
        if disabled { b["disabled"] = true }
        return b
    }

    func testRowsFromTheRundown() {
        let beats = [
            beat("Act one", style: "segment"),
            beat("Open", ["text": "Good evening.\r\n", "speaker": "Host"]),
            beat("Cut row", ["text": "Never read"], disabled: true),
            beat("Package"),
            beat("Weather", ["text": "Rain tonight.", "off": "Cue Weather — Begin"]),
        ]
        XCTAssertEqual(ShowScript.assemble(beats), """
        [1] Open
        HOST:
        Good evening.

        [3] Package

        [4] Weather
        WEATHER:
        Rain tonight.
        """)
    }

    func testDialogueAndOwnSpeakerLine() {
        let beats = [beat("Chat", ["scriptType": "Dialogue", "dialogueNote": "ANNA:\nHi.", "text": "label", "speaker": "Anna"])]
        XCTAssertEqual(ShowScript.assemble(beats), "[1] Chat\n[DIALOGUE]\nANNA:\nHi.")
    }

    func testSavedWordsWinUnlessAssembled() {
        let beats = [beat("Open", ["text": "From the rundown"])]
        XCTAssertEqual(ShowScript.script(from: ["prompter": ["text": "Typed by the Script Op"], "beats": beats]), "Typed by the Script Op")
        XCTAssertEqual(ShowScript.script(from: ["prompter": ["text": "old", "source": "assembled"], "beats": beats]), "[1] Open\nFrom the rundown")
        XCTAssertEqual(ShowScript.script(from: ["prompter": ["text": "only this", "source": "assembled"]]), "only this")
    }

    func testLiveRowSkipsSegments() {
        let doc: [String: Any] = ["activeIdx": 2, "beats": [beat("Seg", style: "segment"), beat("A"), beat("B")]]
        XCTAssertEqual(ShowScript.liveRow(from: doc), 2)
        XCTAssertNil(ShowScript.liveRow(from: ["activeIdx": -1]))
    }
}

/// The desk: one record per control, applied once.
final class DeskTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var ms: Double { now.timeIntervalSince1970 * 1000 }

    func testFamilies() {
        XCTAssertEqual(Desk.family(of: "resume"), "play")
        XCTAssertEqual(Desk.family(of: "speed_set_70"), "speed")
        XCTAssertEqual(Desk.family(of: "seek_line_3"), "nudge")
        XCTAssertEqual(Desk.family(of: "seek_row_4"), "seek")
        XCTAssertEqual(Desk.family(of: "clock_size_up"), "clocksize")
        XCTAssertEqual(Desk.family(of: "wrapup_60"), "wrap")
    }

    func testLinkReplaysOnlyTheLook() {
        var r = DeskReceiver()
        let desk: [String: Any] = [
            "play": ["id": "a", "action": "resume", "at": ms, "by": "op"],
            "slate": ["id": "b", "action": "slate_standby_on", "at": ms, "by": "op"],
            "clock": ["id": "c", "action": "clock_timeofday", "at": ms - 7 * 3600 * 1000, "by": "op"],
        ]
        XCTAssertEqual(r.adopt(desk, now: now).map(\.action), ["slate_standby_on"])
        // Nothing new: nothing to do.
        XCTAssertEqual(r.adopt(desk, now: now).count, 0)
        var next = desk
        next["play"] = ["id": "d", "action": "pause", "at": ms + 10, "by": "op"]
        XCTAssertEqual(r.adopt(next, now: now).map(\.action), ["pause"])
    }

    func testScrollTotalsAddUp() {
        var r = DeskReceiver()
        _ = r.adopt(["nudge": ["id": "1", "action": "seek_line_1", "by": "deck", "last": 1, "total": 5]], now: now)
        // Two scroll records were missed; the total still lands right.
        let got = r.adopt(["nudge": ["id": "4", "action": "seek_line_2", "by": "deck", "last": 2, "total": 11]], now: now)
        XCTAssertEqual(got.map(\.action), ["seek_line_6"])
        // A new hand on the wheel: its latest move only.
        let other = r.adopt(["nudge": ["id": "5", "action": "seek_line_-1", "by": "web", "last": -1, "total": 40]], now: now)
        XCTAssertEqual(other.map(\.action), ["seek_line_-1"])
    }

    func testPayloadIsRead() {
        var r = DeskReceiver()
        _ = r.adopt([:], now: now)
        let got = r.adopt(["seek": ["id": "x", "action": "seek_row_3", "at": ms, "by": "dir",
                                    "payload": ["take": true, "roll": false, "secs": 30]]], now: now)
        XCTAssertEqual(got.first?.payload, DeskPayload(take: true, roll: false, secs: 30))
    }
}

/// The prompter following the show.
final class ShowFollowTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func laidOut() -> Prompter {
        var p = Prompter()
        p.setLayout(rowTops: [0, 400, 900, 1300, 1700], landTops: [60, 460, 960, 1360, 1760], end: 2000)
        return p
    }

    func run(_ p: inout Prompter, seconds: Double) {
        for _ in 0..<Int(seconds * 60) { p.tick(1.0 / 60, now: t0) }
    }

    func control(_ action: String, _ payload: DeskPayload = DeskPayload()) -> DeskControl {
        DeskControl(family: Desk.family(of: action), id: action, action: action, payload: payload)
    }

    func testTakeWaitsForPlayUnlessToldToRoll() {
        var p = laidOut()
        p.apply(control("seek_row_2", DeskPayload(take: true)), now: t0)
        run(&p, seconds: 3)
        XCTAssertEqual(p.motion.position, 460, accuracy: 0.5)
        XCTAssertFalse(p.motion.rolling)
        XCTAssertEqual(p.liveRow, 2)

        var q = laidOut()
        q.apply(control("seek_row_2", DeskPayload(take: true, roll: true)), now: t0)
        run(&q, seconds: 3)
        XCTAssertTrue(q.motion.rolling)
    }

    func testTakeWithFollowOffOnlyNotesTheRow() {
        var p = laidOut()
        p.apply(control("follow_off"), now: t0)
        p.apply(control("seek_row_3", DeskPayload(take: true)), now: t0)
        run(&p, seconds: 2)
        XCTAssertEqual(p.motion.position, 0)
        XCTAssertEqual(p.liveRow, 3)
    }

    func testRollHoldsAtTheNextRowUntilItsTake() {
        var p = laidOut()
        p.apply(control("seek_row_1", DeskPayload(take: true)), now: t0)
        run(&p, seconds: 2)
        p.apply(control("speed_set_200"), now: t0)
        p.apply(control("resume"), now: t0)
        run(&p, seconds: 4)
        XCTAssertEqual(p.heldAtRow, 2)
        XCTAssertFalse(p.motion.rolling)
        XCTAssertLessThan(p.motion.position, 460)
        // An operator is linked: the director's TAKE lets go of the hold,
        // and the operator's Play starts the roll.
        var q = p
        q.apply(control("seek_row_2", DeskPayload(take: true, advance: true)), now: t0)
        run(&q, seconds: 1)
        XCTAssertNil(q.heldAtRow)
        XCTAssertFalse(q.motion.rolling)
        // No operator: the TAKE carries the roll on into row 2.
        p.apply(control("seek_row_2", DeskPayload(take: true, roll: true, advance: true)), now: t0)
        run(&p, seconds: 1)
        XCTAssertNil(p.heldAtRow)
        XCTAssertTrue(p.motion.rolling)
    }

    func testRowChangeAloneLetsGoAfterAMoment() {
        var p = laidOut()
        p.apply(control("seek_row_1", DeskPayload(take: true)), now: t0)
        run(&p, seconds: 2)
        p.apply(control("speed_set_200"), now: t0)
        p.apply(control("resume"), now: t0)
        run(&p, seconds: 4)
        XCTAssertEqual(p.heldAtRow, 2)
        // The record moved but its cue was lost.
        p.showMovedTo(row: 2, now: t0)
        p.tick(1.0 / 60, now: t0.addingTimeInterval(1))
        XCTAssertNil(p.heldAtRow)
    }

    func testRemoteHoldLetsGoByItself() {
        var p = laidOut()
        p.apply(control("hold_ahead"), now: t0)
        p.tick(1.0 / 60, now: t0.addingTimeInterval(1))
        XCTAssertEqual(p.motion.hold, .ahead)
        p.tick(1.0 / 60, now: t0.addingTimeInterval(3.5))
        XCTAssertEqual(p.motion.hold, .none)
    }

    func testStopLineStopsTheRoll() {
        var p = Prompter()
        p.setLayout(rowTops: [0, 400], landTops: [60, 460], stopTops: [300], end: 2000)
        p.apply(control("speed_set_200"), now: t0)
        p.apply(control("resume"), now: t0)
        run(&p, seconds: 3)
        XCTAssertFalse(p.motion.rolling)
        XCTAssertGreaterThanOrEqual(p.motion.position, 300)
        XCTAssertLessThan(p.motion.position, 400)
    }

    func testScrollByLines() {
        var p = laidOut()
        p.apply(control("size_set_40"), now: t0)
        p.apply(control("seek_line_2"), now: t0)
        run(&p, seconds: 2)
        XCTAssertEqual(p.motion.position, 2 * 40 * Look.lineHeight, accuracy: 0.5)
    }

    func testClocksAndLook() {
        var p = laidOut()
        p.apply(control("clock_until_\(Int(t0.timeIntervalSince1970 * 1000) + 42_000)_label_Clip%20ends%20in"), now: t0)
        XCTAssertEqual(p.clock.mode, .countdown)
        XCTAssertEqual(p.clock.label, "Clip ends in")
        XCTAssertEqual(p.clock.left(now: t0) ?? 0, 42, accuracy: 0.01)
        p.apply(control("wrapup_90"), now: t0)
        XCTAssertEqual(p.wrapLeft(now: t0) ?? 0, 90, accuracy: 0.01)
        XCTAssertFalse(p.clockOn)
        p.apply(control("theme_flamingo"), now: t0)
        p.apply(control("width_wide"), now: t0)
        p.apply(control("readline_high"), now: t0)
        XCTAssertEqual(p.look.theme, "flamingo")
        XCTAssertEqual(p.look.columnWidth, 1240)
        XCTAssertEqual(p.look.readLineShare, 0.36)
        p.apply(DeskControl(family: "question", id: "q", action: "question_on", payload: DeskPayload(text: "  Wrap   now ")), now: t0)
        XCTAssertEqual(p.message, "Wrap now")
        p.apply(control("slate_tech_on"), now: t0)
        XCTAssertEqual(p.slate, .tech)
        p.apply(control("overlays_clear"), now: t0)
        XCTAssertNil(p.message)
        XCTAssertEqual(p.slate, .none)
        XCTAssertEqual(p.clock.mode, .off)
    }

    func testReportSaysWhatItIsDoing() {
        var p = laidOut()
        p.apply(control("seek_row_3", DeskPayload(take: true)), now: t0)
        run(&p, seconds: 2)
        let s = p.state(now: t0)
        XCTAssertEqual(s["rowNum"] as? Int, 3)
        XCTAssertEqual(s["playing"] as? Bool, false)
        XCTAssertEqual(s["theme"] as? String, "cool")
        XCTAssertEqual((s["clockState"] as? [String: Any])?["mode"] as? String, "off")
    }
}
