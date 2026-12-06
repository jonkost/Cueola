import SwiftUI
import Observation
import FlowmingoCore

/// The one prompter in the app. Every screen reads this: the operator's
/// picture, the external monitor and the iPad's own full screen talent view.
@MainActor
@Observable
final class PrompterStore {
    static let shared = PrompterStore()

    /// Which talent screen measures the words. The others follow it.
    enum TalentRole { case preview, ownScreen, external }

    // The prompter itself. Kept out of view tracking: it changes every
    // frame, and only the position needs to redraw every frame.
    @ObservationIgnored private(set) var core: Prompter

    /// Where the read line is, in canvas points. Changes every frame.
    private(set) var position: Double = 0
    /// Goes up whenever anything but the position changes (a press, the end
    /// of the script), so the buttons redraw only then.
    private(set) var revision = 0

    /// A monitor is showing the talent screen.
    var externalConnected = false { didSet { bump() } }
    /// The iPad itself is the talent screen.
    var ownScreenTalent = false

    var leadRole: TalentRole {
        if externalConnected { return .external }
        if ownScreenTalent { return .ownScreen }
        return .preview
    }

    // Settings, kept between launches.
    var textSize: Double { didSet { save("textSize", textSize) } }
    var mirror: Bool { didSet { save("mirror", mirror) } }
    var readLine: Double { didSet { save("readLine", readLine) } }
    var autoExternal: Bool { didSet { save("autoExternal", autoExternal) } }
    private(set) var scriptText: String

    @ObservationIgnored private var lastFrame: CFTimeInterval?
    @ObservationIgnored private var ticker: Ticker?

    init() {
        let d = UserDefaults.standard
        textSize = d.object(forKey: "textSize") as? Double ?? 84
        mirror = d.bool(forKey: "mirror")
        readLine = d.object(forKey: "readLine") as? Double ?? 0.33
        autoExternal = d.object(forKey: "autoExternal") as? Bool ?? true
        let script = d.string(forKey: "script") ?? Script.sample
        scriptText = script
        core = Prompter(script: script)
        ticker = Ticker { [weak self] time in self?.frame(time) }
    }

    private func save(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
        bump()
    }

    private func bump() { revision &+= 1 }

    // MARK: What the screens read

    var rows: [ScriptRow] { _ = revision; return core.rows }
    func face(_ c: Control) -> ControlFace { _ = revision; return core.face(c) }
    var clockOn: Bool { _ = revision; return core.clockOn }
    var slateOn: Bool { _ = revision; return core.slateOn }
    var message: String? { _ = revision; return core.message }
    var wrapEnds: Date? { _ = revision; return core.wrapEnds }
    var currentRow: ScriptRow? { _ = revision; return core.currentRow }
    var rolling: Bool { _ = revision; return core.motion.rolling }

    // MARK: What the screens do

    /// A control was pressed (or a held one let go). Returns what to ask.
    @discardableResult
    func press(_ c: Control, down: Bool = true) -> Prompter.Ask? {
        let ask = core.press(c, down: down)
        bump()
        return ask
    }

    func sendMessage(_ words: String) {
        core.sendMessage(words)
        bump()
    }

    func setScript(_ text: String) {
        scriptText = text
        UserDefaults.standard.set(text, forKey: "script")
        core.setScript(text)
        position = core.motion.position
        bump()
    }

    /// The lead talent screen laid the words out.
    func layout(rowTops: [Double], end: Double, from role: TalentRole) {
        guard role == leadRole else { return }
        core.setLayout(rowTops: rowTops, end: end)
        position = core.motion.position
        bump()
    }

    /// One screen refresh.
    private func frame(_ time: CFTimeInterval) {
        let dt = lastFrame.map { time - $0 } ?? 0
        lastFrame = time
        let wasRolling = core.motion.rolling
        let wasHold = core.motion.hold
        let row = core.currentRowIndex
        core.tick(dt)
        if core.motion.position != position { position = core.motion.position }
        if wasRolling != core.motion.rolling || wasHold != core.motion.hold || row != core.currentRowIndex { bump() }
    }
}
