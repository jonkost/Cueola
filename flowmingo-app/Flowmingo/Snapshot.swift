#if os(macOS)
import SwiftUI
import AppKit
import FlowmingoCore

/// Test mode. Start the Mac app with FLOWMINGO_SNAPSHOT set to a folder and
/// it draws pictures of the operator screen and the talent screen in a few
/// states, saves them there, and quits. Nobody has to click anything.
@MainActor
enum Snapshot {
    static func runIfAsked(store: PrompterStore) async {
        guard let folder = ProcessInfo.processInfo.environment["FLOWMINGO_SNAPSHOT"] else { return }
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var report: [String] = []

        store.setScript(Script.sample)
        try? await Task.sleep(for: .seconds(1))

        // 1. Ready: the top of the script.
        save(store, dir, "1-ready", &report)

        report.append("ready position: \(Int(store.position)) tops: \(store.core.rowTops.map { Int($0) })")
        // 2. Rolling in row 2, with the clock up.
        store.press(.next)
        store.press(.clock)
        store.press(.play)
        try? await Task.sleep(for: .seconds(3))
        report.append("position: \(Int(store.position)) end: \(Int(store.core.motion.end)) tops: \(store.core.rowTops.map { Int($0) })")
        report.append("rolling row: \(store.currentRow?.number.map(String.init) ?? "none")  playing: \(store.rolling)")
        save(store, dir, "2-rolling-clock", &report)

        // 3. Paused, a message and the wrap countdown.
        store.press(.play)
        store.press(.wrap)
        store.sendMessage("Wrap in one minute")
        try? await Task.sleep(for: .seconds(1))
        save(store, dir, "3-message-wrap", &report)

        // 4. Standby slate, mirrored for the glass.
        store.press(.slate)
        store.look.mirror = true
        try? await Task.sleep(for: .seconds(0.5))
        save(store, dir, "4-slate-mirror", &report)
        store.look.mirror = false
        store.press(.clear)

        // 5. Linked to a show (a pretend record, no cloud): the script comes
        // from the rundown, the director takes row 2, the operator sets
        // Flowmingo's theme and sends a question, and a clip is rolling.
        let link = ShowLink.shared
        let ms = Date().timeIntervalSince1970 * 1000
        var doc: [String: Any] = [
            "showName": "Campus News",
            "activeIdx": 1,
            "busExecutor": ["ts": ms],
            "beats": [
                ["info": "Act one", "style": "segment"],
                ["info": "Open", "cues": ["script": ["text": "Good evening and welcome to Campus News. Tonight, *three big stories* from around campus.\n[Turn to camera 2]", "speaker": "Host"]]],
                ["info": "Weather", "cues": ["script": ["text": "Time for a look outside. Sunshine this morning, clouds by the afternoon.", "off": "Cue Weather — Begin"]]],
                ["info": "Package"],
                ["info": "Sports", "cues": ["script": ["text": "In sports, the home team won on Friday night in the last ten seconds. [STOP]", "speaker": "Anchor"]]],
            ],
            "outrangutan": ["live": ["status": "play", "cueId": "c1", "name": "Weather package", "type": "video", "dur": 60, "remaining": 42]],
        ]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(1))
        doc["activeIdx"] = 2
        doc["prompter"] = ["desk": [
            "theme": ["id": "t1", "action": "theme_flamingo", "at": ms, "by": "web"],
            "seek": ["id": "s1", "action": "seek_row_2", "at": ms + 1, "by": "director", "payload": ["take": true, "roll": false]],
            "question": ["id": "q1", "action": "question_on", "at": ms + 2, "by": "web", "payload": ["text": "Mention the bake sale"]],
        ]]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(2.5))
        report.append("show: live row \(store.liveRow.map(String.init) ?? "none"), reading \(store.currentRow?.number.map(String.init) ?? "none"), theme \(store.look.theme), playing \(store.rolling)")
        save(store, dir, "5-show-take-question-clip", &report)

        // 6. The roll stops at the next row and waits for its TAKE.
        doc["prompter"] = ["desk": [
            "question": ["id": "q2", "action": "question_off", "at": ms + 3, "by": "web"],
            "speed": ["id": "v1", "action": "speed_set_200", "at": ms + 4, "by": "web"],
            "play": ["id": "p1", "action": "resume", "at": ms + 5, "by": "web"],
        ]]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(4))
        report.append("held at row: \(store.heldRow?.number.map(String.init) ?? "none"), playing \(store.rolling)")
        save(store, dir, "6-holding-next-row", &report)

        // 7. Polar Bear, a countdown clock and the wrap; then tech and bars.
        doc["prompter"] = ["desk": [
            "theme": ["id": "t2", "action": "theme_white", "at": ms + 6, "by": "web"],
            "clock": ["id": "k1", "action": "clock_until_\(Int(ms) + 95_000)_label_Clip%20ends%20in", "at": ms + 7, "by": "web"],
        ]]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(1))
        save(store, dir, "7-polar-countdown", &report)
        doc["prompter"] = ["desk": ["slate": ["id": "sl1", "action": "slate_tech_on", "at": ms + 8, "by": "web"]]]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(0.5))
        save(store, dir, "8-tech-slate", &report)
        doc["prompter"] = ["desk": ["slate": ["id": "sl2", "action": "slate_bars_on", "at": ms + 9, "by": "web"]]]
        link.onRecord(doc)
        try? await Task.sleep(for: .seconds(0.5))
        save(store, dir, "9-bars", &report)
        store.look = Look()

        try? report.joined(separator: "\n").write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func save(_ store: PrompterStore, _ dir: URL, _ name: String, _ report: inout [String]) {
        // The operator window, as it is on screen.
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.title != "Talent Screen" && $0.styleMask.contains(.titled) }),
           let view = window.contentView?.superview ?? window.contentView,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            write(rep, dir.appendingPathComponent("\(name)-operator.png"), &report)
        } else {
            report.append("\(name): no operator window found")
        }
        // The talent screen, at a 1080p display's size.
        let talent = TalentView(store: store, role: .external).frame(width: 1920, height: 1080)
        let renderer = ImageRenderer(content: talent)
        renderer.scale = 1
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            write(rep, dir.appendingPathComponent("\(name)-talent.png"), &report)
        } else {
            report.append("\(name): talent picture failed")
        }
    }

    private static func write(_ rep: NSBitmapImageRep, _ url: URL, _ report: inout [String]) {
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
            report.append("saved \(url.lastPathComponent)")
        }
    }
}
#endif
