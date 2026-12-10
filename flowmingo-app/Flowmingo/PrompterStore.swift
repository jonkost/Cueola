import SwiftUI
import Observation
import FlowmingoCore

/// The one prompter in the app. Every screen reads this: the operator's
/// picture, the external display and the iPad's own full screen talent view.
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

    /// A display is showing the talent screen (mirrored, or the talent
    /// window moved onto an extended display).
    var externalConnected = false { didSet { if externalConnected != oldValue { bump() } } }
    /// A second display is plugged in, whether or not the talent screen is on
    /// it yet. Extended displays need the talent window moved onto them.
    var displayPlugged = false { didSet { if displayPlugged != oldValue { bump() } } }
    /// The talent window is open on the iPad (extended display mode).
    var talentWindowOpen = false
    /// The iPad itself is the talent screen.
    var ownScreenTalent = false

    var leadRole: TalentRole {
        if externalConnected { return .external }
        if ownScreenTalent { return .ownScreen }
        return .preview
    }

    /// Mac only: send the talent screen to a second screen by itself.
    var autoExternal: Bool { didSet { UserDefaults.standard.set(autoExternal, forKey: "autoExternal"); bump() } }
    /// Outrangutan's clock on the talent screen while a clip rolls.
    var showPlaybackClock: Bool { didSet { UserDefaults.standard.set(showPlaybackClock, forKey: "playbackClock"); bump() } }
    /// What playback is rolling, from the show.
    var playback: PlaybackClock? { didSet { if playback != oldValue { bump() } } }
    private(set) var scriptText: String

    @ObservationIgnored private var lastFrame: CFTimeInterval?
    @ObservationIgnored private var ticker: Ticker?
    @ObservationIgnored private var savedLook: Look

    init() {
        let d = UserDefaults.standard
        autoExternal = d.object(forKey: "autoExternal") as? Bool ?? true
        showPlaybackClock = d.object(forKey: "playbackClock") as? Bool ?? true
        let script = d.string(forKey: "script") ?? Script.sample
        scriptText = script
        core = Prompter(script: script)
        let look = d.data(forKey: "look").flatMap { try? JSONDecoder().decode(Look.self, from: $0) } ?? Look()
        core.look = look
        savedLook = look
        ticker = Ticker { [weak self] time in self?.frame(time) }
    }

    private func bump() {
        revision &+= 1
        // The look is kept on this device, like the website keeps it in the
        // browser: a look the show sets stays for the next launch too.
        if core.look != savedLook {
            savedLook = core.look
            UserDefaults.standard.set(try? JSONEncoder().encode(core.look), forKey: "look")
        }
    }

    // MARK: What the screens read

    var rows: [ScriptRow] { _ = revision; return core.rows }
    func face(_ c: Control) -> ControlFace { _ = revision; return core.face(c) }
    var clock: ClockState { _ = revision; return core.clock }
    var clockOn: Bool { _ = revision; return core.clockOn }
    var slate: Prompter.Slate { _ = revision; return core.slate }
    var slateOn: Bool { _ = revision; return core.slateOn }
    var message: String? { _ = revision; return core.message }
    var wrapEnds: Date? { _ = revision; return core.wrapEnds }
    var currentRow: ScriptRow? { _ = revision; return core.currentRow }
    var rolling: Bool { _ = revision; return core.motion.rolling }
    var liveRow: Int? { _ = revision; return core.liveRow }
    var nextRow: ScriptRow? { _ = revision; return core.nextRow }
    var heldRow: ScriptRow? { _ = revision; return core.heldRow }
    var progress: Double { core.progress }
    func report(now: Date) -> [String: Any] { core.state(now: now) }

    /// The look, read and set from Settings.
    var look: Look {
        get { _ = revision; return core.look }
        set { core.look = newValue; bump() }
    }
    var theme: TalentTheme { TalentTheme.named(look.theme) }
    var textSize: Double { look.size }
    var readLine: Double { look.readLineShare }
    var mirror: Bool { look.mirror }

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

    /// A control from the show.
    @discardableResult
    func apply(_ c: DeskControl) -> Bool {
        let found = core.apply(c)
        position = core.motion.position
        bump()
        return found
    }

    func showMovedTo(row: Int) {
        core.showMovedTo(row: row, now: Date())
        bump()
    }

    func showUnlinked() {
        playback = nil
        bump()
    }

    /// New words. A script typed here is kept for next time; one from the
    /// show is not.
    func setScript(_ text: String, keepPlace: Bool = false, save: Bool = true) {
        scriptText = text
        if save { UserDefaults.standard.set(text, forKey: "script") }
        core.setScript(text, keepPlace: keepPlace)
        position = core.motion.position
        bump()
    }

    /// A hand on the script: a drag or a scroll wheel, in canvas points.
    func nudge(by delta: Double) {
        let row = core.currentRowIndex
        core.nudge(by: delta)
        position = core.motion.position
        if core.currentRowIndex != row { bump() }
    }

    /// The lead talent screen laid the words out.
    func layout(rowTops: [Double], landTops: [Double], stopTops: [Double], end: Double, from role: TalentRole) {
        guard role == leadRole else { return }
        core.setLayout(rowTops: rowTops, landTops: landTops, stopTops: stopTops, end: end)
        position = core.motion.position
        bump()
    }

    /// One screen refresh.
    private func frame(_ time: CFTimeInterval) {
        let dt = lastFrame.map { time - $0 } ?? 0
        lastFrame = time
        let before = (core.motion.rolling, core.motion.hold, core.currentRowIndex, core.heldAtRow, core.liveRow)
        core.tick(dt)
        if core.motion.position != position { position = core.motion.position }
        let after = (core.motion.rolling, core.motion.hold, core.currentRowIndex, core.heldAtRow, core.liveRow)
        if before != after { bump() }
    }
}
