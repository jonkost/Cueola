import Foundation
import Observation
import FlowmingoCore

/// The app's link to a live show. It does what the website's talent screen
/// does once it is linked:
///
/// - The script comes from the rundown, and follows every change to it.
/// - The director's TAKE, the website's operator, the Script Op and KeyWi
///   Bird reach it through the show's desk records.
/// - It says "I'm here" every 2 seconds, with what it is doing, so every
///   operator screen and the Stream Deck light their keys from it.
/// - It reads Outrangutan's clock.
@MainActor
@Observable
final class ShowLink {
    static let shared = ShowLink(store: .shared)

    enum Phase: Equatable { case off, linking, linked, trouble }

    private(set) var phase = Phase.off
    private(set) var message = ""
    private(set) var code = ""
    private(set) var showName = ""
    /// An operator screen (the website's, or the Script Op) was heard lately.
    private(set) var operatorLinked = false

    @ObservationIgnored let cloud = CloudClient()
    @ObservationIgnored private let store: PrompterStore
    @ObservationIgnored private var receiver = DeskReceiver()
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var beatTask: Task<Void, Never>?
    @ObservationIgnored private var lineAliveAt = Date.distantPast
    @ObservationIgnored private var lastUpdate = ""
    @ObservationIgnored private var lastScript: String?
    @ObservationIgnored private var sawLiveRow = false
    @ObservationIgnored private var sessionId = ""
    @ObservationIgnored private var fixSeen: Set<String> = []
    @ObservationIgnored private var pendingAck: [String: Any]?
    @ObservationIgnored private var ackTask: Task<Void, Never>?

    /// This screen's name on the show, kept between launches, so operator
    /// screens see one talent display, not a new one every launch.
    let endpoint: String = {
        let key = "flowmingo.endpoint"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = "flowmingo_app_" + UUID().uuidString.prefix(12).lowercased().replacingOccurrences(of: "-", with: "")
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    init(store: PrompterStore) {
        self.store = store
    }

    var isLinked: Bool { phase == .linked }

    // MARK: Linking

    func link(username: String, secret: String, instructor: Bool, code raw: String) async {
        let showCode = raw.trimmingCharacters(in: .whitespaces).uppercased()
        guard showCode.range(of: "^[A-Z0-9_-]{3,24}$", options: .regularExpression) != nil else {
            trouble("A show code is 3 to 24 letters or numbers.")
            return
        }
        leave()
        phase = .linking
        message = "Signing in"
        do {
            if !secret.isEmpty || !cloud.isSignedIn {
                let name = username.trimmingCharacters(in: .whitespaces).lowercased()
                if instructor { try await cloud.signInInstructor(username: name, password: secret) }
                else { try await cloud.signInStudent(username: name, pin: secret) }
            }
            message = "Opening show \(showCode)"
            let doc = try await cloud.read(code: showCode, fields: [])
            code = showCode
            receiver = DeskReceiver()
            lastScript = nil
            sawLiveRow = false
            lastUpdate = ""
            phase = .linked
            message = ""
            UserDefaults.standard.set(showCode, forKey: "flowmingo.lastShow")
            onRecord(doc)
            startListening()
            startPolling()
            startHeartbeat()
            await heartbeat()
        } catch {
            trouble((error as? CloudError)?.message ?? error.localizedDescription)
        }
    }

    /// Back to practice: the script stays, the show stops driving it.
    func leave() {
        listenTask?.cancel(); listenTask = nil
        pollTask?.cancel(); pollTask = nil
        beatTask?.cancel(); beatTask = nil
        ackTask?.cancel(); ackTask = nil
        code = ""
        showName = ""
        operatorLinked = false
        phase = .off
        message = ""
        store.showUnlinked()
    }

    private func trouble(_ words: String) {
        phase = .trouble
        message = words
    }

    // MARK: Hearing the show

    /// The cloud sends the whole record the moment it changes.
    private func startListening() {
        let showCode = code
        listenTask = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    try await self.cloud.listen(code: showCode, fields: []) { [weak self] message in
                        guard let self, self.code == showCode else { return }
                        self.lineAliveAt = Date()
                        guard let doc = ListenRequest.document(in: message) else { return }
                        var fields = FirestoreValue.decodeFields(doc.fields)
                        if let when = doc.updateTime { fields[ShowRecordKeys.updateTime] = when }
                        self.onRecord(fields)
                    }
                    failures = 0
                } catch is CancellationError {
                    return
                } catch {
                    if (error as? CloudError)?.refused == true { return }   // the reads carry it alone
                    failures += 1
                }
                self.lineAliveAt = .distantPast
                try? await Task.sleep(for: .seconds(min(10, 0.5 * pow(2, Double(failures)))))
            }
        }
    }

    /// The safety net: while the live line is quiet or down, read the record
    /// every 2 seconds.
    private func startPolling() {
        let showCode = code
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, self.code == showCode, !Task.isCancelled else { return }
                if Date().timeIntervalSince(self.lineAliveAt) < 45 { continue }
                do {
                    let doc = try await self.cloud.read(code: showCode, fields: [])
                    self.onRecord(doc)
                    if self.phase == .trouble { self.phase = .linked; self.message = "" }
                } catch {
                    let e = error as? CloudError
                    if e?.permission == true || e?.notFound == true { self.trouble(e?.message ?? "Lost the show.") }
                }
            }
        }
    }

    /// A copy of the show's record.
    func onRecord(_ doc: [String: Any]) {
        // Two copies can cross on the way here: never go back to an older one.
        if let when = doc[ShowRecordKeys.updateTime] as? String {
            if when < lastUpdate { return }
            lastUpdate = when
        }
        let now = Date()
        showName = Wire.string(doc["showName"]) ?? Wire.string(doc["title"]) ?? ""
        let prompter = doc["prompter"] as? [String: Any] ?? [:]
        sessionId = Wire.string(prompter["sessionId"]) ?? ""

        // The script, from the rundown. The first one starts at the top; a
        // change during the show keeps the place.
        let script = ShowScript.script(from: doc)
        if script != lastScript {
            store.setScript(script, keepPlace: lastScript != nil, save: false)
            lastScript = script
        }

        // The row on air. The first sight is only a starting point, unless
        // the show caller is on the Live screen right now.
        if let row = ShowScript.liveRow(from: doc) {
            if sawLiveRow || ShowScript.callerIsLive(doc, now: now) { store.showMovedTo(row: row) }
            sawLiveRow = true
        }

        // Operators heard in the last 25 seconds.
        let operators = prompter["operators"] as? [String: Any] ?? [:]
        let nowMs = now.timeIntervalSince1970 * 1000
        operatorLinked = operators.values.contains { v in
            guard let ts = Wire.number((v as? [String: Any])?["ts"]) else { return false }
            return nowMs - ts < 25_000
        }

        // Desk records.
        for control in receiver.adopt(prompter["desk"] as? [String: Any], now: now, me: endpoint) {
            let found = store.apply(control)
            ack(control, findMiss: !found && control.action == "seek_text")
        }

        // Outrangutan's clock.
        store.playback = PlaybackClock.from(live: (doc["outrangutan"] as? [String: Any])?["live"] as? [String: Any], receivedAt: now)

        // The director's fix buttons in the preflight.
        if let fixes = doc["fixRequests"] as? [String: Any] { answerFixes(fixes, now: now) }
    }

    // MARK: Telling the show

    private func startHeartbeat() {
        let showCode = code
        beatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, self.code == showCode else { return }
                await self.heartbeat()
            }
        }
    }

    private func envelope(_ now: Date) -> [String: Any] {
        ["ts": (now.timeIntervalSince1970 * 1000).rounded(), "sender": endpoint, "senderClient": endpoint,
         "senderInstanceId": endpoint, "outputInstanceId": endpoint, "protocolVersion": 2,
         "sessionId": sessionId, "productionCode": code]
    }

    private func heartbeat() async {
        guard isLinked else { return }
        let now = Date()
        var beat = envelope(now)
        beat["snapshotId"] = ""
        beat["talentProgressPct"] = store.progress
        beat["state"] = store.report(now: now)
        beat["build"] = "flowmingo-app"
        try? await cloud.write(code: code, [["prompter", "talentHeartbeat"]: beat])
    }

    /// Says a control landed. The last one in 300 ms carries the settled
    /// state; nothing is lost.
    private func ack(_ c: DeskControl, findMiss: Bool) {
        let now = Date()
        var a = envelope(now)
        a["type"] = "control_ack"
        a["controlId"] = c.id
        a["action"] = c.action
        a["controlTs"] = c.at
        a["target"] = c.by
        a["mid"] = endpoint + "_ack_" + String(Int(now.timeIntervalSince1970 * 1000), radix: 36)
        if findMiss { a["findMiss"] = true }
        a["state"] = store.report(now: now)
        pendingAck = a
        guard ackTask == nil else { return }
        let showCode = code
        ackTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self else { return }
            self.ackTask = nil
            guard let a = self.pendingAck, self.code == showCode else { return }
            self.pendingAck = nil
            try? await self.cloud.write(code: showCode, [
                ["prompter", "controlAck"]: a,
                ["prompter", "talentState"]: a["state"] ?? [:],
                ["prompter", "updatedAt"]: (Date().timeIntervalSince1970 * 1000).rounded(),
            ])
        }
    }

    private func answerFixes(_ fixes: [String: Any], now: Date) {
        let nowMs = now.timeIntervalSince1970 * 1000
        for (id, raw) in fixes {
            guard let r = raw as? [String: Any], Wire.string(r["target"]) == "talent",
                  Wire.string(r["status"]) == "open", Wire.string(r["id"]) == id, !fixSeen.contains(id),
                  nowMs - (Wire.number(r["ts"]) ?? 0) <= 600_000 else { continue }
            if let to = Wire.string(r["toEndpoint"]), !to.isEmpty, to != endpoint { continue }
            fixSeen.insert(id)
            let kind = Wire.string(r["kind"]) ?? ""
            var result = ""
            switch kind {
            case "hello": result = "heartbeat sent"
            case "top": store.apply(DeskControl(family: "seek", id: id, action: "reset")); result = "at the top"
            case "slates_off": store.apply(DeskControl(family: "clear", id: id, action: "overlays_clear")); result = "overlays cleared"
            case "reload": result = "the app has nothing to reload"
            default: result = "not something the app does"
            }
            let showCode = code
            let path = ["fixRequests", id]
            let done = result
            Task { [weak self] in
                guard let self else { return }
                let ms = (Date().timeIntervalSince1970 * 1000).rounded()
                try? await self.cloud.write(code: showCode, [
                    path + ["status"]: "done", path + ["ackTs"]: ms, path + ["ackBy"]: self.endpoint,
                    path + ["doneTs"]: ms, path + ["result"]: done,
                ])
                await self.heartbeat()
            }
        }
    }
}
