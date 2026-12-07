import XCTest
@testable import FlowmingoCore

/// The Insert menu in the script editor.
final class ScriptInsertTests: XCTestCase {
    func sub(_ s: String, _ r: Range<Int>) -> String {
        let c = Array(s); return String(c[r])
    }

    func testNewRowTakesTheNextNumberOnItsOwnLine() {
        let text = "[1] Open\nHello.\n\n[2] Weather\nSunny."
        let r = ScriptInsert.row.apply(to: text, selection: text.count..<text.count)
        XCTAssertEqual(r.text, text + "\n\n[3] Name\n")
        XCTAssertEqual(sub(r.text, r.selection), "Name")
        // The new row counts as a row.
        XCTAssertEqual(Script.rows(r.text).compactMap(\.number), [1, 2, 3])
    }

    func testNewRowInEmptyScriptIsRowOne() {
        let r = ScriptInsert.row.apply(to: "", selection: 0..<0)
        XCTAssertEqual(r.text, "[1] Name\n")
    }

    func testNewRowUsesSelectedWordsAsItsName() {
        let text = "Hello.\nSports"
        let r = ScriptInsert.row.apply(to: text, selection: 7..<13)
        XCTAssertEqual(r.text, "Hello.\n\n[1] Sports\n")
    }

    func testSpeakerIsAllCapsWithAColon() {
        let r = ScriptInsert.speaker.apply(to: "Hi there", selection: 8..<8)
        XCTAssertEqual(r.text, "Hi there\nHOST:\n")
        XCTAssertEqual(sub(r.text, r.selection), "HOST")
        XCTAssertNotNil(Formatting.speaker("HOST:"))
    }

    func testNoteWrapsTheSelection() {
        let r = ScriptInsert.note.apply(to: "Look at camera two", selection: 0..<4)
        XCTAssertEqual(r.text, "[Look] at camera two")
        XCTAssertEqual(sub(r.text, r.selection), "Look")
    }

    func testPunchWithNothingSelectedLeavesTheCursorInside() {
        let r = ScriptInsert.punch.apply(to: "Big news", selection: 4..<4)
        XCTAssertEqual(r.text, "Big **news")
        XCTAssertEqual(r.selection, 5..<5)
    }

    func testStopIsARedStopLine() {
        let text = "One.\nTwo."
        let r = ScriptInsert.stop.apply(to: text, selection: 4..<4)
        XCTAssertEqual(r.text, "One.\n[STOP]\nTwo.")
        XCTAssertEqual(r.selection, 12..<12)
        if case .stop = Formatting.lines("[STOP]").first {} else { XCTFail("not a stop line") }
    }

    func testOutOfRangeSelectionIsSafe() {
        let r = ScriptInsert.note.apply(to: "abc", selection: 10..<20)
        XCTAssertEqual(r.text, "abc[]")
    }
}
