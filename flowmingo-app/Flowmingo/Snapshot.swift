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
        store.mirror = true
        try? await Task.sleep(for: .seconds(0.5))
        save(store, dir, "4-slate-mirror", &report)
        store.mirror = false
        store.press(.clear)

        try? report.joined(separator: "\n").write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static func save(_ store: PrompterStore, _ dir: URL, _ name: String, _ report: inout [String]) {
        // The operator window, as it is on screen.
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.title == "Flowmingo" }),
           let view = window.contentView?.superview ?? window.contentView,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            write(rep, dir.appendingPathComponent("\(name)-operator.png"), &report)
        } else {
            report.append("\(name): no operator window found")
        }
        // The talent screen, at a 1080p monitor's size.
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
