#if os(macOS)
import SwiftUI
import AppKit
import CueolaCore

/// Test mode. Start the Mac app with CUEOLA_SNAPSHOT set to a folder and it
/// signs in to a pretend class, takes pictures of each screen, saves them
/// there, and quits. Nothing is sent to the cloud. Nobody has to click.
@MainActor
enum Snapshot {
    static func runIfAsked(model: AppModel) async {
        guard let folder = ProcessInfo.processInfo.environment["CUEOLA_SNAPSHOT"],
              let cloud = model.cloud as? PretendCloud else { return }
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var report: [String] = []
        try? await Task.sleep(for: .seconds(1))
        size(1400, 860)

        // 1. The front door.
        save(dir, "1-sign-in", &report)

        // 2. Signed in: Your Sessions.
        await model.signIn(role: .student, username: "srivera", secret: "1234")
        try? await Task.sleep(for: .seconds(1))
        report.append("shows: " + model.cards.map { "\($0.code)=\($0.state == .ready ? $0.name : "\($0.state)")" }.joined(separator: ", "))
        save(dir, "2-your-sessions", &report)

        // 3. A show open, row 2 on air.
        model.selection = "CAMPUS7"
        try? await Task.sleep(for: .seconds(1.5))
        save(dir, "3-rundown-on-air", &report)

        // 4. The director takes the next row: the table follows by itself.
        cloud.take("CAMPUS7")
        try? await Task.sleep(for: .seconds(1))
        save(dir, "4-after-take", &report)

        // 5. A narrow window: number and name stay, departments scroll.
        size(560, 860)
        try? await Task.sleep(for: .seconds(1))
        save(dir, "5-narrow", &report)

        // 6. Join by code: a code that is not there.
        size(1400, 860)
        let missing = await model.join("NOPE99")
        report.append("join NOPE99: \(missing ?? "opened")")
        let opened = await model.join("morning2")
        report.append("join morning2: \(opened ?? "opened \(model.selection ?? "")")")
        try? await Task.sleep(for: .seconds(1.5))
        save(dir, "6-joined-not-live", &report)

        try? report.joined(separator: "\n").write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private static var window: NSWindow? { NSApp.windows.first { $0.isVisible && $0.contentView != nil } }

    private static func size(_ w: CGFloat, _ h: CGFloat) {
        window?.setContentSize(NSSize(width: w, height: h))
    }

    private static func save(_ dir: URL, _ name: String, _ report: inout [String]) {
        guard let window, let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            report.append("\(name): no window found")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("\(name).png"))
            report.append("saved \(name).png")
        }
    }
}
#endif
