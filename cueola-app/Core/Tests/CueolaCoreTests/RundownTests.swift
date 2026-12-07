import XCTest
@testable import CueolaCore

/// The rundown table: the same rows, numbers, words and times as the website.
final class RundownTests: XCTestCase {
    func testDepartmentsInTheWebsitesOrder() {
        XCTAssertEqual(Department.allCases.map(\.rawValue), ["video", "audio", "playback", "gfx", "lighting", "script"])
    }

    func testEachDepartmentHasItsOwnTwoWords() {
        let words = Department.allCases.map { "\($0.readyWord)/\($0.takeWord)" }
        XCTAssertEqual(words, ["READY/TAKE", "STANDBY/GO", "ROLL/OUT", "STANDBY/INSERT", "STANDBY/GO", "STANDBY/CUE"])
    }

    func testOlderShowsStillReadTheirLines() {
        let new = Cue(record: ["on": "CAM 1", "off": "CAM 2"])
        XCTAssertEqual([new.first, new.second], ["CAM 1", "CAM 2"])
        let old = Cue(record: ["take": "CAM 3", "ready": "CAM 4"])
        XCTAssertEqual([old.first, old.second], ["CAM 3", "CAM 4"])
    }

    func testTheWordIsNotSaidTwice() {
        XCTAssertEqual(Rundown.lineBody("Ready CAM 1", word: "READY"), "CAM 1")
        XCTAssertEqual(Rundown.lineBody("TAKE: cam 2", word: "TAKE"), "cam 2")
        XCTAssertEqual(Rundown.lineBody("Readying the set", word: "READY"), "Readying the set")
        XCTAssertEqual(Rundown.lineBody("Ready", word: "READY"), "Ready")
        XCTAssertEqual(Rundown.lineBody("Roll VT 3", word: "ROLL"), "VT 3")
        XCTAssertEqual(Rundown.lineBody("Lower third", word: "STANDBY"), "Lower third")
    }

    func testScriptCellCountsItsLines() {
        let script = Cue(record: ["text": "Good evening.\n\nHere is the news.\n", "scriptType": "Script"])
        XCTAssertEqual(script.scriptSummary, "Script · 2 lines")
        let dialogue = Cue(record: ["text": "long words", "dialogueNote": "Host and guest chat", "scriptType": "Dialogue"])
        XCTAssertEqual(dialogue.scriptSummary, "Dialogue · 1 line")
        XCTAssertNil(Cue().scriptSummary)
        XCTAssertTrue(Cue().isEmpty(in: .script))
        XCTAssertFalse(script.isEmpty(in: .script))
        XCTAssertFalse(Cue(note: "Watch the floor").isEmpty(in: .video))
    }

    func testNumbersSkipSegmentsAndHiddenRowsKeepTheirs() {
        let show = Show(code: "T", name: "T", start: "6:00 PM", rows: [
            Row(id: "1", style: "segment", name: "Open"),
            Row(id: "2", name: "Cold open", minutes: 1),
            Row(id: "3", name: "Cut bit", minutes: 5, hidden: true),
            Row(id: "4", style: "segment", name: "News"),
            Row(id: "5", name: "Story", minutes: 2, seconds: 30),
        ])
        XCTAssertEqual(show.lines.map(\.number), [nil, 1, 2, nil, 3])
        // A hidden row's time does not count.
        XCTAssertEqual(show.lines.map(\.startText), ["6:00 PM", "6:00 PM", "6:01 PM", "6:01 PM", "6:01 PM"])
        XCTAssertEqual(show.totalSeconds, 210)
    }

    func testHiddenRowsFromTheRecord() {
        XCTAssertTrue(Row(record: ["disabled": true, "info": "x"], index: 0).hidden)
        XCTAssertTrue(Row(record: ["executionState": "disabled"], index: 0).hidden)
        XCTAssertFalse(Row(record: ["style": "segment", "disabled": true], index: 0).hidden)
        XCTAssertFalse(Row(record: ["executionState": "ready"], index: 0).hidden)
    }

    func testDurations() {
        XCTAssertEqual(Row(id: "a", name: "", minutes: 2, seconds: 5).durationText, "02:05")
        XCTAssertEqual(Row(id: "a", name: "").durationText, "—")
        XCTAssertEqual(Rundown.length(3725), "01:02:05")
    }

    func testClockReadsBothWaysOfWritingAStartTime() {
        XCTAssertEqual(Rundown.clock("18:30", offsetSeconds: 0), "6:30 PM")
        XCTAssertEqual(Rundown.clock("6:30 pm", offsetSeconds: 90), "6:31 PM")
        XCTAssertEqual(Rundown.clock("12:00 AM", offsetSeconds: 0), "12:00 AM")
        XCTAssertEqual(Rundown.clock("23:59", offsetSeconds: 120), "12:01 AM")
        // An empty box is dashes, never a time.
        XCTAssertEqual(Rundown.clock("", offsetSeconds: 0), "—")
        XCTAssertEqual(Rundown.clock("25:00", offsetSeconds: 0), "—")
    }

    func testDropFrameClock() {
        XCTAssertEqual(Rundown.productionClock(milliseconds: 0), "00:00:00;00")
        // One real minute is 1798 frames, so the clock is just short of 1:00,
        // and a moment later it jumps past ;00 and ;01 (the website's numbers).
        XCTAssertEqual(Rundown.productionClock(milliseconds: 60_000), "00:00:59;28")
        XCTAssertEqual(Rundown.productionClock(milliseconds: 60_100), "00:01:00;03")
        // Ten minutes lines back up with real time.
        XCTAssertEqual(Rundown.productionClock(milliseconds: 600_000), "00:10:00;00")
        XCTAssertEqual(Rundown.productionClock(milliseconds: 3_600_000), "01:00:00;00")
        XCTAssertEqual(Rundown.productionClock(milliseconds: 1_000, frameRate: 30), "00:00:01:00")
    }

    func testShowFromTheCloudRecord() {
        let record: [String: Any] = [
            "showName": "Friday Live", "startTime": "18:00",
            "beats": [
                ["id": NSNumber(value: 11), "style": "timed", "info": "Open", "min": NSNumber(value: 1), "sec": NSNumber(value: 0),
                 "cues": ["video": ["on": "Ready CAM 1", "off": "Take CAM 1"], "audio": ["on": "Mic host", "notes": " Check level "]]],
                ["id": NSNumber(value: 12), "style": "segment", "info": "News"],
            ],
            "live": ["idx": NSNumber(value: 0), "seq": NSNumber(value: 7)],
        ]
        let show = Show(code: "ABC", record: record)
        XCTAssertEqual(show.name, "Friday Live")
        XCTAssertEqual(show.rows.count, 2)
        XCTAssertEqual(show.rows[0].id, "11")
        XCTAssertEqual(show.rows[0].cues[.video]?.second, "Take CAM 1")
        XCTAssertEqual(show.rows[0].cues[.audio]?.note, "Check level")
        XCTAssertEqual(show.liveIndex, 0)
        XCTAssertEqual(show.liveSequence, 7)
        XCTAssertFalse(show.deleted)
        // Before the first TAKE the on-air row is none.
        XCTAssertNil(Show(code: "X", record: ["live": ["idx": NSNumber(value: -1)]]).liveIndex)
        XCTAssertTrue(Show(code: "X", record: ["deletedAt": "2026-12-01T00:00:00Z"]).deleted)
    }
}

final class ProfileTests: XCTestCase {
    func testStudentSeesTheFirstThirtyShows() {
        let codes = (1...35).map { "SHOW\($0)" }
        let p = Profile(username: "sam", record: ["fullName": "Sam Lee", "sessions": codes, "hiddenSessions": ["SHOW1"]])
        XCTAssertEqual(p.listed.count, 30)
        XCTAssertEqual(p.listed.first, "SHOW1")
        XCTAssertEqual(p.firstName, "Sam")
    }

    func testInstructorHiddenShowsStayOff() {
        let p = Profile(username: "jon", record: ["role": "admin", "sessions": ["ab12", "CD34", "AB12"], "hiddenSessions": ["cd34"]])
        XCTAssertTrue(p.isInstructor)
        XCTAssertEqual(p.listed, ["AB12"])
    }

    func testTypedCodesAndUsernames() {
        XCTAssertEqual(Profile.cleanCode(" ab 12cd "), "AB12CD")
        XCTAssertNil(Profile.cleanCode("ab"))
        XCTAssertNil(Profile.cleanCode("AB/12"))
        XCTAssertEqual(Profile.cleanUsername(" @Sam.Lee "), "sam.lee")
        XCTAssertNil(Profile.cleanUsername("a"))
    }
}
